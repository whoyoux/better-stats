import AppKit
import BetterStatsCore

final class AppDelegate: NSObject, NSApplicationDelegate {
    private let scheduler = Scheduler()
    private lazy var menuBar = MenuBar(monitor: Monitor(scheduler: scheduler), style: itemStyle)

    func applicationDidFinishLaunching(_ notification: Notification) {
        pauseDuringSleep()
        menuBar.show(visibleModules)
    }

    // Both can also be set for one launch: -itemStyle symbol -modules '(cpu, ram)'

    private var itemStyle: ItemStyle {
        UserDefaults.standard.string(forKey: "itemStyle").flatMap(ItemStyle.init) ?? .label
    }

    private var visibleModules: Set<Module> {
        let names = UserDefaults.standard.stringArray(forKey: "modules") ?? []
        let modules = Set(names.compactMap(Module.init))
        return modules.isEmpty ? Module.shownByDefault : modules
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
