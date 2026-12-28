/// How much attention a value needs. Shown as plain, orange and red text.
public enum Attention: Int, Comparable, Sendable {
    case normal, warning, critical

    public static func < (left: Self, right: Self) -> Bool { left.rawValue < right.rawValue }
}

/// The values at which a module turns orange and red, in percent or °C. The battery turns orange first and red lower
/// down, everything else higher up.
public struct Limits: Equatable, Sendable {
    public let warning: Int
    public let critical: Int

    public init(warning: Int, critical: Int) {
        self.warning = warning
        self.critical = critical
    }

    /// - Parameter margin: also counts values that are this close to a limit.
    func attention(at value: Int, margin: Int = 0) -> Attention {
        func isReached(_ limit: Int) -> Bool { critical < warning ? value - margin <= limit : value + margin >= limit }
        return isReached(critical) ? .critical : isReached(warning) ? .warning : .normal
    }
}

/// Keeps a colour from flickering while a value moves around a limit.
struct AttentionMeter: Sendable {
    /// How far past a limit a value has to go back before the colour changes back.
    private static let margin = 5

    private(set) var level = Attention.normal
    private var previous = Attention.normal

    /// - Parameter needsProof: a higher level has to last for two values. For values that jump.
    mutating func add(_ value: Int?, limits: Limits, needsProof: Bool) {
        guard let value else {
            self = AttentionMeter()
            return
        }
        let current = limits.attention(at: value)
        let proven = needsProof ? min(current, previous) : current
        previous = current
        level = max(proven, min(level, limits.attention(at: value, margin: Self.margin)))
    }
}

extension Module {
    /// Nil for modules without limits. RAM has none, because macOS fills it on purpose. It follows the memory pressure instead.
    public var defaultLimits: Limits? {
        switch self {
        case .cpu, .gpu: Limits(warning: 80, critical: 95)
        case .ssd, .temperature: Limits(warning: 85, critical: 95)
        case .battery: Limits(warning: 20, critical: 10)
        case .ram, .network, .power: nil
        }
    }

    /// What the user can choose from.
    private var limitChoices: [Int] {
        switch self {
        case .cpu, .gpu, .ssd: Array(stride(from: 50, through: 100, by: 5))
        case .temperature: Array(stride(from: 60, through: 105, by: 5))
        case .battery: Array(stride(from: 5, through: 50, by: 5))
        case .ram, .network, .power: []
        }
    }

    /// Orange always comes before red.
    public func warningChoices(for limits: Limits) -> [Int] {
        limitChoices.filter { self == .battery ? $0 > limits.critical : $0 < limits.critical }
    }

    public func criticalChoices(for limits: Limits) -> [Int] {
        limitChoices.filter { self == .battery ? $0 < limits.warning : $0 > limits.warning }
    }

    func accepts(_ limits: Limits) -> Bool {
        warningChoices(for: limits).contains(limits.warning) && criticalChoices(for: limits).contains(limits.critical)
    }
}
