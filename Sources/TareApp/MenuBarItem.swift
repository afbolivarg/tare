// SPDX-License-Identifier: MIT

import AppKit
import TareCore

/// Starts the app inside this one that shows readings in the menu bar. It quits
/// by itself once it is turned off.
enum MenuBarItem {
    static func launchIfNeeded() {
        guard Preferences().showsMenuBarItem,
            NSRunningApplication.runningApplications(withBundleIdentifier: Bundles.agent).isEmpty
        else { return }
        let url = Bundle.main.bundleURL.appending(path: "Contents/Library/LoginItems/Tare Menu Bar.app")
        let configuration = NSWorkspace.OpenConfiguration()
        configuration.activates = false
        configuration.addsToRecentItems = false
        NSWorkspace.shared.openApplication(at: url, configuration: configuration)
    }
}
