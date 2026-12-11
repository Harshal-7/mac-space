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

        VStack(alignment: .leading, spacing: Theme.Space.l) {
            HStack(spacing: Theme.Space.m) {
                Image(systemName: "trash.circle.fill")
                    .font(.system(size: 34))
                    .foregroundStyle(.tint)
                VStack(alignment: .leading, spacing: 2) {
                    Text(items.count == 1 ? "Move this item to the Trash?" : "Move \(items.count) items to the Trash?")
                        .font(.title3.weight(.semibold))
                    Text("\(ByteFormat.string(total)) in total")
                        .foregroundStyle(.secondary)
                        .monospacedDigit()
                }
            }

            ScrollView {
                VStack(spacing: 2) {
                    ForEach(items) { item in
                        HStack(spacing: Theme.Space.s) {
                            Image(systemName: item.isDirectory ? "folder.fill" : "doc.fill")
                                .foregroundStyle(.secondary)
                                .frame(width: 20)
                            VStack(alignment: .leading, spacing: 0) {
                                Text(item.name).lineLimit(1)
                                Text(model.shortPath(item.folder))
                                    .font(.caption)
                                    .foregroundStyle(.secondary)
                                    .lineLimit(1)
                                    .truncationMode(.middle)
                            }
                            Spacer(minLength: Theme.Space.s)
                            if model.yourCallPaths.contains(item.path) {
                                Badge(label: .yourCall)
                            }
                            SizeText(bytes: item.size).frame(width: 74, alignment: .trailing)
                        }
                        .padding(.horizontal, Theme.Space.s)
                        .padding(.vertical, 5)
                    }
                }
            }
            .frame(maxHeight: 240)
            .background(RoundedRectangle(cornerRadius: Theme.Radius.control).fill(Theme.cardFill))
            .overlay(RoundedRectangle(cornerRadius: Theme.Radius.control).strokeBorder(Theme.cardEdge))

            if !yourCall.isEmpty {
                VStack(alignment: .leading, spacing: Theme.Space.s) {
                    Callout(
                        text:
                            "\(yourCall.count == 1 ? "1 item is" : "\(yourCall.count) items are") marked Your call (\(ByteFormat.string(yourCall.reduce(0) { $0 + $1.size }))). They may be your own files or app data that can't be downloaded again."
                    )
                    HStack(spacing: Theme.Space.s) {
                        CheckBox(state: checkedYourCall ? .on : .off, tint: Theme.yourCall) {
                            checkedYourCall.toggle()
                        }
                        Text("I've checked these and want them in the Trash")
                            .onTapGesture { checkedYourCall.toggle() }
                    }
                }
            }

            Label(
                "Nothing is deleted yet. You can put items back from History or from the Trash in Finder. The space is freed when you empty the Trash.",
                systemImage: "arrow.uturn.backward.circle"
            )
            .font(.callout)
            .foregroundStyle(.secondary)
            .fixedSize(horizontal: false, vertical: true)

            HStack {
                Spacer()
                Button("Cancel", role: .cancel) {
                    model.pendingTrash = []
                    dismiss()
                }
                .keyboardShortcut(.cancelAction)
                Button("Move to Trash") { model.confirmTrash() }
                    .buttonStyle(.borderedProminent)
                    .keyboardShortcut(.defaultAction)
                    .disabled(!yourCall.isEmpty && !checkedYourCall)
            }
        }
        .padding(Theme.Space.xl)
        .frame(width: 540)
    }
}

