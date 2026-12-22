// SPDX-License-Identifier: MIT

import AppKit
import TareCore

/// App icons at the one size the lists use.
///
/// An `NSImage` from the workspace holds on to every size up to 1,024 pixels.
/// A copy of the size that is shown takes 4 KB.
public final class IconCache {
    public static let size = 18.0

    private var icons: [String: NSImage] = [:]

    public init() {}

    public func icon(for owner: Owner) -> NSImage {
        if let icon = icons[owner.id] { return icon }
        let icon =
            switch owner.kind {
            case .app: Self.render(NSWorkspace.shared.icon(forFile: owner.id))
            case .tool: Self.symbol("terminal", description: "Tool")
            case .system: Self.symbol("apple.logo", description: "macOS")
            }
        icons[owner.id] = icon
        return icon
    }

    /// Forgets the icons of apps that are gone.
    public func keepOnly(_ owners: some Sequence<Owner>) {
        let ids = Set(owners.map(\.id))
        guard icons.count > ids.count + 16 else { return }
        icons = icons.filter { ids.contains($0.key) }
    }

    private static func render(_ image: NSImage) -> NSImage {
        let pixels = Int(size) * 2
        guard
            let bitmap = NSBitmapImageRep(
                bitmapDataPlanes: nil, pixelsWide: pixels, pixelsHigh: pixels, bitsPerSample: 8,
                samplesPerPixel: 4, hasAlpha: true, isPlanar: false, colorSpaceName: .deviceRGB,
                bytesPerRow: 0, bitsPerPixel: 0)
        else { return image }
        bitmap.size = NSSize(width: size, height: size)

        NSGraphicsContext.saveGraphicsState()
        NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: bitmap)
        NSGraphicsContext.current?.imageInterpolation = .high
        // Symbols are smaller than icons. They sit in the middle of the square.
        let side = NSSize(width: min(image.size.width, size), height: min(image.size.height, size))
        image.draw(in: NSRect(x: (size - side.width) / 2, y: (size - side.height) / 2, width: side.width, height: side.height))
        NSGraphicsContext.restoreGraphicsState()

        let icon = NSImage(size: bitmap.size)
        icon.addRepresentation(bitmap)
        return icon
    }

    private static func symbol(_ name: String, description: String) -> NSImage {
        guard let symbol = NSImage(systemSymbolName: name, accessibilityDescription: description) else { return NSImage() }
        let icon = render(symbol)
        icon.isTemplate = true
        icon.accessibilityDescription = description
        return icon
    }
}
