import Cocoa

// Exercise the event handler directly. No event tap is installed and no events are posted.
private final class CheckMonitor: KeyboardMonitor {
    var bypass = false
    override func shouldPassThroughShortcut() -> Bool { bypass }
}
enum ShortcutChecks {
    static func run() {
        let rules = SwitcherRules.defaults
        print("Bundled rules:", rules.count)
        precondition(rules.filter { $0.ignore == "2" }.count == 10)
        precondition(SwitcherRules.match("com.apple.finder", in: rules)?.hide == "2")
        precondition(SwitcherRules.match("com.parallels.desktop.console", in: rules)?.ignore == "2")
        precondition(SwitcherRules.match("org.example.unlisted", in: rules) == nil)
        for hide in ["0", "1", "2"] {
            for ignore in ["0", "1", "2"] {
                let rule = SwitcherRule(bundleIdentifier: "app", hide: hide, ignore: ignore)
                for fs in [false, true] {
                    precondition(rule.ignoresShortcut(fullscreen: fs) == (ignore == "1" || (ignore == "2" && fs)))
                }
            }
        }
        let mon = CheckMonitor()
        mon.bypass = true
        let event = CGEvent(keyboardEventSource: nil, virtualKey: 48, keyDown: true)!
        event.flags = [.maskCommand, .maskShift]
        precondition(mon.handleEvent(type: .keyDown, event: event)?.takeUnretainedValue() === event)
        mon.bypass = false
        event.flags = [.maskCommand]
        precondition(mon.handleEvent(type: .keyDown, event: event)?.takeUnretainedValue() === event)
        precondition(!mon.isShowingSwitcher)
        event.flags = []
        _ = mon.handleEvent(type: .flagsChanged, event: event)
        event.flags = [.maskCommand]
        precondition(mon.handleEvent(type: .keyDown, event: event) == nil)
        precondition(mon.isShowingSwitcher)
        print("PASS: exceptions, prefix, 18 combinations, native gesture, return to switcher")
    }
}
