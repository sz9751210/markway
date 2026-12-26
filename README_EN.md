<div align="center">
  <h1>Markway</h1>
  <p><b>Every bookmark takes the right road: work links open in your work browser, personal links in your own. A native, open-source bookmark manager for macOS.</b></p>
  <p><a href="README.md">繁體中文</a> · English</p>
  <a href="https://github.com/sz9751210/markway/stargazers"><img src="https://img.shields.io/github/stars/sz9751210/markway?style=flat-square" alt="Stars"></a>
  <img src="https://img.shields.io/badge/macOS-13%2B-black?style=flat-square&logo=apple" alt="macOS 13+">
  <a href="LICENSE"><img src="https://img.shields.io/badge/license-MIT-blue.svg?style=flat-square" alt="License"></a>
  <a href="https://github.com/sz9751210/markway/commits"><img src="https://img.shields.io/github/commit-activity/m/sz9751210/markway?style=flat-square" alt="Commits"></a>
</div>

<p align="center">
  <picture>
    <source media="(prefers-color-scheme: dark)" srcset="./docs/images/markway-dark.png" />
    <img src="./docs/images/markway.png" alt="Markway main window: workspace groups and tags on the left, bookmarks on the right" width="1000" />
  </picture>
</p>

> The app's interface is in Traditional Chinese. Menu names are shown below as they appear in the app.

## Features

- **A browser and profile per workspace**: keep work and personal links apart
- **Shared bookmarks**: listed in every workspace, and opened with the browser and profile of the one you are in; manage them on their own page in the sidebar, or drag bookmarks onto it or any workspace
- **Tags**: give a bookmark several tags, nest them like `dev/web`, then filter with a click or by typing `#tag`
- **Search everywhere**: press `⌘F` to search every workspace, `↑` `↓` to choose and `Enter` to open in the right browser. `⌃⌘B` opens a search window over any app, and `⌥Enter` there picks another workspace to open with
- **Quick save**: press `⌃⇧⌘B` in a browser to save the current page with a workspace and tags, without an extension
- **Clean up and undo**: find duplicate and dead bookmarks, rename or merge tags, and undo any change with `⌘Z`
- **Direct import**: reads bookmarks from installed browsers without an export, and never changes them
- **Sidebar mode**: attach to a browser window, or use it as a standalone window
- **Workspace groups**: workspaces are listed on the left and can be grouped, collapsed and rearranged by dragging; jump to one with `⌘K` or `⌘1` – `⌘9`
- **Export and backup**: export HTML for any browser, or save a full backup to restore later
- **Light and dark**: follows the macOS appearance
- **Local data**: bookmarks live in one JSON file, with no account

## Quick Start

Requires macOS 13 or newer, on Apple silicon or Intel.

**Install**

1. Download `Markway-VERSION.dmg` from [Releases](https://github.com/sz9751210/markway/releases/latest)
2. Open it and drag Markway to Applications
3. macOS blocks the first launch because Markway is not notarized by Apple. Right-click the app → Open; on macOS 15 or newer, use System Settings → Privacy & Security → Open Anyway

<details>
<summary>Build from source</summary>

Requires the Xcode Command Line Tools (`xcode-select --install`), not full Xcode:

```bash
git clone https://github.com/sz9751210/markway.git
cd markway
./scripts/build-app.sh
ditto build/Markway.app /Applications/Markway.app
```

</details>

The first launch starts with sample bookmarks and tags, such as Google and YouTube, and a five-step tutorial. Open it again from 說明 (Help) → 使用教學… (Tutorial).

**Split work and personal bookmarks**

1. Open 設定 (Settings) → 從已安裝的瀏覽器匯入… (Import from installed browser) and pick the mixed bookmarks
2. Right-click the 公司 (Work) workspace → 連結開啟方式 (Open links with), and choose your work browser and profile
3. Select the work bookmarks or folders, right-click → 移到 (Move to) → your work workspace

**Update**

Markway checks for new versions regularly and installs them with one click. To check yourself, use 檢查更新… (Check for updates) in the app menu or in Settings. Every download's signature is verified before it is installed. Bookmarks are not affected.

## Browser Support

| Browser | Open links | Choose profile | Direct import |
|---|:---:|:---:|:---:|
| Chrome, Edge, Vivaldi, Brave, Chromium | ✓ | ✓ | ✓ |
| Firefox | ✓ | ✓ | via HTML file |
| Safari | ✓ | – | via HTML file |

## Data and Privacy

- Bookmarks are in `~/Library/Application Support/Markway/data.json`; the 10 most recent backups are in `Backups` next to it
- To show icons and titles, Markway contacts the bookmarked sites. If a site has no icon, it asks Google's icon service about that domain
- Update checks contact GitHub and never send bookmarks
- Deleting a bookmark or workspace cannot be undone, except by restoring a backup

## Development

```bash
./scripts/build-app.sh   # builds build/Markway.app
./scripts/test.sh        # runs the tests
```

Set `MARKWAY_DATA_DIR` to use a different data folder. `docs/` holds the original Arcmark documentation.

To publish a version, run `./scripts/setup-signing-key.sh` once, then `./scripts/release.sh 0.2.0`. GitHub Actions tests, builds, signs and publishes it.

## Credits

Markway is based on [Arcmark](https://github.com/Geek-1001/arcmark), which provides the workspaces, sidebar, notes and reminders. Updates use [Sparkle](https://sparkle-project.org). The README layout is inspired by [Mole](https://github.com/tw93/Mole).

## License

[MIT](LICENSE)
