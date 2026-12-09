import AppKit
import MacSpaceCore
import Observation
import SwiftUI

/// Everything the screens share: the last scan, disk numbers, Trash history.
@MainActor @Observable
final class AppModel {
    var result: ScanResult?
    var disk: DiskInfo?
    var scanning = false
    var progressFiles = 0
    var progressBytes: Int64 = 0
    var progressPath = ""
    var hasFullDiskAccess = FullDiskAccess.isGranted()
    var showSetup = false
    /// Items waiting for the user to confirm "Move to Trash".
    var pendingTrash: [FileItem] = []
    var showTrashConfirm = false
    /// A short note shown after an action ("Moved 3 items, 4.2 GB").
    var notice: Notice? {
        didSet { scheduleNoticeHide() }
    }
    @ObservationIgnored private var noticeHide: Task<Void, Never>?
    var screen: Screen? = .overview
    /// The colour theme picked in Settings.
    var accent: AccentTheme =
        AccentTheme(rawValue: UserDefaults.standard.string(forKey: AccentTheme.storageKey) ?? "") ?? .standard
    {
        didSet { UserDefaults.standard.set(accent.rawValue, forKey: AccentTheme.storageKey) }
    }
    var history: [CleanupRecord] = []
    private(set) var safety = SafetyGuard()
    var recommendations: [Recommendation] = []
    /// Item paths ticked on the Recommendations screen.
    var selectedPaths: Set<String> = []
    /// Bundle ids of apps open right now (for "Quit Telegram first").
    var runningBundleIDs: Set<String> = []
    /// The id of a command card that is running.
    var runningCommand: String?
    private var selectionReady = false

    let home = NSHomeDirectory()
    private let historyStore = HistoryStore()
    private var progress: ScanProgress?

    init() {
        result = ScanStore.load()
        disk = DiskInfo.current()
        history = historyStore.records
        // Show the Full Disk Access help by itself only once. After that it opens from the sidebar.
        if hasFullDiskAccess && UserDefaults.standard.bool(forKey: "accessWasOff") {
            // Just reopened after turning it on in System Settings.
            UserDefaults.standard.set(false, forKey: "accessWasOff")
            accessTurnedOn()
        }
        if !hasFullDiskAccess { UserDefaults.standard.set(true, forKey: "accessWasOff") }
        if !hasFullDiskAccess && !UserDefaults.standard.bool(forKey: "setupShown") {
            showSetup = true
            UserDefaults.standard.set(true, forKey: "setupShown")
        }
        refreshSafety()
        refreshRecommendations()
    }

    // MARK: Scanning

    func scan() {
        guard !scanning else { return }
        scanning = true
        notice = nil
        let progress = ScanProgress()
        self.progress = progress
        let options = ScanOptions.standard(home: home)

        Task { [weak self] in
            while let self, self.scanning {
                let now = progress.snapshot
                self.progressFiles = now.files
                self.progressBytes = now.bytes
                self.progressPath = now.currentPath
                try? await Task.sleep(for: .milliseconds(250))
            }
        }
        Task.detached(priority: .utility) { [weak self] in
            let outcome = try? await Scanner(options: options, progress: progress).scan()
            if let outcome { ScanStore.save(outcome) }
            await self?.finishScan(outcome)
        }
    }

    private func finishScan(_ outcome: ScanResult?) {
        if let outcome { result = outcome }
        scanning = false
        disk = DiskInfo.current()
        refreshSafety()
        if outcome != nil { refreshRecommendations(resetSelection: true) }
    }

    func cancelScan() {
        progress?.cancel()
    }

    // MARK: Trash

    func askToTrash(_ items: [FileItem]) {
        refreshSafety()
        pendingTrash = items
        showTrashConfirm = !items.isEmpty
    }

    func confirmTrash() {
        refreshSafety()
        let service = TrashService(safety: safety, history: historyStore)
        let outcomes = service.moveToTrash(pendingTrash)
        pendingTrash = []
        showTrashConfirm = false

        var movedSize: Int64 = 0
        var movedCount = 0
        var problems: [String] = []
        for outcome in outcomes {
            if let problem = outcome.problem {
                problems.append("\(outcome.item.name): \(problem)")
            } else {
                movedCount += 1
                movedSize += outcome.item.size
                result?.itemRemoved(path: outcome.item.path, size: outcome.item.size)
            }
        }
        if let result { saveInBackground(result) }
        refreshRecommendations()
        history = historyStore.records
        disk = DiskInfo.current()

        var text =
            movedCount > 0
            ? "Moved \(movedCount) \(movedCount == 1 ? "item" : "items") (\(ByteFormat.string(movedSize))) to the Trash. To free the space, empty the Trash in Finder."
            : ""
        if !problems.isEmpty {
            text += (text.isEmpty ? "" : "\n") + "Skipped: " + problems.joined(separator: "; ")
        }
        notice = Notice(text, problems.isEmpty ? .success : .warning)
    }

    func putBack(_ item: TrashedItem, from record: CleanupRecord) {
        let service = TrashService(safety: safety, history: historyStore)
        do {
            try service.putBack(item, recordID: record.id)
            notice = Notice(
                "Put \((item.originalPath as NSString).lastPathComponent) back where it was. Scan again to see it in the lists.",
                .success)
        } catch {
            notice = Notice("Couldn't put it back. \(error.localizedDescription)", .warning)
        }
        history = historyStore.records
        disk = DiskInfo.current()
    }

    /// Why an item can't be moved, or nil if it can.
    func blockReason(_ path: String) -> String? {
        if case .blocked(let reason) = safety.check(path) { return reason }
        return nil
    }

