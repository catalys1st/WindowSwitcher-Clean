import Foundation
import CoreGraphics

/// Compute rows using window bounds rather than captured pixels. An icon placeholder
/// can turn into a live thumbnail without moving any of the other cards.
struct SwitcherGrid {
    struct Cell: Identifiable {
        let id: CGWindowID
        let index: Int
        let width: CGFloat
    }

    static let gap: CGFloat = 2
    static let insetX: CGFloat = 24
    static let insetY: CGFloat = 26
    static let cardInset: CGFloat = 12
    static let titleHeight: CGFloat = 26
    static let labelGap: CGFloat = 4

    let previewHeight: CGFloat
    let rows: [[Cell]]
    let widestRow: CGFloat

    var cardHeight: CGFloat { previewHeight + Self.titleHeight + Self.labelGap + 2 * Self.cardInset }
    var contentHeight: CGFloat {
        let count = CGFloat(max(rows.count, 1))
        return 2 * Self.insetY + count * cardHeight + (count - 1) * Self.gap
    }

    static func height(for thumbnailSize: CGFloat) -> CGFloat {
        (min(max(thumbnailSize, 150), 300) * 0.55).rounded()
    }

    static func width(for window: WindowInfo, height: CGFloat, useAppIcons: Bool) -> CGFloat {
        let rect = window.bounds
        if useAppIcons || window.isWindowless || window.isMinimized ||
            !rect.width.isFinite || !rect.height.isFinite || rect.width <= 0 || rect.height <= 0 {
            return height
        }
        return min(height * 2.15, max(84, height * rect.width / rect.height)).rounded()
    }

    init(windows: [WindowInfo], thumbnailSize: CGFloat, panelWidth: CGFloat, useAppIcons: Bool) {
        let height = Self.height(for: thumbnailSize)
        let available = max(1, panelWidth - Self.insetX * 2)
        let maxWidth = max(1, available - Self.cardInset * 2)
        var packed: [[Cell]] = []
        var row: [Cell] = []
        var used: CGFloat = 0
        var widest: CGFloat = 0
        for (index, window) in windows.enumerated() {
            let width = min(maxWidth, Self.width(for: window, height: height, useAppIcons: useAppIcons))
            let cardWidth = width + Self.cardInset * 2
            if !row.isEmpty && used + Self.gap + cardWidth > available {
                packed.append(row)
                row = []
                used = 0
            }
            used += (row.isEmpty ? 0 : Self.gap) + cardWidth
            widest = max(widest, used)
            row.append(Cell(id: window.id, index: index, width: width))
        }
        if !row.isEmpty { packed.append(row) }
        previewHeight = height
        widestRow = widest
        rows = packed
    }

    static func panelWidth(for windows: [WindowInfo], thumbnailSize: CGFloat, availableWidth: CGFloat,
                           useAppIcons: Bool) -> CGFloat {
        let grid = Self(windows: windows, thumbnailSize: thumbnailSize,
                        panelWidth: availableWidth, useAppIcons: useAppIcons)
        return min(availableWidth, max(320, grid.widestRow + 2 * insetX))
    }

    /// Initial estimate until measured rectangles determine the real capture set.
    static func visibleCount(for windows: [WindowInfo], thumbnailSize: CGFloat, panelWidth: CGFloat,
                             availableHeight: CGFloat, useAppIcons: Bool) -> Int {
        let grid = Self(windows: windows, thumbnailSize: thumbnailSize,
                        panelWidth: panelWidth, useAppIcons: useAppIcons)
        let count = max(1, Int(ceil((availableHeight - insetY) / (grid.cardHeight + gap))))
        return grid.rows.prefix(count).reduce(0) { $0 + $1.count }
    }
}
