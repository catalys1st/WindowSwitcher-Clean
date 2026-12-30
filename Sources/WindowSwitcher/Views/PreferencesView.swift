import SwiftUI
import ServiceManagement
import ApplicationServices
import Combine
import os.log

/// The Settings window.
///
/// Laid out the way macOS settings windows are: a toolbar of tabs over grouped forms, rather
/// than one long scroll. Each tab is short enough to read without scrolling.
struct PreferencesView: View {
    /// The tab strip otherwise sits flush against the title bar with no breathing room.
    /// Added to the frame height as well, so tabs keep their full content area.
    private static let tabStripTopPadding: CGFloat = 12

    @State private var selection: SettingsTab = .general

    init(selection: SettingsTab = .general) {
        _selection = State(initialValue: selection)
    }

    var body: some View {
        TabView(selection: $selection) {
            GeneralSettingsTab()
                .tabItem { Label("General", systemImage: "gearshape") }
                .tag(SettingsTab.general)

            AppearanceSettingsTab()
                .tabItem { Label("Appearance", systemImage: "paintbrush") }
                .tag(SettingsTab.appearance)

            ExceptionSettingsTab()
                .tabItem { Label("Exceptions", systemImage: "line.3.horizontal.decrease.circle") }
                .tag(SettingsTab.exceptions)

            ShortcutsSettingsTab()
                .tabItem { Label("Shortcuts", systemImage: "command") }
                .tag(SettingsTab.shortcuts)

            PermissionsSettingsTab()
                .tabItem { Label("Permissions", systemImage: "lock.shield") }
                .tag(SettingsTab.permissions)
        }
        .padding(.top, Self.tabStripTopPadding)
        .toolbar { Button("Quit") { NSApp.terminate(nil) } }
        // The window follows this, so it grows and shrinks per tab like macOS settings do.
        .frame(
            width: SettingsTab.width,
            height: selection.contentHeight + Self.tabStripTopPadding
        )
    }
}

/// The Settings tabs, and how tall each one needs to be.
///
/// A `TabView` reports only its tab bar as its ideal height, so the height has to be stated.
/// These include the tab bar as well as the form. Appearance keeps all controls visible;
/// leave room for its largest sample card and the explanatory text beneath the controls.
enum SettingsTab: Hashable {
    case general
    case appearance
    case exceptions
    case shortcuts
    case permissions

    static let width: CGFloat = 664

    var contentHeight: CGFloat {
        switch self {
        case .general: return 555
        case .exceptions: return 484
        case .appearance: return 580
        case .shortcuts: return 650
        // Sized for the worst case, where neither permission is granted and both rows
        // show a button. Granted rows hide their button and simply leave slack.
        case .permissions: return 510
        }
    }
}

// MARK: - General

struct GeneralSettingsTab: View {
    @AppStorage("launchAtLogin") private var launchAtLogin: Bool = false
    @AppStorage("maxWindowsToShow") private var maxWindowsToShow: Double = 15
    @AppStorage("includeMinimizedWindows") private var includeMinimizedWindows = true
    @AppStorage(PreferenceKeys.showMenuBarIcon) private var showMenuBarIcon = false
    @AppStorage(PreferenceKeys.showWindowlessApps) private var showWindowlessApps = true
    @AppStorage(PreferenceKeys.oneWindowPerApp) private var oneWindowPerApp = false
    @AppStorage("includeOtherSpaces") private var includeOtherSpaces = true
    @AppStorage("switcherDisplay") private var switcherDisplay = SwitcherDisplay.activeWindow.rawValue

    private let logger = Logger(subsystem: "com.windowswitcher", category: "Preferences")

