import SwiftUI
import UniformTypeIdentifiers

/// Only settings resolve app names. Keep uninstalled apps and bundle prefixes intact.
struct ExceptionSettingsTab: View {
    @State private var rules = SwitcherRules.current
    @State private var selectedID: String?
    @State private var appNames: [String: String] = [:]
    @State private var appIcons: [String: NSImage] = [:]
    @State private var addingID = false
    @State private var confirmingReset = false
    @State private var pickerError: String?

    var body: some View {
        HStack(spacing: 0) {
            VStack(spacing: 0) {
                List(selection: $selectedID) {
                    ForEach(rules, id: \.bundleIdentifier) { item in
                        HStack(spacing: 8) {
                            icon(item.bundleIdentifier, size: 29)
                            VStack(alignment: .leading, spacing: 2) {
                                Text(appNames[item.bundleIdentifier] ?? item.bundleIdentifier)
                                    .lineLimit(1).truncationMode(.head)
                                Text(summary(item))
                                    .lineLimit(1).font(.caption).foregroundStyle(.secondary)
                            }
                        }
                        .padding(.vertical, 3)
                        .tag(item.bundleIdentifier)
                        .help(item.bundleIdentifier)
                    }
                }
                .listStyle(.sidebar)
                Divider()
                HStack(spacing: 12) {
                    Menu {
                        Button("Choose an App…", action: chooseApp)
                        Button("Enter Bundle ID…") { addingID = true }
                    } label: {
                        Image(systemName: "plus").frame(width: 20, height: 18)
                    }
                    .menuStyle(.borderlessButton)
                    .fixedSize()
                    .accessibilityLabel("Add exception")
                    Button(action: removeSelected) { Image(systemName: "minus") }
                        .buttonStyle(.borderless)
                        .disabled(selectedID == nil)
                        .accessibilityLabel("Remove exception")
                    Spacer()
                    Button("Restore Defaults…") { confirmingReset = true }
                        .controlSize(.small)
                        .disabled(rules == SwitcherRules.defaults)
                }.padding(10)
            }.frame(width: 232)

            Divider()
            if let selectedID, let item = rules.first(where: { $0.bundleIdentifier == selectedID }) {
                detail(item)
            } else {
                VStack(spacing: 12) {
                    Image(systemName: "square.stack.3d.up").font(.largeTitle)
                    Text("Select an app, or add one with +.")
                }.foregroundStyle(.secondary).frame(maxWidth: .infinity, maxHeight: .infinity)
            }
        }
        .padding(.top, 8)
        .onAppear {
            refreshAppNames()
            if selectedID == nil { selectedID = rules.first?.bundleIdentifier }
        }
        .alert("Restore the original exceptions?", isPresented: $confirmingReset) {
            Button("Cancel", role: .cancel) {}
            Button("Restore", role: .destructive) {
                rules = SwitcherRules.defaults
                SwitcherRules.current = rules
                selectedID = rules.first?.bundleIdentifier
                refreshAppNames()
            }
        } message: {
            Text("This replaces your edits with the default exceptions for WindowSwitcher Clean.")
        }
        .alert("Couldn’t add this app", isPresented: Binding(
            get: { pickerError != nil }, set: { if !$0 { pickerError = nil } }
        )) {
            Button("OK", role: .cancel) {}
        } message: { Text(pickerError ?? "") }
        .sheet(isPresented: $addingID) { BundleIDEntry(onAdd: add) }
    }

    private func icon(_ id: String, size: CGFloat) -> some View {
        Group {
            if let image = appIcons[id] {
                Image(nsImage: image).resizable().interpolation(.high)
            } else {
                Image(systemName: "doc.fill").font(.system(size: size * 0.72))
                    .foregroundStyle(.secondary)
            }
        }.frame(width: size, height: size).accessibilityHidden(true)
    }

