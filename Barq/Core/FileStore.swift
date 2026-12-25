import CoreLocation
import Foundation
import Photos
import UniformTypeIdentifiers

/// Where files live on disk.
///  - Documents/Received: what other devices sent (visible in the Files app under On My iPhone › Barq)
///  - Caches/Incoming/<session>: partial files while a transfer is running
///  - Caches/Outgoing/<batch>: copies of what the user picked to send
enum FileStore {
    static let fm = FileManager.default

    /// Tests point this at a temporary folder.
    static var testRoot: URL?

    static var documents: URL {
        testRoot ?? fm.urls(for: .documentDirectory, in: .userDomainMask)[0]
    }

    static var receivedFolder: URL {
        documents.appendingPathComponent("Received", isDirectory: true)
    }

    static var cachesFolder: URL {
        testRoot?.appendingPathComponent("Caches", isDirectory: true) ?? fm.urls(for: .cachesDirectory, in: .userDomainMask)[0]
    }

    static var incomingRoot: URL {
        cachesFolder.appendingPathComponent("Incoming", isDirectory: true)
    }

    static var outgoingRoot: URL {
        cachesFolder.appendingPathComponent("Outgoing", isDirectory: true)
    }

    static func prepare() {
        for dir in [receivedFolder, incomingRoot, outgoingRoot] {
            try? fm.createDirectory(at: dir, withIntermediateDirectories: true)
        }
    }

    /// Clears leftovers from previous launches (partial downloads, old outgoing copies).
    static func cleanCaches() {
        try? fm.removeItem(at: incomingRoot)
        try? fm.removeItem(at: outgoingRoot)
        prepare()
        // Files opened into the app from other apps land in Documents/Inbox.
        try? fm.removeItem(at: documents.appendingPathComponent("Inbox", isDirectory: true))
    }

    static func newFolder(in root: URL) -> URL {
        let url = root.appendingPathComponent(UUID().uuidString, isDirectory: true)
        try? fm.createDirectory(at: url, withIntermediateDirectories: true)
        return url
    }

    static func sanitize(_ name: String) -> String {
        var cleaned = name
            .replacingOccurrences(of: "/", with: "-")
            .replacingOccurrences(of: ":", with: "-")
            .replacingOccurrences(of: "\0", with: "")
            .trimmingCharacters(in: .whitespacesAndNewlines)
        while cleaned.hasPrefix(".") { cleaned.removeFirst() }
        if cleaned.isEmpty { cleaned = "File" }
        if cleaned.count > 200 {
            let ext = (cleaned as NSString).pathExtension
            let base = String((cleaned as NSString).deletingPathExtension.prefix(180))
            cleaned = ext.isEmpty ? base : base + "." + ext
        }
        return cleaned
    }

    /// Returns a URL inside `dir` that doesn't exist yet: "name.ext", "name 2.ext", …
    static func uniqueURL(in dir: URL, name: String) -> URL {
        let safe = sanitize(name)
        var candidate = dir.appendingPathComponent(safe)
        guard fm.fileExists(atPath: candidate.path) else { return candidate }
        let base = (safe as NSString).deletingPathExtension
        let ext = (safe as NSString).pathExtension
        var n = 2
        repeat {
            let next = ext.isEmpty ? "\(base) \(n)" : "\(base) \(n).\(ext)"
            candidate = dir.appendingPathComponent(next)
            n += 1
        } while fm.fileExists(atPath: candidate.path)
        return candidate
    }

    static func availableSpace() -> Int64 {
        let values = try? documents.resourceValues(forKeys: [.volumeAvailableCapacityForImportantUsageKey])
        return values?.volumeAvailableCapacityForImportantUsage ?? Int64.max
    }

