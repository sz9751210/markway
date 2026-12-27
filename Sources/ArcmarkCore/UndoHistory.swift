import Foundation

/// The bookmarks as they were before a change, with what is needed to bring them back.
struct UndoStep {
    let name: String
    let state: AppState
    /// Text of the notes the change deleted. Their files are gone while the change is in effect.
    var deletedNotes: [UUID: String] = [:]
}

/// Steps back and forward. A new change clears the steps forward.
struct UndoHistory {
    static let limit = 50

    private(set) var undoSteps: [UndoStep] = []
    private(set) var redoSteps: [UndoStep] = []

    mutating func add(_ step: UndoStep) {
        undoSteps = (undoSteps + [step]).suffix(Self.limit)
        redoSteps = []
    }

    /// Takes the last step and keeps `current` so it can be redone.
    mutating func undo(current: AppState) -> UndoStep? {
        guard let step = undoSteps.popLast() else { return nil }
        redoSteps.append(UndoStep(name: step.name, state: current, deletedNotes: step.deletedNotes))
        return step
    }

    mutating func redo(current: AppState) -> UndoStep? {
        guard let step = redoSteps.popLast() else { return nil }
        undoSteps.append(UndoStep(name: step.name, state: current, deletedNotes: step.deletedNotes))
        return step
    }

    /// `past` with the icons fetched since, and without scheduled times that have gone by.
    static func restoring(_ past: AppState, over current: AppState, now: Date = Date()) -> AppState {
        let links = current.workspacesAndShared.flatMap { Tags.links(in: $0.items) + $0.pinnedLinks }
        let known = Dictionary(links.map { ($0.id, $0) }, uniquingKeysWith: { first, _ in first })
        func fixed(_ link: Link) -> Link {
            var link = link
            if link.faviconPath == nil, let newer = known[link.id], newer.url == link.url { link.faviconPath = newer.faviconPath }
            // Otherwise it would open right away.
            if let date = link.scheduledOpenAt, date <= now { link.scheduledOpenAt = nil }
            return link
        }
        var result = past
        result.shared.layout = current.shared.layout
        for index in result.workspaces.indices {
            // The layout is not part of any step.
            if let same = current.workspaces.first(where: { $0.id == result.workspaces[index].id }) { result.workspaces[index].layout = same.layout }
            result.workspaces[index].items = Tags.mapLinks(in: result.workspaces[index].items, fixed)
            result.workspaces[index].pinnedLinks = result.workspaces[index].pinnedLinks.map(fixed)
        }
        result.shared.items = Tags.mapLinks(in: result.shared.items, fixed)
        return result
    }
}
