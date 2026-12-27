import AppKit
import Foundation

/// Syncs through a folder that iCloud Drive or a similar service keeps the same on every Mac.
/// Each Mac only writes its own file there and reads the others, so no Mac can overwrite another one's changes.
@MainActor
final class SyncService {
    /// What this Mac remembers about syncing. Kept next to the bookmarks and never in the synced folder.
    private struct Memory: Codable {
        var device = UUID().uuidString
        /// A copied home folder, for example by Migration Assistant, must not write to the same file as the original.
        var machine = SyncService.machineId
        var folder: String
        var excluded: Set<UUID> = []
        /// Set until the bookmarks that were here before are combined with those of the other Macs.
        var needsJoin = true
        var document = SyncDocument()
        /// Missing in what a version without descriptions saved.
        var knowsDetails: Bool? = true
        /// Missing in what a version without folder icons saved.
        var knowsFolderIcons: Bool? = true
    }

    /// The contents of one Mac's file.
    struct DeviceFile: Codable {
        static let currentFormat = 1
        var format = DeviceFile.currentFormat
        var name: String
        var document: SyncDocument

        func encoded() throws -> Data {
            try (JSONEncoder().encode(self) as NSData).compressed(using: .lzfse) as Data
        }

        static func read(_ data: Data) throws -> DeviceFile {
            struct Header: Decodable { let format: Int }
            let json = try (data as NSData).decompressed(using: .lzfse) as Data
            guard try JSONDecoder().decode(Header.self, from: json).format <= currentFormat else { throw Problem.newerVersion }
            return try JSONDecoder().decode(DeviceFile.self, from: json)
        }
    }

    enum Problem: Error { case folderMissing, newerVersion, cannotWrite, damaged }

    enum Status: Equatable {
        case off, syncing
        case synced(Date, macs: Int)
        /// Some files are still being downloaded by the sync service.
        case waiting
        case failed(String)
    }

    static let fileExtension = "markwaysync"

    private let model: AppModel
    private let memoryURL: URL
    private var memory: Memory?
    private var clock: Int64 = 0
    private var others: [String: (stamp: String, file: DeviceFile)] = [:]
    private var lastWritten: SyncDocument?
    private var seenChange = -1
    private var isRunning = false
    private var runsAgain = false
    /// Changes when syncing starts or stops, so that work begun before is dropped.
    private var session = 0
    private var timer: Timer?
    private var watcher: FolderWatcher?
    /// Keeps macOS from slowing Markway down in the background, where changes would then arrive late.
    private var activity: NSObjectProtocol?
    private var isScheduled = false
    /// Files are written here one after another, so a large collection does not hold up the interface.
    private let writing = DispatchQueue(label: "markway.sync.writing", qos: .userInitiated)
    private var pendingWrites = 0
    private(set) var ignoredWorkspaces: [UUID: String] = [:]
    /// While something is being typed, changes from other Macs wait.
    var isBusy: () -> Bool = { false }
    var onStatusChange: (() -> Void)?
    private(set) var status = Status.off { didSet { if status != oldValue { onStatusChange?() } } }

    init(model: AppModel) {
        self.model = model
        memoryURL = model.syncMemoryURL
        if let data = try? Data(contentsOf: memoryURL), var saved = try? JSONDecoder().decode(Memory.self, from: data) {
            if saved.machine != Self.machineId {
                saved.device = UUID().uuidString
                saved.machine = Self.machineId
            }
            // The bookmarks were replaced or lost while Markway was closed. Starting over keeps that from deleting them everywhere.
            // The file this Mac wrote before is then read like that of another Mac.
            let known = SyncDocument.entries(of: model.state, excluding: [], noteText: { _ in "" })
            if !saved.needsJoin, !saved.document.records.isEmpty, !known.contains(where: { saved.document.records[$0.id] != nil }) {
                saved.device = UUID().uuidString
                saved.needsJoin = true
                saved.document = SyncDocument()
            }
            if saved.knowsDetails != true {
                // That version passed descriptions on without showing them. Their absence here is not a change.
                saved.document.forget(value: SyncDocument.Key.details, of: .link)
                saved.knowsDetails = true
            }
            if saved.knowsFolderIcons != true {
                saved.document.forget(value: SyncDocument.Key.icon, of: .folder)
                saved.knowsFolderIcons = true
            }
            memory = saved
            clock = saved.document.latestTime
        }
        model.onRestore = { [weak self] in self?.stop() }
        model.onSave = { [weak self] in self?.syncSoon() }
    }

