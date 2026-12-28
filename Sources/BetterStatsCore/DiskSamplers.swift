import Darwin

public struct DiskSpace: Equatable, Sendable {
    /// In bytes, for the whole APFS container.
    public let free: UInt64
    public let total: UInt64
    public var usedFraction: Double { total > 0 ? 1 - Double(free) / Double(total) : 0 }
}

public struct DiskSpaceSampler: Sampler {
    public init() {}

    public func sample() -> DiskSpace? {
        var volume = statfs()
        guard statfs("/System/Volumes/Data", &volume) == 0, volume.f_blocks > 0 else { return nil }
        let blockSize = UInt64(volume.f_bsize)
        return DiskSpace(free: UInt64(volume.f_bavail) * blockSize, total: UInt64(volume.f_blocks) * blockSize)
    }

    public func reset() {}
}

public struct DiskActivity: Equatable, Sendable {
    /// In bytes per second.
    public let read: Double
    public let written: Double
}

/// Read and write speed of the internal SSD. Sampled only while the SSD panel is open.
public struct DiskActivitySampler: Sampler {
    private var counter = RateCounter()
    /// Disk images and external drives have their own drivers, which must not be counted.
    private let drivers = IORegistryEntry.services("IOBlockStorageDriver").filter {
        $0.inheritedDictionary("Protocol Characteristics")?["Physical Interconnect Location"] as? String == "Internal"
    }

    public init() {}

    public mutating func sample() -> DiskActivity? {
        let statistics = drivers.compactMap { $0.dictionary("Statistics") }
        guard !statistics.isEmpty else { return nil }
        func total(_ key: String) -> UInt64 {
            statistics.reduce(0) { $0 + UInt64(max($1[key] as? Int ?? 0, 0)) }
        }
        return counter.rates(source: "internal", total("Bytes (Read)"), total("Bytes (Write)"))
            .map { DiskActivity(read: $0, written: $1) }
    }

    public mutating func reset() {
        counter = RateCounter()
    }
}
