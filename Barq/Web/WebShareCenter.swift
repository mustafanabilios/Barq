import Foundation
import UIKit

/// UI-facing state for sharing with Android and other browsers.
@MainActor
final class WebShareCenter: ObservableObject {
    static let shared = WebShareCenter()

    enum Status: Equatable {
        case stopped
        case starting
        case running
        case failed(String)
    }

    @Published private(set) var status: Status = .stopped
    @Published private(set) var address: String?
    @Published private(set) var url: URL?
    /// Short enough to type on a computer that can't scan.
    @Published private(set) var typedAddress: String?
    /// barq.local/1234, when this network lets the iPhone have a name.
    @Published private(set) var typedName: String?
    /// The computer hangs on this iPhone itself, by cable or hotspot.
    @Published private(set) var isDirectLink = false
    @Published private(set) var delivery: WebDelivery?
    /// What the page measured, in bytes per second.
    @Published private(set) var linkSpeed: Double = 0
    @Published private(set) var offered: [OutgoingFile] = []
    @Published private(set) var uploads: [WebUpload] = []
    @Published private(set) var pending: WebClient?
    @Published private(set) var clients: [WebClient] = []
    @Published private(set) var receiveSpeed: Double = 0
    @Published private(set) var sendSpeed: Double = 0

    private var server: WebServer?
    private let localName = LocalName()
    private var hasName = false
    private var nameFor = ""
    private var ticker: Timer?
    private var upMeter = SpeedMeter()
    private var downMeter = SpeedMeter()
    private var startedAt = Date()
    private var lastUploadBytes: Int64 = 0
    private var lastDownloadBytes: Int64 = 0
    private var activeSince: Date?
    private var tickCount = 0
    /// Barq has asked iOS to keep it running for what the computer is doing.
    private var isKept = false
    /// To tell when something is finished: what was finished before, and since when something moves.
    private var finished = 0
    private var busy: (since: Date, bytes: Int64)?
    private var idleTicks = 0
    private var keptBase: Int64 = 0
    private var keptSeen: (bytes: Int64, at: Date) = (0, Date())
    /// The person left before the computer began. It gets a moment to begin.
    private var keepUntil: Date?

    private init() {}

    func start() {
        guard server == nil else { refreshAddress(); return }
        let server = WebServer(deviceName: AppSettings.shared.displayName)
        self.server = server
        server.setOffered(offered)
        status = .starting
        startedAt = Date()
        upMeter.reset()
        downMeter.reset()
        Task {
            do {
                _ = try await server.start()
                guard self.server === server else { return }
                self.status = .running
                self.refreshAddress()
                self.startTicker()
            } catch {
                guard self.server === server else { return }
                self.status = .failed(String(localized: "Couldn’t start sharing. Try again."))
                self.server = nil
            }
        }
    }

    func stop() {
        ticker?.invalidate()
        ticker = nil
        letGo(success: false)
        keepUntil = nil
        if let server {
            recordHistory(server.snapshot())
            server.stop()
        }
        server = nil
        status = .stopped
        url = nil
        typedAddress = nil
        typedName = nil
        (hasName, nameFor) = (false, "")
        localName.stop()
        isDirectLink = false
        delivery = nil
        linkSpeed = 0
        address = nil
        pending = nil
        clients = []
        uploads = []
        receiveSpeed = 0
        sendSpeed = 0
        let folders = Set(offered.map { $0.url.deletingLastPathComponent() })
        for folder in folders where folder.path.hasPrefix(FileStore.outgoingRoot.path) {
            try? FileManager.default.removeItem(at: folder)
        }
        offered = []
    }

    /// A computer is connected, so this iPhone should stay reachable for a moment after the person leaves.
    var isInUse: Bool { server != nil && !clients.isEmpty }

    /// The person is about to leave Barq, for example to walk to the computer. That is the last moment to ask iOS.
    func leaving() {
        guard isInUse, !isKept else { return }
        keepUntil = Date().addingTimeInterval(28)
        tick()
    }

    func returned() { keepUntil = nil }

