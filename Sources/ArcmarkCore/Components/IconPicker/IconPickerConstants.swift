import AppKit

/// The icons to pick from. The words of each group can be searched for.
@MainActor
enum IconPickerConstants {
    typealias Group = (words: String, icons: [String])

    static let emojiGroups: [Group] = [
        ("表情 心情 face smile", ["😀", "😂", "🥹", "😍", "🤩", "😎", "🥳", "😤", "🤯", "🥺"]),
        ("手 人物 hand people", ["👋", "👍", "👎", "✌️", "🤞", "💪", "🙏", "🧑‍💻", "🧠", "👀"]),
        ("愛心 heart", ["❤️", "🧡", "💛", "💚", "💙", "💜", "🖤", "🤍", "💔", "💯"]),
        ("動物 animal", ["🐶", "🐱", "🐻", "🦊", "🐼", "🐨", "🦁", "🐸", "🐙", "🦋"]),
        ("自然 天氣 nature weather", ["🌸", "🌺", "🌻", "🌲", "🍀", "🌈", "⚡", "🔥", "❄️", "🌊"]),
        ("食物 飲料 food drink", ["🍎", "🍕", "🍔", "🌮", "🍣", "🍩", "☕", "🧋", "🍷", "🍺"]),
        ("物品 object", ["💡", "📱", "💻", "🎧", "📷", "🔑", "💎", "🧲", "🔔", "📌"]),
        ("活動 旅行 travel", ["🚀", "✈️", "🏠", "🏔️", "⛵", "🎯", "🎮", "🎵", "🎬", "📚"]),
        ("符號 旗子 慶祝 symbol flag", ["⭐", "🌟", "✨", "💫", "🏆", "🎉", "🎊", "🏁", "🚩", "🔮"]),
    ]

    static let symbolGroups: [Group] = [
        ("常用 收藏 favorite", ["star.fill", "heart.fill", "bookmark.fill", "tag.fill", "pin.fill", "flag.fill", "bolt.fill", "flame.fill", "sparkles", "crown.fill", "trophy.fill", "rosette", "bell.fill", "eye.fill"]),
        ("工作 辦公 時間 work office time", ["briefcase.fill", "building.2.fill", "calendar", "clock.fill", "timer", "alarm.fill", "hourglass", "checklist", "checkmark.seal.fill", "signature", "paperclip", "newspaper.fill", "person.text.rectangle.fill", "printer.fill"]),
        ("檔案 資料夾 file folder", ["folder.fill", "folder.badge.gearshape", "folder.badge.person.crop", "doc.fill", "doc.text.fill", "doc.on.doc.fill", "doc.richtext.fill", "archivebox.fill", "tray.fill", "tray.full.fill", "externaldrive.fill", "internaldrive.fill", "note.text", "list.bullet", "square.stack.fill", "books.vertical.fill"]),
        ("溝通 訊息 郵件 message mail", ["envelope.fill", "paperplane.fill", "bubble.left.fill", "bubble.left.and.bubble.right.fill", "phone.fill", "video.fill", "mic.fill", "megaphone.fill", "at", "quote.bubble.fill"]),
        ("影音 音樂 照片 media music photo", ["play.fill", "pause.fill", "play.rectangle.fill", "film.fill", "tv.fill", "music.note", "music.note.list", "headphones", "speaker.wave.2.fill", "camera.fill", "photo.fill", "photo.on.rectangle.angled", "radio.fill", "ticket.fill", "theatermasks.fill"]),
        ("開發 程式 code developer", ["chevron.left.forwardslash.chevron.right", "curlybraces", "terminal.fill", "server.rack", "cpu.fill", "memorychip.fill", "network", "ladybug.fill", "ant.fill", "cube.fill", "shippingbox.fill", "puzzlepiece.fill", "link", "command", "function", "number"]),
        ("裝置 科技 device tech", ["desktopcomputer", "laptopcomputer", "iphone", "ipad", "applewatch", "gamecontroller.fill", "keyboard.fill", "wifi", "antenna.radiowaves.left.and.right", "battery.100", "icloud.fill", "globe"]),
        ("工具 設定 tool settings", ["wrench.fill", "wrench.and.screwdriver.fill", "hammer.fill", "screwdriver.fill", "paintbrush.fill", "paintpalette.fill", "scissors", "pencil", "eraser.fill", "ruler.fill", "magnifyingglass", "slider.horizontal.3", "gearshape.fill", "gearshape.2.fill", "wand.and.stars"]),
        ("購物 金錢 shopping money finance", ["cart.fill", "bag.fill", "basket.fill", "gift.fill", "creditcard.fill", "banknote.fill", "dollarsign.circle.fill", "bitcoinsign.circle.fill", "percent", "building.columns.fill", "storefront.fill"]),
        ("人物 家庭 people", ["person.fill", "person.2.fill", "person.3.fill", "person.crop.circle.fill", "hand.thumbsup.fill", "hand.raised.fill", "brain.head.profile", "face.smiling.inverse"]),
        ("學習 閱讀 study read education", ["book.fill", "book.closed.fill", "text.book.closed.fill", "graduationcap.fill", "studentdesk", "backpack.fill", "globe.asia.australia.fill", "character.book.closed.fill", "atom", "lightbulb.fill"]),
        ("居家 生活 home life", ["house.fill", "bed.double.fill", "sofa.fill", "lamp.desk.fill", "washer.fill", "shower.fill", "key.fill", "lock.fill", "trash.fill", "umbrella.fill", "tshirt.fill"]),
        ("食物 飲料 food drink", ["fork.knife", "cup.and.saucer.fill", "mug.fill", "wineglass.fill", "takeoutbag.and.cup.and.straw.fill", "birthday.cake.fill", "carrot.fill"]),
        ("健康 運動 health sport", ["cross.fill", "pills.fill", "stethoscope", "heart.text.square.fill", "figure.walk", "figure.run", "dumbbell.fill", "sportscourt.fill", "soccerball", "basketball.fill"]),
        ("交通 旅行 地圖 travel map", ["car.fill", "bus.fill", "tram.fill", "airplane", "ferry.fill", "bicycle", "fuelpump.fill", "map.fill", "mappin.and.ellipse", "location.fill", "suitcase.fill", "tent.fill"]),
        ("自然 天氣 動物 nature weather animal", ["leaf.fill", "tree.fill", "drop.fill", "snowflake", "cloud.fill", "cloud.rain.fill", "sun.max.fill", "moon.fill", "mountain.2.fill", "pawprint.fill", "hare.fill", "tortoise.fill", "bird.fill", "fish.fill"]),
        ("圖表 數據 chart data", ["chart.bar.fill", "chart.pie.fill", "chart.line.uptrend.xyaxis", "chart.xyaxis.line", "gauge.medium", "speedometer", "tablecells.fill"]),
        ("形狀 箭頭 符號 shape arrow symbol", ["circle.fill", "square.fill", "triangle.fill", "diamond.fill", "hexagon.fill", "seal.fill", "shield.fill", "infinity", "arrow.right", "arrow.up.right", "arrow.down.circle.fill", "arrow.triangle.2.circlepath", "power", "checkmark.circle.fill", "xmark.circle.fill", "plus.circle.fill", "minus.circle.fill", "questionmark.circle.fill", "exclamationmark.triangle.fill", "info.circle.fill", "keyboard"]),
    ]

