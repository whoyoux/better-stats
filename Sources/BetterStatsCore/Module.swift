/// Everything Better Stats can show. The order is the default order in the menu bar, from left to right.
public enum Module: String, CaseIterable, Sendable {
    case cpu, gpu, ram, ssd, network, temperature, power, battery

    /// Shown at the first launch. All eight do not fit in the menu bar of a small MacBook.
    public static let shownByDefault: Set<Module> = [.cpu, .gpu, .ram, .ssd]

    /// Full name, for menus, Settings and VoiceOver.
    public var title: String {
        switch self {
        case .cpu: "CPU"
        case .gpu: "GPU"
        case .ram: "RAM"
        case .ssd: "SSD"
        case .network: "Network"
        case .temperature: "Temperature"
        case .power: "Power"
        case .battery: "Battery"
        }
    }

    /// Short name shown above the value.
    public var label: String {
        switch self {
        case .cpu, .gpu, .ram, .ssd: title
        case .network: "NET"
        case .temperature: "TEMP"
        case .power: "PWR"
        case .battery: "BAT"
        }
    }

    /// Not an SF Symbol. The app draws this one.
    public static let graphicsCardSymbol = "graphicscard"

    /// SF Symbol shown beside the value, or `graphicsCardSymbol`.
    public var symbol: String {
        switch self {
        case .cpu: "cpu"
        case .gpu: Self.graphicsCardSymbol
        case .ram: "memorychip"
        case .ssd: "internaldrive"
        case .network: "arrow.up.arrow.down"
        case .temperature: "thermometer.medium"
        case .power: "bolt"
        case .battery: "battery.100percent"
        }
    }

    /// Sets the item's width, which stays the same whatever the value.
    public var widestText: ItemText {
        switch self {
        case .cpu, .gpu, .ram, .ssd, .battery: .value("100%")
        case .network: .rates(down: "999 MB/s", up: "999 MB/s")
        case .temperature: .value("100°C")
        case .power: .value("100W")
        }
    }
}
