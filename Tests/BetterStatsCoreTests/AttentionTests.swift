import Testing
@testable import BetterStatsCore

@Suite struct AttentionTests {
    private let limits = Limits(warning: 80, critical: 95)

    private func levels(_ values: [Int?], _ limits: Limits, needsProof: Bool = true) -> [Attention] {
        var meter = AttentionMeter()
        return values.map {
            meter.add($0, limits: limits, needsProof: needsProof)
            return meter.level
        }
    }

    @Test func aSinglePeakStaysPlain() {
        #expect(levels([50, 99, 50, 99, 50], limits) == [.normal, .normal, .normal, .normal, .normal])
    }

    @Test func aHigherLevelHasToLast() {
        #expect(levels([79, 80, 80], limits) == [.normal, .normal, .warning])
        #expect(levels([95, 99], limits) == [.normal, .critical])
        // Only the lower limit was reached twice.
        #expect(levels([99, 85, 99, 99], limits) == [.normal, .warning, .warning, .critical])
    }

    @Test func movingAroundALimitDoesNotFlicker() {
        #expect(levels([82, 82, 79, 81, 75, 78], limits) == [.normal, .warning, .warning, .warning, .warning, .warning])
        #expect(levels([82, 82, 74, 81], limits) == [.normal, .warning, .normal, .normal])
        #expect(levels([99, 99, 90, 89, 74], limits) == [.normal, .critical, .critical, .warning, .normal])
    }

    @Test func aMissingReadingIsPlain() {
        #expect(levels([99, 99, nil, 99], limits) == [.normal, .critical, .normal, .normal])
    }

    @Test func theBatteryCountsDown() {
        let battery = Limits(warning: 20, critical: 10)
        #expect(levels([21, 20, 11, 10, 15, 16, 25, 26], battery, needsProof: false)
            == [.normal, .warning, .warning, .critical, .critical, .warning, .warning, .normal])
    }

    @Test func choicesKeepOrangeBeforeRed() {
        for module in Module.allCases {
            guard let limits = module.defaultLimits else { continue }
            #expect(module.accepts(limits), "\(module)")
        }
        #expect(Module.cpu.warningChoices(for: limits).last == 90)
        #expect(Module.cpu.criticalChoices(for: limits) == [85, 90, 95, 100])
        #expect(Module.battery.warningChoices(for: Limits(warning: 20, critical: 10)).first == 15)
        #expect(Module.battery.criticalChoices(for: Limits(warning: 20, critical: 10)) == [5, 10, 15])
        #expect(!Module.cpu.accepts(Limits(warning: 95, critical: 80)))
        #expect(!Module.ram.accepts(limits))
    }

    // MARK: - Readings

    private func cpu(_ percent: UInt32) -> CPUUsage? {
        CPUUsage(from: [CPUTicks()], to: [CPUTicks(user: percent * 10, system: 0, idle: (100 - percent) * 10)])
    }

    private func battery(_ percent: Int, pluggedIn: Bool) -> BatteryReading? {
        BatteryReading(powerSource: [
            "Type": "InternalBattery", "Current Capacity": percent, "Max Capacity": 100,
            "Power Source State": pluggedIn ? "AC Power" : "Battery Power",
        ])
    }

    @Test func itemAndPanelShowTheSameLevel() {
        var readings = Readings(temperatureUnit: .celsius)
        readings.limits = [.cpu: limits]
        readings.cpu = cpu(97)
        #expect(readings.attention(for: .cpu) == .normal)
        readings.cpu = cpu(97)
        #expect(readings.attention(for: .cpu) == .critical)
        #expect(readings.item(for: .cpu, style: .label).attention == .critical)
        #expect(readings.panel(for: .cpu).attention == .critical)
        readings.clear(.cpu)
        #expect(readings.attention(for: .cpu) == .normal)
    }

    @Test func voiceOverReadsTheWholeItem() {
        var readings = Readings(temperatureUnit: .celsius)
        func spoken(_ module: Module) -> String {
            readings.text(for: module).spoken(title: module.title, attention: readings.attention(for: module))
        }
        #expect(spoken(.cpu) == "CPU, not available")
        #expect(spoken(.network) == "Network, download not available, upload not available")
        readings.limits = [.ssd: Limits(warning: 85, critical: 95)]
        readings.ssd = DiskSpace(free: 140, total: 1000)
        #expect(spoken(.ssd) == "SSD, 86%, needs attention")
        readings.ssd = DiskSpace(free: 30, total: 1000)
        #expect(spoken(.ssd) == "SSD, 97%, critical")
    }

    @Test func newLimitsApplyAtOnce() {
        var readings = Readings(temperatureUnit: .celsius)
        readings.cpu = cpu(60)
        readings.limits = [.cpu: Limits(warning: 55, critical: 95)]
        #expect(readings.attention(for: .cpu) == .warning)
        readings.limits = [.cpu: Limits(warning: 65, critical: 95)]
        #expect(readings.attention(for: .cpu) == .normal)
        readings.limits = [.cpu: Limits(warning: 50, critical: 55)]
        #expect(readings.attention(for: .cpu) == .critical)
        readings.limits = nil
        #expect(readings.attention(for: .cpu) == .normal)
    }

    @Test func aFullDiskIsColouredByTheFirstReading() {
        var readings = Readings(temperatureUnit: .celsius)
        readings.limits = [.ssd: Limits(warning: 85, critical: 95)]
        readings.ssd = DiskSpace(free: 40, total: 1000)
        #expect(readings.attention(for: .ssd) == .critical)
        // 84.6% is shown as 85%.
        readings.ssd = DiskSpace(free: 500, total: 1000)
        readings.ssd = DiskSpace(free: 154, total: 1000)
        #expect(readings.attention(for: .ssd) == .warning)
    }

    @Test func aLowBatteryIsPlainWhilePluggedIn() {
        var readings = Readings(temperatureUnit: .celsius)
        readings.limits = [.battery: Limits(warning: 20, critical: 10)]
        readings.battery = battery(8, pluggedIn: false)
        #expect(readings.attention(for: .battery) == .critical)
        readings.battery = battery(8, pluggedIn: true)
        #expect(readings.attention(for: .battery) == .normal)
    }

    @Test func ramFollowsTheMemoryPressure() {
        func memory(_ pressure: MemoryUsage.Pressure) -> MemoryUsage {
            MemoryUsage(app: 99, wired: 0, compressed: 0, total: 100, swapUsed: 0, pressure: pressure)
        }
        var readings = Readings(temperatureUnit: .celsius)
        readings.limits = [:]
        readings.ram = memory(.normal)
        #expect(readings.attention(for: .ram) == .normal)
        readings.ram = memory(.warning)
        #expect(readings.attention(for: .ram) == .warning)
        readings.ram = memory(.critical)
        #expect(readings.attention(for: .ram) == .critical)
        readings.limits = nil
        #expect(readings.attention(for: .ram) == .normal)
    }
}
