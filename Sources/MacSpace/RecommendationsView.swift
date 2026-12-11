import MacSpaceCore
import SwiftUI

/// Words and symbols for each section of Recommendations.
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
        case .appData: return "Apps' downloaded data"
        case .downloads: return "Old downloads"
        case .media: return "Big videos"
        case .leftovers: return "Leftovers from deleted apps"
        }
    }

    var intro: String {
        switch self {
        case .caches:
            return "Temporary files apps keep so they load faster. Apps rebuild what they need, so clearing is safe."
        case .developer:
            return "Files your code tools create and can create again."
        case .appData:
            return "Big data some apps keep on this Mac. Check each one: some of it can't be downloaded again."
        case .downloads:
            return "Files you downloaded a while ago. Only you know if you still need them."
        case .media:
            return "Large videos on this Mac. Move the ones you want to keep to an external drive first."
        case .leftovers:
            return "Settings and files left behind by apps that are no longer installed."
        }
    }

    /// Every rule in a group shares one label, so the section header shows it once.
    var label: CleanLabel {
        switch self {
        case .caches, .developer: return .safe
        case .appData, .downloads, .media, .leftovers: return .yourCall
        }
    }
}

struct RecommendationsView: View {
    @Environment(AppModel.self) private var model
    @AppStorage("collapsedGroups") private var collapsedRaw = ""

    var body: some View {
        let recs = model.recommendations
        let chosen = recs.flatMap(\.items).filter { model.selectedPaths.contains($0.path) }
        let chosenSize = chosen.reduce(Int64(0)) { $0 + $1.size }
        let yourCallTotal = recs.filter { $0.label == .yourCall }.reduce(Int64(0)) { $0 + $1.size }

        VStack(spacing: 0) {
            if recs.isEmpty {
                ContentUnavailableView(
                    "Nothing to clear right now", systemImage: "sparkles",
                    description: Text("Caches and build folders grow back over time. Scan again in a week or two."))
            } else {
                Page {
                    PageIntro(text: Screen.recommendations.intro)
                    CleanUpSummary(
                        safe: model.safeTotal, yourCall: yourCallTotal, selected: chosenSize,
                        selectedCount: chosen.count)

                    ForEach(CleanGroup.allCases, id: \.self) { group in
                        let inGroup = recs.filter { $0.group == group }
                        if !inGroup.isEmpty {
                            RecommendationSection(
                                group: group, recs: inGroup,
                                isExpanded: Binding(
                                    get: { !collapsed.contains(group.rawValue) },
                                    set: { setExpanded(group, $0) }))
                        }
                    }
                }
            }

            ActionBar {
                Text(
                    chosen.isEmpty
                        ? "Tick items to clear them."
                        : "\(chosen.count) \(chosen.count == 1 ? "item" : "items") selected · \(ByteFormat.string(chosenSize))"
                )
                .foregroundStyle(.secondary)
                .monospacedDigit()
            } trailing: {
                // One button instead of a menu, so nothing pops out below the window.
                if chosen.isEmpty {
                    Button("Tick All Safe") { tickSafe() }
                        .buttonStyle(BarButtonStyle())
                        .disabled(
                            !model.recommendations.contains { $0.label == .safe && !model.tickablePaths($0).isEmpty })
                } else {
                    Button("Untick All") { model.selectedPaths = [] }
                        .buttonStyle(BarButtonStyle())
                }
                Button("Move to Trash", systemImage: "trash") { model.askToTrash(chosen) }
                    .labelStyle(.titleAndIcon)
                    .buttonStyle(BarButtonStyle(prominent: true))
                    .keyboardShortcut(.delete, modifiers: .command)
                    .disabled(chosen.isEmpty)
            }
        }
        .onAppear { model.refreshRunning() }
    }

    private var collapsed: Set<String> {
        Set(collapsedRaw.split(separator: ",").map(String.init))
    }

    private func setExpanded(_ group: CleanGroup, _ expanded: Bool) {
        var set = collapsed
        if expanded { set.remove(group.rawValue) } else { set.insert(group.rawValue) }
        collapsedRaw = set.sorted().joined(separator: ",")
    }

    private func tickSafe() {
        let safe = model.recommendations.filter { $0.label == .safe }
        model.selectedPaths.formUnion(safe.flatMap { model.tickablePaths($0) })
    }
}

extension AppModel {
    /// Paths of a recommendation that can be ticked right now (not a command, its app isn't open, not blocked).
    func tickablePaths(_ rec: Recommendation) -> [String] {
        guard rec.command == nil, mustQuit(rec) == nil else { return [] }
        return rec.items.map(\.path).filter { blockReason($0) == nil }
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
}

/// A collapsible card for one group, with a checkbox that ticks the whole group.
struct RecommendationSection: View {
    @Environment(AppModel.self) private var model
    let group: CleanGroup
    let recs: [Recommendation]
    @Binding var isExpanded: Bool

