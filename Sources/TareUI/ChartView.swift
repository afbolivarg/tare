// SPDX-License-Identifier: MIT

import AppKit
import TareCore

/// A line chart made of shape layers.
///
/// The window server draws the shapes, so a chart of any size takes up a few
/// kilobytes here instead of a bitmap of every pixel it covers.
public final class ChartView: NSView {
    public struct Series {
        public var name: String
        public var color: NSColor
        public var values: [Float]

        public init(name: String, color: NSColor, values: [Float]) {
            self.name = name
            self.color = color
            self.values = values
        }
    }

    public enum Scale {
        /// From zero to a value that never changes.
        case fixed(Float)
        /// From zero to the highest value, but at least to this one.
        case fitting(atLeast: Float)
    }

    /// What to say about the moment under the pointer.
    public struct Readout {
        /// Seconds between the first value and the last.
        public var duration: TimeInterval
        public var format: (Float) -> String

        public init(duration: TimeInterval, format: @escaping (Float) -> String) {
            self.duration = duration
            self.format = format
        }
    }

    /// Set this to describe values under the pointer. Small charts leave it out.
    public var readout: Readout? {
        didSet { updateTrackingAreas() }
    }
    public var showsGrid = true

    private var series: [Series] = []
    private var scale = Scale.fixed(1)
    private var shapes: [(line: CAShapeLayer, fill: CAShapeLayer)] = []
    private let grid = CAShapeLayer()
    private let marker = CAShapeLayer()
    private let label = NSTextField(labelWithString: "")
    private var pointer: CGFloat?

    override public init(frame: NSRect) {
        super.init(frame: frame)
        wantsLayer = true
        layerContentsRedrawPolicy = .never
        grid.lineWidth = 1
        marker.lineWidth = 1
        layer?.addSublayer(grid)
        layer?.addSublayer(marker)
        label.font = .monospacedDigitSystemFont(ofSize: NSFont.smallSystemFontSize, weight: .medium)
        label.isHidden = true
        label.drawsBackground = false
        addSubview(label)
        setAccessibilityElement(true)
        setAccessibilityRole(.image)
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError("Tare builds its views in code") }

    public func show(_ series: [Series], scale: Scale) {
        self.series = series
        self.scale = scale
        redraw()
    }

    // MARK: Drawing

    override public func layout() {
        super.layout()
        redraw()
    }

    override public func viewDidChangeEffectiveAppearance() {
        super.viewDidChangeEffectiveAppearance()
        redraw()
    }

    private var maximum: Float {
        switch scale {
        case .fixed(let maximum): return maximum
        case .fitting(let minimum):
            let highest = series.lazy.flatMap(\.values).filter { !$0.isNaN }.max() ?? 0
            return max(highest * 1.1, minimum)
        }
    }

    private func redraw() {
        guard let layer, bounds.width > 0 else { return }
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        defer { CATransaction.commit() }

        while shapes.count < series.count {
            let line = CAShapeLayer()
            let fill = CAShapeLayer()
            line.lineWidth = 1.5
            line.lineJoin = .round
            line.lineCap = .round
            line.fillColor = nil
            layer.insertSublayer(fill, above: grid)
            layer.insertSublayer(line, above: fill)
            shapes.append((line, fill))
        }
        let maximum = maximum
        effectiveAppearance.performAsCurrentDrawingAppearance {
            grid.path = showsGrid ? gridPath : nil
            grid.strokeColor = NSColor.separatorColor.withAlphaComponent(0.06).cgColor
            for (index, shape) in shapes.enumerated() {
                guard index < series.count else {
                    shape.line.path = nil
                    shape.fill.path = nil
                    continue
                }
                let paths = paths(for: series[index].values, maximum: maximum)
                shape.line.path = paths.line
                shape.fill.path = paths.fill
                shape.line.strokeColor = series[index].color.cgColor
                shape.fill.fillColor = series[index].color.withAlphaComponent(0.16).cgColor
            }
        }
        updateReadout()
    }

    private var gridPath: CGPath {
        let path = CGMutablePath()
        for line in 1..<4 {
            let y = (bounds.height * CGFloat(line) / 4).rounded() + 0.5
            path.move(to: CGPoint(x: 0, y: y))
            path.addLine(to: CGPoint(x: bounds.width, y: y))
        }
        return path
    }

