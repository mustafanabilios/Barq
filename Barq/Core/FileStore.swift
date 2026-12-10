import Foundation
import Photos
import UniformTypeIdentifiers

/// Where files live on disk.
///  - Documents/Received: what other devices sent (visible in the Files app under On My iPhone › Barq)
///  - Caches/Incoming/<session>: partial files while a transfer is running
///  - Caches/Outgoing/<batch>: copies of what the user picked to send
enum FileStore {
    static let fm = FileManager.default

    static var documents: URL {
        fm.urls(for: .documentDirectory, in: .userDomainMask)[0]
    }

    static var receivedFolder: URL {
        documents.appendingPathComponent("Received", isDirectory: true)
    }

    static var cachesFolder: URL {
        fm.urls(for: .cachesDirectory, in: .userDomainMask)[0]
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

    /// Creates a sparse file of the final size so parallel writers can fill any range.
    static func preallocate(_ url: URL, size: Int64) throws {
        fm.createFile(atPath: url.path, contents: nil)
        if size > 0 {
            let handle = try FileHandle(forWritingTo: url)
            try handle.truncate(atOffset: UInt64(size))
            try handle.close()
        }
    }

    struct FinalizeResult {
        var photos = 0
        var files = 0
    }

    /// Moves finished files to their destination: photos and videos to the Photos library
    /// (when the user allows it), everything else to Documents/Received.
    static func finalize(_ items: [(url: URL, name: String)]) async -> FinalizeResult {
        var result = FinalizeResult()
        let wantsPhotos = AppSettings.saveMediaToPhotos
        let media = items.filter { FileKind.of(name: $0.name).isMedia }
        var photosAllowed = false
        if wantsPhotos && !media.isEmpty {
            photosAllowed = await MediaSaver.ensureAuthorization()
        }

        for item in items {
            let kind = FileKind.of(name: item.name)
            if photosAllowed, kind.isMedia, await MediaSaver.save(item.url, name: item.name, kind: kind) {
                result.photos += 1
                continue
            }
            let dest = uniqueURL(in: receivedFolder, name: item.name)
            do {
                try fm.moveItem(at: item.url, to: dest)
                result.files += 1
            } catch {
                try? fm.copyItem(at: item.url, to: dest)
                result.files += 1
            }
        }
        return result
    }
}

enum MediaSaver {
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

    /// Moves the file into the Photos library. Returns false if Photos can't take it
    /// (unsupported format), in which case the file is left where it was.
    static func save(_ url: URL, name: String, kind: FileKind) async -> Bool {
        do {
            try await PHPhotoLibrary.shared().performChanges {
                let request = PHAssetCreationRequest.forAsset()
                let options = PHAssetResourceCreationOptions()
                options.originalFilename = name
                options.shouldMoveFile = true
                request.addResource(with: kind == .video ? .video : .photo, fileURL: url, options: options)
            }
            return true
        } catch {
            return false
        }
    }
}
