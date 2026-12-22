// SPDX-License-Identifier: MIT

import Testing

@testable import TareCore

@Suite("Grouping processes by app")
struct OwnerTests {
    private func owner(_ path: String?, responsible: String? = nil) -> Owner {
        Owner(path: path, name: "fallback", responsiblePath: responsible)
    }

    @Test("A helper counts toward the app that ships it")
    func helper() {
        let owner = owner("/Applications/Google Chrome.app/Contents/Frameworks/X/Helper (GPU).app/Contents/MacOS/Helper")
        #expect(owner.name == "Google Chrome")
        #expect(owner.id == "/Applications/Google Chrome.app")
        #expect(owner.kind == .app)
    }

    @Test("A command counts toward the app that started it")
    func command() {
        let owner = owner(
            "/bin/zsh", responsible: "/System/Applications/Utilities/Terminal.app/Contents/MacOS/Terminal")
        #expect(owner.name == "Terminal")
    }

    @Test("Web content counts toward the browser")
    func webContent() {
        let owner = owner(
            "/System/Library/Frameworks/WebKit.framework/XPCServices/com.apple.WebKit.WebContent.xpc/Contents/MacOS/WebContent",
            responsible: "/System/Volumes/Preboot/Cryptexes/App/System/Applications/Safari.app/Contents/MacOS/Safari")
        #expect(owner.name == "Safari")
    }

    @Test(
        "Services of macOS stay together",
        arguments: [
            "/usr/libexec/trustd",
            "/System/Library/PrivateFrameworks/SkyLight.framework/Resources/WindowServer",
            "/System/Library/CoreServices/Dock.app/Contents/MacOS/Dock",
        ])
    func system(path: String) {
        #expect(owner(path) == .system)
    }

    @Test("Finder is an app, although it lives among the services")
    func finder() {
        #expect(owner("/System/Library/CoreServices/Finder.app/Contents/MacOS/Finder").kind == .app)
    }

    @Test("A tool without an app stands alone")
    func tool() {
        let owner = owner("/opt/homebrew/opt/postgresql@17/bin/postgres")
        #expect(owner.name == "postgres")
        #expect(owner.kind == .tool)
    }

    @Test("A process without a path belongs to macOS")
    func unknown() {
        #expect(owner(nil) == .system)
    }
}
