import AppKit
import SwiftUI

// All window content is synthesized. The only app assets are installed macOS icons.

struct Example: View {
    let title: String
    let width: CGFloat
    let kind: Int
    var body: some View {
        VStack(spacing: 0) {
            HStack(spacing: 6) {
                ForEach([Color.red, .yellow, .green], id: \.self) { c in Circle().fill(c).frame(width: 9, height: 9) }
                Spacer()
                Text(title).font(.system(size: 13, weight: .semibold))
                Spacer()
                Image(systemName: "magnifyingglass").font(.system(size: 13))
            }.padding(12).background(.white.opacity(0.07))
            Divider()
            if kind == 1 {
                VStack(spacing: 10) {
                    ForEach(
                        [
                            "Wi-Fi", "Bluetooth", "Network", "General", "Appearance", "Accessibility",
                            "Control Center", "Notifications", "Sound", "Focus",
                        ], id: \.self
                    ) { t in
                        HStack {
                            RoundedRectangle(cornerRadius: 5).fill(
                                t == "Sound" ? Color.red : (t == "General" ? .gray : .blue)
                            ).frame(width: 20, height: 20)
                            Text(t).font(.system(size: 14))
                            Spacer()
                            Image(systemName: "chevron.right").foregroundStyle(.secondary)
                        }
                    }
                }.padding(15)
            } else if kind == 2 {
                VStack(alignment: .leading, spacing: 10) {
                    ForEach(
                        [
                            "~  swift build -c release", "Building for production…", "[1/5] Write sources",
                            "[2/5] Copying AppIcon.icns", "[3/5] Compiling WindowSwitcher",
                            "[4/5] Linking WindowSwitcher", "Build complete!", "", "~  ▊",
                        ], id: \.self
                    ) { line in
                        Text(line).foregroundStyle(
                            line.hasPrefix("~") || line.contains("complete") ? Color.mint : Color.white.opacity(0.9))
                    }
                    Spacer()
                }.font(.system(size: 16, design: .monospaced)).padding(18).frame(
                    maxWidth: .infinity, alignment: .leading
                ).background(Color.black.opacity(0.65))
            } else {
                HStack(spacing: 0) {
                    VStack(alignment: .leading, spacing: 18) {
                        Text("Notes").bold()
                        ForEach(["Projects", "Meetings", "Ideas", "Personal"], id: \.self) { s in
                            Label(s, systemImage: "folder").foregroundStyle(.yellow)
                        }
                        Spacer()
                    }.padding(16).frame(width: 148, alignment: .leading).background(.white.opacity(0.045))
                    Divider()
                    VStack(alignment: .leading, spacing: 15) {
                        Text("Design review").font(.title).bold()
                        Text("Things to try").font(.headline).foregroundStyle(.secondary)
                        ForEach(
                            ["Center each row", "Compare different widths", "Keep the focus ring visible"], id: \.self
                        ) { s in Label(s, systemImage: "circle").font(.body) }
                        Spacer()
                    }.padding(24).frame(maxWidth: .infinity, alignment: .leading)
                }
            }
        }.frame(width: width, height: 360).background(Color(white: 0.16)).foregroundStyle(.white).clipShape(
            RoundedRectangle(cornerRadius: 12))
    }
}
@main enum SwitcherChecks {
    @MainActor static func main() throws {
        _ = NSApplication.shared
        NSApp.appearance = NSAppearance(named: .darkAqua)
        PreferenceKeys.registerDefaults()
        if CommandLine.arguments.contains("stress") {
            stress()
            return
        }
        ShortcutChecks.run()
        precondition(SwitcherRules.defaults.count == 17)
        precondition(SwitcherRules.current.filter { $0.ignore == "2" }.count == 10)
        precondition(SwitcherRules.current.filter { $0.hide == "1" }.count == 4)
        precondition(SwitcherRules.current.filter { $0.hide == "2" }.count == 3)
        precondition(!AppCards.visible(bundle: "com.apple.finder", windowless: true))
        precondition(AppCards.visible(bundle: "com.apple.finder", windowless: false))
        precondition(!AppCards.visible(bundle: "com.McAfee.McAfeeSafariHost", windowless: false))
        precondition(AppCards.visible(bundle: "com.apple.mail", windowless: true))
        precondition(!UserDefaults.standard.bool(forKey: PreferenceKeys.oneWindowPerApp))
        precondition(UserDefaults.standard.bool(forKey: PreferenceKeys.showWindowlessApps))
        precondition(UserDefaults.standard.integer(forKey: PreferenceKeys.maxWindowsToShow) == 15)
        let specs: [(title: String, path: String, width: CGFloat)] = [
            ("Design review", "/System/Applications/Notes.app/Contents/Resources/AppIcon.icns", 570),
            ("Documents", "/System/Library/CoreServices/Finder.app/Contents/Resources/Finder.icns", 540),
            ("Settings", "/System/Applications/System Settings.app/Contents/Resources/SystemSettings.icns", 296),
            ("Terminal", "/System/Applications/Utilities/Terminal.app/Contents/Resources/Terminal.icns", 676),
            ("Music", "/System/Applications/Music.app/Contents/Resources/AppIcon.icns", 0),
            ("Mail", "/System/Applications/Mail.app/Contents/Resources/ApplicationIcon.icns", 0),
        ]
        var items: [WindowInfo] = []
        for (idx, s) in specs.enumerated() {
            let icon =
                NSImage(contentsOfFile: s.path)
                ?? NSWorkspace.shared.icon(forFile: s.path.components(separatedBy: "/Contents/")[0])
            let sample: NSImage?
            if idx == 1 {
                let renderer = ImageRenderer(content: SampleDocumentWindow().environment(\.colorScheme, .dark))
                renderer.scale = 2
                sample = renderer.nsImage
            } else if s.width > 0 {
                let renderer = ImageRenderer(
                    content: Example(title: s.title, width: s.width, kind: idx - 1).environment(\.colorScheme, .dark))
                renderer.scale = 2
                sample = renderer.nsImage
            } else {
                sample = nil
            }
            items.append(
                WindowInfo(
                    id: CGWindowID(idx), ownerPID: 1, title: s.title, appName: s.title,
                    bounds: CGRect(x: 0, y: 0, width: s.width, height: 360), layer: 0, isOnScreen: s.width > 0,
                    thumbnail: sample, appIcon: icon, isWindowless: s.width == 0))
        }
        precondition(AppCards.grouped(items, preferred: [1: 2]).map(\.id) == [2])
        precondition(AppCards.grouped(Array(items.prefix(2)), preferred: [1: 2]).map(\.id) == [0])
        precondition(CapturePriority.targets(in: items, visible: Set(items.map(\.id)), selectedIndex: 4).count == 4)
        precondition(
            SwitcherGrid.width(for: items[2], height: 110, useAppIcons: false)
                < SwitcherGrid.width(for: items[0], height: 110, useAppIcons: false))
        var ids = Set<CGWindowID>()
        let a = AppCards.placeholder(for: NSRunningApplication.current, inUse: &ids)
        let b = AppCards.placeholder(for: NSRunningApplication.current, inUse: &ids)
        precondition(a.id != b.id && ids.count == 2)
        let cache = ThumbnailCache()
        for i: UInt32 in 0..<55 {
            autoreleasepool {
                cache.storeImage(image(width: 640, height: 480), for: i)
                precondition(cache.cachedPixelBytes <= ThumbnailCache.maxCachedBytes)
            }
        }
        precondition(cache.image(for: 0) == nil && cache.image(for: 54) != nil && cache.image(for: 48) == nil)
        cache.retainImages(for: [])
        for i: UInt32 in 0..<55 { cache.storeImage(image(width: 64, height: 64), for: i) }
        precondition(cache.image(for: 38) == nil && cache.image(for: 39) != nil)
        cache.retainImages(for: [54])
        precondition(cache.image(for: 53) == nil && cache.image(for: 54) != nil)
        print("Rules, grouping, windowless cards and both cache limits passed.")
        for n in [4, 6, 13, 25] {
            let list = (0..<n).map { i -> WindowInfo in
                let w = items[i % items.count]
                return WindowInfo(
                    id: CGWindowID(i + 1), ownerPID: 1, title: w.title, appName: w.appName, bounds: w.bounds,
                    layer: 0, isOnScreen: w.isOnScreen, thumbnail: w.thumbnail, appIcon: w.appIcon,
                    isWindowless: w.isWindowless)
            }
            let width = SwitcherGrid.panelWidth(
                for: list, thumbnailSize: 200, availableWidth: n == 6 ? 880 : 1250, useAppIcons: false)
            let grid = SwitcherGrid(windows: list, thumbnailSize: 200, panelWidth: width, useAppIcons: false)
            let selected = n == 25 ? n - 1 : 1
            var result = WindowVisibility()
            let view = WindowSwitcherView(
                windows: list, selectedIndex: selected, matchingWindowCount: n, onSelect: { _ in }, searchQuery: "",
                onCloseWindow: nil, onMinimizeWindow: nil, panelWidth: width, availableHeight: 388)
            let host = NSHostingView(
                rootView: view.onPreferenceChange(WindowVisibilityPreference.self) { result = $0 })
            let panel = NSWindow(
                contentRect: CGRect(origin: .zero, size: host.fittingSize), styleMask: .borderless,
                backing: .buffered, defer: false)
            panel.isReleasedWhenClosed = false
            panel.contentView = host
            host.layoutSubtreeIfNeeded()
            // AppKit may need more than one layout pass to scroll to the selected row.
            let deadline = Date().addingTimeInterval(2)
            repeat {
                RunLoop.main.run(until: Date().addingTimeInterval(0.05))
            } while !result.visibleIDs.contains(list[selected].id) && Date() < deadline
            host.layoutSubtreeIfNeeded()
            print(n, width, grid.rows.map { $0.count }, result.visibleIDs.sorted(), result.viewport)
            precondition(result.visibleIDs.contains(list[selected].id))
            if n == 6 {
                precondition(grid.rows.map { $0.count } == [4, 2])
                guard
                    let rep = NSBitmapImageRep(
                        bitmapDataPlanes: nil, pixelsWide: Int(host.bounds.width) * 2,
                        pixelsHigh: Int(host.bounds.height) * 2, bitsPerSample: 8, samplesPerPixel: 4, hasAlpha: true,
                        isPlanar: false,
                        colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0)
                else { throw CocoaError(.fileWriteUnknown) }
                rep.size = host.bounds.size
                host.cacheDisplay(in: host.bounds, to: rep)
                guard let png = rep.representation(using: .png, properties: [:]) else {
                    throw CocoaError(.fileWriteUnknown)
                }
                try png.write(to: URL(fileURLWithPath: ".local/WindowSwitcher-v2.png"), options: .atomic)
                print("Saved .local/WindowSwitcher-v2.png")
            }
            panel.close()
        }
    }
    static func image(width: Int, height: Int) -> NSImage {
        let ctx = CGContext(
            data: nil, width: width, height: height, bitsPerComponent: 8, bytesPerRow: width * 4,
            space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
        ctx.setFillColor(red: 0.22, green: 0.38, blue: 0.52, alpha: 1)
        ctx.fill(CGRect(x: 0, y: 0, width: width, height: height))
        return NSImage(cgImage: ctx.makeImage()!, size: NSSize(width: width, height: height))
    }
    static func footprint() -> String {
        var info = task_vm_info_data_t()
        let count = mach_msg_type_number_t(MemoryLayout<task_vm_info_data_t>.size / MemoryLayout<integer_t>.size)
        var available = count
        let status = withUnsafeMutablePointer(to: &info) {
            $0.withMemoryRebound(to: integer_t.self, capacity: Int(count)) {
                task_info(mach_task_self_, task_flavor_t(TASK_VM_INFO), $0, &available)
            }
        }
        return status == KERN_SUCCESS ? String(format: "%.1f", Double(info.phys_footprint) / 1_048_576) : "unknown"
    }
    @MainActor static func stress() {
        let cache = ThumbnailCache()
        let icons = (0..<15).map { _ in image(width: 256, height: 256) }
        print("Test process before first panel with 15 icons (MiB)", footprint())
        for iteration in 1...40 {
            autoreleasepool {
                let items = (0..<15).map { i -> WindowInfo in
                    let width = [270, 330, 350, 400, 460][i % 5]
                    let iconOnly = i >= 12
                    let id = CGWindowID(iteration * 15 + i)
                    let thumbnail = iconOnly ? icons[i] : image(width: width, height: 220)
                    if !iconOnly { cache.storeImage(thumbnail, for: id) }
                    return WindowInfo(
                        id: id, ownerPID: pid_t(i + 1), title: "Window \(i+1)", appName: "Sample",
                        bounds: CGRect(x: 0, y: 0, width: width, height: 220), layer: 0, isOnScreen: !iconOnly,
                        thumbnail: thumbnail, appIcon: icons[i], isWindowless: iconOnly)
                }
                let view = WindowSwitcherView(
                    windows: items, selectedIndex: iteration % 15, matchingWindowCount: 15, onSelect: { _ in },
                    searchQuery: "", onCloseWindow: nil, onMinimizeWindow: nil, panelWidth: 1250, availableHeight: 700
                )
                let host = NSHostingView(rootView: view)
                let panel = NSWindow(
                    contentRect: CGRect(origin: .zero, size: host.fittingSize), styleMask: .borderless,
                    backing: .buffered, defer: false)
                panel.isReleasedWhenClosed = false
                panel.contentView = host
                host.layoutSubtreeIfNeeded()
                RunLoop.main.run(until: Date().addingTimeInterval(0.04))
                if [1, 10, 20, 30, 40].contains(iteration) {
                    print("Open", iteration, "MiB", footprint(), "cache", cache.cachedPixelBytes)
                }
                panel.contentView = nil
                panel.close()
            }
            RunLoop.main.run(until: Date().addingTimeInterval(0.035))
            if [1, 10, 20, 30, 40].contains(iteration) { print("Closed", iteration, "MiB", footprint()) }
        }
    }
}
