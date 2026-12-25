import Foundation

/// Remembers which photos have already been moved to which phone, so that the next time only new ones go, and an
/// interrupted move carries on where it stopped. Only the photos' own ids are written down, and only on this phone.
///
/// The receiving phone keeps one too, about what it has saved from whom. When a move is broken off, the last photos may
/// have been saved without the old phone hearing about it. It sends them again, and they must not end up there twice.
final class MoveLedger {
    private let url: URL
    private let lock = NSLock()
    private var known: Set<String>
    private var saving: Task<Void, Never>?

    private static let shared = NSLock()
    private static var received: [String: MoveLedger] = [:]

    /// What has been saved here from that phone.
    static func received(from id: String) -> MoveLedger {
        shared.withLock {
            if let ledger = received[id] { return ledger }
            let ledger = MoveLedger(phone: id, name: "got")
            received[id] = ledger
            return ledger
        }
    }

    init(phone id: String, name: String = "moved") {
        let safe = String(id.unicodeScalars.filter { CharacterSet.alphanumerics.contains($0) || $0 == "-" }.map(Character.init).prefix(80))
        url = Self.folder.appendingPathComponent("\(name)-\(safe).txt")
        known = Set(((try? String(contentsOf: url, encoding: .utf8)) ?? "").split(separator: "\n").map(String.init))
    }

    static var folder: URL {
        let dir = FileStore.testRoot ?? FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        return dir
    }

    /// Something has been moved to some phone before.
    static var hasAny: Bool {
        ((try? FileManager.default.contentsOfDirectory(atPath: folder.path)) ?? []).contains { $0.hasPrefix("moved-") }
    }

    func has(_ id: String) -> Bool { lock.withLock { known.contains(id) } }

    /// Everything is wanted once more.
    func forget() {
        lock.withLock {
            known = []
            try? FileManager.default.removeItem(at: url)
        }
    }

    func forget(_ ids: [String]) {
        lock.withLock {
            let before = known.count
            known.subtract(ids)
            guard known.count < before else { return }
            try? Data(known.map { $0 + "\n" }.joined().utf8).write(to: url, options: .atomic)
        }
    }

    /// Saves what hasn't been saved before. One batch after the other, also across moves: Photos may still be busy with
    /// the last photos of a move that was broken off while the next one already brings them again.
    func save(_ groups: [[Arrived]]) async -> FileStore.FinalizeResult {
        let work = lock.withLock { () -> Task<FileStore.FinalizeResult, Never> in
            let earlier = saving
            let work = Task { () -> FileStore.FinalizeResult in
                await earlier?.value
                return await self.saveNow(groups)
            }
            saving = Task { _ = await work.value }
            return work
        }
        return await work.value
    }

    private func saveNow(_ groups: [[Arrived]]) async -> FileStore.FinalizeResult {
        var fresh: [[Arrived]] = []
        var here = 0
        for group in groups {
            if let id = group.first?.info?.id, has(id) {
                here += group.count
                group.forEach { try? FileManager.default.removeItem(at: $0.url) }
            } else {
                fresh.append(group)
            }
        }
        var result = await FileStore.finalize(fresh)
        if result.failed == nil { add(fresh.compactMap { $0.first?.info?.id }) }
        result.photos += here
        return result
    }

    func add(_ ids: [String]) {
        lock.withLock {
            let fresh = ids.filter { known.insert($0).inserted }
            guard !fresh.isEmpty else { return }
            let data = Data((fresh.joined(separator: "\n") + "\n").utf8)
            if let handle = try? FileHandle(forWritingTo: url) {
                _ = try? handle.seekToEnd()
                try? handle.write(contentsOf: data)
                try? handle.close()
            } else {
                try? data.write(to: url)
            }
        }
    }
}
