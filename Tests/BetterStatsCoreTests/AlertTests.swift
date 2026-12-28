import Foundation
import Testing
@testable import BetterStatsCore

@Suite struct AlertTests {
    private let start = ContinuousClock.now
    private var readings = Readings(temperatureUnit: .celsius)

    private mutating func setCPU(_ percent: UInt32) {
        readings.cpu = CPUUsage(from: [CPUTicks()], to: [CPUTicks(user: percent * 10, system: 0, idle: (100 - percent) * 10)])
    }

    private mutating func setBattery(_ percent: Int, pluggedIn: Bool = false) {
        readings.battery = BatteryReading(powerSource: [
            "Type": "InternalBattery", "Current Capacity": percent, "Max Capacity": 100, "Time to Empty": 48,
            "Power Source State": pluggedIn ? "AC Power" : "Battery Power",
        ])
    }

    /// Reads the CPU every 3 seconds and returns the seconds at which a notification came.
    private mutating func run(_ watcher: inout AlertWatcher, from first: Int, to last: Int, percent: UInt32) -> [Int] {
        setCPU(percent)
        return stride(from: first, through: last, by: 3).filter {
            watcher.check(.cpu, readings, thermalState: .nominal, now: start + .seconds($0)) != nil
        }
    }

    @Test mutating func aBusyCPUIsReportedAfterAMinute() {
        var watcher = AlertWatcher()
        #expect(run(&watcher, from: 0, to: 300, percent: 95) == [60])
    }

    @Test mutating func aShortPauseStartsTheMinuteAgain() {
        var watcher = AlertWatcher()
        #expect(run(&watcher, from: 0, to: 57, percent: 95) == [])
        #expect(run(&watcher, from: 60, to: 60, percent: 89) == [])
        #expect(run(&watcher, from: 63, to: 150, percent: 90) == [120])
    }

    /// In eco mode a reading comes only every 10 seconds, and not to the millisecond.
    @Test mutating func theMinuteStartsBeforeTheFirstHighReading() {
        var watcher = AlertWatcher()
        setCPU(75)
        #expect(watcher.check(.cpu, readings, thermalState: .nominal, now: start) == nil)
        setCPU(95)
        let reports = (1...12).filter {
            watcher.check(.cpu, readings, thermalState: .nominal, now: start + .milliseconds($0 * 9_990)) != nil
        }
        #expect(reports == [6])
    }

    @Test mutating func anAlertThatWasRefusedComesAgain() {
        var watcher = AlertWatcher()
        #expect(run(&watcher, from: 0, to: 60, percent: 95) == [60])
        watcher.forget(.cpu)
        #expect(run(&watcher, from: 63, to: 150, percent: 95) == [120])
    }

    @Test mutating func aNewProblemWaitsForTheCooldown() {
        var watcher = AlertWatcher()
        #expect(run(&watcher, from: 0, to: 60, percent: 95) == [60])
        #expect(run(&watcher, from: 63, to: 63, percent: 10) == [])
        #expect(run(&watcher, from: 66, to: 3000, percent: 95) == [1860])
    }

    @Test mutating func timeAsleepDoesNotCount() {
        var watcher = AlertWatcher()
        #expect(run(&watcher, from: 0, to: 30, percent: 95) == [])
        #expect(run(&watcher, from: 3600, to: 3700, percent: 95) == [3660])
    }

    @Test mutating func aFullDiskIsReportedOnce() {
        var watcher = AlertWatcher()
        readings.ssd = DiskSpace(free: 18_200_000_000, total: 500_000_000_000)
        let message = watcher.check(.ssd, readings, thermalState: .nominal, now: start)
        #expect(message == AlertMessage(title: "The SSD is almost full", body: "Only 18.2 GB is free."))
        // Hours later it is still full, but the user already knows.
        #expect(watcher.check(.ssd, readings, thermalState: .nominal, now: start + .seconds(36_000)) == nil)
        // Turning the alert off and on starts again.
        watcher.forget(.ssd)
        #expect(watcher.check(.ssd, readings, thermalState: .nominal, now: start + .seconds(36_060)) != nil)
    }

    @Test mutating func theBatteryIsReportedOnlyWhileInUse() {
        var watcher = AlertWatcher()
        setBattery(21)
        #expect(watcher.check(.battery, readings, thermalState: .nominal, now: start) == nil)
        setBattery(20, pluggedIn: true)
        #expect(watcher.check(.battery, readings, thermalState: .nominal, now: start) == nil)
        setBattery(20)
        #expect(watcher.check(.battery, readings, thermalState: .nominal, now: start)?.body == "20% is left, about 0:48 hours.")
    }

    @Test func heatComesFromMacOS() {
        var watcher = AlertWatcher()
        #expect(watcher.check(.heat, readings, thermalState: .fair, now: start) == nil)
        #expect(watcher.check(.heat, readings, thermalState: .serious, now: start) != nil)
        #expect(watcher.check(.heat, readings, thermalState: .critical, now: start + .seconds(60)) == nil)
    }

    @Test func missingReadingsAreNoProblem() {
        var watcher = AlertWatcher()
        for alert in Alert.allCases {
            #expect(watcher.check(alert, readings, thermalState: .nominal, now: start) == nil)
        }
    }
}
