import IOKit.ps
import Testing
@testable import BetterStatsCore

@Suite struct BatteryTests {
    private func source(_ changes: [String: Any] = [:]) -> [String: Any] {
        let base: [String: Any] = [
            kIOPSTypeKey: kIOPSInternalBatteryType, kIOPSCurrentCapacityKey: 74, kIOPSMaxCapacityKey: 100,
            kIOPSIsChargingKey: false, kIOPSPowerSourceStateKey: kIOPSBatteryPowerValue,
            kIOPSTimeToEmptyKey: 310, kIOPSTimeToFullChargeKey: 0,
        ]
        return base.merging(changes) { $1 }
    }

    @Test func onBattery() throws {
        let reading = try #require(BatteryReading(powerSource: source()))
        #expect(reading.charge == 0.74)
        #expect(!reading.isCharging && !reading.isPluggedIn)
        #expect(reading.minutesLeft == 310)
        #expect(reading.symbol == "battery.75percent")
    }

    @Test func charging() throws {
        let reading = try #require(BatteryReading(powerSource: source([
            kIOPSIsChargingKey: true, kIOPSPowerSourceStateKey: kIOPSACPowerValue, kIOPSTimeToFullChargeKey: 87,
        ])))
        #expect(reading.isCharging && reading.isPluggedIn)
        #expect(reading.minutesLeft == 87)
        #expect(reading.symbol == "battery.100percent.bolt")
    }

    @Test func timeIsMissingWhileMacOSWorksItOut() {
        #expect(BatteryReading(powerSource: source([kIOPSTimeToEmptyKey: -1]))?.minutesLeft == nil)
    }

    @Test func ignoresOtherPowerSources() {
        #expect(BatteryReading(powerSource: source([kIOPSTypeKey: "UPS"])) == nil)
        #expect(BatteryReading(powerSource: [:]) == nil)
    }

    @Test(arguments: [(3, 0), (20, 25), (50, 50), (80, 75), (95, 100)])
    func symbolFollowsTheCharge(percent: Int, level: Int) {
        #expect(BatteryReading(powerSource: source([kIOPSCurrentCapacityKey: percent]))?.symbol == "battery.\(level)percent")
    }
}
