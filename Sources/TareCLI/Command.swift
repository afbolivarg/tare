// SPDX-License-Identifier: MIT

import Foundation
import TareCore

struct UsageError: Error {
    let message: String
}

/// What the user asked for on the command line.
struct Command {
    enum Action {
        case help, version, summary, top, ports, inspect(pid_t)
    }

    enum Order: String, CaseIterable {
        case cpu, memory, power, disk
    }

    static let help = """
        See what your Mac is doing.

        USAGE
          tare [command] [options]

        COMMANDS
          summary        The whole Mac at a glance. The default.
          top            The apps that use the most.
          ports          The ports your processes listen on.
          inspect <pid>  Everything about one process.

        OPTIONS
          --by <order>   Sort by cpu, memory, power or disk. (default: cpu)
          --limit <n>    Show this many rows. (default: 10)
          --processes    List processes instead of apps.
          --json         Print JSON.
          --version      Print the version.
          --help         Print this help.
        """

    var action = Action.summary
    var order = Order.cpu
    var limit = 10
    var listsProcesses = false
    var printsJSON = false

    init(arguments: some Sequence<String>) throws {
        var arguments = Array(arguments)[...]
        func value(for option: String) throws -> String {
            guard let value = arguments.popFirst() else { throw UsageError(message: "\(option) needs a value") }
            return value
        }
        while let argument = arguments.popFirst() {
            switch argument {
            case "summary": action = .summary
            case "top": action = .top
            case "ports": action = .ports
            case "inspect":
                let text = try value(for: argument)
                guard let pid = pid_t(text), pid > 0 else { throw UsageError(message: "“\(text)” is not a process ID") }
                action = .inspect(pid)
            case "--by":
                let text = try value(for: argument)
                guard let order = Order(rawValue: text) else {
                    let choices = Order.allCases.map(\.rawValue).joined(separator: ", ")
                    throw UsageError(message: "cannot sort by “\(text)”. Choose from \(choices).")
                }
                self.order = order
            case "--limit":
                let text = try value(for: argument)
                guard let limit = Int(text), limit > 0 else {
                    throw UsageError(message: "“\(text)” is not a number of rows")
                }
                self.limit = limit
            case "--processes": listsProcesses = true
            case "--json": printsJSON = true
            case "--version": action = .version
            case "--help", "-h", "help": action = .help
            default: throw UsageError(message: "unknown argument “\(argument)”. Try “tare --help”.")
            }
        }
    }

    func run() async throws {
        switch action {
        case .help: print(Self.help)
        case .version: print(Self.version)
        case .summary: try await printSummary()
        case .top: try await printTop()
        case .ports: try await printPorts()
        case .inspect(let pid): try await printDetails(of: pid)
        }
    }

    /// The version of the app this tool ships in.
    private static var version: String {
        let executable = URL(filePath: Bundle.main.executablePath ?? "").resolvingSymlinksInPath()
        let contents = executable.deletingLastPathComponent().deletingLastPathComponent()
        let info = NSDictionary(contentsOf: contents.appending(path: "Info.plist"))
        return info?["CFBundleShortVersionString"] as? String ?? "development"
    }

    /// Takes two samples, because a rate needs both.
    private func measure(_ demand: Demand) async -> Snapshot {
        let sampler = Sampler()
        _ = await sampler.sample(demand)
        try? await Task.sleep(for: .seconds(1))
        return await sampler.sample(demand)
    }
}

// MARK: - Output

