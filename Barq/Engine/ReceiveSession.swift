import Foundation
import Network

/// Tracks which segments are on disk, so retried segments are never counted twice.
actor ReceiveTracker {
    private var remaining: [Int64]
    private var done: [Set<Int64>]
    private var finished = false

    init(sizes: [Int64]) {
        remaining = sizes
        done = Array(repeating: [], count: sizes.count)
    }

    /// Returns true exactly once: when the last byte of the last file arrives.
    func segmentDone(file: Int, offset: Int64, length: Int) -> Bool {
        guard file < done.count, !done[file].contains(offset) else { return false }
        done[file].insert(offset)
        remaining[file] -= Int64(length)
        return checkFinished()
    }

    func checkFinished() -> Bool {
        guard !finished, remaining.allSatisfy({ $0 <= 0 }) else { return false }
        finished = true
        return true
    }
}

/// Receives one batch of files from another iPhone.
final class ReceiveSession {
    enum Event {
        case remoteCancelled
        case finished(FileStore.FinalizeResult)
        case failed(Error)
    }

    let offer: OfferMessage
    let control: NWConnection
    let progress = ByteCounter()
    let folder: URL
    private(set) var fileURLs: [URL] = []

    /// Called on an arbitrary thread.
    var onEvent: ((Event) -> Void)?

    private let lock = NSLock()
    private var dataConnections: [NWConnection] = []
    private var accepted = false
    private var ended = false
    private let tracker: ReceiveTracker

    init(offer: OfferMessage, control: NWConnection) {
        self.offer = offer
        self.control = control
        self.folder = FileStore.newFolder(in: FileStore.incomingRoot)
        self.tracker = ReceiveTracker(sizes: offer.files.map { $0.size })
    }

    var totalBytes: Int64 { offer.totalBytes }

    /// Watches the control connection from the moment the offer arrives.
    func startControlWatch() {
        Task {
            while true {
                do {
                    let (type, _) = try await Wire.readFrame(control)
                    if type == .cancel {
                        end(.remoteCancelled)
                        return
                    }
                } catch {
                    if !isEnded { end(isAccepted ? .failed(BarqError.connectionClosed) : .remoteCancelled) }
                    return
                }
            }
        }
    }

    func accept() async throws {
        var urls: [URL] = []
        for file in offer.files {
            let url = FileStore.uniqueURL(in: folder, name: file.name)
            try FileStore.preallocate(url, size: file.size)
            urls.append(url)
        }
        fileURLs = urls
        lock.lock(); accepted = true; lock.unlock()
        SessionRegistry.shared.register(self)
        try await control.sendData(Wire.frame(.accept, EmptyMessage()))
        // A batch of empty files is complete as soon as it's accepted.
        if await tracker.checkFinished() {
            await finish()
        }
    }

    func decline(_ reason: DeclineMessage.Reason) {
        guard let frame = try? Wire.frame(.decline, DeclineMessage(reason: reason)) else { control.cancel(); return }
        lock.lock(); ended = true; lock.unlock()
        control.send(content: frame, completion: .contentProcessed { [control] _ in
            control.cancelAfter(seconds: 1)
        })
        cleanup()
    }

    /// The user tapped Cancel on this device.
    func cancel() {
        guard !isEnded else { return }
        if let frame = try? Wire.frame(.cancel, EmptyMessage()) {
            control.send(content: frame, completion: .contentProcessed { [control] _ in
                control.cancelAfter(seconds: 1)
            })
        }
        lock.lock(); ended = true; lock.unlock()
        closeData()
        cleanup()
    }

    func attachData(_ connection: NWConnection) {
        lock.lock()
        let allowed = accepted && !ended
        if allowed { dataConnections.append(connection) }
        lock.unlock()
        guard allowed else { connection.cancel(); return }
        Task { await self.readLoop(connection) }
    }

    // MARK: Data path

