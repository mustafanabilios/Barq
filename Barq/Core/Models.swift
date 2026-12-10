import Foundation
import UniformTypeIdentifiers

/// A file prepared for sending. The URL always points to a local file the app owns
/// (a copy in the outgoing cache), so it stays readable for the whole transfer.
struct OutgoingFile: Identifiable, Hashable {
    let id: UUID
    let url: URL
    let name: String
    let size: Int64

    init(url: URL, name: String? = nil) {
        self.id = UUID()
        self.url = url
        self.name = name ?? url.lastPathComponent
        let attrs = try? FileManager.default.attributesOfItem(atPath: url.path)
        self.size = (attrs?[.size] as? NSNumber)?.int64Value ?? 0
    }

    var isMedia: Bool { FileKind.of(name: name).isMedia }
}

/// A nearby iPhone running Barq, found over Bonjour (Wi-Fi or the direct peer-to-peer link).
struct PeerDevice: Identifiable, Hashable {
    let id: String          // the remote device's stable id (from TXT record)
    let name: String        // display name chosen by the remote user
    let endpoint: NWEndpointBox

    static func == (lhs: PeerDevice, rhs: PeerDevice) -> Bool { lhs.id == rhs.id && lhs.name == rhs.name }
    func hash(into hasher: inout Hasher) { hasher.combine(id); hasher.combine(name) }
}

enum TransferDirection: String, Codable {
    case sent
    case received
}

enum TransferChannel: String, Codable {
    case iphone
    case browser
}

/// One line in the history list.
struct TransferRecord: Identifiable, Codable, Hashable {
    var id = UUID()
    var date = Date()
    var direction: TransferDirection
    var channel: TransferChannel
    var peerName: String
    var fileCount: Int
    var totalBytes: Int64
    var seconds: Double
    var savedToPhotos: Int = 0
    var savedToFiles: Int = 0
    var succeeded: Bool = true

    var averageSpeed: Double { seconds > 0 ? Double(totalBytes) / seconds : 0 }
}

/// Simple classification used for icons and for deciding what goes to Photos.
enum FileKind {
    case image, video, audio, pdf, archive, document, other

    static func of(name: String) -> FileKind {
        let ext = (name as NSString).pathExtension.lowercased()
        guard let type = UTType(filenameExtension: ext) else { return .other }
        if type.conforms(to: .image) { return .image }
        if type.conforms(to: .movie) || type.conforms(to: .video) { return .video }
        if type.conforms(to: .audio) { return .audio }
        if type.conforms(to: .pdf) { return .pdf }
        if type.conforms(to: .archive) { return .archive }
        if type.conforms(to: .text) || type.conforms(to: .presentation) || type.conforms(to: .spreadsheet) { return .document }
        return .other
    }

    var isMedia: Bool { self == .image || self == .video }

    var symbol: String {
        switch self {
        case .image: return "photo"
        case .video: return "video"
        case .audio: return "waveform"
        case .pdf: return "doc.richtext"
        case .archive: return "archivebox"
        case .document: return "doc.text"
        case .other: return "doc"
        }
    }
}

enum Format {
    static func bytes(_ value: Int64) -> String {
        ByteCountFormatter.string(fromByteCount: max(0, value), countStyle: .file)
    }

    static func speed(_ bytesPerSecond: Double) -> String {
        guard bytesPerSecond.isFinite, bytesPerSecond > 0 else { return "0 MB/s" }
        let mb = bytesPerSecond / 1_000_000
        if mb >= 100 { return String(format: "%.0f MB/s", mb) }
        if mb >= 1 { return String(format: "%.1f MB/s", mb) }
        return String(format: "%.0f KB/s", bytesPerSecond / 1_000)
    }

    static func duration(_ seconds: Double) -> String {
        guard seconds.isFinite, seconds >= 0 else { return "—" }
        let s = Int(seconds.rounded())
        if s < 60 { return "\(s)s" }
        if s < 3600 { return String(format: "%dm %02ds", s / 60, s % 60) }
        return String(format: "%dh %02dm", s / 3600, (s % 3600) / 60)
    }
}

enum BarqError: LocalizedError {
    case connectionClosed
    case timeout
    case cancelled
    case declined
    case busy
    case notEnoughSpace
    case protocolError(String)
    case noRoute

    var errorDescription: String? {
        switch self {
        case .connectionClosed: return String(localized: "The connection was closed.")
        case .timeout: return String(localized: "The other device didn’t respond in time.")
        case .cancelled: return String(localized: "The transfer was cancelled.")
        case .declined: return String(localized: "The other device declined.")
        case .busy: return String(localized: "The other device is busy with another transfer.")
        case .notEnoughSpace: return String(localized: "The other device doesn’t have enough free space.")
        case .protocolError(let detail): return String(localized: "Unexpected data from the other device.") + " (\(detail))"
        case .noRoute: return String(localized: "Couldn’t reach the other device. Keep both phones close with Wi‑Fi on.")
        }
    }
}
