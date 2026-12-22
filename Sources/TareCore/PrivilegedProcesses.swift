// SPDX-License-Identifier: MIT

import Darwin

/// CPU and memory of the processes that belong to other users, such as root.
///
/// macOS shares those only with privileged tools. Rather than install one, Tare
/// asks `ps`, which has the permission already. That takes about 10 ms, so the
/// answer is kept for a few seconds.
struct PrivilegedProcesses {
    struct Reading {
        var cpu = 0.0
        /// Resident memory. The footprint shown for other processes is private.
        var memory: UInt64 = 0
        fileprivate var time = Counter()
    }

    /// A line of output from `ps`.
    struct Line: Equatable {
        var pid: pid_t
        var memory: UInt64
        /// Nanoseconds.
        var time: UInt64
    }

    private static let lifetime: UInt64 = 5_000_000_000

    private var readings: [pid_t: Reading] = [:]
    private var updated: UInt64 = 0

    subscript(pid: pid_t) -> Reading? { readings[pid] }

    mutating func refreshIfNeeded() {
        let now = clock_gettime_nsec_np(CLOCK_UPTIME_RAW)
        let elapsed = now - updated
        // The first two readings come quickly, because a rate needs both.
        guard updated == 0 || elapsed >= Self.lifetime || readings.values.allSatisfy({ $0.cpu == 0 }) else { return }
        guard let output = Self.run("/bin/ps", ["-axo", "pid=,rss=,time="]) else { return }

        var next: [pid_t: Reading] = [:]
        next.reserveCapacity(readings.count)
        for line in Self.parse(output) {
            var reading = readings[line.pid] ?? Reading()
            reading.cpu = Double(reading.time.advance(to: line.time)) / Double(max(elapsed, 1))
            reading.memory = line.memory
            next[line.pid] = reading
        }
        readings = next
        updated = now
    }

    static func parse(_ output: [UInt8]) -> [Line] {
        output.split(separator: UInt8(ascii: "\n")).compactMap { line in
            let fields = line.split(separator: UInt8(ascii: " "))
            guard fields.count == 3, let pid = number(fields[0]), let kilobytes = number(fields[1]) else { return nil }

            // [hours:]minutes:seconds.hundredths
            let clock = fields[2].split(separator: UInt8(ascii: "."))
            let parts = clock[0].split(separator: UInt8(ascii: ":")).compactMap(number)
            let seconds = parts.reduce(0) { $0 * 60 + $1 }
            let hundredths = clock.count > 1 ? number(clock[1]) ?? 0 : 0
            return Line(
                pid: pid_t(pid), memory: kilobytes * 1024,
                time: seconds * 1_000_000_000 + hundredths * 10_000_000)
        }
    }

    private static func number(_ digits: ArraySlice<UInt8>) -> UInt64? {
        var value: UInt64 = 0
        for digit in digits {
            guard digit >= UInt8(ascii: "0"), digit <= UInt8(ascii: "9") else { return nil }
            value = value * 10 + UInt64(digit - UInt8(ascii: "0"))
        }
        return digits.isEmpty ? nil : value
    }

    /// Runs a tool and returns what it prints.
    private static func run(_ path: String, _ arguments: [String]) -> [UInt8]? {
        var ends: [Int32] = [0, 0]
        guard pipe(&ends) == 0 else { return nil }
        defer { close(ends[0]) }

        var actions: posix_spawn_file_actions_t?
        posix_spawn_file_actions_init(&actions)
        defer { posix_spawn_file_actions_destroy(&actions) }
        posix_spawn_file_actions_adddup2(&actions, ends[1], STDOUT_FILENO)
        posix_spawn_file_actions_addclose(&actions, ends[0])
        posix_spawn_file_actions_addclose(&actions, ends[1])

        var argv: [UnsafeMutablePointer<CChar>?] = ([path] + arguments).map { strdup($0) } + [nil]
        defer { argv.forEach { free($0) } }
        // A fixed locale keeps the decimal separator a point.
        var environment: [UnsafeMutablePointer<CChar>?] = [strdup("LC_ALL=C"), nil]
        defer { environment.forEach { free($0) } }

        var pid: pid_t = 0
        let status = posix_spawn(&pid, path, &actions, nil, &argv, &environment)
        close(ends[1])
        guard status == 0 else { return nil }

        var output: [UInt8] = []
        output.reserveCapacity(32 * 1024)
        withUnsafeTemporaryAllocation(byteCount: 16 * 1024, alignment: 1) { chunk in
            while case let count = read(ends[0], chunk.baseAddress, chunk.count), count > 0 {
                output.append(contentsOf: chunk.prefix(count))
            }
        }
        var result: Int32 = 0
        waitpid(pid, &result, 0)
        return output
    }
}
