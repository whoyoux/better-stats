/// Turns intervals into multiples of one shared tick, so the app wakes once for every module that is due.
struct TickSchedule: Sendable {
    let base: Duration

    /// How many ticks pass between two samples. Rounded to the nearest tick, never less than one.
    func multiple(for interval: Duration) -> Int {
        max(1, Int((interval / base).rounded()))
    }

    func isDue(_ interval: Duration, atTick tick: Int) -> Bool {
        tick.isMultiple(of: multiple(for: interval))
    }
}
