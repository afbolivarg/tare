// SPDX-License-Identifier: MIT

import Foundation

/// Takes samples on a quiet queue of its own.
///
/// The queue runs at utility priority, which keeps the work on the efficiency
/// cores and out of the way of whatever is being measured.
public actor Sampler {
    private let queue = DispatchSerialQueue(label: "Tare.Sampler", qos: .utility)
    public nonisolated var unownedExecutor: UnownedSerialExecutor { queue.asUnownedSerialExecutor() }

    private var lastSample: UInt64 = 0
    private var cpu = CPUSampler()
    private let memory = MemorySampler()
    private var disk = DiskSampler()
    private var network = NetworkSampler()
    private let gpu = GPUSampler()
    private let battery = BatterySampler()
    private var sensors: SensorSampler?
    private var lastSensors: (SensorReading, UInt64)?
    private var lastBattery: (BatteryReading?, UInt64)?
    private var processes: ProcessTable?
    private var traffic: ProcessTrafficMonitor?

    public init() {}

    public func sample(_ demand: Demand) -> Snapshot {
        let now = clock_gettime_nsec_np(CLOCK_UPTIME_RAW)
        let seconds = lastSample == 0 ? 0 : Double(now - lastSample) / 1_000_000_000
        lastSample = now

        var snapshot = Snapshot(date: .now)
        snapshot.cpu = cpu.sample()
        snapshot.memory = memory.sample()
        if demand.contains(.transfers) {
            snapshot.disk = disk.sample(over: seconds)
            snapshot.network = network.sample(over: seconds)
        }
        if demand.contains(.gpu) { snapshot.gpu = gpu.sample() }
        if demand.contains(.power) {
            var power = PowerReading()
            power.battery = currentBattery(at: now)
            power.system = sensorSampler.systemPower()
            snapshot.power = power
        }
        if demand.contains(.sensors) { snapshot.sensors = currentSensors(at: now) }
        snapshot.apps = sampleProcesses(demand, over: seconds)
        return snapshot
    }

    /// Lets go of everything that is not demanded any more.
    private func sampleProcesses(_ demand: Demand, over seconds: Double) -> [AppReading] {
        guard demand.contains(.processes) else {
            processes = nil
            traffic = nil
            return []
        }
        var extras = ProcessTable.Extras()
        if demand.contains(.processGPU) { extras.gpuTimes = gpu.processTimes() }
        if demand.contains(.processNetwork) {
            if traffic == nil { traffic = ProcessTrafficMonitor() }
            extras.traffic = traffic?.collect() ?? [:]
        } else {
            traffic = nil
        }
        var table = processes ?? ProcessTable()
        processes = nil  // Hands the table over instead of copying it.
        defer { processes = table }
        return table.sample(over: seconds, extras: extras)
    }

    /// Temperatures drift and batteries drain slowly, but reading them means
    /// asking other chips. A few seconds old is new enough.
    private static let slowLifetime: UInt64 = 5_000_000_000

    private func currentSensors(at now: UInt64) -> SensorReading {
        if let (reading, date) = lastSensors, now - date < Self.slowLifetime { return reading }
        let reading = sensorSampler.sample()
        lastSensors = (reading, now)
        return reading
    }

    private func currentBattery(at now: UInt64) -> BatteryReading? {
        if let (reading, date) = lastBattery, now - date < Self.slowLifetime { return reading }
        let reading = battery.sample()
        lastBattery = (reading, now)
        return reading
    }

    private var sensorSampler: SensorSampler {
        if let sensors { return sensors }
        let sampler = SensorSampler()
        sensors = sampler
        return sampler
    }
}
