import MacSpaceCore
import SwiftUI

struct HistoryView: View {
    @Environment(AppModel.self) private var model
    @State private var pending: HistoryEntry?

    var body: some View {
        let days = HistoryGrouping.days(model.history)
        let waiting = model.history.flatMap(\.items).filter { !$0.putBack }
        Page {
            PageHeading("History", "Review items moved to the Trash and put them back in their original folders.")
            if model.history.isEmpty {
                Surface {
                    VStack(spacing: 12) {
                        Image(systemName: "clock.arrow.circlepath").font(.system(size: 34)).foregroundStyle(.tint)
                        Text("Nothing cleared yet").font(.headline)
                        Text(
                            "Everything you move to the Trash with Mac Space shows up here, with a way to put it back."
                        )
                        .foregroundStyle(.secondary)
                        .multilineTextAlignment(.center)
                        .lineLimit(1...3)
                    }
                    .frame(maxWidth: .infinity, minHeight: 250)
                    .accessibilityElement(children: .combine)
                }
            } else {
                summary(waiting)
                ForEach(days) { day in dayGroup(day) }
            }
        }
        .alert(item: $pending) { entry in
            Alert(
                title: Text("Put back \(name(of: entry.item))?"),
                message: Text(
                    "It returns to its original folder.\n\n\(model.shortPath(entry.item.originalPath))\n\nThis works only while it is still in the Trash."
                ),
                primaryButton: .default(Text("Put Back")) { model.putBack(entry.item, from: entry.record) },
                secondaryButton: .cancel())
        }
    }

    private func summary(_ waiting: [TrashedItem]) -> some View {
        HStack(alignment: .center, spacing: 14) {
            Image(systemName: "trash").font(.system(size: 22)).foregroundStyle(.tint)
            VStack(alignment: .leading, spacing: 4) {
                Text("\(ByteFormat.string(waiting.reduce(0) { $0 + $1.size })) moved to the Trash")
                    .font(.system(size: 17, weight: .semibold)).monospacedDigit()
                Text("You can put these back until you empty the Trash in Finder.")
                    .foregroundStyle(.secondary).lineLimit(1...3)
            }
            Spacer()
            Text("\(waiting.count) \(waiting.count == 1 ? "item" : "items")")
                .foregroundStyle(.secondary).monospacedDigit()
        }
        .padding(18)
        .background(Color.accentColor.opacity(0.085), in: RoundedRectangle(cornerRadius: 12))
        .accessibilityElement(children: .combine)
    }

    private func dayGroup(_ day: HistoryDay) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            SectionHeading(title: HistoryGrouping.title(day.day), trailing: ByteFormat.string(day.total))
            Surface(padding: 8, spacing: 0) {
                ForEach(day.entries) { entry in
                    if entry.id != day.entries.first?.id { Divider().padding(.horizontal, 10) }
                    row(entry)
                }
            }
        }
    }

    private func row(_ entry: HistoryEntry) -> some View {
        let item = entry.item
        return HStack(spacing: 12) {
            ActivityMark(symbol: icon(for: item.originalPath))
            VStack(alignment: .leading, spacing: 3) {
                Text(name(of: item)).fontWeight(.medium).lineLimit(1).truncationMode(.middle)
                Text(model.shortPath((item.originalPath as NSString).deletingLastPathComponent))
                    .font(.callout).foregroundStyle(.secondary).lineLimit(1).truncationMode(.middle)
            }
            .help(model.shortPath(item.originalPath))
            Spacer(minLength: 4)
            SizeText(bytes: item.size)
            Group {
                if item.putBack {
                    Badge(text: "Put back", color: Theme.safe, systemImage: "checkmark")
                } else {
                    Button("Put Back") { pending = entry }
                        .buttonStyle(QuietStyle())
                        .help("Put \(name(of: item)) back where it was")
                        .accessibilityLabel("Put back \(name(of: item))")
                }
            }
            .frame(width: 95, alignment: .trailing)
        }
        .padding(.vertical, 9).padding(.horizontal, 10)
    }

    private func name(of item: TrashedItem) -> String { (item.originalPath as NSString).lastPathComponent }

    private func icon(for path: String) -> String {
        switch (path as NSString).pathExtension.lowercased() {
        case "": return "folder.fill"
        case "mp4", "mov", "mkv", "avi", "m4v", "webm": return "film.fill"
        case "zip", "tar", "gz", "tgz", "rar", "7z", "xz": return "doc.zipper"
        case "dmg", "iso", "pkg", "img": return "opticaldiscdrive.fill"
        case "jpg", "jpeg", "png", "heic": return "photo.fill"
        default: return "doc.fill"
        }
    }
}

extension HistoryEntry: Equatable {
    static func == (lhs: HistoryEntry, rhs: HistoryEntry) -> Bool { lhs.id == rhs.id }
}
