// SPDX-License-Identifier: MIT

import CTare
import Foundation

/// A TCP port that a process accepts connections on.
public struct ListeningPort: Sendable, Hashable {
    public let port: UInt16
    /// Whether only this Mac can connect.
    public let isLocal: Bool

    /// The ports of one process. Empty for processes of other users, which
    /// macOS keeps private.
    static func ports(of pid: pid_t) -> [ListeningPort] {
        let capacity = proc_pidinfo(pid, PROC_PIDLISTFDS, 0, nil, 0)
        guard capacity > 0 else { return [] }
        let stride = MemoryLayout<proc_fdinfo>.stride
        return withUnsafeTemporaryAllocation(of: proc_fdinfo.self, capacity: Int(capacity) / stride) { files in
            let size = proc_pidinfo(pid, PROC_PIDLISTFDS, 0, files.baseAddress, capacity)
            guard size > 0 else { return [] }
            // A server listens once for IPv4 and once for IPv6. That is one port.
            var ports: [UInt16: Bool] = [:]
            for file in files.prefix(Int(size) / stride) where file.proc_fdtype == UInt32(PROX_FDTYPE_SOCKET) {
                guard let port = listeningPort(of: pid, file: file.proc_fd) else { continue }
                ports[port.port] = (ports[port.port] ?? true) && port.isLocal
            }
            return ports.map { ListeningPort(port: $0.key, isLocal: $0.value) }.sorted { $0.port < $1.port }
        }
    }

    private static func listeningPort(of pid: pid_t, file: Int32) -> ListeningPort? {
        var info = socket_fdinfo()
        let size = Int32(MemoryLayout<socket_fdinfo>.size)
        guard proc_pidfdinfo(pid, file, PROC_PIDFDSOCKETINFO, &info, size) == size,
            info.psi.soi_kind == SOCKINFO_TCP,
            info.psi.soi_proto.pri_tcp.tcpsi_state == TSI_S_LISTEN
        else { return nil }

        let socket = info.psi.soi_proto.pri_tcp.tcpsi_ini
        let port = UInt16(bigEndian: UInt16(truncatingIfNeeded: socket.insi_lport))
        guard port > 0 else { return nil }
        let isLocal: Bool
        if socket.insi_vflag & UInt8(INI_IPV4) != 0 {
            isLocal = UInt32(bigEndian: socket.insi_laddr.ina_46.i46a_addr4.s_addr) >> 24 == 127
        } else {
            // ::1
            isLocal = withUnsafeBytes(of: socket.insi_laddr.ina_6) { $0.dropLast().allSatisfy { $0 == 0 } && $0.last == 1 }
        }
        return ListeningPort(port: port, isLocal: isLocal)
    }
}

/// A port together with the process behind it.
public struct PortReading: Sendable {
    public let port: ListeningPort
    public let process: ProcessIdentity

    /// Every port the current user's processes listen on, lowest first.
    public static func all(in apps: [AppReading]) -> [PortReading] {
        apps
            .flatMap(\.processes)
            .filter(\.identity.isMine)
            .flatMap { process in
                ListeningPort.ports(of: process.identity.pid).map { PortReading(port: $0, process: process.identity) }
            }
            .sorted { ($0.port.port, $0.process.pid) < ($1.port.port, $1.process.pid) }
    }
}
