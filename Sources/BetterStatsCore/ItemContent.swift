/// How a menu bar item shows its value.
public enum ItemStyle: String, CaseIterable, Sendable {
    /// A small label above the value.
    case label
    /// An SF Symbol next to the value.
    case symbol
}

/// Everything visible in one menu bar item. Two equal contents look the same, so there is nothing to redraw.
public struct ItemContent: Equatable, Sendable {
    public var label: String
    public var symbol: String
    public var value: String
    public var style: ItemStyle

    public init(label: String, symbol: String, value: String, style: ItemStyle) {
        self.label = label
        self.symbol = symbol
        self.value = value
        self.style = style
    }
}

public enum Format {
    /// Shown in place of a reading that is not available.
    public static let missing = "–"

    /// A fraction from 0 to 1 as a whole percentage.
    public static func percent(_ fraction: Double?) -> String {
        guard let fraction, fraction.isFinite else { return missing }
        return "\(Int((min(max(fraction, 0), 1) * 100).rounded()))%"
    }
}