    /// Barq goes on in the background for as long as something travels between the computer and this iPhone.
    private func keepRunning(_ snap: WebServer.Snapshot) {
        let sending = snap.delivery.map { !$0.done } ?? (snap.openDownloads > 0)
        let arriving = snap.uploads.filter { !$0.done }
        let moved = snap.uploadedBytes + snap.downloadedBytes
        let isSaving = snap.saving > 0
        if moved != keptSeen.bytes || isSaving { keptSeen = (moved, Date()) }
        // A download that was stopped at the computer never says so. On the screen nobody needs iOS's help for that.
        let isStuck = Date().timeIntervalSince(keptSeen.at) > 25 && UIApplication.shared.applicationState == .active
        let waits = keepUntil.map { Date() < $0 } ?? false
        guard (sending || !arriving.isEmpty) && !isStuck || waits else {
            if isKept, moved == keptBase {
                isKept = false
                BackgroundActivity.shared.giveUp()
            }
            return letGo(success: !isStuck)
        }

        let peer = snap.approved.last?.label ?? String(localized: "Browser")
        if !isKept {
            isKept = true
            keptBase = moved
            let receives = !arriving.isEmpty || (!sending && offered.isEmpty)
            BackgroundActivity.shared.begin(title: String(format: receives ? String(localized: "Receiving from %@") : String(localized: "Sending to %@"), peer))
        }
        var (done, total): (Int64, Int64) = (0, 0)
        if let delivery = snap.delivery, !delivery.done {
            (done, total) = (delivery.sent, delivery.bytes)
        } else if snap.openDownloads > 0 {
            done = moved - keptBase
            total = max(done, offered.reduce(0) { $0 + $1.size })
        }
        if !arriving.isEmpty {
            done += snap.uploads.reduce(0) { $0 + min($1.received, $1.size) }
            total += snap.uploads.reduce(0) { $0 + $1.size }
        }
        guard total > 0 else { return }
        BackgroundActivity.shared.update(done: done, total: total,
                                         subtitle: "\(Format.bytes(done)) / \(Format.bytes(total)) · \(Format.speed(max(receiveSpeed, sendSpeed)))",
                                         isSaving: isSaving)
    }

    private func letGo(success: Bool) {
        guard isKept else { return }
        isKept = false
        BackgroundActivity.shared.end(success: success, quietly: true)
    }

    /// Back after iOS had stopped Barq: it may have closed the server's door without saying so. Open it again.
    func refresh() {
        guard let server, status == .running else { return }
        Task {
            try? await server.reopen()
            self.refreshAddress()
        }
    }

    func refreshAddress() {
        guard let server, status == .running else { return }
        if let best = LocalAddress.best() {
            address = best.address
            let portPart = server.port == 80 ? "" : ":\(server.port)"
            url = URL(string: "http://\(best.address)\(portPart)/?k=\(server.token)")
            typedAddress = "\(best.address)\(portPart)/\(server.code)"
            let isHotspot = best.interface.hasPrefix("bridge")
            server.setDirectLink(isHotspot)
            isDirectLink = isHotspot || server.snapshot().isComputerTheRouter
            if nameFor != best.address {
                nameFor = best.address
                hasName = false
                localName.publish(address: best.address, interface: best.interface) { [weak self] ok in
                    Task { @MainActor in
                        ConnectionLog.add("computer: \(LocalName.name) \(ok ? "is ours" : "is not possible here")")
                        self?.hasName = ok
                        self?.refreshAddress()
                    }
                }
            }
            typedName = hasName ? "\(LocalName.name)\(portPart)/\(server.code)" : nil
        } else {
            address = nil
            url = nil
            typedAddress = nil
            typedName = nil
            isDirectLink = false
        }
    }

    /// How much of what the computer is sending has arrived, while it is sending.
    var uploadFraction: Double? {
        let open = uploads.contains { !$0.done }
        let size = uploads.reduce(Int64(0)) { $0 + $1.size }
        guard open, size > 0 else { return nil }
        return min(1, Double(uploads.reduce(Int64(0)) { $0 + $1.received }) / Double(size))
    }

    #if DEBUG
    var testPort: Int { Int(server?.port ?? 0) }
    var testKey: String { server?.token ?? "" }

    func showDemo(_ name: String = "web") {
        status = .running
        address = "192.168.1.5"
        url = URL(string: "http://192.168.1.5:8080/?k=demo")
        typedAddress = "192.168.1.5:8080/4821"
        guard name != "web" else { return }
        typedAddress = "192.168.1.5/4821"
        typedName = "barq.local/4821"
        isDirectLink = name != "computer"
        guard name.hasPrefix("computers") || name == "computerdone" else { return }
        clients = [WebClient(id: "1", label: WebServer.label(from: "Windows Chrome/1"))]
        linkSpeed = 41_800_000
        sendSpeed = 40_300_000
        delivery = WebDelivery(files: 12, bytes: 2_400_000_000, sent: 1_512_000_000, done: name == "computerdone")
    }
    #endif

