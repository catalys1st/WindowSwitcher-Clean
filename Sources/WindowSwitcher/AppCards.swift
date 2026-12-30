import Cocoa
import ApplicationServices

/// The switcher keeps one entry per real window, followed by eligible running
/// applications. A missing screenshot is never evidence that an app has no windows.
enum AppCards {
    /// Input is in focus order. Filter before picking a representative so a search
    /// can still find a document that wasn't initially on top.
    static func grouped(_ list: [WindowInfo], preferred: [pid_t: CGWindowID]) -> [WindowInfo] {
        let present = Set(list.map(\.id))
        var seen = Set<String>()
        var chosen: [String: WindowInfo] = [:]
        var order: [String] = []
        for item in list {
            let key = item.ownerBundleID ?? "pid:\(item.ownerPID)"
            if seen.insert(key).inserted {
                order.append(key)
                chosen[key] = item
            }
            if let target = preferred[item.ownerPID], present.contains(target), item.id == target,
               chosen[key]?.ownerPID == item.ownerPID {
                chosen[key] = item
            }
        }
        return order.compactMap { chosen[$0] }
    }

    static func visible(bundle: String, windowless: Bool) -> Bool {
        switch SwitcherRules.rule(for: bundle)?.hide {
        case "1": return false
        case "2": return !windowless
        default: return true
        }
    }

    static func placeholder(for app: NSRunningApplication, inUse: inout Set<CGWindowID>) -> WindowInfo {
        var id = 0x80000000 | UInt32(bitPattern: app.processIdentifier)
        while inUse.contains(id) { id &+= 1 }
        inUse.insert(id)
        let icon = SmallAppIcons.icon(for: app)
        let name = app.localizedName ?? app.bundleURL?.deletingPathExtension().lastPathComponent ?? "Application"
        return WindowInfo(id: id, ownerPID: app.processIdentifier, title: name, appName: name, bounds: .zero,
                          layer: 0, isOnScreen: false, thumbnail: icon, appIcon: icon,
                          isWindowless: true, ownerBundleID: app.bundleIdentifier)
    }

    static func appsWithoutWindows(excluding pids: Set<pid_t>, realWindows: [WindowInfo],
                                   recent: [pid_t]) -> [WindowInfo] {
        var reserved = Set(realWindows.map(\.id))
        var cards: [WindowInfo] = []
        for app in NSWorkspace.shared.runningApplications {
            let pid = app.processIdentifier
            guard app.activationPolicy == .regular, !app.isTerminated, app.isFinishedLaunching,
                  pid > 0, pid != ProcessInfo.processInfo.processIdentifier, !pids.contains(pid),
                  visible(bundle: app.bundleIdentifier ?? "", windowless: true) else { continue }
            cards.append(placeholder(for: app, inUse: &reserved))
        }
        return cards.sorted {
            let a = recent.firstIndex(of: $0.ownerPID) ?? Int.max
            let b = recent.firstIndex(of: $1.ownerPID) ?? Int.max
            if a != b { return a < b }
            return $0.appName.localizedStandardCompare($1.appName) == .orderedAscending
        }
    }

    static func activate(_ window: WindowInfo, app: NSRunningApplication) -> Bool {
        guard window.isWindowless, !app.isTerminated, window.ownerBundleID == app.bundleIdentifier else { return false }
        guard let url = app.bundleURL else { return WindowActivation.activateApplication(app) }
        // Same reopen event as clicking the Dock. The running app decides whether to open a new window.
        let config = NSWorkspace.OpenConfiguration()
        config.activates = true
        config.createsNewApplicationInstance = false
        config.addsToRecentItems = false
        config.promptsUserIfNeeded = false
        NSWorkspace.shared.openApplication(at: url, configuration: config) { result, _ in
            if result == nil { DispatchQueue.main.async { _ = WindowActivation.activateApplication(app) } }
        }
        return true
    }
}

/// Render the representation we need once. Holding app.icon itself can retain a
/// full 1024-pixel image for each application. Keep an upper bound on cached copies.
enum SmallAppIcons {
    private static let icons: NSCache<NSString, NSImage> = {
        let cache = NSCache<NSString, NSImage>()
        cache.countLimit = 24
        cache.totalCostLimit = 4 * 1024 * 1024
        return cache
    }()

    static func icon(for app: NSRunningApplication) -> NSImage? {
        let key = "\(app.bundleIdentifier ?? ""):\(app.processIdentifier)" as NSString
        if let saved = icons.object(forKey: key) { return saved }
        return autoreleasepool {
            guard let source = app.icon, let result = rasterize(source, pixels: 256) else { return nil }
            icons.setObject(result, forKey: key, cost: 256 * 256 * 4)
            return result
        }
    }

    static func rasterize(_ source: NSImage, pixels size: Int) -> NSImage? {
        guard let bitmap = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: size, pixelsHigh: size,
              bitsPerSample: 8, samplesPerPixel: 4, hasAlpha: true, isPlanar: false,
              colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0),
              let context = NSGraphicsContext(bitmapImageRep: bitmap) else { return nil }
        NSGraphicsContext.saveGraphicsState()
        defer { NSGraphicsContext.restoreGraphicsState() }
        NSGraphicsContext.current = context
        context.imageInterpolation = .high
        source.draw(in: NSRect(x: 0, y: 0, width: size, height: size), from: .zero, operation: .copy, fraction: 1)
        let result = NSImage(size: bitmap.size)
        result.addRepresentation(bitmap)
        return result
    }
}
