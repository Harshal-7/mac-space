import AppKit
import MacSpaceCore
import SwiftUI

// MARK: - Containers

/// The rounded panel every screen is built from.
struct Card<Content: View>: View {
    var padding: CGFloat = Theme.Space.l
    var spacing: CGFloat = Theme.Space.m
    var edge: Color = Theme.cardEdge
    @ViewBuilder var content: Content

    var body: some View {
        VStack(alignment: .leading, spacing: spacing) { content }
            .padding(padding)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(RoundedRectangle(cornerRadius: Theme.Radius.card).fill(Theme.cardFill))
            .overlay(RoundedRectangle(cornerRadius: Theme.Radius.card).strokeBorder(edge))
    }
}

/// A scrolling page with even padding and a readable width on wide windows.
struct Page<Content: View>: View {
    @ViewBuilder var content: Content

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: Theme.Space.l) { content }
                .padding(Theme.Space.page)
                .frame(maxWidth: Theme.pageMaxWidth, alignment: .leading)
                .frame(maxWidth: .infinity)
        }
        // The title bar has no background (a band there didn't line up with the sidebar edge), so cut the
        // page off at the title bar instead of letting it scroll underneath.
        .clipped()
        .mask {
            // A short fade so text doesn't stop on a hard line.
            VStack(spacing: 0) {
                LinearGradient(colors: [.clear, .black], startPoint: .top, endPoint: .bottom).frame(height: 14)
                Color.black
            }
        }
    }
}

/// One line under the window title that says what the screen is for.
struct PageIntro: View {
    let text: String

    var body: some View {
        Text(text)
            .font(.callout)
            .foregroundStyle(.secondary)
            // lineLimit, not fixedSize: Big Files shows this outside a scroll view, where fixedSize text
            // measured at a tiny width asked for an endless height and broke the whole window.
            .lineLimit(1...3)
            .frame(maxWidth: .infinity, alignment: .leading)
    }
}

/// The bar pinned to the bottom of a screen with its main action.
struct ActionBar<Leading: View, Trailing: View>: View {
    @ViewBuilder var leading: Leading
    @ViewBuilder var trailing: Trailing

    var body: some View {
        HStack(spacing: Theme.Space.m) {
            leading
            Spacer(minLength: Theme.Space.m)
            trailing
        }
        .padding(.horizontal, Theme.Space.xl)
        .padding(.vertical, 14)
        .background(.bar)
        .overlay(alignment: .top) { Divider() }
    }
}

// MARK: - Small pieces

enum CheckState {
    case on, off, mixed
}

/// A checkbox in the accent colour (or a given tint), with a "some ticked" state for section headers.
struct CheckBox: View {
    @Environment(\.appAccent) private var accent
    let state: CheckState
    var tint: Color?
    var disabled = false
    let action: () -> Void

    var body: some View {
        let tint = tint ?? accent
        Button(action: action) {
            ZStack {
                RoundedRectangle(cornerRadius: 4.5)
                    .fill(state == .off ? Color.clear : tint)
                RoundedRectangle(cornerRadius: 4.5)
                    .strokeBorder(state == .off ? Color.secondary.opacity(0.6) : tint, lineWidth: 1.2)
                if state != .off {
                    Image(systemName: state == .on ? "checkmark" : "minus")
                        .font(.system(size: 10, weight: .heavy))
                        .foregroundStyle(.white)
                }
            }
            .frame(width: 17, height: 17)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .disabled(disabled)
        .opacity(disabled ? 0.35 : 1)
        .accessibilityLabel(state == .on ? "Ticked" : (state == .mixed ? "Some ticked" : "Not ticked"))
    }
}

/// A small coloured label such as "Safe" or "Your call".
struct Badge: View {
    let text: String
    let color: Color
    var systemImage: String?

