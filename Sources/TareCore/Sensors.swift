// SPDX-License-Identifier: MIT

import CTare
import Foundation

/// Temperatures, fan speeds and the Mac's total power draw.
///
/// Reading a sensor is a round trip to its controller, so only the few that
/// answer a question people ask are kept.
final class SensorSampler {
    private enum Place {
        case chip, storage, battery
    }

    private let controller = tare_smc_open()
    private lazy var fans = findFans()
    private lazy var client = tare_sensor_client_create()
    private lazy var sensors = findSensors()

    deinit {
        if controller != IO_OBJECT_NULL { IOServiceClose(controller) }
    }

    /// Watts drawn by the whole Mac.
    func systemPower() -> Double? {
        read("PSTR").flatMap { $0 > 0 ? $0 : nil }
    }

    func sample() -> SensorReading {
        var reading = SensorReading()
        var chip: [Double] = []
        for (place, sensor) in sensors {
            var celsius = 0.0
            guard tare_sensor_read(sensor, &celsius) else { continue }
            switch place {
            case .chip: chip.append(celsius)
            case .storage: reading.storage = celsius
            case .battery: reading.battery = celsius
            }
        }
        if !chip.isEmpty {
            reading.chip = chip.reduce(0, +) / Double(chip.count)
            reading.chipPeak = chip.max()
        }
        reading.fans = fans.compactMap { fan in
            read(fan.key).map { SensorReading.Fan(speed: $0, maximum: fan.maximum) }
        }
        return reading
    }

    private func read(_ key: String) -> Double? {
        var value = 0.0
        return tare_smc_read(controller, key, &value) ? value : nil
    }

    private func findFans() -> [(key: String, maximum: Double)] {
        (0..<Int(read("FNum") ?? 0)).compactMap { index in
            read("F\(index)Mx").map { (key: "F\(index)Ac", maximum: $0) }
        }
    }

    private func findSensors() -> [(Place, TareSensor)] {
        guard let client, let all = tare_sensor_client_copy_sensors(client) as? [TareSensor] else { return [] }
        // Several controllers report the same sensor under the same name.
        var seen: Set<String> = []
        return all.compactMap { sensor in
            guard let name = tare_sensor_copy_name(sensor) as String?,
                let place = Self.place(ofSensorNamed: name),
                seen.insert(name).inserted
            else { return nil }
            return (place, sensor)
        }
    }

    private static func place(ofSensorNamed name: String) -> Place? {
        if name.contains("tdie") || name.contains("MTR Temp") { return .chip }
        if name.hasPrefix("NAND") { return .storage }
        if name.hasPrefix("gas gauge") { return .battery }
        return nil
    }
}