extension Command {
    private func printSummary() async throws {
        let snapshot = await measure([.transfers, .gpu, .power, .sensors])
        if printsJSON { return try printJSON(SummaryOutput(snapshot)) }

        let fahrenheit = Preferences().usesFahrenheit
        var rows = [
            ["CPU", Format.percent(snapshot.cpu.total)],
            [
                "Memory",
                "\(Format.memory(snapshot.memory.used)) of \(Format.memory(snapshot.memory.total))",
            ],
        ]
        if let gpu = snapshot.gpu { rows.append(["GPU", Format.percent(gpu.load)]) }
        if let watts = snapshot.power?.system { rows.append(["Power", Format.power(watts)]) }
        if let battery = snapshot.power?.battery { rows.append(["Battery", Format.percent(battery.charge)]) }
        if let chip = snapshot.sensors?.chip {
            rows.append(["Chip", Format.temperature(chip, fahrenheit: fahrenheit)])
        }
        rows.append(["Disk", "\(Format.rate(snapshot.disk.incoming)) read, \(Format.rate(snapshot.disk.outgoing)) written"])
        rows.append(["Network", "\(Format.rate(snapshot.network.incoming)) down, \(Format.rate(snapshot.network.outgoing)) up"])
        printTable(rows, leadingColumns: [0, 1])
    }

    private func printTop() async throws {
        let snapshot = await measure(.processes)
        var rows: [UsageOutput] =
            listsProcesses
            ? snapshot.apps.flatMap(\.processes).map(UsageOutput.init)
            : snapshot.apps.map(UsageOutput.init)
        switch order {
        case .cpu: rows.sort { $0.cpu > $1.cpu }
        case .memory: rows.sort { $0.memory > $1.memory }
        case .power: rows.sort { $0.power ?? -1 > $1.power ?? -1 }
        case .disk: rows.sort { $0.disk ?? -1 > $1.disk ?? -1 }
        }
        rows = Array(rows.prefix(limit))
        if printsJSON { return try printJSON(rows) }

        let header = [listsProcesses ? "PROCESS" : "APP", listsProcesses ? "PID" : "PROCESSES", "CPU", "MEMORY", "POWER", "DISK"]
        printTable(
            [header]
                + rows.map {
                    [
                        $0.name, String($0.pid.map(Int.init) ?? $0.processes ?? 1), Format.percent($0.cpu),
                        Format.memory($0.memory), $0.power.map(Format.power) ?? Format.unknown,
                        $0.disk.map(Format.rate) ?? Format.unknown,
                    ]
                })
    }

    private func printPorts() async throws {
        let snapshot = await Sampler().sample(.processes)
        let ports = PortReading.all(in: snapshot.apps).map(PortOutput.init)
        if printsJSON { return try printJSON(ports) }
        printTable(
            [["PORT", "PROCESS", "PID", "OPEN TO"]]
                + ports.map { [String($0.port), $0.process, String($0.pid), $0.isLocal ? "this Mac" : "network"] },
            leadingColumns: [1, 3])
    }

    private func printDetails(of pid: pid_t) async throws {
        let snapshot = await measure(.processes)
        guard let process = snapshot.apps.flatMap(\.processes).first(where: { $0.identity.pid == pid }) else {
            throw UsageError(message: "there is no process \(pid)")
        }
        let output = DetailsOutput(process)
        if printsJSON { return try printJSON(output) }
        printTable(output.rows, leadingColumns: [0, 1])
    }

    private func printJSON(_ value: some Encodable) throws {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys, .withoutEscapingSlashes]
        encoder.dateEncodingStrategy = .iso8601
        print(String(decoding: try encoder.encode(value), as: UTF8.self))
    }

    /// Prints columns of equal width. Numbers go to the right, so only the
    /// columns that hold words are listed.
    private func printTable(_ rows: [[String]], leadingColumns: Set<Int> = [0]) {
        guard let columnCount = rows.first?.count else { return }
        let widths = (0..<columnCount).map { column in rows.map { $0[column].count }.max() ?? 0 }
        for row in rows {
            let cells = row.enumerated().map { column, text in
                let padding = String(repeating: " ", count: widths[column] - text.count)
                return leadingColumns.contains(column) ? text + padding : padding + text
            }
            print(cells.joined(separator: "  ").replacing(/\s+$/, with: ""))
        }
    }
}
