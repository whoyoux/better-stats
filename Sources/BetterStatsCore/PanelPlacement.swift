import CoreGraphics

public enum PanelPlacement {
    /// Space between the panel and the menu bar.
    static let gap: CGFloat = 6
    /// Smallest space between the panel and the edges of the screen.
    static let margin: CGFloat = 8

    /// Where a panel goes: centred under its menu bar item, but never past the edges. The origin is bottom left, as
    /// everywhere in AppKit.
    /// - Parameter screen: the part of the screen that is free for windows.
    public static func frame(of size: CGSize, under item: CGRect, on screen: CGRect) -> CGRect {
        let rightmost = screen.maxX - margin - size.width
        let x = max(screen.minX + margin, min(item.midX - size.width / 2, rightmost))
        return CGRect(origin: CGPoint(x: x.rounded(), y: item.minY - gap - size.height), size: size)
    }
}
