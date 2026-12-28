import Darwin
import SystemConfiguration

public struct NetworkActivity: Equatable, Sendable {
    /// The interface macOS uses for the internet, for example "en0", or "utun4" with a VPN for all traffic.
    public let interface: String
    /// In bytes per second.
    public let download: Double
    public let upload: Double
}

/// Speed of the primary interface. Adding up all interfaces would count VPN traffic twice.
public struct NetworkSampler: Sampler {
    private var counter = RateCounter()
    private let store = SCDynamicStoreCreate(nil, "Better Stats" as CFString, nil, nil)

    public init() {}

    public mutating func sample() -> NetworkActivity? {
        guard let interface = primaryInterface(), let bytes = Self.bytes(of: interface) else {
            counter = RateCounter()
            return nil
        }
        return counter.rates(source: interface, bytes.received, bytes.sent)
            .map { NetworkActivity(interface: interface, download: $0, upload: $1) }
    }

    public mutating func reset() {
        counter = RateCounter()
    }

    /// Nil when the Mac is offline.
    private func primaryInterface() -> String? {
        for version in ["IPv4", "IPv6"] {
            let state = SCDynamicStoreCopyValue(store, "State:/Network/Global/\(version)" as CFString) as? [String: Any]
            if let name = state?["PrimaryInterface"] as? String { return name }
        }
        return nil
    }

    /// Uses the 64-bit counters. Those from getifaddrs() wrap around every 4 GB.
    private static func bytes(of interface: String) -> (received: UInt64, sent: UInt64)? {
        let index = if_nametoindex(interface)
        guard index != 0 else { return nil }
        var name: [Int32] = [CTL_NET, PF_ROUTE, 0, 0, NET_RT_IFLIST2, Int32(index)]
        var length = 0
        guard sysctl(&name, 6, nil, &length, nil, 0) == 0, length > 0 else { return nil }
        return withUnsafeTemporaryAllocation(byteCount: length, alignment: 8) { buffer in
            guard sysctl(&name, 6, buffer.baseAddress, &length, nil, 0) == 0 else { return nil }
            var offset = 0
            while offset + MemoryLayout<if_msghdr>.size <= length {
                let header = buffer.loadUnaligned(fromByteOffset: offset, as: if_msghdr.self)
                guard header.ifm_msglen > 0 else { return nil }
                if Int32(header.ifm_type) == RTM_IFINFO2, offset + MemoryLayout<if_msghdr2>.size <= length {
                    let data = buffer.loadUnaligned(fromByteOffset: offset, as: if_msghdr2.self).ifm_data
                    return (data.ifi_ibytes, data.ifi_obytes)
                }
                offset += Int(header.ifm_msglen)
            }
            return nil
        }
    }
}
