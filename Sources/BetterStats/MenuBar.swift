import AppKit
import BetterStatsCore
import Observation

/// Creates the menu bar items and keeps their values up to date.
@Observable final class MenuBar {
    /// Modules that are on, but that macOS hides because the menu bar is full.
    private(set) var crowdedOut: Set<Module> = []

    private let monitor: Monitor
    @ObservationIgnored var style = ItemStyle.label {
        didSet { for (module, item) in items { item.show(monitor.readings.item(for: module, style: style)) } }
    }
    private let panel: PanelController
    @ObservationIgnored private var items: [Module: StatusItemController] = [:]

    @ObservationIgnored private var spaceCheck: DispatchWorkItem?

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
            let content = monitor.readings.item(for: module, style: style)
            let item = StatusItemController(module: module, content: content) { [panel] in panel.toggle($0) }
            item.onVisibilityChange = { [weak self] in self?.checkForSpaceSoon() }
            items[module] = item
        }
        monitor.visible = modules
        checkForSpaceSoon()
    }

    /// Does nothing for a module that is not in the menu bar.
    func openPanel(of module: Module) {
        guard let item = items[module], !panel.isOpen(for: item) else { return }
        panel.toggle(item)
    }

    /// Later, because macOS needs a moment to place new items, and moves the others meanwhile.
    private func checkForSpaceSoon() {
        spaceCheck?.cancel()
        let check = DispatchWorkItem { [weak self] in
            guard let self else { return }
            let hidden = Set(items.filter { $0.value.isHiddenByMacOS }.keys)
            if crowdedOut != hidden { crowdedOut = hidden }
        }
        spaceCheck = check
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.5, execute: check)
    }

    private func refresh(_ module: Module) {
        items[module]?.show(monitor.readings.item(for: module, style: style))
        panel.refresh()
    }
}
