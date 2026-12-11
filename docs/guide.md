# Getting started

Tabalt brings Windows-style Alt+Tab to macOS: **⌥⇥ switches between windows**, not between apps like ⌘⇥.

## Usage

| Shortcut | Action |
|---|---|
| ⌥⇥ | Open the switcher / next window |
| ⌥⇧⇥ | Previous window |
| Release ⌥ | Focus the selected window |
| Esc | Cancel |
| Hover a thumbnail | Select it |
| Click a thumbnail | Focus that window |

The menu bar item (`⌥⇥`) lets you toggle thumbnails, open Tabalt at login, or quit.

## Download

Grab `Tabalt-vX.Y.Z.zip` from [Releases](https://github.com/antoniovizuete/tabalt/releases/latest), unzip it and move `Tabalt.app` to `/Applications`.

The app isn't notarized, so macOS will refuse to open it the first time. Clear the quarantine flag:

```sh
xattr -dr com.apple.quarantine /Applications/Tabalt.app
```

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

- Uses private macOS APIs: Accessibility (`_AXUIElementGetWindow`, `_AXUIElementCreateWithRemoteToken`) to find windows on other Spaces, and SkyLight (`_SLPSSetFrontProcessWithOptions`, `SLPSPostEventRecordTo`) to raise a single window instead of all the app's windows. A macOS update could break them.
- Windows on the current Space are listed in most-recently-used order; windows on other Spaces and minimized ones follow the order the system reports.
