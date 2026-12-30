#if DEBUG
import SwiftUI

/// Puts the app in a given state for screenshots: launch with `-demo <screen>`.
@MainActor
enum Demo {
    static var name: String? { UserDefaults.standard.string(forKey: "demo") }
    static var isOn: Bool { name != nil }
    /// Stops the moving picture this many seconds after "yes".
    static private(set) var clock: Double?

    /// Stops the splash at this moment: `-demo splash -splashClock 0.4`.
    static var splashClock: Double? {
        guard name == "splash" else { return nil }
        return UserDefaults.standard.double(forKey: "splashClock")
    }
    /// Which of the first pages: `-demo intro2`.
    static var page: Int? { name.flatMap { $0.hasPrefix("intro") ? Int($0.dropFirst(5)).map { $0 - 1 } : nil } }

    /// The phone's owner, then the people around.
    private static var names: [String] {
        switch Locale.current.language.languageCode?.identifier {
        case "ar": return ["مصطفى", "أحمد", "سارة", "يوسف", "ليلى"]
        case "es": return ["Lucía", "Mateo", "Sofía", "Diego", "Elena"]
        case "fr": return ["Emma", "Louis", "Chloé", "Hugo", "Inès"]
        case "de": return ["Emma", "Lukas", "Mia", "Jonas", "Lena"]
        case "pt": return ["Ana", "Pedro", "Júlia", "Lucas", "Beatriz"]
        case "tr": return ["Elif", "Mehmet", "Zeynep", "Kerem", "Ayşe"]
        case "ru": return ["Анна", "Иван", "Мария", "Дима", "Соня"]
        case "ja": return ["さくら", "はると", "ゆい", "そうた", "あおい"]
        case "ko": return ["지우", "민준", "서연", "도윤", "하은"]
        case "zh": return ["小雨", "小明", "思思", "浩然", "佳佳"]
        case "hi": return ["आरव", "प्रिया", "रोहन", "अनन्या", "कबीर"]
        default: return ["Emma", "Jack", "Mia", "Leo", "Zoe"]
        }
    }

