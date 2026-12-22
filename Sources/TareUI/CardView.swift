// SPDX-License-Identifier: MIT

import AppKit

/// A quiet rounded background.
open class CardView: NSView {
    public init() {
        super.init(frame: .zero)
        wantsLayer = true
        layer?.cornerRadius = 10
        layer?.cornerCurve = .continuous
        layer?.masksToBounds = true
    }

    @available(*, unavailable)
    public required init?(coder: NSCoder) { fatalError("Tare builds its views in code") }

    override open var wantsUpdateLayer: Bool { true }

    override open func updateLayer() {
        layer?.backgroundColor = NSColor.quaternarySystemFill.cgColor
    }
}

extension NSTextField {
    /// Changes the text only when it differs, because even the same text costs
    /// a layout and a redraw.
    public func setText(_ text: String) {
        if stringValue != text { stringValue = text }
    }
}
