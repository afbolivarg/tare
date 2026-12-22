// SPDX-License-Identifier: MIT

import AppKit
import TareCore
import TareUI

/// Runs the menu bar item and records history.
final class AgentDelegate: NSObject, NSApplicationDelegate, NSMenuDelegate {
    private let preferences = Preferences()
    private let heartbeat = Heartbeat()
    private let item = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)
    private lazy var menu = StatusMenu()
    private var recent = RecentHistory()
    private var file: HistoryFile?
    private var loginItem = LoginItem()
    private var readings: [StatusImage.Reading] = []
    private var isAsleep = false

    func applicationDidFinishLaunching(_ notification: Notification) {
        item.autosaveName = "Tare"
        item.button?.setAccessibilityLabel("Tare")
        // The menu is built when it opens for the first time. Most of the time
        // it is closed.
        item.menu = NSMenu()
        item.menu?.delegate = self
        heartbeat.onSample = { [weak self] in self?.show($0) }

        DistributedNotificationCenter.default().addObserver(
            self, selector: #selector(applyPreferences), name: Preferences.didChange, object: nil)
        let workspace = NSWorkspace.shared.notificationCenter
        workspace.addObserver(self, selector: #selector(sleep), name: NSWorkspace.screensDidSleepNotification, object: nil)
        workspace.addObserver(self, selector: #selector(wake), name: NSWorkspace.screensDidWakeNotification, object: nil)
        applyPreferences()
    }

    @objc private func applyPreferences() {
        loginItem.update()
        guard preferences.showsMenuBarItem else { return NSApp.terminate(nil) }
        if preferences.recordsHistory {
            if file == nil { file = HistoryFile(writable: true) }
        } else {
            file = nil
        }
        readings = []
        updateHeartbeat()
        heartbeat.sampleNow()
    }

    // Nobody reads a menu bar on a dark display.
    @objc private func sleep() {
        isAsleep = true
        updateHeartbeat()
    }

    @objc private func wake() {
        isAsleep = false
        updateHeartbeat()
    }

    private func updateHeartbeat(isMenuOpen: Bool = false) {
        var demand: Demand = isMenuOpen ? [.processes, .transfers, .power] : []
        let shown = preferences.menuBarReadings
        if shown.contains(.network) || file != nil { demand.insert(.transfers) }
        if shown.contains(.gpu) { demand.insert(.gpu) }
        if shown.contains(.power) { demand.insert(.power) }
        if shown.contains(.temperature) { demand.insert(.sensors) }
        heartbeat.demand = demand
        heartbeat.interval = isAsleep ? 0 : isMenuOpen ? preferences.interval : preferences.menuBarInterval
    }

    private func show(_ snapshot: Snapshot) {
        recent.append(snapshot)
        file?.record(snapshot)

        let readings = StatusImage.readings(preferences.menuBarReadings, in: snapshot, fahrenheit: preferences.usesFahrenheit)
        let isClose =
            readings.count == self.readings.count && zip(readings, self.readings).allSatisfy { $0.isClose(to: $1) }
        if !isClose || item.button?.image == nil {
            self.readings = readings
            item.button?.image = StatusImage.make(readings)
            item.button?.setAccessibilityValue(readings.map { "\($0.label) \($0.value)" }.joined(separator: ", "))
        }
        if !snapshot.apps.isEmpty { menu.show(snapshot, recent: recent) }
    }

    // MARK: Menu

    func menuWillOpen(_ openedMenu: NSMenu) {
        menu.fill(openedMenu)
        menu.showCharts(recent)
        updateHeartbeat(isMenuOpen: true)
        heartbeat.sampleNow()
    }

    func menuDidClose(_ closedMenu: NSMenu) {
        updateHeartbeat()
        // Lets the chosen item act before the menu and its views go away.
        DispatchQueue.main.async { [self] in
            closedMenu.removeAllItems()
            menu = StatusMenu()
        }
    }
}
