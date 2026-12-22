// SPDX-License-Identifier: MIT

import AppKit

/// A reading with a small chart below it. Pressing it leads to the details.
public final class TileView: CardView {
    public var onPress: (() -> Void)?

    private let value = NSTextField(labelWithString: "")
    private let caption = NSTextField(labelWithString: "")
    private let chart = ChartView()

    public init(title text: String, color: NSColor) {
        super.init()
        let title = NSTextField(labelWithString: text)
        title.font = .preferredFont(forTextStyle: .headline)
        title.textColor = color
        value.font = .monospacedDigitSystemFont(ofSize: 20, weight: .semibold)
        caption.font = .preferredFont(forTextStyle: .subheadline)
        caption.textColor = .secondaryLabelColor
        caption.lineBreakMode = .byTruncatingTail
        caption.setContentCompressionResistancePriority(.defaultLow, for: .horizontal)
        chart.showsGrid = false

        let reading = NSStackView(views: [value, caption])
        reading.alignment = .firstBaseline
        reading.spacing = 5
        for view in [title, reading, chart] {
            view.translatesAutoresizingMaskIntoConstraints = false
            addSubview(view)
        }
        NSLayoutConstraint.activate([
            title.topAnchor.constraint(equalTo: topAnchor, constant: 10),
            title.leadingAnchor.constraint(equalTo: leadingAnchor, constant: 12),
            reading.topAnchor.constraint(equalTo: title.bottomAnchor, constant: 2),
            reading.leadingAnchor.constraint(equalTo: title.leadingAnchor),
            reading.trailingAnchor.constraint(lessThanOrEqualTo: trailingAnchor, constant: -12),
            chart.topAnchor.constraint(equalTo: reading.bottomAnchor, constant: 6),
            chart.leadingAnchor.constraint(equalTo: leadingAnchor),
            chart.trailingAnchor.constraint(equalTo: trailingAnchor),
            chart.bottomAnchor.constraint(equalTo: bottomAnchor),
            chart.heightAnchor.constraint(equalToConstant: 38),
        ])
        chart.setAccessibilityElement(false)
        setAccessibilityElement(true)
        setAccessibilityRole(.button)
        setAccessibilityLabel(text)
    }

    // Half a caption says less than none.
    override public func layout() {
        let width = value.intrinsicContentSize.width + 5 + caption.intrinsicContentSize.width
        caption.isHidden = width > bounds.width - 24
        super.layout()
    }

    public func show(value text: String, caption detail: String, series: [ChartView.Series], scale: ChartView.Scale) {
        value.setText(text)
        caption.setText(detail)
        needsLayout = true
        setAccessibilityValue(detail.isEmpty ? text : "\(text) \(detail)")
        chart.show(series, scale: scale)
    }

    // A press belongs to the tile, not to the labels on it.
    override public func hitTest(_ point: NSPoint) -> NSView? {
        super.hitTest(point) == nil ? nil : self
    }

    override public func mouseDown(with event: NSEvent) {}

    override public func mouseUp(with event: NSEvent) {
        if bounds.contains(convert(event.locationInWindow, from: nil)) { onPress?() }
    }

    override public func accessibilityPerformPress() -> Bool {
        onPress?()
        return true
    }
}
