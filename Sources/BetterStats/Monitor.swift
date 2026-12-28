import AppKit
import BetterStatsCore

/// Keeps `readings` up to date for what is on screen, and reads nothing else.
final class Monitor {
    private(set) var readings = Readings(temperatureUnit: .preferred)
    /// Called after each reading of a module.
    var onChange: (Module) -> Void = { _ in }

    /// Modules in the menu bar.
    var visible: Set<Module> = [] { didSet { update() } }
    /// The module whose panel is open.
    var openPanel: Module? {
        didSet {
            guard openPanel != oldValue else { return }
            update()
            scheduler.remove(Self.detailsID)
            scheduler.remove(Self.processesID)
            readings.clearDetails()
            if let openPanel { startDetails(of: openPanel) }
        }
    }

    private static let detailsID = "details"
    private static let processesID = "processes"
    private let scheduler: Scheduler
    private var running: Set<Module> = []
    private var batteryMonitor: BatteryMonitor?

    init(scheduler: Scheduler) {
        self.scheduler = scheduler
    }

    private func update() {
        // These two panels show a temperature, even when the module with all temperatures is hidden.
        let needed = openPanel == .gpu || openPanel == .ssd ? visible.union([.temperature]) : visible
        let before = running
        running = needed
        for module in before.subtracting(needed) { stop(module) }
        for module in needed.subtracting(before) { start(module) }
    }

    private func start(_ module: Module) {
        switch module {
        case .cpu: read(module, every: .seconds(3), with: CPUSampler.init, into: \.cpu)
        case .gpu: read(module, every: .seconds(3), with: GPUSampler.init, into: \.gpu)
        case .ram: read(module, every: .seconds(3), with: MemorySampler.init, into: \.ram)
        case .ssd: read(module, every: .seconds(60), with: DiskSpaceSampler.init, into: \.ssd)
        case .network: read(module, every: .seconds(3), with: NetworkSampler.init, into: \.network)
        case .temperature: read(module, every: .seconds(6), with: TemperatureSampler.init, into: \.temperature)
        case .power: read(module, every: .seconds(6), with: PowerSampler.init, into: \.power)
        case .battery: batteryMonitor = BatteryMonitor { [weak self] in self?.store($0, of: module, into: \.battery) }
        }
    }

    /// Reads what only the panel of this module shows.
    private func startDetails(of module: Module) {
        if let metric = module.processMetric {
            readDetails(of: module, id: Self.processesID, with: { ProcessSampler(metric) }, into: \.processes)
        }
        switch module {
        case .cpu: readDetails(of: module, with: CPUDetailsSampler.init, into: \.cpuDetails)
        case .ssd: readDetails(of: module, with: DiskActivitySampler.init, into: \.diskActivity)
        case .network: readDetails(of: module, with: NetworkDetailsSampler.init, into: \.networkDetails)
        case .battery: readDetails(of: module, with: BatteryDetailsSampler.init, into: \.batteryDetails)
        case .gpu, .ram, .temperature, .power: break
        }
    }

    private func stop(_ module: Module) {
        if module == .battery { batteryMonitor = nil } else { scheduler.remove(module.rawValue) }
        // The past must not reappear in the chart when the module is shown again.
        readings.clear(module)
    }

    private func read<S: Sampler>(
        _ module: Module,
        every interval: Duration,
        with makeSampler: @escaping @Sendable () -> S,
        into path: WritableKeyPath<Readings, S.Reading?> & Sendable
    ) {
        scheduler.add(module.rawValue, every: interval, makeSampler: makeSampler) { [weak self] in
            self?.store($0, of: module, into: path)
        }
    }

    private func readDetails<S: Sampler>(
        of module: Module,
        id: String = detailsID,
        with makeSampler: @escaping @Sendable () -> S,
        into path: WritableKeyPath<Readings, S.Reading?> & Sendable
    ) {
        scheduler.add(id, every: .seconds(3), makeSampler: makeSampler) { [weak self] in
            // A slow reading can arrive when another panel is already open, which must not show it.
            guard let self, openPanel == module else { return }
            store($0, of: module, into: path)
        }
    }

    private func store<Reading>(_ reading: Reading?, of module: Module, into path: WritableKeyPath<Readings, Reading?>) {
        guard running.contains(module) else { return }
        readings[keyPath: path] = reading
        onChange(module)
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
