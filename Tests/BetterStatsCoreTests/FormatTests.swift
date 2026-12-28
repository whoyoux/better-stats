import Foundation
import Testing
@testable import BetterStatsCore

@Suite struct FormatTests {
    @Test(arguments: [(0.0, "0%"), (0.234, "23%"), (0.235, "24%"), (0.996, "100%"), (1.2, "100%"), (-0.1, "0%")])
    func percent(fraction: Double, text: String) {
        #expect(Format.percent(fraction) == text)
    }

    @Test(arguments: [
        (0.0, "0 KB/s"), (499, "0 KB/s"), (84_200, "84 KB/s"), (999_400, "999 KB/s"), (999_600, "1.0 MB/s"),
        (1_240_000, "1.2 MB/s"), (9_940_000, "9.9 MB/s"), (9_960_000, "10 MB/s"), (999_600_000, "1.0 GB/s"), (-5, "0 KB/s"),
    ])
    func rate(bytesPerSecond: Double, text: String) {
        #expect(Format.rate(bytesPerSecond) == text)
    }

    @Test func temperature() {
        #expect(Format.temperature(46.6, in: .celsius) == "47°C")
        #expect(Format.temperature(46.6, in: .fahrenheit) == "116°F")
    }

    @Test(arguments: [(0.44, "0.4W"), (9.61, "9.6W"), (9.96, "10W"), (12.5, "13W"), (104, "104W")])
    func watts(value: Double, text: String) {
        #expect(Format.watts(value) == text)
    }

    @Test(arguments: [
        (UInt64(0), "0 KB"), (870 << 20, "870 MB"), (1023 << 20, "1 GB"), (16 << 30, "16 GB"), (10_945_000_000, "10.2 GB"),
    ])
    func memory(bytes: UInt64, text: String) {
        #expect(Format.memory(bytes) == text)
    }

    @Test(arguments: [
        (UInt64(84_200), "84 KB"), (999_600, "1 MB"), (84_400_000, "84 MB"), (1_240_000_000, "1.2 GB"),
        (118_300_000_000, "118 GB"), (2_000_000_000_000, "2 TB"),
    ])
    func storage(bytes: UInt64, text: String) {
        #expect(Format.storage(bytes) == text)
    }

    @Test func duration() {
        #expect(Format.duration(minutes: 5) == "0:05")
        #expect(Format.duration(minutes: 412) == "6:52")
    }

    @Test func missingValues() {
        for value in [nil, Double.nan, .infinity] {
            #expect(Format.percent(value) == "–")
            #expect(Format.rate(value) == "–")
            #expect(Format.temperature(value, in: .celsius) == "–")
            #expect(Format.watts(value) == "–")
        }
    }
}
