import Foundation

/// The latest reading of every module, with the recent past for the charts. Turns readings into what is shown.
public struct Readings: Sendable {
    public var temperatureUnit: UnitTemperature

    // A missing reading leaves no gap in the chart.

    public var cpu: CPUUsage? { didSet { if let cpu { cpuHistory.append(cpu.total) } } }
    public var gpu: GPUUsage? { didSet { if let gpu { gpuHistory.append(gpu.utilization) } } }
    public var ram: MemoryUsage? { didSet { if let ram { ramHistory.append(ram.fraction) } } }
    public var ssd: DiskSpace?
    public var network: NetworkActivity? {
        didSet {
            guard let network else { return }
            downloadHistory.append(network.download)
            uploadHistory.append(network.upload)
        }
    }
    public var temperature: TemperatureReading? {
        didSet { if let average = temperature?.cpu?.average { temperatureHistory.append(average) } }
    }
    public var power: PowerReading? { didSet { if let power { powerHistory.append(power.system) } } }
    public var battery: BatteryReading?

    private var cpuHistory = History()
    private var gpuHistory = History()
    private var ramHistory = History()
    private var downloadHistory = History()
    private var uploadHistory = History()
    private var temperatureHistory = History()
    private var powerHistory = History()

    public init(temperatureUnit: UnitTemperature) {
        self.temperatureUnit = temperatureUnit
    }

    /// Forgets a module that is no longer read.
    public mutating func clear(_ module: Module) {
        switch module {
        case .cpu: (cpu, cpuHistory) = (nil, History())
        case .gpu: (gpu, gpuHistory) = (nil, History())
        case .ram: (ram, ramHistory) = (nil, History())
        case .ssd: ssd = nil
        case .network: (network, downloadHistory, uploadHistory) = (nil, History(), History())
        case .temperature: (temperature, temperatureHistory) = (nil, History())
        case .power: (power, powerHistory) = (nil, History())
        case .battery: battery = nil
        }
    }

    // MARK: - Menu bar

    /// The value of a menu bar item, which is also the big number in the panel.
    public func text(for module: Module) -> ItemText {
        switch module {
        case .cpu: .value(Format.percent(cpu?.total))
        case .gpu: .value(Format.percent(gpu?.utilization))
        case .ram: .value(Format.percent(ram?.fraction))
        case .ssd: .value(Format.percent(ssd?.usedFraction))
        case .network: .rates(down: Format.rate(network?.download), up: Format.rate(network?.upload))
        case .temperature: .value(Format.temperature(temperature?.cpu?.average, in: temperatureUnit))
        case .power: .value(Format.watts(power?.system))
        case .battery: .value(Format.percent(battery?.charge))
        }
    }

    /// Replaces the module's usual symbol. Nil for modules whose symbol never changes.
    public func symbol(for module: Module) -> String? {
        module == .battery ? battery?.symbol : nil
    }

    // MARK: - Panels

    public func panel(for module: Module) -> PanelContent {
        PanelContent(title: module.title, value: text(for: module), chart: chart(for: module))
    }

    private func chart(for module: Module) -> PanelContent.Chart {
        switch module {
        case .cpu: .lines([cpuHistory.values], scale: 1)
        case .gpu: .lines([gpuHistory.values], scale: 1)
        case .ram: .lines([ramHistory.values], scale: 1)
        case .ssd: .level(ssd?.usedFraction)
        case .network: Self.growing([downloadHistory.values, uploadHistory.values], atLeast: 100_000)
        case .temperature: .lines([temperatureHistory.values], scale: 110)
        case .power: Self.growing([powerHistory.values], atLeast: 10)
        case .battery: .level(battery?.charge)
        }
    }

    /// For values without a natural maximum. The minimum scale keeps tiny changes from looking like peaks.
    private static func growing(_ lines: [[Double]], atLeast minimum: Double) -> PanelContent.Chart {
        .lines(lines, scale: max(minimum, (lines.joined().max() ?? 0) * 1.1))
    }
}
