import Dispatch
import Testing
@testable import BetterStatsCore

@Suite struct TickScheduleTests {
    let schedule = TickSchedule(base: .seconds(3))

    @Test(arguments: [(3, 1), (6, 2), (60, 20), (1, 1), (7, 2)])
    func intervalsBecomeMultiplesOfTheTick(seconds: Int, ticks: Int) {
        #expect(schedule.multiple(for: .seconds(seconds)) == ticks)
    }

    /// At every speed from Settings, the fastest modules run on each tick and the others stay close to their interval.
    @Test(arguments: [(2, 3, 30), (3, 2, 20), (5, 1, 12), (10, 1, 6)])
    func otherTicks(base: Int, sixSeconds: Int, minute: Int) {
        let schedule = TickSchedule(base: .seconds(base))
        #expect(schedule.multiple(for: Scheduler.everyTick) == 1)
        #expect(schedule.multiple(for: .seconds(6)) == sixSeconds)
        #expect(schedule.multiple(for: .seconds(60)) == minute)
    }

    @Test func slowModulesShareTicksWithFastOnes() {
        let due = (0..<7).filter { schedule.isDue(.seconds(9), atTick: $0) }
        #expect(due == [0, 3, 6])
    }
}

/// Counts up from 1. Like a rate, it has no reading right after a reset.
private struct FakeSampler: Sampler {
    private var count = 0
    private var isPrimed = false

    mutating func sample() -> Int? {
        defer { isPrimed = true }
        guard isPrimed else { return nil }
        count += 1
        return count
    }

    mutating func reset() { isPrimed = false }
}

@MainActor private final class Inbox {
    var readings: [Int?] = []
}

@Suite @MainActor struct SchedulerTests {
    private let scheduler = Scheduler(tick: .seconds(3), usesTimer: false)

    private func add(_ id: String, every interval: Duration) -> Inbox {
        let inbox = Inbox()
        scheduler.add(id, every: interval, makeSampler: { FakeSampler() }, update: { inbox.readings.append($0) })
        return inbox
    }

    /// Updates are queued on the main thread before `fire()` returns, so one more pass through the queue delivers them.
    private func fire(times: Int = 1) async {
        for _ in 0..<times { await scheduler.fire() }
        await withCheckedContinuation { done in DispatchQueue.main.async { done.resume() } }
    }

    @Test func samplesEachModuleAtItsOwnInterval() async {
        let fast = add("fast", every: .seconds(3)), slow = add("slow", every: .seconds(9))
        await fire(times: 6)
        #expect(fast.readings == [1, 2, 3, 4, 5, 6])
        #expect(slow.readings == [1, 2])
    }

    @Test func doesNothingWhilePausedAndDropsTheFirstDeltaAfterwards() async {
        let inbox = add("cpu", every: .seconds(3))
        await fire()
        scheduler.setPaused(true, for: .displaySleep)
        scheduler.setPaused(true, for: .systemSleep)
        await fire(times: 3)
        scheduler.setPaused(false, for: .systemSleep)
        await fire(times: 3)
        #expect(inbox.readings == [1])

        // Resuming primes the sampler again without showing a missing value.
        scheduler.setPaused(false, for: .displaySleep)
        await fire()
        #expect(inbox.readings == [1, 2])
    }

    @Test func theTickCanChange() async {
        let fast = add("fast", every: Scheduler.everyTick), slow = add("slow", every: .seconds(6))
        await fire(times: 2)
        #expect(fast.readings.count == 2 && slow.readings.count == 1)
        // Ten seconds between ticks is already slower than six.
        scheduler.setTick(.seconds(10))
        await fire(times: 2)
        #expect(fast.readings.count == 4 && slow.readings.count == 3)
    }

    @Test func removedModulesAreNotSampled() async {
        let inbox = add("cpu", every: .seconds(3))
        await fire()
        scheduler.remove("cpu")
        await fire(times: 2)
        #expect(inbox.readings == [1])
    }
}
