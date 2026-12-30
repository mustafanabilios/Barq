import Foundation
import Network
func autoreleasepool<T>(_ f: () throws -> T) rethrows -> T { try f() }
extension String { init(localized: String) { self = localized } }
enum BarqError: Error { case cancelled, connectionClosed, protocolError(String), noRoute }
final class OnceFlag { private let lock = NSLock(); private var fired = false; func fire() -> Bool { lock.lock(); defer { lock.unlock() }; if fired { return false }; fired = true; return true } }
final class ByteCounter { private let lock = NSLock(); private var v: Int64 = 0; func add(_ n: Int) { lock.lock(); v += Int64(n); lock.unlock() }; func set(_ n: Int64) { lock.lock(); v = n; lock.unlock() }; var value: Int64 { lock.lock(); defer { lock.unlock() }; return v } }
enum NetConfig { static let ioChunk = 1024 * 1024; static let sendAhead = 4 }
struct OutgoingFile { let id = UUID(); let url: URL; var name: String { url.lastPathComponent }; let size: Int64
    init(url: URL) { self.url = url; size = ((try? FileManager.default.attributesOfItem(atPath: url.path))?[.size] as? NSNumber)?.int64Value ?? 0 } }
enum FileKind { case media, other; static func of(name: String) -> FileKind { name.hasSuffix(".heic") ? .media : .other }; var isMedia: Bool { self == .media } }
enum FileStore {
    static var incomingRoot = URL(fileURLWithPath: CommandLine.arguments[2])
    static func newFolder(in root: URL) -> URL { let u = root.appendingPathComponent(UUID().uuidString); try? FileManager.default.createDirectory(at: u, withIntermediateDirectories: true); return u }
    static func availableSpace() -> Int64 { 20_000_000_000 }
    static func sanitize(_ s: String) -> String { s.replacingOccurrences(of: "/", with: "_") }
    static func uniqueURL(in f: URL, name: String) -> URL { f.appendingPathComponent(name) }
    static func preallocate(_ u: URL, size: Int64) throws { FileManager.default.createFile(atPath: u.path, contents: nil); truncate(u.path, Int(size)) }
    static func finalize(_ list: [(url: URL, name: String)]) async -> (photos: Int, failed: Error?) {
        let to = incomingRoot.appendingPathComponent("Received"); try? FileManager.default.createDirectory(at: to, withIntermediateDirectories: true)
        try? await Task.sleep(nanoseconds: 300_000_000)
        for f in list { let u = to.appendingPathComponent(f.name); try? FileManager.default.removeItem(at: u); try? FileManager.default.moveItem(at: f.url, to: u) }
        return (list.count, nil)
    }
}
extension NWConnection {
    func sendData(_ data: Data) async throws {
        try await withCheckedThrowingContinuation { (cont: CheckedContinuation<Void, Error>) in
            self.send(content: data, completion: .contentProcessed { error in if let error { cont.resume(throwing: error) } else { cont.resume() } })
        }
    }
    func receiveChunk(min: Int = 1, max: Int) async throws -> Data? {
        try await withCheckedThrowingContinuation { (cont: CheckedContinuation<Data?, Error>) in
            self.receive(minimumIncompleteLength: min, maximumLength: max) { data, _, isComplete, error in
                if let error { cont.resume(throwing: error) } else if let data, !data.isEmpty { cont.resume(returning: data) } else if isComplete { cont.resume(returning: nil) } else { cont.resume(returning: Data()) }
            }
        }
    }
}
extension NSLock { func withLock<R>(_ f: () throws -> R) rethrows -> R { lock(); defer { unlock() }; return try f() } }
