<div align="center">
  <img src="./Resources/AppIcon.png" alt="Markway icon" width="128" />
  <h1>Markway</h1>
  <p><b>The bookmark manager that opens work links in your work browser and personal links in your own.</b></p>
  <p>Native macOS app · Free and open source · No account, no browser extension</p>
  <p><a href="https://sz9751210.github.io/markway/">Website</a> · English · <a href="README.zh-TW.md">繁體中文</a></p>
  <a href="https://github.com/sz9751210/markway/stargazers"><img src="https://img.shields.io/github/stars/sz9751210/markway?style=flat-square" alt="Stars"></a>
  <img src="https://img.shields.io/badge/macOS-13%2B-black?style=flat-square&logo=apple" alt="macOS 13+">
  <a href="LICENSE"><img src="https://img.shields.io/badge/license-MIT-blue.svg?style=flat-square" alt="MIT license"></a>
  <a href="https://github.com/sz9751210/markway/commits"><img src="https://img.shields.io/github/commit-activity/m/sz9751210/markway?style=flat-square" alt="Commits"></a>
  <a href="https://buymeacoffee.com/alanwang1207"><img src="https://img.shields.io/badge/Buy%20me%20a%20coffee-FFDD00?style=flat-square&logo=buymeacoffee&logoColor=black" alt="Buy me a coffee"></a>
</div>

<p align="center">
  <picture>
    <source media="(prefers-color-scheme: dark)" srcset="./docs/images/markway-dark.png" />
    <img src="./docs/images/markway.png" alt="Markway main window: workspaces and tags on the left, the Work workspace's bookmarks on the right, set to open in Edge" width="900" />
  </picture>
</p>

## Why Markway

You use one browser or profile for work and another for yourself, but your bookmarks don't know that. Click a link in the wrong place and you land in the wrong account.

In Markway, each **workspace** has its own browser and profile. Click a bookmark in Work and it opens in Edge with your work profile. Click one in Personal and it opens in Chrome with yours. Sites you need in both, such as Gmail or Google Calendar, are saved once and open with whichever workspace you are in.

## Features

- **A browser and profile per workspace**: Chrome, Edge, Vivaldi, Brave, Firefox and Safari
- **Shared bookmarks**: saved once, listed in every workspace, opened with the current one's browser
- **Search from any app**: press `⌃⌘B`, type a few letters, press `Enter`
- **Quick save**: press `⌃⇧⌘B` in your browser to save the page with a workspace and tags
- **Nested tags**: `dev/web` sits under `dev`; filter with a click or by typing `#dev`
- **Workspace groups**: group, collapse and drag workspaces, or jump to one with `⌘K`
- **Clean up**: find duplicates and dead links, and rename or merge tags everywhere at once
- **Undo**: `⌘Z` brings back deleted, moved or renamed bookmarks
- **Direct import**: reads bookmarks from Chromium browsers without changing them
- **Export and backup**: HTML for any browser, or a full backup to move to another Mac
- **Sync between Macs**: through iCloud Drive or any synced folder, and you choose which workspaces take part
- **English and Traditional Chinese**: follows your system language, or choose one in Settings
- **Your data stays on your Mac**: one JSON file, no account, no tracking, and nothing is synced unless you turn it on

<table>
  <tr>
    <td width="58%" valign="top">
      <picture>
        <source media="(prefers-color-scheme: dark)" srcset="./docs/images/search-dark.png" />
        <img src="./docs/images/search.png" alt="Search window listing Google bookmarks, each with the workspace and browser it opens in" />
      </picture>
      <p align="center"><b>Search from any app</b><br/>Every result says which browser it opens in</p>
    </td>
    <td width="42%" valign="top">
      <picture>
        <source media="(prefers-color-scheme: dark)" srcset="./docs/images/quick-save-dark.png" />
        <img src="./docs/images/quick-save.png" alt="Quick save window with the page's title, address, workspace and tags" />
      </picture>
      <p align="center"><b>Quick save</b><br/>Choose a workspace, pick tags, done</p>
    </td>
  </tr>
</table>

## Use Cases

Not sure how to set things up? Choose **File → New Workspace from Example**. Each example is a ready-made page of folders, icons and popular sites, shown as a grid. Keep what you use and delete the rest.

<p align="center">
  <picture>
    <source media="(prefers-color-scheme: dark)" srcset="./docs/images/start-page-dark.png" />
    <img src="./docs/images/start-page.png" alt="The Start Page example: everyday sites, news, social and media, each as a grid of icons" width="760" />
  </picture>
</p>

