// SPDX-License-Identifier: MIT

import AppKit
import TareCore

final class AppDelegate: NSObject, NSApplicationDelegate {
    private lazy var window = MainWindowController()
    private lazy var settings = SettingsWindowController()

    func applicationWillFinishLaunching(_ notification: Notification) {
        NSApp.mainMenu = MainMenu.make()
        NSWindow.allowsAutomaticWindowTabbing = false
    }

    func applicationDidFinishLaunching(_ notification: Notification) {
        window.showWindow(nil)
        MenuBarItem.launchIfNeeded()
        NSApp.activate()
    }

    // The menu bar item is an app of its own, so nothing needs this one once
    // its window is closed. Quitting is what gives the memory back.
    func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool { true }

    func applicationSupportsSecureRestorableState(_ app: NSApplication) -> Bool { true }

    /// Handles `tare://cpu` and `tare://app?id=/Applications/Safari.app`.
    func application(_ application: NSApplication, open urls: [URL]) {
        guard let url = urls.first, let host = url.host() else { return }
        window.showWindow(nil)
        if let page = Page(rawValue: host) {
            window.show(page)
        } else if host == "app" {
            let items = URLComponents(url: url, resolvingAgainstBaseURL: false)?.queryItems
            items?.first { $0.name == "id" }?.value.map(window.reveal)
        }
    }

    @objc func showSettings(_ sender: Any?) {
        settings.showWindow(sender)
    }

    @objc func showPage(_ sender: NSMenuItem) {
        guard Page.allCases.indices.contains(sender.tag) else { return }
        window.show(Page.allCases[sender.tag])
    }

    @objc func showProjectPage(_ sender: Any?) {
        guard let url = URL(string: "https://github.com/afbolivarg/tare") else { return }
        NSWorkspace.shared.open(url)
    }
}