    var body: some View {
        HStack(spacing: 4) {
            if let systemImage { Image(systemName: systemImage) }
            Text(text)
        }
        .font(.caption.weight(.semibold))
        .lineLimit(1)
        .fixedSize()
        .padding(.horizontal, 8)
        .padding(.vertical, 3)
        .background(Capsule().fill(color.opacity(0.15)))
        .foregroundStyle(color)
    }
}

extension Badge {
    init(label: CleanLabel) {
        self.init(
            text: label == .safe ? "Safe" : "Your call",
            color: label == .safe ? Theme.safe : Theme.yourCall,
            systemImage: label == .safe ? "checkmark.shield" : "hand.raised")
    }
}

/// A size such as "4.2 GB" with digits that don't jump around.
struct SizeText: View {
    let bytes: Int64
    var memory = false
    var font: Font = .body

    var body: some View {
        Text(memory ? ByteFormat.memory(bytes) : ByteFormat.string(bytes))
            .font(font)
            .monospacedDigit()
            .lineLimit(1)
            .fixedSize()
    }
}

/// A thin rounded bar for "how much of the parent is this".
struct UsageBar: View {
    @Environment(\.appAccent) private var accent
    let fraction: Double
    var color: Color?
    var height: CGFloat = 6

    var body: some View {
        let color = color ?? accent
        GeometryReader { geo in
            ZStack(alignment: .leading) {
                Capsule().fill(Color.primary.opacity(0.08))
                Capsule().fill(color)
                    .frame(width: max(fraction > 0 ? 3 : 0, geo.size.width * min(max(fraction, 0), 1)))
            }
        }
        .frame(height: height)
    }
}

/// A big number with a coloured label under it.
struct StatTile: View {
    let value: String
    let label: String
    var color: Color?
    var help: String?
    @Environment(\.appAccent) private var accent

    var body: some View {
        let color = color ?? accent
        VStack(alignment: .leading, spacing: 2) {
            Text(value)
                .font(.system(.title, design: .rounded).weight(.semibold))
                .monospacedDigit()
            HStack(spacing: 6) {
                Circle().fill(color).frame(width: 8, height: 8)
                Text(label).foregroundStyle(.secondary)
            }
            .font(.callout)
        }
        .help(help ?? "")
    }
}

/// A coloured dot with text, for chart and bar legends.
struct LegendItem: View {
    let color: Color
    let text: String

    var body: some View {
        HStack(spacing: 6) {
            Circle().fill(color).frame(width: 8, height: 8)
            Text(text).monospacedDigit()
        }
    }
}

/// A borderless icon button that shows its name as a tooltip.
struct IconButton: View {
    let title: String
    let systemImage: String
    var disabled = false
    let action: () -> Void

    var body: some View {
        Button(title, systemImage: systemImage, action: action)
            .labelStyle(.iconOnly)
            .buttonStyle(.borderless)
            .foregroundStyle(.secondary)
            .disabled(disabled)
            .help(title)
    }
}

/// The real app icon when we know the app, otherwise a symbol.
struct AppIconView: View {
    var bundleID: String?
    /// An .app path, used instead of the bundle id when given.
    var path: String?
    var fallback: String = "app.dashed"
    var size: CGFloat = 22

    var body: some View {
        if let image = path.map(Self.icon(atPath:)) ?? Self.icon(for: bundleID) {
            Image(nsImage: image)
                .resizable()
                .interpolation(.high)
                .frame(width: size, height: size)
        } else {
            Image(systemName: fallback)
                .font(.system(size: size * 0.62))
                .foregroundStyle(.secondary)
                .frame(width: size, height: size)
        }
    }

    @MainActor private static var cache: [String: NSImage] = [:]

    @MainActor static func icon(atPath path: String) -> NSImage {
        if let hit = cache[path] { return hit }
        let image = NSWorkspace.shared.icon(forFile: path)
        cache[path] = image
        return image
    }

    @MainActor static func icon(for bundleID: String?) -> NSImage? {
        guard let bundleID else { return nil }
        if let hit = cache[bundleID] { return hit }
        guard let url = NSWorkspace.shared.urlForApplication(withBundleIdentifier: bundleID) else { return nil }
        let image = NSWorkspace.shared.icon(forFile: url.path)
        cache[bundleID] = image
        return image
    }
}

/// Shows a soft background while the pointer is over the row.
struct HoverHighlight: ViewModifier {
    @State private var hovering = false

