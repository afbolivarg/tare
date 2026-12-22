// SPDX-License-Identifier: MIT

import AppKit
import TareCore
import TareUI

/// What the menu bar item opens: four tiles, the busiest apps and a way into
/// the window. It exists only while it is open.
final class StatusMenu: NSObject {
    private static let appCount = 5

    private let cpu = TileView(title: "CPU", color: .systemBlue)
    private let memory = TileView(title: "Memory", color: .systemGreen)
    private let network = TileView(title: "Network", color: .systemTeal)
    private let energy = TileView(title: "Energy", color: .systemOrange)
    private let icons = IconCache()
    private var apps: [NSMenuItem] = []
    private weak var menu: NSMenu?

    func fill(_ menu: NSMenu) {
        self.menu = menu
        menu.removeAllItems()

        let tiles = NSMenuItem()
        tiles.view = makeTiles()
        menu.addItem(tiles)
        menu.addItem(.separator())
        menu.addItem(.sectionHeader(title: "Busiest Apps"))
        apps = (0..<Self.appCount).map { _ in
            let item = NSMenuItem(title: "…", action: #selector(openApp(_:)), keyEquivalent: "")
            item.target = self
            #if compiler(>=6.4)
                // macOS 27 hides the images of menu items unless told otherwise.
                if #available(macOS 27.0, *) { item.preferredImageVisibility = .visible }
            #endif
            menu.addItem(item)
            return item
        }
        menu.addItem(.separator())
        menu.addItem(withTitle: "Open Tare", action: #selector(openWindow), keyEquivalent: "").target = self
        menu.addItem(withTitle: "Hide Menu Bar Item", action: #selector(hide), keyEquivalent: "").target = self
    }

    /// Shows what is already known, before the first sample arrives.
    func showCharts(_ recent: RecentHistory) {
        network.show(value: "–", caption: "", series: series([.networkReceived, .networkSent], recent), scale: .fitting(atLeast: 100_000))
        cpu.show(value: "–", caption: "", series: series([.cpu], recent), scale: .fixed(1))
        memory.show(value: "–", caption: "", series: series([.memory], recent), scale: .fixed(1))
        energy.show(value: "–", caption: "", series: series([.power], recent), scale: .fitting(atLeast: 10))
    }

    func show(_ snapshot: Snapshot, recent: RecentHistory) {
        guard menu != nil else { return }
        cpu.show(
            value: Format.percent(snapshot.cpu.total), caption: "of \(Machine.coreCount) cores",
            series: series([.cpu], recent), scale: .fixed(1))
        memory.show(
            value: Format.memory(snapshot.memory.used), caption: "of \(Format.memory(snapshot.memory.total))",
            series: series([.memory], recent), scale: .fixed(1))
        network.show(
            value: Format.rate(snapshot.network.incoming), caption: "↑ \(Format.rate(snapshot.network.outgoing))",
            series: series([.networkReceived, .networkSent], recent), scale: .fitting(atLeast: 100_000))
        energy.show(
            value: snapshot.power?.system.map(Format.power) ?? "–",
            caption: snapshot.power?.battery.map { "\(Format.wholePercent($0.charge)) battery" } ?? "",
            series: series([.power], recent), scale: .fitting(atLeast: 10))

        let busiest = snapshot.apps.sorted { $0.usage.cpu > $1.usage.cpu }.prefix(apps.count)
        for (item, app) in zip(apps, busiest) {
            item.attributedTitle = Self.title(app.owner.name, value: Format.percent(app.usage.cpu))
            item.image = icons.icon(for: app.owner)
            item.representedObject = app.owner.id
        }
    }

    /// A name on the left and a number on the right. A badge would do, but it
    /// keeps the width of its first number and cuts off longer ones.
    private static func title(_ name: String, value: String) -> NSAttributedString {
        let style = NSMutableParagraphStyle()
        style.tabStops = [NSTextTab(textAlignment: .right, location: 268)]
        let name = name.count > 28 ? name.prefix(27) + "…" : name[...]
        let title = NSMutableAttributedString(
            string: name + "\t", attributes: [.font: NSFont.menuFont(ofSize: 0), .paragraphStyle: style])
        title.append(
            NSAttributedString(
                string: value,
                attributes: [
                    .font: NSFont.monospacedDigitSystemFont(ofSize: NSFont.systemFontSize, weight: .regular),
                    .foregroundColor: NSColor.secondaryLabelColor, .paragraphStyle: style,
                ]))
        return title
    }

    private func series(_ metrics: [Metric], _ recent: RecentHistory) -> [ChartView.Series] {
        metrics.map { metric in
            let color: NSColor =
                switch metric {
                case .cpu: .systemBlue
                case .memory: .systemGreen
                case .networkReceived: .systemTeal
                case .networkSent: .systemIndigo
                default: .systemOrange
                }
            return .init(name: "", color: color, values: recent.series(metric))
        }
    }

    private func makeTiles() -> NSView {
        for (tile, page) in [(cpu, "cpu"), (memory, "memory"), (network, "network"), (energy, "energy")] {
            tile.onPress = { [weak self] in
                self?.menu?.cancelTracking()
                Self.open("\(Bundles.urlScheme)://\(page)")
            }
        }
        let grid = NSGridView(views: [[cpu, memory], [network, energy]])
        grid.rowSpacing = 8
        grid.columnSpacing = 8
        grid.translatesAutoresizingMaskIntoConstraints = false
        for tile in [cpu, memory, network, energy] { tile.widthAnchor.constraint(equalToConstant: 148).isActive = true }

        let view = NSView()
        view.addSubview(grid)
        NSLayoutConstraint.activate([
            grid.topAnchor.constraint(equalTo: view.topAnchor, constant: 8),
            grid.bottomAnchor.constraint(equalTo: view.bottomAnchor, constant: -6),
            grid.leadingAnchor.constraint(equalTo: view.leadingAnchor, constant: 12),
            grid.trailingAnchor.constraint(equalTo: view.trailingAnchor, constant: -12),
        ])
        view.setFrameSize(view.fittingSize)
        return view
    }

    // MARK: Actions

    @objc private func openWindow() { Self.open("\(Bundles.urlScheme)://overview") }

    @objc private func openApp(_ sender: NSMenuItem) {
        guard let id = sender.representedObject as? String else { return }
        var components = URLComponents()
        components.scheme = Bundles.urlScheme
        components.host = "app"
        components.queryItems = [URLQueryItem(name: "id", value: id)]
        components.string.map(Self.open)
    }

    @objc private func hide() { Preferences().showsMenuBarItem = false }

    /// Opens an address in the app this one is part of.
    private static func open(_ address: String) {
        guard let url = URL(string: address) else { return }
        // Tare.app/Contents/Library/LoginItems/Tare Menu Bar.app
        let app = (0..<4).reduce(Bundle.main.bundleURL) { url, _ in url.deletingLastPathComponent() }
        NSWorkspace.shared.open([url], withApplicationAt: app, configuration: NSWorkspace.OpenConfiguration())
    }
}
