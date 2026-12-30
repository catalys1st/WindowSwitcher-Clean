import SwiftUI

struct WindowThumbnailView: View {
    let window: WindowInfo
    let isSelected: Bool
    let isHovered: Bool
    let thumbnailWidth: CGFloat
    let thumbnailHeight: CGFloat
    let displayNumber: Int?
    var useAppIcon = false
    var showWindowTitles = true
    var onSelect: () -> Void = {}
    var onClose: (() -> Void)?
    var onMinimize: (() -> Void)?

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.colorSchemeContrast) private var contrast

    private var title: String {
        window.title.isEmpty || window.title == window.appName ? window.appName : window.title
    }
    private var usesIcon: Bool {
        useAppIcon || window.isWindowless || window.isMinimized || window.thumbnail == nil || window.thumbnail === window.appIcon
    }
    private var accessibleTitle: String {
        if window.isWindowless { return "\(window.appName), no open window" }
        let name = title == window.appName ? title : "\(title), \(window.appName)"
        return window.isMinimized ? "\(name), minimized" : name
    }

    private var openLabel: String {
        if window.isWindowless { return "Open App" }
        return window.isMinimized ? "Restore and Open" : "Open Window"
    }

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: 17, style: .continuous)
        VStack(alignment: .leading, spacing: SwitcherGrid.labelGap) {
            labels
            preview
        }
        .padding(SwitcherGrid.cardInset)
        .background {
            if isSelected {
                shape.fill(LinearGradient(colors: [Color.blue.opacity(0.24), Color.blue.opacity(0.11)],
                                          startPoint: .top, endPoint: .bottom))
            } else if isHovered {
                shape.fill(Color.primary.opacity(0.07))
            }
        }
        .overlay {
            if isSelected {
                shape.strokeBorder(Color.blue, lineWidth: contrast == .increased ? 4 : 3)
                    .allowsHitTesting(false)
            }
        }
        .overlay(alignment: .bottom) {
            if window.isWindowless {
                Capsule()
                    .fill(Color.primary.opacity(contrast == .increased ? 0.85 : 0.5))
                    .frame(width: 10, height: 4).padding(.bottom, 4)
                    .allowsHitTesting(false)
            }
        }
        .contentShape(shape)
        .onTapGesture(perform: onSelect)
        .help(accessibleTitle)
        .contextMenu {
            Button(openLabel, action: onSelect)
            if let onMinimize { Button("Minimize", action: onMinimize) }
            if let onClose {
                Divider()
                Button("Close Window", action: onClose)
            }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(accessibleTitle)
        .accessibilityValue(isSelected ? "Selected" : "")
        .accessibilityAddTraits(.isButton)
        .accessibilityAddTraits(isSelected ? .isSelected : [])
        .accessibilityAction(.default, onSelect)
        .accessibilityActions {
            if let onMinimize { Button("Minimize", action: onMinimize) }
            if let onClose { Button("Close Window", action: onClose) }
        }
        .animation(reduceMotion ? nil : .easeOut(duration: 0.12), value: isSelected)
        .animation(reduceMotion ? nil : .easeOut(duration: 0.12), value: isHovered)
    }

    private var labels: some View {
        HStack(spacing: 4) {
            if let icon = window.appIcon {
                Image(nsImage: icon).resizable().interpolation(.high)
                    .frame(width: SwitcherGrid.titleHeight, height: SwitcherGrid.titleHeight)
            }
            Text(showWindowTitles && !window.isWindowless ? title : window.appName)
                .font(.system(size: 14, weight: .semibold)).lineLimit(1).truncationMode(.tail)
            if window.isMinimized { Image(systemName: "minus.square").font(.caption) }
        }
        .frame(width: thumbnailWidth, height: SwitcherGrid.titleHeight, alignment: .leading)
    }

    private var preview: some View {
        // Standard macOS icons include a transparent border. Size the artwork
        // to the same apparent height as a thumbnail.
        let iconSize = min(thumbnailHeight, thumbnailWidth) * (window.isWindowless ? 1.15 : 0.96)
        return ZStack {
            if usesIcon {
                if let icon = window.appIcon ?? window.thumbnail {
                    Image(nsImage: icon)
                        .resizable().interpolation(.high).scaledToFit()
                        .frame(width: iconSize, height: iconSize)
                        .shadow(color: .black.opacity(0.15), radius: 3, y: 2)
                } else {
                    Image(systemName: window.isWindowless ? "app" : "macwindow")
                        .font(.system(size: 36, weight: .light)).foregroundStyle(.secondary)
                }
            } else if let thumbnail = window.thumbnail {
                Image(nsImage: thumbnail).resizable().scaledToFit()
                    .clipShape(RoundedRectangle(cornerRadius: 4, style: .continuous))
                    .shadow(color: .black.opacity(0.35), radius: 3, y: 2)
            }
        }
        .frame(width: thumbnailWidth, height: thumbnailHeight)
        .overlay(alignment: .topLeading) {
            if isHovered && (onClose != nil || onMinimize != nil) {
                HStack(spacing: 0) {
                    if let onClose {
                        WindowActionButton(symbol: "xmark", help: "Close Window", color: .red, action: onClose)
                    }
                    if let onMinimize {
                        WindowActionButton(symbol: "minus", help: "Minimize Window", color: .yellow, action: onMinimize)
                    }
                }
                .padding(2)
                .background(.regularMaterial, in: Capsule())
                .padding(4)
            }
        }
    }
}

struct WindowActionButton: View {
    let symbol: String
    let help: String
    let color: Color
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            Image(systemName: symbol)
                .font(.system(size: 8, weight: .bold))
                .foregroundStyle(.black.opacity(0.75))
                .frame(width: 14, height: 14)
                .background(color, in: Circle())
                .overlay(Circle().strokeBorder(.black.opacity(0.12), lineWidth: 0.5))
                .frame(width: 28, height: 28)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .help(help)
        .accessibilityLabel(help)
    }
}