    var body: some View {
        Form {
            Section {
                Toggle("Launch at login", isOn: $launchAtLogin)
                    .onChange(of: launchAtLogin) { newValue in
                        setLaunchAtLogin(newValue)
                    }
                Toggle("Show menu bar icon", isOn: $showMenuBarIcon)
                    .onChange(of: showMenuBarIcon) { _ in
                        NotificationCenter.default.post(name: .switcherMenuBarIconChanged, object: nil)
                    }
            } footer: {
                SettingsFooter("To reopen settings with the icon hidden, open WindowSwitcher Clean again in Finder.")
            }

            Section {
                Toggle("Include minimized windows", isOn: $includeMinimizedWindows)
                Toggle("Include windows from other Spaces", isOn: $includeOtherSpaces)
                Toggle("Show apps with no open windows", isOn: $showWindowlessApps)
                Toggle("Show one window per app", isOn: $oneWindowPerApp)
            } footer: {
                SettingsFooter("Use Exceptions to hide individual apps or let them handle ⌘ Tab.")
            }

            Section {
                Picker("Show switcher on", selection: $switcherDisplay) {
                    ForEach(SwitcherDisplay.allCases) { display in
                        Text(display.title).tag(display.rawValue)
                    }
                }

                LabeledContent("Maximum entries") {
                    HStack(spacing: 12) {
                        Slider(value: $maxWindowsToShow, in: 5...50, step: 5)
                        Text("\(Int(maxWindowsToShow))")
                            .monospacedDigit()
                            .foregroundStyle(.secondary)
                            .frame(width: 28, alignment: .trailing)
                    }
                }
            }

            Section {
                HStack {
                    Spacer()
                    Button("Reset to Defaults", action: resetToDefaults)
                }
            }
        }
        .formStyle(.grouped)
        .onAppear(perform: syncLaunchAtLoginToggle)
        .onReceive(NotificationCenter.default.publisher(for: NSApplication.didBecomeActiveNotification)) { _ in
            syncLaunchAtLoginToggle()
        }
    }

    private func setLaunchAtLogin(_ enable: Bool) {
        do {
            if enable {
                if SMAppService.mainApp.status == .enabled {
                    logger.info("Launch at login already enabled")
                } else {
                    try SMAppService.mainApp.register()
                    logger.info("Launch at login enabled successfully")
                }
            } else {
                if SMAppService.mainApp.status == .enabled {
                    try SMAppService.mainApp.unregister()
                    logger.info("Launch at login disabled successfully")
                } else {
                    logger.info("Launch at login already disabled")
                }
            }
        } catch {
            logger.error("Failed to \(enable ? "enable" : "disable") launch at login: \(error.localizedDescription)")
            // Revert the toggle if the operation failed
            DispatchQueue.main.async {
                launchAtLogin = !enable
            }
        }
    }

    /// The toggle is only a cached copy of a system setting the user can change elsewhere.
    private func syncLaunchAtLoginToggle() {
        let registered = SMAppService.mainApp.status == .enabled
        if launchAtLogin != registered {
            launchAtLogin = registered
        }
    }

    private func resetToDefaults() {
        logger.info("Resetting preferences to defaults")

        for key in PreferenceKeys.all {
            UserDefaults.standard.removeObject(forKey: key)
        }

        // Write the defaults back so the bindings observing them update immediately.
        launchAtLogin = false
        maxWindowsToShow = 15
        includeMinimizedWindows = true
        showWindowlessApps = true
        oneWindowPerApp = false
        showMenuBarIcon = false
        includeOtherSpaces = true
        switcherDisplay = SwitcherDisplay.activeWindow.rawValue
        UserDefaults.standard.set(true, forKey: PreferenceKeys.showWindowTitles)
        UserDefaults.standard.set(200.0, forKey: PreferenceKeys.thumbnailSize)
        UserDefaults.standard.set(false, forKey: PreferenceKeys.useAppIcons)

        if SMAppService.mainApp.status == .enabled {
            do {
                try SMAppService.mainApp.unregister()
                logger.info("Launch at login disabled during reset")
            } catch {
                logger.error("Failed to disable launch at login during reset: \(error.localizedDescription)")
            }
        }
    }
}

// MARK: - Appearance

struct AppearanceSettingsTab: View {
    @AppStorage("useAppIcons") private var useAppIcons: Bool = false
    @AppStorage("showWindowTitles") private var showWindowTitles: Bool = true
    @AppStorage("thumbnailSize") private var thumbnailSize: Double = 200