    // MARK: Recommendations

    func refreshRecommendations(resetSelection: Bool = false) {
        guard let result else {
            recommendations = []
            return
        }
        let home = home
        Task.detached(priority: .utility) { [weak self] in
            let names = InstalledApps.names(home: home)
            var engine = RecommendationEngine(home: home, scan: result, installedBundleIDs: Set(names.keys))
            engine.appNames = names
            let found = engine.run()
            await self?.apply(found, resetSelection: resetSelection)
        }
    }

    private func apply(_ found: [Recommendation], resetSelection: Bool) {
        recommendations = found
        let valid = Set(found.flatMap(\.items).map(\.path))
        if resetSelection || !selectionReady {
            // Safe items start ticked; "your call" items never do.
            selectedPaths = Set(
                found.filter { $0.label == .safe && mustQuit($0) == nil }.flatMap(\.items).map(\.path))
            selectionReady = true
        } else {
            selectedPaths.formIntersection(valid)
        }
    }

    var yourCallPaths: Set<String> {
        Set(recommendations.filter { $0.label == .yourCall }.flatMap(\.items).map(\.path))
    }

    var safeTotal: Int64 {
        recommendations.filter { $0.label == .safe }.reduce(0) { $0 + $1.size }
    }

    /// The name of an app that must be closed before this card can be cleared, if one is open.
    func mustQuit(_ rec: Recommendation) -> String? {
        guard let id = rec.quitFirst.first(where: { runningBundleIDs.contains($0) }) else { return nil }
        return NSRunningApplication.runningApplications(withBundleIdentifier: id).first?.localizedName ?? id
    }

    func runCommand(_ rec: Recommendation) {
        guard let command = rec.command, runningCommand == nil else { return }
        runningCommand = rec.id
        Task.detached(priority: .userInitiated) { [weak self] in
            let run = ShellRunner.run(command.shellLine)
            await self?.commandFinished(command, run.status, run.output)
        }
    }

    private func commandFinished(_ command: CleanCommand, _ status: Int32, _ output: String) {
        runningCommand = nil
        let lastLines = output.split(separator: "\n").suffix(4).joined(separator: "\n")
        notice =
            status == 0
            ? Notice("\(command.display) is done. Scan again to see the new sizes.\n\(lastLines)", .success)
            : Notice("\(command.display) didn't work (error \(status)).\n\(lastLines)", .warning)
        disk = DiskInfo.current()
    }

    func refreshRunning() {
        runningBundleIDs = Set(NSWorkspace.shared.runningApplications.compactMap(\.bundleIdentifier))
    }

    // MARK: Helpers

    var trashSize: Int64 {
        result?.root.find(path: home + "/.Trash")?.size ?? 0
    }

    func refreshAccess() {
        let wasOn = hasFullDiskAccess
        hasFullDiskAccess = FullDiskAccess.isGranted()
        if hasFullDiskAccess && !wasOn { accessTurnedOn() }
        UserDefaults.standard.set(!hasFullDiskAccess, forKey: "accessWasOff")
    }

    /// A short note that goes away by itself, instead of the setup window.
    private func accessTurnedOn() {
        showSetup = false
        notice = Notice("Full Disk Access is on. Scan again to include every folder.", .success, hideAfter: 3)
        scheduleNoticeHide()  // didSet doesn't run while the model is starting up
    }

    /// Success notes hide by themselves; warnings stay until closed.
    private func scheduleNoticeHide() {
        noticeHide?.cancel()
        guard let notice, let seconds = notice.hideAfter else { return }
        noticeHide = Task { [weak self] in
            try? await Task.sleep(for: .seconds(seconds))
            guard !Task.isCancelled, self?.notice == notice else { return }
            self?.notice = nil
        }
    }

    func showInFinder(_ path: String) {
        NSWorkspace.shared.activateFileViewerSelecting([URL(fileURLWithPath: path)])
    }

    /// macOS applies a new Full Disk Access setting only after the app restarts.
    func reopen() {
        let config = NSWorkspace.OpenConfiguration()
        config.createsNewApplicationInstance = true
        NSWorkspace.shared.openApplication(at: Bundle.main.bundleURL, configuration: config) { _, _ in
            DispatchQueue.main.async { NSApp.terminate(nil) }
        }
    }

    func openFullDiskAccessSettings() {
        NSWorkspace.shared.open(FullDiskAccess.settingsURL)
    }

    /// Running apps and Mac Space itself can never be moved.
    private func refreshSafety() {
        var running = Set(NSWorkspace.shared.runningApplications.compactMap { $0.bundleURL?.path })
        running.insert(Bundle.main.bundlePath)
        safety = SafetyGuard(home: home, protectedPaths: running)
        refreshRunning()
    }

    private func saveInBackground(_ result: ScanResult) {
        Task.detached(priority: .background) { ScanStore.save(result) }
    }

    /// Shows "~/Library/Caches" instead of the full path.
    func shortPath(_ path: String) -> String {
        path.hasPrefix(home) ? "~" + path.dropFirst(home.count) : path
    }
}

extension FolderNode {
    var asItem: FileItem {
        FileItem(path: path, size: size, modified: modified, isDirectory: isDirectory)
    }
}

/// A message shown at the top of the window after an action.
struct Notice: Equatable {
    let text: String
    let kind: NoticeKind
    /// Seconds before it hides by itself; nil stays until closed.
    let hideAfter: Double?

    init(_ text: String, _ kind: NoticeKind = .info, hideAfter: Double? = nil) {
        self.text = text
        self.kind = kind
        self.hideAfter = hideAfter ?? (kind == .success ? 6 : nil)
    }
}
