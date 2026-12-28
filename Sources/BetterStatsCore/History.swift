/// Keeps the most recent values in a fixed amount of memory.
public struct History: Sendable {
    public static let defaultCapacity = 60

    public let capacity: Int
    private var storage: [Double] = []
    /// Index of the oldest value once the buffer is full.
    private var oldest = 0

    public init(capacity: Int = History.defaultCapacity) {
        precondition(capacity > 0)
        self.capacity = capacity
        storage.reserveCapacity(capacity)
    }

    public mutating func append(_ value: Double) {
        if storage.count < capacity {
            storage.append(value)
        } else {
            storage[oldest] = value
            oldest = (oldest + 1) % capacity
        }
    }

    /// Oldest first.
    public var values: [Double] { Array(storage[oldest...] + storage[..<oldest]) }
}
