// SPDX-License-Identifier: MIT

/// The values worth drawing over time.
public enum Metric: Int, CaseIterable, Sendable {
    // Saved to disk. New cases go at the end of this group, because the order
    // is part of the file format.
    case cpu, memory, diskRead, diskWritten, networkReceived, networkSent
    // Kept only while the window is open.
    case cpuSystem, gpu, power, temperature

    /// How many metrics are saved, counted from the first.
    static let savedCount = 6

    public var isSaved: Bool { rawValue < Self.savedCount }

    public func value(in snapshot: Snapshot) -> Double? {
        switch self {
        case .cpu: snapshot.cpu.total
        case .memory: snapshot.memory.usedShare
        case .diskRead: snapshot.disk.incoming
        case .diskWritten: snapshot.disk.outgoing
        case .networkReceived: snapshot.network.incoming
        case .networkSent: snapshot.network.outgoing
        case .cpuSystem: snapshot.cpu.system
        case .gpu: snapshot.gpu?.load
        case .power: snapshot.power?.system
        case .temperature: snapshot.sensors?.chip
        }
    }
}

/// The last few minutes of every metric, in a buffer that never grows.
public struct RecentHistory: Sendable {
    public static let capacity = 90

    private var values = [Float](repeating: .nan, count: Self.capacity * Metric.allCases.count)
    private var next = 0

    public init() {}

    public mutating func append(_ snapshot: Snapshot) {
        for metric in Metric.allCases {
            values[slot(of: metric, at: next)] = metric.value(in: snapshot).map { Float($0) } ?? .nan
        }
        next = (next + 1) % Self.capacity
    }

    /// Oldest first. Moments without a reading are `nan`.
    public func series(_ metric: Metric) -> [Float] {
        (0..<Self.capacity).map { values[slot(of: metric, at: (next + $0) % Self.capacity)] }
    }

    private func slot(of metric: Metric, at index: Int) -> Int {
        metric.rawValue * Self.capacity + index
    }
}
