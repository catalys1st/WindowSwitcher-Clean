import Cocoa
import ApplicationServices

/// Use AltTab's serialized values so rules are preserved even for apps that aren't installed.
struct SwitcherRule: Codable, Equatable {
    var bundleIdentifier: String
    var hide: String       // 0 never, 1 always, 2 only without a window
    var ignore: String     // 0 never, 1 always, 2 only in full screen

    func ignoresShortcut(fullscreen: Bool) -> Bool {
        ignore == "1" || (ignore == "2" && fullscreen)
    }
}

enum SwitcherRules {
    static let changed = Notification.Name("WindowSwitcherClean.rulesChanged")
    static let frontWindowChanged = Notification.Name("WindowSwitcherClean.frontWindowChanged")
    private static let key = "switcherExceptionRules.v2"
    static let defaults: [SwitcherRule] = {
        // A packaged app contains the file in Resources. During development SwiftPM
        // places its resource bundle beside the executable or the test bundle.
        // Resolve both at runtime so distributed binaries contain no build path.
        let main = Bundle.main
        var url = main.url(forResource: "DefaultRules", withExtension: "json")
        if url == nil {
            let bundleName = "WindowSwitcher_WindowSwitcher.bundle"
            let locations = [main.bundleURL, main.executableURL?.deletingLastPathComponent(),
                             Bundle(for: ShortcutPassThrough.self).bundleURL.deletingLastPathComponent()]
            for base in locations.compactMap({ $0 }) {
                if let resource = Bundle(url: base.appendingPathComponent(bundleName))?
                    .url(forResource: "DefaultRules", withExtension: "json") {
                    url = resource
                    break
                }
            }
        }
        guard let url, let data = try? Data(contentsOf: url),
              let rules = try? JSONDecoder().decode([SwitcherRule].self, from: data) else { return [] }
        return rules
    }()

    private static let lock = NSLock()
    private static var cached: [SwitcherRule] = {
        if let saved = UserDefaults.standard.data(forKey: key),
           let decoded = try? JSONDecoder().decode([SwitcherRule].self, from: saved) {
            return decoded
        }
        return defaults
    }()

    static var current: [SwitcherRule] {
        get {
            lock.lock()
            defer { lock.unlock() }
            return cached
        }
        set {
            guard let encoded = try? JSONEncoder().encode(newValue) else { return }
            lock.lock()
            cached = newValue
            lock.unlock()
            UserDefaults.standard.set(encoded, forKey: key)
            NotificationCenter.default.post(name: changed, object: nil)
        }
    }

    /// Match prefixes such as com.parallels. and let an explicit, more specific entry win.
    static func match(_ bundleID: String, in rules: [SwitcherRule]) -> SwitcherRule? {
        guard !bundleID.isEmpty else { return nil }
        var best: SwitcherRule?
        for rule in rules where !rule.bundleIdentifier.isEmpty && bundleID.hasPrefix(rule.bundleIdentifier) {
            if rule.bundleIdentifier.count > (best?.bundleIdentifier.count ?? 0) { best = rule }
        }
        return best
    }

    static func rule(for bundleID: String) -> SwitcherRule? {
        match(bundleID, in: current)
    }
}

/// The event tap reads one cached Boolean. App/Space changes invalidate the cache on
/// the main queue. Only a matching full-screen rule triggers out-of-process AX work.
final class ShortcutPassThrough {
    private let lock = NSLock()
    private var bypass = false
    private var wantsRefresh = false
    private let queryQueue = DispatchQueue(label: "local.WindowSwitcherClean.fullScreen", qos: .userInitiated)
    private var tokens: [(NotificationCenter, NSObjectProtocol)] = []
    private var generation = 0
    private var trackedPID: pid_t?
    private var pendingQuery: DispatchWorkItem?

    var shouldBypass: Bool {
        lock.lock()
        defer { lock.unlock() }
        return bypass
    }

    /// Called on the tap thread. Don't query AX or touch NSWorkspace from there.
    func commandPressed() {
        lock.lock()
        let refresh = wantsRefresh
        lock.unlock()
        if refresh {
            DispatchQueue.main.async { [weak self] in self?.refresh() }
        }
    }

    private func setPolicy(_ shouldBypass: Bool, watch: Bool) {
        lock.lock()
        bypass = shouldBypass
        wantsRefresh = watch
        lock.unlock()
    }

    // Monitor lifetime is managed on the main thread by KeyboardMonitor.
    func start() {
        guard tokens.isEmpty else { return }
        let workspace = NSWorkspace.shared.notificationCenter
        let events: [(NotificationCenter, Notification.Name)] = [
            (workspace, NSWorkspace.didActivateApplicationNotification),
            (workspace, NSWorkspace.activeSpaceDidChangeNotification),
            (.default, NSApplication.didChangeScreenParametersNotification),
            (.default, SwitcherRules.changed),
            (.default, SwitcherRules.frontWindowChanged)
        ]
        for (center, name) in events {
            let token = center.addObserver(forName: name, object: nil, queue: .main) { [weak self] _ in
                self?.refresh()
            }
            tokens.append((center, token))
        }
        refresh()
    }

    func stop() {
        generation &+= 1
        pendingQuery?.cancel()
        pendingQuery = nil
        for (center, token) in tokens { center.removeObserver(token) }
        tokens.removeAll()
        trackedPID = nil
        setPolicy(false, watch: false)
    }

    private func refresh() {
        guard !tokens.isEmpty else { return }
        generation &+= 1
        let request = generation
        pendingQuery?.cancel()
        pendingQuery = nil
        guard let app = NSWorkspace.shared.frontmostApplication,
              let bundleID = app.bundleIdentifier,
              let rule = SwitcherRules.rule(for: bundleID) else {
            trackedPID = nil
            setPolicy(false, watch: false)
            return
        }
        guard rule.ignore == "2" else {
            trackedPID = nil
            setPolicy(rule.ignoresShortcut(fullscreen: false), watch: false)
            return
        }
        let pid = app.processIdentifier
        if trackedPID != pid { setPolicy(false, watch: true) }
        trackedPID = pid
        let task = DispatchWorkItem { [weak self] in
            let isFullScreen = Self.fullscreen(pid: pid)
            DispatchQueue.main.async { [weak self] in
                guard let self, self.generation == request, self.trackedPID == pid else { return }
                self.pendingQuery = nil
                self.setPolicy(rule.ignoresShortcut(fullscreen: isFullScreen), watch: true)
            }
        }
        pendingQuery = task
        queryQueue.async(execute: task)
    }

    private static func fullscreen(pid: pid_t) -> Bool {
        let app = AXUIElementCreateApplication(pid)
        AXUIElementSetMessagingTimeout(app, 0.12)
        var focused: CFTypeRef?
        guard AXUIElementCopyAttributeValue(app, kAXFocusedWindowAttribute as CFString, &focused) == .success,
              let focused, CFGetTypeID(focused) == AXUIElementGetTypeID() else { return false }
        let window = focused as! AXUIElement
        AXUIElementSetMessagingTimeout(window, 0.12)
        var value: CFTypeRef?
        guard AXUIElementCopyAttributeValue(window, "AXFullScreen" as CFString, &value) == .success else {
            return false
        }
        return value as? Bool == true
    }

    deinit { stop() }
}
