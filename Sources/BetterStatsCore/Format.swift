import Foundation

public enum Format {
    /// Shown in place of a reading that is not available.
    public static let missing = "–"

    /// A fraction from 0 to 1 as a whole percentage.
    public static func percent(_ fraction: Double?) -> String {
        guard let fraction, fraction.isFinite else { return missing }
        return "\(Int((min(max(fraction, 0), 1) * 100).rounded()))%"
    }

    /// Like `percent`, but with one decimal below 10%, and not limited to 100%.
    static func share(_ fraction: Double) -> String {
        "\(short(max(fraction, 0) * 100, tenths: true))%"
    }

    /// Bytes per second in decimal units, at most three digits, for example "84 KB/s" or "1.2 MB/s".
    public static func rate(_ bytesPerSecond: Double?) -> String {
        guard let bytesPerSecond, bytesPerSecond.isFinite else { return missing }
        var value = max(bytesPerSecond, 0) / 1000
        var unit = "KB/s"
        // 999.5 would round to four digits.
        for larger in ["MB/s", "GB/s"] where value >= 999.5 {
            value /= 1000
            unit = larger
        }
        // Tenths of a kilobyte would only make the number flicker.
        return "\(short(value, tenths: unit != "KB/s")) \(unit)"
    }

    /// With the unit, for example "47°C", because 57° alone could be either.
    public static func temperature(_ celsius: Double?, in unit: UnitTemperature) -> String {
        guard let celsius, celsius.isFinite else { return missing }
        let value = Measurement(value: celsius, unit: UnitTemperature.celsius).converted(to: unit).value
        return "\(Int(value.rounded()))\(unit.symbol)"
    }

    /// - Parameter spaced: "9.6 W" as in text, instead of "9.6W" for the menu bar.
    public static func watts(_ watts: Double?, spaced: Bool = false) -> String {
        guard let watts, watts.isFinite else { return missing }
        return "\(short(max(watts, 0), tenths: true))\(spaced ? " " : "")W"
    }

    /// Memory in units of 1024, which macOS also calls KB, MB and GB.
    static func memory(_ bytes: UInt64?) -> String { size(bytes, unit: 1024) }

    /// Files and disks in units of 1000.
    static func storage(_ bytes: UInt64?) -> String { size(bytes, unit: 1000) }

    /// For example "10.2 GB", "16 GB" or "830 MB".
    private static func size(_ bytes: UInt64?, unit: Double) -> String {
        guard let bytes else { return missing }
        var value = Double(bytes) / unit
        var name = "KB"
        for larger in ["MB", "GB", "TB"] where value >= 999.5 {
            value /= unit
            name = larger
        }
        // Tenths matter only for large amounts, and "16.0" says no more than "16".
        let tenths = (value * 10).rounded() / 10
        let needsTenths = name != "KB" && name != "MB" && tenths < 100 && tenths != tenths.rounded()
        return needsTenths ? String(format: "%.1f %@", tenths, name) : "\(Int(value.rounded())) \(name)"
    }

    /// Hours and minutes, for example "3:05".
    static func duration(minutes: Int) -> String {
        String(format: "%d:%02d", minutes / 60, minutes % 60)
    }

    /// One decimal below 10, none above. "1.0" stays "1.0" so that the width does not jump.
    private static func short(_ value: Double, tenths: Bool) -> String {
        tenths && value < 9.95 ? String(format: "%.1f", value) : "\(Int(value.rounded()))"
    }
}