    var isOn: Bool { memory != nil }
    var isWorking: Bool { isRunning || runsAgain || pendingWrites > 0 }
    var folder: URL? { memory.map { URL(fileURLWithPath: $0.folder, isDirectory: true) } }
    var excluded: Set<UUID> { memory?.excluded ?? [] }
    var otherMacs: [String] { others.values.map(\.file.name).sorted() }

    // MARK: - Turning it on and off

    static var iCloudDrive: URL? {
        let url = FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent("Library/Mobile Documents/com~apple~CloudDocs", isDirectory: true)
        return FileManager.default.fileExists(atPath: url.path) ? url : nil
    }

    /// The folder used inside the chosen one. Choosing that folder itself works too.
    static func syncFolder(in chosen: URL) -> URL {
        chosen.lastPathComponent == "Markway" ? chosen : chosen.appendingPathComponent("Markway", isDirectory: true)
    }

    func start(in chosen: URL, excluding excluded: Set<UUID>) throws {
        guard model.isDataLoaded else { throw Problem.damaged }
        let folder = Self.syncFolder(in: chosen)
        guard folder.standardizedFileURL != memoryURL.deletingLastPathComponent().standardizedFileURL else { throw Problem.cannotWrite }
        do { try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true) } catch { throw Problem.cannotWrite }
        try model.backUpBeforeSync()
        reset()
        memory = Memory(folder: folder.path, excluded: excluded)
        saveMemory()
        run()
    }

    /// Leaves the bookmarks as they are and takes this Mac's file out of the folder.
    func stop() {
        guard let memory else { return }
        // After the writes that have already begun.
        writing.sync {
            try? FileManager.default.removeItem(at: fileURL(memory))
            try? FileManager.default.removeItem(at: memoryURL)
        }
        reset()
        self.memory = nil
        timer?.invalidate()
        timer = nil
        watcher = nil
        activity.map(ProcessInfo.processInfo.endActivity)
        activity = nil
        status = .off
    }

    private func reset() {
        session += 1
        others = [:]
        lastWritten = nil
        ignoredWorkspaces = [:]
        seenChange = -1
        clock = 0
        isRunning = false
    }

    /// Workspaces that are no longer synced stay on every Mac that has them.
    func setExcluded(_ excluded: Set<UUID>) {
        guard var memory, excluded != memory.excluded else { return }
        recordChanges()
        memory = self.memory ?? memory
        let before = Set(entries(memory.excluded).map(\.id)), after = Set(entries(excluded).map(\.id))
        memory.document.forget(before.subtracting(after))
        if !memory.excluded.subtracting(excluded).isEmpty { memory.needsJoin = true }
        memory.excluded = excluded
        self.memory = memory
        session += 1
        isRunning = false
        saveMemory()
        run()
    }

    // MARK: - Running

    func run() {
        guard let folder else { return }
        watcher = FolderWatcher(folder) { [weak self] in MainActor.assumeIsolated { self?.syncSoon() } }
        if timer == nil {
            activity = ProcessInfo.processInfo.beginActivity(options: .userInitiatedAllowingIdleSystemSleep, reason: "Syncing bookmarks")
            // Only in the default mode, so never during a drag or while a menu is open.
            let timer = Timer(timeInterval: 3, repeats: true) { [weak self] _ in MainActor.assumeIsolated { self?.tick() } }
            timer.tolerance = 1
            RunLoop.main.add(timer, forMode: .default)
            self.timer = timer
        }
        syncNow()
    }

    private var ticks = 0

    /// Only in case a notification about a change was missed.
    private func tick() {
        ticks += 1
        if model.changeCount != seenChange || status == .waiting || ticks % 4 == 0 { syncNow() }
    }

    /// Right after a change here or in the folder. Changes made together go out together.
    private func syncSoon() {
        guard isOn, !isScheduled else { return }
        isScheduled = true
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.2) { [weak self] in
            self?.isScheduled = false
            self?.syncNow()
        }
    }

    func syncNow() {
        guard let memory else { return }
        guard !isRunning else {
            runsAgain = true
            return
        }
        guard model.isDataLoaded else {
            status = .failed(tr("書籤檔案無法讀取，已暫停同步。", "The bookmarks file could not be read, so sync is paused."))
            return
        }
        isRunning = true
        if case .synced = status {} else { status = .syncing }
        recordChanges()
        let session = session, folder = URL(fileURLWithPath: memory.folder, isDirectory: true)
        let own = fileURL(memory).lastPathComponent, known = others
        DispatchQueue.global(qos: .userInitiated).async {
            let result = Result { try Self.readOthers(in: folder, except: own, known: known) }
            RunLoop.main.perform(inModes: [.default]) {
                MainActor.assumeIsolated { [weak self] in
                    guard let self, self.session == session else { return }
                    self.finish(result)
                }
            }
        }
    }

    private struct Reading {
        var files: [String: (stamp: String, file: DeviceFile)] = [:]
        var isWaiting = false
        var problem: Problem?
        var ownExists = false
    }

    nonisolated private static func readOthers(in folder: URL, except own: String, known: [String: (stamp: String, file: DeviceFile)]) throws -> Reading {
        let manager = FileManager.default
        guard let names = try? manager.contentsOfDirectory(atPath: folder.path) else { throw Problem.folderMissing }
        var reading = Reading()
        for var name in names {
            // Older systems show a file that is not downloaded as ".name.icloud".
            let isPlaceholder = name.hasPrefix(".") && name.hasSuffix(".icloud")
            if isPlaceholder { name = String(name.dropFirst().dropLast(7)) }
            guard name.hasSuffix("." + fileExtension) else { continue }
            if name == own { reading.ownExists = true; continue }
            let url = folder.appendingPathComponent(name)
            // Reading a file that is not here yet would block until it is, so it is left for the next time.
            let values = try? url.resourceValues(forKeys: [.isUbiquitousItemKey, .ubiquitousItemDownloadingStatusKey, .contentModificationDateKey, .fileSizeKey])
            if isPlaceholder || (values?.isUbiquitousItem == true && values?.ubiquitousItemDownloadingStatus != .current) {
                try? manager.startDownloadingUbiquitousItem(at: url)
                reading.isWaiting = true
                reading.files[name] = known[name]
                continue
            }
            let stamp = "\(values?.contentModificationDate?.timeIntervalSince1970 ?? 0) \(values?.fileSize ?? 0)"
            if let old = known[name], old.stamp == stamp {
                reading.files[name] = old
                continue
            }
            do {
                reading.files[name] = (stamp, try DeviceFile.read(Data(contentsOf: url)))
            } catch {
                reading.files[name] = known[name]
                reading.problem = error as? Problem ?? .damaged
            }
        }
        return reading
    }

    private func finish(_ result: Result<Reading, Error>) {
        isRunning = false
        defer {
            if runsAgain {
                runsAgain = false
                DispatchQueue.main.async { [weak self] in self?.syncNow() }
            }
        }
        guard let reading = try? result.get() else {
            status = .failed(tr("找不到同步資料夾：\(folder?.path ?? "")", "The sync folder was not found: \(folder?.path ?? "")"))
            return
        }
        // Starting has to wait for every file. Otherwise the same workspace could end up here twice.
        if memory?.needsJoin == true, reading.isWaiting || reading.problem != nil {
            status = reading.isWaiting ? .waiting : .failed(Self.text(for: reading.problem!))
            return
        }
        // While typing, changes made here still go out.
        if !isBusy() {
            others = reading.files
            do { try combine() } catch {
                status = .failed(tr("無法備份或儲存，已暫停合併。", "Could not back up or save, so nothing was combined."))
                return
            }
        }
        guard let memory, !memory.needsJoin else { return }
        // A file still being written is not missing.
        if memory.document != lastWritten || (!reading.ownExists && pendingWrites == 0) {
            lastWritten = memory.document
            let file = fileURL(memory), content = DeviceFile(name: Self.macName, document: memory.document)
            write(to: file, { try content.encoded() }) { [weak self] in
                self?.lastWritten = nil
                self?.status = .failed(Self.text(for: .cannotWrite))
            }
        }
        if let problem = reading.problem {
            status = .failed(Self.text(for: problem))
        } else {
            status = reading.isWaiting ? .waiting : .synced(Date(), macs: others.count + 1)
        }
    }

    /// Merges the other Macs' files into the bookmarks here.
    private func combine() throws {
        recordChanges()
        guard var memory else { return }
        let before = memory.document
        let joins = memory.needsJoin
        for other in others.values { memory.document.merge(other.file.document) }
        clock = max(clock, others.values.reduce(0) { max($0, $1.file.document.latestTime) })
        guard joins || memory.document != before else { return }

        var local = model.state
        var ids: [UUID: UUID] = [:]
        if joins {
            var empty = AppState(schemaVersion: local.schemaVersion, workspaces: [], selectedWorkspaceId: nil, isSettingsSelected: false)
            empty.shared = .emptyShared
            let remote = memory.document.outcome(over: empty, excluding: []).state
            let hasRemote = others.values.contains { !$0.file.document.records.isEmpty }
            // A new installation becomes a copy of the other Mac, without adding its samples.
            if hasRemote, memory.excluded.isEmpty, SampleBookmarks.isUntouched(local) {
                local.workspaces = []
                local.shared.items = []
            } else {
                (local, ids) = SyncDocument.adopting(remote, in: local, excluding: memory.excluded)
                memory.excluded = Set(memory.excluded.map { ids[$0] ?? $0 })
                memory.document.join(entries(memory.excluded, of: local), time: nextTime(), device: memory.device)
            }
            memory.needsJoin = false
        }
        let outcome = memory.document.outcome(over: local, excluding: memory.excluded)
        ignoredWorkspaces = outcome.ignoredWorkspaces
        memory.document.forget(outcome.ignored)
        if joins || memory.document != before {
            try model.applySync(outcome.state, notes: outcome.notes, ids: ids)
        }
        self.memory = memory
        seenChange = model.changeCount
        // Things that were put somewhere else, such as out of a folder that no longer exists, count as changes here.
        recordChanges(force: true)
        saveMemory()
    }

    private func entries(_ excluded: Set<UUID>, of state: AppState? = nil) -> [SyncDocument.Entry] {
        SyncDocument.entries(of: state ?? model.state, excluding: excluded, noteText: model.noteStorage.read)
    }

    /// Never earlier than any change seen, even when the clocks of the Macs differ.
    private func nextTime() -> Int64 {
        clock = max(clock + 1, Int64(Date().timeIntervalSince1970 * 1000))
        return clock
    }

    private func recordChanges(force: Bool = false) {
        guard var memory, !memory.needsJoin, model.isDataLoaded, force || model.changeCount != seenChange else { return }
        seenChange = model.changeCount
        let before = memory.document
        memory.document.update(from: entries(memory.excluded), time: nextTime(), device: memory.device)
        self.memory = memory
        if memory.document != before { saveMemory() }
    }

    /// Before quitting: the last changes go out now.
    func finishBeforeQuitting() {
        recordChanges()
        writing.sync {}
        guard let memory, !memory.needsJoin, memory.document != lastWritten,
              FileManager.default.fileExists(atPath: memory.folder) else { return }
        try? DeviceFile(name: Self.macName, document: memory.document).encoded().write(to: fileURL(memory), options: .atomic)
    }

    // MARK: - Files

    private func fileURL(_ memory: Memory) -> URL {
        URL(fileURLWithPath: memory.folder, isDirectory: true).appendingPathComponent(memory.device).appendingPathExtension(Self.fileExtension)
    }

    private func write(to url: URL, _ content: @escaping () throws -> Data, onFailure: (() -> Void)? = nil) {
        pendingWrites += 1
        let session = session
        writing.async {
            let result = Result { try content().write(to: url, options: .atomic) }
            DispatchQueue.main.async { [weak self] in
                guard let self else { return }
                self.pendingWrites -= 1
                if case .failure = result, self.session == session { onFailure?() }
            }
        }
    }

    private func saveMemory() {
        guard let memory else { return }
        write(to: memoryURL) { try JSONEncoder().encode(memory) }
    }

    private static let macName = Host.current().localizedName ?? "Mac"

    nonisolated private static let machineId: String = {
        var id = [UInt8](repeating: 0, count: 16)
        var wait = timespec(tv_sec: 1, tv_nsec: 0)
        guard gethostuuid(&id, &wait) == 0 else { return "" }
        return id.map { String(format: "%02x", $0) }.joined()
    }()

    static func text(for problem: Problem) -> String {
        switch problem {
        case .folderMissing: return tr("找不到同步資料夾。", "The sync folder was not found.")
        case .newerVersion: return tr("另一台 Mac 使用較新的 Markway，請先更新這一台。", "Another Mac has a newer version of Markway. Update this one first.")
        case .cannotWrite: return tr("無法寫入同步資料夾，請確認空間與權限，或改選其他資料夾。", "Could not write to the sync folder. Check the free space and permissions, or choose another folder.")
        case .damaged: return tr("有一個檔案無法讀取，稍後會再試一次。", "A file could not be read. Markway will try again.")
        }
    }
}