    private func readLoop(_ connection: NWConnection) async {
        var handles: [Int: FileHandle] = [:]
        defer {
            handles.values.forEach { try? $0.close() }
            connection.cancel()
        }
        do {
            while !isEnded {
                let type = try await connection.receiveExactly(1)
                let kind = type[type.startIndex]
                if kind == DataRecord.end { return }
                guard kind == DataRecord.segment else { throw BarqError.protocolError("record \(kind)") }
                let header = try await connection.receiveExactly(DataRecord.segmentHeaderSize)
                let fileIndex = Int(header.readBE(UInt32.self, at: 0))
                let offset = Int64(header.readBE(UInt64.self, at: 4))
                let length = Int(header.readBE(UInt32.self, at: 12))
                guard fileIndex < offer.files.count,
                      length > 0, length <= 64 * 1024 * 1024,
                      offset >= 0, offset + Int64(length) <= offer.files[fileIndex].size else {
                    throw BarqError.protocolError("segment bounds")
                }
                let handle: FileHandle
                if let existing = handles[fileIndex] {
                    handle = existing
                } else {
                    handle = try FileHandle(forWritingTo: fileURLs[fileIndex])
                    handles[fileIndex] = handle
                }
                try handle.seek(toOffset: UInt64(offset))
                var remaining = length
                while remaining > 0 {
                    guard let chunk = try await connection.receiveChunk(max: min(remaining, NetConfig.ioChunk)) else {
                        throw BarqError.connectionClosed
                    }
                    if chunk.isEmpty { continue }
                    try handle.write(contentsOf: chunk)
                    remaining -= chunk.count
                    progress.add(chunk.count)
                }
                try await connection.sendData(Wire.ack(fileIndex: fileIndex, offset: offset))
                if await tracker.segmentDone(file: fileIndex, offset: offset, length: length) {
                    handles.values.forEach { try? $0.close() }
                    handles.removeAll()
                    await finish()
                    return
                }
            }
        } catch {
            // A broken data connection is not fatal: the sender re-sends unacknowledged segments.
        }
    }

    private func finish() async {
        guard !isEnded else { return }
        let items = zip(fileURLs, offer.files).map { (url: $0.0, name: $0.1.name) }
        let result = await FileStore.finalize(items)
        if let frame = try? Wire.frame(.complete, CompleteMessage(savedToPhotos: result.photos, savedToFiles: result.files)) {
            try? await control.sendData(frame)
        }
        control.cancelAfter(seconds: 2)
        end(.finished(result))
    }

    // MARK: Bookkeeping

    private var isEnded: Bool {
        lock.lock(); defer { lock.unlock() }
        return ended
    }

    private var isAccepted: Bool {
        lock.lock(); defer { lock.unlock() }
        return accepted
    }

    private func end(_ event: Event) {
        lock.lock()
        let alreadyEnded = ended
        ended = true
        lock.unlock()
        // `finished` may arrive after `ended` was set by finish(); everything else only once.
        if alreadyEnded {
            if case .finished = event {} else { return }
        }
        if case .finished = event {} else {
            closeData()
            control.cancel()
        }
        cleanup()
        onEvent?(event)
        onEvent = nil
    }

    private func closeData() {
        lock.lock()
        let all = dataConnections
        dataConnections.removeAll()
        lock.unlock()
        all.forEach { $0.cancel() }
    }

    private func cleanup() {
        SessionRegistry.shared.remove(offer.sessionID)
        DispatchQueue.global().asyncAfter(deadline: .now() + 3) { [folder] in
            try? FileManager.default.removeItem(at: folder)
        }
    }
}

extension NWConnection {
    func cancelAfter(seconds: Double) {
        DispatchQueue.global().asyncAfter(deadline: .now() + seconds) { self.cancel() }
    }
}

/// Lets data connections find the transfer they belong to.
final class SessionRegistry {
    static let shared = SessionRegistry()
    private let lock = NSLock()
    private var sessions: [String: ReceiveSession] = [:]

    func register(_ session: ReceiveSession) {
        lock.lock(); sessions[session.offer.sessionID] = session; lock.unlock()
    }

    func remove(_ id: String) {
        lock.lock(); sessions[id] = nil; lock.unlock()
    }

    func session(_ id: String) -> ReceiveSession? {
        lock.lock(); defer { lock.unlock() }
        return sessions[id]
    }
}
