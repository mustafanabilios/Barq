import Foundation
import Network
import UIKit

struct ActiveTransfer: Equatable {
    enum Phase: Equatable {
        case waiting        // sender: waiting for the other person to accept
        case transferring
        case done
        case failed(String)
    }

    var direction: TransferDirection
    var peerName: String
    var fileCount: Int
    var totalBytes: Int64
    var transferred: Int64 = 0
    var speed: Double = 0
    var phase: Phase
    var startedAt: Date?
    var finishedAt: Date?
    var savedToPhotos = 0
    var savedToFiles = 0
    var wasOnWiFi = false

    var fraction: Double {
        if phase == .done { return 1 }
        guard totalBytes > 0 else { return 0 }
        return min(1, max(0, Double(transferred) / Double(totalBytes)))
    }

    var eta: Double? {
        guard speed > 0, phase == .transferring else { return nil }
        return Double(max(0, totalBytes - transferred)) / speed
    }

    var isFinal: Bool {
        switch phase {
        case .done, .failed: return true
        default: return false
        }
    }

    var averageSpeed: Double {
        guard let start = startedAt else { return 0 }
        let end = finishedAt ?? Date()
        let seconds = end.timeIntervalSince(start)
        return seconds > 0 ? Double(totalBytes) / seconds : 0
    }
}

struct IncomingRequest: Identifiable, Equatable {
    let id: String
    let senderID: String
    let senderName: String
    let files: [OfferFile]
    let totalBytes: Int64
}

/// Owns the current iPhone-to-iPhone transfer and the incoming-request prompt.
@MainActor
final class TransferCenter: ObservableObject {
    static let shared = TransferCenter()

    @Published var active: ActiveTransfer?
    @Published var incoming: IncomingRequest?
    @Published private(set) var history: [TransferRecord] = []
    @Published var notice: String?

    private var sendSession: SendSession?
    private var receiveSession: ReceiveSession?
    private var pendingSession: ReceiveSession?
    private var decisionTimeout: DispatchWorkItem?
    private var ticker: Timer?
    private var meter = SpeedMeter()
    private var userCancelled = false

    private static let maxHistory = 100

    private init() {
        history = Self.loadHistory()
    }

    var isBusy: Bool {
        if pendingSession != nil { return true }
        if let active, !active.isFinal { return true }
        return false
    }

    // MARK: Sending

    func send(_ files: [OutgoingFile], to peer: PeerDevice) {
        guard !isBusy, !files.isEmpty else { return }
        PeerService.shared.stopBrowsing()
        userCancelled = false
        let session = SendSession(files: files, peer: peer)
        sendSession = session
        active = ActiveTransfer(direction: .sent, peerName: peer.name, fileCount: files.count,
                                totalBytes: session.totalBytes, phase: .waiting,
                                wasOnWiFi: WiFiMonitor.shared.isOnWiFi)
        Task {
            do {
                let result = try await session.run(onAccepted: {
                    Task { @MainActor in self.transferStarted() }
                })
                self.finishSuccess(photos: result.savedToPhotos, files: result.savedToFiles)
            } catch {
                self.finishFailure(error)
            }
        }
    }

    // MARK: Receiving

    func handleOffer(_ offer: OfferMessage, connection: NWConnection) {
        let session = ReceiveSession(offer: offer, control: connection)
        if isBusy {
            session.decline(.busy)
            return
        }
        let needed = offer.totalBytes + 100 * 1024 * 1024
        if needed > FileStore.availableSpace() {
            session.decline(.space)
            notice = String(format: String(localized: "%@ tried to send %@, but this iPhone doesn’t have enough free space."),
                            offer.senderName, Format.bytes(offer.totalBytes))
            return
        }
        session.onEvent = { [weak self, weak session] event in
            Task { @MainActor in
                guard let self, let session else { return }
                self.receiveEvent(event, from: session)
            }
        }
        session.startControlWatch()

        if AppSettings.shared.isTrusted(offer.senderID) {
            startReceiving(session)
            return
        }

        pendingSession = session
        incoming = IncomingRequest(id: offer.sessionID, senderID: offer.senderID, senderName: offer.senderName,
                                   files: offer.files, totalBytes: offer.totalBytes)
        UINotificationFeedbackGenerator().notificationOccurred(.warning)

        let timeout = DispatchWorkItem { [weak self] in
            Task { @MainActor in self?.declineIncoming() }
        }
        decisionTimeout = timeout
        DispatchQueue.main.asyncAfter(deadline: .now() + 150, execute: timeout)
    }

    func acceptIncoming(alwaysAccept: Bool) {
        guard let session = pendingSession else { return }
        decisionTimeout?.cancel()
        pendingSession = nil
        incoming = nil
        if alwaysAccept {
            AppSettings.shared.trust(id: session.offer.senderID, name: session.offer.senderName)
        }
        startReceiving(session)
    }

    func declineIncoming() {
        decisionTimeout?.cancel()
        pendingSession?.decline(.declined)
        pendingSession = nil
        incoming = nil
    }

    private func startReceiving(_ session: ReceiveSession) {
        userCancelled = false
        receiveSession = session
        active = ActiveTransfer(direction: .received, peerName: session.offer.senderName,
                                fileCount: session.offer.files.count, totalBytes: session.totalBytes,
                                phase: .transferring, wasOnWiFi: WiFiMonitor.shared.isOnWiFi)
        transferStarted()
        Task {
            do {
                try await session.accept()
            } catch {
                session.cancel()
                self.finishFailure(error)
            }
        }
    }

