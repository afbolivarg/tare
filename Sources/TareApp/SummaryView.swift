// SPDX-License-Identifier: MIT

import AppKit
import TareCore
import TareUI

/// The upper part of a page: a headline, a chart, a bar and a row of facts.
final class SummaryView: NSView {
    /// How far back the chart goes. Nil is the last few minutes.
    var onRangeChange: ((HistoryFile.Range?) -> Void)?

    let chart = ChartView()

    /// Said in place of a chart that has nothing to show.
    var note = "" {
        didSet { noteField.setText(note) }
    }

    private let noteField = NSTextField(labelWithString: "")
    private let headline = NSTextField(labelWithString: "")
    private let caption = NSTextField(labelWithString: "")
    private let ranges = NSSegmentedControl(
        labels: ["Now", "Day", "Month", "Year"], trackingMode: .selectOne, target: nil, action: nil)
    private let chartBackground = CardView()
    private let bar = PartsBar()
    private let facts = NSStackView()
    private var factViews: [FactView] = []

    init() {
        super.init(frame: .zero)
        headline.font = .monospacedDigitSystemFont(ofSize: 30, weight: .semibold)
        caption.font = .preferredFont(forTextStyle: .title3)
        caption.textColor = .secondaryLabelColor
        caption.lineBreakMode = .byTruncatingTail
        caption.setContentCompressionResistancePriority(.defaultLow, for: .horizontal)

        ranges.selectedSegment = 0
        ranges.target = self
        ranges.action = #selector(changeRange)
        ranges.setAccessibilityLabel("Time range")

        let title = NSStackView(views: [headline, caption, NSView(), ranges])
        title.alignment = .firstBaseline
        title.spacing = 8

        chart.translatesAutoresizingMaskIntoConstraints = false
        chartBackground.addSubview(chart)
        noteField.textColor = .secondaryLabelColor
        noteField.translatesAutoresizingMaskIntoConstraints = false
        chartBackground.addSubview(noteField)
        facts.alignment = .top
        facts.distribution = .fillEqually
        facts.spacing = 12

        let stack = NSStackView(views: [title, chartBackground, bar, facts])
        stack.orientation = .vertical
        stack.alignment = .leading
        stack.spacing = 14
        stack.setCustomSpacing(10, after: title)
        stack.translatesAutoresizingMaskIntoConstraints = false
        addSubview(stack)

        NSLayoutConstraint.activate([
            stack.topAnchor.constraint(equalTo: topAnchor, constant: 8),
            stack.leadingAnchor.constraint(equalTo: leadingAnchor, constant: 20),
            stack.trailingAnchor.constraint(equalTo: trailingAnchor, constant: -20),
            stack.bottomAnchor.constraint(equalTo: bottomAnchor, constant: -14),
            title.widthAnchor.constraint(equalTo: stack.widthAnchor),
            chartBackground.widthAnchor.constraint(equalTo: stack.widthAnchor),
            chartBackground.heightAnchor.constraint(equalToConstant: 128),
            chart.topAnchor.constraint(equalTo: chartBackground.topAnchor),
            chart.bottomAnchor.constraint(equalTo: chartBackground.bottomAnchor),
            chart.leadingAnchor.constraint(equalTo: chartBackground.leadingAnchor),
            chart.trailingAnchor.constraint(equalTo: chartBackground.trailingAnchor),
            noteField.centerXAnchor.constraint(equalTo: chartBackground.centerXAnchor),
            noteField.centerYAnchor.constraint(equalTo: chartBackground.centerYAnchor),
            bar.widthAnchor.constraint(equalTo: stack.widthAnchor),
            bar.heightAnchor.constraint(equalToConstant: 8),
            facts.widthAnchor.constraint(equalTo: stack.widthAnchor),
        ])
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError("Tare builds its views in code") }

    /// Pages without saved history only show the last few minutes.
    func setHasHistory(_ hasHistory: Bool) {
        ranges.isHidden = !hasHistory
        ranges.selectedSegment = 0
    }

