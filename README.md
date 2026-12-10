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

## Limitations

- Uses private Accessibility APIs (`_AXUIElementGetWindow`, `_AXUIElementCreateWithRemoteToken`) to find windows on other Spaces; a macOS update could break them.
- Windows on the current Space are listed in most-recently-used order; windows on other Spaces and minimized ones follow the order the system reports.
