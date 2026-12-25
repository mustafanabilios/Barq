import Foundation
import Network

/// A part of a move, ready to be sent.
struct MoveBatch {
    var files: [OutgoingFile]
    /// Which photos these are, to remember that they have been moved.
    var ids: [String]
    var items: Int
    var units: Int64
    /// Holds the copies made for sending. Deleted afterwards.
    var folder: URL?
}

/// Whatever has many things to give, one batch at a time.
protocol MoveSource: AnyObject {
    var items: Int { get }
    /// Estimated bytes of everything.
    var units: Int64 { get }
    /// The next batch, or nil when there is nothing more.
    func next() async -> MoveBatch?
    /// How many couldn't be read. Final once `next` has returned nil.
    var left: Int { get }
}

/// Moves everything a source has to another phone.
///
/// It is a chain of ordinary transfers. While one batch travels, the next is being read from the library, and as soon
/// as its last byte has arrived the next one leaves, without waiting until the other phone has filed the photos away.
/// So the radio never rests, and neither phone needs room for more than a few batches.
final class MoveSender {
    struct Snapshot {
        var fraction = 0.0
        var items = 0
        var bytes: Int64 = 0
    }

    let id = UUID().uuidString
    let source: MoveSource
    /// Also what is already there.
    var again = false
    var onStatus: ((SendSession.Status) -> Void)?
    /// These have been saved on the other phone.
    var onSaved: (([String]) -> Void)?
    var lookAgain: (() async -> PeerDevice?)?

    private let target: SendSession.Target
    private let senderID: String
    private let senderName: String

    private let lock = NSLock()
    private var cancelled = false
    /// The other person has said yes.
    private var welcome = false
    private var failure: Error?
    private var open: [SendSession] = []
    private var current: (session: SendSession, tag: MoveTag)?
    private var finishedBytes: Int64 = 0
    private var address: (endpoint: NWEndpoint, interface: NWInterface?)?
    private var best = Snapshot()

    init(_ source: MoveSource, to target: SendSession.Target, senderID: String, senderName: String) {
        self.source = source
        self.target = target
        self.senderID = senderID
        self.senderName = senderName
    }

    /// How far it is. Never goes backwards.
    var snapshot: Snapshot {
        lock.withLock {
            guard let (session, tag) = current else { return best }
            let part = session.totalBytes > 0 ? Double(max(0, session.progress.value)) / Double(session.totalBytes) : 0
            best.fraction = max(best.fraction, tag.fraction(part))
            best.items = max(best.items, tag.itemsDone(part))
            best.bytes = max(best.bytes, finishedBytes + open.reduce(0) { $0 + max(0, $1.progress.value) })
            return best
        }
    }

    /// Everything sent so far is on the other phone, but not in its photo library yet.
    var isSaving: Bool {
        lock.withLock {
            let full = open.filter { $0.totalBytes > 0 }
            return !full.isEmpty && full.allSatisfy { $0.progress.value >= $0.totalBytes }
        }
    }

    func cancel() {
        let sessions = lock.withLock { () -> [SendSession] in
            cancelled = true
            return open
        }
        sessions.forEach { $0.cancel() }
    }

    /// Returns how many stayed behind.
    func run() async throws -> Int {
        let kitchen = Kitchen(source)
        kitchen.start()
        defer { kitchen.stop() }
        var saving: Task<Void, Error>?
        do {
            var step = 0
            var before = 0
            var unitsBefore: Int64 = 0
            func tag(_ batch: MoveBatch? = nil, last: Bool = false) -> MoveTag {
                defer { step += 1 }
                return MoveTag(id: id, step: step, items: source.items, before: before, here: batch?.items ?? 0, units: source.units,
                               unitsBefore: unitsBefore, unitsHere: batch?.units ?? 0, last: last, left: last ? source.left : nil, again: again ? true : nil)
            }
            // The question comes first, and photos are being read while the other person thinks about it.
            try await transfer([], tag())
            lock.withLock { welcome = true }
            while true {
                switch await kitchen.next(within: 20) {
                case .nothingYet:
                    // Large videos can take a while to read. A sign of life, so the other phone doesn't give up.
                    try await saving?.value
                    saving = nil
                    try await transfer([], tag())
                case .batch(let batch):
                    let label = tag(batch)
                    before += batch.items
                    unitsBefore += batch.units
                    guard !batch.files.isEmpty else {
                        if let folder = batch.folder { try? FileManager.default.removeItem(at: folder) }
                        continue
                    }
                    let arrived = Gate()
                    let earlier = saving
                    let sending = Task {
                        defer {
                            arrived.open()
                            if let folder = batch.folder { try? FileManager.default.removeItem(at: folder) }
                        }
                        do {
                            try await self.transfer(batch.files, label) { arrived.open() }
                        } catch {
                            self.lock.withLock { self.failure = self.failure ?? error }
                            throw error
                        }
                        self.onSaved?(batch.ids)
                    }
                    saving = sending
                    // At most one batch is being filed away over there while the next one travels.
                    try await earlier?.value
                    await arrived.wait()
                    if let failure = lock.withLock({ failure }) { throw failure }
                case .finished:
                    try await saving?.value
                    saving = nil
                    try await transfer([], tag(last: true))
                    lock.withLock {
                        best.fraction = 1
                        best.items = source.items - source.left
                        best.bytes = finishedBytes
                        current = nil
                    }
                    return source.left
                }
                if isCancelled { throw BarqError.cancelled }
            }
        } catch {
            cancelOpen()
            _ = try? await saving?.value
            // Once the move was welcome, "no" means that the other person stopped it.
            if case BarqError.declined = error, lock.withLock({ welcome }) { throw BarqError.remoteCancelled }
            throw error
        }
    }

