// SPDX-License-Identifier: MIT

import AppKit
import TareCore

/// The words and numbers above the process list.
struct PageSummary {
    struct Fact {
        let label: String
        let value: String
        /// Ties the fact to a line in the chart or a part of the bar.
        var color: NSColor?
    }

    /// A part of the bar below the chart.
    struct Part {
        let share: Double
        let color: NSColor
    }

    var headline = "–"
    var caption = ""
    var facts: [Fact] = []
    var parts: [Part] = []

    /// The one value that stands for a page in the sidebar.
    static func value(of page: Page, in snapshot: Snapshot) -> String {
        switch page {
        case .overview, .ports: ""
        case .cpu: Format.wholePercent(snapshot.cpu.total)
        case .memory: Format.wholePercent(snapshot.memory.usedShare)
        case .gpu: snapshot.gpu.map { Format.wholePercent($0.load) } ?? ""
        case .energy: snapshot.power?.system.map(Format.wholePower) ?? ""
        case .temperature: snapshot.sensors?.chip.map(temperature) ?? ""
        case .disk: Format.rate(snapshot.disk.total)
        case .network: Format.rate(snapshot.network.total)
        }
    }

    init(_ page: Page, _ snapshot: Snapshot, storage: StorageReading? = nil) {
        switch page {
        case .overview, .ports: break
        case .cpu: describeCPU(snapshot)
        case .memory: describeMemory(snapshot.memory)
        case .gpu: describeGPU(snapshot.gpu)
        case .energy: describeEnergy(snapshot.power, battery: snapshot.sensors?.battery)
        case .temperature: describeTemperature(snapshot.sensors)
        case .disk: describeDisk(snapshot.disk, storage: storage)
        case .network: describeNetwork(snapshot)
        }
    }

    private static func temperature(_ celsius: Double) -> String {
        Format.temperature(celsius, fahrenheit: Preferences().usesFahrenheit)
    }

    private mutating func describeCPU(_ snapshot: Snapshot) {
        headline = Format.percent(snapshot.cpu.total)
        caption = "of \(Machine.coreCount) cores"
        facts = [
            Fact(label: "User", value: Format.percent(snapshot.cpu.user), color: .systemBlue),
            Fact(label: "System", value: Format.percent(snapshot.cpu.system), color: .systemRed),
            Fact(label: "Idle", value: Format.percent(1 - snapshot.cpu.total)),
            Fact(label: "Busiest Core", value: Format.percent(snapshot.cpu.cores.max() ?? 0)),
            Fact(label: "Processes", value: String(snapshot.processCount)),
            Fact(label: "Awake For", value: Format.duration(minutes: Int(Machine.uptime.components.seconds / 60))),
        ]
    }

    private mutating func describeMemory(_ memory: MemoryReading) {
        headline = Format.memory(memory.used)
        caption = "used of \(Format.memory(memory.total))"
        let kinds: [(String, UInt64, NSColor)] = [
            ("App", memory.app, .systemGreen),
            ("Wired", memory.wired, .systemOrange),
            ("Compressed", memory.compressed, .systemYellow),
            ("Cached Files", memory.cached, .systemGray),
        ]
        facts = kinds.map { Fact(label: $0, value: Format.memory($1), color: $2) }
        facts.append(Fact(label: "Swap", value: Format.memory(memory.swap)))
        let pressure =
            switch memory.pressure {
            case .normal: "Normal"
            case .warning: "Elevated"
            case .critical: "Critical"
            }
        facts.append(Fact(label: "Pressure", value: pressure))
        parts = kinds.map { Part(share: Double($1) / Double(max(memory.total, 1)), color: $2) }
    }

    private mutating func describeGPU(_ gpu: GPUReading?) {
        guard let gpu else { return caption = "This Mac does not report its GPU load" }
        headline = Format.percent(gpu.load)
        caption = Machine.chip
        facts = [Fact(label: "Memory in Use", value: Format.memory(gpu.memory))]
    }

    private mutating func describeEnergy(_ power: PowerReading?, battery temperature: Double?) {
        if let system = power?.system {
            headline = Format.power(system)
            caption = "used by this Mac"
        } else {
            caption = "This Mac does not report its power use"
        }
        guard let battery = power?.battery else { return }
        facts.append(Fact(label: "Battery", value: Format.wholePercent(battery.charge)))
        if let minutes = battery.minutesRemaining {
            facts.append(
                Fact(
                    label: battery.isCharging ? "Until Full" : "Remaining",
                    value: Format.duration(minutes: minutes)))
        }
        let source = battery.adapter.map { "\($0) W Adapter" } ?? "Adapter"
        facts.append(Fact(label: "Source", value: battery.isPluggedIn ? source : "Battery"))
        if let health = battery.health { facts.append(Fact(label: "Health", value: Format.wholePercent(health))) }
        if let cycles = battery.cycles { facts.append(Fact(label: "Cycles", value: String(cycles))) }
        if let temperature {
            facts.append(Fact(label: "Battery Temperature", value: Self.temperature(temperature)))
        }
    }

    private mutating func describeTemperature(_ sensors: SensorReading?) {
        guard let sensors, let chip = sensors.chip else { return caption = "This Mac does not report its temperature" }
        headline = Self.temperature(chip)
        caption = "average across the chip"
        func add(_ label: String, _ celsius: Double?) {
            if let celsius { facts.append(Fact(label: label, value: Self.temperature(celsius))) }
        }
        add("Hottest Spot", sensors.chipPeak)
        add("Storage", sensors.storage)
        add("Battery", sensors.battery)
        for (index, fan) in sensors.fans.enumerated() {
            let label = sensors.fans.count == 1 ? "Fan" : "Fan \(index + 1)"
            let speed = fan.speed < 1 ? "Off" : "\(Format.decimal(fan.speed, places: 0)) rpm"
            facts.append(Fact(label: label, value: speed))
        }
    }

    private mutating func describeDisk(_ disk: TransferRate, storage: StorageReading?) {
        headline = Format.rate(disk.total)
        caption = "read and written"
        facts = [
            Fact(label: "Read", value: Format.rate(disk.incoming), color: .systemBlue),
            Fact(label: "Written", value: Format.rate(disk.outgoing), color: .systemPink),
        ]
        guard let storage else { return }
        facts.append(Fact(label: "Available", value: Format.storage(storage.available)))
        facts.append(Fact(label: "Capacity", value: Format.storage(storage.total)))
        let used = 1 - Double(storage.available) / Double(max(storage.total, 1))
        parts = [Part(share: used, color: .controlAccentColor)]
    }

    private mutating func describeNetwork(_ snapshot: Snapshot) {
        headline = Format.rate(snapshot.network.total)
        caption = "received and sent"
        facts = [
            Fact(label: "Received", value: Format.rate(snapshot.network.incoming), color: .systemTeal),
            Fact(label: "Sent", value: Format.rate(snapshot.network.outgoing), color: .systemIndigo),
        ]
    }
}
