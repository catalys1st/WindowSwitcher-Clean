import XCTest
import Cocoa
@testable import WindowSwitcher

private final class RuleTestMonitor: KeyboardMonitor {
    var bypass = false
    override func shouldPassThroughShortcut() -> Bool { bypass }
}

final class SwitcherRulesTests: XCTestCase {
    func testDefaultRulesMatchOnlyExpectedBundles() {
        let rules = SwitcherRules.defaults
        XCTAssertEqual(rules.count, 17)
        XCTAssertEqual(Set(rules.map(\.bundleIdentifier)).count, 17)
        XCTAssertEqual(rules.filter { $0.hide == "1" }.count, 4)
        XCTAssertEqual(rules.filter { $0.hide == "2" }.count, 3)
        XCTAssertEqual(rules.filter { $0.ignore == "2" }.count, 10)
        XCTAssertEqual(SwitcherRules.match("com.apple.finder", in: rules)?.hide, "2")
        XCTAssertEqual(SwitcherRules.match("com.parallels.desktop.console", in: rules)?.ignore, "2")
        XCTAssertNil(SwitcherRules.match("org.example.unlisted", in: rules))
    }

    func testSpecificOverridesPrefixAndEmptyRulesNeverMatch() {
        let prefix = SwitcherRule(bundleIdentifier: "com.parallels.", hide: "0", ignore: "2")
        let app = SwitcherRule(bundleIdentifier: "com.parallels.desktop", hide: "2", ignore: "0")
        let empty = SwitcherRule(bundleIdentifier: "", hide: "1", ignore: "1")
        for rules in [[empty, prefix, app], [app, prefix, empty]] {
            XCTAssertEqual(SwitcherRules.match("com.parallels.desktop", in: rules), app)
            XCTAssertEqual(SwitcherRules.match("com.parallels.vm", in: rules), prefix)
            XCTAssertNil(SwitcherRules.match("com.parallelsOther", in: rules))
        }
    }

    func testShortcutAndHideAreIndependent() {
        for hide in ["0", "1", "2"] {
            for fullscreen in [true, false] {
                for ignore in ["0", "1", "2"] {
                    let rule = SwitcherRule(bundleIdentifier: "app", hide: hide, ignore: ignore)
                    XCTAssertEqual(rule.ignoresShortcut(fullscreen: fullscreen), ignore == "1" || (ignore == "2" && fullscreen))
                }
            }
        }
    }

    func testIgnoredGestureNeverEntersTheSwitcher() {
        let monitor = RuleTestMonitor()
        monitor.bypass = true
        var checks = 0
        monitor.hasSwitchableWindows = { checks += 1; return true }
        let forward = keyEvent(48)
        let backward = keyEvent(48, flags: [.maskCommand, .maskShift])
        XCTAssertIdentical(monitor.handleEvent(type: .keyDown, event: backward)?.takeUnretainedValue(), backward)
        monitor.bypass = false
        XCTAssertIdentical(monitor.handleEvent(type: .keyDown, event: forward)?.takeUnretainedValue(), forward)
        XCTAssertEqual(checks, 0)
        XCTAssertFalse(monitor.isShowingSwitcher)
        _ = monitor.handleEvent(type: .flagsChanged, event: keyEvent(55, flags: []))
        XCTAssertNil(monitor.handleEvent(type: .keyDown, event: forward))
        XCTAssertEqual(checks, 1)
        monitor.bypass = true
        XCTAssertNil(monitor.handleEvent(type: .keyDown, event: backward))
        XCTAssertTrue(monitor.isShowingSwitcher)
    }
}
