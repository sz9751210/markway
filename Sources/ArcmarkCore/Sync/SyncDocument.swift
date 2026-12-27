import Foundation

/// One value of a bookmark, folder, note or workspace, with when and on which Mac it was set.
struct SyncField: Codable, Equatable {
    var value: String
    var time: Int64
    var device: String

    enum CodingKeys: String, CodingKey { case value = "v", time = "t", device = "d" }

    func isNewer(than other: SyncField) -> Bool {
        (time, device, value) > (other.time, other.device, other.value)
    }
}

/// Everything that is synced, as separate values, so changes to different things on two Macs are both kept.
/// Merging gives the same result in any order, and for the same value the newest change wins.
/// Something missing means "not known here". Only a deletion mark deletes.
struct SyncDocument: Codable, Equatable {
    typealias Record = [String: SyncField]

    enum Key {
        static let kind = "kind", name = "name", url = "url", tags = "tags", icon = "icon", details = "details", color = "color", group = "group"
        /// The folder or workspace something is in, and its place there.
        static let parent = "in", position = "pos"
        static let text = "text", deleted = "deleted"
    }

    enum Kind: String { case workspace, folder, link, note }

    private(set) var records: [String: Record] = [:]

    var latestTime: Int64 { records.values.reduce(0) { max($0, $1.values.reduce(0) { max($0, $1.time) }) } }

    // MARK: - Reading the local bookmarks

    /// A thing as it is in the local bookmarks.
    struct Entry: Equatable {
        let id: String
        let parent: String
        var values: [String: String]
    }

    static let pinnedPrefix = "pinned:"
    /// The parent of workspaces.
    static let root = "root"

    static func entries(of state: AppState, excluding excluded: Set<UUID>, noteText: (UUID) -> String) -> [Entry] {
        var result: [Entry] = []
        var seen = Set<String>()
        func add(_ id: UUID, _ kind: Kind, in parent: String, _ values: [String: String]) {
            guard seen.insert(id.uuidString).inserted else { return }
            result.append(Entry(id: id.uuidString, parent: parent, values: values.merging([Key.kind: kind.rawValue, Key.parent: parent]) { first, _ in first }))
        }
        func add(_ link: Link, in parent: String) {
            add(link.id, .link, in: parent, [Key.name: link.title, Key.url: link.url, Key.tags: encoded(link.tags), Key.icon: encoded(link.customIcon), Key.details: link.details])
        }
        func add(_ nodes: [Node], in parent: String) {
            for node in nodes {
                switch node {
                case .link(let link): add(link, in: parent)
                case .note(let note):
                    add(note.id, .note, in: parent, [Key.name: note.title, Key.icon: encoded(note.customIcon), Key.text: noteText(note.id)])
                case .folder(let folder):
                    add(folder.id, .folder, in: parent, [Key.name: folder.name, Key.icon: encoded(folder.customIcon)])
                    add(folder.children, in: folder.id.uuidString)
                }
            }
        }
        for workspace in state.workspaces where !excluded.contains(workspace.id) {
            add(workspace.id, .workspace, in: root, [Key.name: workspace.name, Key.color: workspace.colorId.rawValue, Key.group: workspace.group ?? ""])
        }
        for workspace in state.workspaces + [state.shared] where !excluded.contains(workspace.id) {
            add(workspace.items, in: workspace.id.uuidString)
            workspace.pinnedLinks.forEach { add($0, in: pinnedPrefix + workspace.id.uuidString) }
        }
        return result
    }

    static func encoded(_ tags: [String]) -> String { tags.joined(separator: "\n") }

    static func tags(_ value: String?) -> [String] { value.map { $0.split(separator: "\n").map(String.init) } ?? [] }

    /// Icons kept as files are left out, because the other Mac does not have the file.
    static func encoded(_ icon: CustomIcon?) -> String {
        switch icon {
        case .emoji(let value): return "emoji:" + value
        case .sfSymbol(let value): return "symbol:" + value
        case .cachedFavicon, nil: return ""
        }
    }

    static func icon(_ value: String?, keeping local: CustomIcon?) -> CustomIcon? {
        let value = value ?? ""
        if value.hasPrefix("emoji:") { return .emoji(String(value.dropFirst(6))) }
        if value.hasPrefix("symbol:") { return .sfSymbol(String(value.dropFirst(7))) }
        if case .cachedFavicon = local { return local }
        return nil
    }

    // MARK: - Recording local changes

