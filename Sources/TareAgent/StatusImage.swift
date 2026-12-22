// SPDX-License-Identifier: MIT

import AppKit
import TareCore

/// Draws the readings in the menu bar: a small label above each value.
enum StatusImage {
    struct Reading {
        let label: String
        let value: String
        /// The widest value to expect, so that the item keeps its width.
        let widest: String
        /// The number behind the value, and the change in it worth showing.
        let level: Double
        let tolerance: Double

        /// Whether nobody would miss the difference.
        ///
        /// Redrawing the menu bar is the most expensive thing the item does, and
        /// macOS does it once for every display. A CPU load that moves from 11%
        /// to 12% is not worth it.
        func isClose(to other: Reading) -> Bool {
            label == other.label && abs(level - other.level) < tolerance
        }
    }

    static func readings(
        _ shown: Set<Preferences.MenuBarReading>, in snapshot: Snapshot, fahrenheit: Bool
    ) -> [Reading] {
        func share(_ label: String, _ value: Double?) -> Reading {
            Reading(
                label: label, value: value.map(Format.wholePercent) ?? "–", widest: "88%",
                level: value ?? 0, tolerance: 0.02)
        }
        func rate(_ label: String, _ value: Double) -> Reading {
            Reading(
                label: label, value: Format.rate(value), widest: "888 KB/s", level: value,
                tolerance: max(value * 0.1, 2000))
        }
        return Preferences.MenuBarReading.allCases.filter(shown.contains).flatMap { reading in
            switch reading {
            case .cpu: [share("CPU", snapshot.cpu.total)]
            case .memory: [share("MEM", snapshot.memory.usedShare)]
            case .gpu: [share("GPU", snapshot.gpu?.load)]
            case .network: [rate("DOWN", snapshot.network.incoming), rate("UP", snapshot.network.outgoing)]
            case .power:
                [
                    Reading(
                        label: "PWR", value: snapshot.power?.system.map(Format.wholePower) ?? "–",
                        widest: "88 W", level: snapshot.power?.system ?? 0, tolerance: 1)
                ]
            case .temperature:
                [
                    Reading(
                        label: "TEMP",
                        value: snapshot.sensors?.chip.map { Format.temperature($0, fahrenheit: fahrenheit) } ?? "–",
                        widest: "88°C", level: snapshot.sensors?.chip ?? 0, tolerance: 1)
                ]
            }
        }
    }

    static func make(_ readings: [Reading]) -> NSImage {
        // With nothing to show, the item still needs something to click.
        guard !readings.isEmpty else {
            return NSImage(systemSymbolName: "scalemass", accessibilityDescription: "Tare") ?? NSImage()
        }
        let labelStyle: [NSAttributedString.Key: Any] = [
            .font: NSFont.systemFont(ofSize: 7, weight: .semibold), .kern: 0.3,
        ]
        let valueStyle: [NSAttributedString.Key: Any] = [
            .font: NSFont.monospacedDigitSystemFont(ofSize: 11, weight: .medium)
        ]
        let gap = 9.0
        let widths = readings.map { reading in
            let label = (reading.label as NSString).size(withAttributes: labelStyle).width
            let values = [reading.value, reading.widest].map { ($0 as NSString).size(withAttributes: valueStyle).width }
            return max(label, values.max() ?? 0).rounded(.up)
        }
        let width = widths.reduce(0, +) + gap * Double(readings.count - 1)
        // A bitmap, because macOS would run a drawing handler again for every
        // display.
        let image = NSImage(size: NSSize(width: width, height: 22))
        for scale in [1, 2] {
            guard
                let bitmap = NSBitmapImageRep(
                    bitmapDataPlanes: nil, pixelsWide: Int(width) * scale, pixelsHigh: 22 * scale, bitsPerSample: 8,
                    samplesPerPixel: 4, hasAlpha: true, isPlanar: false, colorSpaceName: .deviceRGB,
                    bytesPerRow: 0, bitsPerPixel: 0)
            else { continue }
            bitmap.size = image.size
            NSGraphicsContext.saveGraphicsState()
            NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: bitmap)
            var x = 0.0
            for (reading, width) in zip(readings, widths) {
                (reading.label as NSString).draw(at: NSPoint(x: x, y: 13), withAttributes: labelStyle)
                (reading.value as NSString).draw(at: NSPoint(x: x, y: 1), withAttributes: valueStyle)
                x += width + gap
            }
            NSGraphicsContext.restoreGraphicsState()
            image.addRepresentation(bitmap)
        }
        image.isTemplate = true
        return image
    }
}
