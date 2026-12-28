/// Turns a pair of growing byte counters into bytes per second.
struct RateCounter {
    private var previous: (source: String, first: UInt64, second: UInt64, time: ContinuousClock.Instant)?

    /// Nil for the first sample, when the source changed, and when a counter went backwards because it was reset.
    mutating func rates(
        source: String, _ first: UInt64, _ second: UInt64, at time: ContinuousClock.Instant = .now
    ) -> (Double, Double)? {
        defer { previous = (source, first, second, time) }
        guard let previous, previous.source == source, first >= previous.first, second >= previous.second else { return nil }
        let seconds = previous.time.duration(to: time) / .seconds(1)
        guard seconds > 0 else { return nil }
        return (Double(first - previous.first) / seconds, Double(second - previous.second) / seconds)
    }
}
