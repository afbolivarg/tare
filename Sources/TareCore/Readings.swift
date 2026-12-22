// SPDX-License-Identifier: MIT

import Foundation

/// What a sample has to include. Anything not asked for is never read, which is
/// where most of Tare's thrift comes from.
public struct Demand: OptionSet, Sendable {
    public let rawValue: Int

    public init(rawValue: Int) { self.rawValue = rawValue }

    /// Usage of every process, grouped by app.
    public static let processes = Demand(rawValue: 1 << 0)
    /// GPU time per process. Requires `processes`.
    public static let processGPU = Demand(rawValue: 1 << 1)
    /// Network traffic per process. Requires `processes`.
    public static let processNetwork = Demand(rawValue: 1 << 2)
    /// Traffic of the disks and the network.
    public static let transfers = Demand(rawValue: 1 << 6)
    /// GPU load for the whole Mac.
    public static let gpu = Demand(rawValue: 1 << 3)
    /// Battery and total power draw.
    public static let power = Demand(rawValue: 1 << 4)
    /// Temperatures and fans.
    public static let sensors = Demand(rawValue: 1 << 5)
}

/// One look at the Mac. Rates cover the time since the previous sample.
public struct Snapshot: Sendable {
    public var date: Date
    public var cpu = CPUReading()
    public var memory = MemoryReading()
    public var disk = TransferRate()
    public var network = TransferRate()
    public var gpu: GPUReading?
    public var power: PowerReading?
    public var sensors: SensorReading?
    /// Every app, in no particular order. Empty unless demanded.
    public var apps: [AppReading] = []

    public init(date: Date) { self.date = date }

    public var processCount: Int { apps.reduce(0) { $0 + $1.processes.count } }
}

public struct CPUReading: Sendable, Equatable {
    /// Shares of the whole Mac, from 0 to 1.
    public var user = 0.0
    public var system = 0.0
    /// The load of each core, from 0 to 1.
    public var cores: [Double] = []

    public init() {}

    public var total: Double { user + system }
}

public struct MemoryReading: Sendable, Equatable {
    public enum Pressure: Int, Sendable {
        case normal = 1
        case warning = 2
        case critical = 4
    }

    public var total: UInt64 = 0
    public var app: UInt64 = 0
    public var wired: UInt64 = 0
    public var compressed: UInt64 = 0
    /// Files kept in memory that macOS gives up as soon as it needs the space.
    public var cached: UInt64 = 0
    public var swap: UInt64 = 0
    public var pressure = Pressure.normal

    public init() {}

    public var used: UInt64 { app + wired + compressed }
    public var free: UInt64 { total - min(total, used + cached) }
    public var usedShare: Double { total == 0 ? 0 : Double(used) / Double(total) }
}

/// Bytes per second in each direction: read and written, or received and sent.
public struct TransferRate: Sendable, Equatable {
    public var incoming = 0.0
    public var outgoing = 0.0

    public init(incoming: Double = 0, outgoing: Double = 0) {
        self.incoming = incoming
        self.outgoing = outgoing
    }

    public var total: Double { incoming + outgoing }
}

public struct GPUReading: Sendable, Equatable {
    /// From 0 to 1.
    public var load = 0.0
    public var memory: UInt64 = 0

    public init() {}
}

public struct PowerReading: Sendable, Equatable {
    /// What the whole Mac draws, in watts.
    public var system: Double?
    public var battery: BatteryReading?

    public init() {}
}

public struct BatteryReading: Sendable, Equatable {
    /// From 0 to 1.
    public var charge = 0.0
    /// Today's full charge relative to the battery's design, from 0 to 1.
    public var health: Double?
    public var cycles: Int?
    public var isCharging = false
    public var isPluggedIn = false
    /// Until empty, or until full while charging.
    public var minutesRemaining: Int?
    /// The connected adapter's rating, in watts.
    public var adapter: Int?

    public init() {}
}

public struct SensorReading: Sendable, Equatable {
    /// Degrees Celsius.
    public var chip: Double?
    public var chipPeak: Double?
    public var storage: Double?
    public var battery: Double?
    public var fans: [Fan] = []

    public struct Fan: Sendable, Equatable {
        public var speed: Double
        public var maximum: Double

        public init(speed: Double, maximum: Double) {
            self.speed = speed
            self.maximum = maximum
        }
    }

    public init() {}
}

/// What a process, or all the processes of an app, use.
public struct Usage: Sendable, Equatable {
    /// 1 is one core kept fully busy, as in Activity Monitor.
    public var cpu = 0.0
    public var memory: UInt64 = 0
    /// Watts.
    public var power = 0.0
    /// 1 is the whole GPU.
    public var gpu = 0.0
    public var disk = TransferRate()
    public var network = TransferRate()
    /// Whether `power` and `disk` are known. macOS keeps them to itself for
    /// processes of other users, which includes most of its own.
    public var hasPowerAndDisk = false

    public init() {}

    public static func += (total: inout Usage, part: Usage) {
        total.cpu += part.cpu
        total.memory += part.memory
        total.power += part.power
        total.hasPowerAndDisk = total.hasPowerAndDisk || part.hasPowerAndDisk
        total.gpu += part.gpu
        total.disk.incoming += part.disk.incoming
        total.disk.outgoing += part.disk.outgoing
        total.network.incoming += part.network.incoming
        total.network.outgoing += part.network.outgoing
    }
}

public struct ProcessReading: Sendable {
    public let identity: ProcessIdentity
    public var usage: Usage
}

public struct AppReading: Sendable {
    public let owner: Owner
    public var usage = Usage()
    public var processes: [ProcessReading] = []
}
