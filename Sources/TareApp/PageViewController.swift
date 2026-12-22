// SPDX-License-Identifier: MIT

import AppKit
import TareCore
import TareUI

/// The middle of the window: what the chosen page says, above the list of what
/// is behind it. One controller serves every page.
final class PageViewController: NSViewController, NSMenuItemValidation {
    var onSelectPage: ((Page) -> Void)?
    var onSelectionChange: ((ProcessRow?) -> Void)? {
        didSet { list.onSelectionChange = onSelectionChange }
    }

    private(set) var page = Page.overview

    private let summary = SummaryView()
    private let overview = OverviewView()
    private let list: ProcessListController
    private let ports: PortListController
    private var history = RecentHistory()
    private var snapshot: Snapshot?
    private var range: HistoryFile.Range?
    private var storage: StorageReading?
    private var storageDate = Date.distantPast

    init() {
        let icons = IconCache()
        list = ProcessListController(icons: icons)
        ports = PortListController(icons: icons)
        super.init(nibName: nil, bundle: nil)
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError("Tare builds its views in code") }

    override func loadView() {
        addChild(list)
        addChild(ports)
        let separator = NSBox()
        separator.boxType = .separator
        let stack = NSStackView(views: [overview, summary, separator, list.view, ports.view])
        stack.orientation = .vertical
        stack.alignment = .leading
        stack.spacing = 0
        stack.detachesHiddenViews = true
        stack.translatesAutoresizingMaskIntoConstraints = false

        view = ContentBackgroundView()
        view.addSubview(stack)
        NSLayoutConstraint.activate(
            [
                stack.topAnchor.constraint(equalTo: view.safeAreaLayoutGuide.topAnchor),
                stack.leadingAnchor.constraint(equalTo: view.safeAreaLayoutGuide.leadingAnchor),
                stack.trailingAnchor.constraint(equalTo: view.safeAreaLayoutGuide.trailingAnchor),
                stack.bottomAnchor.constraint(equalTo: view.bottomAnchor),
            ])
        for child in stack.views {
            child.widthAnchor.constraint(equalTo: stack.widthAnchor).isActive = true
        }
        for header in [summary, overview] {
            header.setContentHuggingPriority(.required, for: .vertical)
        }

        overview.onSelect = { [weak self] in self?.onSelectPage?($0) }
        summary.onRangeChange = { [weak self] range in
            self?.range = range
            self?.updateChart()
        }
        show(page)
    }

    /// What the next samples have to include for this page.
    var demand: Demand { page.demand.union([.processes, .transfers, .gpu, .power, .sensors]) }

    func show(_ page: Page) {
        self.page = page
        guard isViewLoaded else { return }
        overview.isHidden = page != .overview
        summary.isHidden = page == .overview || page == .ports
        list.view.isHidden = page == .ports
        ports.view.isHidden = page != .ports
        range = nil
        summary.setHasHistory(!page.lines.isEmpty && page.lines[0].metric.isSaved)
        if page != .ports { list.setColumns(page.columns) }
        update()
        updateChart()
    }

    func show(_ snapshot: Snapshot) {
        self.snapshot = snapshot
        history.append(snapshot)
        update()
        if range == nil { updateChart() }
    }

    func setQuery(_ query: String) {
        list.setQuery(query)
        ports.setQuery(query)
    }

    func reveal(appWithID id: String) { list.reveal(appWithID: id) }

    private func update() {
        guard let snapshot else { return }
        updateStorageIfNeeded()
        switch page {
        case .ports:
            ports.show(snapshot.apps)
        case .overview:
            overview.show(snapshot, history: history)
            list.show(snapshot.apps)
        default:
            summary.show(PageSummary(page, snapshot, storage: storage))
            list.show(snapshot.apps)
        }
    }

    private func updateStorageIfNeeded() {
        guard page == .disk, storageDate.timeIntervalSinceNow < -60 else { return }
        storageDate = .now
        Task { storage = await Task.detached(priority: .utility) { StorageReading.current() }.value }
    }

    private func updateChart() {
        guard !summary.isHidden else { return }
        let page = page
        let file = range.flatMap { _ in HistoryFile(writable: false) }
        let blank = [Float](repeating: .nan, count: 2)
        let series = page.lines.map { line in
            let values = range.map { file?.series(line.metric, over: $0) ?? blank } ?? history.series(line.metric)
            return ChartView.Series(name: line.name, color: line.color, values: values)
        }
        let duration = range?.duration ?? Double(RecentHistory.capacity) * Preferences().interval
        summary.chart.readout = .init(duration: duration, format: page.format)
        summary.chart.show(series, scale: page.scale)
        let isEmpty = series.allSatisfy { $0.values.allSatisfy(\.isNaN) }
        summary.note = range != nil && isEmpty ? Self.reasonForNoHistory : ""
        summary.chart.setAccessibilityLabel("\(page.title) over time")
    }

    private static var reasonForNoHistory: String {
        let preferences = Preferences()
        return preferences.showsMenuBarItem && preferences.recordsHistory
            ? "Nothing recorded yet" : "The menu bar item records history. You can turn it on in Settings."
    }

    // MARK: Actions

    var selection: ProcessRow? { page == .ports ? ports.selection : list.selection }

    @objc func quitSelection(_ sender: Any?) {
        guard let row = selection, row.canQuit, let window = view.window else { return }
        QuitAlert.ask(about: row, in: window)
    }

    @objc func showSelectionInFinder(_ sender: Any?) {
        guard let row = selection, let path = row.process?.path ?? row.mainProcess.map({ _ in row.owner.id }) else { return }
        NSWorkspace.shared.activateFileViewerSelecting([URL(filePath: path)])
    }

    @objc func toggleGrouping(_ sender: Any?) {
        list.groupsByApp.toggle()
    }

    func validateMenuItem(_ item: NSMenuItem) -> Bool {
        switch item.action {
        case #selector(quitSelection):
            return selection?.canQuit == true
        case #selector(showSelectionInFinder):
            return selection.map { $0.process?.path != nil || $0.owner.kind != .system } ?? false
        case #selector(toggleGrouping):
            item.state = list.groupsByApp ? .on : .off
            return page != .ports
        default:
            return true
        }
    }
}

/// The color behind lists and documents, as in Finder and Mail.
private final class ContentBackgroundView: NSView {
    override var wantsUpdateLayer: Bool { true }

    override func updateLayer() {
        layer?.backgroundColor = NSColor.controlBackgroundColor.cgColor
    }
}
