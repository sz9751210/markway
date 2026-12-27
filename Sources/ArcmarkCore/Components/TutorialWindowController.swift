import AppKit

/// A step-by-step introduction. It does not block the main window, so each step can be tried right away.
@MainActor
final class TutorialWindowController: NSWindowController {
    private enum Step: Int, CaseIterable {
        case welcome, tags, browsers, importing, done
    }

    static var shouldShowAtLaunch: Bool {
        !UserDefaults.standard.bool(forKey: UserDefaultsKeys.tutorialDismissed)
    }

    private static let contentWidth: CGFloat = 380
    private let model: AppModel
    private var step = Step.welcome
    private let titleLabel = NSTextField(labelWithString: "")
    private let bodyLabel = NSTextField(wrappingLabelWithString: "")
    private let extras = NSStackView()
    private let iconView = NSImageView()
    private let iconTile = NSView()
    private let progress = NSStackView()
    private let backButton = NSButton(title: tr("上一步", "Back"), target: nil, action: nil)
    private let nextButton = NSButton(title: tr("下一步", "Next"), target: nil, action: nil)
    private let dontShowAgain = NSButton(checkboxWithTitle: tr("不再顯示這個教學", "Don't show this tutorial again"), target: nil, action: nil)
    private let importStatus = NSTextField(wrappingLabelWithString: "")

