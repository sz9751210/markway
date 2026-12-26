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
    private let backButton = NSButton(title: "上一步", target: nil, action: nil)
    private let nextButton = NSButton(title: "下一步", target: nil, action: nil)
    private let dontShowAgain = NSButton(checkboxWithTitle: "不再顯示這個教學", target: nil, action: nil)
    private let importStatus = NSTextField(wrappingLabelWithString: "")

    init(model: AppModel) {
        self.model = model
        let window = NSWindow(contentRect: NSRect(x: 0, y: 0, width: 428, height: 440),
                              styleMask: [.titled, .closable, .fullSizeContentView], backing: .buffered, defer: false)
        window.title = "Markway 使用教學"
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
            titleLabel.stringValue = "歡迎使用 Markway"
            bodyLabel.stringValue = """
            Markway 用「工作區」分開不同用途的書籤，例如個人和公司。

            點左側（視窗較窄時在上方）的名稱可以切換工作區，點書籤就會開啟網站。

            第一次使用時，已經放好一些常用網站當範例。不需要的話，在書籤上按右鍵就能刪除。
            """
        case .tags:
            titleLabel.stringValue = "用標籤找書籤"
            bodyLabel.stringValue = """
            點左側或搜尋框下方的標籤，就只會列出有這個標籤的書籤。

            標籤可以用「/」分層，例如「影音/影片」。點「影音」會包含底下所有標籤，並展開下一層。

            要修改標籤，在書籤上按右鍵 →「編輯標籤…」。
            """
        case .browsers:
            titleLabel.stringValue = "每個工作區用不同的瀏覽器"
            bodyLabel.stringValue = """
            選擇每個工作區要用哪個瀏覽器開啟連結。Chrome、Edge 等瀏覽器還可以選設定檔，公司和個人的帳號就不會混在一起。

            兩邊都會用的網站，在書籤上按右鍵 →「移到共用」。它會出現在每個工作區，並用你目前工作區的瀏覽器開啟。

            之後想改瀏覽器，在工作區上按右鍵 →「連結開啟方式」。
            """
            // More would not fit; the rest can be set from their context menu.
            model.workspaces.prefix(4).forEach { extras.addArrangedSubview(browserRow(for: $0)) }
        case .importing:
            titleLabel.stringValue = "匯入原有的書籤"
            bodyLabel.stringValue = """
            可以直接讀取瀏覽器裡的書籤，不會更動原本的內容。匯入後會建立新的工作區。

            Safari 和 Firefox 請先匯出成 HTML 檔，再到「設定」匯入。

            現在不匯入也沒關係，之後可以在「設定」裡找到。
            """
            let button = NSButton(title: "從已安裝的瀏覽器匯入…", target: self, action: #selector(chooseImport(_:)))
            button.bezelStyle = .rounded
            extras.addArrangedSubview(button)
            extras.addArrangedSubview(importStatus)
        case .done:
            titleLabel.stringValue = "完成了"
            bodyLabel.stringValue = """
            • 按 ⌘F 搜尋所有工作區，用 ↑ ↓ 選擇，按 Enter 開啟
            • 按 ⌘K 輸入名稱切換工作區，或用 ⌘1 到 ⌘9 切換前 9 個
            • 在瀏覽器按 ⌃⇧⌘B 收藏目前的網頁，或複製網址後按「貼上連結」
            • 在任何 app 按 ⌃⌘B 搜尋書籤，按 ⇧⌘B 顯示或隱藏 Markway

            想再看一次，可以從上方選單「說明」→「使用教學…」打開。
            """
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
        progress.setAccessibilityValue("第 \(step.rawValue + 1) 步，共 \(Step.allCases.count) 步")
        backButton.isHidden = step == .welcome
        nextButton.title = step == .done ? "開始使用" : "下一步"
    }

    private func browserRow(for workspace: Workspace) -> NSView {
        let name = NSTextField(labelWithString: workspace.name)
        name.font = .systemFont(ofSize: 13, weight: .semibold)
        name.lineBreakMode = .byTruncatingTail
        name.widthAnchor.constraint(equalToConstant: 110).isActive = true
        let target = workspace.browserBundleId.map {
            BrowserTarget(bundleId: $0, profile: workspace.browserProfiles[$0])
        }
        let title = (target.map(BrowserManager.displayName) ?? "預設瀏覽器") + " ▾"
        let button = BrowserChoiceButton(title: title, target: self, action: #selector(chooseBrowser(_:)))
        button.workspaceId = workspace.id
        button.bezelStyle = .rounded
        button.lineBreakMode = .byTruncatingTail
        button.widthAnchor.constraint(equalToConstant: 240).isActive = true
        button.setAccessibilityLabel("「\(workspace.name)」的瀏覽器：\(title)")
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
                    ? "「\(title)」裡沒有書籤。"
                    : "已匯入 \(count) 個連結到工作區「\(title)」。"
            } catch {
                self.importStatus.stringValue = "無法讀取書籤：\(error.localizedDescription)"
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
