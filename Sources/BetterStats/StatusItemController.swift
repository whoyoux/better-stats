import AppKit
import BetterStatsCore

/// One item in the menu bar.
final class StatusItemController {
    private let item: NSStatusItem
    private let view: ItemView

    init(id: String, label: String, symbol: String, widestValue: String, style: ItemStyle) {
        view = ItemView(
            content: ItemContent(label: label, symbol: symbol, value: Format.missing, style: style),
            widestValue: widestValue
        )
        item = NSStatusBar.system.statusItem(withLength: view.fittingWidth)
        // Lets macOS remember where the user dragged the item.
        item.autosaveName = id
        item.menu = Self.makeMenu()
        if let button = item.button {
            button.setAccessibilityLabel(label)
            view.frame = button.bounds
            view.autoresizingMask = [.width, .height]
            button.addSubview(view)
        }
    }

    func show(_ value: String) {
        view.content.value = value
    }

    private static func makeMenu() -> NSMenu {
        let menu = NSMenu()
        menu.addItem(withTitle: "Quit Better Stats", action: #selector(NSApplication.terminate), keyEquivalent: "q")
        return menu
    }
}
