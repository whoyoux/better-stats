import Darwin
import SystemConfiguration

/// What the network panel shows besides the traffic.
public struct NetworkDetails: Equatable, Sendable {
    /// For example "Wi-Fi".
    let connection: String
    /// The address in the local network.
    let address: String?
}

public struct NetworkDetailsSampler: Sampler {
    private let primaryInterface = PrimaryInterface()
    /// Names from System Settings by interface. Looking them up takes about 18 ms.
    private let names: [String: String]

    public init() {
        let interfaces = SCNetworkInterfaceCopyAll() as? [SCNetworkInterface] ?? []
        names = interfaces.reduce(into: [:]) { names, interface in
            guard let id = SCNetworkInterfaceGetBSDName(interface) as String? else { return }
            names[id] = SCNetworkInterfaceGetLocalizedDisplayName(interface) as String?
        }
    }

    public func sample() -> NetworkDetails? {
        guard let interface = primaryInterface.current() else { return nil }
        return NetworkDetails(
            connection: names[interface] ?? Self.fallbackName(of: interface),
            address: Self.address(of: interface)
        )
    }

    public func reset() {}

    static func fallbackName(of interface: String) -> String {
        ["utun", "ipsec", "ppp"].contains { interface.hasPrefix($0) } ? "VPN" : interface
    }

    /// The IPv4 address, or an IPv6 address if there is no other.
    private static func address(of interface: String) -> String? {
        var list: UnsafeMutablePointer<ifaddrs>?
        guard getifaddrs(&list) == 0 else { return nil }
        defer { freeifaddrs(list) }
        var found: [Int32: String] = [:]
        for entry in sequence(first: list, next: { $0?.pointee.ifa_next }) {
            guard let entry = entry?.pointee, String(cString: entry.ifa_name) == interface, let address = entry.ifa_addr else { continue }
            let family = Int32(address.pointee.sa_family)
            guard family == AF_INET || family == AF_INET6 else { continue }
            var text = [CChar](repeating: 0, count: Int(NI_MAXHOST))
            guard getnameinfo(address, socklen_t(address.pointee.sa_len), &text, socklen_t(text.count), nil, 0, NI_NUMERICHOST) == 0
            else { continue }
            let name = String(decoding: text.prefix { $0 != 0 }.map(UInt8.init(bitPattern:)), as: UTF8.self)
            // An address starting with fe80 works only on this one cable or Wi-Fi network.
            if found[family] == nil, !name.hasPrefix("fe80") { found[family] = name }
        }
        return found[AF_INET] ?? found[AF_INET6]
    }
}

/// Finds the interface macOS uses for the internet, for example "en0", or "utun4" with a VPN for all traffic.
struct PrimaryInterface {
    private let store = SCDynamicStoreCreate(nil, "Better Stats" as CFString, nil, nil)

    /// Nil when the Mac is offline.
    func current() -> String? {
        for version in ["IPv4", "IPv6"] {
            let state = SCDynamicStoreCopyValue(store, "State:/Network/Global/\(version)" as CFString) as? [String: Any]
            if let name = state?["PrimaryInterface"] as? String { return name }
        }
        return nil
    }
}
