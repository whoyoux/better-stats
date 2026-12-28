import AppKit
import BetterStatsCore

/// Creates the menu bar items and keeps their values up to date.
final class MenuBar {
    private let monitor: Monitor
    var style = ItemStyle.label { didSet { for item in items.values { item.style = style } } }
    private let panel: PanelController
    private var items: [Module: StatusItemController] = [:]

    init(monitor: Monitor) {
        self.monitor = monitor
        panel = PanelController(monitor: monitor)
        monitor.onChange = { [weak self] in self?.refresh($0) }
    }

    /// Shows exactly these modules. A hidden module has no item and is not sampled.
    func show(_ modules: Set<Module>) {
        var modules = modules
        if modules.contains(.battery), BatteryMonitor.read() == nil {
            modules.remove(.battery)
            // Preferences may come from another Mac.
            if modules.isEmpty { modules = Module.shownByDefault }
        }

        for (module, item) in items where !modules.contains(module) {
            if panel.isOpen(for: item) { panel.close() }
            item.remove()
            items[module] = nil
        }
        // macOS usually puts each new item to the left of the earlier ones, so start from the right.
        for module in Module.allCases.reversed() where modules.contains(module) && items[module] == nil {
            items[module] = StatusItemController(module: module, style: style) { [panel] in panel.toggle($0) }
        }
        monitor.visible = modules
    }

    private func refresh(_ module: Module) {
        items[module]?.show(monitor.readings.text(for: module), symbol: monitor.readings.symbol(for: module))
        panel.refresh()
    }
}
