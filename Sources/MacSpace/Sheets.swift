import MacSpaceCore
import SwiftUI

/// Asks before anything moves. Lists every item, its size and the total.
struct TrashConfirmView: View {
    @Environment(AppModel.self) private var model
    @Environment(\.dismiss) private var dismiss
    @State private var checkedYourCall = false

    var body: some View {
        let items = model.pendingTrash
        let total = items.reduce(Int64(0)) { $0 + $1.size }
        let yourCall = items.filter { model.yourCallPaths.contains($0.path) }
        VStack(alignment: .leading, spacing: 14) {
            Label(
                items.count == 1 ? "Move this to the Trash?" : "Move these \(items.count) items to the Trash?",
                systemImage: "trash"
            )
            .font(.title3.weight(.semibold))

            List(items) { item in
                HStack {
                    Image(systemName: item.isDirectory ? "folder.fill" : "doc.fill")
                        .foregroundStyle(.secondary)
                    VStack(alignment: .leading) {
                        Text(item.name).lineLimit(1)
                        Text(model.shortPath(item.folder))
                            .font(.caption)
                            .foregroundStyle(.secondary)
                            .lineLimit(1)
                            .truncationMode(.middle)
                    }
                    Spacer()
                    if model.yourCallPaths.contains(item.path) {
                        LabelPill(label: .yourCall)
                    }
                    Text(ByteFormat.string(item.size)).monospacedDigit()
                }
            }
            .frame(minHeight: 120, maxHeight: 260)

            Text("Total: \(ByteFormat.string(total))").font(.headline)
            Text(
                "Nothing is deleted yet. You can put items back from History or from the Trash in Finder. The space is freed when you empty the Trash."
            )
            .font(.callout)
            .foregroundStyle(.secondary)
            .fixedSize(horizontal: false, vertical: true)

            if !yourCall.isEmpty {
                VStack(alignment: .leading, spacing: 6) {
                    Label(
                        "\(yourCall.count) of these \(yourCall.count == 1 ? "is" : "are") marked Your call (\(ByteFormat.string(yourCall.reduce(0) { $0 + $1.size })))",
                        systemImage: "exclamationmark.triangle.fill"
                    )
                    .foregroundStyle(.orange)
                    .font(.callout.weight(.semibold))
                    Text("They may be your own files or app data you can't download again.")
                        .font(.callout)
                    Toggle("I've checked these and want them in the Trash", isOn: $checkedYourCall)
                        .toggleStyle(.checkbox)
                }
                .padding(10)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(RoundedRectangle(cornerRadius: 8).fill(.orange.opacity(0.1)))
            }

            HStack {
                Spacer()
                Button("Cancel", role: .cancel) {
                    model.pendingTrash = []
                    dismiss()
                }
                .keyboardShortcut(.cancelAction)
                Button("Move to Trash", role: .destructive) { model.confirmTrash() }
                    .keyboardShortcut(.defaultAction)
                    .disabled(!yourCall.isEmpty && !checkedYourCall)
            }
        }
        .padding(20)
        .frame(width: 520)
    }
}

/// First-run help for Full Disk Access.
struct SetupView: View {
    @Environment(AppModel.self) private var model
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            HStack(spacing: 12) {
                Image(systemName: model.hasFullDiskAccess ? "lock.open.fill" : "lock.fill")
                    .font(.largeTitle)
                    .foregroundStyle(model.hasFullDiskAccess ? .green : .orange)
                VStack(alignment: .leading) {
                    Text(model.hasFullDiskAccess ? "Full Disk Access is on" : "Let Mac Space see your whole disk")
                        .font(.title2.weight(.semibold))
                    Text(
                        "Without it, macOS hides some folders (like Mail, Safari and app containers), so sizes come out too small."
                    )
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
                }
            }

            if !model.hasFullDiskAccess {
                VStack(alignment: .leading, spacing: 10) {
                    Step(
                        number: 1,
                        text: "Click **Open System Settings** below. It opens Privacy & Security → Full Disk Access.")
                    Step(
                        number: 2,
                        text:
                            "Turn on the switch next to **Mac Space**. If it isn't in the list, click **+** and pick Mac Space from Applications."
                    )
                    Step(
                        number: 3,
                        text:
                            "If macOS asks, choose **Quit & Reopen**. This window checks again by itself when you come back."
                    )
                }
                Text("Mac Space only reads file sizes and dates. It never opens your files and makes no network calls.")
                    .font(.callout)
                    .foregroundStyle(.secondary)
            }

            HStack {
                if !model.hasFullDiskAccess {
                    Button("Skip for now") { dismiss() }
                    Spacer()
                    Button("Check again") { model.refreshAccess() }
                    Button("Open System Settings") { model.openFullDiskAccessSettings() }
                        .keyboardShortcut(.defaultAction)
                } else {
                    Spacer()
                    Button("Done") { dismiss() }
                        .keyboardShortcut(.defaultAction)
                }
            }
        }
        .padding(24)
        .frame(width: 520)
    }
}

private struct Step: View {
    let number: Int
    let text: LocalizedStringKey

    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: 10) {
            Text("\(number)")
                .font(.callout.weight(.bold))
                .frame(width: 22, height: 22)
                .background(Circle().fill(.teal.opacity(0.18)))
            Text(text).fixedSize(horizontal: false, vertical: true)
        }
    }
}

struct HistoryView: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        if model.history.isEmpty {
            ContentUnavailableView(
                "Nothing cleaned yet", systemImage: "clock",
                description: Text("Everything you move to the Trash shows up here, with a way to put it back."))
        } else {
            List {
                Section {
                    Text(
                        "Items stay in the Trash until you empty it in Finder. Put back works only while they are still there."
                    )
                    .foregroundStyle(.secondary)
                }
                ForEach(model.history) { record in
                    Section {
                        ForEach(record.items) { item in
                            HStack {
                                VStack(alignment: .leading) {
                                    Text((item.originalPath as NSString).lastPathComponent).lineLimit(1)
                                    Text(model.shortPath((item.originalPath as NSString).deletingLastPathComponent))
                                        .font(.caption)
                                        .foregroundStyle(.secondary)
                                        .lineLimit(1)
                                        .truncationMode(.middle)
                                }
                                Spacer()
                                Text(ByteFormat.string(item.size)).monospacedDigit()
                                if item.putBack {
                                    Text("Put back").foregroundStyle(.secondary).frame(width: 90)
                                } else {
                                    Button("Put back") { model.putBack(item, from: record) }
                                        .frame(width: 90)
                                }
                            }
                        }
                    } header: {
                        HStack {
                            Text(record.date.formatted(date: .abbreviated, time: .shortened))
                            Spacer()
                            Text(ByteFormat.string(record.totalSize)).monospacedDigit()
                        }
                    }
                }
            }
        }
    }
}