    private func receiveEvent(_ event: ReceiveSession.Event, from session: ReceiveSession) {
        if session === pendingSession {
            // The sender gave up before we answered.
            decisionTimeout?.cancel()
            pendingSession = nil
            incoming = nil
            return
        }
        guard session === receiveSession else { return }
        switch event {
        case .finished(let result):
            finishSuccess(photos: result.photos, files: result.files)
        case .remoteCancelled:
            finishFailure(BarqError.cancelled)
        case .failed(let error):
            finishFailure(error)
        }
    }

    // MARK: Lifecycle

    func cancelActive() {
        userCancelled = true
        if let sendSession {
            sendSession.cancel()
        } else if let receiveSession {
            receiveSession.cancel()
            finishFailure(BarqError.cancelled)
        }
    }

    func dismissActive() {
        guard active?.isFinal ?? true else { return }
        active = nil
        sendSession = nil
        receiveSession = nil
    }

    private func transferStarted() {
        guard var current = active else { return }
        current.phase = .transferring
        current.startedAt = Date()
        active = current
        meter.reset()
        ticker?.invalidate()
        ticker = Timer.scheduledTimer(withTimeInterval: 0.25, repeats: true) { [weak self] _ in
            Task { @MainActor in self?.tick() }
        }
        let title = current.direction == .sent
            ? String(format: String(localized: "Sending to %@"), current.peerName)
            : String(format: String(localized: "Receiving from %@"), current.peerName)
        BackgroundActivity.shared.begin(title: title)
    }

    private func tick() {
        guard var current = active, current.phase == .transferring else { return }
        let raw = sendSession?.progress.value ?? receiveSession?.progress.value ?? 0
        let bytes = min(max(0, raw), current.totalBytes)
        meter.sample(bytes: bytes)
        current.transferred = max(current.transferred, bytes)
        current.speed = meter.bytesPerSecond
        active = current
        let subtitle = "\(Format.bytes(current.transferred)) / \(Format.bytes(current.totalBytes)) · \(Format.speed(current.speed))"
        BackgroundActivity.shared.update(fraction: current.fraction, subtitle: subtitle)
    }

    private func finishSuccess(photos: Int, files: Int) {
        ticker?.invalidate()
        ticker = nil
        guard var current = active else { return }
        current.phase = .done
        current.transferred = current.totalBytes
        current.finishedAt = Date()
        if current.startedAt == nil { current.startedAt = current.finishedAt }
        current.savedToPhotos = photos
        current.savedToFiles = files
        active = current
        BackgroundActivity.shared.end(success: true)
        UINotificationFeedbackGenerator().notificationOccurred(.success)
        record(current, succeeded: true)
        cleanupOutgoing()
    }

    private func finishFailure(_ error: Error) {
        ticker?.invalidate()
        ticker = nil
        BackgroundActivity.shared.end(success: false)
        guard var current = active, !current.isFinal else { return }
        if userCancelled {
            active = nil
            sendSession = nil
            receiveSession = nil
            return
        }
        let message: String
        if let barq = error as? BarqError, case .cancelled = barq {
            message = String(format: String(localized: "%@ cancelled the transfer."), current.peerName)
        } else {
            message = (error as? LocalizedError)?.errorDescription ?? error.localizedDescription
        }
        current.phase = .failed(message)
        current.finishedAt = Date()
        active = current
        UINotificationFeedbackGenerator().notificationOccurred(.error)
        if current.transferred > 0 { record(current, succeeded: false) }
    }

    private func cleanupOutgoing() {
        guard let files = sendSession?.files else { return }
        let folders = Set(files.map { $0.url.deletingLastPathComponent() })
        for folder in folders where folder.path.hasPrefix(FileStore.outgoingRoot.path) {
            try? FileManager.default.removeItem(at: folder)
        }
    }

    // MARK: History

    func record(_ transfer: ActiveTransfer, succeeded: Bool, channel: TransferChannel = .iphone) {
        let seconds = (transfer.finishedAt ?? Date()).timeIntervalSince(transfer.startedAt ?? Date())
        let entry = TransferRecord(direction: transfer.direction, channel: channel, peerName: transfer.peerName,
                                   fileCount: transfer.fileCount,
                                   totalBytes: succeeded ? transfer.totalBytes : transfer.transferred,
                                   seconds: max(seconds, 0.001), savedToPhotos: transfer.savedToPhotos,
                                   savedToFiles: transfer.savedToFiles, succeeded: succeeded)
        addHistory(entry)
    }

    func addHistory(_ entry: TransferRecord) {
        history.insert(entry, at: 0)
        if history.count > Self.maxHistory { history.removeLast(history.count - Self.maxHistory) }
        Self.saveHistory(history)
    }

    func clearHistory() {
        history = []
        Self.saveHistory(history)
    }

    private static var historyURL: URL {
        let dir = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        return dir.appendingPathComponent("history.json")
    }

    private static func loadHistory() -> [TransferRecord] {
        guard let data = try? Data(contentsOf: historyURL) else { return [] }
        return (try? JSONDecoder().decode([TransferRecord].self, from: data)) ?? []
    }

    private static func saveHistory(_ items: [TransferRecord]) {
        guard let data = try? JSONEncoder().encode(items) else { return }
        try? data.write(to: historyURL, options: .atomic)
    }
}