    private var isCancelled: Bool { lock.withLock { cancelled } }

    private func cancelOpen() { lock.withLock { open }.forEach { $0.cancel() } }

    private func transfer(_ files: [OutgoingFile], _ tag: MoveTag, delivered: (() -> Void)? = nil) async throws {
        let session = SendSession(files: files, to: target, senderID: senderID, senderName: senderName, move: tag)
        session.onDelivered = delivered
        session.lookAgain = lookAgain
        session.onStatus = { [weak self] in self?.onStatus?($0) }
        let go = lock.withLock { () -> Bool in
            guard !cancelled else { return false }
            session.lastAddress = address
            open.append(session)
            if !files.isEmpty { current = (session, tag) }
            return true
        }
        guard go else { throw BarqError.cancelled }
        defer {
            lock.withLock {
                open.removeAll { $0 === session }
                finishedBytes += max(0, session.progress.value)
            }
        }
        _ = try await session.run()
        lock.withLock { address = session.lastAddress ?? address }
    }
}

/// Opens once and lets everybody through, now and later.
final class Gate {
    private let lock = NSLock()
    private var isOpen = false
    private var waiting: [CheckedContinuation<Void, Never>] = []

    func open() {
        let all = lock.withLock { () -> [CheckedContinuation<Void, Never>] in
            isOpen = true
            defer { waiting = [] }
            return waiting
        }
        all.forEach { $0.resume() }
    }

    func wait() async {
        await withCheckedContinuation { cont in
            let through = lock.withLock { () -> Bool in
                if !isOpen { waiting.append(cont) }
                return isOpen
            }
            if through { cont.resume() }
        }
    }
}

/// Reads one batch ahead, so that the radio never waits for the library.
private final class Kitchen {
    enum Serving {
        case batch(MoveBatch)
        case nothingYet
        case finished
    }

    private let source: MoveSource
    private let lock = NSLock()
    private var ready: [MoveBatch] = []
    private var done = false
    private var stopped = false
    private var work: Task<Void, Never>?

    init(_ source: MoveSource) { self.source = source }

    func start() {
        work = Task.detached(priority: .userInitiated) {
            while !self.lock.withLock({ self.stopped }) {
                if self.lock.withLock({ !self.ready.isEmpty }) {
                    try? await Task.sleep(nanoseconds: 20_000_000)
                    continue
                }
                guard let batch = await self.source.next() else {
                    self.lock.withLock { self.done = true }
                    return
                }
                let wanted = self.lock.withLock { () -> Bool in
                    if !self.stopped { self.ready.append(batch) }
                    return !self.stopped
                }
                if !wanted, let folder = batch.folder { try? FileManager.default.removeItem(at: folder) }
            }
        }
    }

    func next(within seconds: Double) async -> Serving {
        let end = Date().addingTimeInterval(seconds)
        while Date() < end {
            let (batch, finished) = lock.withLock { (ready.isEmpty ? nil : ready.removeFirst(), done) }
            if let batch { return .batch(batch) }
            if finished { return .finished }
            try? await Task.sleep(nanoseconds: 15_000_000)
        }
        return .nothingYet
    }

    func stop() {
        let left = lock.withLock { () -> [MoveBatch] in
            stopped = true
            defer { ready = [] }
            return ready
        }
        left.compactMap(\.folder).forEach { try? FileManager.default.removeItem(at: $0) }
    }
}
