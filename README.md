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
| Hover a thumbnail | Select it |
| Click a thumbnail | Focus that window |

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

Versions follow [SemVer](https://semver.org) and live only in git tags (`vX.Y.Z`). Every merge to `main` runs the **Release** workflow, which picks the bump from the [Conventional Commits](https://www.conventionalcommits.org) since the last tag:

| Commits | Bump |
|---|---|
| `feat!:`, `fix!:`… or `BREAKING CHANGE:` | major |
| `feat:` | minor |
| `fix:`, `perf:` | patch |
| anything else (`docs:`, `ci:`, `chore:`…) | no release |

It then builds the app with that version and publishes a GitHub Release with the zip and auto-generated notes. With squash merges, the PR title is the commit message, so give PRs conventional titles.

## Limitations

- Uses private macOS APIs: Accessibility (`_AXUIElementGetWindow`, `_AXUIElementCreateWithRemoteToken`) to find windows on other Spaces, and SkyLight (`_SLPSSetFrontProcessWithOptions`, `SLPSPostEventRecordTo`) to raise a single window instead of all the app's windows. A macOS update could break them.
- Windows on the current Space are listed in most-recently-used order; windows on other Spaces and minimized ones follow the order the system reports.
