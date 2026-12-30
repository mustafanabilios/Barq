// Just enough of Apple's Network framework, on plain sockets, to run Barq's browser server on Linux.
import Foundation
import Glibc

public enum NWError: Error { case posix(POSIXErrorCode) }
public struct NWInterface { public let name = "eth0" }
public struct NWPath { public var availableInterfaces: [NWInterface] = [] }
public class NWProtocolTCP { public class Options { public init() {}; public var enableKeepalive = false; public var noDelay = false } }
public class NWParameters { public init(tls: Int?, tcp: NWProtocolTCP.Options) {}; public var allowLocalEndpointReuse = false; public enum ServiceClass { case bestEffort, responsiveData }; public var serviceClass = ServiceClass.bestEffort }
public enum NWEndpoint { case hostPort(host: String, port: Port); public struct Port { public let rawValue: UInt16; public init?(rawValue: UInt16) { self.rawValue = rawValue } } }

public final class NWListener {
    public enum State { case setup, ready, failed(NWError), cancelled }
    public var newConnectionHandler: ((NWConnection) -> Void)?
    public var stateUpdateHandler: ((State) -> Void)?
    public private(set) var port: NWEndpoint.Port?
    private var fd: Int32
    public init(using: NWParameters, on wanted: NWEndpoint.Port? = nil) throws {
        fd = socket(AF_INET, Int32(SOCK_STREAM.rawValue), 0)
        var yes: Int32 = 1; setsockopt(fd, SOL_SOCKET, SO_REUSEADDR, &yes, 4)
        var a = sockaddr_in(); a.sin_family = sa_family_t(AF_INET); a.sin_port = (wanted?.rawValue ?? 0).bigEndian; a.sin_addr.s_addr = 0
        let ok = withUnsafePointer(to: &a) { $0.withMemoryRebound(to: sockaddr.self, capacity: 1) { bind(fd, $0, 16) } }
        guard ok == 0, listen(fd, 64) == 0 else { close(fd); throw NWError.posix(.EADDRINUSE) }
        var l: socklen_t = 16
        withUnsafeMutablePointer(to: &a) { $0.withMemoryRebound(to: sockaddr.self, capacity: 1) { _ = getsockname(fd, $0, &l) } }
        port = NWEndpoint.Port(rawValue: UInt16(bigEndian: a.sin_port))
    }
    public func start(queue: DispatchQueue) {
        queue.async { self.stateUpdateHandler?(.ready) }
        let fd = self.fd
        Thread.detachNewThread {
            while true {
                let c = accept(fd, nil, nil)
                if c < 0 { return }
                var yes: Int32 = 1; setsockopt(c, Int32(IPPROTO_TCP), TCP_NODELAY, &yes, 4)
                self.newConnectionHandler?(NWConnection(fd: c))
            }
        }
    }
    public func cancel() { shutdown(fd, Int32(SHUT_RDWR)); close(fd) }
}

public final class NWConnection {
    public enum SendCompletion { case contentProcessed((NWError?) -> Void) }
    private let fd: Int32
    public let endpoint = NWEndpoint.hostPort(host: "192.168.137.1%en0", port: .init(rawValue: 1)!)
    private let reads = DispatchQueue(label: "r"), writes = DispatchQueue(label: "w")
    private let lock = NSLock()
    private var dead = false
    init(fd: Int32) { self.fd = fd }
    deinit { close(fd) }
    public func start(queue: DispatchQueue) {}
    public func cancel() { lock.lock(); let was = dead; dead = true; lock.unlock(); if !was { shutdown(fd, Int32(SHUT_RDWR)) } }
    public func send(content: Data?, completion: SendCompletion) {
        writes.async { [self] in
            guard case .contentProcessed(let done) = completion else { return }
            let d = content ?? Data()
            let ok = d.withUnsafeBytes { p -> Bool in
                var at = 0
                while at < p.count { let n = Glibc.send(fd, p.baseAddress! + at, p.count - at, Int32(MSG_NOSIGNAL)); if n <= 0 { return false }; at += n }
                return true
            }
            done(ok ? nil : .posix(.ECONNRESET))
        }
    }
    public func receive(minimumIncompleteLength min: Int, maximumLength max: Int, completion: @escaping (Data?, Int?, Bool, NWError?) -> Void) {
        reads.async { [self] in
            var d = Data(count: max), at = 0, end = false, bad = false
            d.withUnsafeMutableBytes { p in
                while at < min { let n = recv(fd, p.baseAddress! + at, max - at, 0); if n == 0 { end = true; break }; if n < 0 { bad = true; break }; at += n }
            }
            d.count = at
            if bad { completion(nil, nil, false, .posix(.ECONNRESET)) } else { completion(at > 0 ? d : nil, nil, end, nil) }
        }
    }
}
