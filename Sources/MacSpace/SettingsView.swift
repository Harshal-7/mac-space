import MacSpaceCore
import SwiftUI

struct SettingsView: View {
    @Environment(AppModel.self) private var model
    @Environment(\.colorScheme) private var scheme

    var body: some View {
        @Bindable var model = model
        Page {
            PageHeading("Settings", "Choose how Mac Space looks and what it shows.")
            SectionHeading(title: "Appearance")
            Surface(spacing: 16) {
                HStack {
                    Label("Window theme", systemImage: "circle.lefthalf.filled")
                    Spacer()
                    Picker("Window theme", selection: $model.appearance) {
                        ForEach(AppearanceChoice.allCases) { Text($0.name).tag($0) }
                    }
                    .labelsHidden()
                    .pickerStyle(.segmented)
                    .frame(width: 250)
                }
                Divider()
                HStack(alignment: .top) {
                    Label("Accent color", systemImage: "paintpalette")
                    Spacer()
                    HStack(spacing: 4) {
                        ForEach(AccentTheme.allCases) { theme in
                            Button {
                                model.accent = theme
                            } label: {
                                Circle().fill(theme.accent).frame(width: 23, height: 23)
                                    .overlay {
                                        if model.accent == theme {
                                            Image(systemName: "checkmark")
                                                .font(.system(size: 11, weight: .bold))
                                                .foregroundStyle(scheme == .light ? Color.white : Color.black)
                                        }
                                    }
                                    .padding(3)
                                    .overlay(
                                        Circle().stroke(model.accent == theme ? theme.accent : .clear, lineWidth: 1.5))
                            }
                            .buttonStyle(.plain)
                            .help(theme.name)
                            .accessibilityLabel(theme.name)
                            .accessibilityAddTraits(model.accent == theme ? .isSelected : [])
                        }
                    }
                }
                Divider()
                HStack {
                    Label("Show storage tips on Overview", systemImage: "lightbulb")
                    Spacer()
                    Toggle("Show storage tips on Overview", isOn: $model.showStorageTips)
                        .labelsHidden().toggleStyle(.switch)
                }
            }

            SectionHeading(title: "Disk access")
            Surface(spacing: 14) {
                HStack {
                    VStack(alignment: .leading, spacing: 4) {
                        Label(
                            model.hasFullDiskAccess ? "Full Disk Access is on" : "Full Disk Access is off",
                            systemImage: model.hasFullDiskAccess ? "lock.open.fill" : "lock.fill"
                        )
                        .fontWeight(.medium)
                        .foregroundStyle(model.hasFullDiskAccess ? Theme.safe : Theme.yourCall)
                        Text(
                            model.hasFullDiskAccess
                                ? "Mac Space can count every folder in your home folder."
                                : "macOS hides some folders, so sizes come out too small."
                        )
                        .font(.callout).foregroundStyle(Theme.muted).lineLimit(1...3)
                    }
                    Spacer()
                    Button(model.hasFullDiskAccess ? "Show Details" : "Turn On…") { model.showSetup = true }
                        .buttonStyle(QuietStyle())
                }
                Divider()
                Label(
                    "Mac Space scans your home folder and the Applications folder. It reads only sizes and dates, never what’s inside your files, and it never touches macOS system files.",
                    systemImage: "lock.shield"
                )
                .font(.callout)
                .foregroundStyle(Theme.muted)
                .lineLimit(1...4)
            }
        }
    }
}
