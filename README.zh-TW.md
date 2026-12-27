<div align="center">
  <img src="./Resources/AppIcon.png" alt="Markway 圖標" width="128" />
  <h1>Markway</h1>
  <p><b>讓每個書籤走對的路：公司開公司的瀏覽器，個人開個人的。macOS 原生、開源的書籤管理工具。</b></p>
  <p><a href="README.md">English</a> · 繁體中文</p>
  <a href="https://github.com/sz9751210/markway/stargazers"><img src="https://img.shields.io/github/stars/sz9751210/markway?style=flat-square" alt="Stars"></a>
  <img src="https://img.shields.io/badge/macOS-13%2B-black?style=flat-square&logo=apple" alt="macOS 13+">
  <a href="LICENSE"><img src="https://img.shields.io/badge/license-MIT-blue.svg?style=flat-square" alt="License"></a>
  <a href="https://github.com/sz9751210/markway/commits"><img src="https://img.shields.io/github/commit-activity/m/sz9751210/markway?style=flat-square" alt="Commits"></a>
</div>

<p align="center">
  <picture>
    <source media="(prefers-color-scheme: dark)" srcset="./docs/images/zh-TW/markway-dark.png" />
    <img src="./docs/images/zh-TW/markway.png" alt="Markway 主視窗：左側是工作區和標籤，右側是公司工作區的書籤，用 Edge 開啟" width="900" />
  </picture>
</p>

## 特色

- **指定瀏覽器與設定檔**：每個工作區用自己的瀏覽器和設定檔開啟連結，公司與個人不再混在一起
- **共用書籤**：每個工作區都看得到，並用你目前工作區的瀏覽器和設定檔開啟
- **標籤**：一個書籤可加多個標籤，可用 `開發/前端` 分層，點一下或輸入 `#標籤` 就能篩選
- **快速收藏**：在瀏覽器按 `⌃⇧⌘B`，選好工作區和標籤就存好，不必裝插件
- **整理與還原**：找出重複和失效的書籤，改錯了按 `⌘Z` 還原
- **直接匯入**：讀取已安裝瀏覽器的書籤，不必先匯出檔案，也不會更動原本的書籤
- **側邊欄模式**：可貼齊瀏覽器視窗，或當成獨立視窗使用
- **工作區分組**：工作區列在左側，可以分組並收合，數量多也好找
- **匯出與備份**：匯出成瀏覽器通用的 HTML，或建立完整備份
- **多台 Mac 同步**：透過 iCloud 雲碟或其他同步資料夾，並可選擇哪些工作區要同步
- **淺色與深色**：跟著 macOS 的外觀自動切換
- **繁體中文與英文**：跟著系統語言自動切換，也能在「設定」→「語言」自己選
- **資料在本機**：書籤存成一個 JSON 檔，不需要帳號

<table>
  <tr>
    <td width="58%" valign="top">
      <picture>
        <source media="(prefers-color-scheme: dark)" srcset="./docs/images/zh-TW/search-dark.png" />
        <img src="./docs/images/zh-TW/search.png" alt="搜尋視窗：每筆結果都標示工作區和瀏覽器" />
      </picture>
      <p align="center"><b>在任何 app 搜尋</b><br/>每筆結果都標示用哪個瀏覽器開啟</p>
    </td>
    <td width="42%" valign="top">
      <picture>
        <source media="(prefers-color-scheme: dark)" srcset="./docs/images/zh-TW/quick-save-dark.png" />
        <img src="./docs/images/zh-TW/quick-save.png" alt="收藏視窗：名稱、網址、工作區和標籤" />
      </picture>
      <p align="center"><b>快速收藏</b><br/>選工作區、點標籤就存好</p>
    </td>
  </tr>
</table>

## 快速開始

需要 macOS 13 以上，Apple 晶片和 Intel 都支援。

**安裝**

