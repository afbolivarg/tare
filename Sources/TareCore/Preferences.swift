// SPDX-License-Identifier: MIT

import Foundation

/// Identifiers that the window, the menu bar item and the tool agree on.
public enum Bundles {
    public static let app = "io.github.afbolivarg.Tare"
    public static let agent = "io.github.afbolivarg.Tare.Agent"
    public static let urlScheme = "tare"
}

/// Settings, shared by the window and the menu bar item.
public struct Preferences {
    /// A reading the menu bar can show.
    public enum MenuBarReading: String, CaseIterable, Sendable {
        case cpu, memory, gpu, network, power, temperature
    }

    /// Posted to every process when a setting changes.
    public static let didChange = Notification.Name("io.github.afbolivarg.Tare.PreferencesDidChange")

    private let defaults: UserDefaults

    public init(suite: String = "io.github.afbolivarg.Tare.shared") {
        defaults = UserDefaults(suiteName: suite) ?? .standard
        defaults.register(defaults: [
            // Off until asked for, so that closing the window leaves nothing running.
            Key.showsMenuBarItem: false,
            Key.opensAtLogin: false,
            Key.menuBarReadings: [MenuBarReading.cpu.rawValue, MenuBarReading.memory.rawValue],
            Key.interval: 2.0,
            Key.recordsHistory: true,
            Key.usesFahrenheit: Locale.current.measurementSystem == .us,
        ])
    }

    public var showsMenuBarItem: Bool {
        get { defaults.bool(forKey: Key.showsMenuBarItem) }
        nonmutating set {
            // An item that is hidden has no reason to open.
            if !newValue { defaults.set(false, forKey: Key.opensAtLogin) }
            set(newValue, for: Key.showsMenuBarItem)
        }
    }

    /// Whether the menu bar item opens at login. It arranges that itself.
    public var opensAtLogin: Bool {
        get { defaults.bool(forKey: Key.opensAtLogin) }
        nonmutating set { set(newValue, for: Key.opensAtLogin) }
    }

    public var menuBarReadings: Set<MenuBarReading> {
        get { Set((defaults.stringArray(forKey: Key.menuBarReadings) ?? []).compactMap(MenuBarReading.init)) }
        nonmutating set { set(newValue.map(\.rawValue).sorted(), for: Key.menuBarReadings) }
    }

    /// Seconds between samples while the window is open.
    public var interval: Double {
        get { min(max(defaults.double(forKey: Key.interval), 1), 60) }
        nonmutating set { set(newValue, for: Key.interval) }
    }

    /// Seconds between samples in the menu bar. A glance needs less than a gaze.
    public var menuBarInterval: Double { interval * 2 }

    public var recordsHistory: Bool {
        get { defaults.bool(forKey: Key.recordsHistory) }
        nonmutating set { set(newValue, for: Key.recordsHistory) }
    }

    public var usesFahrenheit: Bool {
        get { defaults.bool(forKey: Key.usesFahrenheit) }
        nonmutating set { set(newValue, for: Key.usesFahrenheit) }
    }

    private func set(_ value: Any, for key: String) {
        defaults.set(value, forKey: key)
        DistributedNotificationCenter.default().postNotificationName(
            Self.didChange, object: nil, userInfo: nil, deliverImmediately: true)
    }

    private enum Key {
        static let showsMenuBarItem = "ShowsMenuBarItem"
        static let opensAtLogin = "OpensAtLogin"
        static let menuBarReadings = "MenuBarReadings"
        static let interval = "Interval"
        static let recordsHistory = "RecordsHistory"
        static let usesFahrenheit = "UsesFahrenheit"
    }
}
