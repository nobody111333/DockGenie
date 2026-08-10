# DockGenie 🪄

Click a running app's Dock icon to minimize it with macOS's native genie animation.

DockGenie is a tiny menu bar utility that gives the Dock a "click to minimize" superpower — **the same logic as Windows' taskbar**:
- **Click the icon of the active (frontmost) app** → its windows shrink into the Dock with the native genie animation, just like clicking an active window's taskbar button on Windows.
- **Click any other app's icon** → behaves exactly like macOS native (brings the app forward / restores windows), same as Windows.
- Works consistently across multiple displays.

If you've ever used Windows, this feels right at home: click the taskbar icon of the active window to tuck it away. DockGenie brings that exact muscle memory to the macOS Dock.

No more awkward Cmd+M. Just click.

## Features

- 🪄 Native macOS genie minimize animation (same path as clicking the yellow button)
- 🧠 Smart interception: only intercepts clicks on the frontmost app with visible windows; everything else is passed through untouched
- 🖥️ Multi-display consistent (Dock's own accessibility coordinates are used)
- 🍎 Menu bar resident — a small icon sits in your menu bar with status + quit menu
- 🔒 Minimal permissions: Accessibility only (no Screen Recording, no Automation)

## Install

1. Download the latest release from [Releases](../../releases) and drag `DockGenie.app` to Applications.
2. Launch it once. Grant **Accessibility** permission in System Settings → Privacy & Security → Accessibility.
3. Done. The genie icon appears in your menu bar.

## Build from source

Requires macOS 14+, Xcode Command Line Tools (or Xcode), Swift 6.

```bash
swift build -c release          # CLI binary
./scripts/build_app.sh          # assemble DockGenie.app into dist/
```

## How it works

1. A global `CGEventTap` watches left mouse clicks.
2. When a click lands on a Dock item (hit-tested against each `AXDockItem`'s frame in the Dock's accessibility tree), the target app is resolved via its bundle URL.
3. If the target is the **frontmost app with visible windows**, the click event is swallowed and the app's windows are minimized by setting `kAXMinimizedAttribute` — the same path the system uses, so the genie animation comes for free.
4. The frontmost role is handed back to Finder so the menu bar doesn't linger on the minimized app.
5. In all other cases the event is passed through untouched — native Dock behavior preserved.

## Development

Run in safe mode (logs hits, does not minimize or swallow events):

```bash
swift run --dry-run
```

## License

[MIT](LICENSE)
