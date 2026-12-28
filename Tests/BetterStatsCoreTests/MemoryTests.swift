import Testing
@testable import BetterStatsCore

@Suite struct MemoryTests {
    @Test func usedMemoryIsAppPlusWiredPlusCompressed() {
        let usage = MemoryUsage(
            pages: MemoryPages(anonymous: 500, purgeable: 100, wired: 200, compressor: 40),
            pageSize: 16, total: 16_000, swapUsed: 7, pressure: .normal
        )
        #expect(usage.app == 6400)
        #expect(usage.wired == 3200)
        #expect(usage.compressed == 640)
        #expect(usage.fraction == 0.64)
    }

    @Test func purgeableNeverMakesAppMemoryNegative() {
        let usage = MemoryUsage(
            pages: MemoryPages(anonymous: 1, purgeable: 2, wired: 0, compressor: 0),
            pageSize: 16, total: 16_000, swapUsed: 0, pressure: nil
        )
        #expect(usage.app == 0)
    }

    @Test func readsThisMac() throws {
        let usage = try #require(MemorySampler().sample())
        #expect(usage.used > 0 && usage.used < usage.total)
        #expect(usage.pressure != nil)
    }

    @Test func sysctlChecksNameAndSize() {
        #expect(sysctlValue("hw.memsize", as: UInt64.self) != nil)
        #expect(sysctlValue("hw.memsize", as: UInt8.self) == nil)
        #expect(sysctlValue("hw.no-such-value", as: UInt64.self) == nil)
    }
}
