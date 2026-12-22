// SPDX-License-Identifier: MIT

import CTare
import Foundation

/// Bytes received and sent by the Mac's own network interfaces.
///
/// Tunnels and bridges are left out: their traffic travels through a physical
/// interface too, and would be counted twice.
struct NetworkSampler {
    private var counters: [UInt16: TransferCounter] = [:]
    private var buffer: [UInt8] = []

    mutating func sample(over seconds: Double) -> TransferRate {
        var request: [Int32] = [CTL_NET, PF_ROUTE, 0, 0, NET_RT_IFLIST2, 0]
        var size = 0
        guard sysctl(&request, 6, nil, &size, nil, 0) == 0 else { return TransferRate() }
        if buffer.count < size { buffer = [UInt8](repeating: 0, count: size + 1024) }
        size = buffer.count
        guard sysctl(&request, 6, &buffer, &size, nil, 0) == 0 else { return TransferRate() }

        var rate = TransferRate()
        buffer.withUnsafeBytes { bytes in
            var offset = 0
            while offset + MemoryLayout<if_msghdr>.size <= size {
                let header = bytes.loadUnaligned(fromByteOffset: offset, as: if_msghdr.self)
                guard header.ifm_msglen > 0 else { break }
                defer { offset += Int(header.ifm_msglen) }
                guard Int32(header.ifm_type) == RTM_IFINFO2,
                    offset + MemoryLayout<if_msghdr2>.size + MemoryLayout<sockaddr_dl>.size <= size
                else { continue }

                let message = bytes.loadUnaligned(fromByteOffset: offset, as: if_msghdr2.self)
                let nameOffset =
                    offset + MemoryLayout<if_msghdr2>.size + MemoryLayout<sockaddr_dl>.offset(of: \.sdl_data)!
                // "en0" and its siblings are Wi-Fi, Ethernet and tethered phones.
                guard bytes[nameOffset] == UInt8(ascii: "e"), bytes[nameOffset + 1] == UInt8(ascii: "n") else {
                    continue
                }
                let interface = counters[message.ifm_index, default: TransferCounter()].advance(
                    incoming: message.ifm_data.ifi_ibytes, outgoing: message.ifm_data.ifi_obytes, over: seconds)
                rate.incoming += interface.incoming
                rate.outgoing += interface.outgoing
            }
        }
        return rate
    }
}

/// Network traffic per process, from the framework behind `nettop`.
///
/// Watching every connection is the most expensive thing Tare can do, so a
/// monitor exists only while traffic per process is on screen.
final class ProcessTrafficMonitor {
    private typealias Manager = UnsafeMutableRawPointer
    private typealias Source = UnsafeMutableRawPointer
    private typealias DictionaryBlock = @convention(block) (CFDictionary) -> Void
    private typealias VoidBlock = @convention(block) () -> Void
    private typealias SourceBlock = @convention(block) (Source, UnsafeMutableRawPointer?) -> Void

    // The framework keeps every block it is given, so all of them escape.
    private typealias Create = @convention(c) (CFAllocator?, DispatchQueue, @escaping SourceBlock) -> Manager?
    private typealias Destroy = @convention(c) (Manager) -> Void
    private typealias AddAll = @convention(c) (Manager, UInt64, UInt64) -> Int32
    private typealias Query = @convention(c) (Manager, @escaping VoidBlock) -> Void
    private typealias OnCounts = @convention(c) (Source, @escaping DictionaryBlock) -> Void
    private typealias OnRemoval = @convention(c) (Source, @escaping VoidBlock) -> Void
    private typealias Describe = @convention(c) (Source) -> Void

    /// The framework's functions, or nil if this version of macOS lacks one.
    private struct Library {
        let create: Create
        let destroy: Destroy
        let addTCP: AddAll
        let addUDP: AddAll
        let query: Query
        let onCounts: OnCounts
        let onRemoval: OnRemoval
        let describe: Describe

