import Foundation
import Network

struct Segment: Hashable {
    let file: Int
    let offset: Int64
    let length: Int
}

/// Work queue shared by all data connections of one transfer.
/// A segment stays "in flight" on a worker until the receiver acknowledges it is on disk;
/// if that worker's connection drops, its in-flight segments go back to the queue.
actor SegmentQueue {
    private var pending: [Segment]
    private var inFlight: [Int: [Segment]] = [:]

    init(_ segments: [Segment]) {
        pending = Array(segments.reversed())
    }

    func next(worker: Int) -> Segment? {
        guard let segment = pending.popLast() else { return nil }
        inFlight[worker, default: []].append(segment)
        return segment
    }

    func inFlightCount(worker: Int) -> Int { inFlight[worker]?.count ?? 0 }

    func ack(worker: Int, file: Int, offset: Int64) {
        guard var list = inFlight[worker],
              let index = list.firstIndex(where: { $0.file == file && $0.offset == offset }) else { return }
        list.remove(at: index)
        inFlight[worker] = list
    }

    /// Puts a failed worker's unacknowledged segments back. Returns their total size.
    func requeue(worker: Int) -> Int64 {
        let list = inFlight[worker] ?? []
        inFlight[worker] = nil
        pending.append(contentsOf: list.reversed())
        return list.reduce(0) { $0 + Int64($1.length) }
    }

    var outstanding: Int {
        pending.count + inFlight.values.reduce(0) { $0 + $1.count }
    }
}

/// Sends a batch of files to another iPhone running Barq.
final class SendSession {
    let sessionID = UUID().uuidString
    let files: [OutgoingFile]
    let peer: PeerDevice
    let progress = ByteCounter()

    var totalBytes: Int64 { files.reduce(0) { $0 + $1.size } }

    private let lock = NSLock()
    private var connections: [NWConnection] = []
    private var control: NWConnection?
    private var stopping = false
    private var userCancelled = false

    private static let sendChunk = 2 * 1024 * 1024
    private static let maxInFlightPerWorker = 4

    init(files: [OutgoingFile], peer: PeerDevice) {
        self.files = files
        self.peer = peer
    }

    // MARK: Public

    /// Runs the whole transfer. `onAccepted` fires once the receiver accepts.
    func run(onAccepted: @escaping () -> Void) async throws -> CompleteMessage {
        defer { closeAll() }

        let control = NWConnection(to: peer.endpoint.endpoint, using: NetConfig.tcpParameters(peerToPeer: true))
        track(control)
        lock.lock(); self.control = control; lock.unlock()
        try await control.startAndWait(queue: DispatchQueue(label: "barq.send.control"), timeout: 20)

        let offer = OfferMessage(
            version: NetConfig.protocolVersion,
            sessionID: sessionID,
            senderID: AppSettings.shared.deviceID,
            senderName: AppSettings.shared.displayName,
            files: files.map { OfferFile(name: $0.name, size: $0.size) },
            streams: NetConfig.dataStreams
        )
        try await control.sendData(Wire.frame(.offer, offer))

        // Wait for the other person to answer (they may take a while to look at the prompt).
        let answerTimeout = DispatchWorkItem { [weak self] in self?.markStopping(); control.cancel() }
        DispatchQueue.global().asyncAfter(deadline: .now() + 180, execute: answerTimeout)
        let reply: (FrameType, Data)
        do {
            reply = try await Wire.readFrame(control)
            answerTimeout.cancel()
        } catch {
            answerTimeout.cancel()
            throw mapError(error, waitingForAnswer: true)
        }

        switch reply.0 {
        case .accept:
            break
        case .decline:
            let decline = try Wire.decode(DeclineMessage.self, reply.1)
            switch decline.reason {
            case .busy: throw BarqError.busy
            case .space: throw BarqError.notEnoughSpace
            case .declined: throw BarqError.declined
            }
        case .cancel:
            throw BarqError.cancelled
        default:
            throw BarqError.protocolError("expected accept")
        }

        onAccepted()

        let segments = makeSegments()
        let queue = SegmentQueue(segments)
        let streams = max(1, min(NetConfig.dataStreams, segments.count))

        do {
            return try await withThrowingTaskGroup(of: CompleteMessage?.self, returning: CompleteMessage.self) { group in
                group.addTask {
                    do {
                        return try await self.awaitCompletion(control)
                    } catch {
                        self.markStopping()
                        self.closeData()
                        throw error
                    }
                }
                group.addTask {
                    try await self.runWorkers(queue: queue, streams: streams)
                    return nil
                }
                while let result = try await group.next() {
                    if let message = result {
                        self.markStopping()
                        self.closeData()
                        group.cancelAll()
                        return message
                    }
                }
                throw BarqError.connectionClosed
            }
        } catch {
            throw mapError(error, waitingForAnswer: false)
        }
    }

