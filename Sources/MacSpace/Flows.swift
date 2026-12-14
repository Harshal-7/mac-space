import AppKit
import MacSpaceCore
import SwiftUI

// The full-page states shown instead of a screen while there are no results yet.

/// A big symbol tile, a headline and a short paragraph, centered.
private struct FlowLayout<Actions: View>: View {
    @Environment(\.appAccent) private var accent
    let symbol: String
    var warning = false
    let title: String
    let message: String
    @ViewBuilder var actions: Actions

    var body: some View {
        let tint = warning ? Theme.yourCall : accent
        ScrollView {
            VStack(spacing: 22) {
                Image(systemName: symbol)
                    .font(.system(size: 44, weight: .medium))
                    .symbolRenderingMode(.hierarchical)
                    .foregroundStyle(tint)
                    .frame(width: 94, height: 94)
                    .background(tint.opacity(0.1), in: RoundedRectangle(cornerRadius: 25))
                    .accessibilityHidden(true)
                VStack(spacing: 10) {
                    Text(title).font(.system(size: 25, weight: .bold)).tracking(-0.4)
                        .multilineTextAlignment(.center)
                    Text(message)
                        .font(.system(size: 14))
                        .lineSpacing(3)
                        .foregroundStyle(Theme.muted)
                        .multilineTextAlignment(.center)
                        .lineLimit(1...6)
                }
                .frame(maxWidth: 440)
                .accessibilityElement(children: .combine)
                actions
            }
            .padding(Theme.Space.page)
            .frame(maxWidth: .infinity, minHeight: 440)
        }
    }
}

// MARK: - Welcome pages

/// Three short pages before the first scan. The second one is the real Full Disk Access setup.
struct OnboardingFlow: View {
    @Environment(AppModel.self) private var model
    @State private var step = 0

    private let titles = [
        "See what’s taking up space",
        "You control disk access",
        "Review before moving anything",
    ]
    private let symbols = ["internaldrive.fill", "lock.shield.fill", "checkmark.shield.fill"]

    var body: some View {
        FlowLayout(symbol: symbols[step], title: titles[step], message: message) {
            VStack(spacing: 22) {
                if step == 1 { accessActions }
                HStack(spacing: 8) {
                    ForEach(0..<3, id: \.self) { index in
                        Capsule().fill(index == step ? AnyShapeStyle(.tint) : AnyShapeStyle(Theme.line))
                            .frame(width: index == step ? 22 : 8, height: 8)
                    }
                }
                .accessibilityElement()
                .accessibilityLabel("Step \(step + 1) of 3")
                HStack(spacing: 10) {
                    Button(step == 0 ? "Skip" : "Back") {
                        if step == 0 { finish() } else { step -= 1 }
                    }
                    .buttonStyle(QuietStyle())
                    Button(step == 2 ? "Continue" : "Next") {
                        if step == 2 { finish() } else { step += 1 }
                    }
                    .buttonStyle(PrimaryStyle())
                    .keyboardShortcut(.defaultAction)
                }
            }
        }
    }

    private var message: String {
        switch step {
        case 0:
            return
                "Explore your folders, review large files and see which caches your apps can rebuild. Mac Space reads only sizes and dates, never what’s inside your files."
        case 1:
            return model.hasFullDiskAccess
                ? "Full Disk Access is on, so Mac Space can count every folder in your home folder."
                : "Without Full Disk Access, macOS hides some folders (like Mail, Safari and app data), so sizes come out too small. You can turn it on now or later from the sidebar."
        default:
            return
                "Choose individual items, check the total and confirm. Everything goes to the Trash first, so you can put it back from History while it’s still there."
        }
    }

    /// The real permission steps, as in the sidebar's Full Disk Access help.
    @ViewBuilder private var accessActions: some View {
        if model.hasFullDiskAccess {
            Label("Full Disk Access is on", systemImage: "lock.open.fill").foregroundStyle(Theme.safe)
        } else {
            HStack(spacing: 10) {
                Button("Open System Settings") { model.openFullDiskAccessSettings() }
                    .buttonStyle(QuietStyle())
                Button("Reopen Mac Space") { model.reopen() }
                    .buttonStyle(QuietStyle())
                    .help("macOS turns on Full Disk Access only after the app restarts.")
            }
        }
    }

    private func finish() {
        model.onboardingDone = true
        // The welcome pages already offered the setup, so the sheet doesn't pop up on top of the first scan.
        UserDefaults.standard.set(true, forKey: "setupShown")
    }
}

// MARK: - First scan, scanning, interrupted

/// Shown before the very first scan (and after a stopped one with no results).
struct FirstScanFlow: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        FlowLayout(
            symbol: "magnifyingglass.circle.fill",
            title: model.scanProblem == .stopped ? "The scan was stopped" : "Ready for your first scan",
            message: model.scanProblem == .stopped
                ? "Nothing was kept from it. Scan again when you’re ready."
                : "Mac Space looks through your home folder and Applications, then shows your biggest folders, big files and things that are safe to clear."
        ) {
            VStack(spacing: 14) {
                Button("Scan My Mac") { model.scan() }
                    .buttonStyle(PrimaryStyle())
                    .keyboardShortcut(.defaultAction)
                if let disk = model.disk {
                    Text("\(ByteFormat.string(disk.free)) free of \(ByteFormat.string(disk.total))")
                        .monospacedDigit()
                        .foregroundStyle(Theme.muted)
                }
                Label(
                    "Only sizes are read, never what’s inside your files. Nothing is removed unless you say so.",
                    systemImage: "lock.shield"
                )
                .font(.callout)
                .foregroundStyle(Theme.muted)
                .multilineTextAlignment(.center)
                .lineLimit(1...3)
                .frame(maxWidth: 440)
            }
        }
    }
}

/// Shown while the first scan runs. How long it takes isn't known, so the bar just moves.
struct ScanningFlow: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        FlowLayout(
            symbol: "internaldrive.fill", title: "Looking through your Mac",
            message: "This usually takes under a minute."
        ) {
            VStack(spacing: 14) {
                ProgressView().progressViewStyle(.linear).frame(width: 330)
                    .accessibilityLabel("Scanning")
                Text("\(model.progressFiles.formatted()) files · \(ByteFormat.string(model.progressBytes))")
                    .monospacedDigit()
                    .foregroundStyle(Theme.muted)
                Text(model.progressPath.isEmpty ? " " : model.shortPath(model.progressPath))
                    .font(.callout)
                    .foregroundStyle(.tertiary)
                    .lineLimit(1)
                    .truncationMode(.middle)
                    .frame(width: 330)
                Button("Stop Scan") { model.cancelScan() }
                    .buttonStyle(QuietStyle())
                    .keyboardShortcut(.cancelAction)
            }
        }
    }
}

/// Shown when a scan ended by itself without results.
struct InterruptedFlow: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        FlowLayout(
            symbol: "exclamationmark.triangle.fill", warning: true, title: "The scan was interrupted",
            message: "Nothing was changed on your Mac. Try the scan again when you’re ready."
        ) {
            Button("Try Again") { model.scan() }
                .buttonStyle(PrimaryStyle())
                .keyboardShortcut(.defaultAction)
        }
    }
}
