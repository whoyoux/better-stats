import AppKit

/// The icon of the GPU. SF Symbols has no graphics card, so this one is drawn, with the line width of the symbols next to
/// it.
enum GraphicsCard {
    static let size = CGSize(width: 16, height: 16)
    private static let lineWidth: CGFloat = 1

    static func image(color: NSColor) -> NSImage {
        NSImage(size: size, flipped: false) { _ in
            color.set()

            let bracket = NSBezierPath()
            bracket.move(to: CGPoint(x: 1.4, y: 13))
            bracket.line(to: CGPoint(x: 2.6, y: 13))
            bracket.line(to: CGPoint(x: 2.6, y: 2.8))
            stroke(bracket)

            stroke(NSBezierPath(roundedRect: CGRect(x: 2.6, y: 5, width: 12, height: 7.2), xRadius: 1.4, yRadius: 1.4))

            for x in [5.2, 7, 8.8] {
                let contact = NSBezierPath()
                contact.move(to: CGPoint(x: x, y: 4.6))
                contact.line(to: CGPoint(x: x, y: 3.4))
                stroke(contact)
            }
            for x in [6, 11.2] {
                stroke(NSBezierPath(ovalIn: CGRect(x: x, y: 8.6, width: 0, height: 0).insetBy(dx: -1.6, dy: -1.6)), width: 0.9)
            }
            return true
        }
    }

    private static func stroke(_ path: NSBezierPath, width: CGFloat = lineWidth) {
        path.lineWidth = width
        path.lineCapStyle = .round
        path.lineJoinStyle = .round
        path.stroke()
    }
}
