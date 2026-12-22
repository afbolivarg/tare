// SPDX-License-Identifier: MIT

import Darwin
import Testing

@testable import TareCore

/// These run against the real Mac, so they check what must hold on any of them.
@Suite("Sampling this Mac")
struct SamplerTests {
    @Test("A plain sample stays within bounds and reads no processes")
    func plain() async throws {
        let sampler = Sampler()
        _ = await sampler.sample([])
        try await Task.sleep(for: .milliseconds(200))
        let snapshot = await sampler.sample([])

        #expect((0...1).contains(snapshot.cpu.total))
        #expect(snapshot.cpu.cores.count == Machine.coreCount)
        #expect(snapshot.memory.used > 0 && snapshot.memory.used <= snapshot.memory.total)
        #expect(snapshot.apps.isEmpty)
        #expect(snapshot.gpu == nil && snapshot.power == nil && snapshot.sensors == nil)
    }

    @Test("Processes include this one, with its owner's total")
    func processes() async throws {
        let sampler = Sampler()
        _ = await sampler.sample(.processes)
        let start = clock_gettime_nsec_np(CLOCK_UPTIME_RAW)
        while clock_gettime_nsec_np(CLOCK_UPTIME_RAW) - start < 200_000_000 {}
        let snapshot = await sampler.sample(.processes)

        let app = try #require(snapshot.apps.first { $0.processes.contains { $0.identity.pid == getpid() } })
        let process = try #require(app.processes.first { $0.identity.pid == getpid() })
        #expect(process.identity.isMine && process.identity.isRunning)
        #expect(process.usage.cpu > 0.1)
        #expect(process.usage.memory > 1_000_000)
        #expect(process.usage.hasPowerAndDisk)
        // launchd belongs to root, which keeps its power use private.
        let launchd = try #require(snapshot.apps.flatMap(\.processes).first { $0.identity.pid == 1 })
        #expect(!launchd.usage.hasPowerAndDisk)
        #expect(app.usage.memory >= process.usage.memory)
        #expect(snapshot.apps.contains { $0.owner == .system })
    }

    @Test("Everything can be demanded, let go of and demanded again")
    func everything() async throws {
        let sampler = Sampler()
        let everything: Demand = [
            .transfers, .gpu, .power, .sensors, .processes, .processGPU, .processNetwork,
        ]
        for demand in [everything, everything, [], everything, everything] {
            let snapshot = await sampler.sample(demand)
            #expect(snapshot.apps.isEmpty == demand.isEmpty)
            // Leaves time for the traffic monitor's callbacks to arrive.
            try await Task.sleep(for: .milliseconds(200))
        }
    }

    @Test("Traffic is counted for the process that causes it")
    func traffic() async throws {
        let monitor = try #require(ProcessTrafficMonitor())
        let (listener, address) = try listen()
        defer { close(listener) }
        let sender = socket(AF_INET, SOCK_STREAM, 0)
        defer { close(sender) }
        try #require(withAddress(address) { connect(sender, $0, $1) } == 0)
        let receiver = accept(listener, nil, nil)
        defer { close(receiver) }
        var buffer = [UInt8](repeating: 1, count: 10_000)
        var moved = 0
        var counted: (received: UInt64, sent: UInt64) = (0, 0)
        // How soon the counts arrive depends on how busy the Mac is.
        for _ in 0..<50 where counted.sent < 100_000 || counted.received < 100_000 {
            try #require(send(sender, buffer, buffer.count, 0) == buffer.count)
            try #require(recv(receiver, &buffer, buffer.count, MSG_WAITALL) == buffer.count)
            moved += buffer.count
            try await Task.sleep(for: .milliseconds(100))
            if let mine = monitor.collect()[getpid()] {
                counted.received += mine.received
                counted.sent += mine.sent
            }
        }
        #expect(counted.sent >= 100_000 && counted.sent <= moved)
        #expect(counted.received >= 100_000 && counted.received <= moved)
    }

    @Test("A listening port is found")
    func ports() throws {
        let (listener, address) = try listen()
        defer { close(listener) }
        let port = ListeningPort(port: UInt16(bigEndian: address.sin_port), isLocal: true)
        #expect(ListeningPort.ports(of: getpid()).contains(port))
    }

    /// Opens a port on the loopback interface, one that was free.
    private func listen() throws -> (descriptor: Int32, address: sockaddr_in) {
        let descriptor = socket(AF_INET, SOCK_STREAM, 0)
        var address = sockaddr_in()
        address.sin_family = sa_family_t(AF_INET)
        address.sin_addr.s_addr = UInt32(0x7f00_0001).bigEndian
        try #require(withAddress(address) { bind(descriptor, $0, $1) } == 0)
        try #require(Darwin.listen(descriptor, 1) == 0)
        var length = socklen_t(MemoryLayout<sockaddr_in>.size)
        try withUnsafeMutablePointer(to: &address) {
            try $0.withMemoryRebound(to: sockaddr.self, capacity: 1) {
                try #require(getsockname(descriptor, $0, &length) == 0)
            }
        }
        return (descriptor, address)
    }

    private func withAddress(_ address: sockaddr_in, _ body: (UnsafePointer<sockaddr>, socklen_t) -> Int32) -> Int32 {
        withUnsafePointer(to: address) {
            $0.withMemoryRebound(to: sockaddr.self, capacity: 1) {
                body($0, socklen_t(MemoryLayout<sockaddr_in>.size))
            }
        }
    }
}
