import Foundation

/// Workspaces next to each other with the same group name, or one workspace without a group.
struct WorkspaceBlock: Equatable {
    let group: String?
    var workspaces: [Workspace]
}

enum WorkspaceGroups {
    /// Splits workspaces into blocks. A group sits where its first workspace is.
    static func blocks(_ workspaces: [Workspace]) -> [WorkspaceBlock] {
        var blocks: [WorkspaceBlock] = []
        for workspace in workspaces {
            if let group = workspace.group, let index = blocks.firstIndex(where: { $0.group == group }) {
                blocks[index].workspaces.append(workspace)
            } else {
                blocks.append(WorkspaceBlock(group: workspace.group, workspaces: [workspace]))
            }
        }
        return blocks
    }

    /// Keeps the members of each group together.
    static func gathered(_ workspaces: [Workspace]) -> [Workspace] {
        blocks(workspaces).flatMap(\.workspaces)
    }

    static func names(_ workspaces: [Workspace]) -> [String] {
        blocks(workspaces).compactMap(\.group)
    }

    /// Moves a workspace one place. Inside a group it stays in the group; outside, it steps over whole groups.
    /// Returns `nil` when it is already at the end.
    static func moving(_ id: UUID, by offset: Int, in workspaces: [Workspace]) -> [Workspace]? {
        var blocks = blocks(workspaces)
        guard let block = blocks.firstIndex(where: { $0.workspaces.contains { $0.id == id } }) else { return nil }
        if blocks[block].group != nil {
            let index = blocks[block].workspaces.firstIndex { $0.id == id }!
            guard blocks[block].workspaces.indices.contains(index + offset) else { return nil }
            blocks[block].workspaces.swapAt(index, index + offset)
        } else {
            guard blocks.indices.contains(block + offset) else { return nil }
            blocks.swapAt(block, block + offset)
        }
        return blocks.flatMap(\.workspaces)
    }

    static func movingGroup(_ name: String, by offset: Int, in workspaces: [Workspace]) -> [Workspace]? {
        var blocks = blocks(workspaces)
        guard let index = blocks.firstIndex(where: { $0.group == name }), blocks.indices.contains(index + offset) else { return nil }
        blocks.swapAt(index, index + offset)
        return blocks.flatMap(\.workspaces)
    }
}
