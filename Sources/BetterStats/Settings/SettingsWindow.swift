import AppKit
import BetterStatsCore
import SwiftUI

/// Opens the Settings window. The window and its views exist only while it is open.
final class SettingsWindow: NSObject, NSWindowDelegate {
    private let preferences: Preferences
    private let loginItem: LoginItem
    private let notifier: Notifier
    private let monitor: Monitor
    private let menuBar: MenuBar
    private var window: NSWindow?

    init(preferences: Preferences, loginItem: LoginItem, notifier: Notifier, monitor: Monitor, menuBar: MenuBar) {
        self.preferences = preferences
        self.loginItem = loginItem
        self.notifier = notifier
        self.monitor = monitor
        self.menuBar = menuBar
    }

    func show() {
        loginItem.refresh()
        notifier.refresh()
        let window = window ?? makeWindow()
        self.window = window
        // The app has no Dock icon, so without this the window could open behind the others.
        NSApp.activate(ignoringOtherApps: true)
        window.makeKeyAndOrderFront(nil)
    }

    func windowWillClose(_ notification: Notification) {
        window?.contentViewController = nil
        window = nil
    }

    private func makeWindow() -> NSWindow {
        let hasBattery = BatteryMonitor.read() != nil
        let tabs = SettingsTabs()
        tabs.add("General", symbol: "gearshape", GeneralSettings(preferences: preferences, loginItem: loginItem))
        tabs.add("Modules", symbol: "menubar.rectangle", ModulesSettings(
            preferences: preferences,
            hasBattery: hasBattery,
            readings: { [monitor] in monitor.readings },
            crowdedOut: { [menuBar] in menuBar.crowdedOut },
            showsPreviews: { [monitor] in monitor.showsPreviews = $0 }
        ))
        tabs.add("Alerts", symbol: "bell", AlertsSettings(
            preferences: preferences,
            hasBattery: hasBattery,
            areNotificationsDenied: { [notifier] in notifier.isDenied },
            askForPermission: { [notifier] in Task { await notifier.askForPermission() } },
            refresh: notifier.refresh
        ))
        tabs.add("About", symbol: "info.circle", AboutSettings(reset: preferences.reset))

        let window = NSWindow(contentViewController: tabs)
        window.styleMask = [.titled, .closable]
        window.toolbarStyle = .preference
        window.isReleasedWhenClosed = false
        window.collectionBehavior = .moveToActiveSpace
        window.delegate = self
        window.center()
        return window
    }
}

/// Tabs in the toolbar, as in other Mac apps. The window takes the height of the selected tab.
private final class SettingsTabs: NSTabViewController {
    func add(_ title: String, symbol: String, _ view: some View) {
        let controller = NSHostingController(rootView: view)
        controller.title = title
        controller.sizingOptions = .preferredContentSize
        let item = NSTabViewItem(viewController: controller)
        item.label = title
        item.image = NSImage(systemSymbolName: symbol, accessibilityDescription: nil)
        tabStyle = .toolbar
        addTabViewItem(item)
    }
}
