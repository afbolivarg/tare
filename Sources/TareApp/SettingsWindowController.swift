// SPDX-License-Identifier: MIT

import AppKit
import TareCore

/// The Settings window. Changes apply right away.
final class SettingsWindowController: NSWindowController {
    private static let intervals = [1.0, 2, 5]

    private let preferences = Preferences()
    private lazy var menuBarItem = checkbox("Show Tare in the menu bar", #selector(toggleMenuBarItem))
    private lazy var loginItem = checkbox("Open at login", #selector(toggleLoginItem))
    private lazy var history = checkbox("Keep a year of history", #selector(toggleHistory))
    private lazy var readings = Preferences.MenuBarReading.allCases.map {
        checkbox($0.title, #selector(toggleReading))
    }
    private lazy var interval = popUp(["Often (1 second)", "Normally (2 seconds)", "Rarely (5 seconds)"], #selector(changeInterval))
    private lazy var temperature = popUp(["Celsius", "Fahrenheit"], #selector(changeTemperature))

    init() {
        let window = NSWindow(
            contentRect: .zero, styleMask: [.titled, .closable], backing: .buffered, defer: true)
        window.title = "Settings"
        super.init(window: window)
        window.contentView = makeContent()
        window.setContentSize(window.contentView?.fittingSize ?? .zero)
        // The menu bar item can change settings too, from its menu.
        DistributedNotificationCenter.default().addObserver(
            self, selector: #selector(update), name: Preferences.didChange, object: nil)
        update()
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError("Tare builds its views in code") }

    override func showWindow(_ sender: Any?) {
        update()
        if let window, !window.isVisible { center(window) }
        super.showWindow(sender)
    }

    /// Opens over the main window, so on the display where it was asked for.
    private func center(_ window: NSWindow) {
        guard let main = NSApp.mainWindow else { return window.center() }
        window.setFrameOrigin(
            NSPoint(x: main.frame.midX - window.frame.width / 2, y: main.frame.midY - window.frame.height / 2))
    }

    private func makeContent() -> NSView {
        let half = (readings.count + 1) / 2
        let readingGrid = NSGridView(
            views: (0..<half).map { row in
                [readings[row], row + half < readings.count ? readings[row + half] : NSGridCell.emptyContentView]
            })
        readingGrid.columnSpacing = 24
        readingGrid.rowSpacing = 6

        let note = NSTextField(wrappingLabelWithString: "The menu bar item records history, in one file of 327 KB that never grows.")
        note.font = .preferredFont(forTextStyle: .subheadline)
        note.textColor = .secondaryLabelColor
        note.preferredMaxLayoutWidth = 280

        let grid = NSGridView(views: [
            [label("Menu bar:"), menuBarItem],
            [NSGridCell.emptyContentView, loginItem],
            [label("Readings:"), readingGrid],
            [label("History:"), history],
            [NSGridCell.emptyContentView, note],
            [label("Update:"), interval],
            [label("Temperature:"), temperature],
        ])
        grid.column(at: 0).xPlacement = .trailing
        grid.rowAlignment = .firstBaseline
        grid.rowSpacing = 8
        grid.columnSpacing = 10
        for row in [2, 3, 5] { grid.row(at: row).topPadding = 12 }
        grid.cell(for: readingGrid)?.rowAlignment = .none
        grid.cell(for: readingGrid)?.yPlacement = .top

        let content = NSView()
        grid.translatesAutoresizingMaskIntoConstraints = false
        content.addSubview(grid)
        NSLayoutConstraint.activate([
            grid.topAnchor.constraint(equalTo: content.topAnchor, constant: 24),
            grid.bottomAnchor.constraint(equalTo: content.bottomAnchor, constant: -24),
            grid.leadingAnchor.constraint(equalTo: content.leadingAnchor, constant: 32),
            grid.trailingAnchor.constraint(equalTo: content.trailingAnchor, constant: -32),
        ])
        return content
    }

    @objc private func update() {
        let showsItem = preferences.showsMenuBarItem
        menuBarItem.state = showsItem ? .on : .off
        loginItem.state = preferences.opensAtLogin ? .on : .off
        loginItem.isEnabled = showsItem
        history.state = preferences.recordsHistory ? .on : .off
        history.isEnabled = showsItem
        let shown = preferences.menuBarReadings
        for (reading, button) in zip(Preferences.MenuBarReading.allCases, readings) {
            button.state = shown.contains(reading) ? .on : .off
            button.isEnabled = showsItem
        }
        interval.selectItem(at: Self.intervals.firstIndex { $0 >= preferences.interval } ?? 1)
        temperature.selectItem(at: preferences.usesFahrenheit ? 1 : 0)
    }

    // MARK: Actions

    @objc private func toggleMenuBarItem() {
        preferences.showsMenuBarItem = menuBarItem.state == .on
        MenuBarItem.launchIfNeeded()
    }

    @objc private func toggleLoginItem() { preferences.opensAtLogin = loginItem.state == .on }

    @objc private func toggleReading() {
        let shown = zip(Preferences.MenuBarReading.allCases, readings).filter { $1.state == .on }.map(\.0)
        preferences.menuBarReadings = Set(shown)
    }

    @objc private func toggleHistory() { preferences.recordsHistory = history.state == .on }

    @objc private func changeInterval() { preferences.interval = Self.intervals[interval.indexOfSelectedItem] }

    @objc private func changeTemperature() { preferences.usesFahrenheit = temperature.indexOfSelectedItem == 1 }

    // MARK: Controls

    private func label(_ text: String) -> NSTextField { NSTextField(labelWithString: text) }

    private func checkbox(_ title: String, _ action: Selector) -> NSButton {
        NSButton(checkboxWithTitle: title, target: self, action: action)
    }

    private func popUp(_ titles: [String], _ action: Selector) -> NSPopUpButton {
        let button = NSPopUpButton()
        button.addItems(withTitles: titles)
        button.target = self
        button.action = action
        return button
    }
}

extension Preferences.MenuBarReading {
    fileprivate var title: String {
        switch self {
        case .cpu: "CPU"
        case .memory: "Memory"
        case .gpu: "GPU"
        case .network: "Network"
        case .power: "Power"
        case .temperature: "Temperature"
        }
    }
}
