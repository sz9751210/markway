import Foundation

/// The bookmarks a new installation starts with.
enum SampleBookmarks {
    static func workspaces() -> [Workspace] {
        [
            Workspace(id: UUID(), name: tr("個人", "Personal"), colorId: .ruby, items: [
                folder(tr("每天會用", "Every day"), [
                    link("Google", "https://www.google.com", [tr("工具/搜尋", "tools/search")]),
                    link("Gmail", "https://mail.google.com", [tr("工具/信箱", "tools/mail")]),
                    link(tr("Google 地圖", "Google Maps"), "https://www.google.com/maps", [tr("生活/地圖", "life/maps")])
                ]),
                folder(tr("影音", "Media"), [
                    link("YouTube", "https://www.youtube.com", [tr("影音/影片", "media/video")]),
                    link("Spotify", "https://open.spotify.com", [tr("影音/音樂", "media/music")])
                ]),
                link(tr("維基百科", "Wikipedia"), tr("https://zh.wikipedia.org", "https://en.wikipedia.org"), [tr("學習", "learning")])
            ]),
            Workspace(id: UUID(), name: tr("公司", "Work"), colorId: .ocean, items: [
                folder(tr("日常工作", "Daily work"), [
                    link(tr("Google 日曆", "Google Calendar"), "https://calendar.google.com", [tr("工作/行程", "work/schedule")]),
                    link(tr("Google 雲端硬碟", "Google Drive"), "https://drive.google.com", [tr("工作/文件", "work/docs")]),
                    link("Google Meet", "https://meet.google.com", [tr("工作/會議", "work/meetings")])
                ]),
                folder(tr("開發", "Development"), [
                    link("GitHub", "https://github.com", [tr("開發/程式碼", "dev/code")]),
                    link("MDN", "https://developer.mozilla.org", [tr("開發/前端", "dev/web"), tr("學習", "learning")])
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
