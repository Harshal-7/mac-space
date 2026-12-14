import AppKit
import MacSpaceCore
import Observation
import SwiftUI

#if DEBUG
    /// Made-up data for screenshots and tests. A model built from this never reads the real Mac:
    /// no scan file, no running apps, no Finder, no shell, no Trash.
    struct FixtureSetup {
        var home = "/Users/demo"
        var result: ScanResult?
        var disk: DiskUsage?
        var history: [CleanupRecord] = []
        var recommendations: [Recommendation] = []
        /// Builds recommendations from the scan, like the real engine does (with the Mac's own lookups swapped out).
        var recommend: (ScanResult) -> [Recommendation] = { _ in [] }
        var runningBundleIDs: Set<String> = []
        /// Friendly names for the running bundle ids ("Quit Telegram first").
        var appNames: [String: String] = [:]
        var protectedPaths: Set<String> = []
        var hasFullDiskAccess = true
        var accent: AccentTheme = .violet
        var appearance: AppearanceChoice = .light
        var onboardingDone = true
        var memory: MemoryFixture?
    }
#endif

/// Everything the screens share: the last scan, disk numbers, Trash history.
@MainActor @Observable
final class AppModel {
    var result: ScanResult?
    var disk: DiskUsage?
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
        didSet { if !isFixture { UserDefaults.standard.set(accent.rawValue, forKey: AccentTheme.storageKey) } }
    }
    /// Light, dark or follow the Mac.
    var appearance: AppearanceChoice =
        AppearanceChoice(rawValue: UserDefaults.standard.string(forKey: AppearanceChoice.storageKey) ?? "") ?? .system
    {
        didSet { if !isFixture { UserDefaults.standard.set(appearance.rawValue, forKey: AppearanceChoice.storageKey) } }
    }
    /// The small hints at the bottom of Overview.
    var showStorageTips: Bool =
        UserDefaults.standard.object(forKey: "showStorageTips") as? Bool ?? true
    {
        didSet { if !isFixture { UserDefaults.standard.set(showStorageTips, forKey: "showStorageTips") } }
    }
    /// The welcome pages before the first scan.
    var onboardingDone: Bool {
        didSet { if !isFixture { UserDefaults.standard.set(onboardingDone, forKey: "onboardingDone") } }
    }
    /// Why the last scan ended without results (stopped by the user, or it failed).
    var scanProblem: ScanProblem?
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

    let home: String
    /// True on made-up data: nothing here may look at or change the real Mac.
    let isFixture: Bool
    /// Names for running apps, used only when `isFixture` is on.
    private var fixtureAppNames: [String: String] = [:]
    #if DEBUG
        private var fixtureRecommend: (ScanResult) -> [Recommendation] = { _ in [] }
    #endif
    /// What the fixture run "opened" instead of really opening it (checked by tests).
    private(set) var fixtureLog: [String] = []
    private let historyStore: HistoryStore
    private var progress: ScanProgress?
    let memory: MemoryModel

    // The things that touch the real Mac go through these, so tests can swap them for fakes.
    var mover: @MainActor (_ items: [FileItem], _ safety: SafetyGuard, _ history: HistoryStore) -> [MoveResult] = {
        items, safety, history in
        TrashService(safety: safety, history: history).moveToTrash(items).map {
            MoveResult(item: $0.item, problem: $0.problem)
        }
    }
    var restorer:
        @MainActor (_ item: TrashedItem, _ recordID: UUID, _ safety: SafetyGuard, _ history: HistoryStore) throws ->
            Void =
            { item, id, safety, history in
                try TrashService(safety: safety, history: history).putBack(item, recordID: id)
            }
    var commandRunner: @Sendable (_ line: String) -> (status: Int32, output: String) = { ShellRunner.run($0) }
    var diskProvider: @MainActor () -> DiskUsage? = { DiskUsage.current() }

    init() {
        home = NSHomeDirectory()
        isFixture = false
        historyStore = HistoryStore()
        memory = MemoryModel()
        let saved = ScanStore.load()
        result = saved
        // People who already have results have seen the welcome pages.
        onboardingDone = UserDefaults.standard.bool(forKey: "onboardingDone") || saved != nil
        disk = DiskUsage.current()
        history = historyStore.records
        // Show the Full Disk Access help by itself only once. After that it opens from the sidebar.
        if hasFullDiskAccess && UserDefaults.standard.bool(forKey: "accessWasOff") {
            // Just reopened after turning it on in System Settings.
            UserDefaults.standard.set(false, forKey: "accessWasOff")
            accessTurnedOn()
        }
        if !hasFullDiskAccess { UserDefaults.standard.set(true, forKey: "accessWasOff") }
        // New people get the same help inside the welcome pages, so the sheet waits until those are done.
        if !hasFullDiskAccess && onboardingDone && !UserDefaults.standard.bool(forKey: "setupShown") {
            showSetup = true
            UserDefaults.standard.set(true, forKey: "setupShown")
        }
        refreshSafety()
        refreshRecommendations()
    }

    #if DEBUG
        /// A model on made-up data. It never reads the scan file, the running apps, Finder or the Trash.
        init(fixture setup: FixtureSetup) {
            home = setup.home
            isFixture = true
            let scratch = FileManager.default.temporaryDirectory.appendingPathComponent("macspace-fixture-\(UUID())")
            historyStore = HistoryStore(folder: scratch)
            memory = MemoryModel(fixture: setup.memory ?? .standard)
            result = setup.result
            disk = setup.disk
            // The fixture history lives in the scratch store, so adding and putting back behave like the real thing.
            for record in setup.history.reversed() { historyStore.add(record) }
            history = historyStore.records
            recommendations = setup.recommendations
            runningBundleIDs = setup.runningBundleIDs
            fixtureAppNames = setup.appNames
            fixtureRecommend = setup.recommend
            hasFullDiskAccess = setup.hasFullDiskAccess
            accent = setup.accent
            appearance = setup.appearance
            showStorageTips = true
            onboardingDone = setup.onboardingDone
            safety = SafetyGuard(home: setup.home, protectedPaths: setup.protectedPaths)
            selectionReady = true
            diskProvider = { setup.disk }
            mover = { items, safety, history in
                // Same verdicts as the real service, but nothing is moved and nothing on disk is looked at.
                var moved: [TrashedItem] = []
                var outcomes: [MoveResult] = []
                for item in items {
                    if case .blocked(let reason) = safety.check(item.path) {
                        outcomes.append(MoveResult(item: item, problem: reason))
                    } else {
                        moved.append(Fixtures.trashedItem(path: item.path, size: item.size))
                        outcomes.append(MoveResult(item: item, problem: nil))
                    }
                }
                if !moved.isEmpty { history.add(Fixtures.record(items: moved)) }
                return outcomes
            }
            restorer = { item, id, _, history in
                // Anything named "missing" plays an item that was taken out of the Trash.
                if item.trashedPath.contains("missing") { throw PutBackError.notInTrash }
                history.markPutBack(recordID: id, originalPath: item.originalPath)
            }
            commandRunner = { line in (0, "fixture: would run \(line)") }
        }
    #endif

    // MARK: Scanning

    func scan() {
        guard !scanning else { return }
        scanning = true
        scanProblem = nil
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
            await self?.finishScan(outcome, stopped: progress.isCancelled)
        }
    }

    private func finishScan(_ outcome: ScanResult?, stopped: Bool) {
        if let outcome { result = outcome }
        scanning = false
        disk = diskProvider()
        refreshSafety()
        if outcome != nil {
            scanProblem = nil
            refreshRecommendations(resetSelection: true)
            return
        }
        // No results came back. Keep whatever was shown before and say what happened.
        scanProblem = stopped ? .stopped : .interrupted
        if result != nil {
            notice =
                stopped
                ? Notice("Scan stopped. Your earlier results are still shown.", .info)
                : Notice("The scan didn't finish. Your earlier results are still shown.", .warning)
        }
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
        let outcomes = mover(pendingTrash, safety, historyStore)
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
        if let result, !isFixture { saveInBackground(result) }
        refreshRecommendations()
        selectedPaths.subtract(outcomes.filter { $0.problem == nil }.map(\.item.path))
        history = historyStore.records
        disk = diskProvider()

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
        do {
            try restorer(item, record.id, safety, historyStore)
            notice = Notice(
                "Put \((item.originalPath as NSString).lastPathComponent) back where it was. Scan again to see it in the lists.",
                .success)
        } catch {
            notice = Notice("Couldn't put it back. \(error.localizedDescription)", .warning)
        }
        history = historyStore.records
        disk = diskProvider()
    }

    /// Why an item can't be moved, or nil if it can.
    func blockReason(_ path: String) -> String? {
        if case .blocked(let reason) = safety.check(path) { return reason }
        return nil
    }

    // MARK: Recommendations

    func refreshRecommendations(resetSelection: Bool = false) {
        guard !isFixture else {
            #if DEBUG
                recommendations = result.map { fixtureRecommend($0) } ?? []
            #endif
            return
        }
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
            // Nothing starts ticked. "Select rebuildable" ticks only what is safe, on purpose.
            selectedPaths = []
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
        if isFixture { return fixtureAppNames[id] ?? id }
        return NSRunningApplication.runningApplications(withBundleIdentifier: id).first?.localizedName ?? id
    }

    func runCommand(_ rec: Recommendation) {
        guard let command = rec.command, runningCommand == nil else { return }
        runningCommand = rec.id
        let runner = commandRunner
        Task.detached(priority: .userInitiated) { [weak self] in
            let run = runner(command.shellLine)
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
        disk = diskProvider()
    }

    func refreshRunning() {
        guard !isFixture else { return }
        runningBundleIDs = Set(NSWorkspace.shared.runningApplications.compactMap(\.bundleIdentifier))
    }

    // MARK: Helpers

    var trashSize: Int64 {
        result?.root.find(path: home + "/.Trash")?.size ?? 0
    }

    func refreshAccess() {
        guard !isFixture else { return }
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
        guard !isFixture else { return fixtureLog.append("finder:" + path) }
        NSWorkspace.shared.activateFileViewerSelecting([URL(fileURLWithPath: path)])
    }

    /// macOS applies a new Full Disk Access setting only after the app restarts.
    func reopen() {
        guard !isFixture else { return fixtureLog.append("reopen") }
        let config = NSWorkspace.OpenConfiguration()
        config.createsNewApplicationInstance = true
        NSWorkspace.shared.openApplication(at: Bundle.main.bundleURL, configuration: config) { _, _ in
            DispatchQueue.main.async { NSApp.terminate(nil) }
        }
    }

    func openFullDiskAccessSettings() {
        guard !isFixture else { return fixtureLog.append("open-full-disk-access") }
        NSWorkspace.shared.open(FullDiskAccess.settingsURL)
    }

    /// Running apps and Mac Space itself can never be moved.
    private func refreshSafety() {
        guard !isFixture else { return }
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

/// Why a scan ended without results.
enum ScanProblem: Equatable {
    /// The person pressed Stop.
    case stopped
    /// It ended by itself without finishing.
    case interrupted
}

/// What happened to one item when it was moved to the Trash. nil `problem` means it moved.
struct MoveResult {
    let item: FileItem
    let problem: String?
}
