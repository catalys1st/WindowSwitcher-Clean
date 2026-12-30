import Cocoa
import os.log

/// Captures window preview images and retains a bounded set of recent previews.
///
/// Split out of `WindowManager` so the capture pipeline — screen captures, the refresh timer
/// and cancellation — sits behind a small surface instead of being interleaved with window
/// enumeration and activation. Captures are sized by `ScreenCaptureService.maxPixelSize`.
///
/// Previews come from two sources: a live pass while the switcher is open, and a background
/// capture of each window as it loses focus, so the likeliest targets are recent on open.
final class ThumbnailCache {
    /// Enough to fill a viewport quickly without flooding the window server.
    static let defaultMaxConcurrentCaptures = 3

    private let refreshInterval: TimeInterval
    private let maxConcurrentCaptures: Int

    private let logger = Logger(subsystem: "com.windowswitcher", category: "ThumbnailCache")

    /// Published on the main thread, read during window enumeration.
    private var images: [CGWindowID: NSImage] = [:]
    private let imagesLock = NSLock()
    static let maxCachedBytes = 8 * 1024 * 1024
    static let maxCachedCount = 16
    private var storageOrder: [(id: CGWindowID, bytes: Int)] = []
    private var backgroundInFlight = false

    var cachedPixelBytes: Int {
        imagesLock.lock()
        defer { imagesLock.unlock() }
        return storageOrder.reduce(0) { $0 + $1.bytes }
    }

    // Refresh lifecycle and callbacks are main-thread confined. Captures run a few at a time,
    // started in `windowsToCapture` order, which callers set to nearest-the-selection first.
    private var refreshTimer: Timer?
    private var refreshInFlight = false
    private var windowsToCapture: [WindowInfo] = []
    private var onUpdate: (([CGWindowID: NSImage]) -> Void)?
    private let captureService = ScreenCaptureService()
    private var captureTask: Task<Void, Never>?
    private let generationLock = NSLock()
    private var generation = 0
    private let captureImage: ((WindowInfo) async -> NSImage?)?
    private let userDefaults: UserDefaults

    init(
        userDefaults: UserDefaults = .standard,
        refreshInterval: TimeInterval = 1.0,
        maxConcurrentCaptures: Int = ThumbnailCache.defaultMaxConcurrentCaptures,
        captureImage: ((WindowInfo) async -> NSImage?)? = nil
    ) {
        self.userDefaults = userDefaults
        self.refreshInterval = refreshInterval
        self.maxConcurrentCaptures = max(1, maxConcurrentCaptures)
        self.captureImage = captureImage
    }

    deinit {
        // Do NOT touch `self` here: forming a weak reference to a deallocating object traps.
        // Capture the timer itself and invalidate it on the run loop that scheduled it.
        if let timer = refreshTimer {
            DispatchQueue.main.async { timer.invalidate() }
        }
    }

    // MARK: - Cache Access

    func image(for windowID: CGWindowID) -> NSImage? {
        imagesLock.lock()
        defer { imagesLock.unlock() }
        return images[windowID]
    }

    /// A small FIFO ordered by the latest successful capture. Budget decoded pixels,
    /// not the compressed size. Active cards may separately own their visible images.
    func storeImage(_ image: NSImage, for id: CGWindowID) {
        let bytes = image.representations.reduce(0) { sum, rep in
            let stride = (rep as? NSBitmapImageRep)?.bytesPerRow ?? 0
            return sum + max(stride, max(0, rep.pixelsWide) * 4) * max(0, rep.pixelsHigh)
        }
        guard bytes <= Self.maxCachedBytes else { return }
        imagesLock.lock()
        defer { imagesLock.unlock() }
        storageOrder.removeAll { $0.id == id }
        storageOrder.append((id, bytes))
        images[id] = image
        var total = storageOrder.reduce(0) { $0 + $1.bytes }
        while total > Self.maxCachedBytes || storageOrder.count > Self.maxCachedCount {
            let oldest = storageOrder.removeFirst()
            total -= oldest.bytes
            images.removeValue(forKey: oldest.id)
        }
    }

    /// Drops previews of windows that no longer exist. Called with each fresh enumeration, not
    /// on open: previews captured in the background must survive until the switcher shows them.
    func retainImages(for ids: Set<CGWindowID>) {
        imagesLock.lock()
        storageOrder.removeAll { !ids.contains($0.id) }
        images = images.filter { ids.contains($0.key) }
        imagesLock.unlock()
    }

    // MARK: - Background Capture

    /// Captures one window outside a switcher session — typically the one just left behind.
    /// Only real screen captures are stored; an icon stand-in would overwrite a good preview.
    func captureInBackground(_ window: WindowInfo) {
        guard !window.isWindowless, !window.isMinimized, !window.isOnOtherSpace, !userDefaults.bool(forKey: "useAppIcons") else { return }
        Task { @MainActor [weak self] in
            guard let self, self.refreshTimer == nil, !self.backgroundInFlight else { return }
            self.backgroundInFlight = true
            defer { self.backgroundInFlight = false }
            let token = self.currentGeneration()
            let image: NSImage?
            if let captureImage = self.captureImage {
                image = await captureImage(window)
            } else {
                image = await self.captureService.capture(window)
            }
            // A live pass owns the cache while the switcher is open, and it is fresher.
            guard let image, self.refreshTimer == nil, token == self.currentGeneration() else { return }
            self.storeImage(image, for: window.id)
        }
    }

