#if DEBUG
import SwiftUI

/// Puts the app in a given state for screenshots: launch with `-demo <screen>`.
@MainActor
enum Demo {
    static var name: String? { UserDefaults.standard.string(forKey: "demo") }
    static var isOn: Bool { name != nil }

    static func apply(to flow: Flow) {
        guard let name else { return }
        let settings = AppSettings.shared
        let arabic = Locale.current.language.languageCode?.identifier == "ar"
        settings.deviceName = arabic ? "مصطفى" : "Mustafa"
        settings.onboarded = name != "welcome"
        let friend = arabic ? "أحمد" : "Ahmad"
        let files = (1...12).map { OutgoingFile(demo: "IMG_\($0).HEIC", size: 28_400_000) }
        let peer = PeerDevice(id: "1", name: friend, endpoint: NWEndpointBox(endpoint: .hostPort(host: "127.0.0.1", port: 9)))
        var transfer = ActiveTransfer(direction: .sent, peerName: friend, isAndroid: false, fileCount: 12, totalBytes: 340_800_000, phase: .waiting)

        switch name {
        case "what": flow.go(.sendWhat)
        case "looking": flow.selection.showDemo(files); flow.go(.sendWho)
        case "who":
            flow.selection.showDemo(files)
            PeerService.shared.showDemo([peer, PeerDevice(id: "2", name: arabic ? "سارة" : "Sara", endpoint: peer.endpoint)])
            flow.go(.sendWho)
        case "receive": PeerService.shared.showDemo([]); flow.go(.receive)
        case "incoming":
            flow.go(.receive)
            TransferCenter.shared.incoming = IncomingRequest(id: "1", senderName: friend, files: files.map { OfferFile(name: $0.name, size: $0.size) }, totalBytes: 340_800_000)
        case "scan": flow.go(.android)
        case "joining": flow.go(.android); AndroidLink.shared.showDemo(.joining, name: "Galaxy S24")
        case "getapp": flow.go(.getAndroidApp)
        case "linked": flow.go(.linked); AndroidLink.shared.showDemo(.linked, name: "Galaxy S24")
        case "waiting": TransferCenter.shared.active = transfer
        case "progress", "hint", "reconnecting":
            transfer.phase = .transferring
            transfer.startedAt = Date()
            transfer.transferred = 218_000_000
            transfer.speed = 4_200_000
            if name != "hint" { transfer.speed = 41_300_000 }
            transfer.suggestLeavingWiFi = name == "hint"
            transfer.reconnecting = name == "reconnecting"
            TransferCenter.shared.active = transfer
        case "done":
            transfer.direction = .received
            transfer.phase = .done
            transfer.startedAt = Date().addingTimeInterval(-8)
            transfer.finishedAt = Date()
            transfer.savedToPhotos = 12
            TransferCenter.shared.active = transfer
        case "failed":
            transfer.phase = .failed(BarqError.connectionClosed.errorDescription ?? "")
            TransferCenter.shared.active = transfer
        default: break
        }
    }
}
#endif
