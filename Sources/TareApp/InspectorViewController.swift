// SPDX-License-Identifier: MIT

import AppKit
import TareCore

/// Everything about the selected app or process.
final class InspectorViewController: NSViewController {
    private let icon = NSImageView()
    private let name = NSTextField(wrappingLabelWithString: "")
    private let subtitle = NSTextField(labelWithString: "")
    private let sections = NSStackView()
    private let placeholder = NSTextField(labelWithString: "No Selection")
    private let content = NSStackView()

    private var row: ProcessRow?
    private var details: ProcessDetails?
    private var usageFields: [UsageColumn: NSTextField] = [:]
    private var loading: Task<Void, Never>?

    override func loadView() {
        icon.imageScaling = .scaleProportionallyUpOrDown
        icon.contentTintColor = .secondaryLabelColor
        name.font = .preferredFont(forTextStyle: .title3, options: [:]).withWeight(.semibold)
        name.alignment = .center
        subtitle.textColor = .secondaryLabelColor
        subtitle.font = .preferredFont(forTextStyle: .subheadline)
        placeholder.textColor = .tertiaryLabelColor
        placeholder.font = .preferredFont(forTextStyle: .title3)
        sections.orientation = .vertical
        sections.alignment = .leading
        sections.spacing = 18

        content.setViews([icon, name, subtitle, sections], in: .top)
        content.orientation = .vertical
        content.spacing = 4
        content.setCustomSpacing(8, after: icon)
        content.setCustomSpacing(18, after: subtitle)
        content.edgeInsets = NSEdgeInsets(top: 12, left: 16, bottom: 20, right: 16)
        content.isHidden = true

        let document = FlippedView()
        let scroll = NSScrollView()
        scroll.documentView = document
        scroll.drawsBackground = false
        scroll.hasVerticalScroller = true
        view = NSView()
        view.addSubview(scroll)
        view.addSubview(placeholder)
        document.addSubview(content)
        for view in [scroll, document, content, placeholder] { view.translatesAutoresizingMaskIntoConstraints = false }
        NSLayoutConstraint.activate([
            scroll.topAnchor.constraint(equalTo: view.topAnchor),
            scroll.bottomAnchor.constraint(equalTo: view.bottomAnchor),
            scroll.leadingAnchor.constraint(equalTo: view.leadingAnchor),
            scroll.trailingAnchor.constraint(equalTo: view.trailingAnchor),
            document.topAnchor.constraint(equalTo: scroll.contentView.topAnchor),
            document.leadingAnchor.constraint(equalTo: scroll.contentView.leadingAnchor),
            document.widthAnchor.constraint(equalTo: scroll.contentView.widthAnchor),
            content.topAnchor.constraint(equalTo: document.topAnchor),
            content.bottomAnchor.constraint(equalTo: document.bottomAnchor),
            content.leadingAnchor.constraint(equalTo: document.leadingAnchor),
            content.trailingAnchor.constraint(equalTo: document.trailingAnchor),
            icon.widthAnchor.constraint(equalToConstant: 56),
            icon.heightAnchor.constraint(equalToConstant: 56),
            sections.widthAnchor.constraint(equalTo: content.widthAnchor, constant: -32),
            placeholder.centerXAnchor.constraint(equalTo: view.centerXAnchor),
            placeholder.centerYAnchor.constraint(equalTo: view.centerYAnchor),
        ])
    }

    func show(_ row: ProcessRow?) {
        guard row !== self.row else { return }
        self.row = row
        details = nil
        loading?.cancel()
        content.isHidden = row == nil
        placeholder.isHidden = row != nil
        guard let row else { return }

        icon.image = Self.image(for: row)
        name.stringValue = row.name
        let count = row.processes.count
        subtitle.stringValue =
            row.process.map { "Process \($0.pid)" } ?? (count == 1 ? "1 process" : "\(count) processes")
        rebuild()

        guard let process = row.mainProcess, row.owner.kind != .system || row.process != nil else { return }
        loading = Task { [weak self] in
            let details = await Task.detached(priority: .userInitiated) { ProcessDetails(of: process) }.value
            guard !Task.isCancelled, let self else { return }
            self.details = details
            rebuild()
        }
    }

    /// Refreshes the numbers of the row that is already shown.
    func update() {
        guard let row else { return }
        for (column, field) in usageFields { field.setText(column.text(for: row.usage)) }
    }

