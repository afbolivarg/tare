// SPDX-License-Identifier: MIT

import AppKit
import TareCore
import TareUI

/// The upper part of the Overview: a tile for each of the main pages.
final class OverviewView: NSView {
    var onSelect: ((Page) -> Void)?

    private let tiles = [Page.cpu, .memory, .gpu, .energy, .disk, .network].map { page in
        (page: page, view: TileView(title: page.title, color: page.lines[0].color))
    }

    init() {
        super.init(frame: .zero)
        let rows = [tiles[0..<3], tiles[3..<6]].map { NSStackView(views: $0.map(\.view)) }
        for row in rows {
            row.distribution = .fillEqually
            row.spacing = 12
        }
        let stack = NSStackView(views: rows)
        stack.orientation = .vertical
        stack.spacing = 12
        stack.translatesAutoresizingMaskIntoConstraints = false
        addSubview(stack)
        NSLayoutConstraint.activate([
            stack.topAnchor.constraint(equalTo: topAnchor, constant: 10),
            stack.leadingAnchor.constraint(equalTo: leadingAnchor, constant: 20),
            stack.trailingAnchor.constraint(equalTo: trailingAnchor, constant: -20),
            stack.bottomAnchor.constraint(equalTo: bottomAnchor, constant: -14),
        ])
        for (page, view) in tiles {
            view.onPress = { [weak self] in self?.onSelect?(page) }
        }
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError("Tare builds its views in code") }

    func show(_ snapshot: Snapshot, history: RecentHistory) {
        for (page, view) in tiles {
            let summary = PageSummary(page, snapshot)
            let series = page.lines.map {
                ChartView.Series(name: $0.name, color: $0.color, values: history.series($0.metric))
            }
            view.show(value: summary.headline, caption: summary.caption, series: series, scale: page.scale)
        }
    }
}
