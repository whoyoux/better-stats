import Testing
@testable import BetterStatsCore

@Suite struct FormatTests {
    @Test(arguments: [(0.0, "0%"), (0.234, "23%"), (0.235, "24%"), (0.996, "100%"), (1.2, "100%"), (-0.1, "0%")])
    func percent(fraction: Double, text: String) {
        #expect(Format.percent(fraction) == text)
    }

    @Test func missingValues() {
        #expect(Format.percent(nil) == "–")
        #expect(Format.percent(.nan) == "–")
    }
}
