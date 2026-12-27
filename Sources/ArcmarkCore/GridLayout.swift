import AppKit

/// How a workspace lists its bookmarks. Each workspace, and each Mac, keeps its own.
enum BookmarkLayout: String, CaseIterable {
    case list, compact, grid

    var title: String {
        switch self {
        case .list: return tr("清單", "List")
        case .compact: return tr("緊湊清單", "Compact List")
        case .grid: return tr("格狀", "Grid")
        }
    }

    var symbol: String {
        switch self {
        case .list: return "list.bullet"
        case .compact: return "line.3.horizontal"
        case .grid: return "square.grid.2x2"
        }
    }

    static func addItems(to menu: NSMenu, current: BookmarkLayout, choose: @escaping (BookmarkLayout) -> Void) {
        for layout in allCases {
            let item = ActionMenuItem(title: layout.title, isOn: layout == current) { choose(layout) }
            item.image = NSImage(systemSymbolName: layout.symbol, accessibilityDescription: nil)
            menu.addItem(item)
        }
    }
}

/// What a row in the lists shows next to a bookmark's title, in every workspace.
enum RowDetail: String, CaseIterable {
    case address, tags, details

    var title: String {
        switch self {
        case .address: return tr("網址", "Address")
        case .tags: return tr("標籤", "Tags")
        case .details: return tr("說明", "Description")
        }
    }

    private var key: String { "rowDetail.\(rawValue)" }

    var isShown: Bool {
        get { UserDefaults.standard.object(forKey: key) as? Bool ?? (self != .details) }
        nonmutating set { UserDefaults.standard.set(newValue, forKey: key) }
    }

    static func addItems(to menu: NSMenu, onChange: @escaping () -> Void) {
        menu.addItem(.separator())
        let heading = NSMenuItem(title: tr("清單中顯示（所有工作區）", "Show in Lists (All Workspaces)"), action: nil, keyEquivalent: "")
        heading.isEnabled = false
        menu.addItem(heading)
        for detail in allCases {
            menu.addItem(ActionMenuItem(title: detail.title, isOn: detail.isShown) {
                detail.isShown.toggle()
                onChange()
            })
        }
    }
}

/// Places links as tiles in columns, and folders as rows across the whole width.
final class GridLayout: NSCollectionViewLayout {
    struct Item: Equatable {
        var isFolder: Bool
        var depth: Int
    }

    static let tileHeight: CGFloat = 98
    static let folderHeight: CGFloat = 36
    static let gap: CGFloat = 6
    private static let minimumTileWidth: CGFloat = 104

    /// What to place, in order.
    var items: () -> [Item] = { [] }
    private var frames: [NSRect] = []
    private var preparedWidth: CGFloat = 0

    static func frames(for items: [Item], width: CGFloat, top: CGFloat = 2, indent: CGFloat = 20) -> [NSRect] {
        var frames: [NSRect] = []
        var y = top
        var column = 0
        for (index, item) in items.enumerated() {
            let previous = index > 0 ? items[index - 1] : nil
            let x = CGFloat(item.depth) * indent
            let available = max(1, width - x)
            if item.isFolder {
                if let previous { y = frames[index - 1].maxY + (previous.isFolder ? 2 : gap) }
                frames.append(NSRect(x: 0, y: y, width: max(1, width), height: folderHeight))
                continue
            }
            let columns = max(1, Int((available + gap) / (minimumTileWidth + gap)))
            let tileWidth = ((available - CGFloat(columns - 1) * gap) / CGFloat(columns)).rounded(.down)
            if previous == item, column + 1 < columns {
                column += 1
            } else {
                column = 0
                if index > 0 { y = frames[index - 1].maxY + gap }
            }
            frames.append(NSRect(x: x + CGFloat(column) * (tileWidth + gap), y: y, width: tileWidth, height: tileHeight))
        }
        return frames
    }

    /// The item closest to a point, looking along its own line first.
    static func nearest(to point: NSPoint, in frames: [NSRect]) -> Int? {
        func distance(_ frame: NSRect) -> CGFloat {
            let dx = max(frame.minX - point.x, 0, point.x - frame.maxX)
            let dy = max(frame.minY - point.y, 0, point.y - frame.maxY)
            return dy * 10_000 + dx
        }
        return frames.indices.min { distance(frames[$0]) < distance(frames[$1]) }
    }

    func nearest(to point: NSPoint) -> Int? { Self.nearest(to: point, in: frames) }

    override func prepare() {
        super.prepare()
        preparedWidth = collectionView?.bounds.width ?? 0
        frames = Self.frames(for: items(), width: preparedWidth)
    }

    override var collectionViewContentSize: NSSize {
        NSSize(width: preparedWidth, height: (frames.last?.maxY ?? 0) + ListMetrics().overscrollBottom)
    }

    override func shouldInvalidateLayout(forBoundsChange newBounds: NSRect) -> Bool {
        newBounds.width != preparedWidth
    }

    override func layoutAttributesForItem(at indexPath: IndexPath) -> NSCollectionViewLayoutAttributes? {
        guard frames.indices.contains(indexPath.item) else { return nil }
        let attributes = NSCollectionViewLayoutAttributes(forItemWith: indexPath)
        attributes.frame = frames[indexPath.item]
        return attributes
    }

    override func layoutAttributesForElements(in rect: NSRect) -> [NSCollectionViewLayoutAttributes] {
        frames.indices.filter { frames[$0].intersects(rect) }.compactMap { layoutAttributesForItem(at: IndexPath(item: $0, section: 0)) }
    }

    override func layoutAttributesForDropTarget(at pointInCollectionView: NSPoint) -> NSCollectionViewLayoutAttributes? {
        nearest(to: pointInCollectionView).flatMap { layoutAttributesForItem(at: IndexPath(item: $0, section: 0)) }
    }

    // The list draws its own line where a dragged tile goes.
    override func layoutAttributesForInterItemGap(before indexPath: IndexPath) -> NSCollectionViewLayoutAttributes? {
        let attributes = NSCollectionViewLayoutAttributes(forInterItemGapBefore: indexPath)
        attributes.frame = .zero
        attributes.isHidden = true
        return attributes
    }
}
