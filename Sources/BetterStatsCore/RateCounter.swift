/// Turns a pair of growing byte counters into bytes per second, and adds up what was counted.
struct RateCounter {
    private(set) var total: (first: UInt64, second: UInt64) = (0, 0)
    private var previous: (source: String, first: UInt64, second: UInt64, time: ContinuousClock.Instant)?

    /// Nil for the first sample, when the source changed, and when a counter went backwards because it was reset.
    mutating func rates(
        source: String, _ first: UInt64, _ second: UInt64, at time: ContinuousClock.Instant = .now
    ) -> (Double, Double)? {
        defer { previous = (source, first, second, time) }
        guard let previous, previous.source == source, first >= previous.first, second >= previous.second else { return nil }
        let seconds = previous.time.duration(to: time) / .seconds(1)
        guard seconds > 0 else { return nil }
        let change = (first - previous.first, second - previous.second)
        total = (total.first + change.0, total.second + change.1)
        return (Double(change.0) / seconds, Double(change.1) / seconds)
    }

    /// Starts again after a break. Keeps the total.
    mutating func restart() {
        previous = nil
    }
}
