import Darwin
import Foundation
import IOKit

/// What the CPU panel shows besides the use of the CPU.
public struct CPUDetails: Equatable, Sendable {
    /// Over 1, 5 and 15 minutes.
    let loadAverages: [Double]
    /// Fastest first. Empty when the kinds of cores could not be told apart.
    let clusters: [CoreCluster]
}

/// Cores of the same kind.
struct CoreCluster: Equatable, Sendable {
    let name: String
    /// Positions in `CPUUsage.cores`.
    let cores: [Int]

    /// - Parameters:
    ///   - types: the kind of each core, "P" or "E", as the device tree names it.
    ///   - levels: names and sizes from the kernel, which calls them "Performance" and "Efficiency".
    static func make(types: [Int: String], levels: [(name: String, count: Int)]) -> [CoreCluster] {
        let kinds = Dictionary(grouping: types.keys, by: { types[$0] ?? "" }).mapValues { $0.sorted() }
        let clusters = levels.compactMap { level -> CoreCluster? in
            let sameSize = kinds.filter { $0.value.count == level.count }
            // A new kind of core may have a letter that does not match its name. Its size is enough if it is unique.
            let match = sameSize.first { level.name.hasPrefix($0.key) } ?? (sameSize.count == 1 ? sameSize.first : nil)
            return match.map { CoreCluster(name: level.name, cores: $0.value) }
        }
        let cores = clusters.flatMap(\.cores)
        return cores.count == types.count && Set(cores).count == types.count ? clusters : []
    }

    static func ofThisMac() -> [CoreCluster] {
        var types: [Int: String] = [:]
        for core in IORegistryEntry(path: "IODeviceTree:/cpus")?.children(in: kIODeviceTreePlane) ?? [] {
            guard let id = core.number("logical-cpu-id"), let type = core.property("cluster-type") as? Data else { continue }
            types[Int(id)] = String(decoding: type.prefix { $0 != 0 }, as: UTF8.self)
        }
        let levelCount = sysctlValue("hw.nperflevels", as: Int32.self) ?? 0
        let levels = (0..<max(levelCount, 0)).compactMap { level -> (String, Int)? in
            guard let name = sysctlString("hw.perflevel\(level).name"),
                  let count = sysctlValue("hw.perflevel\(level).logicalcpu", as: Int32.self) else { return nil }
            return (name, Int(count))
        }
        return make(types: types, levels: levels)
    }
}

public struct CPUDetailsSampler: Sampler {
    private let clusters = CoreCluster.ofThisMac()

    public init() {}

    public func sample() -> CPUDetails? {
        var averages = [0.0, 0, 0]
        guard getloadavg(&averages, 3) == 3 else { return nil }
        return CPUDetails(loadAverages: averages, clusters: clusters)
    }

    public func reset() {}
}

/// Reads a text sysctl value.
func sysctlString(_ name: String) -> String? {
    var size = 0
    guard sysctlbyname(name, nil, &size, nil, 0) == 0, size > 0 else { return nil }
    var bytes = [UInt8](repeating: 0, count: size)
    guard sysctlbyname(name, &bytes, &size, nil, 0) == 0 else { return nil }
    return String(decoding: bytes.prefix { $0 != 0 }, as: UTF8.self)
}
