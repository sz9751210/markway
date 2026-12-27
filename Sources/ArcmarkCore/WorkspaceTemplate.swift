import Foundation

/// Example workspaces to start from, laid out like a start page.
enum WorkspaceTemplate: CaseIterable {
    case daily, ai, developer, designer, student, media, travel, team

    /// The name of the workspace it makes, and of its menu item.
    var title: String {
        switch self {
        case .daily: return tr("每日導航", "Start Page")
        case .ai: return tr("AI 工具", "AI Tools")
        case .developer: return tr("開發者", "Developer")
        case .designer: return tr("設計師", "Designer")
        case .student: return tr("學習", "Learning")
        case .media: return tr("影音娛樂", "Entertainment")
        case .travel: return tr("旅行規劃", "Travel Planning")
        case .team: return tr("團隊入口", "Team Portal")
        }
    }

    var colorId: WorkspaceColorId {
        switch self {
        case .daily: return .ruby
        case .ai: return .indigo
        case .developer: return .graphite
        case .designer: return .ember
        case .student: return .moss
        case .media: return .coral
        case .travel: return .ocean
        case .team: return .tangerine
        }
    }

    var items: [Node] {
        switch self {
        case .daily:
            return [
                folder(tr("常用", "Everyday"), "star.fill", [
                    ("Google", "https://www.google.com"), ("Gmail", "https://mail.google.com"),
                    (tr("Google 日曆", "Google Calendar"), "https://calendar.google.com"),
                    (tr("Google 地圖", "Google Maps"), "https://www.google.com/maps"),
                    (tr("Google 翻譯", "Google Translate"), "https://translate.google.com"), ("ChatGPT", "https://chatgpt.com")
                ]),
                folder(tr("新聞", "News"), "newspaper.fill", tr([
                    ("Google 新聞", "https://news.google.com"), ("中央社", "https://www.cna.com.tw"), ("公視新聞", "https://news.pts.org.tw"), ("BBC 中文", "https://www.bbc.com/zhongwen/trad")
                ], [
                    ("Google News", "https://news.google.com"), ("BBC", "https://www.bbc.com"), ("Reuters", "https://www.reuters.com"), ("AP News", "https://apnews.com")
                ])),
                folder(tr("社群", "Social"), "person.2.fill", [
                    ("Facebook", "https://www.facebook.com"), ("Instagram", "https://www.instagram.com"), ("Threads", "https://www.threads.com"), ("X", "https://x.com"), ("Reddit", "https://www.reddit.com")
                ]),
                folder(tr("影音", "Media"), "play.rectangle.fill", [
                    ("YouTube", "https://www.youtube.com"), ("Netflix", "https://www.netflix.com"), ("Spotify", "https://open.spotify.com")
                ]),
                folder(tr("購物", "Shopping"), "cart.fill", tr([
                    ("蝦皮購物", "https://shopee.tw"), ("momo 購物網", "https://www.momoshop.com.tw"), ("PChome 24h", "https://24h.pchome.com.tw"), ("Amazon", "https://www.amazon.com")
                ], [
                    ("Amazon", "https://www.amazon.com"), ("eBay", "https://www.ebay.com"), ("Etsy", "https://www.etsy.com")
                ]))
            ]
        case .ai:
            return [
                folder(tr("對話", "Chat"), "bubble.left.and.bubble.right.fill", [
                    ("ChatGPT", "https://chatgpt.com"), ("Claude", "https://claude.ai"), ("Gemini", "https://gemini.google.com"), ("Copilot", "https://copilot.microsoft.com")
                ]),
                folder(tr("搜尋與研究", "Search and research"), "magnifyingglass", [
                    ("Perplexity", "https://www.perplexity.ai"), ("NotebookLM", "https://notebooklm.google.com")
                ]),
                folder(tr("圖片與影音", "Images and audio"), "photo.fill", [
                    ("Midjourney", "https://www.midjourney.com"), ("Runway", "https://runwayml.com"), ("Suno", "https://suno.com"), ("ElevenLabs", "https://elevenlabs.io")
                ]),
                folder(tr("模型與開發", "Models and development"), "cpu.fill", [
                    ("Hugging Face", "https://huggingface.co"), ("GitHub Copilot", "https://github.com/features/copilot"), ("Kaggle", "https://www.kaggle.com")
                ])
            ]
        case .developer:
            return [
                folder(tr("程式碼", "Code"), "chevron.left.forwardslash.chevron.right", [
                    ("GitHub", "https://github.com"), ("GitLab", "https://gitlab.com"), ("Stack Overflow", "https://stackoverflow.com"), ("CodePen", "https://codepen.io")
                ]),
                folder(tr("文件", "Docs"), "book.fill", [
                    ("MDN", "https://developer.mozilla.org"), ("DevDocs", "https://devdocs.io"), ("Can I use", "https://caniuse.com"), ("Docker Docs", "https://docs.docker.com"), ("Kubernetes", "https://kubernetes.io/docs")
                ]),
                folder(tr("雲端主控台", "Cloud consoles"), "icloud.fill", [
                    ("AWS", "https://console.aws.amazon.com"), ("Google Cloud", "https://console.cloud.google.com"), ("Azure", "https://portal.azure.com"), ("Cloudflare", "https://dash.cloudflare.com"), ("Vercel", "https://vercel.com")
                ]),
                folder(tr("套件", "Packages"), "shippingbox.fill", [
                    ("npm", "https://www.npmjs.com"), ("PyPI", "https://pypi.org"), ("Docker Hub", "https://hub.docker.com"), ("Homebrew", "https://brew.sh")
                ]),
                folder(tr("小工具", "Tools"), "wrench.and.screwdriver.fill", [
                    ("regex101", "https://regex101.com"), ("crontab.guru", "https://crontab.guru"), ("JSON Editor", "https://jsoneditoronline.org"), ("Excalidraw", "https://excalidraw.com")
                ])
            ]
        case .designer:
            return [
                folder(tr("設計工具", "Design tools"), "paintpalette.fill", [
                    ("Figma", "https://www.figma.com"), ("Canva", "https://www.canva.com"), ("Photopea", "https://www.photopea.com"), ("Framer", "https://www.framer.com")
                ]),
                folder(tr("靈感", "Inspiration"), "lightbulb.fill", [
                    ("Dribbble", "https://dribbble.com"), ("Behance", "https://www.behance.net"), ("Pinterest", "https://www.pinterest.com"), ("Awwwards", "https://www.awwwards.com")
                ]),
                folder(tr("圖片素材", "Photos"), "photo.fill", [
                    ("Unsplash", "https://unsplash.com"), ("Pexels", "https://www.pexels.com"), ("Pixabay", "https://pixabay.com")
                ]),
                folder(tr("字型與圖示", "Fonts and icons"), "textformat", [
                    ("Google Fonts", "https://fonts.google.com"), ("Lucide", "https://lucide.dev"), ("Font Awesome", "https://fontawesome.com")
                ]),
                folder(tr("配色", "Color"), "eyedropper.halffull", [
                    ("Coolors", "https://coolors.co"), ("Adobe Color", "https://color.adobe.com"), ("Color Hunt", "https://colorhunt.co")
                ])
            ]
        case .student:
            return [
                folder(tr("線上課程", "Courses"), "graduationcap.fill", [
                    ("Coursera", "https://www.coursera.org"), ("edX", "https://www.edx.org"), ("Khan Academy", "https://www.khanacademy.org"), ("MIT OpenCourseWare", "https://ocw.mit.edu")
                ]),
                folder(tr("查資料", "Research"), "magnifyingglass", [
                    (tr("維基百科", "Wikipedia"), tr("https://zh.wikipedia.org", "https://en.wikipedia.org")), (tr("Google 學術搜尋", "Google Scholar"), "https://scholar.google.com"), ("arXiv", "https://arxiv.org"), ("Wolfram Alpha", "https://www.wolframalpha.com")
                ]),
                folder(tr("語言", "Languages"), "character.book.closed.fill", [
                    ("Duolingo", "https://www.duolingo.com"), ("DeepL", "https://www.deepl.com"), ("Cambridge Dictionary", "https://dictionary.cambridge.org"), ("YouGlish", "https://youglish.com")
                ]),
                folder(tr("筆記與寫作", "Notes and writing"), "pencil", [
                    ("Notion", "https://www.notion.com"), (tr("Google 文件", "Google Docs"), "https://docs.google.com"), ("Overleaf", "https://www.overleaf.com"), ("Zotero", "https://www.zotero.org")
                ])
            ]
        case .media:
            return [
                folder(tr("影片", "Video"), "play.rectangle.fill", [
                    ("YouTube", "https://www.youtube.com"), ("Netflix", "https://www.netflix.com"), ("Disney+", "https://www.disneyplus.com"), ("Twitch", "https://www.twitch.tv")
                ]),
                folder(tr("音樂與 Podcast", "Music and podcasts"), "music.note", [
                    ("Spotify", "https://open.spotify.com"), ("Apple Music", "https://music.apple.com"), ("YouTube Music", "https://music.youtube.com"), ("SoundCloud", "https://soundcloud.com")
                ]),
                folder(tr("遊戲", "Games"), "gamecontroller.fill", [
                    ("Steam", "https://store.steampowered.com"), ("Epic Games", "https://store.epicgames.com"), ("Nintendo", "https://www.nintendo.com"), ("PlayStation", "https://www.playstation.com")
                ]),
                folder(tr("評分與介紹", "Ratings and reviews"), "star.fill", [
                    ("IMDb", "https://www.imdb.com"), ("Rotten Tomatoes", "https://www.rottentomatoes.com"), ("Metacritic", "https://www.metacritic.com"), ("Goodreads", "https://www.goodreads.com")
                ])
            ]
        case .travel:
            return [
                folder(tr("機票", "Flights"), "airplane", [
                    (tr("Google 航班", "Google Flights"), "https://www.google.com/travel/flights"), ("Skyscanner", "https://www.skyscanner.com"), ("Flightradar24", "https://www.flightradar24.com")
                ]),
                folder(tr("住宿", "Stays"), "bed.double.fill", [
                    ("Booking.com", "https://www.booking.com"), ("Agoda", "https://www.agoda.com"), ("Airbnb", "https://www.airbnb.com")
                ]),
                folder(tr("地圖與交通", "Maps and transport"), "map.fill", [
                    (tr("Google 地圖", "Google Maps"), "https://www.google.com/maps"), ("Rome2Rio", "https://www.rome2rio.com"), ("OpenStreetMap", "https://www.openstreetmap.org")
                ]),
                folder(tr("景點與行程", "Things to do"), "ticket.fill", [
                    ("Tripadvisor", "https://www.tripadvisor.com"), ("Klook", "https://www.klook.com"), ("KKday", "https://www.kkday.com"), ("Atlas Obscura", "https://www.atlasobscura.com")
                ]),
                folder(tr("行前準備", "Before you go"), "suitcase.fill", [
                    ("Windy", "https://www.windy.com"), ("XE", "https://www.xe.com"), (tr("時區換算", "Time zones"), "https://www.timeanddate.com/worldclock/")
                ])
            ]
        case .team:
            // example.com is reserved for examples, so nothing real opens until the addresses are changed.
            let change = tr("範例網址，請按右鍵 →「編輯…」換成你們的", "Example address. Right-click → “Edit…” to use your own")
            return [
                folder(tr("每天會用", "Every day"), "star.fill", [
                    ("Slack", "https://app.slack.com"), (tr("Google 日曆", "Google Calendar"), "https://calendar.google.com"), (tr("Google 雲端硬碟", "Google Drive"), "https://drive.google.com"), ("Google Meet", "https://meet.google.com")
                ]),
                folder(tr("內部系統", "Internal systems"), "building.2.fill", [
                    (tr("公司入口", "Intranet"), "https://intranet.example.com"), (tr("知識庫", "Wiki"), "https://wiki.example.com"), (tr("請假與報帳", "Leave and expenses"), "https://hr.example.com"), (tr("IT 支援", "IT support"), "https://support.example.com")
                ], details: change),
                folder(tr("專案", "Projects"), "checklist", [
                    ("Jira", "https://jira.example.com"), ("Confluence", "https://confluence.example.com"), ("GitLab", "https://gitlab.example.com")
                ], details: change),
                folder(tr("環境與監控", "Environments"), "server.rack", [
                    (tr("正式環境", "Production"), "https://www.example.com"), (tr("測試環境", "Staging"), "https://staging.example.com"), ("Grafana", "https://grafana.example.com")
                ], details: change)
            ]
        }
    }

    private func folder(_ name: String, _ symbol: String, _ links: [(title: String, url: String)], details: String = "") -> Node {
        .folder(Folder(id: UUID(), name: name, children: links.map {
            .link(Link(id: UUID(), title: $0.title, url: $0.url, details: details))
        }, isExpanded: true, customIcon: .sfSymbol(symbol)))
    }

    private func tr(_ zh: [(String, String)], _ en: [(String, String)]) -> [(String, String)] {
        AppLanguage.isChinese ? zh : en
    }

    private func tr(_ zh: String, _ en: String) -> String {
        ArcmarkCore.tr(zh, en)
    }
}