    static func apply(to flow: Flow) {
        guard let name else { return }
        let settings = AppSettings.shared
        let names = names
        settings.deviceName = names[0]
        settings.onboarded = name != "welcome" && page == nil
        settings.sawIntro = page == nil
        let friend = names[1]
        let files = (1...12).map { OutgoingFile(demo: "IMG_\($0).HEIC", size: 200_000_000) }
        let peer = PeerDevice(id: "1", name: friend, endpoint: NWEndpointBox(endpoint: .hostPort(host: "127.0.0.1", port: 9)))
        var transfer = ActiveTransfer(direction: .sent, peerName: friend, isAndroid: false, fileCount: 12, totalBytes: 2_400_000_000, phase: .waiting)

        switch name {
        case "what": flow.go(.sendWhat)
        case "looking": flow.selection.showDemo(files); flow.go(.sendWho)
        case "who":
            flow.selection.showDemo(files)
            PeerService.shared.showDemo(names.dropFirst().enumerated().map { PeerDevice(id: "\($0.offset + 1)", name: $0.element, endpoint: peer.endpoint) })
            flow.go(.sendWho)
        case "receive": PeerService.shared.showDemo([]); flow.go(.receive)
        case "incoming":
            flow.go(.receive)
            TransferCenter.shared.incoming = IncomingRequest(id: "1", senderName: friend, files: files.map { OfferFile(name: $0.name, size: $0.size) }, totalBytes: 2_400_000_000)
        case "scan": flow.go(.android)
        case "joining": flow.go(.android); AndroidLink.shared.showDemo(.joining, name: names[2])
        case "web": WebShareCenter.shared.showDemo(); flow.go(.web)
        case "computer", "computerdirect", "computersaving", "computerdone":
            if name == "computersaving" { BackgroundActivity.shared.showDemo() }
            WebShareCenter.shared.showDemo(name); flow.go(.computer)
        case "linked": flow.go(.linked); AndroidLink.shared.showDemo(.linked, name: names[2])
        case "waiting":
            clock = 1
            transfer.delivered = true
            show(transfer)
        case "progress", "hint", "reconnecting", "getting", "leave", "away", "strike", "strikeget":
            clock = name.hasPrefix("strike") ? 0.12 : 3.62
            if name == "getting" || name == "strikeget" { transfer.direction = .received }
            transfer.phase = .transferring
            transfer.startedAt = Date()
            transfer.transferred = 1_512_000_000
            transfer.speed = name == "hint" ? 4_200_000 : 74_600_000
            transfer.suggestLeavingWiFi = name == "hint"
            transfer.reconnecting = name == "reconnecting" || name == "away"
            transfer.otherIsAway = name == "away"
            if name == "leave" {
                transfer.isLong = true
                (transfer.totalBytes, transfer.transferred) = (24_000_000_000, 15_120_000_000)
                BackgroundActivity.shared.showDemo()
            }
            show(transfer)
        case "reveal", "done", "sent":
            if name == "reveal" { clock = 6.35 }
            if name != "sent" { transfer.direction = .received }
            transfer.phase = .done
            transfer.startedAt = Date().addingTimeInterval(-32.2)
            transfer.finishedAt = Date()
            transfer.savedToPhotos = 12
            show(transfer)
        case "review1", "review2", "review3", "reviewcard":
            // On a simulator Apple's card always comes, so it can be looked at too.
            transfer.direction = name == "review2" ? .received : .sent
            transfer.phase = .done
            transfer.startedAt = Date().addingTimeInterval(-32.2)
            transfer.finishedAt = Date()
            transfer.savedToPhotos = name == "review2" ? 12 : 0
            show(transfer)
            if name == "reviewcard" {
                UserDefaults.standard.removeObject(forKey: "review")
                ReviewMoment.shared.transferDone(bytes: transfer.totalBytes, seconds: 32.2)
            } else {
                ReviewMoment.shared.showDemo((Int(name.suffix(1)) ?? 1) - 1)
            }
        case "computerreview":
            WebShareCenter.shared.showDemo("computerdone"); flow.go(.computer)
            DispatchQueue.main.asyncAfter(deadline: .now() + 2) { ReviewMoment.shared.showDemo(1) }
        case "settings": break
        case "move", "movesome": MovePlan.shared.showDemo(access: name == "move" ? .all : .some); flow.go(.move)
        case "moveask":
            flow.go(.receive)
            TransferCenter.shared.incoming = IncomingRequest(id: "1", senderName: friend, files: [], totalBytes: 0,
                move: MoveTag(id: "1", step: 0, items: 8526, before: 0, here: 0, units: 63_700_000_000, unitsBefore: 0, unitsHere: 0, last: false))
        case "moving", "moved", "movestopped":
            transfer.totalBytes = 63_700_000_000
            transfer.transferred = 40_100_000_000
            transfer.speed = 74_600_000
            transfer.fileCount = 8526
            transfer.move = ActiveTransfer.Move(items: 8526, done: 5371, fraction: 0.63)
            transfer.startedAt = Date().addingTimeInterval(-859)
            transfer.phase = name == "moving" ? .transferring : name == "moved" ? .done : .failed(BarqError.connectionClosed.errorDescription ?? "")
            if name == "moved" {
                transfer.finishedAt = Date()
                transfer.move?.left = 126
                transfer.move?.inCloud = 126
                transfer.fileCount = 8400
            }
            TransferCenter.shared.active = transfer
        case "failed":
            transfer.phase = .failed(BarqError.connectionClosed.errorDescription ?? "")
            TransferCenter.shared.active = transfer
        case "live": Task { await live(transfer) }
        default: break
        }
    }

    private static func show(_ transfer: ActiveTransfer) {
        var transfer = transfer
        transfer.withDots = true
        guard DotPipeline.isReady else {
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.1) { show(transfer) }
            return
        }
        TransferCenter.shared.active = transfer
        TransferCenter.shared.poster = Poster.sample
    }

    /// The whole thing in real time, first as the sender and then as the receiver, to film it.
    private static func live(_ start: ActiveTransfer) async {
        for direction in [TransferDirection.sent, .received] {
            var transfer = start
            transfer.id = UUID()
            transfer.direction = direction
            transfer.delivered = true
            transfer.withDots = true
            while !DotPipeline.isReady { try? await Task.sleep(nanoseconds: 100_000_000) }
            if direction == .sent {
                show(transfer)
                try? await Task.sleep(nanoseconds: 1_500_000_000)
            }
            transfer.phase = .transferring
            transfer.startedAt = Date()
            show(transfer)
            for step in 1...16 {
                try? await Task.sleep(nanoseconds: 250_000_000)
                transfer.speed = 74_600_000
                transfer.transferred = transfer.totalBytes / 16 * Int64(step)
                TransferCenter.shared.active = transfer
            }
            transfer.phase = .done
            transfer.finishedAt = transfer.startedAt!.addingTimeInterval(32.2)
            transfer.savedToPhotos = direction == .received ? 12 : 0
            TransferCenter.shared.active = transfer
            try? await Task.sleep(nanoseconds: 3_000_000_000)
        }
    }
}
#endif
