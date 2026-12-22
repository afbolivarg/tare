// SPDX-License-Identifier: MIT

import AppKit
import TareCore
import TareUI

/// A page of the window, chosen in the sidebar.
enum Page: String, CaseIterable {
    case overview, cpu, memory, gpu, energy, temperature, disk, network, ports

    /// A line in the page's chart.
    struct Line {
        let metric: Metric
        let name: String
        let color: NSColor
    }

    var title: String {
        switch self {
        case .overview: "Overview"
        case .cpu: "CPU"
        case .memory: "Memory"
        case .gpu: "GPU"
        case .energy: "Energy"
        case .temperature: "Temperature"
        case .disk: "Disk"
        case .network: "Network"
        case .ports: "Ports"
        }
    }

    var symbol: String {
        switch self {
        case .overview: "square.grid.2x2"
        case .cpu: "cpu"
        case .memory: "memorychip"
        case .gpu: "display"
        case .energy: "bolt"
        case .temperature: "thermometer.medium"
        case .disk: "internaldrive"
        case .network: "network"
        case .ports: "point.3.connected.trianglepath.dotted"
        }
    }

    var lines: [Line] {
        switch self {
        case .overview, .ports: []
        case .cpu:
            [
                Line(metric: .cpu, name: "Total", color: .systemBlue),
                Line(metric: .cpuSystem, name: "System", color: .systemRed),
            ]
        case .memory: [Line(metric: .memory, name: "Used", color: .systemGreen)]
        case .gpu: [Line(metric: .gpu, name: "Load", color: .systemPurple)]
        case .energy: [Line(metric: .power, name: "Power", color: .systemOrange)]
        case .temperature: [Line(metric: .temperature, name: "Chip", color: .systemRed)]
        case .disk:
            [
                Line(metric: .diskRead, name: "Read", color: .systemBlue),
                Line(metric: .diskWritten, name: "Written", color: .systemPink),
            ]
        case .network:
            [
                Line(metric: .networkReceived, name: "Received", color: .systemTeal),
                Line(metric: .networkSent, name: "Sent", color: .systemIndigo),
            ]
        }
    }

    var scale: ChartView.Scale {
        switch self {
        case .energy: .fitting(atLeast: 10)
        case .temperature: .fixed(110)
        case .disk, .network: .fitting(atLeast: 100_000)
        default: .fixed(1)
        }
    }

    /// Columns of the process list. The first is the one to sort by.
    var columns: [UsageColumn] {
        switch self {
        case .overview: [.cpu, .memory, .power]
        case .cpu: [.cpu, .memory]
        case .memory: [.memory, .cpu]
        case .gpu: [.gpu, .cpu, .memory]
        case .energy: [.power, .cpu]
        case .temperature: [.power, .cpu]
        case .disk: [.diskWritten, .diskRead]
        case .network: [.received, .sent]
        case .ports: []
        }
    }

    /// What this page reads beyond the readings in the sidebar.
    var demand: Demand {
        switch self {
        case .gpu: .processGPU
        case .network: .processNetwork
        default: []
        }
    }

    func format(_ value: Float) -> String {
        let value = Double(value)
        return switch self {
        case .disk, .network: Format.rate(value)
        case .energy: Format.power(value)
        case .temperature: Format.temperature(value, fahrenheit: Preferences().usesFahrenheit)
        default: Format.percent(value)
        }
    }
}

/// A column of numbers in the process list.
enum UsageColumn: String, CaseIterable {
    case cpu, memory, gpu, power, diskRead, diskWritten, received, sent

    var title: String {
        switch self {
        case .cpu: "CPU"
        case .memory: "Memory"
        case .gpu: "GPU"
        case .power: "Power"
        case .diskRead: "Read"
        case .diskWritten: "Written"
        case .received: "Received"
        case .sent: "Sent"
        }
    }

    func value(of usage: Usage) -> Double {
        switch self {
        case .cpu: usage.cpu
        case .memory: Double(usage.memory)
        case .gpu: usage.gpu
        case .power: usage.power
        case .diskRead: usage.disk.incoming
        case .diskWritten: usage.disk.outgoing
        case .received: usage.network.incoming
        case .sent: usage.network.outgoing
        }
    }

    /// Whether macOS only tells this about the user's own processes.
    private var isPrivate: Bool { self == .power || self == .diskRead || self == .diskWritten }

    /// The value without the digits that nobody sees, so that rows do not trade
    /// places over them.
    func rank(of usage: Usage) -> Double {
        let value = value(of: usage)
        return switch self {
        case .cpu, .gpu, .power: (value * 1000).rounded()
        case .memory: (value / 1_048_576).rounded()
        case .diskRead, .diskWritten, .received, .sent: (value / 1000).rounded()
        }
    }

    func text(for usage: Usage) -> String {
        guard usage.hasPowerAndDisk || !isPrivate else { return Format.unknown }
        return switch self {
        case .cpu: Format.percent(usage.cpu)
        case .memory: Format.memory(usage.memory)
        case .gpu: Format.percent(usage.gpu)
        case .power: Format.power(usage.power)
        case .diskRead: Format.rate(usage.disk.incoming)
        case .diskWritten: Format.rate(usage.disk.outgoing)
        case .received: Format.rate(usage.network.incoming)
        case .sent: Format.rate(usage.network.outgoing)
        }
    }
}
