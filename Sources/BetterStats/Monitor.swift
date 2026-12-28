import AppKit
import BetterStatsCore
import Observation

/// Keeps `readings` up to date for what is on screen, and reads nothing else.
@Observable final class Monitor {
    private(set) var readings = Readings(temperatureUnit: .celsius)
    /// Called after each reading of a module.
    @ObservationIgnored var onChange: (Module) -> Void = { _ in }

    /// Modules in the menu bar.
    @ObservationIgnored var visible: Set<Module> = [] { didSet { update() } }
    /// Settings show the value of every module, also of those that are off.
    @ObservationIgnored var showsPreviews = false { didSet { update() } }
    /// The module whose panel is open.
    @ObservationIgnored var openPanel: Module? {
        didSet {
            guard openPanel != oldValue else { return }
            update()
            updateTick()
            scheduler.remove(Self.detailsID)
            scheduler.remove(Self.processesID)
            readings.clearDetails()
            if let openPanel { startDetails(of: openPanel) }
        }
    }

    /// How often most modules are read.
    @ObservationIgnored var refreshInterval = Duration.seconds(3) { didSet { updateTick() } }

    var temperatureUnit: UnitTemperature {
        get { readings.temperatureUnit }
        set {
            guard newValue != readings.temperatureUnit else { return }
            readings.temperatureUnit = newValue
            onChange(.temperature)
        }
    }

    /// When values turn orange and red. Nil keeps everything plain.
    var limits: [Module: Limits]? {
        get { readings.limits }
        set {
            guard newValue != readings.limits else { return }
            readings.limits = newValue
            for module in running { onChange(module) }
        }
    }

    private static let detailsID = "details"
    private static let processesID = "processes"
    private let scheduler: Scheduler
    @ObservationIgnored private var running: Set<Module> = []
    @ObservationIgnored private var batteryMonitor: BatteryMonitor?

    init(scheduler: Scheduler) {
        self.scheduler = scheduler
    }

    private func update() {
        // These two panels show a temperature, even when the module with all temperatures is hidden.
        var needed = openPanel == .gpu || openPanel == .ssd ? visible.union([.temperature]) : visible
        if showsPreviews { needed = Set(Module.allCases) }
        let before = running
        running = needed
        for module in before.subtracting(needed) { stop(module) }
        for module in needed.subtracting(before) { start(module) }
    }

    /// An open panel is worth looking at only if it moves, even when the menu bar is refreshed slowly.
    private func updateTick() {
        scheduler.setTick(openPanel == nil ? refreshInterval : min(refreshInterval, .seconds(3)))
    }

    private func start(_ module: Module) {
        switch module {
        case .cpu: read(module, every: Scheduler.everyTick, with: CPUSampler.init, into: \.cpu)
        case .gpu: read(module, every: Scheduler.everyTick, with: GPUSampler.init, into: \.gpu)
        case .ram: read(module, every: Scheduler.everyTick, with: MemorySampler.init, into: \.ram)
        case .ssd: read(module, every: .seconds(60), with: DiskSpaceSampler.init, into: \.ssd)
        case .network: read(module, every: Scheduler.everyTick, with: NetworkSampler.init, into: \.network)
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
        scheduler.add(id, every: Scheduler.everyTick, makeSampler: makeSampler) { [weak self] in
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
