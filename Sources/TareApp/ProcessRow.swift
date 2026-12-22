// SPDX-License-Identifier: MIT

import Foundation
import TareCore

/// A row of the process list: an app, or one of its processes.
///
/// Outline views tell rows apart by identity, so a row lives as long as what it
/// stands for and only its numbers change.
final class ProcessRow {
    enum ID: Hashable {
        case app(String)
        case process(pid_t, Date)

        init(_ identity: ProcessIdentity) { self = .process(identity.pid, identity.started) }
    }

    let id: ID
    let name: String
    /// The name to sort by, worked out once because comparing is frequent.
    let sortingName: String
    let owner: Owner
    /// Nil for a whole app.
    let process: ProcessIdentity?
    var usage = Usage()
    /// The processes of an app, if it has more than one.
    var children: [ProcessRow] = []
    /// Whether a search found this app only by one of its processes.
    var isFoundByProcess = false
    /// Every process this row stands for.
    var processes: [ProcessIdentity] = []

    init(app: Owner) {
        id = .app(app.id)
        name = app.name
        sortingName = app.name.lowercased()
        owner = app
        process = nil
    }

    init(process: ProcessIdentity) {
        id = ID(process)
        name = process.name
        sortingName = process.name.lowercased()
        owner = process.owner
        self.process = process
        processes = [process]
    }

    /// The process to describe when the row is selected.
    var mainProcess: ProcessIdentity? {
        if let process { return process }
        // An app's own process started before any of its helpers did.
        let own = processes.filter { $0.path?.hasPrefix(owner.id + "/Contents/MacOS/") == true }
        return (own.isEmpty ? processes : own).min { $0.started < $1.started }
    }

    /// Whether the current user may quit this.
    var canQuit: Bool {
        // macOS as a whole is not something to quit, though one of its agents is.
        process?.isMine ?? (owner.kind != .system && mainProcess?.isMine == true)
    }

    func matches(_ query: String) -> Bool {
        if name.localizedCaseInsensitiveContains(query) { return true }
        if let process { return String(process.pid) == query || owner.name.localizedCaseInsensitiveContains(query) }
        return false
    }
}

/// Keeps rows in step with the readings.
struct ProcessRows {
    enum Order: Equatable {
        case name
        case usage(UsageColumn)
    }

    var groupsByApp = true
    var query = ""
    var order = Order.usage(.cpu)
    var isAscending = false

    private(set) var visible: [ProcessRow] = []
    private var rows: [ProcessRow.ID: ProcessRow] = [:]

    mutating func update(with apps: [AppReading]) {
        var next: [ProcessRow.ID: ProcessRow] = [:]
        next.reserveCapacity(rows.count)
        var top: [ProcessRow] = []

        for app in apps {
            let processes = app.processes.map { reading in
                let row = rows[.init(reading.identity)] ?? ProcessRow(process: reading.identity)
                row.usage = reading.usage
                next[row.id] = row
                return row
            }
            guard groupsByApp else {
                top += processes
                continue
            }
            let row = rows[.app(app.owner.id)] ?? ProcessRow(app: app.owner)
            row.usage = app.usage
            row.processes = app.processes.map(\.identity)
            next[row.id] = row

            let nameMatches = query.isEmpty || row.matches(query)
            let children = nameMatches ? processes : processes.filter { $0.matches(query) }
            row.children = app.processes.count > 1 ? sorted(children) : []
            row.isFoundByProcess = !nameMatches
            if nameMatches || !children.isEmpty { top.append(row) }
        }
        if !groupsByApp, !query.isEmpty { top = top.filter { $0.matches(query) } }

        rows = next
        visible = sorted(top)
    }

    private func sorted(_ rows: [ProcessRow]) -> [ProcessRow] {
        rows.sorted { left, right in
            let (first, second) = isAscending ? (left, right) : (right, left)
            if case .usage(let column) = order {
                let ranks = (column.rank(of: first.usage), column.rank(of: second.usage))
                if ranks.0 != ranks.1 { return ranks.0 < ranks.1 }
                // Equals stay in alphabetical order either way.
                return Self.precedes(left, right)
            }
            return Self.precedes(first, second)
        }
    }

    private static func precedes(_ left: ProcessRow, _ right: ProcessRow) -> Bool {
        if left.sortingName != right.sortingName { return left.sortingName < right.sortingName }
        return (left.process?.pid ?? 0) < (right.process?.pid ?? 0)
    }
}
