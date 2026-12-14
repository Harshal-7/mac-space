import MacSpaceCore
import SwiftUI

/// Asks before anything moves. Lists every item, its size and the total.
struct TrashConfirmView: View {
    @Environment(AppModel.self) private var model
    @Environment(\.dismiss) private var dismiss
    @Environment(\.appAccent) private var accent
    @State private var checkedYourCall = false

    var body: some View {
        let items = model.pendingTrash
        let total = items.reduce(Int64(0)) { $0 + $1.size }
        let yourCall = items.filter { model.yourCallPaths.contains($0.path) }

        VStack(alignment: .leading, spacing: 15) {
            HStack(spacing: 13) {
                Image(systemName: "trash")
                    .font(.system(size: 23, weight: .medium))
                    .foregroundStyle(accent)
                    .frame(width: 46, height: 46)
                    .background(accent.opacity(0.10), in: RoundedRectangle(cornerRadius: 12))
                    .accessibilityHidden(true)
                VStack(alignment: .leading, spacing: 4) {
                    Text(items.count == 1 ? "Move this item to the Trash?" : "Move \(items.count) items to the Trash?")
                        .font(.system(size: 19, weight: .semibold))
                    Text("\(ByteFormat.string(total)) in total").foregroundStyle(Theme.muted).monospacedDigit()
                }
                .accessibilityElement(children: .combine)
            }
            Divider()
            ScrollView {
                VStack(spacing: 11) {
                    ForEach(items) { item in
                        HStack(spacing: 10) {
                            Image(systemName: item.isDirectory ? "folder.fill" : "doc.fill")
                                .frame(width: 18)
                                .foregroundStyle(accent)
                            VStack(alignment: .leading, spacing: 0) {
                                Text(item.name).lineLimit(1).truncationMode(.middle)
                                Text(model.shortPath(item.folder))
                                    .font(.caption).foregroundStyle(Theme.muted)
                                    .lineLimit(1).truncationMode(.middle)
                            }
                            Spacer(minLength: 8)
                            if model.yourCallPaths.contains(item.path) { Tag(text: "Your call", color: Theme.yourCall) }
                            SizeText(bytes: item.size).foregroundStyle(Theme.muted)
                        }
                        .accessibilityElement(children: .combine)
                    }
                }
                .padding(.vertical, 2)
            }
            .frame(maxHeight: 240)
            Divider()
            if !yourCall.isEmpty {
                VStack(alignment: .leading, spacing: Theme.Space.s) {
                    Label(
                        "\(yourCall.count == 1 ? "1 item is" : "\(yourCall.count) items are") your own files or app data (\(ByteFormat.string(yourCall.reduce(0) { $0 + $1.size }))). Some of it can't be downloaded again.",
                        systemImage: "exclamationmark.triangle.fill"
                    )
                    .foregroundStyle(Theme.yourCall)
                    .fontWeight(.medium)
                    .lineLimit(1...4)
                    HStack(spacing: Theme.Space.s) {
                        CheckBox(
                            state: checkedYourCall ? .on : .off, tint: Theme.yourCall,
                            label: "I've checked these and want them in the Trash"
                        ) { checkedYourCall.toggle() }
                        Text("I've checked these and want them in the Trash")
                            .onTapGesture { checkedYourCall.toggle() }
                    }
                }
            }
            Text(
                "Nothing is deleted yet. Put items back from History or from the Trash in Finder. Moving them to the Trash won’t free space until you empty it."
            )
            .foregroundStyle(Theme.muted)
            .lineSpacing(2)
            .lineLimit(1...5)
            HStack {
                Spacer()
                Button("Cancel") {
                    model.pendingTrash = []
                    dismiss()
                }
                .buttonStyle(QuietStyle())
                .keyboardShortcut(.cancelAction)
                Button("Move to Trash") { model.confirmTrash() }
                    .buttonStyle(PrimaryStyle())
                    .keyboardShortcut(.defaultAction)
                    .disabled(!yourCall.isEmpty && !checkedYourCall)
            }
        }
        .padding(24)
        .frame(width: 500)
        .background(Theme.surface)
    }
}

/// Full Disk Access help: opens from the sidebar, and once by itself after the welcome pages.
struct SetupView: View {
    @Environment(AppModel.self) private var model
    @Environment(\.dismiss) private var dismiss
    @Environment(\.appAccent) private var accent

    var body: some View {
        let on = model.hasFullDiskAccess
        let tint = on ? Theme.safe : Theme.yourCall
        VStack(alignment: .leading, spacing: 18) {
            HStack(alignment: .top, spacing: 14) {
                Image(systemName: on ? "lock.open.fill" : "lock.fill")
                    .font(.system(size: 24, weight: .medium))
                    .foregroundStyle(tint)
                    .frame(width: 52, height: 52)
                    .background(tint.opacity(0.11), in: RoundedRectangle(cornerRadius: 14))
                    .accessibilityHidden(true)
                VStack(alignment: .leading, spacing: 5) {
                    Text(on ? "Full Disk Access is on" : "Let Mac Space see your whole disk")
                        .font(.system(size: 20, weight: .bold))
                    Text(
                        on
                            ? "Mac Space can now see every folder in your home folder."
                            : "Without Full Disk Access, macOS hides some folders (like Mail, Safari and app data), so sizes come out too small."
                    )
                    .foregroundStyle(Theme.muted)
                    .lineLimit(1...5)
                }
                .accessibilityElement(children: .combine)
            }

            if !on {
                Surface(spacing: 14) {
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
                .foregroundStyle(Theme.muted)
                .lineLimit(1...3)
            }

            HStack {
                if on {
                    Spacer()
                    Button("Done") { dismiss() }.buttonStyle(PrimaryStyle()).keyboardShortcut(.defaultAction)
                } else {
                    Button("Not Now") { dismiss() }.buttonStyle(QuietStyle())
                    Spacer()
                    Button("Reopen Mac Space") { model.reopen() }
                        .buttonStyle(QuietStyle())
                        .help("macOS turns on Full Disk Access only after the app restarts.")
                    Button("Open System Settings") { model.openFullDiskAccessSettings() }
                        .buttonStyle(PrimaryStyle())
                        .keyboardShortcut(.defaultAction)
                }
            }
        }
        .padding(26)
        .frame(width: 520)
        .background(Theme.surface)
        .task(id: model.hasFullDiskAccess) {
            // Once access is on, show the green "on" state briefly, then close.
            guard model.hasFullDiskAccess, !model.isFixture else { return }
            try? await Task.sleep(for: .seconds(2.5))
            dismiss()
        }
    }
}

private struct Step: View {
    @Environment(\.colorScheme) private var scheme
    let number: Int
    let text: LocalizedStringKey

    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: Theme.Space.m) {
            Text("\(number)")
                .font(.callout.weight(.bold))
                .foregroundStyle(scheme == .light ? Color.white : Color.black)
                .frame(width: 22, height: 22)
                .background(Circle().fill(.tint))
                .accessibilityHidden(true)
            Text(text).lineLimit(1...4)
        }
        .accessibilityElement(children: .combine)
        .accessibilityLabel("Step \(number)")
    }
}
