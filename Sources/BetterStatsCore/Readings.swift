import Foundation

/// The latest reading of every module, with the recent past for the charts. Turns readings into what is shown.
public struct Readings: Sendable {
    public var temperatureUnit: UnitTemperature
    /// When values turn orange and red. Nil keeps everything plain.
    public var limits: [Module: Limits]? {
        didSet { if limits != oldValue { for module in Module.allCases { updateAttention(of: module, atOnce: true) } } }
    }

    // A missing reading leaves no gap in the chart.

    public var cpu: CPUUsage? {
        didSet {
            if let cpu { cpuHistory.append(cpu.total) }
            updateAttention(of: .cpu)
        }
    }
    public var gpu: GPUUsage? {
        didSet {
            if let gpu { gpuHistory.append(gpu.utilization) }
            updateAttention(of: .gpu)
        }
    }
    public var ram: MemoryUsage? { didSet { if let ram { ramHistory.append(ram.fraction) } } }
    public var ssd: DiskSpace? { didSet { updateAttention(of: .ssd) } }
    public var network: NetworkActivity? {
        didSet {
            guard let network else { return }
            downloadHistory.append(network.download)
            uploadHistory.append(network.upload)
        }
    }
    public var temperature: TemperatureReading? {
        didSet {
            if let average = temperature?.cpu?.average { temperatureHistory.append(average) }
            updateAttention(of: .temperature)
        }
    }
    public var power: PowerReading? {
        didSet {
            guard let power else { return }
            powerHistory.append(power.system)
            powerSum += power.system
            powerCount += 1
            powerPeak = max(powerPeak, power.system)
        }
    }
    public var battery: BatteryReading? { didSet { updateAttention(of: .battery) } }

    // Only read while the panel that shows them is open.

    public var cpuDetails: CPUDetails?
    public var diskActivity: DiskActivity?
    public var networkDetails: NetworkDetails?
    public var batteryDetails: BatteryDetails?
    public var processes: [ProcessUse]?

