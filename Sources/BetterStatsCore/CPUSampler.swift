import Darwin

/// Time one core has spent in each state, in ticks since boot.
struct CPUTicks: Equatable, Sendable {
    var user: UInt32 = 0
    var system: UInt32 = 0
    var nice: UInt32 = 0
    var idle: UInt32 = 0
}

/// CPU use between two samples. All values are fractions from 0 to 1.
public struct CPUUsage: Equatable, Sendable {
    public let user: Double
    public let system: Double
    public let cores: [Double]
    public var total: Double { user + system }

    /// Nil when the samples cannot be compared: a different number of cores, or no time between them.
    init?(from old: [CPUTicks], to new: [CPUTicks]) {
        guard old.count == new.count else { return nil }
        var user = 0.0, system = 0.0, all = 0.0
        var cores: [Double] = []
        for (old, new) in zip(old, new) {
            // The kernel's 32-bit counters wrap around, so the difference must wrap too.
            let coreUser = Double(new.user &- old.user) + Double(new.nice &- old.nice)
            let coreSystem = Double(new.system &- old.system)
            let coreAll = coreUser + coreSystem + Double(new.idle &- old.idle)
            cores.append(coreAll > 0 ? (coreUser + coreSystem) / coreAll : 0)
            user += coreUser
            system += coreSystem
            all += coreAll
        }
        guard all > 0 else { return nil }
        self.user = user / all
        self.system = system / all
        self.cores = cores
    }
}

public struct CPUSampler: Sampler {
    private var previous: [CPUTicks]?
    /// Kept, because every call to mach_host_self() adds a port reference.
    private let host = mach_host_self()

    public init() {}

    public mutating func sample() -> CPUUsage? {
        guard let current = readTicks() else {
            previous = nil
            return nil
        }
        defer { previous = current }
        return previous.flatMap { CPUUsage(from: $0, to: current) }
    }

    public mutating func reset() {
        previous = nil
    }

    private func readTicks() -> [CPUTicks]? {
        var coreCount: natural_t = 0
        var info: processor_info_array_t?
        var infoCount: mach_msg_type_number_t = 0
        guard host_processor_info(host, PROCESSOR_CPU_LOAD_INFO, &coreCount, &info, &infoCount) == KERN_SUCCESS,
              let info else { return nil }
        defer {
            let size = vm_size_t(Int(infoCount) * MemoryLayout<integer_t>.stride)
            vm_deallocate(mach_task_self_, vm_address_t(bitPattern: info), size)
        }
        return (0..<Int(coreCount)).map { core in
            func ticks(_ state: Int32) -> UInt32 {
                UInt32(bitPattern: info[core * Int(CPU_STATE_MAX) + Int(state)])
            }
            return CPUTicks(
                user: ticks(CPU_STATE_USER),
                system: ticks(CPU_STATE_SYSTEM),
                nice: ticks(CPU_STATE_NICE),
                idle: ticks(CPU_STATE_IDLE)
            )
        }
    }
}
