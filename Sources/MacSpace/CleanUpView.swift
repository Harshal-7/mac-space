import MacSpaceCore
import SwiftUI

/// Words and symbols for each kind of recommendation.
extension CleanGroup {
    var symbol: String {
        switch self {
        case .caches: return "archivebox.fill"
        case .developer: return "hammer.fill"
        case .appData: return "square.stack.3d.up.fill"
        case .downloads: return "arrow.down.circle.fill"
        case .media: return "film.fill"
        case .leftovers: return "shippingbox.fill"
        }
    }

    var title: String {
        switch self {
        case .caches: return "App caches"
        case .developer: return "Developer files"
        case .appData: return "App data"
        case .downloads: return "Old downloads"
        case .media: return "Big videos"
        case .leftovers: return "Deleted apps' leftovers"
        }
    }
}

extension AppModel {
    /// Paths of a recommendation that can be ticked right now (not a command, its app isn't open, not blocked).
    func tickablePaths(_ rec: Recommendation) -> [String] {
        guard rec.command == nil, mustQuit(rec) == nil else { return [] }
        return rec.items.map(\.path).filter { blockReason($0) == nil }
    }

    /// Everything that is ticked and still allowed to move. Checked again here, so an app that was opened
    /// after ticking, or a path that became protected, never ends up in the review.
    var chosenItems: [FileItem] {
        recommendations.flatMap { rec -> [FileItem] in
            let allowed = Set(tickablePaths(rec))
            return rec.items.filter { selectedPaths.contains($0.path) && allowed.contains($0.path) }
        }
    }

    func checkState(_ paths: [String]) -> CheckState {
        let ticked = paths.filter { selectedPaths.contains($0) }.count
        if ticked == 0 || paths.isEmpty { return .off }
        return ticked == paths.count ? .on : .mixed
    }

    /// Ticks all when some or none are ticked; unticks all when all are.
    func toggle(_ paths: [String]) {
        if checkState(paths) == .on {
            selectedPaths.subtract(paths)
        } else {
            selectedPaths.formUnion(paths)
        }
    }

    /// Ticks everything that is rebuildable and allowed right now. Never "your call" items.
    func selectRebuildable() {
        selectedPaths = Set(recommendations.filter { $0.label == .safe }.flatMap { tickablePaths($0) })
    }

    var canSelectRebuildable: Bool {
        recommendations.contains { $0.label == .safe && !tickablePaths($0).isEmpty }
    }
}

struct CleanUpView: View {
    @Environment(AppModel.self) private var model
    @State private var safeOpen = true
    @State private var personalOpen = true

    var body: some View {
        let recs = model.recommendations
        let safe = recs.filter { $0.label == .safe }
        let personal = recs.filter { $0.label == .yourCall }
        let chosen = model.chosenItems
        VStack(alignment: .leading, spacing: 0) {
            PageHeading("Clean Up", "Review files your apps can recreate separately from your personal files.")
                .padding(.horizontal, Theme.Space.page).padding(.top, Theme.Space.page).padding(.bottom, 20)
            if recs.isEmpty {
                ContentUnavailableView(
                    "Nothing left to review", systemImage: "checkmark.circle",
                    description: Text(
                        "Caches and build folders grow back over time. Scan again in a week or two. You can put items back from History."
                    )
                )
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            } else {
                ScrollView {
                    VStack(alignment: .leading, spacing: Theme.Space.xl) {
                        if !safe.isEmpty {
                            RecommendationSection(
                                title: "Rebuildable files", recs: safe, isSafe: true, expanded: $safeOpen)
                        }
                        if !personal.isEmpty {
                            RecommendationSection(
                                title: "Your files", recs: personal, isSafe: false, expanded: $personalOpen)
                        }
                    }
                    .padding(.horizontal, Theme.Space.page).padding(.bottom, Theme.Space.xl)
                    .frame(maxWidth: 1180)
                    .frame(maxWidth: .infinity)
                }
                ReviewFooter(
                    count: chosen.count, amount: ByteFormat.string(chosen.reduce(0) { $0 + $1.size }),
                    canSelectRebuildable: model.canSelectRebuildable,
                    selectRebuildable: {
                        model.selectRebuildable()
                        safeOpen = true
                    },
                    clear: { model.selectedPaths = [] },
                    review: { model.askToTrash(chosen) })
            }
        }
        .onAppear { model.refreshRunning() }
    }
}

// MARK: - Section

private struct RecommendationSection: View {
    @Environment(AppModel.self) private var model
    let title: String
    let recs: [Recommendation]
    let isSafe: Bool
    @Binding var expanded: Bool

