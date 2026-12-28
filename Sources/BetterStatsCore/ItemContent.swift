/// How a menu bar item shows its value.
public enum ItemStyle: String, CaseIterable, Sendable {
    /// A small label above the value.
    case label
    /// An SF Symbol next to the value.
    case symbol
}

public enum ItemText: Equatable, Sendable {
    case value(String)
    /// Two lines with arrows. Looks the same in both styles.
    case rates(down: String, up: String)

    /// What VoiceOver reads, for example "CPU, 97%, critical".
    public func spoken(title: String, attention: Attention) -> String {
        func known(_ value: String) -> String { value == Format.missing ? "not available" : value }
        let value = switch self {
        case .value(let value): known(value)
        case .rates(let down, let up): "download \(known(down)), upload \(known(up))"
        }
        return switch attention {
        case .normal: "\(title), \(value)"
        case .warning: "\(title), \(value), needs attention"
        case .critical: "\(title), \(value), critical"
        }
    }
}

/// Everything visible in one menu bar item. Two equal contents look the same, so there is nothing to redraw.
public struct ItemContent: Equatable, Sendable {
    public var label: String
    public var symbol: String
    public var text: ItemText
    public var style: ItemStyle
    /// Sets the colour of the text.
    public var attention: Attention

    public init(label: String, symbol: String, text: ItemText, style: ItemStyle, attention: Attention = .normal) {
        self.label = label
        self.symbol = symbol
        self.text = text
        self.style = style
        self.attention = attention
    }
}
