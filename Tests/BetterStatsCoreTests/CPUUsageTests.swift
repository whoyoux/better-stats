import Testing
@testable import BetterStatsCore

@Suite struct CPUUsageTests {
    @Test func sharesComeFromTickDeltas() throws {
        let old = [CPUTicks(user: 100, system: 50, nice: 0, idle: 850), CPUTicks(user: 10, system: 10, nice: 10, idle: 10)]
        let new = [CPUTicks(user: 130, system: 60, nice: 10, idle: 900), CPUTicks(user: 10, system: 10, nice: 10, idle: 110)]
        let usage = try #require(CPUUsage(from: old, to: new))
        #expect(usage.user == 0.2)
        #expect(usage.system == 0.05)
        #expect(usage.total == 0.25)
        #expect(usage.cores == [0.5, 0])
    }

    @Test func countersMayWrapAround() throws {
        let old = [CPUTicks(user: .max - 9, system: 5, nice: 0, idle: .max - 29)]
        let new = [CPUTicks(user: 10, system: 5, nice: 0, idle: 50)]
        let usage = try #require(CPUUsage(from: old, to: new))
        #expect(usage.total == 0.2)
    }

    @Test func rejectsSamplesThatCannotBeCompared() {
        let core = CPUTicks(user: 1, system: 1, nice: 1, idle: 1)
        #expect(CPUUsage(from: [core], to: [core]) == nil)
        #expect(CPUUsage(from: [core], to: [core, core]) == nil)
    }

    @Test func readsThisMac() async throws {
        var sampler = CPUSampler()
        let first = sampler.sample()
        #expect(first == nil)
        try await Task.sleep(for: .milliseconds(200))
        let second = sampler.sample()
        let usage = try #require(second)
        #expect((0...1).contains(usage.total))
        #expect(!usage.cores.isEmpty)
        sampler.reset()
        let afterReset = sampler.sample()
        #expect(afterReset == nil)
    }
}
