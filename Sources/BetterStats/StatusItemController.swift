import AppKit
import BetterStatsCore

/// One item in the menu bar.
final class StatusItemController {
    private let item: NSStatusItem
    private let view: ItemView

    init(module: Module, style: ItemStyle) {
        view = ItemView(
            content: ItemContent(label: module.label, symbol: module.symbol, text: module.missingText, style: style),
            widestText: module.widestText
        )
        Self.setFirstPosition(of: module)
        item = NSStatusBar.system.statusItem(withLength: view.fittingWidth)
        // Lets macOS remember where the user dragged the item.
        item.autosaveName = Self.savedName(of: module)
        item.menu = Self.makeMenu()
        if let button = item.button {
            button.setAccessibilityLabel(module.title)
            view.frame = button.bounds
            view.autoresizingMask = [.width, .height]
            button.addSubview(view)
        }
    }

    /// - Parameter symbol: replaces the module's usual symbol, for example with the battery level.
    func show(_ text: ItemText, symbol: String? = nil) {
        var content = view.content
        content.text = text
        if let symbol { content.symbol = symbol }
        view.content = content
    }

    func remove() {
        NSStatusBar.system.removeStatusItem(item)
    }

    /// Puts new items in the default order, to the left of those of other apps.
    ///
    /// macOS adds items asynchronously, so creating them in order is not enough: they came out shuffled about one time
    /// in three. This is where macOS itself keeps the position of an item, as the distance from the right edge.
    private static func setFirstPosition(of module: Module) {
        let key = "NSStatusItem Preferred Position \(savedName(of: module))"
        guard UserDefaults.standard.object(forKey: key) == nil, let index = Module.allCases.firstIndex(of: module) else { return }
        UserDefaults.standard.set(10_000 - Double(index), forKey: key)
    }

    /// Never change this: macOS and the user's preferences remember positions under it. Version 0.1.0 used plain "cpu".
    private static func savedName(of module: Module) -> String { "module-\(module.rawValue)" }

    private static func makeMenu() -> NSMenu {
        let menu = NSMenu()
        menu.addItem(withTitle: "Quit Better Stats", action: #selector(NSApplication.terminate), keyEquivalent: "q")
        return menu
    }
}

private extension Module {
    var missingText: ItemText {
        switch widestText {
        case .value: .value(Format.missing)
        case .rates: .rates(down: Format.missing, up: Format.missing)
        }
    }
}