| You want | Start with | What's in it |
|---|---|---|
| A start page for every day | **Start Page** | Search, mail, maps, news, social, media and shopping |
| All your AI services in one place | **AI Tools** | Chat, research, images, audio and models |
| Your development links at hand | **Developer** | Code, docs, cloud consoles, packages and small tools |
| References and assets for design | **Designer** | Design tools, inspiration, photos, fonts and colors |
| A desk for studying | **Learning** | Courses, research, languages and writing |
| Something to watch, hear or play | **Entertainment** | Video, music, games and reviews |
| To plan a trip | **Travel Planning** | Flights, stays, maps, activities and weather |
| One door to your company's systems | **Team Portal** | Placeholders for your intranet, wiki, projects and environments |

A few ideas that go further than a start page in the browser:

- **One client per workspace**: give each its own browser profile, so you are always signed in to the right account
- **Production and staging side by side**: a folder for each, with a description such as “reset weekly” that you can search for
- **From any app**: press `⌃⌘B`, type a few letters and press `Enter`, without opening a tab first

Folders close each time Markway starts. To keep a start page open, turn off **Collapse all folders when Markway opens** in Settings. Markway shows these pages on your Mac; it does not publish them as a website.

## Install

Requires macOS 13 or newer, on Apple silicon or Intel.

### Download

