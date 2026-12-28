import AppKit
import BetterStatsCore

/// Creates the menu bar items and connects each one to its readings.
final class MenuBar {
    private let scheduler: Scheduler
    private let style: ItemStyle
    private let temperatureUnit = UnitTemperature.preferred
    private var items: [Module: StatusItemController] = [:]
    private var batteryMonitor: BatteryMonitor?

    init(scheduler: Scheduler, style: ItemStyle) {
        self.scheduler = scheduler
        self.style = style
    }

    /// Shows exactly these modules. A hidden module has no item and is not sampled.
    func show(_ modules: Set<Module>) {
        for module in items.keys where !modules.contains(module) { hide(module) }
        // macOS usually puts each new item to the left of the earlier ones, so start from the right.
        for module in Module.allCases.reversed() where modules.contains(module) && items[module] == nil {
            if module == .battery && BatteryMonitor.read() == nil { continue }
            items[module] = StatusItemController(module: module, style: style)
            startReading(module)
        }
    }

    private func hide(_ module: Module) {
        scheduler.remove(module.rawValue)
        if module == .battery { batteryMonitor = nil }
        items[module]?.remove()
        items[module] = nil
    }

    private func startReading(_ module: Module) {
        switch module {
        case .cpu:
            sample(module, every: .seconds(3), with: CPUSampler.init) { .value(Format.percent($0?.total)) }
        case .gpu:
            sample(module, every: .seconds(3), with: GPUSampler.init) { .value(Format.percent($0?.utilization)) }
        case .ram:
            sample(module, every: .seconds(3), with: MemorySampler.init) { .value(Format.percent($0?.fraction)) }
        case .ssd:
            sample(module, every: .seconds(60), with: DiskSpaceSampler.init) { .value(Format.percent($0?.usedFraction)) }
        case .network:
            sample(module, every: .seconds(3), with: NetworkSampler.init) {
                .rates(down: Format.rate($0?.download), up: Format.rate($0?.upload))
            }
        case .temperature:
            sample(module, every: .seconds(6), with: TemperatureSampler.init) { [temperatureUnit] in
                .value(Format.temperature($0?.cpu?.average, in: temperatureUnit))
            }
        case .power:
            sample(module, every: .seconds(6), with: PowerSampler.init) { .value(Format.watts($0?.system)) }
        case .battery:
            batteryMonitor = BatteryMonitor { [weak self] in
                self?.items[module]?.show(.value(Format.percent($0?.charge)), symbol: $0?.symbol)
            }
        }
    }

    private func sample<S: Sampler>(
        _ module: Module,
        every interval: Duration,
        with makeSampler: @escaping @Sendable () -> S,
        text: @escaping (S.Reading?) -> ItemText
    ) {
        scheduler.add(module.rawValue, every: interval, makeSampler: makeSampler) { [weak self] reading in
            self?.items[module]?.show(text(reading))
        }
    }
}

private extension UnitTemperature {
    /// The unit chosen in System Settings, or the usual one for the region.
    static var preferred: UnitTemperature {
        switch UserDefaults.standard.string(forKey: "AppleTemperatureUnit") {
        case "Celsius": .celsius
        case "Fahrenheit": .fahrenheit
        default: UnitTemperature(forLocale: .current)
        }
    }
}
