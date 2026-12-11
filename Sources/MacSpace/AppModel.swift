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

    let home = NSHomeDirectory()
    private let historyStore = HistoryStore()
    private var progress: ScanProgress?

    init() {
        result = ScanStore.load()
        disk = DiskInfo.current()
        history = historyStore.records
        showSetup = !hasFullDiskAccess
        refreshSafety()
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
