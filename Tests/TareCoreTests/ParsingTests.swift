// SPDX-License-Identifier: MIT

import Testing

@testable import TareCore

@Suite("Reading what macOS prints")
struct ParsingTests {
    @Test("Lines from ps")
    func processes() {
        let output = "    1  14288 812:03.41\n  420 199328 1:02:03.50\nnonsense\n  7 1\n"
        let expected: [PrivilegedProcesses.Line] = [
            .init(pid: 1, memory: 14_630_912, time: 48_723_410_000_000),
            .init(pid: 420, memory: 204_111_872, time: 3_723_500_000_000),
        ]
        #expect(PrivilegedProcesses.parse(Array(output.utf8)) == expected)
    }

    @Test("The creator of a graphics client")
    func creator() {
        #expect(GPUSampler.pid(fromCreator: "pid 420, WindowServer") == 420)
        #expect(GPUSampler.pid(fromCreator: "WindowServer") == nil)
    }

    @Test("Arguments end before the environment begins")
    func arguments() {
        var bytes = withUnsafeBytes(of: Int32(3)) { Array($0) }
        bytes += Array("/bin/tool\0\0\0\0tool\0--name\0a b\0SECRET=1\0".utf8)
        #expect(ProcessDetails.parseArguments(bytes[...]) == ["--name", "a b"])
        #expect(ProcessDetails.parseArguments([]) == [])
    }

    @Test(
        "Signers without the certificate's boilerplate",
        arguments: [
            ("Developer ID Application: Google LLC (EQHXZ8M8AV)", "Google LLC"),
            ("Software Signing", "Apple"),
            ("Apple Development: Jo (Work) (ABCDE12345)", "Jo (Work)"),
            ("Homemade", "Homemade"),
        ])
    func signer(certificate: String, signer: String) {
        #expect(ProcessDetails.signer(fromCertificateNamed: certificate) == signer)
    }
}