    func offer(_ files: [OutgoingFile]) {
        // What the computer already has doesn't travel twice.
        if delivery?.done == true {
            offered = files
            delivery = nil
        } else {
            offered.append(contentsOf: files)
        }
        server?.setOffered(offered)
    }

    func removeOffered(_ file: OutgoingFile) {
        offered.removeAll { $0.id == file.id }
        server?.setOffered(offered)
        if file.url.path.hasPrefix(FileStore.outgoingRoot.path) {
            try? FileManager.default.removeItem(at: file.url)
        }
    }

    func resolvePending(allow: Bool) {
        server?.resolvePending(allow: allow)
        pending = nil
        tick()
    }

    private func startTicker() {
        ticker?.invalidate()
        ticker = Timer.scheduledTimer(withTimeInterval: 0.4, repeats: true) { [weak self] _ in
            Task { @MainActor in self?.tick() }
        }
    }

    private func tick() {
        guard let server else { return }
        let snap = server.snapshot()
        if pending != snap.pending {
            pending = snap.pending
            if snap.pending != nil { UINotificationFeedbackGenerator().notificationOccurred(.warning) }
        }
        if clients != snap.approved { clients = snap.approved }
        if uploads != snap.uploads { uploads = snap.uploads }
        if delivery != snap.delivery { delivery = snap.delivery }
        if snap.isComputerTheRouter { isDirectLink = true }
        if linkSpeed != snap.linkSpeed {
            linkSpeed = snap.linkSpeed
            ConnectionLog.add("computer: the page measured \(Format.speed(linkSpeed)), \(isDirectLink ? "direct" : "through a router")")
        }
        upMeter.sample(bytes: snap.uploadedBytes)
        downMeter.sample(bytes: snap.downloadedBytes)
        let moving = snap.uploadedBytes != lastUploadBytes || snap.downloadedBytes != lastDownloadBytes
        lastUploadBytes = snap.uploadedBytes
        lastDownloadBytes = snap.downloadedBytes
        receiveSpeed = moving || receiveSpeed > 0 ? upMeter.bytesPerSecond : 0
        sendSpeed = moving || sendSpeed > 0 ? downMeter.bytesPerSecond : 0
        if moving { activeSince = activeSince ?? Date() }
        keepRunning(snap)
        noticeEnd(snap)
        // Wi-Fi may change while the sheet is open (e.g. the user turns on the hotspot).
        tickCount += 1
        if tickCount % 5 == 0 { refreshAddress() }
    }

    /// Counts one transfer when everything that moved has arrived.
    private func noticeEnd(_ snap: WebServer.Snapshot) {
        let moved = snap.uploadedBytes + snap.downloadedBytes
        let isBusy = snap.delivery.map { !$0.done } ?? (snap.openDownloads > 0) || snap.uploads.contains { !$0.done }
        let all = snap.completedDownloads + snap.uploads.filter { $0.done }.count + (snap.delivery?.done == true ? 1 : 0)
        guard !isBusy else {
            busy = busy ?? (Date(), moved)
            idleTicks = 0
            return
        }
        // Files that follow each other belong together.
        idleTicks += 1
        finished = min(finished, all)
        guard idleTicks >= 3 else { return }
        if all > finished {
            finished = all
            let since = busy ?? (Date(), 0)
            ReviewMoment.shared.transferDone(bytes: moved - since.bytes, seconds: max(0.1, Date().timeIntervalSince(since.since) - 1))
        }
        busy = nil
    }

    private func recordHistory(_ snap: WebServer.Snapshot) {
        let seconds = max(0.001, Date().timeIntervalSince(activeSince ?? startedAt))
        let peer = snap.approved.first?.label ?? String(localized: "Browser")
        let received = snap.uploads.filter { $0.done }
        if !received.isEmpty {
            TransferCenter.shared.addHistory(TransferRecord(
                direction: .received, channel: .browser, peerName: peer, fileCount: received.count,
                totalBytes: received.reduce(0) { $0 + $1.size }, seconds: seconds,
                savedToPhotos: received.filter { $0.savedToPhotos }.count,
                savedToFiles: received.filter { !$0.savedToPhotos }.count))
        }
        if snap.completedDownloads > 0 {
            TransferCenter.shared.addHistory(TransferRecord(
                direction: .sent, channel: .browser, peerName: peer, fileCount: snap.completedDownloads,
                totalBytes: snap.downloadedBytes, seconds: seconds))
        }
    }
}