    /// Copies (or moves) a file into a fresh outgoing folder so it stays available while sending.
    static func importForSending(_ source: URL, preferredName: String? = nil, move: Bool, into folder: URL) throws -> OutgoingFile {
        let name = sanitize(preferredName ?? source.lastPathComponent)
        // Some "files" (a Pages document, for example) are really folders. They travel as a zip.
        var isFolder: ObjCBool = false
        if fm.fileExists(atPath: source.path, isDirectory: &isFolder), isFolder.boolValue {
            let dest = uniqueURL(in: folder, name: name + ".zip")
            var problem: NSError?
            var copyError: Error?
            NSFileCoordinator().coordinate(readingItemAt: source, options: .forUploading, error: &problem) { zip in
                do { try fm.copyItem(at: zip, to: dest) } catch { copyError = error }
            }
            if let error = problem ?? copyError { throw error }
            return OutgoingFile(url: dest, name: dest.lastPathComponent)
        }
        let dest = uniqueURL(in: folder, name: name)
        if move {
            do {
                try fm.moveItem(at: source, to: dest)
            } catch {
                try fm.copyItem(at: source, to: dest)
            }
        } else {
            try fm.copyItem(at: source, to: dest)
        }
        return OutgoingFile(url: dest, name: dest.lastPathComponent)
    }

    struct FinalizeResult {
        var photos = 0
        var files = 0
        /// A file that arrived but could not be put in its place.
        var failed: String?
    }

    /// Creates the file at its final size, so parallel writers can fill any range.
    static func preallocate(_ url: URL, size: Int64) throws {
        guard fm.createFile(atPath: url.path, contents: nil) else { throw BarqError.fileProblem(url.lastPathComponent) }
        if size > 0 {
            let handle = try FileHandle(forWritingTo: url)
            try handle.truncate(atOffset: UInt64(size))
            try handle.close()
        }
    }

    /// Moves finished files to their destination: photos and videos to the Photos library
    /// (when the user allows it), everything else to Documents/Received.
    static func finalize(_ items: [(url: URL, name: String)]) async -> FinalizeResult {
        await finalize(items.map { [Arrived(url: $0.url, name: $0.name)] })
    }

    /// Each group is one item in Photos: a photo, a video, or a Live Photo with its two halves.
    static func finalize(_ groups: [[Arrived]]) async -> FinalizeResult {
        var result = FinalizeResult()
        let wantsPhotos = AppSettings.saveMediaToPhotos
        let media = groups.filter { $0.allSatisfy { FileKind.of(name: $0.name).isMedia } }
        var photosAllowed = false
        if wantsPhotos && !media.isEmpty {
            photosAllowed = await MediaSaver.ensureAuthorization()
        }

        var rest = groups.filter { !$0.allSatisfy { FileKind.of(name: $0.name).isMedia } }.flatMap { $0 }
        if photosAllowed {
            // Photos is much faster with one change for many items than with one change each.
            if await MediaSaver.save(media) {
                result.photos += media.reduce(0) { $0 + $1.count }
            } else {
                for group in media {
                    if await MediaSaver.save([group]) {
                        result.photos += group.count
                        continue
                    }
                    // Halves that Photos won't take together may be fine on their own.
                    for item in group {
                        if group.count > 1, await MediaSaver.save([[item.alone]]) { result.photos += 1 } else { rest.append(item) }
                    }
                }
            }
        } else {
            rest += media.flatMap { $0 }
        }
        // The person may have deleted this folder in the Files app.
        try? fm.createDirectory(at: receivedFolder, withIntermediateDirectories: true)
        for item in rest {
            let dest = uniqueURL(in: receivedFolder, name: item.name)
            if let date = item.info?.date {
                try? fm.setAttributes([.modificationDate: Date(timeIntervalSince1970: date)], ofItemAtPath: item.url.path)
            }
            do {
                try fm.moveItem(at: item.url, to: dest)
                result.files += 1
            } catch {
                if (try? fm.copyItem(at: item.url, to: dest)) != nil { result.files += 1 } else { result.failed = item.name }
            }
        }
        return result
    }
}