    /// Records what changed locally since the last time, as set at `time`.
    mutating func update(from entries: [Entry], time: Int64, device: String) {
        func field(_ value: String) -> SyncField { SyncField(value: value, time: time, device: device) }
        var present = Set<String>()
        for entry in entries {
            present.insert(entry.id)
            var record = records[entry.id] ?? [:]
            if Self.isDeleted(record) { record = [:] }
            var changed = false
            for (key, value) in entry.values {
                // Without a description or icon nothing is recorded, so that this never counts as removing one set on another Mac.
                guard (record[key]?.value ?? ([Key.details, Key.icon].contains(key) ? "" : nil)) != value else { continue }
                record[key] = field(value)
                changed = true
            }
            if changed { records[entry.id] = record }
        }
        for (parent, children) in Dictionary(grouping: entries, by: \.parent) {
            // A position only counts when it was given in this same parent.
            let old = children.map { child -> Double? in
                guard let record = records[child.id], let place = record[Key.position], let parentField = record[Key.parent],
                      parentField.value == parent, parentField.time <= place.time else { return nil }
                return Double(place.value)
            }
            for (child, position) in zip(children, Self.positions(keeping: old)) where records[child.id]?[Key.position]?.value != String(position) {
                records[child.id]?[Key.position] = field(String(position))
            }
        }
        for (id, record) in records where !present.contains(id) && !Self.isDeleted(record) {
            records[id] = Self.markedDeleted(record, field("1"))
        }
    }

    /// Adds what the other Macs do not have, and leaves the rest as it is there. Used when sync starts, so nothing is deleted.
    mutating func join(_ entries: [Entry], time: Int64, device: String) {
        func field(_ value: String) -> SyncField { SyncField(value: value, time: time, device: device) }
        var last: [String: Double] = [:]
        for record in records.values where !Self.isDeleted(record) {
            guard let parent = record[Key.parent]?.value, let position = record[Key.position].flatMap({ Double($0.value) }) else { continue }
            last[parent] = max(last[parent] ?? 0, position)
        }
        for entry in entries {
            if let record = records[entry.id], !Self.isDeleted(record) {
                let known = Self.tags(record[Key.tags]?.value)
                let tags = Tags.normalize(known + Self.tags(entry.values[Key.tags]))
                if tags.count > known.count { records[entry.id]?[Key.tags] = field(Self.encoded(tags)) }
                for key in [Key.details, Key.icon] {
                    guard let value = entry.values[key], !value.isEmpty, (record[key]?.value ?? "").isEmpty else { continue }
                    records[entry.id]?[key] = field(value)
                }
                continue
            }
            var record = entry.values.mapValues(field)
            let position = (last[entry.parent] ?? 0) + Self.gap
            last[entry.parent] = position
            record[Key.position] = field(String(position))
            records[entry.id] = record
        }
    }

    /// Stops knowing about something without deleting it on the other Macs.
    mutating func forget(_ ids: Set<String>) {
        ids.forEach { records[$0] = nil }
    }

    /// Stops knowing one kind of value, so the other Macs' values are taken.
    mutating func forget(value key: String, of kind: Kind) {
        for (id, record) in records where record[Key.kind]?.value == kind.rawValue { records[id]?[key] = nil }
    }

    private static let gap = 1024.0

    /// Gives new positions to as few items as possible: only to those that moved or are new.
    static func positions(keeping old: [Double?]) -> [Double] {
        // The longest run that is already in order stays.
        var tails: [Int] = [], previous = [Int?](repeating: nil, count: old.count)
        for (index, value) in old.enumerated() {
            guard let value else { continue }
            var low = 0, high = tails.count
            while low < high {
                let middle = (low + high) / 2
                if old[tails[middle]]! < value { low = middle + 1 } else { high = middle }
            }
            previous[index] = low > 0 ? tails[low - 1] : nil
            if low == tails.count { tails.append(index) } else { tails[low] = index }
        }
        var kept = Set<Int>()
        var next = tails.last
        while let index = next { kept.insert(index); next = previous[index] }

        var result = [Double](repeating: 0, count: old.count)
        var index = 0
        var before: Double?
        while index < old.count {
            if kept.contains(index) {
                before = old[index]!
                result[index] = before!
                index += 1
                continue
            }
            var end = index
            while end < old.count, !kept.contains(end) { end += 1 }
            let after = end < old.count ? old[end]! : nil
            let count = Double(end - index)
            let start = before ?? (after.map { $0 - gap * (count + 1) } ?? 0)
            let step = after.map { ($0 - start) / (count + 1) } ?? gap
            // No room left between two items, so all are placed anew.
            guard step > 1e-6 else { return old.indices.map { Double($0 + 1) * gap } }
            for offset in index..<end { result[offset] = start + step * Double(offset - index + 1) }
            before = result[end - 1]
            index = end
        }
        return result
    }

