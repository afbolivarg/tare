// SPDX-License-Identifier: MIT

import CTare
import Foundation
import IOKit

/// Small helpers for reading the I/O Registry one property at a time. Copying a
/// service's whole property table costs many times more.
enum Registry {
    /// Calls `body` for each service of a class.
    static func forEachService(of className: String, _ body: (io_registry_entry_t) -> Void) {
        var iterator: io_iterator_t = 0
        guard IOServiceGetMatchingServices(kIOMainPortDefault, IOServiceMatching(className), &iterator) == KERN_SUCCESS
        else { return }
        forEachEntry(in: iterator, body)
    }

    /// Calls `body` for each direct child of an entry.
    static func forEachChild(of entry: io_registry_entry_t, _ body: (io_registry_entry_t) -> Void) {
        var iterator: io_iterator_t = 0
        guard IORegistryEntryGetChildIterator(entry, kIOServicePlane, &iterator) == KERN_SUCCESS else { return }
        forEachEntry(in: iterator, body)
    }

    static func property<Value>(_ key: String, of entry: io_registry_entry_t, as type: Value.Type) -> Value? {
        IORegistryEntryCreateCFProperty(entry, key as CFString, kCFAllocatorDefault, 0)?
            .takeRetainedValue() as? Value
    }

    private static func forEachEntry(in iterator: io_iterator_t, _ body: (io_registry_entry_t) -> Void) {
        defer { IOObjectRelease(iterator) }
        while case let entry = IOIteratorNext(iterator), entry != IO_OBJECT_NULL {
            body(entry)
            IOObjectRelease(entry)
        }
    }
}

/// Bytes read from and written to every drive since startup.
struct DiskSampler {
    private var counter = TransferCounter()

    mutating func sample(over seconds: Double) -> TransferRate {
        var read: UInt64 = 0
        var written: UInt64 = 0
        Registry.forEachService(of: "IOBlockStorageDriver") { driver in
            guard let statistics = Registry.property("Statistics", of: driver, as: [String: UInt64].self) else { return }
            read += statistics["Bytes (Read)"] ?? 0
            written += statistics["Bytes (Write)"] ?? 0
        }
        return counter.advance(incoming: read, outgoing: written, over: seconds)
    }
}

/// GPU load, as the graphics driver reports it.
struct GPUSampler {
    func sample() -> GPUReading? {
        var reading: GPUReading?
        Registry.forEachService(of: "IOAccelerator") { accelerator in
            guard
                let statistics = Registry.property("PerformanceStatistics", of: accelerator, as: [String: Any].self),
                let load = statistics["Device Utilization %"] as? Double
            else { return }
            var next = GPUReading()
            next.load = min(load / 100, 1)
            next.memory = statistics["In use system memory"] as? UInt64 ?? 0
            if next.load >= reading?.load ?? 0 { reading = next }
        }
        return reading
    }

    /// GPU time per process since each one started, in nanoseconds.
    func processTimes() -> [pid_t: UInt64] {
        var times: [pid_t: UInt64] = [:]
        Registry.forEachService(of: "IOAccelerator") { accelerator in
            Registry.forEachChild(of: accelerator) { client in
                guard
                    let usage = Registry.property("AppUsage", of: client, as: [[String: Any]].self),
                    let creator = Registry.property("IOUserClientCreator", of: client, as: String.self),
                    let pid = Self.pid(fromCreator: creator)
                else { return }
                for entry in usage {
                    times[pid, default: 0] += entry["accumulatedGPUTime"] as? UInt64 ?? 0
                }
            }
        }
        return times
    }

    /// Parses "pid 420, WindowServer".
    static func pid(fromCreator creator: String) -> pid_t? {
        guard creator.hasPrefix("pid ") else { return nil }
        return pid_t(creator.dropFirst(4).prefix { $0 != "," })
    }
}

/// The battery, as its controller reports it.
struct BatterySampler {
    func sample() -> BatteryReading? {
        var reading: BatteryReading?
        Registry.forEachService(of: "AppleSmartBattery") { battery in
            func value<Value>(_ key: String, as type: Value.Type = Value.self) -> Value? {
                Registry.property(key, of: battery, as: type)
            }
            guard value("BatteryInstalled") ?? false, let charge = value("CurrentCapacity", as: Double.self) else {
                return
            }
            var next = BatteryReading()
            next.charge = charge / max(value("MaxCapacity") ?? 100, 1)
            if let design = value("DesignCapacity", as: Double.self), design > 0,
                let full = value("NominalChargeCapacity", as: Double.self)
                    ?? value("AppleRawMaxCapacity", as: Double.self)
            {
                next.health = min(full / design, 1)
            }
            next.cycles = value("CycleCount")
            next.isCharging = value("IsCharging") ?? false
            next.isPluggedIn = value("ExternalConnected") ?? false
            // 65535 is the controller's way of saying "still working it out".
            next.minutesRemaining = value("TimeRemaining", as: Int.self).flatMap { (1..<6000).contains($0) ? $0 : nil }
            if next.isPluggedIn {
                next.adapter = value("AdapterDetails", as: [String: Any].self)?["Watts"] as? Int
            }
            reading = next
        }
        return reading
    }
}

/// Storage on the startup disk.
public struct StorageReading: Sendable {
    public let total: UInt64
    /// Free space, including what macOS would clear to make room.
    public let available: UInt64

    /// Asks Finder's own source, which is too slow to call on every sample.
    public static func current() -> StorageReading? {
        let keys: Set<URLResourceKey> = [.volumeTotalCapacityKey, .volumeAvailableCapacityForImportantUsageKey]
        guard
            let values = try? URL(filePath: "/System/Volumes/Data").resourceValues(forKeys: keys),
            let total = values.volumeTotalCapacity,
            let available = values.volumeAvailableCapacityForImportantUsage
        else { return nil }
        return StorageReading(total: UInt64(total), available: UInt64(max(available, 0)))
    }
}
