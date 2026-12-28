import Darwin

public struct MemoryUsage: Equatable, Sendable {
    public enum Pressure: Int32, Sendable {
        case normal = 1, warning = 2, critical = 4
    }

    /// In bytes. Used memory is counted as in Activity Monitor.
    public let app: UInt64
    public let wired: UInt64
    public let compressed: UInt64
    public let total: UInt64
    public let swapUsed: UInt64
    public let pressure: Pressure?

    public var used: UInt64 { app + wired + compressed }
    public var fraction: Double { total > 0 ? Double(used) / Double(total) : 0 }
}

struct MemoryPages {
    var anonymous: UInt64
    var purgeable: UInt64
    var wired: UInt64
    var compressor: UInt64
}

extension MemoryUsage {
    init(pages: MemoryPages, pageSize: UInt64, total: UInt64, swapUsed: UInt64, pressure: Pressure?) {
        // The counters are not read at one instant, so purgeable may briefly exceed anonymous.
        app = (pages.anonymous - min(pages.purgeable, pages.anonymous)) * pageSize
        wired = pages.wired * pageSize
        compressed = pages.compressor * pageSize
        self.total = total
        self.swapUsed = swapUsed
        self.pressure = pressure
    }
}

public struct MemorySampler: Sampler {
    private let host = mach_host_self()
    private let total = sysctlValue("hw.memsize", as: UInt64.self) ?? 0

    public init() {}

    public func sample() -> MemoryUsage? {
        var statistics = vm_statistics64()
        var count = mach_msg_type_number_t(MemoryLayout<vm_statistics64>.stride / MemoryLayout<integer_t>.stride)
        let result = withUnsafeMutablePointer(to: &statistics) {
            $0.withMemoryRebound(to: integer_t.self, capacity: Int(count)) {
                host_statistics64(host, HOST_VM_INFO64, $0, &count)
            }
        }
        guard result == KERN_SUCCESS, total > 0 else { return nil }
        return MemoryUsage(
            pages: MemoryPages(
                anonymous: UInt64(statistics.internal_page_count),
                purgeable: UInt64(statistics.purgeable_count),
                wired: UInt64(statistics.wire_count),
                compressor: UInt64(statistics.compressor_page_count)
            ),
            pageSize: UInt64(getpagesize()),
            total: total,
            swapUsed: sysctlValue("vm.swapusage", as: xsw_usage.self)?.xsu_used ?? 0,
            pressure: sysctlValue("kern.memorystatus_vm_pressure_level", as: Int32.self).flatMap(MemoryUsage.Pressure.init)
        )
    }

    public func reset() {}
}

/// Reads a fixed-size sysctl value. Nil when it does not exist or has another size.
func sysctlValue<T: BitwiseCopyable>(_ name: String, as type: T.Type) -> T? {
    withUnsafeTemporaryAllocation(of: T.self, capacity: 1) { buffer in
        var size = MemoryLayout<T>.size
        guard sysctlbyname(name, buffer.baseAddress, &size, nil, 0) == 0, size == MemoryLayout<T>.size else { return nil }
        return buffer[0]
    }
}
