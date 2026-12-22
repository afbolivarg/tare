// SPDX-License-Identifier: MIT

import CTare
import Foundation
import Security

/// Everything about one process that is too slow, or too rarely needed, to read
/// on every sample.
public struct ProcessDetails: Sendable {
    public struct Signature: Sendable {
        /// Who signed the code: "Google LLC", or "Apple".
        public var signer: String?
        public var team: String?
        public var isHardened = false
        public var isSandboxed = false
    }

    public var parentName: String?
    public var userName: String?
    public var arguments: [String] = []
    public var threads: Int?
    public var openFiles: Int?
    public var peakMemory: UInt64?
    public var cpuTime: Duration?
    /// Nil when the code is not signed, or signed by nobody in particular.
    public var signature: Signature?
    public var ports: [ListeningPort] = []

    public init(of identity: ProcessIdentity) {
        let pid = identity.pid
        parentName = ProcessIdentity.path(of: identity.parent).map { ($0 as NSString).lastPathComponent }
        userName = getpwuid(identity.user).map { String(cString: $0.pointee.pw_name) }
        arguments = Self.arguments(of: pid)
        ports = ListeningPort.ports(of: pid)

        var task = proc_taskinfo()
        let size = Int32(MemoryLayout<proc_taskinfo>.size)
        if proc_pidinfo(pid, PROC_PIDTASKINFO, 0, &task, size) == size {
            threads = Int(task.pti_threadnum)
        }
        let files = proc_pidinfo(pid, PROC_PIDLISTFDS, 0, nil, 0)
        if files > 0 {
            openFiles = Int(files) / MemoryLayout<proc_fdinfo>.stride
        }
        var resources = rusage_info_v6()
        if tare_process_usage(pid, &resources) {
            peakMemory = resources.ri_lifetime_max_phys_footprint
            let ticks = Double(resources.ri_user_time + resources.ri_system_time)
            cpuTime = .nanoseconds(Int64(ticks * Machine.nanosecondsPerTick))
        }
        signature = identity.path.flatMap(Self.signature(ofCodeAt:))
    }

    /// The command line a process was started with, without its own path.
    private static func arguments(of pid: pid_t) -> [String] {
        var request: [Int32] = [CTL_KERN, KERN_PROCARGS2, pid]
        var size = 0
        guard sysctl(&request, 3, nil, &size, nil, 0) == 0, size > 0 else { return [] }
        var bytes = [UInt8](repeating: 0, count: size)
        guard sysctl(&request, 3, &bytes, &size, nil, 0) == 0 else { return [] }
        return parseArguments(bytes.prefix(size))
    }

    /// The layout is: a count, the executable's path, padding, the arguments,
    /// and then the environment, which is none of Tare's business.
    static func parseArguments(_ bytes: ArraySlice<UInt8>) -> [String] {
        let countSize = MemoryLayout<Int32>.size
        guard bytes.count > countSize else { return [] }
        let count = bytes.withUnsafeBytes { Int($0.loadUnaligned(as: Int32.self)) }
        let afterPath = bytes.dropFirst(countSize).drop { $0 != 0 }.drop { $0 == 0 }
        return
            afterPath
            .split(separator: 0, maxSplits: max(count, 0), omittingEmptySubsequences: false)
            .prefix(count)
            .dropFirst()
            .map { String(decoding: $0, as: UTF8.self) }
    }

    private static func signature(ofCodeAt path: String) -> Signature? {
        var code: SecStaticCode?
        var information: CFDictionary?
        let flags = SecCSFlags(rawValue: kSecCSSigningInformation)
        guard SecStaticCodeCreateWithPath(URL(filePath: path) as CFURL, [], &code) == errSecSuccess, let code,
            SecCodeCopySigningInformation(code, flags, &information) == errSecSuccess,
            let information = information as? [CFString: Any]
        else { return nil }

        var signature = Signature()
        signature.team = information[kSecCodeInfoTeamIdentifier] as? String
        if let certificates = information[kSecCodeInfoCertificates] as? [SecCertificate], let leaf = certificates.first {
            signature.signer = SecCertificateCopySubjectSummary(leaf).map { signer(fromCertificateNamed: $0 as String) }
        } else if signature.team == nil {
            return nil
        }
        let codeFlags = information[kSecCodeInfoFlags] as? UInt32 ?? 0
        signature.isHardened = SecCodeSignatureFlags(rawValue: codeFlags).contains(.runtime)
        let entitlements = information[kSecCodeInfoEntitlementsDict] as? [String: Any]
        signature.isSandboxed = entitlements?["com.apple.security.app-sandbox"] as? Bool ?? false
        return signature
    }

    /// Turns "Developer ID Application: Google LLC (EQHXZ8M8AV)" into "Google LLC".
    static func signer(fromCertificateNamed name: String) -> String {
        if name == "Software Signing" || name.hasPrefix("Apple Mac OS Application Signing") { return "Apple" }
        var signer = name.split(separator: ": ", maxSplits: 1).last.map(String.init) ?? name
        if signer.hasSuffix(")"), let start = signer.range(of: " (", options: .backwards) {
            signer.removeSubrange(start.lowerBound...)
        }
        return signer
    }
}
