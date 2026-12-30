import XCTest
import SwiftUI
@testable import WindowSwitcher

/// Lays out the real view and reads back the card frames it reports.
@MainActor
final class CardCenteringTests: XCTestCase {
    func testCardsThatDoNotFillThePanelAreCentered() throws {
        for count in 1...2 {
            let layout = try layout(count: count, selected: count - 1)
            let left = try XCTUnwrap(layout.frames.values.map(\.minX).min())
            let right = try XCTUnwrap(layout.frames.values.map(\.maxX).max())
            XCTAssertEqual(layout.frames.count, count)
            XCTAssertGreaterThan(left, 16)
            XCTAssertEqual(left, layout.viewport.width - right, accuracy: 1, "\(count) card(s)")
            XCTAssertFalse(layout.hasPrevious || layout.hasNext)
        }
    }

    func testOverflowWrapsIntoCenteredRowsAndScrollsVertically() throws {
        let first = try layout(count: 11, selected: 0)
        XCTAssertTrue(first.hasNext)
        XCTAssertFalse(first.hasPrevious)
        let firstRect = try XCTUnwrap(first.frames[1])
        let secondRect = try XCTUnwrap(first.frames[2])
        XCTAssertEqual(firstRect.minY, secondRect.minY, accuracy: 1)
        XCTAssertEqual(firstRect.minX, first.viewport.width - secondRect.maxX, accuracy: 1)
        let last = try layout(count: 11, selected: 10)
        XCTAssertTrue(last.hasPrevious)
        XCTAssertFalse(last.hasNext)
        let finalRect = try XCTUnwrap(last.frames[11])
        XCTAssertEqual(finalRect.midX, last.viewport.midX, accuracy: 1)
        XCTAssertTrue(last.viewport.contains(finalRect))
    }

    func testNarrowWindowsOccupyLessSpaceAndCapturesDoNotMoveCards() {
        var pair: [WindowInfo] = [600, 1800].enumerated().map { index, width in
            WindowInfo(id: CGWindowID(index+1), ownerPID: 1, title: "Sample", appName: "App",
                       bounds: CGRect(x: 0, y: 0, width: CGFloat(width), height: 1000), layer: 0, isOnScreen: true)
        }
        func layoutWidths() -> [CGFloat] {
            let layout = SwitcherGrid(windows: pair, thumbnailSize: 200, panelWidth: 560, useAppIcons: false)
            return layout.rows.flatMap { $0.map(\.width) }
        }
        XCTAssertEqual(layoutWidths(), [84, 198])
        pair[0].thumbnail = NSImage(size: NSSize(width: 50, height: 50))
        XCTAssertEqual(layoutWidths(), [84, 198])
        let iconLayout = SwitcherGrid(windows: pair, thumbnailSize: 200, panelWidth: 560, useAppIcons: true)
        XCTAssertEqual(iconLayout.rows.first?.map(\.width), [110, 110])
    }

    func testPanelFitsWidestRowWithoutReorderingOrClipping() {
        let windows = (1...13).map { id in
            WindowInfo(id: CGWindowID(id), ownerPID: 1, title: "Sample", appName: "App",
                       bounds: CGRect(x: 0, y: 0, width: CGFloat(id * 240), height: 900), layer: 0, isOnScreen: true)
        }
        for width: CGFloat in [320, 480, 768, 1100, 1440] {
            let panel = SwitcherGrid.panelWidth(for: windows, thumbnailSize: 300, availableWidth: width,
                                                useAppIcons: false)
            let grid = SwitcherGrid(windows: windows, thumbnailSize: 300, panelWidth: panel, useAppIcons: false)
            XCTAssertLessThanOrEqual(grid.widestRow + 2 * SwitcherGrid.insetX, panel)
            XCTAssertLessThanOrEqual(panel, width)
            XCTAssertEqual(grid.rows.flatMap { $0.map(\.id) }, windows.map(\.id))
        }
    }

    private func layout(count: Int, selected: Int) throws -> WindowVisibility {
        let windows = (1...count).map { id in
            WindowInfo(id: CGWindowID(id), ownerPID: 1, title: "Window \(id)", appName: "App",
                       bounds: CGRect(x: 0, y: 0, width: 800, height: 600), layer: 0, isOnScreen: true)
        }
        var result = WindowVisibility()
        let view = WindowSwitcherView(
            windows: windows, selectedIndex: selected, matchingWindowCount: count, onSelect: { _ in },
            searchQuery: "", onCloseWindow: nil, onMinimizeWindow: nil, panelWidth: 560
        )
        let suite = "CardCenteringTests." + UUID().uuidString
        let defaults = try XCTUnwrap(UserDefaults(suiteName: suite))
        defer { defaults.removePersistentDomain(forName: suite) }
        defaults.set(200.0, forKey: "thumbnailSize")
        defaults.set(false, forKey: "useAppIcons")
        let host = NSHostingView(rootView: view.defaultAppStorage(defaults)
            .onPreferenceChange(WindowVisibilityPreference.self) { result = $0 })
        let window = NSWindow(contentRect: CGRect(origin: .zero, size: host.fittingSize),
                              styleMask: .borderless, backing: .buffered, defer: false)
        window.isReleasedWhenClosed = false
        window.contentView = host
        host.layoutSubtreeIfNeeded()
        RunLoop.main.run(until: Date().addingTimeInterval(0.3))
        host.layoutSubtreeIfNeeded()
        window.close()
        return result
    }
}
