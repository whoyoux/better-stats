import Testing
@testable import BetterStatsCore

@Suite struct RateCounterTests {
    private let start = ContinuousClock.now

    @Test func dividesByTheTimeThatReallyPassed() throws {
        var counter = RateCounter()
        let first = counter.rates(source: "en0", 1000, 50, at: start)
        #expect(first == nil)
        let second = counter.rates(source: "en0", 7000, 150, at: start + .seconds(4))
        let rates = try #require(second)
        #expect(rates == (1500, 25))
    }

    @Test func startsOverWhenTheInterfaceChanges() throws {
        var counter = RateCounter()
        _ = counter.rates(source: "en0", 1_000_000, 0, at: start)
        let afterChange = counter.rates(source: "utun4", 2_000_000, 0, at: start + .seconds(1))
        #expect(afterChange == nil)
        let next = counter.rates(source: "utun4", 2_000_500, 0, at: start + .seconds(2))
        #expect(try #require(next).0 == 500)
    }

    @Test func startsOverWhenACounterIsReset() throws {
        var counter = RateCounter()
        _ = counter.rates(source: "en0", 1000, 1000, at: start)
        let afterReset = counter.rates(source: "en0", 1100, 10, at: start + .seconds(1))
        #expect(afterReset == nil)
        let next = counter.rates(source: "en0", 1200, 30, at: start + .seconds(2))
        #expect(try #require(next) == (100, 20))
    }

    @Test func addsUpWhatWasCounted() {
        var counter = RateCounter()
        _ = counter.rates(source: "en0", 1000, 10, at: start)
        _ = counter.rates(source: "en0", 1500, 30, at: start + .seconds(3))
        // Traffic during a break is not counted, but the total stays.
        counter.restart()
        _ = counter.rates(source: "en0", 9000, 90, at: start + .seconds(60))
        _ = counter.rates(source: "en0", 9100, 91, at: start + .seconds(63))
        #expect(counter.total == (600, 21))
    }

    @Test func needsTimeToPass() {
        var counter = RateCounter()
        _ = counter.rates(source: "en0", 1, 1, at: start)
        let sameMoment = counter.rates(source: "en0", 2, 2, at: start)
        #expect(sameMoment == nil)
    }
}

@Suite struct DiskSpaceTests {
    @Test func usedFraction() {
        #expect(DiskSpace(free: 25, total: 100).usedFraction == 0.75)
    }

    @Test func readsThisMac() throws {
        let space = try #require(DiskSpaceSampler().sample())
        #expect(space.free > 0 && space.free < space.total)
    }
}
