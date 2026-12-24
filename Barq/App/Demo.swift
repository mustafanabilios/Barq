#if DEBUG
import SwiftUI
import UIKit

/// Puts the app in a given state for screenshots: launch with `-demo <screen>`.
@MainActor
enum Demo {
    static var name: String? { UserDefaults.standard.string(forKey: "demo") }
    static var isOn: Bool { name != nil }
    /// Stops the moving picture this many seconds after "yes".
    static private(set) var clock: Double?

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
        settings.onboarded = name != "welcome"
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
        case "linked": flow.go(.linked); AndroidLink.shared.showDemo(.linked, name: names[2])
        case "waiting":
            clock = 1
            transfer.delivered = true
            show(transfer)
        case "progress", "hint", "reconnecting", "getting", "strike", "strikeget":
            clock = name.hasPrefix("strike") ? 0.12 : 3.62
            if name == "getting" || name == "strikeget" { transfer.direction = .received }
            transfer.phase = .transferring
            transfer.startedAt = Date()
            transfer.transferred = 1_512_000_000
            transfer.speed = name == "hint" ? 4_200_000 : 74_600_000
            transfer.suggestLeavingWiFi = name == "hint"
            transfer.reconnecting = name == "reconnecting"
            show(transfer)
        case "reveal", "done", "sent":
            if name == "reveal" { clock = 6.35 }
            if name != "sent" { transfer.direction = .received }
            transfer.phase = .done
            transfer.startedAt = Date().addingTimeInterval(-32.2)
            transfer.finishedAt = Date()
            transfer.savedToPhotos = 12
            show(transfer)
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
        TransferCenter.shared.poster = Poster(image: art)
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

    /// A child with a kite at sunset, drawn here so that no real photo is needed.
    static var art: UIImage {
        let format = UIGraphicsImageRendererFormat()
        format.scale = 1
        format.opaque = true
        return UIGraphicsImageRenderer(size: Poster.size, format: format).image { renderer in
            let g = renderer.cgContext
            g.scaleBy(x: Poster.size.width / 576, y: Poster.size.height / 720)
            func color(_ hex: UInt32) -> CGColor {
                UIColor(red: CGFloat(hex >> 16 & 255) / 255, green: CGFloat(hex >> 8 & 255) / 255, blue: CGFloat(hex & 255) / 255, alpha: 1).cgColor
            }
            func gradient(_ colors: [UInt32], _ stops: [CGFloat], from: CGFloat, to: CGFloat) {
                g.saveGState()
                g.clip(to: CGRect(x: 0, y: from, width: 576, height: to - from))
                let shades = CGGradient(colorsSpace: CGColorSpace(name: CGColorSpace.sRGB), colors: colors.map(color) as CFArray, locations: stops)!
                g.drawLinearGradient(shades, start: CGPoint(x: 0, y: from), end: CGPoint(x: 0, y: to), options: [])
                g.restoreGState()
            }
            func fill(_ hex: UInt32, _ points: [(CGFloat, CGFloat)]) {
                g.setFillColor(color(hex))
                g.addLines(between: points.map { CGPoint(x: $0.0, y: $0.1) })
                g.fillPath()
            }
            func disc(_ hex: UInt32, _ x: CGFloat, _ y: CGFloat, _ radius: CGFloat) {
                g.setFillColor(color(hex))
                g.fillEllipse(in: CGRect(x: x - radius, y: y - radius, width: radius * 2, height: radius * 2))
            }
            gradient([0x1b3a78, 0xd9647a, 0xffb35c, 0xffe2a0], [0, 0.45, 0.85, 1], from: 0, to: 462)
            disc(0xfff6d8, 395, 402, 64)
            gradient([0xe58a5e, 0x3f6f97, 0x12325c], [0, 0.3, 1], from: 462, to: 720)
            g.setFillColor(color(0xffeebd))
            for i in 0..<9 {
                let width = 100 - CGFloat(i) * 8
                g.fill(CGRect(x: 395 - width / 2 + (i % 2 == 1 ? 14 : -10), y: 476 + CGFloat(i) * 17, width: width, height: 6))
            }
            let night: UInt32 = 0x0d1a30
            g.setFillColor(color(night))
            g.move(to: CGPoint(x: 0, y: 640))
            g.addCurve(to: CGPoint(x: 400, y: 664), control1: CGPoint(x: 140, y: 596), control2: CGPoint(x: 250, y: 650))
            g.addLine(to: CGPoint(x: 576, y: 684)); g.addLine(to: CGPoint(x: 576, y: 720)); g.addLine(to: CGPoint(x: 0, y: 720))
            g.fillPath()
            disc(night, 128, 520, 19)
            fill(night, [(108, 545), (150, 545), (154, 600), (146, 662), (131, 662), (129, 606), (120, 662), (104, 662), (103, 600)])
            g.setStrokeColor(color(night)); g.setLineCap(.round)
            g.setLineWidth(11); g.move(to: CGPoint(x: 143, y: 552)); g.addLine(to: CGPoint(x: 184, y: 512)); g.strokePath()
            g.setLineWidth(2.5); g.move(to: CGPoint(x: 184, y: 512)); g.addQuadCurve(to: CGPoint(x: 318, y: 250), control: CGPoint(x: 300, y: 410)); g.strokePath()
            g.setStrokeColor(color(0xffffff)); g.setLineWidth(7); g.move(to: CGPoint(x: 292, y: 262))
            g.addCurve(to: CGPoint(x: 262, y: 372), control1: CGPoint(x: 250, y: 300), control2: CGPoint(x: 300, y: 330)); g.strokePath()
            g.translateBy(x: 320, y: 170); g.rotate(by: 0.3)
            fill(0xffffff, [(0, -18), (78, -18), (0, 96)])
            fill(0xff5a36, [(0, -118), (78, -18), (0, -18)])
            fill(0xffd23f, [(0, -118), (-78, -18), (0, -18)])
            fill(0x2f7de1, [(0, 96), (-78, -18), (0, -18)])
        }
    }
}
#endif