    private func detail(_ rule: SwitcherRule) -> some View {
        let id = rule.bundleIdentifier
        return Form {
            Section {
                HStack(spacing: 12) {
                    icon(id, size: 46)
                    VStack(alignment: .leading, spacing: 6) {
                        Text(appNames[id] ?? "Bundle ID").font(.title3.bold())
                        Text(id).font(.system(.callout, design: .monospaced))
                            .textSelection(.enabled).fixedSize(horizontal: false, vertical: true)
                    }
                }.padding(.vertical, 4)
            }
            Section {
                Picker("Hide windows", selection: value(id, \.hide)) {
                    Text("Don’t hide").tag("0")
                    Text("Always").tag("1")
                    Text("When no open window").tag("2")
                }
            } footer: {
                SettingsFooter("Choose when to omit this app from the switcher. The general settings still apply.")
            }
            Section {
                Picker("Ignore shortcuts", selection: value(id, \.ignore)) {
                    Text("Never").tag("0")
                    Text("Always").tag("1")
                    Text("When fullscreen").tag("2")
                }
            } footer: {
                SettingsFooter("Let the active app or macOS handle ⌘ Tab. This is useful for remote desktops and virtual machines.")
            }
        }.formStyle(.grouped)
    }

    private func value(_ id: String, _ key: WritableKeyPath<SwitcherRule, String>) -> Binding<String> {
        Binding {
            rules.first { $0.bundleIdentifier == id }?[keyPath: key] ?? "0"
        } set: { newValue in
            guard let index = rules.firstIndex(where: { $0.bundleIdentifier == id }) else { return }
            rules[index][keyPath: key] = newValue
            SwitcherRules.current = rules
        }
    }

    private func refreshAppNames() {
        var names = [String: String]()
        var icons = [String: NSImage]()
        for rule in rules {
            let id = rule.bundleIdentifier
            if let url = NSWorkspace.shared.urlForApplication(withBundleIdentifier: id) {
                names[id] = url.deletingPathExtension().lastPathComponent
                icons[id] = appIcons[id] ?? autoreleasepool {
                    SmallAppIcons.rasterize(NSWorkspace.shared.icon(forFile: url.path), pixels: 96)
                }
            }
        }
        appNames = names
        appIcons = icons
    }

    private func summary(_ item: SwitcherRule) -> String {
        let hide = item.hide == "1" ? "Always hide" : (item.hide == "2" ? "Hide if windowless" : nil)
        let ignore = item.ignore == "1" ? "Ignore shortcuts" : (item.ignore == "2" ? "Ignore in fullscreen" : nil)
        let parts = [hide, ignore].compactMap { $0 }
        return parts.isEmpty ? "Standard behavior" : parts.joined(separator: " · ")
    }

    private func chooseApp() {
        let panel = NSOpenPanel()
        panel.allowedContentTypes = [.applicationBundle]
        panel.directoryURL = URL(fileURLWithPath: "/Applications", isDirectory: true)
        panel.allowsMultipleSelection = false
        panel.canChooseDirectories = false
        panel.prompt = "Choose"
        guard panel.runModal() == .OK, let url = panel.url else { return }
        guard let id = Bundle(url: url)?.bundleIdentifier, !id.isEmpty else {
            pickerError = "Choose an app with a bundle identifier, or enter the ID directly."
            return
        }
        add(id)
    }

    private func add(_ id: String) {
        if !rules.contains(where: { $0.bundleIdentifier == id }) {
            rules.insert(SwitcherRule(bundleIdentifier: id, hide: "0", ignore: "0"), at: 0)
            SwitcherRules.current = rules
            refreshAppNames()
        }
        selectedID = id
    }

    private func removeSelected() {
        guard let id = selectedID, let index = rules.firstIndex(where: { $0.bundleIdentifier == id }) else { return }
        rules.remove(at: index)
        SwitcherRules.current = rules
        selectedID = rules.isEmpty ? nil : rules[min(index, rules.count - 1)].bundleIdentifier
    }
}

private struct BundleIDEntry: View {
    let onAdd: (String) -> Void
    @State private var input = ""
    @Environment(\.dismiss) private var dismiss

    private var id: String { input.trimmingCharacters(in: .whitespacesAndNewlines) }
    private var valid: Bool {
        id.contains(".") && !id.hasPrefix(".") && !id.contains("..") &&
            id.allSatisfy { $0.isASCII && ($0.isLetter || $0.isNumber || $0 == "-" || $0 == ".") }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            Text("Add a bundle ID").font(.headline)
            TextField("com.example.app", text: $input)
            SettingsFooter("Rules match IDs starting with this text. The longest matching rule wins.")
            HStack {
                Spacer()
                Button("Cancel") { dismiss() }.keyboardShortcut(.cancelAction)
                Button("Add") { onAdd(id); dismiss() }.keyboardShortcut(.defaultAction).disabled(!valid)
            }
        }.padding(20).frame(width: 390)
    }
}