    /// Builds one path for the lines and one for the areas below them. Gaps in
    /// the values stay gaps in the chart.
    private func paths(for values: [Float], maximum: Float) -> (line: CGPath, fill: CGPath) {
        let line = CGMutablePath()
        let fill = CGMutablePath()
        guard values.count > 1, maximum > 0 else { return (line, fill) }

        // More points than pixels would only cost time.
        let bucket = max(1, Int(CGFloat(values.count) / bounds.width))
        let step = bounds.width / CGFloat(values.count - 1)
        // Keeps half of a line's width inside the view.
        let height = bounds.height - 1.5
        var start: CGFloat?
        var last = CGPoint.zero

        func finishArea() {
            guard let start else { return }
            fill.addLine(to: CGPoint(x: last.x, y: 0))
            fill.addLine(to: CGPoint(x: start, y: 0))
            fill.closeSubpath()
        }
        for index in stride(from: 0, to: values.count, by: bucket) {
            let highest = values[index..<min(index + bucket, values.count)].lazy.filter { !$0.isNaN }.max()
            guard let highest else {
                finishArea()
                start = nil
                continue
            }
            let share = CGFloat(min(max(highest / maximum, 0), 1))
            last = CGPoint(x: CGFloat(index) * step, y: share * height + 0.75)
            if start == nil {
                start = last.x
                line.move(to: last)
                fill.move(to: CGPoint(x: last.x, y: 0))
            } else {
                line.addLine(to: last)
            }
            fill.addLine(to: last)
        }
        finishArea()
        return (line, fill)
    }

    // MARK: Pointer

    override public func updateTrackingAreas() {
        super.updateTrackingAreas()
        trackingAreas.forEach(removeTrackingArea)
        guard readout != nil else { return }
        addTrackingArea(
            NSTrackingArea(
                rect: bounds, options: [.mouseMoved, .mouseEnteredAndExited, .activeInKeyWindow], owner: self))
    }

    override public func mouseMoved(with event: NSEvent) {
        pointer = convert(event.locationInWindow, from: nil).x
        updateReadout()
    }

    override public func mouseExited(with event: NSEvent) {
        pointer = nil
        updateReadout()
    }

    private func updateReadout() {
        guard let readout, let pointer, let count = series.first?.values.count, count > 1 else {
            marker.path = nil
            label.isHidden = true
            return
        }
        let position = min(max(pointer / bounds.width, 0), 1)
        let index = Int((position * CGFloat(count - 1)).rounded())
        let values = series.filter { $0.values.indices.contains(index) && !$0.values[index].isNaN }

        let path = CGMutablePath()
        path.move(to: CGPoint(x: pointer.rounded() + 0.5, y: 0))
        path.addLine(to: CGPoint(x: pointer.rounded() + 0.5, y: bounds.height))
        marker.path = path
        marker.strokeColor = NSColor.tertiaryLabelColor.cgColor

        let age = readout.duration * Double(count - 1 - index) / Double(count - 1)
        let text = NSMutableAttributedString(
            string: Self.describe(age: age), attributes: [.foregroundColor: NSColor.secondaryLabelColor])
        for series in values {
            let value = "   \(readout.format(series.values[index]))"
            text.append(NSAttributedString(string: value, attributes: [.foregroundColor: series.color]))
        }
        label.attributedStringValue = text
        label.sizeToFit()
        label.isHidden = false
        let x = pointer + 8 + label.frame.width < bounds.width ? pointer + 8 : pointer - 8 - label.frame.width
        label.setFrameOrigin(CGPoint(x: max(x, 4), y: bounds.height - label.frame.height - 6))
    }

    private static func describe(age: TimeInterval) -> String {
        switch age {
        case ..<1: "Now"
        case ..<60: "\(Int(age))s ago"
        case ..<3600: "\(Int(age / 60))m ago"
        case ..<86_400: Date(timeIntervalSinceNow: -age).formatted(date: .omitted, time: .shortened)
        default: Date(timeIntervalSinceNow: -age).formatted(.dateTime.day().month().hour())
        }
    }
}
