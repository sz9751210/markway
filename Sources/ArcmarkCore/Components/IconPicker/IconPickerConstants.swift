import AppKit

/// The icons to pick from. The title and words of each group can be searched for.
@MainActor
enum IconPickerConstants {
    struct Group {
        let zh: String, en: String, words: String
        let icons: [String]
        var title: String { tr(zh, en) }

        func matches(_ query: String) -> Bool {
            "\(zh) \(en) \(words)".lowercased().split(separator: " ").contains { $0.hasPrefix(query) }
        }
    }

    /// Shown first. The words make these easier to find.
    private static let favoriteEmojis: [(words: String, icons: [String])] = [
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

    static let symbolGroups: [Group] = IconPickerSymbols.groups.map { group in
        // Older systems lack some symbols.
        Group(zh: group.zh, en: group.en, words: group.words, icons: group.icons.split(separator: " ").map(String.init).filter(isSymbol))
    }

    static let sfSymbols = unique(symbolGroups.flatMap(\.icons))

    /// Every emoji this Mac can draw, by kind.
    static let emojiGroups: [Group] = {
        let kinds: [(zh: String, en: String, words: String, ranges: [ClosedRange<UInt32>])] = [
            ("表情", "Faces", "臉 心情 face smile", [0x1F600...0x1F644, 0x1F910...0x1F917, 0x1F920...0x1F925, 0x1F927...0x1F92F, 0x1F970...0x1F97A, 0x1F9D0...0x1F9D0, 0x1FAE0...0x1FAEF, 0x2639...0x263A, 0x1F479...0x1F480, 0x1F4A9...0x1F4A9]),
            ("人物", "People", "手 身體 hand body", [0x1F440...0x1F450, 0x1F464...0x1F478, 0x1F481...0x1F487, 0x1F4AA...0x1F4AA, 0x1F574...0x1F575, 0x1F57A...0x1F57A, 0x1F590...0x1F596, 0x1F645...0x1F64F, 0x1F90C...0x1F90C, 0x1F90F...0x1F90F, 0x1F918...0x1F91F, 0x1F926...0x1F926, 0x1F930...0x1F939, 0x1F9B4...0x1F9BB, 0x1F9CC...0x1F9CF, 0x1F9D1...0x1F9E0, 0x1FAC0...0x1FAC5, 0x1FAF0...0x1FAFF, 0x261D...0x261D, 0x270A...0x270D]),
            ("愛心", "Hearts", "愛 love heart", [0x1F48B...0x1F48C, 0x1F493...0x1F49F, 0x1F90D...0x1F90E, 0x1F9E1...0x1F9E1, 0x1FA75...0x1FA77, 0x2763...0x2764]),
            ("動物", "Animals", "animal", [0x1F400...0x1F43F, 0x1F54A...0x1F54A, 0x1F577...0x1F578, 0x1F980...0x1F9AE, 0x1FAB0...0x1FAB3, 0x1FABC...0x1FABF, 0x1FACE...0x1FACF]),
            ("自然", "Nature", "植物 天氣 plant weather", [0x1F300...0x1F32C, 0x1F330...0x1F344, 0x1F490...0x1F490, 0x1F525...0x1F525, 0x1FAB4...0x1FABB, 0x2600...0x2604, 0x2614...0x2614, 0x2618...0x2618, 0x26A1...0x26A1, 0x26C4...0x26C8, 0x2744...0x2744, 0x2B50...0x2B50, 0x1FA90...0x1FA90]),
            ("食物", "Food", "飲料 水果 drink fruit", [0x1F32D...0x1F32F, 0x1F345...0x1F37F, 0x1F382...0x1F382, 0x1F950...0x1F96F, 0x1F9C0...0x1F9CB, 0x1FAD0...0x1FADF, 0x2615...0x2615]),
            ("活動", "Activities", "運動 遊戲 慶祝 音樂 sport game party music", [0x1F380...0x1F381, 0x1F383...0x1F3CF, 0x1F3D0...0x1F3D3, 0x1F3F8...0x1F3F9, 0x1F579...0x1F579, 0x1F93A...0x1F94F, 0x1F9E7...0x1F9E9, 0x1FA70...0x1FA71, 0x1FA80...0x1FA89, 0x26BD...0x26BE, 0x26F3...0x26F3, 0x26F7...0x26F9]),
            ("旅行", "Travel", "交通 地點 建築 place building transport", [0x1F3D4...0x1F3F0, 0x1F54B...0x1F54D, 0x1F5FA...0x1F5FF, 0x1F680...0x1F6AA, 0x1F6B2...0x1F6B2, 0x1F6B4...0x1F6B6, 0x1F6CB...0x1F6CF, 0x1F6D5...0x1F6DF, 0x1F6E3...0x1F6FC, 0x26EA...0x26EA, 0x26F0...0x26F2, 0x26F4...0x26F5, 0x26FA...0x26FD, 0x2708...0x2708, 0x2693...0x2693]),
            ("時鐘", "Clocks", "時間 time clock", [0x1F550...0x1F567, 0x1F570...0x1F570, 0x231A...0x231B, 0x23F0...0x23F3]),
            ("物品", "Objects", "工具 衣服 辦公 object tool clothes office", [0x1F451...0x1F463, 0x1F484...0x1F484, 0x1F488...0x1F492, 0x1F4A1...0x1F4A3, 0x1F4B0...0x1F4FF, 0x1F507...0x1F517, 0x1F526...0x1F52E, 0x1F56F...0x1F573, 0x1F576...0x1F576, 0x1F587...0x1F5F3, 0x1F6BD...0x1F6C1, 0x1F6D2...0x1F6D2, 0x1F6E0...0x1F6E2, 0x1F97B...0x1F97F, 0x1F9AF...0x1F9AF, 0x1F9BC...0x1F9BF, 0x1F9E2...0x1F9FF, 0x1FA72...0x1FA74, 0x1FA78...0x1FA7C, 0x1FA91...0x1FAAF, 0x1F3F7...0x1F3F7, 0x1F3FA...0x1F3FA, 0x2328...0x2328, 0x260E...0x260E, 0x2692...0x2692, 0x2694...0x2699, 0x26B0...0x26B1, 0x2702...0x2702, 0x2709...0x2709, 0x270F...0x2712]),
        ]
        var byKind = [[String]](repeating: [], count: kinds.count), symbols: [String] = []
        for emoji in allEmojis {
            if let kind = kinds.firstIndex(where: { $0.ranges.contains { $0.contains(emoji.value) } }) { byKind[kind].append(emoji.emoji) } else { symbols.append(emoji.emoji) }
        }
        return [Group(zh: "常用", en: "Favorites", words: "favorite", icons: favoriteEmojis.flatMap(\.icons))]
            + zip(kinds, byKind).map { Group(zh: $0.zh, en: $0.en, words: $0.words, icons: $1) }
            + [Group(zh: "符號", en: "Symbols", words: "標誌 symbol sign", icons: symbols),
               Group(zh: "旗子", en: "Flags", words: "國旗 國家 flag country", icons: flags.map(\.emoji))]
    }()

    static let emojis = unique(emojiGroups.flatMap(\.icons))

    /// Every emoji made of one character, with its English name.
    private static let allEmojis: [(emoji: String, name: String, value: UInt32)] = (UInt32(0x2190)...0x1FAFF).compactMap { value in
        guard let scalar = Unicode.Scalar(value), scalar.properties.isEmoji, !scalar.properties.isEmojiModifier,
              !(0x1F1E6...0x1F1FF).contains(value), let name = scalar.properties.name else { return nil }
        let emoji = String(scalar) + (scalar.properties.isEmojiPresentation ? "" : "\u{FE0F}")
        return canDraw(emoji) ? (emoji: emoji, name: name.lowercased(), value: value) : nil
    }

    /// The flags of countries and regions, with their names in both languages.
    private static let flags: [(emoji: String, name: String)] = Locale.Region.isoRegions.map(\.identifier).filter { code in
        code.count == 2 && code.unicodeScalars.allSatisfy { ("A"..."Z").contains($0) }
    }.sorted().compactMap { code in
        let emoji = String(String.UnicodeScalarView(code.unicodeScalars.compactMap { Unicode.Scalar(0x1F1E6 + $0.value - 65) }))
        guard canDraw(emoji) else { return nil }
        let names = ["zh-Hant", "en"].compactMap { Locale(identifier: $0).localizedString(forRegionCode: code) }
        return (emoji: emoji, name: names.joined(separator: " ").lowercased())
    }

    /// Newer emoji are missing from older systems, and not every region has a flag.
    private static func canDraw(_ emoji: String) -> Bool {
        let line = CTLineCreateWithAttributedString(NSAttributedString(string: emoji, attributes: [.font: emojiFont]))
        guard let runs = CTLineGetGlyphRuns(line) as? [CTRun], runs.count == 1, CTRunGetGlyphCount(runs[0]) == 1 else { return false }
        var glyph = CGGlyph()
        CTRunGetGlyphs(runs[0], CFRange(location: 0, length: 1), &glyph)
        let font = (CTRunGetAttributes(runs[0]) as NSDictionary)[kCTFontAttributeName as String] as? NSFont
        return glyph != 0 && font?.fontName == emojiFont.fontName
    }
    private static let emojiFont = NSFont(name: "AppleColorEmoji", size: 16) ?? .systemFont(ofSize: 16)

    /// Matches the group, the English name, a country, or emoji typed or pasted into the search.
    static func emojis(matching text: String) -> [String] {
        let query = text.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        guard !query.isEmpty else { return emojis }
        let typed = query.filter { character in
            character.unicodeScalars.contains { $0.properties.isEmojiPresentation || $0.value == 0xFE0F }
        }.map(String.init)
        if !typed.isEmpty { return unique(typed) }
        let favorites = favoriteEmojis.filter { $0.words.split(separator: " ").contains { $0.hasPrefix(query) } }.flatMap(\.icons)
        return unique(favorites + allEmojis.filter { $0.name.contains(query) }.map(\.emoji) + flags.filter { $0.name.contains(query) }.map(\.emoji)
            + emojiGroups.filter { $0.matches(query) }.flatMap(\.icons))
    }

    /// Matches the group or the name. The full name of any other symbol works too.
    static func symbols(matching text: String) -> [String] {
        let query = text.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        guard !query.isEmpty else { return sfSymbols }
        return unique(symbolGroups.filter { $0.matches(query) }.flatMap(\.icons) + sfSymbols.filter { $0.contains(query) } + (isSymbol(query) ? [query] : []))
    }

    private static func isSymbol(_ name: String) -> Bool {
        NSImage(systemSymbolName: name, accessibilityDescription: nil) != nil
    }

    private static func unique(_ icons: [String]) -> [String] {
        var seen = Set<String>()
        return icons.filter { seen.insert($0).inserted }
    }
}
