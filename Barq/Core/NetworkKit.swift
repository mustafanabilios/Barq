import Foundation
import Network

/// Wraps an NWEndpoint so it can live inside Hashable models.
struct NWEndpointBox {
    let endpoint: NWEndpoint
}

/// Runs a block at most once, from any thread.
final class OnceFlag {
    private let lock = NSLock()
    private var fired = false

    func fire() -> Bool {
        lock.lock(); defer { lock.unlock() }
        if fired { return false }
        fired = true
        return true
    }
}

/// Thread-safe byte counter, read by the UI a few times per second.
final class ByteCounter {
    private let lock = NSLock()
    private var _value: Int64 = 0

    func add(_ n: Int) {
        lock.lock(); _value += Int64(n); lock.unlock()
    }

    func set(_ n: Int64) {
        lock.lock(); _value = n; lock.unlock()
    }

    var value: Int64 {
        lock.lock(); defer { lock.unlock() }
        return _value
    }
}

/// Smooths instantaneous throughput into a stable number for display.
struct SpeedMeter {
    private var lastBytes: Int64 = 0
    private var lastTime: CFAbsoluteTime = 0
    private(set) var bytesPerSecond: Double = 0

    mutating func reset(bytes: Int64 = 0) {
        lastBytes = bytes
        lastTime = CFAbsoluteTimeGetCurrent()
        bytesPerSecond = 0
    }

    mutating func sample(bytes: Int64) {
        let now = CFAbsoluteTimeGetCurrent()
        let dt = now - lastTime
        guard dt >= 0.2 else { return }
        let instant = Double(bytes - lastBytes) / dt
        bytesPerSecond = bytesPerSecond == 0 ? instant : bytesPerSecond * 0.7 + instant * 0.3
        lastBytes = bytes
        lastTime = now
    }
}

enum NetConfig {
    static let serviceType = "_barq._tcp"
    static let protocolVersion = 1
    /// Bytes per work unit. A segment is also the unit of retry.
    static let segmentSize = 8 * 1024 * 1024
    /// Bytes per socket read/write.
    static let ioChunk = 1024 * 1024
    /// Parallel data connections per transfer.
    static let dataStreams = 4

    /// TCP parameters with the peer-to-peer (AWDL) link enabled, so two iPhones can talk
    /// directly even when they are not on the same Wi-Fi network.
    static func tcpParameters(peerToPeer: Bool) -> NWParameters {
        let tcp = NWProtocolTCP.Options()
        tcp.enableKeepalive = true
        tcp.keepaliveIdle = 10
        tcp.connectionTimeout = 15
        let params = NWParameters(tls: nil, tcp: tcp)
        params.includePeerToPeer = peerToPeer
        return params
    }
}

extension NWConnection {
    /// Starts the connection and waits until it is ready.
    func startAndWait(queue: DispatchQueue, timeout: TimeInterval = 15) async throws {
        try await withCheckedThrowingContinuation { (cont: CheckedContinuation<Void, Error>) in
            let once = OnceFlag()
            self.stateUpdateHandler = { state in
                switch state {
                case .ready:
                    if once.fire() { cont.resume() }
                case .failed(let error):
                    if once.fire() { cont.resume(throwing: error) }
                case .cancelled:
                    if once.fire() { cont.resume(throwing: BarqError.cancelled) }
                default:
                    break
                }
            }
            self.start(queue: queue)
            queue.asyncAfter(deadline: .now() + timeout) {
                if once.fire() {
                    self.cancel()
                    cont.resume(throwing: BarqError.noRoute)
                }
            }
        }
    }

    func sendData(_ data: Data) async throws {
        try await withCheckedThrowingContinuation { (cont: CheckedContinuation<Void, Error>) in
            self.send(content: data, completion: .contentProcessed { error in
                if let error { cont.resume(throwing: error) } else { cont.resume() }
            })
        }
    }

    /// Returns nil when the remote side closed the stream.
    func receiveChunk(max: Int) async throws -> Data? {
        try await withCheckedThrowingContinuation { (cont: CheckedContinuation<Data?, Error>) in
            self.receive(minimumIncompleteLength: 1, maximumLength: max) { data, _, isComplete, error in
                if let error {
                    cont.resume(throwing: error)
                } else if let data, !data.isEmpty {
                    cont.resume(returning: data)
                } else if isComplete {
                    cont.resume(returning: nil)
                } else {
                    cont.resume(returning: Data())
                }
            }
        }
    }

    func receiveExactly(_ count: Int) async throws -> Data {
        var out = Data()
        out.reserveCapacity(count)
        while out.count < count {
            guard let chunk = try await receiveChunk(max: count - out.count) else {
                throw BarqError.connectionClosed
            }
            out.append(chunk)
        }
        return out
    }
}

// MARK: - Binary helpers

extension Data {
    mutating func appendBE<T: FixedWidthInteger>(_ value: T) {
        var big = value.bigEndian
        Swift.withUnsafeBytes(of: &big) { append(contentsOf: $0) }
    }

    func readBE<T: FixedWidthInteger>(_ type: T.Type, at offset: Int) -> T {
        var value: T = 0
        let size = MemoryLayout<T>.size
        let start = startIndex + offset
        for i in 0..<size {
            value = (value << 8) | T(self[start + i])
        }
        return value
    }
}

/// Small helper to read the device's local IPv4 addresses (Wi-Fi and Personal Hotspot).
enum LocalAddress {
    struct Entry {
        let interface: String
        let address: String
    }

    static func all() -> [Entry] {
        var result: [Entry] = []
        var ifaddr: UnsafeMutablePointer<ifaddrs>?
        guard getifaddrs(&ifaddr) == 0, let first = ifaddr else { return [] }
        defer { freeifaddrs(ifaddr) }
        var ptr: UnsafeMutablePointer<ifaddrs>? = first
        while let current = ptr {
            let flags = Int32(bitPattern: current.pointee.ifa_flags)
            if let addr = current.pointee.ifa_addr,
               addr.pointee.sa_family == UInt8(AF_INET),
               (flags & IFF_UP) != 0, (flags & IFF_LOOPBACK) == 0 {
                let name = String(cString: current.pointee.ifa_name)
                var host = [CChar](repeating: 0, count: Int(NI_MAXHOST))
                if getnameinfo(addr, socklen_t(addr.pointee.sa_len), &host, socklen_t(host.count), nil, 0, NI_NUMERICHOST) == 0 {
                    let ip = String(cString: host)
                    if !ip.hasPrefix("169.254") {
                        result.append(Entry(interface: name, address: ip))
                    }
                }
            }
            ptr = current.pointee.ifa_next
        }
        return result
    }

    /// Prefers the Personal Hotspot bridge, then Wi-Fi.
    static func best() -> Entry? {
        let entries = all()
        if let hotspot = entries.first(where: { $0.interface.hasPrefix("bridge") }) { return hotspot }
        if let wifi = entries.first(where: { $0.interface == "en0" }) { return wifi }
        return entries.first(where: { $0.interface.hasPrefix("en") })
    }
}
