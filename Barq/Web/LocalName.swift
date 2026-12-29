import dnssd
import Foundation

/// Lets a computer find this iPhone as `barq.local`, so nobody has to type 192.168.1.5.
/// The name only lives on the local network, and only while the page for the computer is open.
final class LocalName {
    static let name = "barq.local"
    private let queue = DispatchQueue(label: "barq.name")
    private var ref: DNSServiceRef?
    private var record: DNSRecordRef?
    private var current: String?
    private var answer: ((Bool) -> Void)?

    /// Calls back with true once the name is ours, or false when this network or another phone says no.
    func publish(address: String, interface: String, answer: @escaping (Bool) -> Void) {
        queue.async {
            guard self.current != address + interface else { return }
            self.close()
            self.current = address + interface
            self.answer = answer
            var ip = in_addr()
            guard inet_pton(AF_INET, address, &ip) == 1, DNSServiceCreateConnection(&self.ref) == kDNSServiceErr_NoError, let ref = self.ref else {
                return self.say(false)
            }
            DNSServiceSetDispatchQueue(ref, self.queue)
            let error = DNSServiceRegisterRecord(ref, &self.record, DNSServiceFlags(kDNSServiceFlagsUnique), if_nametoindex(interface), Self.name + ".",
                                                 UInt16(kDNSServiceType_A), UInt16(kDNSServiceClass_IN), 4, &ip, 60, { _, _, _, error, context in
                guard let context else { return }
                Unmanaged<LocalName>.fromOpaque(context).takeUnretainedValue().say(error == kDNSServiceErr_NoError)
            }, Unmanaged.passUnretained(self).toOpaque())
            if error != kDNSServiceErr_NoError { self.say(false) }
        }
    }

    func stop() { queue.sync { close() } }

    private func say(_ ok: Bool) {
        let answer = self.answer
        DispatchQueue.main.async { answer?(ok) }
        if !ok { close() }
    }

    private func close() {
        if let ref { DNSServiceRefDeallocate(ref) }
        ref = nil
        record = nil
        current = nil
        answer = nil
    }
}
