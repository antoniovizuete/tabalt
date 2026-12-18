<p align="center"><img src="assets/icon.png" width="128" alt="Tabalt icon"></p>

# Tabalt

Windows-style Alt+Tab for macOS: **⌥⇥ switches between windows**, not between apps like ⌘⇥.

📖 Docs: https://antoniovizuete.github.io/tabalt/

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

Includes minimized windows, windows of hidden apps and windows on other Spaces, each with a thumbnail.

Menu bar item (`⌥⇥`): **Settings…** (⌘,), check for updates, quit. Settings: style (thumbnails, app icons or titles, with per-style options for thumbnails), size (small, medium, large or auto), theme (light, dark or system), preview the selected window at its real position, and open at login.

## Download

Grab `Tabalt-vX.Y.Z.zip` from [Releases](https://github.com/antoniovizuete/tabalt/releases/latest), unzip it and move `Tabalt.app` to `/Applications`.

The app isn't notarized, so macOS will refuse to open it the first time. Clear the quarantine flag:

```sh
xattr -dr com.apple.quarantine /Applications/Tabalt.app
```

## Updates

Tabalt checks [GitHub Releases](https://github.com/antoniovizuete/tabalt/releases) at launch and once a day (or on demand via **Check for Updates…** in the menu bar item). When a new version is out it shows the release notes and offers **Install and Relaunch**: it downloads the zip, checks it is Tabalt at the advertised version, swaps the app in place and reopens it. If the app lives somewhere it can't write to, it opens the release page instead.

Because the app is ad-hoc signed, macOS forgets the Accessibility and Screen Recording grants after each update; Tabalt clears the stale entries and asks again. Local builds (`0.0.0`) never update themselves.

See the [changelog](https://antoniovizuete.github.io/tabalt/changelog) for what changed in each version.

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

Versions follow [SemVer](https://semver.org) and live only in git tags (`vX.Y.Z`). Every merge to `main` runs the **Release** workflow, which picks the bump from the [Conventional Commits](https://www.conventionalcommits.org) since the last tag:

| Commits | Bump |
|---|---|
| `feat!:`, `fix!:`… or `BREAKING CHANGE:` | major |
| `feat:` | minor |
| `fix:`, `perf:` | patch |
| anything else (`docs:`, `ci:`, `chore:`…) | no release |

It then builds the app with that version and publishes a GitHub Release with the zip and auto-generated notes. With squash merges, the PR title is the commit message, so give PRs conventional titles.

## Limitations

- Uses private Accessibility APIs (`_AXUIElementGetWindow`, `_AXUIElementCreateWithRemoteToken`) to find windows on other Spaces; a macOS update could break them.
- Windows on the current Space are listed in most-recently-used order; windows on other Spaces and minimized ones follow the order the system reports.
