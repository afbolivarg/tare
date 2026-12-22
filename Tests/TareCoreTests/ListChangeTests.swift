// SPDX-License-Identifier: MIT

import Testing

@testable import TareCore

@Suite("Reordering lists")
struct ListChangeTests {
    private final class Row {}

    /// Applies steps the way an outline view does.
    private func apply(_ steps: [ListChange], to rows: [Row], from new: [Row]) -> [Row] {
        var rows = rows
        for step in steps {
            switch step {
            case .remove(let index): rows.remove(at: index)
            case .insert(let index): rows.insert(new[index], at: index)
            case .move(let from, let to): rows.insert(rows.remove(at: from), at: to)
            }
        }
        return rows
    }

    @Test("Steps lead from any order to any other")
    func anyOrder() throws {
        let rows = (0..<12).map { _ in Row() }
        for _ in 0..<500 {
            let old = Array(rows.shuffled().prefix(.random(in: 0...12)))
            let new = Array(rows.shuffled().prefix(.random(in: 0...12)))
            let steps = try #require(ListChange.steps(from: old, to: new))
            let result = apply(steps, to: old, from: new)
            #expect(result.map(ObjectIdentifier.init) == new.map(ObjectIdentifier.init))
        }
    }

    @Test("A row that sinks or rises takes one step")
    func singleMove() {
        let rows = (0..<5).map { _ in Row() }
        let sunk = [rows[1], rows[2], rows[3], rows[4], rows[0]]
        #expect(ListChange.steps(from: rows, to: rows) == [])
        #expect(ListChange.steps(from: rows, to: sunk) == [.move(from: 0, to: 4)])
        #expect(ListChange.steps(from: sunk, to: rows) == [.move(from: 4, to: 0)])
    }

    @Test("Too many steps are worth a reload")
    func limit() {
        let rows = (0..<100).map { _ in Row() }
        #expect(ListChange.steps(from: [], to: rows) == nil)
    }
}
