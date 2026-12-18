# Getting started

Tabalt brings Windows-style Alt+Tab to macOS: **⌥⇥ switches between windows**, not between apps like ⌘⇥.

## Usage

| Shortcut | Action |
|---|---|
| ⌥⇥ | Open the switcher / next window |
| ⌥⇧⇥, or ⇧ while the switcher is open | Previous window |
| Release ⌥ | Focus the selected window |
| Esc | Cancel |
| Hover a thumbnail | Select it |
| Click a thumbnail | Focus that window |
| Hover a thumbnail, click 🔴 🟡 🟢 | Close, minimize or full-screen that window |

The menu bar item (`⌥⇥`) opens **Settings…** (⌘,), checks for updates or quits. In Settings you can choose:

- **Style**: thumbnails, app icons or titles. With thumbnails, **Customize…** lets you hide the app icon, the title, the status icons (minimized, hidden app, Space number) or the window controls; hide minimized windows, windows of hidden apps or windows on other Spaces; and set how many thumbnails go in a row.
- **Size**: small, medium, large or auto (the largest that fits the screen).
- **Theme**: light, dark or system.
- **Preview selected window**: shows the selected window full size at its real position while you switch.
- **Open at login**.

## Download

Grab `Tabalt-vX.Y.Z.zip` from [Releases](https://github.com/antoniovizuete/tabalt/releases/latest), unzip it and move `Tabalt.app` to `/Applications`.

The app isn't notarized, so macOS will refuse to open it the first time. Clear the quarantine flag:

```sh
xattr -dr com.apple.quarantine /Applications/Tabalt.app
```

## Updates

Tabalt checks [GitHub Releases](https://github.com/antoniovizuete/tabalt/releases) at launch and once a day (or on demand via **Check for Updates…** in the menu bar item). When a new version is out it shows the release notes and offers **Install and Relaunch**: it downloads the zip, checks it is Tabalt at the advertised version, swaps the app in place and reopens it. If the app lives somewhere it can't write to, it opens the release page instead.

Because the app is ad-hoc signed, macOS forgets the Accessibility and Screen Recording grants after each update; Tabalt clears the stale entries and asks again. Local builds (`0.0.0`) never update themselves.

See the [changelog](/changelog) for what changed in each version.

## Build and run

Requires macOS 14+ and the Xcode Command Line Tools (`xcode-select --install`).

```sh
git clone https://github.com/antoniovizuete/tabalt.git
cd tabalt
./build.sh
open build/Tabalt.app
```

To use **Open at login**, copy `build/Tabalt.app` to `/Applications` first.

## Permissions

- **Accessibility** (required): to capture ⌥⇥ and focus windows.
- **Screen Recording** (optional): for thumbnails. Without it, the app icon is shown instead.

Grant them in **System Settings › Privacy & Security**. The app is ad-hoc signed, so macOS may ask again after each rebuild.

## Limitations

- Uses private Accessibility APIs (`_AXUIElementGetWindow`, `_AXUIElementCreateWithRemoteToken`) to find windows on other Spaces; a macOS update could break them.
- Windows on the current Space are listed in most-recently-used order; windows on other Spaces and minimized ones follow the order the system reports.