        init?() {
            let path = "/System/Library/PrivateFrameworks/NetworkStatistics.framework/NetworkStatistics"
            guard let handle = dlopen(path, RTLD_LAZY),
                let create = dlsym(handle, "NStatManagerCreate"),
                let destroy = dlsym(handle, "NStatManagerDestroy"),
                let addTCP = dlsym(handle, "NStatManagerAddAllTCPWithFilter"),
                let addUDP = dlsym(handle, "NStatManagerAddAllUDPWithFilter"),
                let query = dlsym(handle, "NStatManagerQueryAllSources"),
                let onCounts = dlsym(handle, "NStatSourceSetCountsBlock"),
                let describe = dlsym(handle, "NStatSourceQueryDescription"),
                let onRemoval = dlsym(handle, "NStatSourceSetRemovedBlock")
            else { return nil }
            self.create = unsafeBitCast(create, to: Create.self)
            self.destroy = unsafeBitCast(destroy, to: Destroy.self)
            self.addTCP = unsafeBitCast(addTCP, to: AddAll.self)
            self.addUDP = unsafeBitCast(addUDP, to: AddAll.self)
            self.query = unsafeBitCast(query, to: Query.self)
            self.onCounts = unsafeBitCast(onCounts, to: OnCounts.self)
            self.onRemoval = unsafeBitCast(onRemoval, to: OnRemoval.self)
            self.describe = unsafeBitCast(describe, to: Describe.self)
        }
    }

    private struct Flow {
        var received: UInt64
        var sent: UInt64
    }

    private let library: Library
    private let manager: Manager

    /// Everything the framework's callbacks touch. They all arrive on `queue`.
    private final class State: @unchecked Sendable {
        let queue = DispatchQueue(label: "Tare.ProcessTraffic", qos: .utility)
        var flows: [Source: Flow] = [:]
        /// Whether the connections that were open from the start have been counted.
        var isSettled = false
        /// Bytes moved since the last time they were collected.
        var moved: [pid_t: (received: UInt64, sent: UInt64)] = [:]

        func record(_ counts: CFDictionary, from source: Source) {
            let counts = counts as NSDictionary
            // The process is 0 until the framework finds out who it is.
            guard let pid = counts["processID"] as? pid_t, pid > 0,
                let received = counts["rxBytes"] as? UInt64,
                let sent = counts["txBytes"] as? UInt64
            else { return }
            // The first count of a connection covers its whole life, which only
            // belongs in this interval if the connection does.
            if let last = flows[source], received >= last.received, sent >= last.sent {
                moved[pid, default: (0, 0)].received += received - last.received
                moved[pid, default: (0, 0)].sent += sent - last.sent
            }
            flows[source] = Flow(received: received, sent: sent)
        }
    }

    private let state = State()

    init?() {
        guard let library = Library() else { return nil }
        let state = state
        let onSource: SourceBlock = { source, _ in
            if state.isSettled { state.flows[source] = Flow(received: 0, sent: 0) }
            library.onCounts(source) { state.record($0, from: source) }
            library.onRemoval(source) { state.flows[source] = nil }
            // Counts name no process until the source has been described once.
            library.describe(source)
        }
        guard let manager = library.create(nil, state.queue, onSource) else { return nil }
        self.library = library
        self.manager = manager
        _ = library.addTCP(manager, 0, 0)
        _ = library.addUDP(manager, 0, 0)
    }

    deinit { library.destroy(manager) }

    /// Returns the bytes each process moved since the last call, and asks for
    /// fresh counts to have them ready for the next one.
    func collect() -> [pid_t: (received: UInt64, sent: UInt64)] {
        let moved = state.queue.sync {
            defer { state.moved.removeAll(keepingCapacity: true) }
            return state.moved
        }
        library.query(manager) { [state] in state.isSettled = true }
        return moved
    }
}