    // MARK: - Merging

    mutating func merge(_ other: SyncDocument) {
        for (id, record) in other.records {
            guard let own = records[id] else {
                records[id] = record
                continue
            }
            guard own != record else { continue }
            let merged = own.merging(record) { $1.isNewer(than: $0) ? $1 : $0 }
            records[id] = Self.isDeleted(merged) ? Self.markedDeleted(merged, merged[Key.deleted]!) : merged
        }
    }

    /// An edit made after the deletion brings something back.
    private static func isDeleted(_ record: Record) -> Bool {
        guard let deleted = record[Key.deleted] else { return false }
        return ![Key.name, Key.url, Key.tags, Key.text, Key.details].contains { record[$0].map { $0.time > deleted.time } ?? false }
    }

    /// Bookmarks and notes lose their content. Folders and workspaces keep their name, in case another Mac put something in them.
    private static func markedDeleted(_ record: Record, _ mark: SyncField) -> Record {
        var result = record
        result[Key.deleted] = mark
        guard [Kind.link.rawValue, Kind.note.rawValue].contains(record[Key.kind]?.value) else { return result }
        return result.filter { [Key.kind, Key.deleted].contains($0.key) }
    }

    // MARK: - Making bookmarks

    struct Outcome {
        var state: AppState
        /// Texts of the notes in it.
        var notes: [UUID: String] = [:]
        /// What was left out because it belongs to a workspace that is not synced here.
        var ignored = Set<String>()
        var ignoredWorkspaces: [UUID: String] = [:]
    }