    func cancel() {
        lock.lock()
        userCancelled = true
        stopping = true
        let control = self.control
        lock.unlock()
        if let control, let frame = try? Wire.frame(.cancel, EmptyMessage()) {
            control.send(content: frame, completion: .contentProcessed { _ in control.cancel() })
        }
        closeData()
    }

    // MARK: Internals

    private func makeSegments() -> [Segment] {
        var result: [Segment] = []
        for (index, file) in files.enumerated() where file.size > 0 {
            var offset: Int64 = 0
            while offset < file.size {
                let length = Int(min(Int64(NetConfig.segmentSize), file.size - offset))
                result.append(Segment(file: index, offset: offset, length: length))
                offset += Int64(length)
            }
        }
        return result
    }

    private func awaitCompletion(_ control: NWConnection) async throws -> CompleteMessage? {
        while true {
            let (type, body) = try await Wire.readFrame(control)
            switch type {
            case .complete:
                return (try? Wire.decode(CompleteMessage.self, body)) ?? CompleteMessage(savedToPhotos: 0, savedToFiles: files.count)
            case .cancel:
                markStopping()
                closeData()
                throw BarqError.cancelled
            default:
                continue
            }
        }
    }

    private func runWorkers(queue: SegmentQueue, streams: Int) async throws {
        if await queue.outstanding == 0 { return }
        await withTaskGroup(of: Void.self) { group in
            for index in 0..<streams {
                group.addTask { await self.worker(index, queue: queue) }
            }
        }
        if await queue.outstanding > 0 && !isStopping {
            // Every data connection gave up: the link is gone.
            control?.cancel()
            throw BarqError.connectionClosed
        }
    }

    private func worker(_ index: Int, queue: SegmentQueue) async {
        var failures = 0
        while !isStopping {
            if await queue.outstanding == 0 { return }
            let connection: NWConnection
            do {
                connection = try await openDataConnection(index)
            } catch {
                failures += 1
                if failures >= 4 { return }
                try? await Task.sleep(nanoseconds: 400_000_000)
                continue
            }
            let finished = await pump(connection, worker: index, queue: queue)
            connection.cancel()
            if finished { return }
            let lost = await queue.requeue(worker: index)
            progress.add(-Int(min(lost, Int64(Int.max))))
            failures += 1
            if failures >= 4 { return }
            try? await Task.sleep(nanoseconds: 300_000_000)
        }
    }

    private func openDataConnection(_ index: Int) async throws -> NWConnection {
        // Pin data connections to the same address and interface the control connection uses,
        // so all streams share the fastest path Network framework picked.
        var endpoint = peer.endpoint.endpoint
        let params = NetConfig.tcpParameters(peerToPeer: true)
        if let path = control?.currentPath, let remote = path.remoteEndpoint {
            endpoint = remote
            if let interface = path.availableInterfaces.first {
                params.requiredInterface = interface
            }
        }
        let connection = NWConnection(to: endpoint, using: params)
        track(connection)
        do {
            try await connection.startAndWait(queue: DispatchQueue(label: "barq.send.data.\(index)"), timeout: 10)
        } catch {
            // Fall back to resolving the service again.
            let fallback = NWConnection(to: peer.endpoint.endpoint, using: NetConfig.tcpParameters(peerToPeer: true))
            track(fallback)
            try await fallback.startAndWait(queue: DispatchQueue(label: "barq.send.data.\(index).b"), timeout: 10)
            try await fallback.sendData(Wire.frame(.dataHello, DataHelloMessage(sessionID: sessionID, stream: index)))
            return fallback
        }
        try await connection.sendData(Wire.frame(.dataHello, DataHelloMessage(sessionID: sessionID, stream: index)))
        return connection
    }

