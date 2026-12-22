// SPDX-License-Identifier: MIT

import AppKit

let delegate = AgentDelegate()
let application = NSApplication.shared
application.delegate = delegate
application.setActivationPolicy(.accessory)
application.run()