/// First-run help for Full Disk Access.
struct SetupView: View {
    @Environment(AppModel.self) private var model
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        VStack(alignment: .leading, spacing: Theme.Space.l) {
            HStack(alignment: .top, spacing: Theme.Space.m) {
                Image(systemName: model.hasFullDiskAccess ? "lock.open.fill" : "lock.fill")
                    .font(.system(size: 30))
                    .foregroundStyle(model.hasFullDiskAccess ? Theme.safe : Theme.yourCall)
                    .frame(width: 40)
                VStack(alignment: .leading, spacing: Theme.Space.xs) {
                    Text(model.hasFullDiskAccess ? "Full Disk Access is on" : "Let Mac Space see your whole disk")
                        .font(.title2.weight(.semibold))
                    Text(
                        model.hasFullDiskAccess
                            ? "Mac Space can now see every folder in your home folder."
                            : "Without Full Disk Access, macOS hides some folders (like Mail, Safari and app data), so sizes come out too small."
                    )
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
                }
            }

            if !model.hasFullDiskAccess {
                Card {
                    Step(
                        number: 1,
                        text: "Click **Open System Settings** below. It opens Privacy & Security → Full Disk Access.")
                    Step(
                        number: 2,
                        text:
                            "Turn on the switch next to **Mac Space**. If it isn't in the list, click **+** and choose Mac Space from your Applications folder."
                    )
                    Step(
                        number: 3,
                        text:
                            "Come back here and click **Reopen Mac Space**. macOS only turns the access on after the app restarts."
                    )
                }
                Label(
                    "Mac Space only reads file sizes and dates. It never opens your files and never connects to the internet.",
                    systemImage: "lock.shield"
                )
                .font(.callout)
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)
            }

            HStack {
                if model.hasFullDiskAccess {
                    Spacer()
                    Button("Done") { dismiss() }
                        .buttonStyle(.borderedProminent)
                        .keyboardShortcut(.defaultAction)
                } else {
                    Button("Not Now") { dismiss() }
                    Spacer()
                    Button("Reopen Mac Space") { model.reopen() }
                        .help("macOS turns on Full Disk Access only after the app restarts.")
                    Button("Open System Settings") { model.openFullDiskAccessSettings() }
                        .buttonStyle(.borderedProminent)
                        .keyboardShortcut(.defaultAction)
                }
            }
        }
        .padding(Theme.Space.xl)
        .frame(width: 540)
        .task(id: model.hasFullDiskAccess) {
            // Once access is on, show the green "on" state briefly, then close.
            guard model.hasFullDiskAccess else { return }
            try? await Task.sleep(for: .seconds(2.5))
            dismiss()
        }
    }
}

private struct Step: View {
    let number: Int
    let text: LocalizedStringKey

    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: Theme.Space.m) {
            Text("\(number)")
                .font(.callout.weight(.bold))
                .foregroundStyle(.white)
                .frame(width: 22, height: 22)
                .background(Circle().fill(.tint))
            Text(text).fixedSize(horizontal: false, vertical: true)
        }
    }
}

struct HistoryView: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        if model.history.isEmpty {
            ContentUnavailableView(
                "Nothing cleared yet", systemImage: "clock.arrow.circlepath",
                description: Text("Everything you move to the Trash shows up here, with a way to put it back."))
        } else {
            Page {
                PageIntro(text: Screen.history.intro)
                Callout(
                    text:
                        "Items stay in the Trash until you empty it in Finder. Put Back works only while they're still there.",
                    kind: .info)
                ForEach(model.history) { record in
                    Card {
                        HStack {
                            Text(record.date.formatted(date: .abbreviated, time: .shortened)).font(.headline)
                            Spacer()
                            SizeText(bytes: record.totalSize, font: .headline)
                        }
                        VStack(spacing: 2) {
                            ForEach(record.items) { item in
                                HStack(spacing: Theme.Space.s) {
                                    VStack(alignment: .leading, spacing: 0) {
                                        Text((item.originalPath as NSString).lastPathComponent).lineLimit(1)
                                        Text(model.shortPath((item.originalPath as NSString).deletingLastPathComponent))
                                            .font(.caption)
                                            .foregroundStyle(.secondary)
                                            .lineLimit(1)
                                            .truncationMode(.middle)
                                    }
                                    Spacer(minLength: Theme.Space.s)
                                    SizeText(bytes: item.size).frame(width: 74, alignment: .trailing)
                                    Group {
                                        if item.putBack {
                                            Badge(text: "Put back", color: Theme.safe, systemImage: "checkmark")
                                        } else {
                                            Button("Put Back") { model.putBack(item, from: record) }
                                        }
                                    }
                                    .frame(width: 100, alignment: .trailing)
                                }
                                .padding(.horizontal, Theme.Space.s)
                                .padding(.vertical, 5)
                                .hoverHighlight()
                            }
                        }
                    }
                }
            }
        }
    }
}
