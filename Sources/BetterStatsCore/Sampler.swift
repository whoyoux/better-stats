/// Reads one kind of hardware metric. Samplers may keep state between calls and are used from one place at a time:
/// the scheduler's queue.
public protocol Sampler: SendableMetatype {
    associatedtype Reading: Sendable

    /// The current reading, or nil when there is none, for example before a rate has two samples to compare.
    mutating func sample() -> Reading?

    /// Forgets earlier samples. Called after a pause, so that no rate is computed across it.
    mutating func reset()
}