    /// Sends segments until the queue is drained and everything is acknowledged.
    /// Returns true on a clean finish, false if the connection failed.
    private func pump(_ connection: NWConnection, worker: Int, queue: SegmentQueue) async -> Bool {
        let ackReader = Task {
            while !Task.isCancelled {
                guard let record = try? await connection.receiveExactly(1 + DataRecord.ackSize) else { return }
                guard record[record.startIndex] == DataRecord.ack else { return }
                let file = Int(record.readBE(UInt32.self, at: 1))
                let offset = Int64(record.readBE(UInt64.self, at: 5))
                await queue.ack(worker: worker, file: file, offset: offset)
            }
        }
        defer { ackReader.cancel() }

        var handles: [Int: FileHandle] = [:]
        defer { handles.values.forEach { try? $0.close() } }

        do {
            while !isStopping {
                if await queue.inFlightCount(worker: worker) >= Self.maxInFlightPerWorker {
                    try await Task.sleep(nanoseconds: 2_000_000)
                    continue
                }
                if let segment = await queue.next(worker: worker) {
                    let handle: FileHandle
                    if let existing = handles[segment.file] {
                        handle = existing
                    } else {
                        handle = try FileHandle(forReadingFrom: files[segment.file].url)
                        handles[segment.file] = handle
                    }
                    try handle.seek(toOffset: UInt64(segment.offset))
                    try await connection.sendData(Wire.segmentHeader(fileIndex: segment.file, offset: segment.offset, length: segment.length))
                    var remaining = segment.length
                    while remaining > 0 {
                        let want = min(remaining, Self.sendChunk)
                        guard let chunk = try handle.read(upToCount: want), !chunk.isEmpty else {
                            throw BarqError.protocolError("file changed while sending")
                        }
                        try await connection.sendData(chunk)
                        remaining -= chunk.count
                        progress.add(chunk.count)
                    }
                } else if await queue.outstanding == 0 {
                    try await connection.sendData(Data([DataRecord.end]))
                    return true
                } else if await queue.inFlightCount(worker: worker) > 0 {
                    try await Task.sleep(nanoseconds: 5_000_000)
                } else {
                    // Nothing for this worker right now, but other workers may still fail and requeue.
                    try await Task.sleep(nanoseconds: 50_000_000)
                }
            }
            return false
        } catch {
            return false
        }
    }

    // MARK: Bookkeeping

    private var isStopping: Bool {
        lock.lock(); defer { lock.unlock() }
        return stopping
    }

    private func markStopping() {
        lock.lock(); stopping = true; lock.unlock()
    }

    private func track(_ connection: NWConnection) {
        lock.lock(); connections.append(connection); lock.unlock()
    }

    private func closeData() {
        lock.lock()
        let all = connections.filter { $0 !== control }
        lock.unlock()
        all.forEach { $0.cancel() }
    }

    private func closeAll() {
        lock.lock()
        stopping = true
        let all = connections
        lock.unlock()
        all.forEach { $0.cancel() }
    }

    private func mapError(_ error: Error, waitingForAnswer: Bool) -> Error {
        lock.lock(); let cancelledByUser = userCancelled; lock.unlock()
        if cancelledByUser { return BarqError.cancelled }
        if let barq = error as? BarqError {
            if case .connectionClosed = barq, waitingForAnswer { return BarqError.timeout }
            return barq
        }
        if waitingForAnswer { return BarqError.timeout }
        return BarqError.connectionClosed
    }
}