/// A file that has arrived completely and waits to be put in its place.
struct Arrived {
    let url: URL
    let name: String
    var info: PhotoInfo?

    var alone: Arrived {
        var info = info
        info?.role = nil
        info?.group = nil
        return Arrived(url: url, name: name, info: info)
    }
}

enum MediaSaver {
    #if DEBUG
    /// Plays a photo library that is busy with something else when the first photos arrive.
    private static var busy = UserDefaults.standard.double(forKey: "busyLibrary")
    #endif

    static func ensureAuthorization() async -> Bool {
        let status = PHPhotoLibrary.authorizationStatus(for: .addOnly)
        switch status {
        case .authorized, .limited:
            return true
        case .notDetermined:
            let granted = await PHPhotoLibrary.requestAuthorization(for: .addOnly)
            return granted == .authorized || granted == .limited
        default:
            return false
        }
    }

    /// Moves files into the Photos library, all or nothing. Returns false if Photos can't take
    /// them (unsupported format), in which case they are left where they were.
    static func save(_ groups: [[Arrived]]) async -> Bool {
        guard !groups.isEmpty else { return true }
        let single = groups.count == 1 && groups[0].count == 1
        let began = Date()
        func after() -> String { String(format: "%.1f s", Date().timeIntervalSince(began)) }
        // Written down when it starts too: a save that never ends would otherwise leave no trace.
        ConnectionLog.add("photos: saving \(groups.count)")
        #if DEBUG
        if busy > 0 {
            let seconds = busy
            busy = 0
            try? await Task.sleep(nanoseconds: UInt64(seconds * 1e9))
        }
        #endif
        do {
            try await PHPhotoLibrary.shared().performChanges {
                ConnectionLog.add("photos: library is listening after \(after())")
                for group in groups {
                    let request = PHAssetCreationRequest.forAsset()
                    // The place among the other photos, not today.
                    if let info = group.first?.info {
                        if let date = info.date { request.creationDate = Date(timeIntervalSince1970: date) }
                        if let lat = info.lat, let lon = info.lon { request.location = CLLocation(latitude: lat, longitude: lon) }
                        if info.fav == true { request.isFavorite = true }
                    }
                    for item in group {
                        let options = PHAssetResourceCreationOptions()
                        options.originalFilename = item.name
                        options.shouldMoveFile = single
                        request.addResource(with: kind(of: item), fileURL: item.url, options: options)
                    }
                }
            }
            ConnectionLog.add("photos: saved \(groups.count) in \(after())")
            if !single { groups.joined().forEach { try? FileManager.default.removeItem(at: $0.url) } }
            return true
        } catch {
            ConnectionLog.add("photos: not saved after \(after()), \((error as NSError).domain) \((error as NSError).code)")
            return false
        }
    }

    private static func kind(of item: Arrived) -> PHAssetResourceType {
        switch item.info?.role {
        case "paired": return .pairedVideo
        case "raw": return .alternatePhoto
        default: return FileKind.of(name: item.name) == .video ? .video : .photo
        }
    }
}

/// Saves finished files while the rest of the transfer is still running, a few at a time,
/// so there is no long wait at 100%.
actor Saver {
    private var waiting: [[Arrived]] = []
    private var running = false
    private let ledger: MoveLedger?
    private let onSaved: (FileStore.FinalizeResult) async -> Void

    /// With a ledger nothing is saved twice.
    init(ledger: MoveLedger? = nil, onSaved: @escaping (FileStore.FinalizeResult) async -> Void) {
        self.ledger = ledger
        self.onSaved = onSaved
    }

    func add(_ group: [Arrived]) async {
        waiting.append(group)
        guard !running else { return }
        running = true
        while !waiting.isEmpty {
            let batch = Array(waiting.prefix(25))
            waiting.removeFirst(batch.count)
            if let ledger { await onSaved(await ledger.save(batch)) } else { await onSaved(await FileStore.finalize(batch)) }
        }
        running = false
    }
}
