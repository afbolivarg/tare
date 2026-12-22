// SPDX-License-Identifier: MIT

import AppKit
import TareCore

/// The list of pages, each with its current reading, and what Tare itself uses.
final class SidebarViewController: NSViewController, NSTableViewDataSource, NSTableViewDelegate {
    var onSelect: ((Page) -> Void)?

    private let table = NSTableView()
    private let weight = NSTextField(labelWithString: "")

    override func loadView() {
        table.addTableColumn(NSTableColumn(identifier: .init("page")))
        table.headerView = nil
        table.style = .sourceList
        table.rowSizeStyle = .default
        table.allowsEmptySelection = false
        table.dataSource = self
        table.delegate = self
        table.setAccessibilityLabel("Pages")

        let scroll = NSScrollView()
        scroll.documentView = table
        scroll.drawsBackground = false
        scroll.hasVerticalScroller = true

        weight.font = .monospacedDigitSystemFont(ofSize: NSFont.smallSystemFontSize, weight: .regular)
        weight.textColor = .secondaryLabelColor
        weight.lineBreakMode = .byTruncatingTail
        weight.setContentCompressionResistancePriority(.defaultLow, for: .horizontal)
        weight.toolTip = "Memory and CPU used by Tare itself, menu bar included"
        let scale = NSImageView(
            image: NSImage(systemSymbolName: "scalemass", accessibilityDescription: nil) ?? NSImage())
        scale.contentTintColor = .secondaryLabelColor
        scale.symbolConfiguration = .init(textStyle: .subheadline)
        let footer = NSStackView(views: [scale, weight])
        footer.spacing = 5

        view = NSView()
        for subview in [scroll, footer] {
            subview.translatesAutoresizingMaskIntoConstraints = false
            view.addSubview(subview)
        }
        NSLayoutConstraint.activate([
            scroll.topAnchor.constraint(equalTo: view.topAnchor),
            scroll.leadingAnchor.constraint(equalTo: view.leadingAnchor),
            scroll.trailingAnchor.constraint(equalTo: view.trailingAnchor),
            scroll.bottomAnchor.constraint(equalTo: footer.topAnchor, constant: -8),
            footer.leadingAnchor.constraint(equalTo: view.leadingAnchor, constant: 18),
            footer.trailingAnchor.constraint(lessThanOrEqualTo: view.trailingAnchor, constant: -12),
            footer.bottomAnchor.constraint(equalTo: view.bottomAnchor, constant: -14),
        ])
    }

    func select(_ page: Page) {
        guard let row = Page.allCases.firstIndex(of: page), table.selectedRow != row else { return }
        table.selectRowIndexes([row], byExtendingSelection: false)
    }

    func show(_ snapshot: Snapshot) {
        for (row, page) in Page.allCases.enumerated() {
            let cell = table.view(atColumn: 0, row: row, makeIfNecessary: false) as? PageCellView
            cell?.show(PageSummary.value(of: page, in: snapshot))
        }
        if let app = snapshot.apps.first(where: { $0.processes.contains { $0.identity.pid == getpid() } }) {
            weight.setText("Tare: \(Format.memory(app.usage.memory)), \(Format.percent(app.usage.cpu))")
        }
    }

    func numberOfRows(in tableView: NSTableView) -> Int { Page.allCases.count }

    func tableView(_ tableView: NSTableView, viewFor column: NSTableColumn?, row: Int) -> NSView? {
        PageCellView(page: Page.allCases[row])
    }

    func tableViewSelectionDidChange(_ notification: Notification) {
        guard Page.allCases.indices.contains(table.selectedRow) else { return }
        onSelect?(Page.allCases[table.selectedRow])
    }
}

private final class PageCellView: NSTableCellView {
    private let value = NSTextField(labelWithString: "")

    init(page: Page) {
        super.init(frame: .zero)
        let icon = NSImageView(
            image: NSImage(systemSymbolName: page.symbol, accessibilityDescription: nil) ?? NSImage())
        let title = NSTextField(labelWithString: page.title)
        title.lineBreakMode = .byTruncatingTail
        title.setContentCompressionResistancePriority(.defaultLow, for: .horizontal)
        value.font = .monospacedDigitSystemFont(ofSize: NSFont.smallSystemFontSize, weight: .regular)
        value.textColor = .secondaryLabelColor
        value.alignment = .right
        for view in [icon, title, value] {
            view.translatesAutoresizingMaskIntoConstraints = false
            addSubview(view)
        }
        NSLayoutConstraint.activate([
            icon.leadingAnchor.constraint(equalTo: leadingAnchor),
            icon.widthAnchor.constraint(equalToConstant: 20),
            icon.centerYAnchor.constraint(equalTo: centerYAnchor),
            title.leadingAnchor.constraint(equalTo: icon.trailingAnchor, constant: 6),
            title.centerYAnchor.constraint(equalTo: centerYAnchor),
            value.leadingAnchor.constraint(greaterThanOrEqualTo: title.trailingAnchor, constant: 4),
            value.trailingAnchor.constraint(equalTo: trailingAnchor, constant: -2),
            value.centerYAnchor.constraint(equalTo: centerYAnchor),
        ])
        imageView = icon
        textField = title
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError("Tare builds its views in code") }

    func show(_ text: String) { value.setText(text) }
}