    func show(_ summary: PageSummary) {
        headline.setText(summary.headline)
        caption.setText(summary.caption)
        bar.isHidden = summary.parts.isEmpty
        bar.parts = summary.parts

        while factViews.count < summary.facts.count {
            let view = FactView()
            factViews.append(view)
            facts.addArrangedSubview(view)
        }
        for (index, view) in factViews.enumerated() {
            view.isHidden = index >= summary.facts.count
            if !view.isHidden { view.show(summary.facts[index]) }
        }
        facts.isHidden = summary.facts.isEmpty
    }

    @objc private func changeRange() {
        onRangeChange?(HistoryFile.Range(rawValue: ranges.selectedSegment - 1))
    }
}

/// A label with its value below.
private final class FactView: NSView {
    private let label = NSTextField(labelWithString: "")
    private let value = NSTextField(labelWithString: "")
    private let dot = CAShapeLayer()
    private var color: NSColor?

    init() {
        super.init(frame: .zero)
        wantsLayer = true
        label.font = .preferredFont(forTextStyle: .subheadline)
        label.textColor = .secondaryLabelColor
        label.lineBreakMode = .byTruncatingTail
        value.font = .monospacedDigitSystemFont(ofSize: NSFont.systemFontSize, weight: .medium)
        value.lineBreakMode = .byTruncatingTail
        for field in [label, value] {
            field.setContentCompressionResistancePriority(.defaultLow, for: .horizontal)
            addSubview(field)
        }
        dot.path = CGPath(ellipseIn: CGRect(x: 0, y: 0, width: 7, height: 7), transform: nil)
        dot.fillColor = nil
        layer?.addSublayer(dot)
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError("Tare builds its views in code") }

    override var intrinsicContentSize: NSSize { NSSize(width: NSView.noIntrinsicMetric, height: 34) }

    override func layout() {
        super.layout()
        let inset: CGFloat = color == nil ? 0 : 12
        label.frame = NSRect(x: inset, y: 19, width: max(bounds.width - inset, 0), height: 15)
        value.frame = NSRect(x: inset, y: 0, width: max(bounds.width - inset, 0), height: 18)
        dot.frame.origin = CGPoint(x: 0, y: 23)
    }

    override func viewDidChangeEffectiveAppearance() {
        super.viewDidChangeEffectiveAppearance()
        updateDot()
    }

    func show(_ fact: PageSummary.Fact) {
        label.setText(fact.label)
        value.setText(fact.value)
        guard color != fact.color else { return }
        color = fact.color
        needsLayout = true
        updateDot()
    }

    private func updateDot() {
        effectiveAppearance.performAsCurrentDrawingAppearance { dot.fillColor = color?.cgColor }
    }
}

/// A bar divided into parts of a whole, like the one in Storage settings.
private final class PartsBar: NSView {
    var parts: [PageSummary.Part] = [] {
        didSet { redraw() }
    }

    private var segments: [CALayer] = []

    init() {
        super.init(frame: .zero)
        wantsLayer = true
        layer?.cornerRadius = 4
        layer?.masksToBounds = true
        setAccessibilityElement(false)
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError("Tare builds its views in code") }

    override func layout() {
        super.layout()
        redraw()
    }

    override func viewDidChangeEffectiveAppearance() {
        super.viewDidChangeEffectiveAppearance()
        redraw()
    }

    private func redraw() {
        guard let layer else { return }
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        defer { CATransaction.commit() }
        while segments.count < parts.count {
            let segment = CALayer()
            layer.addSublayer(segment)
            segments.append(segment)
        }
        effectiveAppearance.performAsCurrentDrawingAppearance {
            layer.backgroundColor = NSColor.quaternarySystemFill.cgColor
            var x: CGFloat = 0
            for (index, segment) in segments.enumerated() {
                segment.isHidden = index >= parts.count
                guard index < parts.count else { continue }
                let width = bounds.width * CGFloat(parts[index].share)
                // A hairline keeps neighbors apart.
                segment.frame = CGRect(x: x, y: 0, width: max(width - 1, 0), height: bounds.height)
                segment.backgroundColor = parts[index].color.cgColor
                x += width
            }
        }
    }
}
