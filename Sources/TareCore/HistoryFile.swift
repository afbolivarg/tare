// SPDX-License-Identifier: MIT

import Darwin
import Foundation

/// A year of history in a file that never grows.
///
/// The file is two rings of fixed-size slots: one slot for each minute of the
/// last day, and one for each hour of the last year. The time picks the slot, so
/// there is no index to maintain and nothing to clean up. A slot holds its own
/// time, which tells a current value from one that is a lap old.
///
/// The menu bar item writes and the window reads, through a shared mapping. Only
/// the pages in use take up memory.
public final class HistoryFile {
    public enum Range: Int, CaseIterable, Sendable {
        case day, month, year

        /// Seconds that one slot covers.
        var step: Int { self == .day ? 60 : 3600 }

        /// Slots in the range.
        var count: Int {
            switch self {
            case .day: 24 * 60
            case .month: 30 * 24
            case .year: 365 * 24
            }
        }

        public var duration: TimeInterval { TimeInterval(step * count) }
    }

    /// The average of everything recorded in a minute or an hour.
    private struct Slot {
        var period: UInt32
        var samples: UInt32
        var values: (Float, Float, Float, Float, Float, Float)
    }

    private struct Header {
        var signature: UInt32
        var version: UInt32
    }

    private static let signature: UInt32 = 0x5441_5245  // "TARE"
    private static let version: UInt32 = 1
    private static let headerSize = 64
    private static let minuteSlots = Range.day.count
    private static let hourSlots = Range.year.count
    static let size = headerSize + (minuteSlots + hourSlots) * MemoryLayout<Slot>.stride

    public static var defaultLocation: URL {
        URL.applicationSupportDirectory.appending(path: "Tare/History.tare")
    }

    private let base: UnsafeMutableRawPointer
    private let isWritable: Bool

    /// Opens the history. Only the writer creates the file.
    public init?(at url: URL = HistoryFile.defaultLocation, writable: Bool) {
        precondition(MemoryLayout<Slot>.stride == 32 && MemoryLayout<Slot>.size >= Metric.savedCount * 4)
        if writable {
            try? FileManager.default.createDirectory(
                at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
        }
        let descriptor = open(url.path, writable ? O_RDWR | O_CREAT : O_RDONLY, 0o600)
        guard descriptor >= 0 else { return nil }
        defer { close(descriptor) }

        var status = stat()
        guard fstat(descriptor, &status) == 0 else { return nil }
        let isNew = status.st_size != Self.size
        if isNew {
            guard writable, ftruncate(descriptor, 0) == 0, ftruncate(descriptor, off_t(Self.size)) == 0 else {
                return nil
            }
        }
        let protection = writable ? PROT_READ | PROT_WRITE : PROT_READ
        guard let base = mmap(nil, Self.size, protection, MAP_SHARED, descriptor, 0), base != MAP_FAILED else {
            return nil
        }
        self.base = base
        isWritable = writable

        let header = base.load(as: Header.self)
        if header.signature != Self.signature || header.version != Self.version {
            guard writable else { return nil }
            memset(base, 0, Self.size)
            base.storeBytes(of: Header(signature: Self.signature, version: Self.version), as: Header.self)
        }
    }

    deinit { munmap(base, Self.size) }

    /// Adds a sample to the current minute and the current hour.
    public func record(_ snapshot: Snapshot) {
        guard isWritable else { return }
        let values = Metric.allCases.prefix(Metric.savedCount).map { Float($0.value(in: snapshot) ?? 0) }
        for range in [Range.day, .year] {
            let period = UInt32(Int(snapshot.date.timeIntervalSince1970) / range.step)
            add(values, to: slot(for: period, in: range), period: period)
        }
    }

    /// Averages, oldest first. Times without a recording are `nan`.
    public func series(_ metric: Metric, over range: Range, until end: Date = .now) -> [Float] {
        guard metric.isSaved else { return [] }
        let last = UInt32(Int(end.timeIntervalSince1970) / range.step)
        return (0..<UInt32(range.count)).reversed().map { age in
            let slot = slot(for: last - age, in: range)
            guard slot.pointee.period == last - age, slot.pointee.samples > 0 else { return .nan }
            return Self.withValues(of: slot) { $0[metric.rawValue] }
        }
    }

    private func slot(for period: UInt32, in range: Range) -> UnsafeMutablePointer<Slot> {
        let slots = (base + Self.headerSize).assumingMemoryBound(to: Slot.self)
        return range == .day
            ? slots + Int(period) % Self.minuteSlots
            : slots + Self.minuteSlots + Int(period) % Self.hourSlots
    }

    private func add(_ values: [Float], to slot: UnsafeMutablePointer<Slot>, period: UInt32) {
        if slot.pointee.period != period {
            slot.pointee = Slot(period: period, samples: 0, values: (0, 0, 0, 0, 0, 0))
        }
        slot.pointee.samples += 1
        let count = Float(slot.pointee.samples)
        Self.withValues(of: slot) { averages in
            for (index, value) in values.enumerated() {
                averages[index] += (value - averages[index]) / count
            }
        }
    }

    private static func withValues<Result>(
        of slot: UnsafeMutablePointer<Slot>, _ body: (UnsafeMutablePointer<Float>) -> Result
    ) -> Result {
        let values = UnsafeMutableRawPointer(slot) + MemoryLayout<Slot>.offset(of: \.values)!
        return body(values.assumingMemoryBound(to: Float.self))
    }
}
