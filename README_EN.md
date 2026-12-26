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
  <img src="./docs/images/markway.png" alt="Markway work and personal workspaces, and tag filtering" width="1000" />
</p>

> The app's interface is in Traditional Chinese. Menu names are shown below as they appear in the app.

## Features

- **A browser and profile per workspace**: keep work and personal links apart
- **Tags**: give a bookmark several tags, then filter with a click or by typing `#tag`
- **Direct import**: reads bookmarks from installed browsers without an export, and never changes them
- **Sidebar mode**: attach to a browser window, or use it as a standalone window
- **Local data**: bookmarks live in one JSON file, with no account

## Quick Start

Requires macOS 13 or newer and the Xcode Command Line Tools (`xcode-select --install`). Full Xcode is not needed. There is no prebuilt download yet, so build it yourself:

```bash
git clone https://github.com/sz9751210/markway.git
cd markway
./scripts/build-app.sh
ditto build/Markway.app /Applications/Markway.app
open /Applications/Markway.app
```

**Split work and personal bookmarks**

1. Open 設定 (Settings) → 從已安裝的瀏覽器匯入… (Import from installed browser) and pick the mixed bookmarks
2. Add a work workspace, right-click it → 連結開啟方式 (Open links with), and choose your work browser and profile
3. Select the work bookmarks or folders, right-click → 移到 (Move to) → your work workspace

**Update**

Markway does not update itself. From the project folder:

```bash
git pull
./scripts/build-app.sh
ditto build/Markway.app /Applications/Markway.app
```

Bookmarks are stored separately and are not affected.

## Browser Support

| Browser | Open links | Choose profile | Direct import |
|---|:---:|:---:|:---:|
| Chrome, Edge, Vivaldi, Brave, Chromium | ✓ | ✓ | ✓ |
| Firefox | ✓ | ✓ | via HTML file |
| Safari | ✓ | – | via HTML file |

## Data and Privacy

- Bookmarks are in `~/Library/Application Support/Markway/data.json`; the 10 most recent backups are in `Backups` next to it
- To show icons and titles, Markway contacts the bookmarked sites. If a site has no icon, it asks Google's icon service about that domain
- Deleting a bookmark or workspace cannot be undone, except by restoring a backup

## Development

```bash
./scripts/build-app.sh   # builds build/Markway.app
./scripts/test.sh        # runs the tests
```

Set `MARKWAY_DATA_DIR` to use a different data folder. `docs/` holds the original Arcmark documentation.

## Credits

Markway is based on [Arcmark](https://github.com/Geek-1001/arcmark), which provides the workspaces, sidebar, notes and reminders. The README layout is inspired by [Mole](https://github.com/tw93/Mole).

## License

[MIT](LICENSE)
