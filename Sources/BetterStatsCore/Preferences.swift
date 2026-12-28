import Foundation
import Observation

/// Everything the user can change in Settings. Values are saved at once and survive a restart.
@MainActor @Observable public final class Preferences {
    /// Changing these names loses what users have saved. They also work for one launch, for example:
    /// `-itemStyle symbol -modules '(cpu, ram)'`
    private enum Key: String, CaseIterable {
        case itemStyle, modules, refreshSeconds, temperatureUnit
    }

    private enum Default {
        static let itemStyle = ItemStyle.label
        static let modules = Module.shownByDefault
        static let refreshSeconds = 3
        static let temperatureUnit = TemperatureUnit.system
    }

    public static let refreshChoices = [2, 3, 5, 10]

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
    public var temperatureUnit: TemperatureUnit {
        didSet { if temperatureUnit != oldValue { save(temperatureUnit.rawValue, as: .temperatureUnit) } }
    }

    /// Called after every change.
    @ObservationIgnored public var onChange: () -> Void = {}
    @ObservationIgnored private let defaults: UserDefaults

    public init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
        // Anything missing or unknown, for example from a later version, becomes the default.
        itemStyle = defaults.string(forKey: Key.itemStyle.rawValue).flatMap(ItemStyle.init) ?? Default.itemStyle
        temperatureUnit = defaults.string(forKey: Key.temperatureUnit.rawValue).flatMap(TemperatureUnit.init) ?? Default.temperatureUnit
        let modules = Set((defaults.stringArray(forKey: Key.modules.rawValue) ?? []).compactMap(Module.init))
        self.modules = modules.isEmpty ? Default.modules : modules
        let seconds = defaults.integer(forKey: Key.refreshSeconds.rawValue)
        refreshSeconds = Self.refreshChoices.contains(seconds) ? seconds : Default.refreshSeconds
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

    public func reset() {
        itemStyle = Default.itemStyle
        modules = Default.modules
        refreshSeconds = Default.refreshSeconds
        temperatureUnit = Default.temperatureUnit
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
