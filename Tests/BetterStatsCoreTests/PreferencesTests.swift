import Foundation
import Testing
@testable import BetterStatsCore

@MainActor @Suite final class PreferencesTests {
    private let suite = "BetterStatsTests-\(UUID().uuidString)"
    private let defaults: UserDefaults

    init() throws {
        defaults = try #require(UserDefaults(suiteName: suite))
    }

    deinit {
        UserDefaults.standard.removePersistentDomain(forName: suite)
    }

    @Test func defaultValues() {
        let preferences = Preferences(defaults: defaults)
        #expect(preferences.itemStyle == .label)
        #expect(preferences.modules == [.cpu, .gpu, .ram, .ssd])
        #expect(preferences.refreshSeconds == 3)
        #expect(preferences.temperatureUnit == .system)
    }

    @Test func changesAreSavedAndReported() {
        let preferences = Preferences(defaults: defaults)
        var changes = 0
        preferences.onChange = { changes += 1 }
        preferences.itemStyle = .symbol
        preferences.refreshSeconds = 10
        preferences.temperatureUnit = .fahrenheit
        preferences.setVisible(true, .battery)
        preferences.setVisible(false, .cpu)
        #expect(changes == 5)
        // The same value again is not a change.
        preferences.refreshSeconds = 10
        #expect(changes == 5)

        let next = Preferences(defaults: defaults)
        #expect(next.itemStyle == .symbol)
        #expect(next.refreshSeconds == 10)
        #expect(next.temperatureUnit == .fahrenheit)
        #expect(next.modules == [.gpu, .ram, .ssd, .battery])
    }

    @Test func theLastModuleStays() {
        let preferences = Preferences(defaults: defaults)
        for module in [Module.cpu, .gpu, .ram] { preferences.setVisible(false, module) }
        #expect(!preferences.canHide(.ssd))
        preferences.setVisible(false, .ssd)
        #expect(preferences.modules == [.ssd])
    }

    @Test func unknownValuesBecomeTheDefaults() {
        defaults.set("neon", forKey: "itemStyle")
        defaults.set(["fan"], forKey: "modules")
        defaults.set(1, forKey: "refreshSeconds")
        #expect(Preferences(defaults: defaults).itemStyle == .label)
        #expect(Preferences(defaults: defaults).modules == Module.shownByDefault)
        #expect(Preferences(defaults: defaults).refreshSeconds == 3)
        // A module from a later version must not hide the ones this version knows.
        defaults.set(["fan", "ram"], forKey: "modules")
        #expect(Preferences(defaults: defaults).modules == [.ram])
    }

    @Test func ecoModeRefreshesLessOften() {
        let preferences = Preferences(defaults: defaults)
        #expect(preferences.refreshInterval(isSavingEnergy: false) == .seconds(3))
        #expect(preferences.refreshInterval(isSavingEnergy: true) == .seconds(10))
        preferences.ecoMode = false
        #expect(preferences.refreshInterval(isSavingEnergy: true) == .seconds(3))
        #expect(!Preferences(defaults: defaults).ecoMode)
    }

    @Test func limitsAreSaved() {
        let preferences = Preferences(defaults: defaults)
        #expect(preferences.colors)
        #expect(preferences.limits[.ram] == nil && preferences.limits[.cpu] == Limits(warning: 80, critical: 95))
        preferences.setLimits(Limits(warning: 70, critical: 90), for: .cpu)
        // Red before orange is not offered.
        preferences.setLimits(Limits(warning: 90, critical: 70), for: .gpu)
        preferences.colors = false

        let next = Preferences(defaults: defaults)
        #expect(!next.colors)
        #expect(next.limits[.cpu] == Limits(warning: 70, critical: 90))
        #expect(next.limits[.gpu] == Limits(warning: 80, critical: 95))
    }

    @Test func alertsAreOffUntilChosen() {
        let preferences = Preferences(defaults: defaults)
        #expect(preferences.alerts.isEmpty)
        preferences.setAlert(true, .ssd)
        preferences.setAlert(true, .heat)
        preferences.setAlert(false, .ssd)
        #expect(Preferences(defaults: defaults).alerts == [.heat])
        preferences.reset()
        #expect(preferences.alerts.isEmpty)
    }

    @Test func brokenLimitsBecomeTheDefaults() {
        defaults.set(["cpu": [95, 80], "ssd": [85], "fan": [1, 2], "gpu": [60, 70]], forKey: "limits")
        let limits = Preferences(defaults: defaults).limits
        #expect(limits[.cpu] == Module.cpu.defaultLimits && limits[.ssd] == Module.ssd.defaultLimits)
        #expect(limits[.gpu] == Limits(warning: 60, critical: 70))
        #expect(limits.count == 5)
    }

    @Test func resetForgetsEverything() {
        let preferences = Preferences(defaults: defaults)
        preferences.itemStyle = .symbol
        preferences.setVisible(true, .power)
        preferences.colors = false
        preferences.setLimits(Limits(warning: 70, critical: 90), for: .cpu)
        preferences.reset()
        #expect(preferences.colors && preferences.limits[.cpu] == Module.cpu.defaultLimits)
        #expect(preferences.itemStyle == .label && preferences.modules == Module.shownByDefault)
        #expect(defaults.persistentDomain(forName: suite)?.isEmpty ?? true)
    }
}