    var body: some View {
        let total = recs.reduce(Int64(0)) { $0 + $1.size }
        VStack(alignment: .leading, spacing: 10) {
            Button {
                expanded.toggle()
            } label: {
                HStack(spacing: 9) {
                    Image(systemName: expanded ? "chevron.down" : "chevron.right")
                        .font(.system(size: 11, weight: .semibold))
                        .foregroundStyle(.secondary)
                        .frame(width: 12)
                    Text(title).font(.system(size: 16, weight: .semibold))
                    Spacer()
                    if total == 0, let estimate = recs.compactMap(\.estimate).max() {
                        Text("up to \(ByteFormat.string(estimate))").monospacedDigit().fontWeight(.medium)
                            .foregroundStyle(.secondary)
                    } else {
                        Text(ByteFormat.string(total)).monospacedDigit().fontWeight(.medium)
                            .foregroundStyle(.secondary)
                    }
                }
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel("\(expanded ? "Collapse" : "Expand") \(title), \(ByteFormat.string(total))")
            if expanded {
                Surface(padding: 0, spacing: 0) {
                    ForEach(recs) { rec in
                        if rec.id != recs.first?.id { Divider().padding(.horizontal, 18) }
                        RecommendationRow(rec: rec, isSafe: isSafe)
                    }
                }
            }
        }
    }
}

// MARK: - Row

private struct RecommendationRow: View {
    @Environment(AppModel.self) private var model
    let rec: Recommendation
    let isSafe: Bool
    @State private var showItems = false

    var body: some View {
        let quit = model.mustQuit(rec)
        let paths = model.tickablePaths(rec)
        let isCommand = rec.command != nil
        let locked = !isCommand && paths.isEmpty
        let tint: Color? = isSafe ? nil : Theme.yourCall

        VStack(alignment: .leading, spacing: 0) {
            HStack(spacing: 12) {
                Group {
                    if isCommand {
                        Color.clear
                    } else if locked {
                        Image(systemName: "lock.fill").foregroundStyle(Theme.muted)
                            .help(lockReason(quit: quit))
                            .accessibilityLabel("Unavailable: \(lockReason(quit: quit))")
                    } else {
                        CheckBox(state: model.checkState(paths), tint: tint, label: rec.title) { model.toggle(paths) }
                    }
                }
                .frame(width: 18)
                Button {
                    if !locked && !isCommand { model.toggle(paths) }
                } label: {
                    HStack(spacing: 11) {
                        AppIconView(
                            bundleID: rec.appBundleID,
                            path: rec.appBundleID == nil ? rec.items.first?.path : nil,
                            fallback: isCommand ? "terminal.fill" : rec.group.symbol, size: 24)
                        VStack(alignment: .leading, spacing: 3) {
                            HStack(spacing: Theme.Space.s) {
                                Text(rec.title).fontWeight(.medium).lineLimit(1).truncationMode(.middle)
                                if rec.items.count > 1 {
                                    Text("\(rec.items.count) items").font(.caption).foregroundStyle(.secondary)
                                        .lineLimit(1).fixedSize()
                                }
                            }
                            Text(subtitle(quit: quit, locked: locked))
                                .font(.callout)
                                .foregroundStyle(Theme.muted)
                                .lineLimit(1)
                                .truncationMode(.middle)
                        }
                        Spacer(minLength: 0)
                    }
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .disabled(locked || isCommand)
                .help(locked ? lockReason(quit: quit) : rec.explanation)
                .accessibilityHidden(true)

                if locked {
                    Tag(text: "Locked", color: Theme.yourCall)
                } else if isCommand {
                    Tag(text: "Runs a command", color: Theme.muted)
                } else if !isSafe {
                    Tag(text: "Your call", color: Theme.yourCall)
                }
                if let estimate = rec.estimate {
                    Text("up to \(ByteFormat.string(estimate))").fontWeight(.medium).monospacedDigit()
                        .lineLimit(1).fixedSize()
                        .frame(minWidth: 80, alignment: .trailing)
                } else {
                    Text(ByteFormat.string(rec.size)).fontWeight(.medium).monospacedDigit()
                        .frame(width: 80, alignment: .trailing)
                }
                if isCommand {
                    Button(model.runningCommand == rec.id ? "Running…" : "Run") { model.runCommand(rec) }
                        .buttonStyle(QuietStyle())
                        .disabled(model.runningCommand != nil)
                        .help("Runs \(rec.command?.display ?? "")")
                }
                if rec.items.count > 1 {
                    IconButton(
                        title: showItems ? "Hide the \(rec.items.count) items" : "Show the \(rec.items.count) items",
                        systemImage: showItems ? "chevron.up.circle" : "list.bullet.circle"
                    ) { showItems.toggle() }
                }
                InfoPopover(title: rec.title) { RecommendationDetails(rec: rec, quit: quit, isSafe: isSafe) }
            }
            .padding(.vertical, 12)
            .padding(.horizontal, 18)

            if showItems && rec.items.count > 1 {
                VStack(spacing: 0) {
                    ForEach(rec.items) { item in
                        ItemRow(item: item, tint: tint, disabled: quit != nil)
                    }
                }
                .padding(.leading, 18 + 18 + 12)
                .padding(.trailing, 18)
                .padding(.bottom, 10)
            }
        }
    }

    private func subtitle(quit: String?, locked: Bool) -> String {
        if let quit { return "Quit \(quit) first, then come back to clear this." }
        if locked { return model.blockReason(rec.items.first?.path ?? "") ?? "This can't be moved right now." }
        let detail =
            rec.group == .caches && rec.items.count == 1
            ? model.shortPath(rec.items.first?.path ?? "") : rec.explanation
        return "\(rec.group.title) · \(detail)"
    }

    private func lockReason(quit: String?) -> String {
        if let quit { return "Quit \(quit) first." }
        return model.blockReason(rec.items.first?.path ?? "") ?? "This can't be moved right now."
    }
}

/// One file or folder inside a recommendation that has several.
private struct ItemRow: View {
    @Environment(AppModel.self) private var model
    let item: FileItem
    let tint: Color?
    let disabled: Bool