    var body: some View {
        let paths = recs.flatMap { model.tickablePaths($0) }
        let total = recs.reduce(Int64(0)) { $0 + $1.size }
        let tint = group.label == .safe ? nil : Theme.yourCall

        Card(padding: 0, spacing: 0) {
            HStack(spacing: Theme.Space.m) {
                CheckBox(state: model.checkState(paths), tint: tint, disabled: paths.isEmpty) { model.toggle(paths) }
                    .help("Tick or untick everything in \(group.title)")
                VStack(alignment: .leading, spacing: 2) {
                    HStack(spacing: Theme.Space.s) {
                        Text(group.title).font(.headline)
                        Badge(label: group.label)
                    }
                    Text(group.intro)
                        .font(.callout)
                        .foregroundStyle(.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
                .layoutPriority(1)
                Spacer(minLength: Theme.Space.s)
                VStack(alignment: .trailing, spacing: 2) {
                    if total == 0, let estimate = recs.compactMap(\.estimate).max() {
                        // Only a command here (like pnpm's store), so show what it could free.
                        Text("up to \(ByteFormat.string(estimate))").font(.headline).monospacedDigit().fixedSize()
                    } else {
                        SizeText(bytes: total, font: .headline)
                    }
                    Text("\(recs.count) \(recs.count == 1 ? "item" : "items")").font(.caption).lineLimit(1).fixedSize()
                        .foregroundStyle(
                            .secondary)
                }
                Image(systemName: "chevron.down")
                    .font(.system(size: 11, weight: .bold))
                    .foregroundStyle(.secondary)
                    .rotationEffect(.degrees(isExpanded ? 0 : -90))
                    .frame(width: 26, height: 26)
                    .background(Circle().fill(Color.primary.opacity(0.06)))
            }
            .padding(.horizontal, Theme.Space.l)
            .padding(.vertical, 14)
            .contentShape(Rectangle())
            .onTapGesture { withAnimation(.snappy(duration: 0.2)) { isExpanded.toggle() } }
            .accessibilityAddTraits(.isButton)
            .accessibilityHint(isExpanded ? "Collapse" : "Expand")

            if isExpanded {
                Divider()
                VStack(spacing: 0) {
                    ForEach(Array(recs.enumerated()), id: \.element.id) { index, rec in
                        if index > 0 { Divider().padding(.leading, 72) }
                        RecommendationRow(rec: rec, tint: tint, startOpen: recs.count == 1 && rec.items.count > 1)
                    }
                }
                .padding(.vertical, Theme.Space.xs)
            }
        }
    }
}

/// One recommendation: tick it, see its size, open details.
struct RecommendationRow: View {
    @Environment(AppModel.self) private var model
    let rec: Recommendation
    let tint: Color?
    /// Open straight away when the row is alone in its section and holds several files.
    var startOpen = false
    @State private var showDetails = false

    var body: some View {
        let quit = model.mustQuit(rec)
        let paths = model.tickablePaths(rec)

        VStack(alignment: .leading, spacing: Theme.Space.s) {
            HStack(alignment: .center, spacing: Theme.Space.m) {
                if rec.command == nil {
                    CheckBox(state: model.checkState(paths), tint: tint, disabled: paths.isEmpty) {
                        model.toggle(paths)
                    }
                } else {
                    Spacer().frame(width: 17)
                }
                AppIconView(
                    bundleID: rec.appBundleID,
                    path: rec.appBundleID == nil ? rec.items.first?.path : nil,
                    fallback: rec.command == nil ? "doc" : "terminal", size: 26)
                VStack(alignment: .leading, spacing: 2) {
                    HStack(spacing: Theme.Space.s) {
                        Text(rec.title).fontWeight(.medium)
                        if rec.items.count > 1 {
                            Text("\(rec.items.count) items").font(.caption).foregroundStyle(.secondary)
                        }
                    }
                    // Caches all mean the same thing (the section says so), so show where each one lives.
                    Text(
                        rec.group == .caches && !showDetails
                            ? model.shortPath(rec.items.first?.path ?? "") : rec.explanation
                    )
                    .font(.callout)
                    .foregroundStyle(.secondary)
                    .lineLimit(showDetails ? nil : 1)
                    .truncationMode(.middle)
                }
                .layoutPriority(1)
                Spacer(minLength: Theme.Space.s)
                if let estimate = rec.estimate {
                    Text("up to \(ByteFormat.string(estimate))").monospacedDigit().foregroundStyle(.secondary)
                        .lineLimit(1).fixedSize()
                } else {
                    SizeText(bytes: rec.size)
                }
                if rec.command != nil {
                    Button(model.runningCommand == rec.id ? "Running…" : "Run") { model.runCommand(rec) }
                        .disabled(model.runningCommand != nil)
                        .help("Runs \(rec.command?.display ?? "")")
                } else if rec.items.count == 1, let only = rec.items.first {
                    IconButton(title: "Show in Finder", systemImage: "magnifyingglass") {
                        model.showInFinder(only.path)
                    }
                }
                IconButton(
                    title: showDetails ? "Hide details" : "Show details",
                    systemImage: showDetails ? "chevron.up.circle" : "info.circle"
                ) {
                    withAnimation(.snappy(duration: 0.2)) { showDetails.toggle() }
                }
            }

            if let quit {
                Callout(text: "Quit \(quit) first, then come back to clear this.")
                    .padding(.leading, 72)
            }

            if showDetails {
                VStack(alignment: .leading, spacing: Theme.Space.s) {
                    Label(rec.consequence, systemImage: "arrow.uturn.backward.circle")
                    if let tip = rec.tip {
                        Label(tip, systemImage: "lightbulb")
                    }
                    if let command = rec.command {
                        Label("Command: \(command.display)", systemImage: "terminal")
                            .font(.callout.monospaced())
                    }
                    if rec.items.count > 1 {
                        VStack(spacing: 0) {
                            ForEach(rec.items) { item in
                                ItemRow(item: item, tint: tint, disabled: quit != nil)
                            }
                        }
                        .padding(.top, Theme.Space.xs)
                    }
                }
                .font(.callout)
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)
                .padding(.leading, 72)
            }
        }
        .padding(.horizontal, Theme.Space.l)
        .padding(.vertical, 10)
        .onAppear { if startOpen { showDetails = true } }
    }
}

/// One file or folder inside a recommendation with several items.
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
                disabled: disabled || blocked != nil
            ) {
                if model.selectedPaths.contains(item.path) {
                    model.selectedPaths.remove(item.path)
                } else {
                    model.selectedPaths.insert(item.path)
                }
            }
            .help(blocked ?? "")
            VStack(alignment: .leading, spacing: 0) {
                Text(item.name).foregroundStyle(.primary).lineLimit(1)
                Text(model.shortPath(item.folder)).font(.caption).lineLimit(1).truncationMode(.middle)
            }
            Spacer(minLength: Theme.Space.s)
            if let date = item.modified {
                Text(date.formatted(date: .abbreviated, time: .omitted)).font(.caption)
            }
            SizeText(bytes: item.size).foregroundStyle(.primary).frame(width: 74, alignment: .trailing)
            IconButton(title: "Show in Finder", systemImage: "magnifyingglass") { model.showInFinder(item.path) }
        }
        .padding(.horizontal, Theme.Space.s)
        .padding(.vertical, 5)
        .hoverHighlight()
    }
}

