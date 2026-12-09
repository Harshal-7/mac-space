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
    var notice: String?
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
        showSetup = !hasFullDiskAccess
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
            ? "Moved \(movedCount) \(movedCount == 1 ? "item" : "items") (\(ByteFormat.string(movedSize))) to the Trash. Empty the Trash in Finder to free the space."
            : ""
        if !problems.isEmpty {
            text += (text.isEmpty ? "" : "\n") + "Skipped: " + problems.joined(separator: "; ")
        }
        notice = text
    }

    func putBack(_ item: TrashedItem, from record: CleanupRecord) {
        let service = TrashService(safety: safety, history: historyStore)
        do {
            try service.putBack(item, recordID: record.id)
            notice = "Put back \((item.originalPath as NSString).lastPathComponent). Scan again to see it in the lists."
        } catch {
            notice = "Couldn't put it back: \(error.localizedDescription)"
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
        let lastLines = output.split(separator: "\n").suffix(6).joined(separator: "\n")
        notice =
            status == 0
            ? "\(command.display) finished. Scan again to see the new sizes.\n\(lastLines)"
            : "\(command.display) didn't work (code \(status)).\n\(lastLines)"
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
        hasFullDiskAccess = FullDiskAccess.isGranted()
    }

    func showInFinder(_ path: String) {
        NSWorkspace.shared.activateFileViewerSelecting([URL(fileURLWithPath: path)])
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
