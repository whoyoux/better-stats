public struct GPUUsage: Equatable, Sendable {
    /// From 0 to 1.
    public let utilization: Double
    /// In bytes.
    public let memory: UInt64?

    init?(statistics: [String: Any]) {
        guard let percent = statistics["Device Utilization %"] as? Int else { return nil }
        utilization = Double(percent) / 100
        memory = (statistics["In use system memory"] as? Int).map { UInt64(max($0, 0)) }
    }
}

public struct GPUSampler: Sampler {
    private let accelerator = IORegistryEntry(service: "IOAccelerator")

    public init() {}

    public func sample() -> GPUUsage? {
        accelerator?.dictionary("PerformanceStatistics").flatMap(GPUUsage.init)
    }

    public func reset() {}
}