/// The card at the top of Clean Up: how much is safe, how much is your call, and what's ticked.
struct CleanUpSummary: View {
    let safe: Int64
    let yourCall: Int64
    let selected: Int64
    let selectedCount: Int

    var body: some View {
        Card(padding: Theme.Space.l + 4, spacing: Theme.Space.l) {
            HStack(alignment: .top, spacing: 0) {
                figure("Safe to clear", safe, Theme.safe, note: "Comes back by itself")
                Divider().frame(height: 52).padding(.horizontal, Theme.Space.l)
                figure("Your call", yourCall, Theme.yourCall, note: "Your files, never ticked for you")
                Spacer(minLength: Theme.Space.l)
                VStack(alignment: .trailing, spacing: 4) {
                    Text("Selected").font(.callout).foregroundStyle(.secondary)
                    Text(ByteFormat.string(selected))
                        .font(.system(size: 26, weight: .semibold, design: .rounded))
                        .monospacedDigit()
                        .contentTransition(.numericText())
                    Text(
                        selectedCount == 0
                            ? "Nothing ticked" : "\(selectedCount) \(selectedCount == 1 ? "item" : "items")"
                    )
                    .font(.caption)
                    .foregroundStyle(.secondary)
                }
                .fixedSize()
            }
            // How the two kinds compare, at a glance.
            GeometryReader { geo in
                let total = max(Double(safe + yourCall), 1)
                HStack(spacing: 3) {
                    if safe > 0 {
                        Capsule().fill(Theme.safe).frame(width: max(6, geo.size.width * Double(safe) / total))
                    }
                    if yourCall > 0 { Capsule().fill(Theme.yourCall) }
                }
            }
            .frame(height: 8)
            Label("Everything goes to the Trash first, so you can put it back.", systemImage: "arrow.uturn.backward")
                .font(.callout)
                .foregroundStyle(.secondary)
        }
        .animation(.snappy(duration: 0.2), value: selected)
    }

    private func figure(_ title: String, _ bytes: Int64, _ color: Color, note: String) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            HStack(spacing: 6) {
                Circle().fill(color).frame(width: 8, height: 8)
                Text(title)
            }
            .font(.callout)
            .foregroundStyle(.secondary)
            Text(ByteFormat.string(bytes))
                .font(.system(size: 26, weight: .semibold, design: .rounded))
                .monospacedDigit()
            Text(note).font(.caption).foregroundStyle(.secondary)
        }
        .fixedSize()
    }
}