    var body: some View {
        let blocked = model.blockReason(item.path)
        HStack(spacing: Theme.Space.s) {
            CheckBox(
                state: model.selectedPaths.contains(item.path) ? .on : .off, tint: tint,
                disabled: disabled || blocked != nil, label: item.name
            ) {
                if model.selectedPaths.contains(item.path) {
                    model.selectedPaths.remove(item.path)
                } else {
                    model.selectedPaths.insert(item.path)
                }
            }
            .help(blocked ?? "")
            VStack(alignment: .leading, spacing: 0) {
                Text(item.name).lineLimit(1).truncationMode(.middle)
                Text(model.shortPath(item.folder)).font(.caption).foregroundStyle(.secondary)
                    .lineLimit(1).truncationMode(.middle)
            }
            Spacer(minLength: Theme.Space.s)
            if let date = item.modified {
                Text(date.formatted(date: .abbreviated, time: .omitted)).font(.caption).foregroundStyle(.secondary)
            }
            SizeText(bytes: item.size).frame(width: 74, alignment: .trailing)
            IconButton(title: "Show \(item.name) in Finder", systemImage: "magnifyingglass") {
                model.showInFinder(item.path)
            }
        }
        .padding(.horizontal, Theme.Space.s)
        .padding(.vertical, 5)
        .hoverHighlight()
    }
}

private struct RecommendationDetails: View {
    @Environment(AppModel.self) private var model
    let rec: Recommendation
    let quit: String?
    let isSafe: Bool

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(spacing: 10) {
                AppIconView(
                    bundleID: rec.appBundleID, path: rec.appBundleID == nil ? rec.items.first?.path : nil,
                    fallback: rec.group.symbol, size: 26)
                Text(rec.title).font(.headline).lineLimit(2)
            }
            Divider()
            HStack {
                if let estimate = rec.estimate {
                    Text("up to \(ByteFormat.string(estimate))").fontWeight(.medium)
                } else {
                    SizeText(bytes: rec.size, font: .system(size: 13, weight: .medium))
                }
                Spacer()
                if rec.items.count > 1 { Text("\(rec.items.count) items").foregroundStyle(.secondary) }
            }
            Text(rec.explanation).foregroundStyle(.secondary).lineLimit(1...6)
            Label(rec.consequence, systemImage: "arrow.uturn.backward.circle").font(.callout).lineLimit(1...6)
            if let tip = rec.tip { Label(tip, systemImage: "lightbulb").font(.callout).lineLimit(1...6) }
            if let command = rec.command {
                Label("Command: \(command.display)", systemImage: "terminal").font(.callout.monospaced())
                    .lineLimit(1...3)
            }
            if rec.items.count == 1, let only = rec.items.first {
                Text(model.shortPath(only.path)).font(.callout).textSelection(.enabled).lineLimit(1...4)
            }
            if let quit {
                Label("Quit \(quit) first.", systemImage: "lock.fill").font(.callout).foregroundStyle(Theme.yourCall)
            } else if rec.command != nil {
                Label("Runs the tool's own clean-up when you press Run.", systemImage: "terminal")
                    .font(.callout).foregroundStyle(Theme.muted).lineLimit(1...3)
            } else {
                Label(
                    isSafe ? "Apps can recreate these files." : "Only move this if you no longer need it.",
                    systemImage: isSafe ? "checkmark.shield" : "person"
                )
                .font(.callout).foregroundStyle(isSafe ? Theme.safe : Theme.yourCall)
            }
            if rec.items.count == 1, let only = rec.items.first {
                Button("Show in Finder") { model.showInFinder(only.path) }.buttonStyle(QuietStyle())
            }
        }
    }
}
