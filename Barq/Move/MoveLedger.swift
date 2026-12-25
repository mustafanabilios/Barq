import Foundation

/// Remembers which photos have already been moved to which phone, so that the next time only new ones go, and an
/// interrupted move carries on where it stopped. Only the photos' own ids are written down, and only on this phone.
final class MoveLedger {
    private let url: URL
    private let lock = NSLock()
    private var known: Set<String>

    init(phone id: String) {
        let safe = String(id.unicodeScalars.filter { CharacterSet.alphanumerics.contains($0) || $0 == "-" }.map(Character.init).prefix(80))
        url = Self.folder.appendingPathComponent("moved-\(safe).txt")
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