    /// The synced bookmarks, with what only this Mac knows (browsers, icons, reminders, open folders) and its unsynced workspaces from `local`.
    func outcome(over local: AppState, excluding excluded: Set<UUID>) -> Outcome {
        var outcome = Outcome(state: local)
        let localWorkspaces = Dictionary(local.workspaces.map { ($0.id, $0) }, uniquingKeysWith: { first, _ in first })
        let kept = local.workspaces.filter { excluded.contains($0.id) }
        let keptNames = Set(kept.map { Self.comparable($0.name) })
        var localNodes: [String: Node] = [:], keptIds = Set<String>()
        func index(_ nodes: [Node], kept: Bool) {
            for node in nodes {
                if kept { keptIds.insert(node.id.uuidString) } else { localNodes[node.id.uuidString] = node }
                if case .folder(let folder) = node { index(folder.children, kept: kept) }
            }
        }
        for workspace in local.workspaces + [local.shared] {
            index(workspace.items + workspace.pinnedLinks.map(Node.link), kept: excluded.contains(workspace.id))
        }

        // Where everything goes. Folders and workspaces with something left in them stay.
        let shared = Workspace.sharedId.uuidString
        var parents: [String: String] = [:]
        var alive = Set(records.filter { !Self.isDeleted($0.value) && $0.value[Key.kind] != nil }.keys)
        func isContainer(_ id: String) -> Bool {
            [Kind.folder.rawValue, Kind.workspace.rawValue].contains(records[id]?[Key.kind]?.value)
        }
        func isWorkspace(_ id: String) -> Bool { records[id]?[Key.kind]?.value == Kind.workspace.rawValue }
        func order(_ a: String, _ b: String) -> Bool {
            let first = Double(records[a]?[Key.position]?.value ?? "") ?? 0, second = Double(records[b]?[Key.position]?.value ?? "") ?? 0
            return (first, a) < (second, b)
        }
        let fallback = alive.filter(isWorkspace).min(by: order) ?? shared
        for id in alive.sorted() where !isWorkspace(id) {
            var path: [String] = []
            var current = id
            while parents[current] == nil {
                path.append(current)
                let parent = records[current]?[Key.parent]?.value ?? ""
                let container = parent.hasPrefix(Self.pinnedPrefix) ? String(parent.dropFirst(Self.pinnedPrefix.count)) : parent
                if container == shared || isWorkspace(container) {
                    parents[current] = parent
                    if container != shared { alive.insert(container) }
                    break
                }
                guard isContainer(container), !path.contains(container) else {
                    // Two folders moved into each other, or a folder nobody has.
                    parents[current] = fallback
                    break
                }
                parents[current] = parent
                alive.insert(container)
                current = container
            }
        }

        var children: [String: [String]] = [:]
        for (id, parent) in parents { children[parent, default: []].append(id) }

        func node(_ id: String) -> Node? {
            guard let record = records[id], let uuid = UUID(uuidString: id), let kind = record[Key.kind].flatMap({ Kind(rawValue: $0.value) }) else { return nil }
            // It was moved to a workspace that is not synced here.
            if keptIds.contains(id) {
                ignore(id)
                return nil
            }
            let name = record[Key.name]?.value ?? ""
            switch kind {
            case .workspace: return nil
            case .link: return .link(link(uuid, record))
            case .note:
                var note = Note(id: uuid, title: name)
                if case .note(let old) = localNodes[id] { note = old }
                note.title = name
                note.customIcon = Self.icon(record[Key.icon]?.value, keeping: note.customIcon)
                outcome.notes[uuid] = record[Key.text]?.value ?? ""
                return .note(note)
            case .folder:
                var expanded = false
                var icon: CustomIcon?
                if case .folder(let old) = localNodes[id] { (expanded, icon) = (old.isExpanded, old.customIcon) }
                return .folder(Folder(id: uuid, name: name, children: nodes(in: id), isExpanded: expanded,
                                      customIcon: Self.icon(record[Key.icon]?.value, keeping: icon)))
            }
        }
        func link(_ uuid: UUID, _ record: Record) -> Link {
            var link = Link(id: uuid, title: "", url: "")
            if case .link(let old) = localNodes[uuid.uuidString] { link = old }
            let url = record[Key.url]?.value ?? ""
            if link.url != url { link.faviconPath = nil }
            link.title = record[Key.name]?.value ?? url
            link.url = url
            link.tags = Self.tags(record[Key.tags]?.value)
            link.details = record[Key.details]?.value ?? ""
            link.customIcon = Self.icon(record[Key.icon]?.value, keeping: link.customIcon)
            return link
        }
        func nodes(in parent: String) -> [Node] {
            (children[parent] ?? []).sorted(by: order).compactMap(node)
        }
        func ignore(_ id: String) {
            outcome.ignored.insert(id)
            for parent in [id, Self.pinnedPrefix + id] { children[parent]?.forEach(ignore) }
        }
        func fill(_ workspace: inout Workspace) {
            let id = workspace.id.uuidString
            workspace.items = nodes(in: id)
            let pinned = nodes(in: Self.pinnedPrefix + id)
            workspace.pinnedLinks = pinned.compactMap { if case .link(let link) = $0 { return link } else { return nil } }
            let extra = workspace.pinnedLinks.dropFirst(Workspace.maxPinnedLinks)
            workspace.items += extra.map(Node.link) + pinned.filter { if case .link = $0 { return false } else { return true } }
            workspace.pinnedLinks.removeLast(extra.count)
        }

        var workspaces: [Workspace] = []
        for id in alive.filter(isWorkspace).sorted(by: order) {
            guard let uuid = UUID(uuidString: id), let record = records[id] else { continue }
            let name = record[Key.name]?.value ?? ""
            if excluded.contains(uuid) || (localWorkspaces[uuid] == nil && keptNames.contains(Self.comparable(name))) {
                ignore(id)
                outcome.ignoredWorkspaces[uuid] = name
                continue
            }
            var workspace = localWorkspaces[uuid] ?? Workspace(id: uuid, name: name, colorId: .defaultColor(), items: [])
            workspace.name = name
            workspace.colorId = record[Key.color].flatMap { WorkspaceColorId(rawValue: $0.value) } ?? workspace.colorId
            let group = record[Key.group]?.value ?? ""
            workspace.group = group.isEmpty ? nil : group
            fill(&workspace)
            workspaces.append(workspace)
        }
        // Unsynced workspaces stay after the one they followed.
        for (index, workspace) in local.workspaces.enumerated() where excluded.contains(workspace.id) {
            let before = local.workspaces[..<index].last { old in workspaces.contains { $0.id == old.id } }
            let place = before.flatMap { old in workspaces.firstIndex { $0.id == old.id } }.map { $0 + 1 } ?? 0
            workspaces.insert(workspace, at: place)
        }
        // Each Mac deleted the last workspace of the other.
        if workspaces.isEmpty { workspaces = DataStore.defaultState().workspaces }
        outcome.state.workspaces = WorkspaceGroups.gathered(workspaces)
        outcome.state.collapsedGroups.formIntersection(WorkspaceGroups.names(workspaces))
        fill(&outcome.state.shared)
        return outcome
    }

