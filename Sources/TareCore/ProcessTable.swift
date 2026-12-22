// SPDX-License-Identifier: MIT

import CTare
import Foundation

/// Follows every process from one sample to the next.
struct ProcessTable {
    /// What is known about a process beyond its own counters.
    struct Extras {
        /// Nanoseconds of GPU time since the process started.
        var gpuTimes: [pid_t: UInt64] = [:]
        /// Bytes moved since the previous sample.
        var traffic: [pid_t: (received: UInt64, sent: UInt64)] = [:]
    }

    private struct Entry {
        let identity: ProcessIdentity
        var time = Counter()
        var energy = Counter()
        var gpu = Counter()
        var disk = TransferCounter()
        var generation = 0
    }

    private var entries: [pid_t: Entry] = [:]
    private var generation = 0
    private var list: [kinfo_proc] = []
    private var privileged = PrivilegedProcesses()

    mutating func sample(over seconds: Double, extras: Extras) -> [AppReading] {
        generation += 1
        privileged.refreshIfNeeded()

        var apps: [Owner: AppReading] = [:]
        for index in 0..<refreshProcessList() {
            let process = list[index]
            let pid = process.kp_proc.p_pid
            // macOS says nothing about the kernel itself, which is process 0.
            guard pid > 0 else { continue }
            var entry = entry(for: process)
            entry.generation = generation

            var usage = Usage()
            var resources = rusage_info_v6()
            if tare_process_usage(pid, &resources) {
                usage = Self.usage(from: resources, updating: &entry, isSelf: pid == getpid(), over: seconds)
            } else if let reading = privileged[pid] {
                usage.cpu = reading.cpu
                usage.memory = reading.memory
            }
            if let time = extras.gpuTimes[pid] {
                usage.gpu = Self.share(entry.gpu.advance(to: time), over: seconds)
            }
            if let traffic = extras.traffic[pid], seconds > 0 {
                usage.network.incoming = Double(traffic.received) / seconds
                usage.network.outgoing = Double(traffic.sent) / seconds
            }
            entries[pid] = entry

            let owner = entry.identity.owner
            apps[owner, default: AppReading(owner: owner)].usage += usage
            apps[owner]!.processes.append(ProcessReading(identity: entry.identity, usage: usage))
        }

        if entries.count > apps.values.reduce(0, { $0 + $1.processes.count }) {
            entries = entries.filter { $0.value.generation == generation }
        }
        return Array(apps.values)
    }

    /// The entry for a process, or a new one if its number now belongs to
    /// another process.
    private func entry(for process: kinfo_proc) -> Entry {
        let start = process.kp_proc.p_un.__p_starttime
        let started = Date(seconds: UInt64(start.tv_sec), microseconds: UInt64(start.tv_usec))
        let pid = process.kp_proc.p_pid
        if let entry = entries[pid], entry.identity.started == started { return entry }

        let shortName = withUnsafeBytes(of: process.kp_proc.p_comm) {
            String(decoding: $0.prefix { $0 != 0 }, as: UTF8.self)
        }
        return Entry(
            identity: ProcessIdentity(
                pid: pid, parent: process.kp_eproc.e_ppid, user: process.kp_eproc.e_ucred.cr_uid,
                started: started, shortName: shortName))
    }

    /// Fills `list` and returns how many processes it holds.
    private mutating func refreshProcessList() -> Int {
        var request: [Int32] = [CTL_KERN, KERN_PROC, KERN_PROC_ALL]
        var size = 0
        guard sysctl(&request, 3, nil, &size, nil, 0) == 0 else { return 0 }
        // The kernel's estimate already leaves room for processes that start now.
        let stride = MemoryLayout<kinfo_proc>.stride
        if list.count * stride < size {
            list = [kinfo_proc](repeating: kinfo_proc(), count: size / stride + 1)
        }
        size = list.count * stride
        guard sysctl(&request, 3, &list, &size, nil, 0) == 0 else { return 0 }
        return size / stride
    }

    private static func usage(
        from resources: rusage_info_v6, updating entry: inout Entry, isSelf: Bool, over seconds: Double
    ) -> Usage {
        var ticks = resources.ri_user_time + resources.ri_system_time
        // Tare starts `ps` now and then. It answers for that time as well.
        if isSelf { ticks += resources.ri_child_user_time + resources.ri_child_system_time }

        var usage = Usage()
        let nanoseconds = UInt64(Double(ticks) * Machine.nanosecondsPerTick)
        usage.cpu = share(entry.time.advance(to: nanoseconds), over: seconds)
        usage.memory = resources.ri_phys_footprint
        usage.hasPowerAndDisk = true
        usage.power = share(entry.energy.advance(to: resources.ri_energy_nj), over: seconds)
        usage.disk = entry.disk.advance(
            incoming: resources.ri_diskio_bytesread, outgoing: resources.ri_diskio_byteswritten, over: seconds)
        return usage
    }

    /// Nanoseconds spent, or nanojoules used, per nanosecond that passed.
    private static func share(_ amount: UInt64, over seconds: Double) -> Double {
        seconds > 0 ? Double(amount) / (seconds * 1_000_000_000) : 0
    }
}
