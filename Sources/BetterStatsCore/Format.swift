import Foundation

public enum Format {
    /// Shown in place of a reading that is not available.
    public static let missing = "–"

    /// A fraction from 0 to 1 as a whole percentage.
    public static func percent(_ fraction: Double?) -> String {
        guard let fraction, fraction.isFinite else { return missing }
        return "\(Int((min(max(fraction, 0), 1) * 100).rounded()))%"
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

    /// Without the unit's letter, as in the Weather menu bar item.
    public static func temperature(_ celsius: Double?, in unit: UnitTemperature) -> String {
        guard let celsius, celsius.isFinite else { return missing }
        let value = Measurement(value: celsius, unit: UnitTemperature.celsius).converted(to: unit).value
        return "\(Int(value.rounded()))°"
    }

    public static func watts(_ watts: Double?) -> String {
        guard let watts, watts.isFinite else { return missing }
        return "\(short(max(watts, 0), tenths: true))W"
    }

    /// One decimal below 10, none above. "1.0" stays "1.0" so that the width does not jump.
    private static func short(_ value: Double, tenths: Bool) -> String {
        tenths && value < 9.95 ? String(format: "%.1f", value) : "\(Int(value.rounded()))"
    }
}
