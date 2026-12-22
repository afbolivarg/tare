// SPDX-License-Identifier: MIT

import AppKit
import TareCore
import TareUI

/// The window: pages on the left, the current page in the middle and the
/// inspector on the right.
final class MainWindowController: NSWindowController, NSWindowDelegate, NSToolbarDelegate {
    private let heartbeat = Heartbeat()
    private let split = NSSplitViewController()
    private let sidebar = SidebarViewController()
    private let page = PageViewController()
    private let inspector = InspectorViewController()
    private let search = NSSearchToolbarItem(itemIdentifier: .search)

    init() {
        let window = NSWindow(
            contentRect: NSRect(x: 0, y: 0, width: 1060, height: 700),
            styleMask: [.titled, .closable, .miniaturizable, .resizable, .fullSizeContentView],
            backing: .buffered, defer: true)
        super.init(window: window)

        let sidebarItem = NSSplitViewItem(sidebarWithViewController: sidebar)
        sidebarItem.minimumThickness = 190
        sidebarItem.maximumThickness = 280
        let pageItem = NSSplitViewItem(viewController: page)
        pageItem.minimumThickness = 460
        let inspectorItem = NSSplitViewItem(inspectorWithViewController: inspector)
        inspectorItem.minimumThickness = 240
        inspectorItem.maximumThickness = 360
        inspectorItem.isCollapsed = true
        split.splitViewItems = [sidebarItem, pageItem, inspectorItem]
        split.splitView.autosaveName = "Main"

        let toolbar = NSToolbar(identifier: "Main")
        toolbar.delegate = self
        toolbar.displayMode = .iconOnly
        search.searchField.target = self
        search.searchField.action = #selector(changeSearch)
        search.searchField.sendsSearchStringImmediately = true
        search.searchField.placeholderString = "Search"

        window.contentViewController = split
        window.toolbar = toolbar
        window.toolbarStyle = .unified
        window.contentMinSize = NSSize(width: 720, height: 480)
        window.setContentSize(NSSize(width: 1060, height: 700))
        // The frame is saved on quitting. Saving more would write to disk for no gain.
        window.isRestorable = false
        window.delegate = self
        restoreFrame()
        NotificationCenter.default.addObserver(
            self, selector: #selector(saveFrame), name: NSApplication.willTerminateNotification, object: nil)

        sidebar.onSelect = { [weak self] in self?.show($0) }
        page.onSelectPage = { [weak self] in self?.show($0) }
        page.onSelectionChange = { [weak self] in self?.inspector.show($0) }
        heartbeat.onSample = { [weak self] in self?.show($0) }
        DistributedNotificationCenter.default().addObserver(
            self, selector: #selector(updateHeartbeat), name: Preferences.didChange, object: nil)
        show(.overview)
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError("Tare builds its views in code") }

    func show(_ newPage: Page) {
        _ = sidebar.view
        sidebar.select(newPage)
        guard newPage != page.page || heartbeat.demand.isEmpty else { return }
        page.show(newPage)
        window?.title = newPage.title
        heartbeat.demand = page.demand
        updateHeartbeat()
        heartbeat.sampleNow()
    }

    func reveal(appWithID id: String) {
        show(.overview)
        split.splitViewItems[2].isCollapsed = false
        page.reveal(appWithID: id)
    }

    @objc func focusSearch(_ sender: Any?) {
        search.beginSearchInteraction()
    }

    // AppKit's own way of saving a frame brings the window back on the main
    // display, whichever one it was on.
    private func restoreFrame() {
        let frame = NSRectFromString(UserDefaults.standard.string(forKey: Self.frameKey) ?? "")
        if NSScreen.screens.contains(where: { $0.visibleFrame.contains(frame) }), !frame.isEmpty {
            window?.setFrame(frame, display: false)
        } else {
            window?.center()
        }
    }

    @objc private func saveFrame() {
        guard let window, !window.styleMask.contains(.fullScreen) else { return }
        UserDefaults.standard.set(NSStringFromRect(window.frame), forKey: Self.frameKey)
    }

    private static let frameKey = "WindowFrame"

    private func show(_ snapshot: Snapshot) {
        sidebar.show(snapshot)
        page.show(snapshot)
        if !split.splitViewItems[2].isCollapsed { inspector.update() }
    }

    /// Nobody looks at a window that is covered or minimized, so nothing is
    /// measured for it.
    @objc private func updateHeartbeat() {
        let isVisible = window?.occlusionState.contains(.visible) ?? false
        heartbeat.interval = isVisible ? Preferences().interval : 0
    }

    // MARK: Delegates

    func windowDidChangeOcclusionState(_ notification: Notification) { updateHeartbeat() }

    // The clear button sends this too, which a text delegate does not hear of.
    @objc private func changeSearch() {
        page.setQuery(search.searchField.stringValue)
    }

    func toolbarDefaultItemIdentifiers(_ toolbar: NSToolbar) -> [NSToolbarItem.Identifier] {
        [
            .toggleSidebar, .sidebarTrackingSeparator, .quit, .flexibleSpace, .search, .inspectorTrackingSeparator, .flexibleSpace,
            .toggleInspector,
        ]
    }

    func toolbarAllowedItemIdentifiers(_ toolbar: NSToolbar) -> [NSToolbarItem.Identifier] {
        toolbarDefaultItemIdentifiers(toolbar)
    }

    func toolbar(
        _ toolbar: NSToolbar, itemForItemIdentifier identifier: NSToolbarItem.Identifier,
        willBeInsertedIntoToolbar flag: Bool
    ) -> NSToolbarItem? {
        switch identifier {
        case .search:
            return search
        case .quit:
            let item = ValidatingToolbarItem(itemIdentifier: identifier)
            item.label = "Quit Process"
            item.toolTip = "Quit the selected app or process"
            item.image = NSImage(systemSymbolName: "xmark.octagon", accessibilityDescription: item.label)
            item.isBordered = true
            item.target = page
            item.action = #selector(PageViewController.quitSelection(_:))
            item.isValid = { [weak page] in page?.selection?.canQuit == true }
            return item
        default:
            return nil
        }
    }
}

/// A toolbar item that knows when it applies.
private final class ValidatingToolbarItem: NSToolbarItem {
    var isValid: (() -> Bool)?

    override func validate() { isEnabled = isValid?() ?? true }
}

extension NSToolbarItem.Identifier {
    fileprivate static let quit = NSToolbarItem.Identifier("quit")
    fileprivate static let search = NSToolbarItem.Identifier("search")
}