    var body: some View {
        Form {
            Section {
                AppearancePreview(
                    thumbnailSize: thumbnailSize,
                    useAppIcons: useAppIcons,
                    showWindowTitles: showWindowTitles
                )
                    .frame(maxWidth: .infinity)
            }

            Section {
                Toggle("Use app icons instead of previews", isOn: $useAppIcons)
                Toggle("Show window titles", isOn: $showWindowTitles)
            } footer: {
                SettingsFooter("App icons are used automatically when Screen Recording access is off.")
            }

            Section {
                Picker("Preview size", selection: $thumbnailSize) {
                    Text("Small").tag(150.0)
                    Text("Medium").tag(200.0)
                    Text("Large").tag(275.0)
                    if ![150.0, 200.0, 275.0].contains(thumbnailSize) {
                        Text("Custom").tag(thumbnailSize)
                    }
                }
                .pickerStyle(.segmented)
                .disabled(useAppIcons)

                LabeledContent("Thumbnail size") {
                    HStack(spacing: 12) {
                        Slider(value: $thumbnailSize, in: 150...300, step: 25)
                        Text("\(Int(thumbnailSize)) pt")
                            .monospacedDigit()
                            .foregroundStyle(.secondary)
                            .frame(width: 52, alignment: .trailing)
                    }
                }
                .disabled(useAppIcons)
            } footer: {
                SettingsFooter(
                    useAppIcons
                        ? "Not used while app icons are shown instead of previews."
                        : "Choose a preset or fine-tune the preview size."
                )
            }
        }
        .formStyle(.grouped)
    }
}

// MARK: - Shortcuts

struct ShortcutsSettingsTab: View {
    var body: some View {
        Form {
            Section("Navigation") {
                ShortcutFormRows(shortcuts: SwitcherShortcuts.navigation)
            }

            Section("Search & Filter") {
                ShortcutFormRows(shortcuts: SwitcherShortcuts.search)
            }

            Section {
                ShortcutFormRows(shortcuts: SwitcherShortcuts.windowActions)
            } header: {
                Text("Window Actions")
            } footer: {
                SettingsFooter("Primary shortcuts (⌘Tab, ⌘⇧Tab, Esc) are fixed and cannot be customized.")
            }
        }
        .formStyle(.grouped)
    }
}

// MARK: - Permissions

struct PermissionsSettingsTab: View {
    @State private var isAccessibilityTrusted = false
    @State private var isScreenRecordingGranted = false
    @State private var requestedAccessibility = false
    @State private var requestedRecording = false
    @State private var restarting = false
    @State private var restartError: String?

    var body: some View {
        Form {
            Section {
                HStack(spacing: 14) {
                    Image(systemName: "macwindow.on.rectangle")
                        .font(.system(size: 32)).foregroundStyle(Color.accentColor)
                    VStack(alignment: .leading, spacing: 4) {
                        Text("Set up WindowSwitcher Clean").font(.title3.bold())
                        Text("In System Settings, select WindowSwitcher Clean for each permission you want to grant.")
                            .foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
                    }
                }.padding(.vertical, 6)
            }

            Section {
                PermissionStatusView(
                    title: PermissionName.accessibility(),
                    granted: isAccessibilityTrusted,
                    isRequired: true,
                    explanation: "Lets ⌘ Tab switch between windows and lets you close or minimize a window.",
                    buttonTitle: requestedAccessibility ? "Open Accessibility Settings" : "Request Access",
                    action: {
                        if requestedAccessibility { SettingsLinks.openAccessibility() }
                        else {
                            requestedAccessibility = true
                            SettingsLinks.requestAccessibility()
                        }
                        refresh()
                    }
                )
                PermissionStatusView(
                    title: "Screen Recording",
                    granted: isScreenRecordingGranted,
                    isRequired: false,
                    explanation: "Allows live previews. Skip this if you prefer app icons.",
                    buttonTitle: requestedRecording ? "Open Screen Recording Settings" : "Request Screen Recording",
                    action: {
                        if requestedRecording { SettingsLinks.openScreenRecording() }
                        else {
                            requestedRecording = true
                            _ = CGRequestScreenCaptureAccess()
                        }
                        refresh()
                    }
                )
            } footer: {
                SettingsFooter("If macOS asks, choose Quit & Reopen. If previews still don’t appear, restart WindowSwitcher Clean.")
            }

            Section {
                HStack {
                    Button("Check Again", action: refresh)
                    Button("Restart WindowSwitcher Clean", action: restart).disabled(restarting)
                    Spacer()
                    Button(isAccessibilityTrusted ? "Done" : "Set Up Later") {
                        NSApp.keyWindow?.performClose(nil)
                    }
                    .keyboardShortcut(.defaultAction)
                }
                if let restartError { Text(restartError).foregroundStyle(.red) }
            }
        }
        .formStyle(.grouped)
        .onAppear(perform: refresh)
        .onReceive(NotificationCenter.default.publisher(for: NSApplication.didBecomeActiveNotification)) { _ in
            refresh()
        }
    }

    private func refresh() {
        isAccessibilityTrusted = AXIsProcessTrusted()
        isScreenRecordingGranted = CGPreflightScreenCaptureAccess()
    }

