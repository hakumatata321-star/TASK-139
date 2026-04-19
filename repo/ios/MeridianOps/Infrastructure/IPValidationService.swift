import Foundation
import Network

// MARK: - IPValidationService

final class IPValidationService {
    static let shared = IPValidationService()
    private init() {}

    // MARK: - Current IP Address

    /// Returns the device's current IP address, preferring the Wi-Fi interface.
    func currentIPAddress() -> String? {
        var addresses: [(name: String, addr: String)] = []

        var ifaddr: UnsafeMutablePointer<ifaddrs>?
        guard getifaddrs(&ifaddr) == 0 else { return nil }
        defer { freeifaddrs(ifaddr) }

        var ptr = ifaddr
        while let current = ptr {
            let flags = Int32(current.pointee.ifa_flags)
            let isUp      = (flags & IFF_UP) != 0
            let isLoopback = (flags & IFF_LOOPBACK) != 0

            if isUp && !isLoopback,
               let addr = current.pointee.ifa_addr,
               addr.pointee.sa_family == UInt8(AF_INET) {
                var hostname = [CChar](repeating: 0, count: Int(NI_MAXHOST))
                if getnameinfo(addr, socklen_t(addr.pointee.sa_len),
                               &hostname, socklen_t(hostname.count),
                               nil, 0, NI_NUMERICHOST) == 0 {
                    let name = String(cString: current.pointee.ifa_name)
                    let ip   = String(cString: hostname)
                    addresses.append((name: name, addr: ip))
                }
            }
            ptr = current.pointee.ifa_next
        }

        // Prefer Wi-Fi (en0) over other interfaces.
        if let wifi = addresses.first(where: { $0.name == "en0" }) {
            return wifi.addr
        }
        return addresses.first?.addr
    }

    // MARK: - CIDR Membership

    /// Returns `true` when `ip` falls within the IPv4 network described by `cidr`
    /// (e.g. "192.168.1.0/24").
    func isIPInCIDR(_ ip: String, cidr: String) -> Bool {
        let parts = cidr.split(separator: "/")
        guard parts.count == 2,
              let prefix = UInt32(parts[1]), prefix <= 32 else { return false }

        guard let ipInt   = ipToUInt32(String(parts[0])),
              let testInt = ipToUInt32(ip) else { return false }

        if prefix == 0 { return true }

        let mask = prefix == 32 ? UInt32.max : ~(UInt32.max >> prefix)
        return (ipInt & mask) == (testInt & mask)
    }

    // MARK: - Allowlist Validation

    /// Returns `true` when `ip` matches at least one active entry in `allowlist`.
    func validate(ip: String, allowlist: [IPAllowlistEntry]) -> Bool {
        for entry in allowlist where entry.isActive {
            if isIPInCIDR(ip, cidr: entry.cidr) {
                return true
            }
        }
        return false
    }

    // MARK: - Private

    /// Converts a dotted-decimal IPv4 string to its 32-bit integer representation.
    private func ipToUInt32(_ ip: String) -> UInt32? {
        let octets = ip.split(separator: ".").compactMap { UInt32($0) }
        guard octets.count == 4, octets.allSatisfy({ $0 <= 255 }) else { return nil }
        return (octets[0] << 24) | (octets[1] << 16) | (octets[2] << 8) | octets[3]
    }
}
