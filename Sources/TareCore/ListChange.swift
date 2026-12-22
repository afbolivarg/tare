// SPDX-License-Identifier: MIT

/// A step that turns one order of rows into another.
///
/// Moving the few rows that changed places costs a fraction of reloading the
/// list, which throws away and lays out every row on screen.
public enum ListChange: Equatable, Sendable {
    case remove(Int)
    case insert(Int)
    case move(from: Int, to: Int)

    /// Steps to apply one after another, or nil if a reload is the better deal.
    public static func steps<Row: AnyObject>(from old: [Row], to new: [Row], limit: Int = 48) -> [ListChange]? {
        let kept = Set(new.map(ObjectIdentifier.init))
        var steps: [ListChange] = []
        var current = old
        for index in old.indices.reversed() where !kept.contains(ObjectIdentifier(old[index])) {
            steps.append(.remove(index))
            current.remove(at: index)
        }
        for (index, row) in new.enumerated() {
            if index < current.count, current[index] === row { continue }
            if let place = current.firstIndex(where: { $0 === row }) {
                // When a row sinks, moving it down beats moving all others up.
                if index + 1 < current.count, current[index + 1] === row,
                    let target = new.firstIndex(where: { $0 === current[index] })
                {
                    let sunk = current.remove(at: index)
                    let end = min(target, current.count)
                    current.insert(sunk, at: end)
                    steps.append(.move(from: index, to: end))
                } else {
                    current.insert(current.remove(at: place), at: index)
                    steps.append(.move(from: place, to: index))
                }
            } else {
                current.insert(row, at: index)
                steps.append(.insert(index))
            }
            if steps.count > limit { return nil }
        }
        return steps
    }
}
