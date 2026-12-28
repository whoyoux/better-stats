import Testing
@testable import BetterStatsCore

@Suite struct GPUTests {
    @Test func readsStatistics() throws {
        let usage = try #require(GPUUsage(statistics: ["Device Utilization %": 31, "In use system memory": 1_315_700_736]))
        #expect(usage.utilization == 0.31)
        #expect(usage.memory == 1_315_700_736)
    }

    @Test func isMissingWithoutUtilization() {
        #expect(GPUUsage(statistics: ["In use system memory": 1]) == nil)
    }
}
