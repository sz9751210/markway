import Foundation

/// The bookmarks a new installation starts with.
enum SampleBookmarks {
    static func workspaces() -> [Workspace] {
        [
            Workspace(id: UUID(), name: "個人", colorId: .ruby, items: [
                folder("每天會用", [
                    link("Google", "https://www.google.com", ["工具/搜尋"]),
                    link("Gmail", "https://mail.google.com", ["工具/信箱"]),
                    link("Google 地圖", "https://www.google.com/maps", ["生活/地圖"])
                ]),
                folder("影音", [
                    link("YouTube", "https://www.youtube.com", ["影音/影片"]),
                    link("Spotify", "https://open.spotify.com", ["影音/音樂"])
                ]),
                link("維基百科", "https://zh.wikipedia.org", ["學習"])
            ]),
            Workspace(id: UUID(), name: "公司", colorId: .ocean, items: [
                folder("日常工作", [
                    link("Google 日曆", "https://calendar.google.com", ["工作/行程"]),
                    link("Google 雲端硬碟", "https://drive.google.com", ["工作/文件"]),
                    link("Google Meet", "https://meet.google.com", ["工作/會議"])
                ]),
                folder("開發", [
                    link("GitHub", "https://github.com", ["開發/程式碼"]),
                    link("MDN", "https://developer.mozilla.org", ["開發/前端", "學習"])
                ])
            ])
        ]
    }

    private static func folder(_ name: String, _ children: [Node]) -> Node {
        .folder(Folder(id: UUID(), name: name, children: children, isExpanded: false))
    }

    private static func link(_ title: String, _ url: String, _ tags: [String]) -> Node {
        .link(Link(id: UUID(), title: title, url: url, tags: tags))
    }
}
