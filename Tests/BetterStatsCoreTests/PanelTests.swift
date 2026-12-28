import CoreGraphics
import Foundation
import Testing
@testable import BetterStatsCore

@Suite struct PanelPlacementTests {
    let screen = CGRect(x: 0, y: 88, width: 1680, height: 932)
    let size = CGSize(width: 260, height: 300)

    private func frame(itemAt x: CGFloat, on screen: CGRect? = nil) -> CGRect {
        PanelPlacement.frame(of: size, under: CGRect(x: x, y: 1020, width: 50, height: 30), on: screen ?? self.screen)
    }

    @Test func centredUnderTheItem() {
        #expect(frame(itemAt: 800) == CGRect(x: 695, y: 714, width: 260, height: 300))
    }

    @Test func staysOnScreenAtBothEdges() {
        #expect(frame(itemAt: 1640).maxX == 1672)
        #expect(frame(itemAt: 0).minX == 8)
    }

    @Test func usesTheEdgesOfASecondDisplay() {
        let left = CGRect(x: -1920, y: 0, width: 1920, height: 1050)
        #expect(frame(itemAt: -40, on: left).maxX == -8)
        #expect(frame(itemAt: -1910, on: left).minX == -1912)
    }

    /// The panel grows downwards when rows are added.
    @Test func topEdgeDoesNotDependOnTheHeight() {
        let item = CGRect(x: 800, y: 1020, width: 50, height: 30)
        let tall = PanelPlacement.frame(of: CGSize(width: 260, height: 500), under: item, on: screen)
        #expect(tall.maxY == frame(itemAt: 800).maxY)
    }
}

@Suite struct ReadingsTests {
    var readings = Readings(temperatureUnit: .celsius)

    @Test func everythingIsMissingAtFirst() {
        for module in Module.allCases {
            switch readings.text(for: module) {
            case .value(let value): #expect(value == Format.missing)
            case .rates(let down, let up): #expect(down == Format.missing && up == Format.missing)
            }
        }
    }

    @Test mutating func keepsThePastForTheChart() {
        for power in [6.0, 8, 7] { readings.power = PowerReading(system: power, adapter: nil) }
        readings.power = nil
        #expect(readings.panel(for: .power).chart == .lines([[6, 8, 7]], scale: 10))
        #expect(readings.text(for: .power) == .value(Format.missing))
    }

    @Test mutating func scaleFollowsTheHighestOfBothLines() {
        readings.network = NetworkActivity(interface: "en0", download: 1_000_000, upload: 2_000_000, totalDownload: 0, totalUpload: 0)
        guard case .lines(let lines, let scale) = readings.panel(for: .network).chart else { return #expect(Bool(false)) }
        #expect(lines == [[1_000_000], [2_000_000]])
        #expect(abs(scale - 2_200_000) < 1)
    }

    @Test mutating func aHiddenModuleForgetsThePast() {
        readings.power = PowerReading(system: 6, adapter: nil)
        readings.clear(.power)
        #expect(readings.panel(for: .power).chart == .lines([[]], scale: 10))
    }
}

@Suite struct PanelRowsTests {
    var readings = Readings(temperatureUnit: .celsius)

    private func value(_ label: String, in module: Module) -> String? {
        readings.panel(for: module).rows.first { $0.label == label }?.value
    }

    @Test mutating func temperaturesAndTheirAbsence() {
        readings.temperature = TemperatureReading([(.cpu, 44), (.cpu, 50), (.gpu, 30)])
        #expect(value("Hottest point", in: .temperature) == "50°C")
        // The sensors exist, but the GPU is switched off.
        #expect(value("GPU", in: .temperature) == "Idle")
        #expect(value("Temperature", in: .gpu) == "Idle")
        // This Mac has no battery and no known SSD sensor.
        #expect(value("Battery", in: .temperature) == nil)
        #expect(value("Temperature", in: .ssd) == nil)

        readings.temperature = TemperatureReading([(.cpu, 44)])
        #expect(value("GPU", in: .temperature) == Format.missing)
    }

    @Test mutating func averageAndHighestPower() {
        for power in [6.0, 12, 9] { readings.power = PowerReading(system: power, adapter: nil) }
        #expect(value("Average since launch", in: .power) == "9.0 W")
        #expect(value("Highest since launch", in: .power) == "12 W")
        #expect(value("From the adapter", in: .power) == nil)
        readings.power = PowerReading(system: 6, adapter: 28.4)
        #expect(value("From the adapter", in: .power) == "28 W")
    }