Get the `.dmg` from [Releases](https://github.com/sz9751210/markway/releases), open it and drag Markway to Applications. If no release is listed yet, build from source below.

macOS blocks the first launch because Markway is not notarized by Apple. Right-click the app → **Open**. On macOS 15 or newer, go to **System Settings → Privacy & Security → Open Anyway**.

Released versions update themselves: Markway checks for new versions, verifies the signature and installs with one click.

### Build from source

You need the Xcode Command Line Tools (`xcode-select --install`), not the full Xcode.

```bash
git clone https://github.com/sz9751210/markway.git
cd markway
./scripts/build-app.sh
ditto build/Markway.app /Applications/Markway.app
```

## Quick Start

The first launch adds a few sample bookmarks and shows a five-step tutorial. To split bookmarks that are mixed together:

1. **Import**: Settings → **Import from an Installed Browser…**, and pick the profile
2. **Choose a browser**: right-click the Work workspace → **Open Links With**, and pick your work browser and profile
3. **Move**: select your work bookmarks or folders and drag them onto the Work workspace
4. **Share**: right-click a site you use in both → **Move to Shared**

## Guide

### Browsers and profiles

| Browser | Open links | Choose a profile | Quick save | Direct import |
|---|:---:|:---:|:---:|:---:|
| Chrome, Edge, Vivaldi, Brave, Chromium | ✓ | ✓ | ✓ | ✓ |
| Firefox | ✓ | ✓ | copy the address first | HTML file |
| Safari | ✓ | – | ✓ | HTML file |

You can also click the browser name at the top right of the window. To use another browser just once, right-click a bookmark → **Open Once In**.

### Layouts

The button to the left of the browser name switches between **List**, **Compact List** and **Grid**. In a narrow window, right-click empty space → **Layout**. Each workspace remembers its own.

The same menu turns the **Address**, **Tags** and **Description** next to each title on or off, for the lists of every workspace. Search results are never shown as a grid, because they need room for the address.

### Search

`⌘F` searches titles, addresses, descriptions and tags in every workspace. `⌃⌘B` does the same from any app, while Markway is running. Use `↑` `↓` to choose and `Enter` to open. In the `⌃⌘B` window, `⌥Enter` lets you pick another workspace to open with.

```text
#dev             tagged dev, or anything below it
#dev/web         only web, below dev
#dev #docs       has both tags
#dev grafana     tagged dev, with grafana in the title or address
```

### Icons

Right-click a folder, bookmark or note → **Change Icon…** to use one of over 1,000 symbols, any emoji or a site's icon. Search by category or name, such as `work`, `rocket` or `japan`, or paste any emoji.

### Tags

Right-click a bookmark → **Edit…** to change its title, address, description and tags in one place. The description is optional: a sentence such as “test server, reset weekly” that you can search for, and that shows when the pointer rests on the bookmark. Select several bookmarks, or right-click a folder, to tag them together. Right-click a tag in the sidebar to rename, merge or delete it in every workspace.

### Shared bookmarks

They are listed below the bookmarks of every workspace. The **Shared** page in the sidebar is where you organize them. Drag bookmarks onto it, or onto any workspace, to move them.

### Quick save

The first time you use it in each browser, macOS asks whether Markway may control that browser. This is how Markway reads the current page's title and address.

### Clean up

Open **File → Clean Up Bookmarks…**:

- **Duplicates** are compared within a workspace, ignoring `www.`, trailing slashes and tracking parameters. Tags are merged into the bookmark you keep
- **Dead links** lists pages and sites that cannot be found. Nothing is deleted unless you choose it. Company sites can show up here when you are off the company network

### Export and backup

Both are in **Settings → Export and backup**.

| | HTML export | Full backup |
|---|---|---|
| Use it to | move to another browser or app | move to another Mac, or restore |
| Folders | ✓ | ✓ |
| Tags and descriptions | written, but most browsers ignore them | ✓ |
| Notes, colors, groups, chosen browsers | – | ✓ |

HTML import reads tags and descriptions too, if the file has them.

### Sync between Macs

Go to **Settings → Sync between Macs → Start Syncing…** on each Mac and choose the same folder, such as iCloud Drive.

- Changes made on two Macs are combined. If both changed the same thing, the newest change wins
- Bookmarks, folders, tags, descriptions, notes, workspaces and shared bookmarks sync. Browsers, profiles, layouts, shortcuts and scheduled links stay on each Mac
- Workspaces you uncheck are never put in the folder. Workspaces with the same name are combined
- Before a sync replaces or deletes anything on a Mac, a backup is saved in its `Backups` folder
- Changes that arrive from another Mac clear the undo steps

Do not put Markway's own data folder in iCloud Drive. Two Macs would overwrite each other's bookmarks.

### Keyboard shortcuts

| Shortcut | Action |
|---|---|
| `⌃⌘B` | Search from any app * |
| `⌃⇧⌘B` | Save the browser's current page * |
| `⇧⌘B` | Show or hide Markway * |
| `⌘F` | Search all workspaces |
| `⌘K` | Jump to a workspace by name |
| `⌘1` – `⌘9` | Switch to one of the first nine workspaces |
| `⌥⌘←` `⌥⌘→` | Previous or next workspace |
| `⌘Z` `⇧⌘Z` | Undo or redo, up to 50 steps until you quit |
| `⌘N` `⇧⌘N` | New workspace or folder |
| `⌘V` | Add the copied address |

\* Works in any app. You can change it in Settings.

### Also included

- **Sidebar mode** attaches Markway to your default browser's window. It needs the macOS Accessibility permission
- **Notes** can be kept next to your bookmarks
- **Scheduled links** open at a time you choose
- **An agent skill** lets tools such as Claude Code organize your bookmarks while Markway is open: `cp -R skills/arcmark ~/.claude/skills/`

## Privacy

- Bookmarks are stored in `~/Library/Application Support/Markway/data.json`. The 10 most recent automatic backups are in the `Backups` folder next to it
- Markway contacts bookmarked sites to get their icons and titles. If a site has no icon, it asks Google's icon service about that domain
- The dead link check contacts every bookmarked site when you start it, without your sign-ins
- With sync on, the workspaces you chose are stored in the folder you chose, compressed but not encrypted by Markway
- Update checks contact GitHub and never send bookmarks

## FAQ

**Does it sync between devices or with my phone?**
Between Macs, yes, through a synced folder such as iCloud Drive. There is no phone app.

**Does it change the bookmarks in my browser?**
No. Import only reads them. Later changes on either side are not synced.

**Do I need to make Markway my default browser?**
No. It only decides how the bookmarks you open from Markway are opened.

**How do I change the language?**
Markway follows your system language. To choose another one, open Settings → Language. It changes right away.

## Contributing

Bug reports and ideas are welcome in [Issues](https://github.com/sz9751210/markway/issues). For code changes:

```bash
./scripts/build-app.sh   # builds build/Markway.app
./scripts/test.sh        # runs the tests
```

Set `MARKWAY_DATA_DIR` to another folder to keep your own bookmarks out of your tests. The `docs/` folder holds the documentation of the original Arcmark project.

<details>
<summary>Publishing a version</summary>

Run `./scripts/setup-signing-key.sh` once, then `./scripts/release.sh X.Y.Z`. GitHub Actions tests, builds, signs and publishes it. Keep the key safe: without it, installed copies can no longer update.

</details>

If Markway keeps your work and personal links apart, a star helps other people find it. You can also [buy me a coffee](https://buymeacoffee.com/alanwang1207).

## Credits

Markway is based on [Arcmark](https://github.com/Geek-1001/arcmark), which provides the original workspaces, sidebar mode, notes and scheduled links. Updates use [Sparkle](https://sparkle-project.org). The README layout is inspired by [Mole](https://github.com/tw93/Mole).

## License

[MIT](LICENSE)
