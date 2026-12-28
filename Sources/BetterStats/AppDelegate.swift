import AppKit
import BetterStatsCore

final class AppDelegate: NSObject, NSApplicationDelegate {
    private let preferences = Preferences()
    private let loginItem = LoginItem()
    private let scheduler = Scheduler()
    private lazy var monitor = Monitor(scheduler: scheduler)
    private lazy var menuBar = MenuBar(monitor: monitor)
    private let notifier = Notifier()
    private var lastNotificationClick: ContinuousClock.Instant?
    /// Exists only while eco mode is on.
    private var energy: EnergyMonitor?
    private lazy var settings = SettingsWindow(
        preferences: preferences, loginItem: loginItem, notifier: notifier, monitor: monitor, menuBar: menuBar
    )

    func applicationDidFinishLaunching(_ notification: Notification) {
        NSApp.mainMenu = Self.makeMainMenu()
        pauseDuringSleep()
        monitor.onAlert = { [notifier] in notifier.send($0, $1) }
        notifier.onRefusal = { [monitor] in monitor.forget($0) }
        notifier.onClick = { [weak self] in
            self?.lastNotificationClick = .now
            self?.menuBar.openPanel(of: $0.module ?? .temperature)
        }
        preferences.onChange = { [weak self] in self?.applyPreferences() }
        applyPreferences()
        loginItem.setUpOnce()
    }

    /// Opening the app again is the way in when macOS hides all items because the menu bar is full.
    func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows: Bool) -> Bool {
        // macOS also asks for this right after a click on a notification, which has already opened a panel.
        if let lastNotificationClick, .now - lastNotificationClick < .seconds(1) { return false }
        showSettings()
        return false
    }

    @objc func showSettings() { settings.show() }

    /// Never on screen, but without it the usual shortcuts do nothing in the Settings window.
    private static func makeMainMenu() -> NSMenu {
        let menu = NSMenu()
        menu.addItem(withTitle: "Settings…", action: #selector(showSettings), keyEquivalent: ",")
        menu.addItem(withTitle: "Close", action: #selector(NSWindow.performClose), keyEquivalent: "w")
        menu.addItem(withTitle: "Quit Better Stats", action: #selector(NSApplication.terminate), keyEquivalent: "q")
        let bar = NSMenu()
        let item = NSMenuItem()
        item.submenu = menu
        bar.addItem(item)
        return bar
    }

    private func applyPreferences() {
        if !preferences.ecoMode {
            energy = nil
        } else if energy == nil {
            energy = EnergyMonitor { [weak self] in self?.applyRefreshInterval() }
        }
        applyRefreshInterval()
        monitor.temperatureUnit = preferences.temperatureUnit.unit
        monitor.limits = preferences.colors ? preferences.limits : nil
        menuBar.style = preferences.itemStyle
        menuBar.show(preferences.modules)
        monitor.alerts = preferences.alerts
        if !preferences.alerts.isEmpty { notifier.start() }
    }

    private func applyRefreshInterval() {
        monitor.refreshInterval = preferences.refreshInterval(isSavingEnergy: EnergyMonitor.isSavingEnergy)
    }

    private func pauseDuringSleep() {
        let changes: [(NSNotification.Name, Bool, Scheduler.PauseReason)] = [
            (NSWorkspace.willSleepNotification, true, .systemSleep),
            (NSWorkspace.didWakeNotification, false, .systemSleep),
            (NSWorkspace.screensDidSleepNotification, true, .displaySleep),
            (NSWorkspace.screensDidWakeNotification, false, .displaySleep),
        ]
        for (name, paused, reason) in changes {
            NSWorkspace.shared.notificationCenter.addObserver(forName: name, object: nil, queue: nil) { [scheduler] _ in
                scheduler.setPaused(paused, for: reason)
            }
        }
    }
}
