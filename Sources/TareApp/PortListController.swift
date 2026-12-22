// SPDX-License-Identifier: MIT

import AppKit
import TareCore
import TareUI

/// The ports that processes on this Mac listen on.
final class PortListController: NSViewController, NSTableViewDataSource, NSTableViewDelegate {
    private enum Column: String, CaseIterable {
        case port = "Port"
        case process = "Process"
        case app = "App"
        case access = "Open To"

        var width: CGFloat { self == .port || self == .access ? 110 : 200 }
    }

    /// Looking through every open file of every process is not free, and ports
    /// rarely change.
    private static let lifetime: TimeInterval = 5

    private let table = NSTableView()
    private let icons: IconCache
    private var ports: [PortReading] = []
    private var visible: [PortReading] = []
    private var query = ""
    private var updated = Date.distantPast
    private var isUpdating = false

    init(icons: IconCache) {
        self.icons = icons
        super.init(nibName: nil, bundle: nil)
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError("Tare builds its views in code") }

    override func loadView() {
        for kind in Column.allCases {
            let column = NSTableColumn(identifier: .init(kind.rawValue))
            column.title = kind.rawValue
            column.width = kind.width
            table.addTableColumn(column)
        }
        table.style = .inset
        table.rowHeight = 26
        table.backgroundColor = .clear
        table.dataSource = self
        table.delegate = self
        table.setAccessibilityLabel("Open ports")
        let menu = NSMenu()
        menu.addItem(withTitle: "Open in Browser", action: #selector(openInBrowser(_:)), keyEquivalent: "").target = self
        menu.addItem(.separator())
        menu.addItem(withTitle: "Quit…", action: #selector(PageViewController.quitSelection(_:)), keyEquivalent: "")
        menu.addItem(withTitle: "Show in Finder", action: #selector(PageViewController.showSelectionInFinder(_:)), keyEquivalent: "")
        table.menu = menu

        let scroll = NSScrollView()
        scroll.documentView = table
        scroll.hasVerticalScroller = true
        scroll.drawsBackground = false
        view = scroll
    }

    var selection: ProcessRow? {
        guard visible.indices.contains(table.selectedRow) else { return nil }
        return ProcessRow(process: visible[table.selectedRow].process)
    }

    func setQuery(_ query: String) {
        self.query = query.trimmingCharacters(in: .whitespaces)
        if isViewLoaded { reload() }
    }

    func show(_ apps: [AppReading]) {
        guard !isUpdating, updated.timeIntervalSinceNow < -Self.lifetime else { return }
        isUpdating = true
        Task {
            let ports = await Task.detached(priority: .utility) { PortReading.all(in: apps) }.value
            isUpdating = false
            updated = .now
            let isSame = ports.elementsEqual(self.ports) { $0.port == $1.port && $0.process === $1.process }
            guard !isSame else { return }
            self.ports = ports
            reload()
        }
    }

    private func reload() {
        let selected = visible.indices.contains(table.selectedRow) ? visible[table.selectedRow] : nil
        visible = query.isEmpty ? ports : ports.filter(matchesQuery)
        table.reloadData()
        if let selected,
            let row = visible.firstIndex(where: { $0.port == selected.port && $0.process === selected.process })
        {
            table.selectRowIndexes([row], byExtendingSelection: false)
        }
    }

    private func matchesQuery(_ reading: PortReading) -> Bool {
        String(reading.port.port).hasPrefix(query)
            || reading.process.name.localizedCaseInsensitiveContains(query)
            || reading.process.owner.name.localizedCaseInsensitiveContains(query)
    }

    @objc private func openInBrowser(_ sender: Any?) {
        guard visible.indices.contains(table.selectedRow),
            let url = URL(string: "http://localhost:\(visible[table.selectedRow].port.port)")
        else { return }
        NSWorkspace.shared.open(url)
    }

    func numberOfRows(in tableView: NSTableView) -> Int { visible.count }

    func tableView(_ tableView: NSTableView, viewFor column: NSTableColumn?, row: Int) -> NSView? {
        guard let column, let kind = Column(rawValue: column.identifier.rawValue) else { return nil }
        let cell =
            tableView.makeView(withIdentifier: column.identifier, owner: nil) as? TextCellView
            ?? TextCellView(identifier: column.identifier, hasIcon: kind == .app)
        let reading = visible[row]
        switch kind {
        case .port: cell.textField?.setText(String(reading.port.port))
        case .process: cell.textField?.setText(reading.process.name)
        case .access: cell.textField?.setText(reading.port.isLocal ? "This Mac" : "Network")
        case .app:
            cell.textField?.setText(reading.process.owner.name)
            cell.imageView?.image = icons.icon(for: reading.process.owner)
        }
        cell.textField?.textColor = kind == .access ? .secondaryLabelColor : .labelColor
        return cell
    }
}

/// A line of text with an optional icon.
private final class TextCellView: NSTableCellView {
    init(identifier: NSUserInterfaceItemIdentifier, hasIcon: Bool) {
        super.init(frame: .zero)
        self.identifier = identifier
        let text = NSTextField(labelWithString: "")
        text.font = .monospacedDigitSystemFont(ofSize: NSFont.systemFontSize, weight: .regular)
        text.lineBreakMode = .byTruncatingTail
        addSubview(text)
        textField = text
        if hasIcon {
            let icon = NSImageView()
            icon.contentTintColor = .secondaryLabelColor
            addSubview(icon)
            imageView = icon
        }
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError("Tare builds its views in code") }

    override func layout() {
        super.layout()
        let middle = bounds.midY
        let inset = imageView == nil ? 0 : IconCache.size + 6
        imageView?.frame = NSRect(x: 0, y: middle - 9, width: IconCache.size, height: IconCache.size)
        let height = textField?.intrinsicContentSize.height ?? 0
        textField?.frame = NSRect(x: inset, y: middle - height / 2, width: bounds.width - inset, height: height)
    }
}