    private func restart() {
        guard !restarting else { return }
        restarting = true
        restartError = nil
        let configuration = NSWorkspace.OpenConfiguration()
        configuration.createsNewApplicationInstance = true
        NSWorkspace.shared.openApplication(at: Bundle.main.bundleURL, configuration: configuration) { app, error in
            DispatchQueue.main.async {
                if let app, app.processIdentifier != ProcessInfo.processInfo.processIdentifier {
                    NSApp.terminate(nil)
                } else {
                    restarting = false
                    restartError = error?.localizedDescription ?? "Please quit the app and open it again from Finder."
                }
            }
        }
    }
}

// MARK: - Supporting Types

enum PreferenceKeys {
    static let showWindowlessApps = "showWindowlessApps"
    static let oneWindowPerApp = "oneWindowPerApp"
    static let showMenuBarIcon = "showMenuBarIcon"
    static let launchAtLogin = "launchAtLogin"
    static let showWindowTitles = "showWindowTitles"
    static let thumbnailSize = "thumbnailSize"
    static let maxWindowsToShow = "maxWindowsToShow"
    static let useAppIcons = "useAppIcons"
    static let includeMinimizedWindows = "includeMinimizedWindows"
    static let switcherDisplay = "switcherDisplay"
    /// Registered as true at launch (`registerDefaults`), so it is on unless turned off.
    static let includeOtherSpaces = "includeOtherSpaces"

    static func registerDefaults(in defaults: UserDefaults = .standard) {
        defaults.register(defaults: [
            includeOtherSpaces: true, includeMinimizedWindows: true, showWindowlessApps: true,
            oneWindowPerApp: false, showMenuBarIcon: false, thumbnailSize: 200.0,
            showWindowTitles: true, maxWindowsToShow: 15, useAppIcons: false
        ])
    }

    static let all = [
        launchAtLogin, showWindowTitles, thumbnailSize, maxWindowsToShow, useAppIcons,
        includeMinimizedWindows, switcherDisplay, includeOtherSpaces,
        showWindowlessApps, oneWindowPerApp, showMenuBarIcon
    ]
}

extension Notification.Name {
    static let switcherMenuBarIconChanged = Notification.Name("WindowSwitcherClean.menuBarIconChanged")
}

enum SettingsLinks {
    static func requestAccessibility() {
        guard !AXIsProcessTrusted() else { return }
        let key = kAXTrustedCheckOptionPrompt.takeUnretainedValue() as String
        _ = AXIsProcessTrustedWithOptions([key: true] as CFDictionary)
    }

    static func openAccessibility() {
        open("x-apple.systempreferences:com.apple.preference.security?Privacy_Accessibility")
    }

    static func openScreenRecording() {
        open("x-apple.systempreferences:com.apple.preference.security?Privacy_ScreenCapture")
    }

    private static func open(_ urlString: String) {
        guard let url = URL(string: urlString) else { return }
        NSWorkspace.shared.open(url)
    }
}

/// Explanatory text under a settings row.
struct SettingsFooter: View {
    let text: String

    init(_ text: String) {
        self.text = text
    }

    var body: some View {
        Text(text)
            .font(.caption)
            .foregroundStyle(.secondary)
            .fixedSize(horizontal: false, vertical: true)
    }
}

/// Shows whether a system permission is actually granted, rather than asserting it is.
struct PermissionStatusView: View {
    let title: String
    let granted: Bool
    /// Required permissions read as an error when missing; optional ones only as a suggestion.
    let isRequired: Bool
    let explanation: String
    let buttonTitle: String
    let action: () -> Void

    private var iconName: String {
        if granted { return "checkmark.circle.fill" }
        return isRequired ? "exclamationmark.triangle.fill" : "info.circle.fill"
    }

    private var iconColor: Color {
        if granted { return .green }
        return isRequired ? .red : .orange
    }

    private var statusText: String {
        if granted { return "Granted" }
        return isRequired ? "Required — not granted" : "Not granted"
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 6) {
                Image(systemName: iconName)
                    .foregroundStyle(iconColor)
                Text(title)
                    .fontWeight(.medium)
                Text(statusText)
                    .font(.caption)
                    .foregroundStyle(.secondary)
                Spacer()
            }

            SettingsFooter(explanation)

            // Nothing to do once it is granted.
            if !granted {
                Button(buttonTitle, action: action)
                    .padding(.top, 2)
            }
        }
        .padding(.vertical, 4)
    }
}