    func body(content: Content) -> some View {
        content
            .background(
                RoundedRectangle(cornerRadius: Theme.Radius.control)
                    .fill(hovering ? Theme.rowHover : .clear)
            )
            .onHover { hovering = $0 }
    }
}

extension View {
    func hoverHighlight() -> some View { modifier(HoverHighlight()) }
}

// MARK: - Notices

enum NoticeKind {
    case info, success, warning

    func color(accent: Color) -> Color {
        switch self {
        case .info: return accent
        case .success: return Theme.safe
        case .warning: return Theme.yourCall
        }
    }

    var symbol: String {
        switch self {
        case .info: return "info.circle.fill"
        case .success: return "checkmark.circle.fill"
        case .warning: return "exclamationmark.triangle.fill"
        }
    }
}

/// A message after an action ("Moved 3 items to the Trash"), with a close button.
struct NoticeBar: View {
    @Environment(\.appAccent) private var accent
    let text: String
    var kind: NoticeKind = .info
    let close: () -> Void

    var body: some View {
        HStack(alignment: .top, spacing: Theme.Space.s) {
            Image(systemName: kind.symbol).foregroundStyle(kind.color(accent: accent))
            // No fixedSize here: the split view measures this bar at a tiny width, and a long message then
            // asked for a huge height, which pushed the whole window out of place.
            Text(text)
                .lineLimit(1...4)
                .frame(maxWidth: .infinity, alignment: .leading)
            IconButton(title: "Close", systemImage: "xmark", action: close)
        }
        .padding(Theme.Space.m)
        .background(kind.color(accent: accent).opacity(0.12))
    }
}

/// A warning box inside a card or sheet.
struct Callout: View {
    @Environment(\.appAccent) private var accent
    let text: String
    var kind: NoticeKind = .warning

    var body: some View {
        Label {
            Text(text).fixedSize(horizontal: false, vertical: true)
        } icon: {
            Image(systemName: kind.symbol).foregroundStyle(kind.color(accent: accent))
        }
        .font(.callout)
        .padding(.horizontal, 10)
        .padding(.vertical, 7)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(RoundedRectangle(cornerRadius: Theme.Radius.control).fill(kind.color(accent: accent).opacity(0.1)))
    }
}

/// A filled capsule in the accent colour, drawn by hand so the toolbar can't restyle it.
struct PrimaryCapsuleStyle: ButtonStyle {
    @Environment(\.appAccent) private var accent
    @Environment(\.isEnabled) private var isEnabled

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.body.weight(.medium))
            .foregroundStyle(.white)
            .padding(.horizontal, 12)
            .padding(.vertical, 5)
            .background(Capsule().fill(accent.opacity(configuration.isPressed ? 0.75 : 1)))
            .opacity(isEnabled ? 1 : 0.5)
            .contentShape(Capsule())
    }
}

/// The buttons in the bottom action bar: taller and roomier than the system's small bordered buttons.
struct BarButtonStyle: ButtonStyle {
    var prominent = false
    @Environment(\.appAccent) private var accent
    @Environment(\.isEnabled) private var isEnabled

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.body.weight(.medium))
            .foregroundStyle(prominent ? Color.white : Color.primary)
            .padding(.horizontal, 16)
            .frame(height: 32)
            .background(
                RoundedRectangle(cornerRadius: Theme.Radius.control)
                    .fill(prominent ? accent : Color.primary.opacity(0.09))
            )
            .opacity(configuration.isPressed ? 0.75 : (isEnabled ? 1 : 0.4))
            .contentShape(RoundedRectangle(cornerRadius: Theme.Radius.control))
    }
}

extension ToolbarContent {
    /// macOS 26 puts a glass bubble behind toolbar items; our capsule draws its own background.
    @ToolbarContentBuilder func hidesSharedToolbarBackground() -> some ToolbarContent {
        if #available(macOS 26, *) {
            sharedBackgroundVisibility(.hidden)
        } else {
            self
        }
    }
}
