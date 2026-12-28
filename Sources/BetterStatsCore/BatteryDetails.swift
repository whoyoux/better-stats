import Foundation
import Synchronization

/// What the battery panel shows besides the charge.
public struct BatteryDetails: Equatable, Sendable {
    /// The "Maximum Capacity" from System Settings, for example "94%".
    let health: String?
    let cycles: Int?
    /// In watts: positive while charging, negative while the Mac runs on the battery.
    let power: Double?
}

public struct BatteryDetailsSampler: Sampler {
    private let battery = IORegistryEntry(service: "AppleSmartBattery")

    public init() {}

    public func sample() -> BatteryDetails? {
        guard let battery else { return nil }
        var power: Double?
        if let milliamps = battery.number("Amperage"), let millivolts = battery.number("Voltage") {
            power = Double(milliamps) * Double(millivolts) / 1_000_000
        }
        return BatteryDetails(health: BatteryHealth.current(), cycles: battery.number("CycleCount").map(Int.init), power: power)
    }

    public func reset() {}
}

/// Battery health as macOS shows it. The capacities in the I/O Registry give a slightly different number, so this asks
/// `system_profiler`, which takes about 0.2 s. Health changes over months, so once a day is enough.
enum BatteryHealth {
    private static let cache = Mutex<(health: String?, date: Date)?>(nil)

    static func current() -> String? {
        cache.withLock { cache in
            if let cache, cache.date.timeIntervalSinceNow > -86_400 { return cache.health }
            let output = outputOfTool("/usr/sbin/system_profiler", ["SPPowerDataType", "-json"])
            let health = output.flatMap(parse)
            cache = (health, .now)
            return health
        }
    }

    static func parse(_ json: Data) -> String? {
        let report = try? JSONSerialization.jsonObject(with: json) as? [String: Any]
        let sections = report?["SPPowerDataType"] as? [[String: Any]] ?? []
        return sections.lazy
            .compactMap { $0["sppower_battery_health_info"] as? [String: Any] }
            .compactMap { $0["sppower_battery_health_maximum_capacity"] as? String }
            .first
    }
}

/// Runs a command line tool and returns what it prints. Nil when it fails.
func outputOfTool(_ path: String, _ arguments: [String]) -> Data? {
    let process = Process()
    process.executableURL = URL(filePath: path)
    process.arguments = arguments
    // Numbers with a decimal point, whatever the user's region is.
    process.environment = ["LC_ALL": "C"]
    let output = Pipe()
    process.standardOutput = output
    process.standardError = FileHandle.nullDevice
    process.standardInput = FileHandle.nullDevice
    do { try process.run() } catch { return nil }
    let data = try? output.fileHandleForReading.readToEnd()
    process.waitUntilExit()
    return process.terminationStatus == 0 ? data : nil
}
