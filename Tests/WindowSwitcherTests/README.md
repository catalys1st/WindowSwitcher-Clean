# Testing WindowSwitcher Clean

Use a logged-in macOS desktop. Run the following commands from the repository root.

## Offline checks and preview

```sh
bash verify.sh
```

The standalone runner compiles the switcher without its app entry point. It feeds mock keyboard events directly to the handler, exercises the bundled exception rules, and checks grouping, capture priority and both thumbnail cache limits. It renders panels with 4, 6, 13 and 25 cards and checks scrolling to the selected card.

The six-card preview goes to `.local/WindowSwitcher-v2.png`. All document contents are synthetic. The runner reads stock macOS icons and does not capture your desktop.

The second run opens and closes 40 offscreen panels containing 15 cards each. It samples the test process's physical memory footprint in MiB. Live screen capture, focus monitoring and application activation need separate tests. These measurements cannot establish real-world RAM usage.

## XCTest

Use Xcode with its macOS XCTest framework for the full suite. Some tests present AppKit windows and may change keyboard focus. Run individual groups or the full suite with Swift Package Manager.

```sh
swift test --filter SwitcherRulesTests
swift test --filter CardCenteringTests
swift test
```

When writing tests, use separate UserDefaults suites, clear the test domain afterward, and isolate mock window lists from the computer's actual windows and running apps.