    init(model: AppModel) {
        self.model = model
        let window = NSWindow(contentRect: NSRect(x: 0, y: 0, width: 428, height: 440),
                              styleMask: [.titled, .closable, .fullSizeContentView], backing: .buffered, defer: false)
        window.title = tr("Markway 使用教學", "Markway Tutorial")
        window.titlebarAppearsTransparent = true
        window.titleVisibility = .hidden
        window.isMovableByWindowBackground = true
        window.backgroundColor = Palette.surface
        window.isReleasedWhenClosed = false
        // Stays above the main window while its steps are tried there.
        window.level = .floating
        super.init(window: window)
        dontShowAgain.state = .on
        importStatus.isHidden = true
        setupLayout(in: window.contentView!)
        showStep()
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    /// Opens at the first step, next to `mainWindow` when there is room.
    func show(beside mainWindow: NSWindow?) {
        guard let window else { return }
        step = .welcome
        showStep()
        window.center()
        if let main = mainWindow?.frame, let screen = mainWindow?.screen?.visibleFrame {
            let size = window.frame.size
            let right = main.maxX + 16
            let left = main.minX - 16 - size.width
            if let x = [right, left].first(where: { $0 >= screen.minX && $0 + size.width <= screen.maxX }) {
                let y = min(max(main.maxY - size.height, screen.minY), screen.maxY - size.height)
                window.setFrameOrigin(NSPoint(x: x, y: y))
            }
        }
        window.makeKeyAndOrderFront(nil)
    }

    private func setupLayout(in content: NSView) {
        iconTile.wantsLayer = true
        iconTile.layer?.backgroundColor = Palette.selection.cgColor
        iconTile.layer?.cornerRadius = 12
        iconView.symbolConfiguration = .init(pointSize: 21, weight: .medium)
        iconView.contentTintColor = Palette.ink
        iconView.translatesAutoresizingMaskIntoConstraints = false
        iconTile.addSubview(iconView)
        titleLabel.font = .systemFont(ofSize: 21, weight: .bold)
        titleLabel.textColor = Palette.ink
        bodyLabel.font = .systemFont(ofSize: 13.5)
        bodyLabel.textColor = Palette.ink.withAlphaComponent(0.72)
        bodyLabel.isSelectable = false
        progress.spacing = 6
        extras.orientation = .vertical
        extras.alignment = .leading
        extras.spacing = 8

        let text = NSStackView(views: [iconTile, titleLabel, bodyLabel, extras])
        text.orientation = .vertical
        text.alignment = .leading
        text.spacing = 12
        text.setCustomSpacing(16, after: iconTile)

        backButton.target = self
        backButton.action = #selector(goBack)
        backButton.bezelStyle = .rounded
        nextButton.target = self
        nextButton.action = #selector(goNext)
        nextButton.bezelStyle = .rounded
        nextButton.keyEquivalent = "\r"
        let spacer = NSView()
        spacer.setContentHuggingPriority(.defaultLow, for: .horizontal)
        let footer = NSStackView(views: [progress, spacer, backButton, nextButton])

        for view in [text, footer] {
            view.translatesAutoresizingMaskIntoConstraints = false
            content.addSubview(view)
        }
        NSLayoutConstraint.activate([
            iconTile.widthAnchor.constraint(equalToConstant: 48),
            iconTile.heightAnchor.constraint(equalToConstant: 48),
            iconView.centerXAnchor.constraint(equalTo: iconTile.centerXAnchor),
            iconView.centerYAnchor.constraint(equalTo: iconTile.centerYAnchor),
            text.topAnchor.constraint(equalTo: content.topAnchor, constant: 40),
            text.leadingAnchor.constraint(equalTo: content.leadingAnchor, constant: 24),
            text.widthAnchor.constraint(equalToConstant: Self.contentWidth),
            bodyLabel.widthAnchor.constraint(equalToConstant: Self.contentWidth),
            footer.leadingAnchor.constraint(equalTo: text.leadingAnchor),
            footer.trailingAnchor.constraint(equalTo: text.trailingAnchor),
            footer.bottomAnchor.constraint(equalTo: content.bottomAnchor, constant: -20)
        ])
    }

    private func showStep() {
        extras.arrangedSubviews.forEach { $0.removeFromSuperview() }
        switch step {
        case .welcome:
            titleLabel.stringValue = tr("歡迎使用 Markway", "Welcome to Markway")
            bodyLabel.stringValue = tr("""
            Markway 用「工作區」分開不同用途的書籤，例如個人和公司。

            點左側（視窗較窄時在上方）的名稱可以切換工作區，點書籤就會開啟網站。

            第一次使用時，已經放好一些常用網站當範例。不需要的話，在書籤上按右鍵就能刪除。
            """, """
            Markway keeps bookmarks for different purposes apart in workspaces, such as Personal and Work.

            Click a name on the left (at the top in a narrow window) to switch workspaces. Click a bookmark to open the site.

            A few popular sites are already there as examples. If you don't need them, right-click a bookmark to delete it.
            """)
        case .tags:
            titleLabel.stringValue = tr("用標籤找書籤", "Find bookmarks by tag")
            bodyLabel.stringValue = tr("""
            點左側或搜尋框下方的標籤，就只會列出有這個標籤的書籤。

            標籤可以用「/」分層，例如「影音/影片」。點「影音」會包含底下所有標籤，並展開下一層。

            要修改標籤，在書籤上按右鍵 →「編輯…」。
            """, """
            Click a tag on the left, or below the search field, to list only the bookmarks that have it.

            Tags can have levels separated by “/”, such as “media/video”. Clicking “media” includes everything below it and shows the next level.

            To change tags, right-click a bookmark → “Edit…”.
            """)
        case .browsers:
            titleLabel.stringValue = tr("每個工作區用不同的瀏覽器", "A browser for each workspace")
            bodyLabel.stringValue = tr("""
            選擇每個工作區要用哪個瀏覽器開啟連結。Chrome、Edge 等瀏覽器還可以選設定檔，公司和個人的帳號就不會混在一起。

            兩邊都會用的網站，在書籤上按右鍵 →「移到共用」。它會出現在每個工作區，並用你目前工作區的瀏覽器開啟。

            之後想改瀏覽器，在工作區上按右鍵 →「連結開啟方式」。
            """, """
            Choose which browser opens each workspace's links. In browsers such as Chrome and Edge you can also choose a profile, so work and personal accounts stay apart.

            For sites you need in both, right-click the bookmark → “Move to Shared”. It is listed in every workspace and opens in the current one's browser.

            To change the browser later, right-click a workspace → “Open Links With”.
            """)
            // More would not fit; the rest can be set from their context menu.
            model.workspaces.prefix(4).forEach { extras.addArrangedSubview(browserRow(for: $0)) }
        case .importing:
            titleLabel.stringValue = tr("匯入原有的書籤", "Import your bookmarks")
            bodyLabel.stringValue = tr("""
            可以直接讀取瀏覽器裡的書籤，不會更動原本的內容。匯入後會建立新的工作區。

            Safari 和 Firefox 請先匯出成 HTML 檔，再到「設定」匯入。

            現在不匯入也沒關係，之後可以在「設定」裡找到。
            """, """
            Markway can read the bookmarks in your browsers without changing them. Each import creates a new workspace.

            For Safari and Firefox, export an HTML file first, then import it in Settings.

            You can skip this and do it later in Settings.
            """)
            let button = NSButton(title: tr("從已安裝的瀏覽器匯入…", "Import from an Installed Browser…"), target: self, action: #selector(chooseImport(_:)))
            button.bezelStyle = .rounded
            extras.addArrangedSubview(button)
            extras.addArrangedSubview(importStatus)
        case .done:
            titleLabel.stringValue = tr("完成了", "You're all set")
            bodyLabel.stringValue = tr("""
            • 按 ⌘F 搜尋所有工作區，用 ↑ ↓ 選擇，按 Enter 開啟
            • 按 ⌘K 輸入名稱切換工作區，或用 ⌘1 到 ⌘9 切換前 9 個
            • 在瀏覽器按 ⌃⇧⌘B 收藏目前的網頁，或複製網址後按「貼上連結」
            • 在任何 app 按 ⌃⌘B 搜尋書籤，按 ⇧⌘B 顯示或隱藏 Markway
            • 想當成導航首頁，從選單「檔案」→「從範例新增工作區」挑一個

            想再看一次，可以從上方選單「說明」→「使用教學…」打開。
            """, """
            • Press ⌘F to search all workspaces, ↑ ↓ to choose, Enter to open
            • Press ⌘K to switch workspace by name, or ⌘1 to ⌘9 for the first nine
            • Press ⌃⇧⌘B in a browser to save the page, or copy an address and click “Paste Link”
            • Press ⌃⌘B in any app to search, and ⇧⌘B to show or hide Markway
            • For a start page, choose File → “New Workspace from Example”

            To see this again, choose Help → “Tutorial…” in the menu bar.
            """)
            extras.addArrangedSubview(dontShowAgain)
        }
        let symbols = ["bookmark.fill", "number", "globe", "square.and.arrow.down", "checkmark"]
        iconView.image = NSImage(systemSymbolName: symbols[step.rawValue], accessibilityDescription: nil)
        progress.arrangedSubviews.forEach { $0.removeFromSuperview() }
        for index in 0..<Step.allCases.count {
            let isCurrent = index == step.rawValue
            let dot = NSView()
            dot.wantsLayer = true
            dot.layer?.cornerRadius = 3
            dot.layer?.backgroundColor = (isCurrent ? Palette.accent : Palette.ink.withAlphaComponent(0.15)).cgColor
            dot.widthAnchor.constraint(equalToConstant: isCurrent ? 18 : 6).isActive = true
            dot.heightAnchor.constraint(equalToConstant: 6).isActive = true
            progress.addArrangedSubview(dot)
        }
        progress.setAccessibilityElement(true)
        progress.setAccessibilityRole(.staticText)
        progress.setAccessibilityValue(tr("第 \(step.rawValue + 1) 步，共 \(Step.allCases.count) 步", "Step \(step.rawValue + 1) of \(Step.allCases.count)"))
        backButton.isHidden = step == .welcome
        nextButton.title = step == .done ? tr("開始使用", "Get Started") : tr("下一步", "Next")
    }

    private func browserRow(for workspace: Workspace) -> NSView {
        let name = NSTextField(labelWithString: workspace.name)
        name.font = .systemFont(ofSize: 13, weight: .semibold)
        name.lineBreakMode = .byTruncatingTail
        name.widthAnchor.constraint(equalToConstant: 110).isActive = true
        let target = workspace.browserBundleId.map {
            BrowserTarget(bundleId: $0, profile: workspace.browserProfiles[$0])
        }
        let title = (target.map(BrowserManager.displayName) ?? tr("預設瀏覽器", "Default browser")) + " ▾"
        let button = BrowserChoiceButton(title: title, target: self, action: #selector(chooseBrowser(_:)))
        button.workspaceId = workspace.id
        button.bezelStyle = .rounded
        button.lineBreakMode = .byTruncatingTail
        button.widthAnchor.constraint(equalToConstant: 240).isActive = true
        button.setAccessibilityLabel(tr("「\(workspace.name)」的瀏覽器：\(title)", "Browser for \(workspace.name): \(title)"))
        return NSStackView(views: [name, button])
    }

    @objc private func chooseBrowser(_ sender: BrowserChoiceButton) {
        guard let workspace = model.workspaces.first(where: { $0.id == sender.workspaceId }) else { return }
        let menu = BrowserMenu.forWorkspace(workspace) { [weak self] target in
            self?.model.setWorkspaceBrowser(id: workspace.id, bundleId: target?.bundleId, profile: target?.profile)
            self?.showStep()
        }
        menu.popUp(positioning: nil, at: NSPoint(x: 0, y: sender.bounds.maxY), in: sender)
    }

    @objc private func chooseImport(_ sender: NSButton) {
        let menu = BrowserMenu.importSources { [weak self] target, title, directory in
            guard let self else { return }
            do {
                let count = try self.model.importBookmarks(from: directory, title: title, target: target)
                self.importStatus.stringValue = count == 0
                    ? tr("「\(title)」裡沒有書籤。", "There are no bookmarks in \(title).")
                    : tr("已匯入 \(count) 個連結到工作區「\(title)」。", "Imported " + plural(count, "link") + " into the workspace “\(title)”.")
            } catch {
                self.importStatus.stringValue = tr("無法讀取書籤：\(error.localizedDescription)", "Could not read the bookmarks: \(error.localizedDescription)")
            }
            self.importStatus.isHidden = false
        }
        menu.popUp(positioning: nil, at: NSPoint(x: 0, y: sender.bounds.maxY), in: sender)
    }

    @objc private func goBack() {
        move(by: -1)
    }

    @objc private func goNext() {
        guard step == .done else { return move(by: 1) }
        UserDefaults.standard.set(dontShowAgain.state == .on, forKey: UserDefaultsKeys.tutorialDismissed)
        close()
    }

    private func move(by offset: Int) {
        guard let next = Step(rawValue: step.rawValue + offset) else { return }
        step = next
        showStep()
    }
}

private final class BrowserChoiceButton: NSButton {
    var workspaceId: UUID?
}
