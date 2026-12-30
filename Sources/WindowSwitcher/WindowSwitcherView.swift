import SwiftUI
import AppKit

struct WindowSwitcherView: View {
    /// Selection and filtering belong to the coordinator; render its list in exactly that order.
    let windows: [WindowInfo]
    let selectedIndex: Int
    let matchingWindowCount: Int
    let onSelect: (WindowInfo) -> Void
    let searchQuery: String
    var isPersistentSearch = false
    var presentationID = 0
    let onCloseWindow: ((WindowInfo) -> Void)?
    let onMinimizeWindow: ((WindowInfo) -> Void)?
    var onVisibleWindowsChanged: ((Set<CGWindowID>) -> Void)?
    var panelWidth: CGFloat = 900
    var onSearchChanged: (String) -> Void = { _ in }
    var onSearchRequested: () -> Void = {}
    var onSearchFieldReady: (NSSearchField) -> Void = { _ in }
    var onNavigate: (Bool) -> Void = { _ in }
    var onActivate: () -> Void = {}
    var onCancel: () -> Void = {}

    @AppStorage("thumbnailSize") private var thumbnailSize: Double = 200
    @AppStorage("useAppIcons") private var useAppIcons = false
    @AppStorage("showWindowTitles") private var showWindowTitles = true
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.colorScheme) private var scheme
    @State private var hoveredWindowID: CGWindowID?
    var availableHeight: CGFloat = 740

    var body: some View {
        let grid = SwitcherGrid(windows: windows, thumbnailSize: CGFloat(thumbnailSize),
                                panelWidth: panelWidth, useAppIcons: useAppIcons)
        let searching = isPersistentSearch || !searchQuery.isEmpty
        let headerHeight: CGFloat = searching ? 48 : 0
        let shape = RoundedRectangle(cornerRadius: 40, style: .continuous)

        VStack(spacing: 0) {
            if searching { header.frame(height: headerHeight) }
            ZStack {
                if windows.isEmpty {
                    emptyState
                } else {
                    windowStrip(grid).id(presentationID)
                }
            }
            .frame(height: min(max(1, availableHeight - headerHeight), grid.contentHeight))
        }
        .frame(width: panelWidth)
        .background {
            SwitcherSurface()
            if scheme == .dark { Color.black.opacity(0.28) }
        }
        .clipShape(shape)
        .overlay {
            shape.strokeBorder(Color.primary.opacity(0.27), lineWidth: 0.75)
                .allowsHitTesting(false)
        }
        .accessibilityElement(children: .contain)
        .accessibilityLabel("Window Switcher")
    }

    private var header: some View {
        HStack(spacing: 12) {
            if isPersistentSearch {
                SwitcherSearchField(
                    query: searchQuery,
                    onChange: onSearchChanged,
                    onReady: onSearchFieldReady,
                    onNavigate: onNavigate,
                    onActivate: onActivate,
                    onCancel: onCancel
                )
                .frame(height: 28)
            } else {
                Image(systemName: "macwindow.on.rectangle")
                    .font(.system(size: 14, weight: .medium))
                    .foregroundStyle(.secondary)
                Text(searchQuery.isEmpty ? "Windows" : searchQuery)
                    .font(.system(size: 13, weight: .semibold))
                    .lineLimit(1)
                if !searchQuery.isEmpty {
                    Button { onSearchChanged("") } label: { Image(systemName: "xmark.circle.fill") }
                        .buttonStyle(.plain)
                        .foregroundStyle(.secondary)
                        .help("Clear search")
                        .accessibilityLabel("Clear search")
                }
                Spacer(minLength: 12)
                Button(action: onSearchRequested) {
                    HStack(spacing: 6) {
                        Image(systemName: "magnifyingglass")
                        Text("Search")
                        KeyCap(keys: "⌘F")
                    }
                    .font(.system(size: 12))
                }
                .buttonStyle(.plain)
                .foregroundStyle(.secondary)
                .help("Keep the switcher open to search (⌘F)")
            }
        }
        .padding(.horizontal, 22)
    }

    private var emptyState: some View {
        VStack(spacing: 10) {
            Image(systemName: "magnifyingglass")
                .font(.system(size: 28, weight: .light))
                .foregroundStyle(.secondary)
            Text(searchQuery.isEmpty ? "No Windows" : "No Matching Windows")
                .font(.system(size: 15, weight: .semibold))
            Text(searchQuery.isEmpty ? "Your open windows will appear here." : "Try another window title or app name.")
                .font(.system(size: 12))
                .foregroundStyle(.secondary)
            if !searchQuery.isEmpty {
                Button("Clear Search") { onSearchChanged("") }
                    .controlSize(.small)
                    .padding(.top, 2)
            }
        }
        .frame(maxWidth: .infinity)
        .accessibilityElement(children: .contain)
    }

    private func windowStrip(_ grid: SwitcherGrid) -> some View {
        ScrollViewReader { proxy in
            ScrollView(.vertical, showsIndicators: false) {
                VStack(spacing: SwitcherGrid.gap) {
                    ForEach(Array(grid.rows.enumerated()), id: \.offset) { _, cells in
                        HStack(spacing: SwitcherGrid.gap) {
                            ForEach(cells) { cell in
                                windowCard(windows[cell.index], cell: cell, height: grid.previewHeight)
                                    .id(cell.id)
                                    .background(GeometryReader { geometry in
                                        Color.clear.preference(
                                            key: WindowVisibilityPreference.self,
                                            value: WindowVisibility(
                                                frames: [cell.id: geometry.frame(in: .named("windowViewport"))]
                                            )
                                        )
                                    })
                            }
                        }
                    }
                }
                .padding(.horizontal, SwitcherGrid.insetX)
                .padding(.vertical, SwitcherGrid.insetY)
                .frame(width: panelWidth)
            }
            .coordinateSpace(name: "windowViewport")
            .background(GeometryReader { geometry in
                Color.clear.preference(key: WindowVisibilityPreference.self,
                                       value: WindowVisibility(viewport: CGRect(origin: .zero, size: geometry.size)))
            })
            .onPreferenceChange(WindowVisibilityPreference.self) { value in
                onVisibleWindowsChanged?(value.visibleIDs)
            }
            .onChange(of: selectedIndex) { _ in scrollToSelection(proxy, animated: true) }
            .onChange(of: grid.rows.map { $0.map(\.id) }) { _ in scrollToSelection(proxy, animated: false) }
            .onAppear { scrollToSelection(proxy, animated: false) }
        }
    }

    private func windowCard(_ window: WindowInfo, cell: SwitcherGrid.Cell, height: CGFloat) -> some View {
        let canEditWindow = !window.isWindowless && !window.isOnOtherSpace
        return WindowThumbnailView(
            window: window,
            isSelected: cell.index == selectedIndex,
            isHovered: hoveredWindowID == window.id,
            thumbnailWidth: cell.width,
            thumbnailHeight: height,
            displayNumber: nil,
            useAppIcon: useAppIcons,
            showWindowTitles: showWindowTitles,
            onSelect: { onSelect(window) },
            onClose: canEditWindow ? onCloseWindow.map { action in { action(window) } } : nil,
            onMinimize: canEditWindow && !window.isMinimized
                ? onMinimizeWindow.map { action in { action(window) } } : nil
        )
        .onHover { inside in
            if inside { hoveredWindowID = window.id }
            else if hoveredWindowID == window.id { hoveredWindowID = nil }
        }
    }

    private func scrollToSelection(_ proxy: ScrollViewProxy, animated: Bool) {
        guard windows.indices.contains(selectedIndex) else { return }
        withAnimation(animated && !reduceMotion ? .easeOut(duration: 0.16) : nil) {
            proxy.scrollTo(windows[selectedIndex].id, anchor: .center)
        }
    }

}

struct WindowVisibility: Equatable {
    var frames: [CGWindowID: CGRect] = [:]
    var viewport: CGRect = .zero

    var hasPrevious: Bool { frames.values.contains { $0.minY < viewport.minY - 1 } }
    var hasNext: Bool { frames.values.contains { $0.maxY > viewport.maxY + 1 } }
    var visibleIDs: Set<CGWindowID> {
        Set(frames.filter { _, frame in
            let overlap = frame.intersection(viewport)
            return !overlap.isNull && overlap.width > 0 && overlap.height > 0
        }.keys)
    }
}

struct WindowVisibilityPreference: PreferenceKey {
    static var defaultValue = WindowVisibility()
    static func reduce(value: inout WindowVisibility, nextValue: () -> WindowVisibility) {
        let next = nextValue()
        value.frames.merge(next.frames) { _, new in new }
        if !next.viewport.isEmpty { value.viewport = next.viewport }
    }
}
