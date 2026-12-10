import Foundation
import Network

/// Makes this iPhone visible to other Barq users and finds theirs.
/// Uses Bonjour over both regular Wi-Fi and Apple's peer-to-peer Wi-Fi link,
/// so two iPhones find each other even with no router at all.
@MainActor
final class PeerService: ObservableObject {
    static let shared = PeerService()

    @Published private(set) var peers: [PeerDevice] = []
    @Published private(set) var isAdvertising = false
    @Published private(set) var isBrowsing = false
    @Published private(set) var localNetworkDenied = false

    private var listener: NWListener?
    private var browser: NWBrowser?
    private var advertisedName = ""
    private let queue = DispatchQueue(label: "barq.peers")
    private var restartWork: DispatchWorkItem?

    private init() {}

    // MARK: Advertising (receiving)

    func startAdvertising() {
        let name = AppSettings.shared.displayName
        if listener != nil, advertisedName == name { return }
        stopAdvertising()
        advertisedName = name

        do {
            let listener = try NWListener(using: NetConfig.tcpParameters(peerToPeer: true))
            var txt = NWTXTRecord()
            txt["n"] = String(name.prefix(60))
            txt["i"] = AppSettings.shared.deviceID
            txt["v"] = String(NetConfig.protocolVersion)
            let serviceName = "Barq-" + String(AppSettings.shared.deviceID.prefix(8))
            listener.service = NWListener.Service(name: serviceName, type: NetConfig.serviceType, domain: nil, txtRecord: txt.data)
            listener.newConnectionHandler = { connection in
                IncomingRouter.handle(connection)
            }
            listener.stateUpdateHandler = { [weak self] state in
                Task { @MainActor in self?.listenerStateChanged(state) }
            }
            listener.start(queue: queue)
            self.listener = listener
            isAdvertising = true
        } catch {
            scheduleRestart()
        }
    }

    func stopAdvertising() {
        restartWork?.cancel()
        listener?.stateUpdateHandler = nil
        listener?.cancel()
        listener = nil
        isAdvertising = false
    }

    private func listenerStateChanged(_ state: NWListener.State) {
        switch state {
        case .failed(let error):
            if Self.isPolicyDenied(error) { localNetworkDenied = true }
            listener?.cancel()
            listener = nil
            isAdvertising = false
            scheduleRestart()
        case .waiting(let error):
            if Self.isPolicyDenied(error) { localNetworkDenied = true }
        case .ready:
            localNetworkDenied = false
        default:
            break
        }
    }

    private func scheduleRestart() {
        restartWork?.cancel()
        let work = DispatchWorkItem { [weak self] in
            Task { @MainActor in self?.startAdvertising() }
        }
        restartWork = work
        DispatchQueue.main.asyncAfter(deadline: .now() + 2, execute: work)
    }

    // MARK: Browsing (sending)

    func startBrowsing() {
        guard browser == nil else { return }
        let params = NWParameters()
        params.includePeerToPeer = true
        let browser = NWBrowser(for: .bonjourWithTXTRecord(type: NetConfig.serviceType, domain: nil), using: params)
        let myID = AppSettings.shared.deviceID
        browser.browseResultsChangedHandler = { [weak self] results, _ in
            var seen = Set<String>()
            var found: [PeerDevice] = []
            for result in results {
                guard case .bonjour(let txt) = result.metadata,
                      let id = txt["i"], id != myID, !seen.contains(id) else { continue }
                seen.insert(id)
                let name = txt["n"].flatMap { $0.isEmpty ? nil : $0 } ?? "iPhone"
                found.append(PeerDevice(id: id, name: name, endpoint: NWEndpointBox(endpoint: result.endpoint)))
            }
            found.sort { $0.name.localizedCaseInsensitiveCompare($1.name) == .orderedAscending }
            Task { @MainActor in self?.peers = found }
        }
        browser.stateUpdateHandler = { [weak self] state in
            Task { @MainActor in
                switch state {
                case .failed(let error), .waiting(let error):
                    if Self.isPolicyDenied(error) { self?.localNetworkDenied = true }
                case .ready:
                    break
                default:
                    break
                }
            }
        }
        browser.start(queue: queue)
        self.browser = browser
        isBrowsing = true
    }

    func stopBrowsing() {
        browser?.browseResultsChangedHandler = nil
        browser?.cancel()
        browser = nil
        isBrowsing = false
        peers = []
    }

    nonisolated static func isPolicyDenied(_ error: NWError) -> Bool {
        if case .dns(let code) = error, code == -65570 { return true }
        return false
    }
}

/// First stop for every incoming connection: reads the opening frame and routes it.
enum IncomingRouter {
    static func handle(_ connection: NWConnection) {
        let queue = DispatchQueue(label: "barq.in")
        Task {
            do {
                try await connection.startAndWait(queue: queue, timeout: 10)
                let guardTimer = DispatchWorkItem { connection.cancel() }
                queue.asyncAfter(deadline: .now() + 10, execute: guardTimer)
                let (type, body) = try await Wire.readFrame(connection)
                guardTimer.cancel()
                switch type {
                case .offer:
                    let offer = try Wire.decode(OfferMessage.self, body)
                    guard offer.version == NetConfig.protocolVersion else {
                        connection.cancel()
                        return
                    }
                    await TransferCenter.shared.handleOffer(offer, connection: connection)
                case .dataHello:
                    let hello = try Wire.decode(DataHelloMessage.self, body)
                    if let session = SessionRegistry.shared.session(hello.sessionID) {
                        session.attachData(connection)
                    } else {
                        connection.cancel()
                    }
                default:
                    connection.cancel()
                }
            } catch {
                connection.cancel()
            }
        }
    }
}
