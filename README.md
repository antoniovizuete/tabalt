<p align="center"><img src="assets/icon.png" width="128" alt="Tabalt icon"></p>

# Tabalt

Windows-style Alt+Tab for macOS: **⌥⇥ switches between windows**, not between apps like ⌘⇥.

📖 Docs: https://antoniovizuete.github.io/tabalt/

## Usage

| Shortcut | Action |
|---|---|
| ⌥⇥ | Open the switcher / next window |
| ⌥⇧⇥ | Previous window |
| Release ⌥ | Focus the selected window |
| Esc | Cancel |

Includes minimized windows, windows of hidden apps and windows on other Spaces, each with a thumbnail.

Menu bar item (`⌥⇥`): show thumbnails, open at login, quit.

## Download

Grab `Tabalt-vX.Y.Z.zip` from [Releases](https://github.com/antoniovizuete/tabalt/releases/latest), unzip it and move `Tabalt.app` to `/Applications`.

The app isn't notarized, so macOS will refuse to open it the first time. Clear the quarantine flag:

```sh
xattr -dr com.apple.quarantine /Applications/Tabalt.app
```

## Build and run

Requires macOS 14+ and the Xcode Command Line Tools (`xcode-select --install`).

```sh
./build.sh
open build/Tabalt.app
```

For "Open at login", copy `build/Tabalt.app` to `/Applications` first.

## Permissions

- **Accessibility** (required): to capture ⌥⇥ and focus windows.
- **Screen Recording** (optional): for thumbnails. Without it the app icon is shown instead.

The app is ad-hoc signed, so macOS may ask for permissions again after each rebuild.

## Releasing

Versions follow [SemVer](https://semver.org) and live only in git tags (`vX.Y.Z`). Run **Actions › Release › Run workflow** on `main` and pick `patch`, `minor` or `major`: it computes the next version from the latest tag, builds the app with it and publishes a GitHub Release with the zip and auto-generated notes.

## Limitations

- Uses private Accessibility APIs (`_AXUIElementGetWindow`, `_AXUIElementCreateWithRemoteToken`) to find windows on other Spaces; a macOS update could break them.
- Windows on the current Space are listed in most-recently-used order; windows on other Spaces and minimized ones follow the order the system reports.