1. 到 [Releases](https://github.com/sz9751210/markway/releases) 下載 `Markway-版本.dmg`；如果還沒有任何版本，請先用下方的「從原始碼建置」
2. 打開後，把 Markway 拖到「應用程式」
3. 第一次開啟時 macOS 會擋下，因為 Markway 沒有經過 Apple 公證。在 app 上按右鍵 →「打開」；macOS 15 以上請到「系統設定」→「隱私權與安全性」→「強制打開」

<details>
<summary>從原始碼建置</summary>

需要 Xcode Command Line Tools（`xcode-select --install`），不必安裝完整的 Xcode：

```bash
git clone https://github.com/sz9751210/markway.git
cd markway
./scripts/build-app.sh
ditto build/Markway.app /Applications/Markway.app
```

</details>

第一次開啟時，會先放好 Google、YouTube 等範例書籤和標籤，並用五個步驟帶你設定。教學可以從選單「說明」→「使用教學…」再看一次。

**分開公司與個人書籤**

1. 到「設定」→「從已安裝的瀏覽器匯入…」，選擇目前混在一起的那份書籤
2. 在「公司」工作區上按右鍵 →「連結開啟方式」，選公司用的瀏覽器和設定檔
3. 選取公司的書籤或資料夾，按右鍵 →「移到」→「公司」

**更新**

Markway 會定期檢查新版本，有新版時按一下就能更新。也可以從選單「Markway」→「檢查更新…」或「設定」手動檢查。每個安裝檔都會驗證簽章，被竄改過的不會安裝。更新不會影響書籤。

## 功能說明

### 指定瀏覽器與設定檔

在工作區上按右鍵 →「連結開啟方式」，或點視窗右上角的瀏覽器名稱。視窗縮窄時，搜尋框會顯示目前用什麼開啟，例如「搜尋 → Edge (company)」。

| 瀏覽器 | 指定瀏覽器 | 指定設定檔 | 直接匯入書籤 |
|---|:---:|:---:|:---:|
| Chrome、Edge、Vivaldi、Brave、Chromium | ✓ | ✓ | ✓ |
| Firefox | ✓ | ✓ | 用 HTML 檔 |
| Safari | ✓ | – | 用 HTML 檔 |

只想換一次瀏覽器時，在書籤上按右鍵 →「這次改用其他瀏覽器開啟」。

### 工作區與群組

視窗夠寬時，工作區會列在左側；縮窄後會移到上方。在工作區上按右鍵 →「群組」，可以加入或新增群組。

工作區和群組都可以直接拖曳：拖到兩列之間是排序，拖到群組名稱上是加入群組，拖到群組外面就會離開群組。拖曳時按 `Esc` 可以取消。群組裡的工作區全部移走後，群組會自動消失。

點群組名稱就能收合，在群組上按右鍵可以改名、調整順序或解散。解散群組不會刪除工作區。

### 資料夾

開啟 Markway 時，資料夾和「共用」區預設都是收合的，點一下就會展開。視窗右上角的按鈕，或在空白處按右鍵，可以全部收合或展開。想保留上次的狀態，到「設定」關閉「開啟 Markway 時收合所有資料夾」。

### 顯示方式

點視窗右上角瀏覽器名稱左邊的按鈕，可以切換「清單」、「緊湊清單」和「格狀」。視窗縮窄時，在空白處按右鍵 →「顯示方式」。每個工作區會各自記住。

同一個選單也可以決定名稱旁要不要顯示「網址」、「標籤」和「說明」，會套用到所有工作區的清單。搜尋和篩選標籤時不會用格狀，因為要留位置顯示網址。

### 共用書籤

公司和個人都會用的網站，在書籤上按右鍵 →「移到共用」，只要存一份。「共用」會列在每個工作區的書籤下方，並用視窗右上角顯示的瀏覽器開啟。

也可以把書籤拖進或拖出「共用」。

把書籤或資料夾拖到左側的工作區或「共用」上，就會移過去；先按住 `⌘` 點選多個，可以一次拖過去。停在收合的群組上，群組會自動展開。

左側的「共用」是專門的管理頁，可以在這裡新增、整理共用書籤，或按右鍵 →「移到」任一個工作區。移走後，書籤就只會出現在那個工作區。在管理頁點書籤時，會用這一頁自己設定的瀏覽器開啟。

### 搜尋

按 `⌘F`，或用 `⇧⌘B` 叫出視窗後直接打字，就會搜尋所有工作區的標題、網址、說明和標籤。用 `↑` `↓` 選擇，按 `Enter` 開啟，按 `Esc` 清除。其他工作區的書籤會列在下方，並用該工作區指定的瀏覽器開啟。

在任何 app 裡按 `⌃⌘B`，會跳出搜尋小視窗，不用先切換到 Markway。每筆結果都會標示用哪個瀏覽器開啟：一般書籤用它所屬的工作區，共用書籤用你在 Markway 最後選的工作區。想換一個，按 `⌥Enter` 再選工作區。

視窗夠寬時，左側會列出標籤，點箭頭展開下一層；縮窄後，標籤會移到搜尋框下方。

### 標籤

在書籤上按右鍵 →「編輯…」，可以一次修改名稱、網址、說明和標籤。說明是選填的，例如「測試機，每週重置」，可以搜尋，滑鼠停留在書籤上也會顯示。輸入標籤後按 `Enter` 加入，或直接點選現有的標籤。多選書籤，或在資料夾上按右鍵，可以一次加上標籤。

用「/」分層，例如 `開發/前端`。點標籤列的「開發」會列出所有子標籤的書籤，並展開下一層；再點「前端」就縮小範圍。

```text
#開發              有「開發」標籤的書籤，包含子標籤
#開發/前端         只看「開發」底下的「前端」
#開發 #文件        同時有兩個標籤
#開發 grafana      有「開發」標籤，且標題或網址含有 grafana
```

在左側的標籤上按右鍵，可以重新命名、合併或刪除，會套用到所有工作區和下層標籤。

### 快速收藏

在瀏覽器按 `⌃⇧⌘B`，會帶入目前網頁的名稱和網址，選工作區、加標籤後按 `Enter` 儲存。每個瀏覽器第一次使用時，macOS 會詢問是否允許 Markway 控制它，這是用來讀取網址的。Firefox 不提供網址，請先複製網址再按快捷鍵。

### 整理書籤

從選單「檔案」→「整理書籤…」打開：

- **重複的書籤**：只比對同一個工作區，忽略 `http`／`https`、`www.`、結尾的 `/` 和 `utm_` 等追蹤參數。刪除時，標籤會合併到保留的那一個
- **失效的連結**：列出找不到網頁（404、410）和找不到網站的連結，由你勾選後刪除

### 匯入

到「設定」→「從已安裝的瀏覽器匯入…」並選擇設定檔。匯入後會建立新的工作區，並用原本的瀏覽器和設定檔開啟連結。重複匯入會各自建立工作區。

匯入 HTML 檔時，如果檔案裡有標籤（例如 Raindrop 或 Firefox 匯出的檔案），也會一併帶入。

### 匯出與備份

都在「設定」→「匯出與備份」：

| | 匯出成 HTML | 完整備份 |
|---|---|---|
| 用途 | 搬到其他瀏覽器或書籤工具 | 換 Mac 或還原 |
| 資料夾 | ✓ | ✓ |
| 標籤、說明 | 有寫入，但多數瀏覽器會忽略 | ✓ |
| 筆記、顏色、群組、指定的瀏覽器 | – | ✓ |

也可以在工作區上按右鍵 →「匯出成 HTML…」，只匯出那一個。從備份還原會取代目前的所有書籤；還原前的內容會另存在資料夾的 `Backups` 裡。

### 多台 Mac 同步

在每台 Mac 的「設定」→「在多台 Mac 之間同步」按「開始同步…」，選同一個資料夾，例如 iCloud 雲碟。

- 兩台的修改會合併；兩邊都改了同一項時，以較新的為準
- 會同步書籤、資料夾、標籤、說明、筆記、工作區和共用書籤；瀏覽器、設定檔、顯示方式、快捷鍵和排程由每台 Mac 各自設定
- 沒有勾選的工作區不會放進資料夾；名稱相同的工作區會合併
- 同步要取代或刪除這台的內容前，會先在 `Backups` 存一份備份
- 收到其他 Mac 的修改後，之前的步驟就不能再用 `⌘Z` 還原

請不要把 Markway 自己的資料夾直接放進 iCloud 雲碟，兩台 Mac 會互相覆蓋。

### 側邊欄模式

在「設定」開啟「以側邊欄貼齊瀏覽器視窗」，並允許 macOS 的輔助使用權限。側邊欄只會跟著「預設瀏覽器」，不會隨工作區切換。更新或重新建置後，可能需要再允許一次權限。

### 快捷鍵

| 快捷鍵 | 功能 |
|---|---|
| `⇧⌘B` | 顯示或隱藏視窗，可在設定中更改 |
| `⌃⌘B` | 在任何 app 開啟搜尋視窗，可在設定中更改 |
| `⌃⇧⌘B` | 收藏瀏覽器目前的網頁，可在設定中更改 |
| `⌘F` | 搜尋所有工作區 |
| `⌘Z` `⇧⌘Z` | 還原、重做對書籤的修改，最多 50 步，結束 app 後清除 |
| `⌘K` | 輸入名稱或群組，快速切換工作區 |
| `⌘1` – `⌘9` | 切換到前 9 個工作區，依左側清單的順序 |
| `⌥⌘←` `⌥⌘→` | 上一個、下一個工作區 |
| `⌘N` | 新增工作區 |
| `⇧⌘N` | 新增資料夾 |
| `⌘V` | 把剪貼簿裡的網址加入書籤 |

### 搭配 AI 助手

內附的 skill 能讓 Claude Code 等工具整理書籤、資料夾和筆記。使用時 Markway 必須開著：

```bash
cp -R skills/arcmark ~/.claude/skills/
```

## 資料與隱私

- 書籤存在 `~/Library/Application Support/Markway/data.json`，同一個資料夾的 `Backups` 會保留最近 10 份備份
- 為了顯示圖示和標題，Markway 會連到書籤的網站；網站沒有圖示時，會改向 Google 的圖示服務查詢該網域
- 使用「失效的連結」檢查時，會連到每個書籤的網站，不會帶上登入資料
- 開啟同步後，你選的工作區會存在你選的資料夾裡；Markway 會壓縮，但不會另外加密
- 檢查更新時會連到 GitHub，不會傳送書籤
- 刪除書籤或工作區後可以按 `⌘Z` 還原；結束 app 後，只能從備份找回

## 開發

```bash
./scripts/build-app.sh   # 建置 build/Markway.app
./scripts/test.sh        # 執行測試
```

設定 `MARKWAY_DATA_DIR` 可以改用另一個資料夾，測試時不會動到自己的書籤。`docs/` 裡是原專案 Arcmark 的文件。

### 發布新版本

只有第一次需要設定簽章金鑰。執行後，照畫面把金鑰貼到 GitHub 的 Secret：

```bash
./scripts/setup-signing-key.sh
```

之後每次發布只要指定版本號，GitHub Actions 就會測試、建置、簽章並發布：

```bash
./scripts/release.sh 0.2.0
```

請保管好金鑰。金鑰遺失後，已安裝的 Markway 就無法再自動更新。

## 致謝

Markway 改自 [Arcmark](https://github.com/Geek-1001/arcmark)，工作區、側邊欄、筆記和提醒等功能都來自原專案。自動更新使用 [Sparkle](https://sparkle-project.org)。README 的編排參考 [Mole](https://github.com/tw93/Mole)。

## 授權

[MIT](LICENSE)
