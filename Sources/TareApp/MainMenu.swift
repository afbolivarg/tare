// SPDX-License-Identifier: MIT

import AppKit

/// The menu bar. Standard items keep their standard names and shortcuts.
enum MainMenu {
    static func make() -> NSMenu {
        let menu = NSMenu()
        for submenu in [app, file, edit, view, window, help] {
            let item = NSMenuItem()
            item.submenu = submenu
            menu.addItem(item)
        }
        return menu
    }

    private static var app: NSMenu {
        let menu = NSMenu(title: "Tare")
        menu.addItem(withTitle: "About Tare", action: #selector(NSApplication.orderFrontStandardAboutPanel(_:)), keyEquivalent: "")
        menu.addItem(.separator())
        menu.addItem(withTitle: "Settings…", action: #selector(AppDelegate.showSettings(_:)), keyEquivalent: ",")
        menu.addItem(.separator())
        let services = NSMenuItem(title: "Services", action: nil, keyEquivalent: "")
        services.submenu = NSMenu(title: "Services")
        NSApp.servicesMenu = services.submenu
        menu.addItem(services)
        menu.addItem(.separator())
        menu.addItem(withTitle: "Hide Tare", action: #selector(NSApplication.hide(_:)), keyEquivalent: "h")
        menu.addItem(withTitle: "Hide Others", action: #selector(NSApplication.hideOtherApplications(_:)), keyEquivalent: "h")
            .keyEquivalentModifierMask = [.command, .option]
        menu.addItem(withTitle: "Show All", action: #selector(NSApplication.unhideAllApplications(_:)), keyEquivalent: "")
        menu.addItem(.separator())
        menu.addItem(withTitle: "Quit Tare", action: #selector(NSApplication.terminate(_:)), keyEquivalent: "q")
        return menu
    }

    private static var file: NSMenu {
        let menu = NSMenu(title: "File")
        menu.addItem(withTitle: "Quit Process…", action: #selector(PageViewController.quitSelection(_:)), keyEquivalent: "\u{8}")
        menu.addItem(withTitle: "Show in Finder", action: #selector(PageViewController.showSelectionInFinder(_:)), keyEquivalent: "r")
        menu.addItem(.separator())
        menu.addItem(withTitle: "Close", action: #selector(NSWindow.performClose(_:)), keyEquivalent: "w")
        return menu
    }

    private static var edit: NSMenu {
        let menu = NSMenu(title: "Edit")
        menu.addItem(withTitle: "Undo", action: Selector(("undo:")), keyEquivalent: "z")
        menu.addItem(withTitle: "Redo", action: Selector(("redo:")), keyEquivalent: "Z")
        menu.addItem(.separator())
        menu.addItem(withTitle: "Cut", action: #selector(NSText.cut(_:)), keyEquivalent: "x")
        menu.addItem(withTitle: "Copy", action: #selector(NSText.copy(_:)), keyEquivalent: "c")
        menu.addItem(withTitle: "Paste", action: #selector(NSText.paste(_:)), keyEquivalent: "v")
        menu.addItem(withTitle: "Select All", action: #selector(NSText.selectAll(_:)), keyEquivalent: "a")
        menu.addItem(.separator())
        menu.addItem(withTitle: "Find…", action: #selector(MainWindowController.focusSearch(_:)), keyEquivalent: "f")
        return menu
    }

    private static var view: NSMenu {
        let menu = NSMenu(title: "View")
        for (index, page) in Page.allCases.enumerated() {
            let item = menu.addItem(withTitle: page.title, action: #selector(AppDelegate.showPage(_:)), keyEquivalent: String(index + 1))
            item.tag = index
        }
        menu.addItem(.separator())
        menu.addItem(withTitle: "Group by App", action: #selector(PageViewController.toggleGrouping(_:)), keyEquivalent: "g")
        menu.addItem(.separator())
        menu.addItem(withTitle: "Toggle Sidebar", action: #selector(NSSplitViewController.toggleSidebar(_:)), keyEquivalent: "s")
            .keyEquivalentModifierMask = [.command, .control]
        menu.addItem(withTitle: "Toggle Inspector", action: #selector(NSSplitViewController.toggleInspector(_:)), keyEquivalent: "i")
        menu.addItem(withTitle: "Enter Full Screen", action: #selector(NSWindow.toggleFullScreen(_:)), keyEquivalent: "f")
            .keyEquivalentModifierMask = [.command, .control]
        return menu
    }

    private static var window: NSMenu {
        let menu = NSMenu(title: "Window")
        menu.addItem(withTitle: "Minimize", action: #selector(NSWindow.performMiniaturize(_:)), keyEquivalent: "m")
        menu.addItem(withTitle: "Zoom", action: #selector(NSWindow.performZoom(_:)), keyEquivalent: "")
        menu.addItem(.separator())
        menu.addItem(withTitle: "Bring All to Front", action: #selector(NSApplication.arrangeInFront(_:)), keyEquivalent: "")
        NSApp.windowsMenu = menu
        return menu
    }

    private static var help: NSMenu {
        let menu = NSMenu(title: "Help")
        menu.addItem(withTitle: "Tare on GitHub", action: #selector(AppDelegate.showProjectPage(_:)), keyEquivalent: "?")
        NSApp.helpMenu = menu
        return menu
    }
}