    private var cpuHistory = History()
    private var gpuHistory = History()
    private var ramHistory = History()
    private var downloadHistory = History()
    private var uploadHistory = History()
    private var temperatureHistory = History()
    private var powerHistory = History()
    private var powerSum = 0.0
    private var powerCount = 0
    private var powerPeak = 0.0
    private var meters: [Module: AttentionMeter] = [:]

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
        case .power: (power, powerHistory, powerSum, powerCount, powerPeak) = (nil, History(), 0, 0, 0)
        case .battery: battery = nil
        }
    }

    /// Forgets what is only read while a panel is open.
    public mutating func clearDetails() {
        (cpuDetails, diskActivity, networkDetails, batteryDetails, processes) = (nil, nil, nil, nil, nil)
    }

    // MARK: - Colours

    /// Always normal for modules without limits, and for all while the colours are off.
    public func attention(for module: Module) -> Attention {
        guard limits != nil else { return .normal }
        guard module == .ram else { return meters[module]?.level ?? .normal }
        return switch ram?.pressure {
        case .critical: .critical
        case .warning: .warning
        case .normal, nil: .normal
        }
    }

    /// - Parameter atOnce: does not wait for a second reading, because the user is changing the limits.
    private mutating func updateAttention(of module: Module, atOnce: Bool = false) {
        guard let limits = limits?[module] else {
            meters[module] = nil
            return
        }
        // These two change slowly, and the next reading may be minutes away.
        let isSteady = module == .ssd || module == .battery
        var meter = atOnce ? AttentionMeter() : meters[module] ?? AttentionMeter()
        meter.add(wholeValue(of: module), limits: limits, needsProof: !isSteady && !atOnce)
        meters[module] = meter
    }

    /// Rounded like the text on screen, so that the colour changes together with the number.
    private func wholeValue(of module: Module) -> Int? {
        func percent(_ fraction: Double?) -> Int? { fraction.map { Int(($0 * 100).rounded()) } }
        return switch module {
        case .cpu: percent(cpu?.total)
        case .gpu: percent(gpu?.utilization)
        case .ssd: percent(ssd?.usedFraction)
        case .temperature: (temperature?.cpu?.average).map { Int($0.rounded()) }
        // There is nothing to do about a low battery that is plugged in.
        case .battery: battery?.isPluggedIn == false ? percent(battery?.charge) : nil
        case .ram, .network, .power: nil
        }
    }

    // MARK: - Menu bar

    public func item(for module: Module, style: ItemStyle) -> ItemContent {
        ItemContent(
            label: module.label, symbol: battery.flatMap { module == .battery ? $0.symbol : nil } ?? module.symbol,
            text: text(for: module), style: style, attention: attention(for: module)
        )
    }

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

    // MARK: - Panels

    public func panel(for module: Module) -> PanelContent {
        var content = PanelContent(title: module.title, value: text(for: module), chart: chart(for: module), rows: rows(for: module))
        content.attention = attention(for: module)
        switch module {
        case .cpu: content.cores = cores
        case .temperature: content.title = "CPU Temperature"
        case .power: content.value = .value(Format.watts(power?.system, spaced: true))
        default: break
        }
        return content
    }

    private func rows(for module: Module) -> [PanelContent.Row] {
        switch module {
        case .cpu:
            let load = cpuDetails?.loadAverages.map { String(format: "%.2f", $0) }.joined(separator: "  ")
            return [
                .init("User", Format.percent(cpu?.user)),
                .init("System", Format.percent(cpu?.system)),
                .init("Load average", load ?? Format.missing),
            ]
        case .gpu:
            return [
                .init("Memory", Format.memory(gpu?.memory)),
                .init("Temperature", temperature?.isGPUOff == true ? "Idle" : degrees(temperature?.gpu?.average)),
            ]
        case .ram:
            return [
                .init("Used", part(ram?.used, of: ram?.total, Format.memory)),
                .init("App", Format.memory(ram?.app)),
                .init("Wired", Format.memory(ram?.wired)),
                .init("Compressed", Format.memory(ram?.compressed)),
                .init("Swap", Format.memory(ram?.swapUsed)),
                .init("Pressure", ram?.pressure?.name ?? Format.missing),
            ]
        case .ssd:
            return [
                .init("Free", part(ssd?.free, of: ssd?.total, Format.storage)),
                .init("Read", Format.rate(diskActivity?.read)),
                .init("Write", Format.rate(diskActivity?.written)),
            ] + optional("Temperature", temperature?.ssd.map { degrees($0.average) })
        case .network:
            let total = network.map { "↓ \(Format.storage($0.totalDownload))  ↑ \(Format.storage($0.totalUpload))" }
            return [
                .init("Connection", networkDetails?.connection ?? Format.missing),
                .init("IP address", networkDetails?.address ?? Format.missing),
                .init("Since launch", total ?? Format.missing),
            ]
        case .temperature:
            return [
                .init("Hottest point", degrees(temperature?.cpu?.highest)),
                .init("GPU", temperature?.isGPUOff == true ? "Idle" : degrees(temperature?.gpu?.average)),
            ]
                + optional("SSD", temperature?.ssd.map { degrees($0.average) })
                + optional("Battery", temperature?.battery.map { degrees($0.average) })
                + [.init("Thermal state", temperature?.thermalState.name ?? Format.missing)]
        case .power:
            return [
                .init("Average since launch", Format.watts(powerCount > 0 ? powerSum / Double(powerCount) : nil, spaced: true)),
                .init("Highest since launch", Format.watts(powerCount > 0 ? powerPeak : nil, spaced: true)),
            ] + optional("From the adapter", power?.adapter.map { Format.watts($0, spaced: true) })
        case .battery:
            return [batteryState] + batteryPower + [
                .init("Health", batteryDetails?.health ?? Format.missing),
                .init("Cycles", batteryDetails?.cycles.map(String.init) ?? Format.missing),
            ]
        }
    }

    /// Performance cores first. All cores together when their kinds are not known.
    private var cores: [PanelContent.CoreGroup] {
        guard let loads = cpu?.cores, let clusters = cpuDetails?.clusters else { return [] }
        guard !clusters.isEmpty, clusters.flatMap(\.cores).allSatisfy(loads.indices.contains) else {
            return [.init(name: "Cores", loads: loads)]
        }
        return clusters.map { cluster in .init(name: cluster.name, loads: cluster.cores.map { loads[$0] }) }
    }

    private var batteryState: PanelContent.Row {
        guard let battery else { return .init("Time left", Format.missing) }
        let time = battery.minutesLeft.map(Format.duration)
        if battery.isCharging { return .init("Until full", time ?? "Calculating…") }
        return battery.isPluggedIn ? .init("State", "Plugged in") : .init("Time left", time ?? "Calculating…")
    }

    /// Nothing while the battery is neither charging nor in use.
    private var batteryPower: [PanelContent.Row] {
        guard let power = batteryDetails?.power, abs(power) >= 0.05 else { return [] }
        return [.init(power > 0 ? "Charging at" : "Draining at", Format.watts(abs(power), spaced: true))]
    }

    private func degrees(_ celsius: Double?) -> String { Format.temperature(celsius, in: temperatureUnit) }

    private func part(_ value: UInt64?, of total: UInt64?, _ format: (UInt64?) -> String) -> String {
        guard let value, let total else { return Format.missing }
        return "\(format(value)) of \(format(total))"
    }

    /// For a part that not every Mac has.
    private func optional(_ label: String, _ value: String?) -> [PanelContent.Row] {
        value.map { [.init(label, $0)] } ?? []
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

private extension MemoryUsage.Pressure {
    var name: String {
        switch self {
        case .normal: "Normal"
        case .warning: "High"
        case .critical: "Critical"
        }
    }
}

private extension ProcessInfo.ThermalState {
    var name: String {
        switch self {
        case .nominal: "Normal"
        case .fair: "Fair"
        case .serious: "Serious"
        case .critical: "Critical"
        @unknown default: Format.missing
        }
    }
}
