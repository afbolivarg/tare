// SPDX-License-Identifier: MIT

import Foundation
import Testing

@testable import TareCore

@Suite("History")
struct HistoryTests {
    private let url = FileManager.default.temporaryDirectory.appending(path: "\(UUID()).tare")
    private let noon = Date(timeIntervalSince1970: 1_790_000_040)

    private func snapshot(cpu: Double, at date: Date) -> Snapshot {
        var snapshot = Snapshot(date: date)
        snapshot.cpu.user = cpu
        return snapshot
    }

    private func isBlank(_ series: some Sequence<Float>) -> Bool { series.allSatisfy { $0.isNaN } }

    @Test("A minute holds the average of its samples")
    func average() throws {
        defer { try? FileManager.default.removeItem(at: url) }
        let history = try #require(HistoryFile(at: url, writable: true))
        history.record(snapshot(cpu: 0.2, at: noon))
        history.record(snapshot(cpu: 0.4, at: noon + 5))

        let day = history.series(.cpu, over: .day, until: noon + 5)
        #expect(day.count == 1440)
        #expect(abs(day.last! - 0.3) < 0.0001)
        #expect(isBlank(day.dropLast()))
    }

    @Test("A slot from the previous lap does not show up as today's")
    func lap() throws {
        defer { try? FileManager.default.removeItem(at: url) }
        let history = try #require(HistoryFile(at: url, writable: true))
        history.record(snapshot(cpu: 1, at: noon - 86_400))
        #expect(isBlank(history.series(.cpu, over: .day, until: noon)))
        // The hour is still part of the month.
        #expect(history.series(.cpu, over: .month, until: noon).contains(1))
    }

    @Test("A reader sees what the writer records, and the file never grows")
    func sharing() throws {
        defer { try? FileManager.default.removeItem(at: url) }
        #expect(HistoryFile(at: url, writable: false) == nil)
        let writer = try #require(HistoryFile(at: url, writable: true))
        let reader = try #require(HistoryFile(at: url, writable: false))
        for hour in 0..<100 { writer.record(snapshot(cpu: 0.5, at: noon + Double(hour) * 3600)) }

        #expect(reader.series(.cpu, over: .month, until: noon + 99 * 3600).last == 0.5)
        let size = try FileManager.default.attributesOfItem(atPath: url.path)[.size] as? Int
        #expect(size == HistoryFile.size)
        #expect(HistoryFile.size < 350_000)
    }

    @Test("A damaged file starts over")
    func damage() throws {
        defer { try? FileManager.default.removeItem(at: url) }
        try Data(repeating: 7, count: HistoryFile.size).write(to: url)
        #expect(HistoryFile(at: url, writable: false) == nil)
        let history = try #require(HistoryFile(at: url, writable: true))
        #expect(isBlank(history.series(.memory, over: .year)))
    }

    @Test("Recent history keeps the newest values, in order")
    func recent() {
        var recent = RecentHistory()
        for step in 0..<(RecentHistory.capacity + 3) { recent.append(snapshot(cpu: Double(step), at: noon)) }
        let series = recent.series(.cpu)
        #expect(series.first == 3)
        #expect(series.last == Float(RecentHistory.capacity + 2))
        #expect(isBlank(recent.series(.gpu)))
    }
}
