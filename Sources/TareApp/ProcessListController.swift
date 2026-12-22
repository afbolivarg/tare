// SPDX-License-Identifier: MIT

import AppKit
import TareCore
import TareUI

/// The list of apps and processes below every chart.
final class ProcessListController: NSViewController {
    var onSelectionChange: ((ProcessRow?) -> Void)?

    private let outline = ProcessOutlineView()
    private let icons: IconCache
    private var rows = ProcessRows()
    private var apps: [AppReading] = []
    /// The app to select as soon as it shows up.
    private var pendingSelection: String?
    private var openedBySearch: [ProcessRow] = []

    init(icons: IconCache) {
        self.icons = icons
        super.init(nibName: nil, bundle: nil)
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError("Tare builds its views in code") }

    override func loadView() {
        let nameColumn = NSTableColumn(identifier: .name)
        nameColumn.title = "Name"
        nameColumn.minWidth = 160
        nameColumn.sortDescriptorPrototype = NSSortDescriptor(key: NSUserInterfaceItemIdentifier.name.rawValue, ascending: true)
        outline.addTableColumn(nameColumn)
        outline.outlineTableColumn = nameColumn
        for kind in UsageColumn.allCases {
            let column = NSTableColumn(identifier: .init(kind.rawValue))
            column.title = kind.title
            column.headerCell.alignment = .right
            column.width = 88
            column.minWidth = 72
            column.maxWidth = 140
            column.sortDescriptorPrototype = NSSortDescriptor(key: kind.rawValue, ascending: false)
            outline.addTableColumn(column)
        }
        outline.style = .inset
        outline.rowHeight = 26
        outline.columnAutoresizingStyle = .firstColumnOnlyAutoresizingStyle
        outline.allowsColumnReordering = false
        outline.usesAlternatingRowBackgroundColors = false
        outline.autosaveExpandedItems = false
        outline.dataSource = self
        outline.delegate = self
        outline.setAccessibilityLabel("Apps and processes")

        let menu = NSMenu()
        menu.addItem(withTitle: "Quit…", action: #selector(PageViewController.quitSelection(_:)), keyEquivalent: "")
        menu.addItem(.separator())
        menu.addItem(withTitle: "Show in Finder", action: #selector(PageViewController.showSelectionInFinder(_:)), keyEquivalent: "")
        menu.addItem(withTitle: "Copy", action: #selector(ProcessOutlineView.copy(_:)), keyEquivalent: "")
        outline.menu = menu
        outline.textToCopy = { [weak self] in self?.selection.map(Self.description) }

        let scroll = NSScrollView()
        scroll.documentView = outline
        scroll.hasVerticalScroller = true
        scroll.drawsBackground = false
        outline.backgroundColor = .clear
        view = scroll
    }

    var selection: ProcessRow? { outline.item(atRow: outline.selectedRow) as? ProcessRow }

    var groupsByApp: Bool {
        get { rows.groupsByApp }
        set {
            rows.groupsByApp = newValue
            refresh()
        }
    }

    /// Shows the columns of a page and sorts by the first of them.
    func setColumns(_ columns: [UsageColumn]) {
        loadViewIfNeeded()
        for kind in UsageColumn.allCases {
            outline.tableColumn(withIdentifier: .init(kind.rawValue))?.isHidden = !columns.contains(kind)
        }
        for (index, kind) in columns.enumerated() {
            let current = outline.column(withIdentifier: .init(kind.rawValue))
            if current >= 0, current != index + 1 { outline.moveColumn(current, toColumn: index + 1) }
        }
        if let first = columns.first {
            outline.sortDescriptors = [NSSortDescriptor(key: first.rawValue, ascending: false)]
        }
        outline.sizeLastColumnToFit()
        outline.sizeToFit()
    }

    func setQuery(_ query: String) {
        rows.query = query.trimmingCharacters(in: .whitespaces)
        refresh()
        // Shows what was found, and tidies up after the search.
        openedBySearch.filter { !$0.isFoundByProcess }.forEach { outline.collapseItem($0) }
        openedBySearch = rows.visible.filter(\.isFoundByProcess)
        openedBySearch.forEach { outline.expandItem($0) }
    }

    func show(_ apps: [AppReading]) {
        self.apps = apps
        refresh()
        icons.keepOnly(apps.lazy.map(\.owner))
    }

    func reveal(appWithID id: String) {
        pendingSelection = id
        refresh()
    }

    private func refresh() {
        let selected = selection
        let before = rows.visible
        let expanded = before.filter(outline.isItemExpanded).map { ($0, $0.children) }
        let single = Set(before.lazy.filter(\.children.isEmpty).map(\.id))

        rows.update(with: apps)
        if let moves = ListChange.steps(from: before, to: rows.visible) {
            apply(moves, below: nil)
            for (row, children) in expanded where outline.isItemExpanded(row) {
                if let moves = ListChange.steps(from: children, to: row.children) {
                    apply(moves, below: row)
                } else {
                    outline.reloadItem(row, reloadChildren: true)
                }
            }
            // An app's triangle comes and goes with its second process.
            for row in rows.visible where single.contains(row.id) != row.children.isEmpty {
                outline.reloadItem(row, reloadChildren: true)
            }
            updateVisibleCells()
        } else {
            outline.reloadData()
        }
        if let id = pendingSelection, let row = rows.visible.first(where: { $0.owner.id == id }) {
            pendingSelection = nil
            select(row)
            outline.scrollRowToVisible(outline.selectedRow)
        } else if let selected, selection !== selected {
            select(selected)
        }
    }

    private func apply(_ steps: [ListChange], below parent: ProcessRow?) {
        guard !steps.isEmpty else { return }
        // Rows that glide around every other second would be a distraction, and
        // would keep the display busy.
        NSAnimationContext.beginGrouping()
        NSAnimationContext.current.duration = 0
        outline.beginUpdates()
        for step in steps {
            switch step {
            case .remove(let index):
                outline.removeItems(at: [index], inParent: parent)
            case .insert(let index):
                outline.insertItems(at: [index], inParent: parent)
            case .move(let from, let to):
                outline.moveItem(at: from, inParent: parent, to: to, inParent: parent)
            }
        }
        outline.endUpdates()
        NSAnimationContext.endGrouping()
    }

    private func select(_ row: ProcessRow) {
        let index = outline.row(forItem: row)
        if index >= 0 {
            outline.selectRowIndexes([index], byExtendingSelection: false)
        } else {
            onSelectionChange?(nil)
        }
    }

    private func updateVisibleCells() {
        let range = outline.rows(in: outline.visibleRect)
        for index in range.lowerBound..<range.upperBound {
            guard let row = outline.item(atRow: index) as? ProcessRow else { continue }
            for (position, column) in outline.tableColumns.enumerated() where !column.isHidden {
                let cell = outline.view(atColumn: position, row: index, makeIfNecessary: false)
                if let cell = cell as? UsageCellView, let kind = UsageColumn(rawValue: column.identifier.rawValue) {
                    cell.show(kind, of: row.usage)
                } else if let cell = cell as? NameCellView {
                    cell.show(row, icon: icons.icon(for: row.owner))
                }
            }
        }
    }

    private static func description(of row: ProcessRow) -> String {
        let columns = [UsageColumn.cpu, .memory, .power].map { $0.text(for: row.usage) }
        let pid = row.process.map { ["\($0.pid)"] } ?? []
        return ([row.name] + pid + columns).joined(separator: "\t")
    }
}

extension ProcessListController: NSOutlineViewDataSource, NSOutlineViewDelegate {
    func outlineView(_ outlineView: NSOutlineView, numberOfChildrenOfItem item: Any?) -> Int {
        (item as? ProcessRow)?.children.count ?? rows.visible.count
    }

    func outlineView(_ outlineView: NSOutlineView, child index: Int, ofItem item: Any?) -> Any {
        (item as? ProcessRow)?.children[index] ?? rows.visible[index]
    }

    func outlineView(_ outlineView: NSOutlineView, isItemExpandable item: Any) -> Bool {
        (item as? ProcessRow)?.children.isEmpty == false
    }

    func outlineView(_ outlineView: NSOutlineView, viewFor column: NSTableColumn?, item: Any) -> NSView? {
        guard let row = item as? ProcessRow, let column else { return nil }
        let reused = outlineView.makeView(withIdentifier: column.identifier, owner: nil)
        guard let kind = UsageColumn(rawValue: column.identifier.rawValue) else {
            let cell = reused as? NameCellView ?? NameCellView(identifier: column.identifier)
            cell.show(row, icon: icons.icon(for: row.owner))
            return cell
        }
        let cell = reused as? UsageCellView ?? UsageCellView(identifier: column.identifier)
        cell.show(kind, of: row.usage)
        return cell
    }

    func outlineView(_ outlineView: NSOutlineView, sortDescriptorsDidChange oldDescriptors: [NSSortDescriptor]) {
        guard let descriptor = outlineView.sortDescriptors.first, let key = descriptor.key else { return }
        rows.order = UsageColumn(rawValue: key).map { .usage($0) } ?? .name
        rows.isAscending = descriptor.ascending
        refresh()
    }

    func outlineViewSelectionDidChange(_ notification: Notification) {
        onSelectionChange?(selection)
    }

    func outlineView(_ outlineView: NSOutlineView, typeSelectStringFor column: NSTableColumn?, item: Any) -> String? {
        column?.identifier == .name ? (item as? ProcessRow)?.name : nil
    }
}

/// An outline view that can copy its selection, and that selects a row before
/// showing a menu for it.
private final class ProcessOutlineView: NSOutlineView {
    var textToCopy: (() -> String?)?

    @objc func copy(_ sender: Any?) {
        guard let text = textToCopy?() else { return }
        NSPasteboard.general.clearContents()
        NSPasteboard.general.setString(text, forType: .string)
    }

    override func menu(for event: NSEvent) -> NSMenu? {
        let row = row(at: convert(event.locationInWindow, from: nil))
        guard row >= 0 else { return nil }
        selectRowIndexes([row], byExtendingSelection: false)
        return super.menu(for: event)
    }
}

extension NSUserInterfaceItemIdentifier {
    fileprivate static let name = NSUserInterfaceItemIdentifier("name")
}

/// An icon, a name and, for an app, how many processes it has.
private final class NameCellView: NSTableCellView {
    private let icon = NSImageView()
    private let name = NSTextField(labelWithString: "")
    private let detail = NSTextField(labelWithString: "")

    init(identifier: NSUserInterfaceItemIdentifier) {
        super.init(frame: .zero)
        self.identifier = identifier
        icon.contentTintColor = .secondaryLabelColor
        icon.imageScaling = .scaleProportionallyDown
        name.lineBreakMode = .byTruncatingMiddle
        detail.font = .monospacedDigitSystemFont(ofSize: NSFont.smallSystemFontSize, weight: .regular)
        detail.textColor = .tertiaryLabelColor
        addSubview(icon)
        addSubview(name)
        addSubview(detail)
        imageView = icon
        textField = name
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError("Tare builds its views in code") }

    func show(_ row: ProcessRow, icon image: NSImage) {
        let count = row.process == nil ? row.processes.count : 1
        let text = row.process.map { String($0.pid) } ?? (count > 1 ? String(count) : "")
        guard icon.image !== image || name.stringValue != row.name || detail.stringValue != text else { return }
        icon.image = image
        name.setText(row.name)
        detail.setText(text)
        detail.setAccessibilityLabel(row.process == nil ? "\(count) processes" : "Process ID")
        needsLayout = true
    }

    // Frames are set by hand: a list of a hundred cells is where Auto Layout
    // would cost the most.
    override func layout() {
        super.layout()
        let middle = bounds.midY
        icon.frame = NSRect(x: 2, y: middle - 9, width: IconCache.size, height: IconCache.size)
        let nameSize = name.intrinsicContentSize
        var detailSize = detail.stringValue.isEmpty ? .zero : detail.intrinsicContentSize
        // The text sits 2 points inside its field on either side.
        if detailSize.width > 0 { detailSize.width = detailSize.width.rounded(.up) + 5 }
        let available = bounds.width - 28
        let nameWidth = min(nameSize.width.rounded(.up) + 5, max(available - detailSize.width - 1, 0))
        name.frame = NSRect(x: 28, y: middle - nameSize.height / 2, width: nameWidth, height: nameSize.height)
        detail.frame = NSRect(
            x: name.frame.maxX + 1, y: middle - detailSize.height / 2 - 0.5, width: detailSize.width,
            height: detailSize.height)
    }
}

/// A number, aligned to the right.
private final class UsageCellView: NSTableCellView {
    private let value = NSTextField(labelWithString: "")

    init(identifier: NSUserInterfaceItemIdentifier) {
        super.init(frame: .zero)
        self.identifier = identifier
        value.alignment = .right
        value.font = .monospacedDigitSystemFont(ofSize: NSFont.systemFontSize, weight: .regular)
        addSubview(value)
        textField = value
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError("Tare builds its views in code") }

    func show(_ column: UsageColumn, of usage: Usage) {
        let text = column.text(for: usage)
        guard value.stringValue != text else { return }
        value.stringValue = text
        // Zeros step back, so that the eye finds what is busy.
        value.textColor = column.value(of: usage) < 0.0005 ? .tertiaryLabelColor : .labelColor
    }

    override func layout() {
        super.layout()
        let height = value.intrinsicContentSize.height
        value.frame = NSRect(x: 0, y: bounds.midY - height / 2, width: bounds.width, height: height)
    }
}