    /// Older systems lack some symbols.
    static let sfSymbols = unique(symbolGroups.flatMap(\.icons)).filter(isSymbol)

    static let emojis = unique(emojiGroups.flatMap(\.icons))

    /// Every emoji made of one character, with its English name.
    private static let allEmojis: [(emoji: String, name: String)] = (0x2190...0x1FAFF).compactMap { value in
        guard let scalar = Unicode.Scalar(value), scalar.properties.isEmoji, !scalar.properties.isEmojiModifier,
              !(0x1F1E6...0x1F1FF).contains(value), let name = scalar.properties.name else { return nil }
        return (String(scalar) + (scalar.properties.isEmojiPresentation ? "" : "\u{FE0F}"), name.lowercased())
    }

    /// Matches the group, the English name, or emoji typed or pasted into the search.
    static func emojis(matching text: String) -> [String] {
        let query = text.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        guard !query.isEmpty else { return emojis }
        let typed = query.filter { character in
            character.unicodeScalars.contains { $0.properties.isEmojiPresentation || $0.value == 0xFE0F }
        }.map(String.init)
        if !typed.isEmpty { return unique(typed) }
        return Array(unique(inGroups(emojiGroups, query) + allEmojis.filter { $0.name.contains(query) }.map(\.emoji)).prefix(160))
    }

    /// Matches the group or the name. The full name of any other symbol works too.
    static func symbols(matching text: String) -> [String] {
        let query = text.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        guard !query.isEmpty else { return sfSymbols }
        let found = inGroups(symbolGroups, query).filter(isSymbol) + sfSymbols.filter { $0.contains(query) }
        return unique(found + (isSymbol(query) ? [query] : []))
    }

    private static func inGroups(_ groups: [Group], _ query: String) -> [String] {
        groups.filter { $0.words.split(separator: " ").contains { $0.hasPrefix(query) } }.flatMap(\.icons)
    }

    private static func isSymbol(_ name: String) -> Bool {
        NSImage(systemSymbolName: name, accessibilityDescription: nil) != nil
    }

    private static func unique(_ icons: [String]) -> [String] {
        var seen = Set<String>()
        return icons.filter { seen.insert($0).inserted }
    }
}
