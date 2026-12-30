# WindowSwitcher Clean

Hold **⌘ Tab** to see your windows. Tap Tab to move through the previews, then release ⌘ to bring the selected window forward.

![WindowSwitcher Clean showing narrow and wide window previews, with two running apps below them](docs/preview.png)

*The actual switcher, rendered with sample windows in dark mode.*

WindowSwitcher Clean is a native macOS window switcher built in Swift, SwiftUI and AppKit. It is an independent fork of [Steven Harbron's WindowSwitcher 1.1.2](https://github.com/sharbron/WindowSwitcher/tree/v1.1.2). The layout and app exceptions were inspired by [AltTab](https://github.com/lwouis/alt-tab-macos).

## How it works

- Narrow windows get narrow previews. Rows center themselves and keep their spacing as previews load.
- Running apps without windows appear as large icons with a small mark underneath. Pick one to reopen it, like clicking its Dock icon.
- Each window gets its own card by default. Enable **Show one window per app** to favor the last focused window. Type to search all matching windows, even in this mode.
- Use **Exceptions** to hide an app, hide it only when it has no open windows, or let it handle the shortcut. The last option is especially useful for full-screen remote desktops.

## Build and install

Requires macOS 13 or later and a current Swift toolchain. The project has no third-party package dependencies. The release build was checked on Apple silicon.

Download the source, open a terminal in the project directory and run

```sh
bash compile.sh
bash package.sh
open Dist
```

1. Drag **WindowSwitcher Clean.app** into Applications. Quit other switchers using ⌘ Tab before opening it.
2. Open the app. The setup screen requests Accessibility for switching and Screen Recording for thumbnails. You can skip Screen Recording and use app icons instead.
3. If macOS asks you to quit and reopen, do so. Hold ⌘ and press Tab to try it.

**Where are settings?** Open the running app again from Finder or Spotlight. In General, turn on **Show menu bar icon** if you want an always-visible way to get back. The settings window also has a Quit button.

The packaging script signs the app locally. Rebuilding it can require granting permissions again. The build is not notarized.

## Keyboard controls

| Keys | Action |
| --- | --- |
| ⌘ Tab / ⌘ ⇧ Tab | Move forward / backward |
| Release ⌘ | Activate the selection |
| Hold ⌘ and type | Search by app or window title |
| ⌘ F | Keep search open after releasing ⌘ |
| Enter / Esc | Choose a result / cancel |
| ⌘ 1 through ⌘ 9 | Jump to an entry by position |

## Previews and privacy

ScreenCaptureKit captures previews for visible cards. When focus changes the switcher can also refresh the previous window so its preview is ready next time. Preview images stay in memory. Settings and a bounded history of window IDs are stored locally.

The preview cache has a limit of 16 images and an estimated 8 MiB of decoded pixels. Visible cards, app icons, the capture system and the UI use additional memory. Actual usage depends on the windows and displays in use.

## The opinionated defaults

This fork ships with 17 app rules. They apply even on a new Mac. Seeing an app in the list does not mean it has ever been installed.

| Behavior | Apps |
| --- | --- |
| Hide only when no window is open | Finder, qBittorrent, ChatGPT |
| Always hide | Wispr Flow, Stickies, JDownloader, McAfee Safari Host |
| Pass the shortcut through in full screen | Microsoft Remote Desktop, TeamViewer, VirtualBox, Parallels, two Citrix clients, NICE DCV, VMware Fusion, Screen Sharing, UTM |

You can add, edit or remove these under **Exceptions**. “Restore Defaults” brings back all 17. See the [complete list of bundle IDs](Sources/WindowSwitcher/DefaultRules.json).

## Testing and limitations

Run `bash verify.sh` from a logged-in macOS session to exercise shortcut handling, grouping, exception rules, cache limits and layout using sample data. It renders a preview in `.local/WindowSwitcher-v2.png` and repeats an offscreen panel test. These checks do not measure a live desktop session. The XCTest suite in `Tests/` requires Xcode.

Windows on other Spaces may show a cached thumbnail or an app icon. Minimized windows use icons. Some Space and focus operations use private macOS APIs inherited from WindowSwitcher and can change between macOS releases. Full-screen shortcut exceptions depend on the focused app reporting its full-screen state.

## License

[MIT](LICENSE). Original WindowSwitcher copyright © 2025 Steven Harbron.