    static func comparable(_ name: String) -> String {
        name.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
    }

    // MARK: - Starting with bookmarks on both Macs

    /// `local` with the ids of the same workspaces, folders and links in `remote`, so they are not listed twice.
    /// Unsynced workspaces only take the id, so that they are recognized.
    static func adopting(_ remote: AppState, in local: AppState, excluding excluded: Set<UUID>) -> (state: AppState, ids: [UUID: UUID]) {
        var ids: [UUID: UUID] = [:]
        var used = Set<UUID>()
        func collect(_ nodes: [Node]) {
            for node in nodes {
                used.insert(node.id)
                if case .folder(let folder) = node { collect(folder.children) }
            }
        }
        for workspace in local.workspaces + [local.shared] {
            used.insert(workspace.id)
            collect(workspace.items + workspace.pinnedLinks.map(Node.link))
        }
        func key(_ node: Node) -> String? {
            switch node {
            case .folder(let folder): return "folder " + comparable(folder.name)
            case .link(let link): return "link " + Duplicates.key(link.url)
            case .note: return nil
            }
        }
        func match(_ mine: [Node], _ theirs: [Node]) -> [Node] {
            let own = Set(mine)
            var available: [String: [Node]] = [:]
            for node in theirs where !used.contains(node.id) || own.contains(node) {
                if let key = key(node) { available[key, default: []].append(node) }
            }
            return mine.map { node in
                guard let key = key(node), let options = available[key], !options.isEmpty else { return node }
                let index = options.firstIndex(of: node) ?? options.firstIndex { option in !own.contains(option) }
                guard let index else { return node }
                let other = available[key]!.remove(at: index)
                if other.id != node.id { ids[node.id] = other.id }
                used.insert(other.id)
                switch (node, other) {
                case (.folder(let folder), .folder(let same)):
                    return .folder(Folder(id: same.id, name: folder.name, children: match(folder.children, same.children), isExpanded: folder.isExpanded, customIcon: folder.customIcon))
                case (.link(var link), _):
                    link.id = other.id
                    return .link(link)
                default: return node
                }
            }
        }
        func matchContents(_ workspace: inout Workspace, _ other: Workspace) {
            workspace.items = match(workspace.items, other.items)
            workspace.pinnedLinks = match(workspace.pinnedLinks.map(Node.link), other.pinnedLinks.map(Node.link)).compactMap {
                if case .link(let link) = $0 { return link } else { return nil }
            }
        }
        var result = local
        for index in result.workspaces.indices {
            let mine = result.workspaces[index]
            guard let other = remote.workspaces.first(where: { $0.id == mine.id })
                    ?? remote.workspaces.first(where: { !used.contains($0.id) && comparable($0.name) == comparable(mine.name) }) else { continue }
            if other.id != mine.id { ids[mine.id] = other.id }
            used.insert(other.id)
            result.workspaces[index] = Workspace(id: other.id, name: mine.name, colorId: mine.colorId, items: mine.items, pinnedLinks: mine.pinnedLinks,
                                                 browserProfiles: mine.browserProfiles, browserBundleId: mine.browserBundleId)
            result.workspaces[index].group = mine.group
            result.workspaces[index].layout = mine.layout
            if !excluded.contains(mine.id) { matchContents(&result.workspaces[index], other) }
        }
        matchContents(&result.shared, remote.shared)
        return (result, ids)
    }
}

extension SampleBookmarks {
    /// Whether these are still the bookmarks of a new installation, in either language, with nothing added.
    static func isUntouched(_ state: AppState) -> Bool {
        guard state.shared.items.isEmpty, state.workspaces.allSatisfy({ $0.pinnedLinks.isEmpty }) else { return false }
        func shape(_ nodes: [Node]) -> [String] {
            nodes.flatMap { node -> [String] in
                switch node {
                case .link(let link): return [link.url.replacingOccurrences(of: "https://zh.", with: "https://en.")]
                case .folder(let folder): return ["("] + shape(folder.children) + [")"]
                case .note: return ["note"]
                }
            }
        }
        let samples = workspaces()
        if state.workspaces.map({ shape($0.items) }) == samples.map({ shape($0.items) }) {
            return state.workspaces.map(\.name) == ["個人", "公司"] || state.workspaces.map(\.name) == ["Personal", "Work"]
        }
        return state.workspaces.count == 1 && state.workspaces[0].items.isEmpty && ["收件匣", "Inbox"].contains(state.workspaces[0].name)
    }
}
