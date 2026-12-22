// SPDX-License-Identifier: MIT

import ServiceManagement
import TareCore

/// Keeps the list of login items in step with the setting.
///
/// The menu bar item adds itself. Were the window to add it as a helper, macOS
/// would tie it to one exact build unless it is signed with a certificate, and
/// quit every later one at login.
struct LoginItem {
    private let service = SMAppService.mainApp
    private var isWanted = Preferences().opensAtLogin

    /// Taking the item off the list in System Settings turns the setting off.
    init() {
        if isWanted, service.status == .notRegistered { Preferences().opensAtLogin = false }
    }

    mutating func update() {
        let preferences = Preferences()
        guard preferences.opensAtLogin != isWanted else { return }
        isWanted = preferences.opensAtLogin
        if isWanted {
            try? service.register()
            // It was turned off in System Settings, and only that turns it on.
            if service.status == .requiresApproval { SMAppService.openSystemSettingsLoginItems() }
            if service.status == .notRegistered { preferences.opensAtLogin = false }
        } else {
            try? service.unregister()
        }
    }
}
