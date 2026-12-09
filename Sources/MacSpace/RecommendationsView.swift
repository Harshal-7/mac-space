import MacSpaceCore
import SwiftUI

struct RecommendationsView: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        let recs = model.recommendations
        let chosen = recs.flatMap(\.items).filter { model.selectedPaths.contains($0.path) }
        let chosenSize = chosen.reduce(Int64(0)) { $0 + $1.size }
        let yourCallTotal = recs.filter { $0.label == .yourCall }.reduce(Int64(0)) { $0 + $1.size }

        VStack(spacing: 0) {
            if recs.isEmpty {
                ContentUnavailableView(
                    "Nothing to suggest right now", systemImage: "sparkles",
                    description: Text("Scan again after a while. Caches and build folders grow back over time."))
            } else {
                ScrollView {
                    VStack(alignment: .leading, spacing: 18) {
                        HStack(alignment: .firstTextBaseline, spacing: 18) {
                            Summary(value: model.safeTotal, label: "Safe to clear", color: .green)
                            Summary(value: yourCallTotal, label: "Your call", color: .orange)
                            Spacer()
                            Button("Tick all safe") { tickSafe() }
                            Button("Untick all") { model.selectedPaths = [] }
                        }
                        Text(
                            "**Safe** comes back by itself when needed. **Your call** is your own stuff, so it is never ticked for you. Everything goes to the Trash first."
                        )
                        .font(.callout)
                        .foregroundStyle(.secondary)

                        ForEach(CleanGroup.allCases, id: \.self) { group in
                            let inGroup = recs.filter { $0.group == group }
                            if !inGroup.isEmpty {
                                Text(group.rawValue)
                                    .font(.title3.weight(.semibold))
                                    .padding(.top, 6)
                                ForEach(inGroup) { rec in RecommendationCard(rec: rec) }
                            }
                        }
                    }
                    .padding(20)
                }
            }

            HStack {
                Text(
                    chosen.isEmpty
                        ? "Tick items to clear them."
                        : "\(chosen.count) selected · \(ByteFormat.string(chosenSize))"
                )
                .foregroundStyle(.secondary)
                .monospacedDigit()
                Spacer()
                Button("Move selected to Trash…") { model.askToTrash(chosen) }
                    .buttonStyle(.borderedProminent)
                    .disabled(chosen.isEmpty)
            }
            .padding(12)
            .background(.bar)
        }
        .onAppear { model.refreshRunning() }
    }

    private func tickSafe() {
        let safe = model.recommendations.filter { $0.label == .safe && model.mustQuit($0) == nil }
        model.selectedPaths.formUnion(safe.flatMap(\.items).map(\.path))
    }
}

private struct Summary: View {
    let value: Int64
    let label: String
    let color: Color

    var body: some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(ByteFormat.string(value))
                .font(.title.weight(.semibold))
                .monospacedDigit()
            Label(label, systemImage: "circle.fill")
                .font(.callout)
                .foregroundStyle(color)
        }
    }
}

struct LabelPill: View {
    let label: CleanLabel

    var body: some View {
        Text(label == .safe ? "Safe" : "Your call")
            .font(.caption.weight(.semibold))
            .padding(.horizontal, 7)
            .padding(.vertical, 2)
            .background(Capsule().fill((label == .safe ? Color.green : .orange).opacity(0.18)))
            .foregroundStyle(label == .safe ? Color.green : .orange)
    }
}

struct RecommendationCard: View {
    @Environment(AppModel.self) private var model
    let rec: Recommendation
    @State private var expanded = false

    var body: some View {
        let quit = model.mustQuit(rec)
        let paths = rec.items.map(\.path)
        let ticked = paths.filter { model.selectedPaths.contains($0) }.count

        VStack(alignment: .leading, spacing: 8) {
            HStack(alignment: .firstTextBaseline, spacing: 10) {
                if rec.command == nil {
                    Toggle(
                        isOn: Binding(
                            get: { !paths.isEmpty && ticked == paths.count },
                            set: { on in
                                if on {
                                    model.selectedPaths.formUnion(paths)
                                } else {
                                    model.selectedPaths.subtract(paths)
                                }
                            }
                        )
                    ) { EmptyView() }
                    .toggleStyle(.checkbox)
                    .labelsHidden()
                    .disabled(quit != nil)
                } else {
                    Image(systemName: "terminal").foregroundStyle(.secondary)
                }
                Text(rec.title).font(.headline)
                LabelPill(label: rec.label)
                Spacer()
                if let estimate = rec.estimate {
                    Text("up to \(ByteFormat.string(estimate))").monospacedDigit().foregroundStyle(.secondary)
                } else {
                    Text(ByteFormat.string(rec.size)).font(.headline).monospacedDigit()
                }
            }

            VStack(alignment: .leading, spacing: 4) {
                Text(rec.explanation)
                Text(rec.consequence).foregroundStyle(.secondary)
                if let tip = rec.tip {
                    Label(tip, systemImage: "lightbulb").foregroundStyle(.secondary)
                }
                if let quit {
                    Label("Quit \(quit) first, then come back.", systemImage: "exclamationmark.triangle")
                        .foregroundStyle(.orange)
                }
            }
            .font(.callout)
            .padding(.leading, 26)
            .fixedSize(horizontal: false, vertical: true)

            HStack {
                if let command = rec.command {
                    Button(model.runningCommand == rec.id ? "Running…" : "Run \(command.display)") {
                        model.runCommand(rec)
                    }
                    .disabled(model.runningCommand != nil)
                    Text("Doesn't go to the Trash.").font(.caption).foregroundStyle(.secondary)
                } else if rec.items.count == 1, let only = rec.items.first {
                    Button("Show in Finder") { model.showInFinder(only.path) }
                } else if rec.items.count > 1 {
                    Button(expanded ? "Hide items" : "Show \(rec.items.count) items (\(ticked) ticked)") {
                        expanded.toggle()
                    }
                }
            }
            .buttonStyle(.link)
            .padding(.leading, 26)

            if expanded {
                VStack(spacing: 4) {
                    ForEach(rec.items) { item in ItemRow(item: item, disabled: quit != nil) }
                }
                .padding(.leading, 26)
            }
        }
        .padding(14)
        .background(RoundedRectangle(cornerRadius: 10).fill(.background.secondary))
        .overlay(
            RoundedRectangle(cornerRadius: 10)
                .strokeBorder(rec.label == .yourCall ? Color.orange.opacity(0.35) : .clear)
        )
    }
}

private struct ItemRow: View {
    @Environment(AppModel.self) private var model
    let item: FileItem
    let disabled: Bool

    var body: some View {
        HStack {
            Toggle(
                isOn: Binding(
                    get: { model.selectedPaths.contains(item.path) },
                    set: { on in
                        if on { model.selectedPaths.insert(item.path) } else { model.selectedPaths.remove(item.path) }
                    }
                )
            ) {
                VStack(alignment: .leading, spacing: 0) {
                    Text(item.name).lineLimit(1)
                    Text(model.shortPath(item.folder))
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                        .truncationMode(.middle)
                }
            }
            .toggleStyle(.checkbox)
            .disabled(disabled || model.blockReason(item.path) != nil)
            Spacer()
            if let date = item.modified {
                Text(date.formatted(date: .abbreviated, time: .omitted))
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
            Text(ByteFormat.string(item.size)).monospacedDigit().frame(width: 80, alignment: .trailing)
            Button("Show in Finder", systemImage: "magnifyingglass") { model.showInFinder(item.path) }
                .labelStyle(.iconOnly)
                .buttonStyle(.borderless)
        }
    }
}
