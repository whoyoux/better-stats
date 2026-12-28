import AppKit
import BetterStatsCore

extension Attention {
    /// Nil for the usual text colour. The system's orange is too pale for small text on a light menu bar, so these are darker
    /// there and lighter on a dark one.
    var color: NSColor? {
        switch self {
        case .normal: nil
        case .warning: Self.orange
        case .critical: Self.red
        }
    }

    private static let orange = dynamic(light: (0.75, 0.33, 0), dark: (1, 0.66, 0.2))
    private static let red = dynamic(light: (0.8, 0, 0.1), dark: (1, 0.5, 0.45))

    private static func dynamic(light: (CGFloat, CGFloat, CGFloat), dark: (CGFloat, CGFloat, CGFloat)) -> NSColor {
        NSColor(name: nil) { appearance in
            let (red, green, blue) = appearance.bestMatch(from: [.aqua, .darkAqua]) == .darkAqua ? dark : light
            return NSColor(srgbRed: red, green: green, blue: blue, alpha: 1)
        }
    }
}
