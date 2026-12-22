// SPDX-License-Identifier: MIT

import Darwin

/// Reads a fixed-size value from `sysctl`.
func sysctlValue<Value: BitwiseCopyable>(_ name: String, initial: Value) -> Value? {
    var value = initial
    var size = MemoryLayout<Value>.size
    let status = withUnsafeMutablePointer(to: &value) { sysctlbyname(name, $0, &size, nil, 0) }
    return status == 0 && size == MemoryLayout<Value>.size ? value : nil
}

/// Reads a string from `sysctl`.
func sysctlString(_ name: String) -> String? {
    var size = 0
    guard sysctlbyname(name, nil, &size, nil, 0) == 0, size > 1 else { return nil }
    var bytes = [UInt8](repeating: 0, count: size)
    guard sysctlbyname(name, &bytes, &size, nil, 0) == 0 else { return nil }
    return String(decoding: bytes.prefix { $0 != 0 }, as: UTF8.self)
}

/// The parts of this Mac that never change.
public enum Machine {
    public static let chip = sysctlString("machdep.cpu.brand_string") ?? "Mac"
    public static let coreCount = Int(sysctlValue("hw.logicalcpu", initial: Int32(0)) ?? 1)
    public static let memory = sysctlValue("hw.memsize", initial: UInt64(0)) ?? 0

    public static var uptime: Duration {
        .nanoseconds(Int64(clock_gettime_nsec_np(CLOCK_MONOTONIC_RAW)))
    }

    /// Nanoseconds per tick of the clock that process times are measured in.
    static let nanosecondsPerTick: Double = {
        var timebase = mach_timebase_info_data_t()
        mach_timebase_info(&timebase)
        return Double(timebase.numer) / Double(timebase.denom)
    }()
}

/// CPU load, from the scheduler's tick counts.
struct CPUSampler {
    private struct Ticks {
        var user: UInt32 = 0
        var system: UInt32 = 0
        var idle: UInt32 = 0
    }

    private let host = mach_host_self()
    private var previous: [Ticks] = []

    mutating func sample() -> CPUReading {
        var coreCount: natural_t = 0
        var info: processor_info_array_t?
        var infoCount: mach_msg_type_number_t = 0
        let status = host_processor_info(host, PROCESSOR_CPU_LOAD_INFO, &coreCount, &info, &infoCount)
        guard status == KERN_SUCCESS, let info else { return CPUReading() }
        defer {
            let size = vm_size_t(infoCount) * vm_size_t(MemoryLayout<integer_t>.stride)
            vm_deallocate(mach_task_self_, vm_address_t(bitPattern: info), size)
        }

        let current = (0..<Int(coreCount)).map { core in
            let ticks = info + core * Int(CPU_STATE_MAX)
            return Ticks(
                user: UInt32(bitPattern: ticks[Int(CPU_STATE_USER)]) &+ UInt32(bitPattern: ticks[Int(CPU_STATE_NICE)]),
                system: UInt32(bitPattern: ticks[Int(CPU_STATE_SYSTEM)]),
                idle: UInt32(bitPattern: ticks[Int(CPU_STATE_IDLE)]))
        }
        defer { previous = current }
        guard previous.count == current.count else { return CPUReading() }

        var reading = CPUReading()
        reading.cores.reserveCapacity(current.count)
        var user = 0.0
        var system = 0.0
        var all = 0.0
        for (new, old) in zip(current, previous) {
            // The counters are 32 bits wide and wrap around after a few weeks.
            let userTicks = Double(new.user &- old.user)
            let systemTicks = Double(new.system &- old.system)
            let total = userTicks + systemTicks + Double(new.idle &- old.idle)
            reading.cores.append(total > 0 ? (userTicks + systemTicks) / total : 0)
            user += userTicks
            system += systemTicks
            all += total
        }
        if all > 0 {
            reading.user = user / all
            reading.system = system / all
        }
        return reading
    }
}

/// Memory by type, counted the way Activity Monitor counts it.
struct MemorySampler {
    private let host = mach_host_self()
    private let pageSize = UInt64(getpagesize())

    func sample() -> MemoryReading {
        var statistics = vm_statistics64()
        var count = mach_msg_type_number_t(
            MemoryLayout<vm_statistics64>.size / MemoryLayout<integer_t>.size)
        let status = withUnsafeMutablePointer(to: &statistics) {
            $0.withMemoryRebound(to: integer_t.self, capacity: Int(count)) {
                host_statistics64(host, HOST_VM_INFO64, $0, &count)
            }
        }
        var reading = MemoryReading()
        reading.total = Machine.memory
        guard status == KERN_SUCCESS else { return reading }

        let purgeable = UInt64(statistics.purgeable_count)
        let anonymous = UInt64(statistics.internal_page_count)
        reading.app = (anonymous - min(anonymous, purgeable)) * pageSize
        reading.wired = UInt64(statistics.wire_count) * pageSize
        reading.compressed = UInt64(statistics.compressor_page_count) * pageSize
        reading.cached = (UInt64(statistics.external_page_count) + purgeable) * pageSize
        reading.swap = sysctlValue("vm.swapusage", initial: xsw_usage())?.xsu_used ?? 0
        reading.pressure =
            sysctlValue("kern.memorystatus_vm_pressure_level", initial: Int32(0))
            .flatMap { MemoryReading.Pressure(rawValue: Int($0)) } ?? .normal
        return reading
    }
}