    private func rebuild() {
        guard let row else { return }
        sections.views.forEach { $0.removeFromSuperview() }
        usageFields = [:]

        let columns: [UsageColumn] = [.cpu, .memory, .power, .diskRead, .diskWritten]
        var usage: [(String, String)] = columns.map { ($0.title, $0.text(for: row.usage)) }
        if row.process != nil || row.processes.count == 1, let details {
            add(details.peakMemory.map(Format.memory), as: "Peak Memory", to: &usage)
            add(details.cpuTime.map(Self.describe), as: "CPU Time", to: &usage)
            add(details.threads.map(String.init), as: "Threads", to: &usage)
            add(details.openFiles.map(String.init), as: "Open Files", to: &usage)
        }
        let fields = addSection("Usage", usage)
        for (column, field) in zip(columns, fields) { usageFields[column] = field }

        guard let process = row.mainProcess, row.owner.kind != .system || row.process != nil else { return }
        var identity: [(String, String)] = []
        if row.process == nil { identity.append(("Process ID", String(process.pid))) }
        add(details?.parentName, as: "Parent", to: &identity)
        add(details?.userName, as: "User", to: &identity)
        identity.append(("Started", process.started.formatted(.dateTime.day().month().hour().minute())))
        let ports = details?.ports.map { String($0.port) }.joined(separator: ", ")
        add(ports, as: "Ports", to: &identity)
        addSection("Process", identity)

        guard let details else { return }
        if process.path != nil {
            var security: [(String, String)] = [("Signed By", details.signature?.signer ?? "Nobody")]
            if let signature = details.signature {
                add(signature.team, as: "Team", to: &security)
                security.append(("Hardened", signature.isHardened ? "Yes" : "No"))
                security.append(("Sandboxed", signature.isSandboxed ? "Yes" : "No"))
            }
            addSection("Security", security)
        }
        addText("Path", process.path)
        addText("Arguments", details.arguments.joined(separator: " "))
    }

    private func add(_ value: String?, as label: String, to rows: inout [(String, String)]) {
        if let value, !value.isEmpty { rows.append((label, value)) }
    }

    /// Adds labels and values in two columns, and returns the values.
    @discardableResult
    private func addSection(_ title: String, _ rows: [(String, String)]) -> [NSTextField] {
        let fields = rows.map { _, value in
            let field = NSTextField(labelWithString: value)
            field.font = .monospacedDigitSystemFont(ofSize: NSFont.systemFontSize, weight: .regular)
            field.alignment = .right
            field.isSelectable = true
            field.lineBreakMode = .byTruncatingTail
            field.setContentCompressionResistancePriority(.defaultLow, for: .horizontal)
            field.setContentHuggingPriority(.init(1), for: .horizontal)
            return field
        }
        let grid = NSGridView(
            views: zip(rows, fields).map { row, field in
                let label = NSTextField(labelWithString: row.0)
                label.textColor = .secondaryLabelColor
                return [label, field]
            })
        grid.rowSpacing = 6
        grid.column(at: 1).xPlacement = .fill
        addSection(title, grid)
        return fields
    }

    private func addText(_ title: String, _ text: String?) {
        guard let text, !text.isEmpty else { return }
        let field = NSTextField(wrappingLabelWithString: text)
        field.font = .monospacedSystemFont(ofSize: NSFont.smallSystemFontSize, weight: .regular)
        field.isSelectable = true
        field.maximumNumberOfLines = 12
        field.lineBreakMode = .byCharWrapping
        field.setContentCompressionResistancePriority(.defaultLow, for: .horizontal)
        addSection(title, field)
    }

    private func addSection(_ title: String, _ body: NSView) {
        let heading = NSTextField(labelWithString: title)
        heading.font = .preferredFont(forTextStyle: .headline)
        let section = NSStackView(views: [heading, body])
        section.orientation = .vertical
        section.alignment = .leading
        section.spacing = 8
        sections.addArrangedSubview(section)
        section.widthAnchor.constraint(equalTo: sections.widthAnchor).isActive = true
        body.widthAnchor.constraint(equalTo: section.widthAnchor).isActive = true
    }

    private static func image(for row: ProcessRow) -> NSImage? {
        switch row.owner.kind {
        case .app: NSWorkspace.shared.icon(forFile: row.owner.id)
        case .tool: NSImage(systemSymbolName: "terminal", accessibilityDescription: nil)
        case .system: NSImage(systemSymbolName: "apple.logo", accessibilityDescription: nil)
        }
    }

    private static func describe(_ duration: Duration) -> String {
        let seconds = duration.components.seconds
        return seconds < 60 ? "\(seconds)s" : Format.duration(minutes: Int(seconds / 60))
    }
}

/// Puts the top of a scrolling document at the top.
private final class FlippedView: NSView {
    override var isFlipped: Bool { true }
}

extension NSFont {
    fileprivate func withWeight(_ weight: NSFont.Weight) -> NSFont { .systemFont(ofSize: pointSize, weight: weight) }
}
