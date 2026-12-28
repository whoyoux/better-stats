import AppKit
import BetterStatsCore

final class AppDelegate: NSObject, NSApplicationDelegate {
    private let scheduler = Scheduler()
    private var cpuItem: StatusItemController?

    func applicationDidFinishLaunching(_ notification: Notification) {
        pauseDuringSleep()

        let item = StatusItemController(id: "cpu", label: "CPU", symbol: "cpu", widestValue: "100%", style: itemStyle)
        cpuItem = item
        scheduler.add("cpu", every: .seconds(3), makeSampler: { CPUSampler() }, update: { [weak item] usage in
            item?.show(Format.percent(usage?.total))
        })
    }

    /// Can also be set for one launch with `-itemStyle symbol`.
    private var itemStyle: ItemStyle {
        UserDefaults.standard.string(forKey: "itemStyle").flatMap(ItemStyle.init) ?? .label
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
