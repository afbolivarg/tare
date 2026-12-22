// SPDX-License-Identifier: MIT

import CTare
import Foundation

/// The facts about a process that never change while it runs.
public final class ProcessIdentity: Sendable {
    public let pid: pid_t
    public let parent: pid_t
    public let user: uid_t
    public let started: Date
    public let name: String
    /// The executable, or nil when macOS does not say.
    public let path: String?
    public let owner: Owner

    init(pid: pid_t, parent: pid_t, user: uid_t, started: Date, shortName: String) {
        let path = Self.path(of: pid)
        self.pid = pid
        self.parent = parent
        self.user = user
        self.started = started
        self.path = path
        // The kernel cuts its own copy of the name off at 16 characters.
        name = path.map { String($0[$0.index(after: $0.lastIndex(of: "/") ?? $0.startIndex)...]) } ?? shortName

        let responsible = tare_responsible_pid(pid)
        owner = Owner(path: path, name: name, responsiblePath: responsible == pid ? nil : Self.path(of: responsible))
    }

    /// Whether the current user may quit this process.
    public var isMine: Bool { user == getuid() }

    /// Whether `pid` still belongs to this process. macOS reuses numbers.
    public var isRunning: Bool {
        var info = proc_bsdinfo()
        let size = Int32(MemoryLayout<proc_bsdinfo>.size)
        guard proc_pidinfo(pid, PROC_PIDTBSDINFO, 0, &info, size) == size else {
            return !isMine && kill(pid, 0) == -1 && errno == EPERM
        }
        return Date(seconds: info.pbi_start_tvsec, microseconds: info.pbi_start_tvusec) == started
    }

    static func path(of pid: pid_t) -> String? {
        withUnsafeTemporaryAllocation(of: CChar.self, capacity: 4 * Int(MAXPATHLEN)) { buffer in
            guard proc_pidpath(pid, buffer.baseAddress, UInt32(buffer.count)) > 0 else { return nil }
            return String(cString: buffer.baseAddress!)
        }
    }
}

extension Date {
    init(seconds: UInt64, microseconds: UInt64) {
        self.init(timeIntervalSince1970: Double(seconds) + Double(microseconds) / 1_000_000)
    }
}

/// The app that a process belongs to, as a person would see it.
public struct Owner: Sendable, Hashable {
    public enum Kind: Sendable {
        /// An app with an icon.
        case app
        /// A tool or service that belongs to no app.
        case tool
        /// Part of macOS.
        case system
    }

    /// The path of the app or the tool.
    public let id: String
    public let name: String
    public let kind: Kind

    public static let system = Owner(id: "macOS", name: "macOS", kind: .system)

    private init(id: String, name: String, kind: Kind) {
        self.id = id
        self.name = name
        self.kind = kind
    }

    /// Finds the owner of an executable.
    ///
    /// - Parameters:
    ///   - path: The executable of the process itself.
    ///   - name: The name to use if the process turns out to stand alone.
    ///   - responsiblePath: The executable of the process macOS holds
    ///     responsible for it, if that is another one.
    init(path: String?, name: String, responsiblePath: String?) {
        if let app = responsiblePath.flatMap(Self.app(containing:)) ?? path.flatMap(Self.app(containing:)) {
            self = app
        } else if let path = responsiblePath ?? path, !Self.isPartOfSystem(path) {
            self.init(id: path, name: (path as NSString).lastPathComponent, kind: .tool)
        } else {
            self = .system
        }
    }

    public static func == (left: Owner, right: Owner) -> Bool { left.id == right.id }

    public func hash(into hasher: inout Hasher) { hasher.combine(id) }

    /// The outermost app around an executable, so that a helper app counts
    /// toward the app that ships it.
    private static func app(containing path: String) -> Owner? {
        guard let suffix = path.range(of: ".app/") else { return nil }
        let bundle = path[..<path.index(before: suffix.upperBound)]
        guard !isPartOfSystem(path) || isSystemApp(bundle) else { return nil }
        let name = bundle[(bundle.lastIndex(of: "/").map(bundle.index(after:)) ?? bundle.startIndex)...].dropLast(4)
        return Owner(id: String(bundle), name: String(name), kind: .app)
    }

    /// Apps such as Mail live among hundreds of macOS services. These are the
    /// ones people know by name.
    private static func isSystemApp(_ bundle: Substring) -> Bool {
        bundle.contains("/System/Applications/") || bundle == "/System/Library/CoreServices/Finder.app"
    }

    private static func isPartOfSystem(_ path: String) -> Bool {
        ["/System/", "/usr/libexec/", "/usr/sbin/", "/usr/bin/", "/bin/", "/sbin/", "/Library/Apple/"]
            .contains(where: path.hasPrefix)
    }
}
