import AppKit
import BetterStatsCore

final class AppDelegate: NSObject, NSApplicationDelegate {
    private let preferences = Preferences()
    private let scheduler = Scheduler()
    private lazy var monitor = Monitor(scheduler: scheduler)
    private lazy var menuBar = MenuBar(monitor: monitor)

    func applicationDidFinishLaunching(_ notification: Notification) {
        pauseDuringSleep()
        preferences.onChange = { [weak self] in self?.applyPreferences() }
        applyPreferences()
    }

    private func applyPreferences() {
        monitor.refreshInterval = .seconds(preferences.refreshSeconds)
        monitor.temperatureUnit = preferences.temperatureUnit.unit
        menuBar.style = preferences.itemStyle
        menuBar.show(preferences.modules)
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
