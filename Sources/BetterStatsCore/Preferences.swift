import Foundation
import Observation

/// Everything the user can change in Settings. Values are saved at once and survive a restart.
@MainActor @Observable public final class Preferences {
    /// Changing these names loses what users have saved. They also work for one launch, for example:
    /// `-itemStyle symbol -modules '(cpu, ram)'`
    private enum Key: String, CaseIterable {
        case itemStyle, modules, refreshSeconds, ecoMode, temperatureUnit, colors, limits, alerts
    }

    private enum Default {
        static let itemStyle = ItemStyle.label
        static let modules = Module.shownByDefault
        static let refreshSeconds = 3
        static let ecoMode = true
        static let temperatureUnit = TemperatureUnit.system
        static let colors = true
        static let limits = Dictionary(uniqueKeysWithValues: Module.allCases.compactMap { module in
            module.defaultLimits.map { (module, $0) }
        })
    }

    public static let refreshChoices = [2, 3, 5, 10]
    /// How often eco mode refreshes.
    public static let ecoSeconds = 10

    public var itemStyle: ItemStyle {
        didSet { if itemStyle != oldValue { save(itemStyle.rawValue, as: .itemStyle) } }
    }
    /// Modules in the menu bar. Never empty, because then nothing would be left to click.
    public private(set) var modules: Set<Module> {
        didSet { if modules != oldValue { save(Module.allCases.filter(modules.contains).map(\.rawValue), as: .modules) } }
    }
    /// How often readings are refreshed.
    public var refreshSeconds: Int {
        didSet { if refreshSeconds != oldValue { save(refreshSeconds, as: .refreshSeconds) } }
    }
    /// Whether to refresh less often on battery and in Low Power Mode.
    public var ecoMode: Bool {
        didSet { if ecoMode != oldValue { save(ecoMode, as: .ecoMode) } }
    }
    public var temperatureUnit: TemperatureUnit {
        didSet { if temperatureUnit != oldValue { save(temperatureUnit.rawValue, as: .temperatureUnit) } }
    }
    /// Whether values above their limits are orange and red.
    public var colors: Bool {
        didSet { if colors != oldValue { save(colors, as: .colors) } }
    }
    /// One for each module that has limits.
    public private(set) var limits: [Module: Limits] {
        didSet { if limits != oldValue { save(Self.plain(limits), as: .limits) } }
    }
    /// What to notify about. Empty until the user chooses something.
    public private(set) var alerts: Set<Alert> {
        didSet { if alerts != oldValue { save(Alert.allCases.filter(alerts.contains).map(\.rawValue), as: .alerts) } }
    }

    /// Called after every change.
    @ObservationIgnored public var onChange: () -> Void = {}
    @ObservationIgnored private let defaults: UserDefaults

    public init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
        func bool(_ key: Key, _ defaultValue: Bool) -> Bool {
            defaults.object(forKey: key.rawValue) == nil ? defaultValue : defaults.bool(forKey: key.rawValue)
        }
        // Anything missing or unknown, for example from a later version, becomes the default.
        itemStyle = defaults.string(forKey: Key.itemStyle.rawValue).flatMap(ItemStyle.init) ?? Default.itemStyle
        temperatureUnit = defaults.string(forKey: Key.temperatureUnit.rawValue).flatMap(TemperatureUnit.init) ?? Default.temperatureUnit
        let modules = Set((defaults.stringArray(forKey: Key.modules.rawValue) ?? []).compactMap(Module.init))
        self.modules = modules.isEmpty ? Default.modules : modules
        let seconds = defaults.integer(forKey: Key.refreshSeconds.rawValue)
        refreshSeconds = Self.refreshChoices.contains(seconds) ? seconds : Default.refreshSeconds
        ecoMode = bool(.ecoMode, Default.ecoMode)
        colors = bool(.colors, Default.colors)
        let saved = defaults.dictionary(forKey: Key.limits.rawValue) as? [String: [Int]] ?? [:]
        limits = Default.limits.merging(Self.limits(from: saved)) { $1 }
        alerts = Set((defaults.stringArray(forKey: Key.alerts.rawValue) ?? []).compactMap(Alert.init))
    }

    private static func plain(_ limits: [Module: Limits]) -> [String: [Int]] {
        Dictionary(uniqueKeysWithValues: limits.map { ($0.rawValue, [$1.warning, $1.critical]) })
    }

    private static func limits(from plain: [String: [Int]]) -> [Module: Limits] {
        var limits: [Module: Limits] = [:]
        for (name, values) in plain {
            guard let module = Module(rawValue: name), values.count == 2 else { continue }
            let new = Limits(warning: values[0], critical: values[1])
            if module.accepts(new) { limits[module] = new }
        }
        return limits
    }

    public func refreshInterval(isSavingEnergy: Bool) -> Duration {
        .seconds(ecoMode && isSavingEnergy ? max(refreshSeconds, Self.ecoSeconds) : refreshSeconds)
    }

    /// False for the last visible module.
    public func canHide(_ module: Module) -> Bool { modules != [module] }

    public func setVisible(_ visible: Bool, _ module: Module) {
        if visible {
            modules.insert(module)
        } else if canHide(module) {
            modules.remove(module)
        }
    }

    /// Ignores limits that Settings do not offer, such as red before orange.
    public func setLimits(_ new: Limits, for module: Module) {
        if module.accepts(new) { limits[module] = new }
    }

    public func setAlert(_ isOn: Bool, _ alert: Alert) {
        if isOn { alerts.insert(alert) } else { alerts.remove(alert) }
    }

    public func reset() {
        itemStyle = Default.itemStyle
        modules = Default.modules
        refreshSeconds = Default.refreshSeconds
        ecoMode = Default.ecoMode
        temperatureUnit = Default.temperatureUnit
        colors = Default.colors
        limits = Default.limits
        alerts = []
        for key in Key.allCases { defaults.removeObject(forKey: key.rawValue) }
    }

    private func save(_ value: Any, as key: Key) {
        defaults.set(value, forKey: key.rawValue)
        onChange()
    }
}

public enum TemperatureUnit: String, CaseIterable, Sendable {
    case system, celsius, fahrenheit

    public var unit: UnitTemperature {
        switch self {
        case .celsius: .celsius
        case .fahrenheit: .fahrenheit
        case .system:
            // The choice from System Settings, or the usual unit of the region.
            switch UserDefaults.standard.string(forKey: "AppleTemperatureUnit") {
            case "Celsius": .celsius
            case "Fahrenheit": .fahrenheit
            default: UnitTemperature(forLocale: .current)
            }
        }
    }
}