    /// Warms the capture pipeline when a Cmd+Tab looks imminent.
    func prewarm() {
        guard !userDefaults.bool(forKey: "useAppIcons") else { return }
        let service = captureService
        Task { await service.prewarm() }
    }

    // MARK: - Periodic Refresh

    private func captureTargets(_ windows: [WindowInfo]) -> [WindowInfo] {
        windows.compactMap { item in
            guard !item.isWindowless else { return nil }
            var target = item
            target.thumbnail = nil
            target.accessibilityElement = nil
            return target
        }
    }

    func startPeriodicRefresh(
        windows: [WindowInfo],
        onUpdate: @escaping ([CGWindowID: NSImage]) -> Void
    ) {
        precondition(Thread.isMainThread)
        stopPeriodicRefresh()
        windowsToCapture = captureTargets(windows)
        self.onUpdate = onUpdate
        let timer = Timer(timeInterval: refreshInterval, repeats: true) { [weak self] _ in
            self?.refresh()
        }
        refreshTimer = timer
        RunLoop.main.add(timer, forMode: .common)
        refresh()
    }

    func stopPeriodicRefresh() {
        precondition(Thread.isMainThread)
        generationLock.lock()
        generation += 1
        generationLock.unlock()
        captureTask?.cancel()
        refreshTimer?.invalidate()
        refreshTimer = nil
        onUpdate = nil
        windowsToCapture = []
    }

    private func currentGeneration() -> Int {
        generationLock.lock()
        defer { generationLock.unlock() }
        return generation
    }

    /// Called when scrolling or filtering changes the actual cards in the viewport.
    /// A new order alone (the selection moved) applies from the next pass without restarting.
    func updateWindows(_ windows: [WindowInfo]) {
        precondition(Thread.isMainThread)
        let sameTargets = Set(windows.map(\.id)) == Set(windowsToCapture.map(\.id))
        windowsToCapture = captureTargets(windows)
        guard !sameTargets else { return }
        generationLock.lock()
        generation += 1
        generationLock.unlock()
        captureTask?.cancel()
        refresh()
    }

    private func refresh() {
        guard refreshTimer != nil, !refreshInFlight, !windowsToCapture.isEmpty else { return }
        refreshInFlight = true
        let token = currentGeneration()
        let snapshot = windowsToCapture
        let width = maxConcurrentCaptures
        captureTask = Task { @MainActor [weak self] in
            guard let self else { return }
            await withTaskGroup(of: CaptureResult.self) { group in
                var pending = snapshot[...]
                func startNext() {
                    guard let window = pending.popFirst() else { return }
                    group.addTask { @MainActor [weak self] in
                        guard let self else { return CaptureResult(id: window.id, image: nil) }
                        if let captureImage = self.captureImage {
                            return CaptureResult(id: window.id, image: await captureImage(window))
                        }
                        return CaptureResult(id: window.id, image: await self.capture(window))
                    }
                }
                for _ in 0..<width { startNext() }
                for await result in group {
                    let id = result.id, thumbnail = result.image
                    guard !Task.isCancelled, self.currentGeneration() == token else {
                        group.cancelAll()
                        break
                    }
                    if let thumbnail, self.refreshTimer != nil {
                        self.storeImage(thumbnail, for: id)
                        self.onUpdate?([id: thumbnail])
                    }
                    startNext()
                }
            }
            self.refreshInFlight = false
            self.captureTask = nil
            if self.currentGeneration() != token { self.refresh() }
        }
    }

    // MARK: - Capture

    /// A finished capture, passed out of the task group. `NSImage` is only `Sendable` from
    /// macOS 14; these images are created once and never mutated, and every child task and the
    /// consumer run on the main actor, so no image is ever shared across threads concurrently.
    private struct CaptureResult: @unchecked Sendable {
        let id: CGWindowID
        let image: NSImage?
    }

    func capture(_ window: WindowInfo) async -> NSImage? {
        if userDefaults.bool(forKey: "useAppIcons") || window.isMinimized || window.isWindowless {
            return Self.appIcon(for: window)
        }
        return await captureService.capture(window) ?? Self.appIcon(for: window)
    }

    // MARK: - App Icons

    /// The preview stand-in when captures are unavailable or the user prefers icons.
    static func appIcon(for window: WindowInfo) -> NSImage? {
        if let icon = window.appIcon {
            return icon
        }

        if let app = NSRunningApplication(processIdentifier: window.ownerPID), let icon = SmallAppIcons.icon(for: app) {
            return icon
        }

        return NSImage(systemSymbolName: "app.dashed", accessibilityDescription: "App")
    }
}
