import SwiftUI

struct AboutView: View {
    private var appVersion: String {
        Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "1.0"
    }

    var body: some View {
        VStack(spacing: 12) {
            Image(nsImage: NSApp.applicationIconImage)
                .resizable()
                .frame(width: 80, height: 80)
            VStack(spacing: 5) {
                Text("WindowSwitcher Clean")
                    .font(.system(size: 20, weight: .semibold))
                Text("Version \(appVersion)")
                    .font(.system(size: 12))
                    .foregroundStyle(.secondary)
            }
            Text("Independent fork of WindowSwitcher 1.1.2")
                .font(.system(size: 13))
                .foregroundStyle(.secondary)
                .padding(.vertical, 4)
            Divider().padding(.vertical, 4)
            ShortcutList(shortcuts: SwitcherShortcuts.essentials)
            Divider().padding(.vertical, 4)
            Text("Original app by Steven Harbron")
                .font(.system(size: 11))
                .foregroundStyle(.secondary)
            HStack(spacing: 16) {
                if let url = URL(string: "https://github.com/sharbron/WindowSwitcher") {
                    Link("Original project", destination: url)
                }
            }
            .font(.system(size: 11))
        }
        .padding(28)
        .frame(width: 380)
    }
}
