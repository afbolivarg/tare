// SPDX-License-Identifier: MIT

import AppKit
import TareCore

/// Asks before anything quits.
enum QuitAlert {
    static func ask(about row: ProcessRow, in window: NSWindow) {
        let alert = NSAlert()
        alert.messageText = "Do you want to quit “\(row.name)”?"
        let count = row.processes.count
        alert.informativeText =
            count > 1
            ? "Its \(count) processes will close. You may lose unsaved changes."
            : "You may lose unsaved changes."
        alert.addButton(withTitle: "Quit")
        alert.addButton(withTitle: "Cancel")
        alert.addButton(withTitle: "Force Quit").hasDestructiveAction = true
        alert.beginSheetModal(for: window) { response in
            switch response {
            case .alertFirstButtonReturn: quit(row, forced: false)
            case .alertThirdButtonReturn: quit(row, forced: true)
            default: break
            }
        }
    }

    private static func quit(_ row: ProcessRow, forced: Bool) {
        // An app gets the chance to save. Its helpers follow it.
        if row.process == nil, !forced, let main = row.mainProcess, main.isRunning,
            let app = NSRunningApplication(processIdentifier: main.pid), app.terminate()
        {
            return
        }
        for process in row.processes where process.isMine && process.isRunning {
            kill(process.pid, forced ? SIGKILL : SIGTERM)
        }
    }
}
