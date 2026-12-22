// SPDX-License-Identifier: MIT

import Foundation
import TareCore

// The JSON that `tare --json` prints. Scripts depend on these names, so they
// are separate from the types that hold the readings.
//
// Shares go from 0 to 1, sizes are bytes, rates are bytes per second, power is
// watts and temperatures are degrees Celsius.

struct SummaryOutput: Encodable {
    let date: Date
    let cpu: Double
    let memoryUsed: UInt64
    let memoryTotal: UInt64
    let swapUsed: UInt64
    let gpu: Double?
    let power: Double?
    let battery: Double?
    let chipTemperature: Double?
    let fanSpeeds: [Double]
    let diskRead: Double
    let diskWritten: Double
    let networkReceived: Double
    let networkSent: Double

    init(_ snapshot: Snapshot) {
        date = snapshot.date
        cpu = snapshot.cpu.total
        memoryUsed = snapshot.memory.used
        memoryTotal = snapshot.memory.total
        swapUsed = snapshot.memory.swap
        gpu = snapshot.gpu?.load
        power = snapshot.power?.system
        battery = snapshot.power?.battery?.charge
        chipTemperature = snapshot.sensors?.chip
        fanSpeeds = snapshot.sensors?.fans.map(\.speed) ?? []
        diskRead = snapshot.disk.incoming
        diskWritten = snapshot.disk.outgoing
        networkReceived = snapshot.network.incoming
        networkSent = snapshot.network.outgoing
    }
}

struct UsageOutput: Encodable {
    let name: String
    let pid: pid_t?
    let processes: Int?
    /// 1 is one core kept fully busy.
    let cpu: Double
    let memory: UInt64
    /// Missing for processes that macOS keeps this private for, like disk usage.
    let power: Double?
    let diskRead: Double?
    let diskWritten: Double?

    init(_ app: AppReading) {
        self.init(name: app.owner.name, pid: nil, processes: app.processes.count, usage: app.usage)
    }

    init(_ process: ProcessReading) {
        self.init(name: process.identity.name, pid: process.identity.pid, processes: nil, usage: process.usage)
    }

    var disk: Double? { diskRead.flatMap { read in diskWritten.map { read + $0 } } }

    private init(name: String, pid: pid_t?, processes: Int?, usage: Usage) {
        self.name = name
        self.pid = pid
        self.processes = processes
        cpu = usage.cpu
        memory = usage.memory
        power = usage.hasPowerAndDisk ? usage.power : nil
        diskRead = usage.hasPowerAndDisk ? usage.disk.incoming : nil
        diskWritten = usage.hasPowerAndDisk ? usage.disk.outgoing : nil
    }
}

struct PortOutput: Encodable {
    let port: UInt16
    let isLocal: Bool
    let process: String
    let pid: pid_t
    let app: String

    init(_ reading: PortReading) {
        port = reading.port.port
        isLocal = reading.port.isLocal
        process = reading.process.name
        pid = reading.process.pid
        app = reading.process.owner.name
    }
}

struct DetailsOutput: Encodable {
    let name: String
    let pid: pid_t
    let app: String
    let path: String?
    let parent: String?
    let user: String?
    let started: Date
    let arguments: [String]
    let cpu: Double
    let memory: UInt64
    let peakMemory: UInt64?
    let threads: Int?
    let openFiles: Int?
    let ports: [UInt16]
    let signer: String?
    let team: String?
    let isHardened: Bool?
    let isSandboxed: Bool?

    init(_ process: ProcessReading) {
        let identity = process.identity
        let details = ProcessDetails(of: identity)
        name = identity.name
        pid = identity.pid
        app = identity.owner.name
        path = identity.path
        parent = details.parentName
        user = details.userName
        started = identity.started
        arguments = details.arguments
        cpu = process.usage.cpu
        memory = process.usage.memory
        peakMemory = details.peakMemory
        threads = details.threads
        openFiles = details.openFiles
        ports = details.ports.map(\.port)
        signer = details.signature?.signer
        team = details.signature?.team
        isHardened = details.signature?.isHardened
        isSandboxed = details.signature?.isSandboxed
    }

    var rows: [[String]] {
        var rows = [["Name", name], ["Process ID", String(pid)], ["App", app]]
        func add(_ label: String, _ value: String?) {
            if let value, !value.isEmpty { rows.append([label, value]) }
        }
        add("Path", path)
        add("Parent", parent)
        add("User", user)
        add("Started", started.formatted(date: .abbreviated, time: .standard))
        add("Arguments", arguments.joined(separator: " "))
        add("CPU", Format.percent(cpu))
        add("Memory", Format.memory(memory))
        add("Peak Memory", peakMemory.map(Format.memory))
        add("Threads", threads.map(String.init))
        add("Open Files", openFiles.map(String.init))
        add("Ports", ports.map(String.init).joined(separator: ", "))
        add("Signed By", signer)
        add("Team", team)
        add("Hardened", isHardened.map { $0 ? "Yes" : "No" })
        add("Sandboxed", isSandboxed.map { $0 ? "Yes" : "No" })
        return rows
    }
}
