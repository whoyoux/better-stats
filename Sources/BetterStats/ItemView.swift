import AppKit
import BetterStatsCore

/// Draws the content of a menu bar item with Core Animation layers.
///
/// Changing the string of a text layer costs about a tenth of setting the image or title of an `NSStatusItem`, which
/// makes AppKit lay out and capture the whole button again. See the measurements in docs/PLAN.md, task 1.5.
final class ItemView: NSView {
    private enum Metrics {
        static let labelFont = NSFont.systemFont(ofSize: 8, weight: .semibold)
        static let valueFont = NSFont.monospacedDigitSystemFont(ofSize: 11, weight: .medium)
        static let largeValueFont = NSFont.monospacedDigitSystemFont(ofSize: 13, weight: .regular)
        static let symbolSize: CGFloat = 16
        static let symbolGap: CGFloat = 3
        /// Space between the two lines, negative because fonts include their own line spacing.
        static let lineGap: CGFloat = -2
        static let sidePadding: CGFloat = 2
    }

    var content: ItemContent {
        didSet {
            guard content != oldValue else { return }
            var valueOnly = oldValue
            valueOnly.value = content.value
            if content == valueOnly {
                withoutAnimation { valueLayer.string = content.value }
            } else {
                rebuild()
            }
        }
    }

    private let widestValue: String
    private let labelLayer = CATextLayer()
    private let symbolLayer = CALayer()
    private let valueLayer = CATextLayer()

    init(content: ItemContent, widestValue: String) {
        self.content = content
        self.widestValue = widestValue
        super.init(frame: .zero)
        wantsLayer = true
        setAccessibilityElement(false)
        labelLayer.alignmentMode = .center
        symbolLayer.contentsGravity = .resizeAspect
        for sublayer in [labelLayer, symbolLayer, valueLayer] { layer?.addSublayer(sublayer) }
        rebuild()
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError("init(coder:) is not used") }

    /// Wide enough for the longest value, so the menu bar does not move when digits change.
    var fittingWidth: CGFloat {
        let value = size(of: widestValue, in: valueFont).width
        let inner = switch content.style {
        case .label: max(value, size(of: content.label, in: Metrics.labelFont).width)
        case .symbol: Metrics.symbolSize + Metrics.symbolGap + value
        }
        return ceil(inner) + 2 * Metrics.sidePadding
    }

    /// Clicks belong to the status item's button.
    override func hitTest(_ point: NSPoint) -> NSView? { nil }

    override func layout() {
        super.layout()
        withoutAnimation(layoutLayers)
    }

    override func viewDidChangeEffectiveAppearance() {
        super.viewDidChangeEffectiveAppearance()
        rebuild()
    }

    override func viewDidChangeBackingProperties() {
        super.viewDidChangeBackingProperties()
        rebuild()
    }

    private var valueFont: NSFont {
        content.style == .label ? Metrics.valueFont : Metrics.largeValueFont
    }

    private func rebuild() {
        withoutAnimation {
            var color = NSColor.labelColor.cgColor
            effectiveAppearance.performAsCurrentDrawingAppearance { color = NSColor.labelColor.cgColor }
            let scale = window?.backingScaleFactor ?? 2

            for (text, font, string) in [(labelLayer, Metrics.labelFont, content.label), (valueLayer, valueFont, content.value)] {
                text.font = font
                text.fontSize = font.pointSize
                text.foregroundColor = color
                text.contentsScale = scale
                text.string = string
            }
            valueLayer.alignmentMode = content.style == .label ? .center : .left
            labelLayer.isHidden = content.style != .label
            symbolLayer.isHidden = content.style != .symbol
            symbolLayer.contentsScale = scale
            symbolLayer.contents = content.style == .symbol ? symbolImage(color: color, scale: scale) : nil
            layoutLayers()
        }
    }

    private func layoutLayers() {
        let value = size(of: widestValue, in: valueFont)
        switch content.style {
        case .label:
            let label = size(of: content.label, in: Metrics.labelFont)
            let bottom = ((bounds.height - value.height - Metrics.lineGap - label.height) / 2).rounded()
            valueLayer.frame = CGRect(x: 0, y: bottom, width: bounds.width, height: value.height)
            labelLayer.frame = CGRect(x: 0, y: bottom + value.height + Metrics.lineGap, width: bounds.width, height: label.height)
        case .symbol:
            let left = Metrics.sidePadding
            symbolLayer.frame = CGRect(
                x: left, y: ((bounds.height - Metrics.symbolSize) / 2).rounded(),
                width: Metrics.symbolSize, height: Metrics.symbolSize
            )
            valueLayer.frame = CGRect(
                x: left + Metrics.symbolSize + Metrics.symbolGap, y: ((bounds.height - value.height) / 2).rounded(),
                width: ceil(value.width), height: value.height
            )
        }
    }

    private func symbolImage(color: CGColor, scale: CGFloat) -> Any? {
        let configuration = NSImage.SymbolConfiguration(pointSize: 13, weight: .regular)
            .applying(.init(paletteColors: [NSColor(cgColor: color) ?? .labelColor]))
        return NSImage(systemSymbolName: content.symbol, accessibilityDescription: nil)?
            .withSymbolConfiguration(configuration)?
            .layerContents(forContentsScale: scale)
    }

    private func size(of string: String, in font: NSFont) -> CGSize {
        let size = (string as NSString).size(withAttributes: [.font: font])
        return CGSize(width: size.width, height: ceil(size.height))
    }

    private func withoutAnimation(_ changes: () -> Void) {
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        changes()
        CATransaction.commit()
    }
}
