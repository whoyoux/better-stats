import Testing
@testable import BetterStatsCore

@Suite struct TemperatureTests {
    @Test(arguments: [
        ("pACC MTR Temp Sensor7", TemperatureSensorKind.cpu), ("eACC MTR Temp Sensor0", .cpu), ("GPU MTR Temp Sensor1", .gpu),
        ("NAND CH0 temp", .ssd), ("gas gauge battery", .battery), ("PMU tdie3", .die), ("PMU2 tdie3", .die),
    ])
    func knowsTheSensors(name: String, kind: TemperatureSensorKind) {
        #expect(TemperatureSensorKind(sensorName: name) == kind)
    }

    @Test func ignoresOtherSensors() {
        for name in ["PMU tdev1", "PMU tcal", "ISP MTR Temp Sensor5", ""] {
            #expect(TemperatureSensorKind(sensorName: name) == nil)
        }
    }

    @Test func groupsValues() {
        let reading = TemperatureReading([(.cpu, 40), (.cpu, 50), (.gpu, 45), (.die, 90)])
        #expect(reading.cpu == .init(average: 45, highest: 50))
        #expect(reading.gpu == .init(average: 45, highest: 45))
        #expect(reading.ssd == nil)
    }

    @Test func aSwitchedOffPartHasNoTemperature() {
        #expect(TemperatureReading([(.gpu, 30), (.gpu, 30)]).gpu == nil)
        // One core cluster can sleep while the other works.
        #expect(TemperatureReading([(.cpu, 30), (.cpu, 44)]).cpu?.average == 44)
        // For parts that never switch off, 30 is a real temperature.
        #expect(TemperatureReading([(.battery, 30)]).battery?.average == 30)
    }

    @Test func fallsBackToTheDieWhenNoCPUSensorIsKnown() {
        #expect(TemperatureReading([(.die, 41), (.die, 43)]).cpu?.average == 42)
    }

    @Test func ignoresImpossibleValues() {
        #expect(TemperatureReading([(.cpu, -21.6), (.cpu, 45), (.cpu, 300)]).cpu == .init(average: 45, highest: 45))
    }
}
