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
        static let rateFont = NSFont.monospacedDigitSystemFont(ofSize: 9, weight: .medium)
        static let symbolSize = CGSize(width: 16, height: 16)
        static let wideSymbolSize = CGSize(width: 22, height: 16)
        static let arrowSize = CGSize(width: 7, height: 7)
        static let symbolGap: CGFloat = 3
        /// Space between the two lines, negative because fonts include their own line spacing.
        static let lineGap: CGFloat = -2
        /// None, because macOS already adds 8 points on both sides and space in the menu bar is scarce.
        static let sidePadding: CGFloat = 0
    }

    private enum Arrangement {
        /// The label above the value, both centred.
        case label
        /// The symbol to the left of the value.
        case symbol
        /// Two right-aligned lines, with an arrow to the left of each.
        case rates
    }

    var content: ItemContent {
        didSet {
            guard content != oldValue else { return }
            var textOnly = oldValue
            textOnly.text = content.text
            if content == textOnly {
                updateText()
            } else {
                rebuild()
            }
        }
    }

    private let widestText: ItemText
    /// The label, or the first line.
    private let topLayer = CATextLayer()
    /// The value, or the second line.
    private let bottomLayer = CATextLayer()
    /// The symbol, or both arrows.
    private let imageLayer = CALayer()
    private let noAnimations = NoAnimations()

    init(content: ItemContent, widestText: ItemText) {
        self.content = content
        self.widestText = widestText
        super.init(frame: .zero)
        wantsLayer = true
        setAccessibilityElement(false)
        for sublayer in [topLayer, bottomLayer, imageLayer] {
            sublayer.delegate = noAnimations
            layer?.addSublayer(sublayer)
        }
        rebuild()
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError("init(coder:) is not used") }

    /// Wide enough for the longest value, so the menu bar does not move when digits change.
    var fittingWidth: CGFloat {
        let text = textSize.width
        let inner = switch arrangement {
        case .label: max(text, size(of: content.label, in: Metrics.labelFont).width)
        case .symbol: symbolSize.width + Metrics.symbolGap + text
        case .rates: Metrics.arrowSize.width + Metrics.symbolGap + text
        }
        return ceil(inner) + 2 * Metrics.sidePadding
    }

    /// Clicks belong to the status item's button.
    override func hitTest(_ point: NSPoint) -> NSView? { nil }

    override func layout() {
        super.layout()
        layoutLayers()
    }

    override func viewDidChangeEffectiveAppearance() {
        super.viewDidChangeEffectiveAppearance()
        rebuild()
    }

    override func viewDidChangeBackingProperties() {
        super.viewDidChangeBackingProperties()
        rebuild()
    }

    // MARK: - Content

    private var arrangement: Arrangement {
        switch (widestText, content.style) {
        case (.rates, _): .rates
        case (.value, .label): .label
        case (.value, .symbol): .symbol
        }
    }

    private var textFont: NSFont {
        switch arrangement {
        case .label: Metrics.valueFont
        case .symbol: Metrics.largeValueFont
        case .rates: Metrics.rateFont
        }
    }

    private func updateText() {
        // Each layer that really changes costs a redraw.
        func set(_ layer: CATextLayer, _ string: String) {
            if layer.string as? String != string { layer.string = string }
        }
        switch content.text {
        case .value(let value):
            set(topLayer, arrangement == .label ? content.label : "")
            set(bottomLayer, value)
        case .rates(let down, let up):
            set(topLayer, down)
            set(bottomLayer, up)
        }
    }

    private func rebuild() {
        var color = NSColor.labelColor.cgColor
        var valueColor = color
        effectiveAppearance.performAsCurrentDrawingAppearance {
            color = NSColor.labelColor.cgColor
            valueColor = (content.attention.color ?? .labelColor).cgColor
        }
        let scale = window?.backingScaleFactor ?? 2

        for (layer, font) in [(topLayer, arrangement == .label ? Metrics.labelFont : textFont), (bottomLayer, textFont)] {
            layer.font = font
            layer.fontSize = font.pointSize
            layer.foregroundColor = layer === bottomLayer ? valueColor : color
            layer.contentsScale = scale
            layer.alignmentMode = switch arrangement {
            case .label: .center
            case .symbol: .left
            case .rates: .right
            }
        }
        updateText()

        let image = switch arrangement {
        case .label: NSImage?.none
        case .symbol: symbolImage(content.symbol, pointSize: 13, color: color)
        case .rates: arrowsImage(color: color)
        }
        imageLayer.contentsScale = scale
        imageLayer.contentsGravity = .resizeAspect
        imageLayer.contents = image?.layerContents(forContentsScale: scale)
        layoutLayers()
    }

    // MARK: - Layout

    private func layoutLayers() {
        let text = textSize
        switch arrangement {
        case .label:
            let label = size(of: content.label, in: Metrics.labelFont)
            let bottom = centered(text.height + Metrics.lineGap + label.height)
            bottomLayer.frame = CGRect(x: 0, y: bottom, width: bounds.width, height: text.height)
            topLayer.frame = CGRect(x: 0, y: bottom + text.height + Metrics.lineGap, width: bounds.width, height: label.height)
        case .symbol:
            let symbol = symbolSize
            imageLayer.frame = CGRect(origin: CGPoint(x: Metrics.sidePadding, y: centered(symbol.height)), size: symbol)
            let left = Metrics.sidePadding + symbol.width + Metrics.symbolGap
            bottomLayer.frame = CGRect(x: left, y: centered(text.height), width: ceil(text.width), height: text.height)
        case .rates:
            let bottom = centered(2 * text.height + Metrics.lineGap)
            let left = Metrics.sidePadding + Metrics.arrowSize.width + Metrics.symbolGap
            let width = bounds.width - left - Metrics.sidePadding
            bottomLayer.frame = CGRect(x: left, y: bottom, width: width, height: text.height)
            topLayer.frame = bottomLayer.frame.offsetBy(dx: 0, dy: text.height + Metrics.lineGap)
            imageLayer.frame = CGRect(
                x: Metrics.sidePadding, y: bottom, width: Metrics.arrowSize.width, height: 2 * text.height + Metrics.lineGap
            )
        }
    }

    /// Where something of this height starts, on a whole point so that text stays sharp.
    private func centered(_ height: CGFloat) -> CGFloat {
        ((bounds.height - height) / 2).rounded()
    }

    /// The battery is wider than the other symbols.
    private var symbolSize: CGSize {
        content.symbol.hasPrefix("battery") ? Metrics.wideSymbolSize : Metrics.symbolSize
    }

    private var textSize: CGSize {
        switch widestText {
        case .value(let value): size(of: value, in: textFont)
        case .rates(let down, _): size(of: down, in: textFont)
        }
    }

    private func size(of string: String, in font: NSFont) -> CGSize {
        let size = (string as NSString).size(withAttributes: [.font: font])
        return CGSize(width: size.width, height: ceil(size.height))
    }

    // MARK: - Images

    private func symbolImage(_ name: String, pointSize: CGFloat, weight: NSFont.Weight = .regular, color: CGColor) -> NSImage? {
        let configuration = NSImage.SymbolConfiguration(pointSize: pointSize, weight: weight)
            .applying(.init(paletteColors: [NSColor(cgColor: color) ?? .labelColor]))
        return NSImage(systemSymbolName: name, accessibilityDescription: nil)?.withSymbolConfiguration(configuration)
    }

    /// Down above up, each centred on its line of text.
    private func arrowsImage(color: CGColor) -> NSImage {
        let line = textSize.height
        let arrow = Metrics.arrowSize
        let arrows = ["arrow.up", "arrow.down"].map { symbolImage($0, pointSize: 7, weight: .bold, color: color) }
        return NSImage(size: CGSize(width: arrow.width, height: 2 * line + Metrics.lineGap), flipped: false) { _ in
            for (index, image) in arrows.enumerated() {
                guard let image else { continue }
                let center = CGFloat(index) * (line + Metrics.lineGap) + line / 2
                let scale = min(arrow.width / image.size.width, arrow.height / image.size.height, 1)
                let size = CGSize(width: image.size.width * scale, height: image.size.height * scale)
                image.draw(in: CGRect(
                    x: (arrow.width - size.width) / 2, y: center - size.height / 2, width: size.width, height: size.height
                ))
            }
            return true
        }
    }
}

/// Without this, Core Animation fades from the old digits to the new ones. Turning animations off only while a layer is
/// changed is not enough, because a text layer draws itself later.
private final class NoAnimations: NSObject, CALayerDelegate {
    func action(for layer: CALayer, forKey event: String) -> (any CAAction)? { NSNull() }
}
