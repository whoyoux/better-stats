import AppKit
import BetterStatsCore

/// One item in the menu bar.
final class StatusItemController: NSObject {
    let module: Module
    private let item: NSStatusItem
    private let view: ItemView
    private let onClick: (StatusItemController) -> Void
    /// Called when macOS shows or hides the item.
    var onVisibilityChange: () -> Void = {}

    /// - Parameter onClick: called for a click with the main button. The other button opens a menu.
    init(module: Module, content: ItemContent, onClick: @escaping (StatusItemController) -> Void) {
        self.module = module
        self.onClick = onClick
        view = ItemView(content: content, widestText: module.widestText)
        Self.setFirstPosition(of: module)
        item = NSStatusBar.system.statusItem(withLength: view.fittingWidth)
        super.init()
        // Lets macOS remember where the user dragged the item.
        item.autosaveName = Self.savedName(of: module)
        if let button = item.button {
            button.setAccessibilityLabel(spoken(content))
            button.target = self
            button.action = #selector(clicked)
            // Reacts when the button goes down, like the menus next to it.
            button.sendAction(on: [.leftMouseDown, .rightMouseDown])
            view.frame = button.bounds
            view.autoresizingMask = [.width, .height]
            button.addSubview(view)
        }
        NotificationCenter.default.addObserver(
            self, selector: #selector(visibilityChanged), name: NSWindow.didChangeOcclusionStateNotification, object: item.button?.window
        )
    }

    func show(_ content: ItemContent) {
        guard content != view.content else { return }
        let changesWidth = content.style != view.content.style
        view.content = content
        item.button?.setAccessibilityLabel(spoken(content))
        if changesWidth { item.length = view.fittingWidth }
    }

    private func spoken(_ content: ItemContent) -> String {
        content.text.spoken(title: module.title, attention: content.attention)
    }

    func remove() {
        NSStatusBar.system.removeStatusItem(item)
    }

    /// True when the menu bar is full. macOS then leaves out the leftmost items.
    var isHiddenByMacOS: Bool {
        guard let window = item.button?.window, let screen = window.screen else { return false }
        // A menu bar that hides by itself hides all items, which says nothing about space.
        let menuBarStays = screen.visibleFrame.maxY < screen.frame.maxY
        return menuBarStays && !window.occlusionState.contains(.visible)
    }

    @objc private func visibilityChanged() { onVisibilityChange() }

    // MARK: - Panel and menu

    /// Where the item is on the screen.
    var frame: CGRect? { item.button?.window?.frame }
    var screen: NSScreen? { item.button?.window?.screen }

    @objc private func clicked() {
        let event = NSApp.currentEvent
        // The user is moving the item.
        if event?.modifierFlags.contains(.command) == true { return }
        if event?.type == .rightMouseDown || event?.modifierFlags.contains(.control) == true {
            showMenu()
        } else {
            onClick(self)
        }
    }

    /// With a menu set, a click opens it instead of calling the action. So it is set only for this one click.
    private func showMenu() {
        let menu = NSMenu()
        menu.addItem(withTitle: "Settings…", action: #selector(AppDelegate.showSettings), keyEquivalent: ",")
        menu.addItem(.separator())
        menu.addItem(withTitle: "Quit Better Stats", action: #selector(NSApplication.terminate), keyEquivalent: "q")
        item.menu = menu
        item.button?.performClick(nil)
        item.menu = nil
    }

    // MARK: - Position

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
}
