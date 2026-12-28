import Foundation
import IOKit.ps

public struct BatteryReading: Equatable, Sendable {
    /// From 0 to 1.
    public let charge: Double
    public let isCharging: Bool
    public let isPluggedIn: Bool
    /// Until empty, or until full while charging. Nil while macOS is still working it out.
    public let minutesLeft: Int?

    init?(powerSource: [String: Any]) {
        guard powerSource[kIOPSTypeKey] as? String == kIOPSInternalBatteryType,
              let current = powerSource[kIOPSCurrentCapacityKey] as? Int,
              let maximum = powerSource[kIOPSMaxCapacityKey] as? Int, maximum > 0 else { return nil }
        charge = Double(current) / Double(maximum)
        isCharging = powerSource[kIOPSIsChargingKey] as? Bool ?? false
        isPluggedIn = powerSource[kIOPSPowerSourceStateKey] as? String == kIOPSACPowerValue
        let minutes = powerSource[isCharging ? kIOPSTimeToFullChargeKey : kIOPSTimeToEmptyKey] as? Int
        minutesLeft = minutes.flatMap { $0 > 0 ? $0 : nil }
    }

    public var symbol: String {
        if isCharging { return "battery.100percent.bolt" }
        let level = switch charge {
        case ..<0.125: 0
        case ..<0.375: 25
        case ..<0.625: 50
        case ..<0.875: 75
        default: 100
        }
        return "battery.\(level)percent"
    }
}

/// Reports the battery when macOS says that it changed, so there is nothing to poll.
@MainActor public final class BatteryMonitor {
    private let update: (BatteryReading?) -> Void
    private var source: CFRunLoopSource?

    /// Nil on Macs without a battery.
    public static func read() -> BatteryReading? {
        let info = IOPSCopyPowerSourcesInfo().takeRetainedValue()
        let sources = IOPSCopyPowerSourcesList(info).takeRetainedValue() as [CFTypeRef]
        return sources.lazy
            .compactMap { IOPSGetPowerSourceDescription(info, $0)?.takeUnretainedValue() as? [String: Any] }
            .compactMap(BatteryReading.init)
            .first
    }

    public init(update: @escaping (BatteryReading?) -> Void) {
        self.update = update
        let context = Unmanaged.passUnretained(self).toOpaque()
        // The callback comes from the main run loop, where the source is added below.
        source = IOPSNotificationCreateRunLoopSource({ context in
            guard let context else { return }
            let monitor = Unmanaged<BatteryMonitor>.fromOpaque(context).takeUnretainedValue()
            MainActor.assumeIsolated { monitor.update(BatteryMonitor.read()) }
        }, context)?.takeRetainedValue()
        if let source { CFRunLoopAddSource(CFRunLoopGetMain(), source, .defaultMode) }
        update(Self.read())
    }

    isolated deinit {
        if let source { CFRunLoopSourceInvalidate(source) }
    }
}