    @Test mutating func batteryStates() {
        func battery(charging: Bool, pluggedIn: Bool, minutes: Int) -> BatteryReading? {
            BatteryReading(powerSource: [
                "Type": "InternalBattery", "Current Capacity": 74, "Max Capacity": 100, "Is Charging": charging,
                "Power Source State": pluggedIn ? "AC Power" : "Battery Power", "Time to Empty": minutes, "Time to Full Charge": minutes,
            ])
        }
        readings.battery = battery(charging: false, pluggedIn: false, minutes: 185)
        #expect(value("Time left", in: .battery) == "3:05")
        readings.battery = battery(charging: true, pluggedIn: true, minutes: -1)
        #expect(value("Until full", in: .battery) == "Calculating…")
        readings.battery = battery(charging: false, pluggedIn: true, minutes: 0)
        #expect(value("State", in: .battery) == "Plugged in")

        readings.batteryDetails = BatteryDetails(health: nil, cycles: 119, power: -8.24)
        #expect(value("Draining at", in: .battery) == "8.2 W")
        #expect(value("Health", in: .battery) == Format.missing)
        readings.batteryDetails = BatteryDetails(health: "94%", cycles: 119, power: 0)
        #expect(value("Draining at", in: .battery) == nil && value("Charging at", in: .battery) == nil)
    }

    @Test mutating func coresAreGrouped() {
        let ticks = [0, 25, 50, 100].map { CPUTicks(user: $0, idle: 100 - $0) }
        readings.cpu = CPUUsage(from: ticks.map { _ in CPUTicks() }, to: ticks)
        readings.cpuDetails = CPUDetails(loadAverages: [1, 2, 3], clusters: [
            CoreCluster(name: "Performance", cores: [2, 3]), CoreCluster(name: "Efficiency", cores: [0, 1]),
        ])
        #expect(readings.panel(for: .cpu).cores == [.init(name: "Performance", loads: [0.5, 1]), .init(name: "Efficiency", loads: [0, 0.25])])
        #expect(value("Load average", in: .cpu) == "1.00  2.00  3.00")

        readings.cpuDetails = CPUDetails(loadAverages: [1, 2, 3], clusters: [])
        #expect(readings.panel(for: .cpu).cores == [.init(name: "Cores", loads: [0, 0.25, 0.5, 1])])
        readings.clearDetails()
        #expect(readings.panel(for: .cpu).cores.isEmpty)
    }
}

@Suite struct DetailsTests {
    @Test func coreClusters() {
        let types = [0: "E", 1: "E", 2: "P", 3: "P", 4: "P", 5: "P"]
        #expect(CoreCluster.make(types: types, levels: [("Performance", 4), ("Efficiency", 2)]) == [
            CoreCluster(name: "Performance", cores: [2, 3, 4, 5]), CoreCluster(name: "Efficiency", cores: [0, 1]),
        ])
        // Equal sizes are told apart by the letter.
        let even = [0: "E", 1: "P"]
        #expect(CoreCluster.make(types: even, levels: [("Performance", 1), ("Efficiency", 1)]).map(\.cores) == [[1], [0]])
        // An unknown letter is fine if only one group has that size.
        #expect(CoreCluster.make(types: [0: "X", 1: "P", 2: "P"], levels: [("Super", 1), ("Performance", 2)]).map(\.cores) == [[0], [1, 2]])
        // Better no groups than wrong ones.
        #expect(CoreCluster.make(types: [0: "X", 1: "Y"], levels: [("Super", 1), ("Performance", 1)]).isEmpty)
        #expect(CoreCluster.make(types: types, levels: [("Performance", 4)]).isEmpty)
    }

    @Test func batteryHealth() {
        let report = #"{"SPPowerDataType": [{"_name": "other"}, {"sppower_battery_health_info": {"sppower_battery_health_maximum_capacity": "94%"}}]}"#
        #expect(BatteryHealth.parse(Data(report.utf8)) == "94%")
        #expect(BatteryHealth.parse(Data(#"{"SPPowerDataType": []}"#.utf8)) == nil)
        #expect(BatteryHealth.parse(Data("not JSON".utf8)) == nil)
    }

    @Test func connectionNames() {
        #expect(NetworkDetailsSampler.fallbackName(of: "utun4") == "VPN")
        #expect(NetworkDetailsSampler.fallbackName(of: "en9") == "en9")
    }

    @Test func toolThatFails() {
        #expect(outputOfTool("/usr/bin/false", []) == nil)
        #expect(outputOfTool("/does/not/exist", []) == nil)
        #expect(outputOfTool("/bin/echo", ["hello"]) == Data("hello\n".utf8))
    }

    @Test func readsThisMac() throws {
        let cpu = try #require(CPUDetailsSampler().sample())
        #expect(cpu.loadAverages.count == 3)
        #expect(cpu.loadAverages.allSatisfy { $0 >= 0 })
    }
}
