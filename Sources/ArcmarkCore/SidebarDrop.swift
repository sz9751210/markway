import Foundation

/// What is being dragged in the sidebar.
enum SidebarDragItem: Equatable {
    case workspace(UUID)
    case group(String)
}

/// Where a dragged sidebar row would land, and how to show it.
struct SidebarDrop: Equatable {
    enum Mark: Equatable {
        case line(y: CGFloat, isIndented: Bool)
        case group(String)
    }

    /// The group to join; `nil` is the top level.
    var group: String?
    /// The workspace to land in front of; `nil` is the end of the group or list.
    var before: UUID?
    var mark: Mark

    /// The vertical extent of a block's rows, top down.
    struct BlockFrame {
        let group: String?
        let isCollapsed: Bool
        /// First workspace of the block, even if it is hidden.
        let firstId: UUID
        let header: ClosedRange<CGFloat>?
        let rows: [(id: UUID, extent: ClosedRange<CGFloat>)]

        var top: CGFloat { header?.lowerBound ?? rows[0].extent.lowerBound }
        var bottom: CGFloat { rows.last?.extent.upperBound ?? header!.upperBound }
    }

    static func find(for item: SidebarDragItem, y: CGFloat, in blocks: [BlockFrame]) -> SidebarDrop? {
        guard let last = blocks.last else { return nil }
        func between(_ index: Int) -> SidebarDrop {
            index < blocks.count
                ? SidebarDrop(before: blocks[index].firstId, mark: .line(y: blocks[index].top - 1, isIndented: false))
                : SidebarDrop(mark: .line(y: last.bottom + 1, isIndented: false))
        }
        guard let index = blocks.firstIndex(where: { y <= $0.bottom + 1 }) else { return between(blocks.count) }
        let block = blocks[index]
        guard case .workspace = item, let group = block.group, let header = block.header else {
            return between(y < (block.top + block.bottom) / 2 ? index : index + 1)
        }
        // The top edge of a group's header is the gap above the group.
        if y < header.lowerBound + (header.upperBound - header.lowerBound) * 0.3 { return between(index) }
        if y <= header.upperBound || block.isCollapsed { return SidebarDrop(group: group, mark: .group(group)) }
        for row in block.rows where y < (row.extent.lowerBound + row.extent.upperBound) / 2 {
            return SidebarDrop(group: group, before: row.id, mark: .line(y: row.extent.lowerBound - 1, isIndented: true))
        }
        return SidebarDrop(group: group, mark: .line(y: block.bottom + 1, isIndented: true))
    }
}
