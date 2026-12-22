// SPDX-License-Identifier: MIT

import Foundation

/// Turns readings into the short strings people see.
///
/// These run for every visible cell on every sample, so they build strings
/// directly instead of going through a formatter.
public enum Format {
    private static let separator = Locale.current.decimalSeparator ?? "."

    /// Stands for a value that macOS does not tell.
    public static let unknown = "–"

    /// "11%", or "0.4%" for small shares.
    public static func percent(_ share: Double) -> String {
        let value = share * 100
        return decimal(value, places: value > 0 && value < 9.95 ? 1 : 0) + "%"
    }

    /// "11%", never with a decimal. For places where the width must not jump.
    public static func wholePercent(_ share: Double) -> String {
        decimal(share * 100, places: 0) + "%"
    }

    /// Memory, counted in powers of 1,024 as macOS does.
    public static func memory(_ bytes: UInt64) -> String {
        scaled(Double(bytes), by: 1024, units: ["bytes", "KB", "MB", "GB", "TB"])
    }

    /// Storage, counted in powers of 1,000 as macOS does.
    public static func storage(_ bytes: UInt64) -> String {
        scaled(Double(bytes), by: 1000, units: ["bytes", "KB", "MB", "GB", "TB"])
    }

    /// "3.1 MB/s". Anything below 100 bytes per second is noise.
    public static func rate(_ bytesPerSecond: Double) -> String {
        guard bytesPerSecond >= 100 else { return "0 KB/s" }
        return scaled(max(bytesPerSecond, 1000), by: 1000, units: ["", "KB/s", "MB/s", "GB/s"])
    }

    /// "12.4 W", or "427 mW" for a single app's small share.
    public static func power(_ watts: Double) -> String {
        switch watts {
        case ..<0.0005: "0 W"
        case ..<0.9995: decimal(watts * 1000, places: 0) + " mW"
        default: decimal(watts, places: watts < 99.95 ? 1 : 0) + " W"
        }
    }

    /// "12 W". For places where the width must not jump.
    public static func wholePower(_ watts: Double) -> String {
        decimal(watts, places: 0) + " W"
    }

    public static func temperature(_ celsius: Double, fahrenheit: Bool) -> String {
        fahrenheit ? decimal(celsius * 9 / 5 + 32, places: 0) + "°F" : decimal(celsius, places: 0) + "°C"
    }

    /// "3d 4h", "3h 32m" or "12m".
    public static func duration(minutes: Int) -> String {
        switch minutes {
        case ..<60: "\(max(minutes, 0))m"
        case ..<1440: "\(minutes / 60)h \(minutes % 60)m"
        default: "\(minutes / 1440)d \(minutes % 1440 / 60)h"
        }
    }

    public static func decimal(_ value: Double, places: Int) -> String {
        guard value.isFinite else { return "–" }
        let scale = [1, 10, 100][places]
        let scaled = Int((value * Double(scale)).rounded())
        guard places > 0 else { return grouped(scaled) }
        let fraction = String(abs(scaled % scale))
        let padding = String(repeating: "0", count: places - fraction.count)
        return "\(grouped(scaled / scale))\(separator)\(padding)\(fraction)"
    }

    private static func grouped(_ value: Int) -> String {
        abs(value) < 1000 ? String(value) : value.formatted()
    }

    private static func scaled(_ value: Double, by step: Double, units: [String]) -> String {
        var value = value
        var unit = 0
        // Rolls over before the fourth digit: 0.98 GB instead of 1,000 MB.
        while value >= 999.5, unit < units.count - 1 {
            value /= step
            unit += 1
        }
        let places = unit <= 1 ? 0 : value < 9.995 ? 2 : value < 99.95 ? 1 : 0
        return decimal(value, places: places) + " " + units[unit]
    }
}
