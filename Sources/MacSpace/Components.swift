import AppKit
import MacSpaceCore
import SwiftUI

// MARK: - Containers

/// The rounded panel every screen is built from.
struct Surface<Content: View>: View {
    var padding: CGFloat = 18
    var spacing: CGFloat = Theme.Space.m
    @ViewBuilder var content: Content

    var body: some View {
        VStack(alignment: .leading, spacing: spacing) { content }
            .padding(padding)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(Theme.surface, in: RoundedRectangle(cornerRadius: Theme.Radius.surface))
            .overlay(RoundedRectangle(cornerRadius: Theme.Radius.surface).strokeBorder(Theme.line, lineWidth: 1))
    }
}

/// The big title and one line that says what the screen is for.
struct PageHeading: View {
    let title: String
    let subtitle: String

    init(_ title: String, _ subtitle: String) {
        self.title = title
        self.subtitle = subtitle
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 5) {
            Text(title).font(.system(size: 26, weight: .bold)).tracking(-0.6)
            // lineLimit, not fixedSize: a fixedSize paragraph measured at a tiny width once asked for an endless
            // height and broke the whole window.
            Text(subtitle)
                .font(.system(size: 13))
                .foregroundStyle(Theme.muted)
                .lineLimit(1...3)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(.isHeader)
    }
}

/// A scrolling page with even padding and a readable width on wide windows.
struct Page<Content: View>: View {
    @ViewBuilder var content: Content

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: Theme.Space.xl) { content }
                .padding(Theme.Space.page)
                .frame(maxWidth: 1180, alignment: .leading)
                .frame(maxWidth: .infinity)
        }
    }
}

/// A heading with a total on the right, above a block of rows.
struct SectionHeading: View {
    let title: String
    var trailing: String?

    var body: some View {
        HStack {
            Text(title).font(.system(size: 16, weight: .semibold))
            Spacer()
            if let trailing {
                Text(trailing).font(.system(size: 13, weight: .medium)).monospacedDigit().foregroundStyle(Theme.muted)
            }
        }
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(.isHeader)
    }
}

// MARK: - Buttons

private struct Pressable: View {
    @Environment(\.isEnabled) private var enabled
    @Environment(\.colorScheme) private var scheme
    @Environment(\.appAccent) private var accent
    @State private var hover = false
    let configuration: ButtonStyle.Configuration
    let primary: Bool

    var body: some View {
        configuration.label
            .font(.system(size: 13, weight: .medium))
            .lineLimit(1)
            .padding(.horizontal, 13)
            .frame(minHeight: 32)
            .foregroundStyle(primary ? (scheme == .light ? Color.white : Color.black) : Theme.ink)
            .background(primary ? accent : Theme.surface, in: RoundedRectangle(cornerRadius: Theme.Radius.control))
            .overlay(
                RoundedRectangle(cornerRadius: Theme.Radius.control)
                    .strokeBorder(primary ? Color.clear : Theme.line, lineWidth: 1)
            )
            .overlay(
                RoundedRectangle(cornerRadius: Theme.Radius.control)
                    .fill(Color.primary.opacity(configuration.isPressed ? 0.14 : (hover && enabled ? 0.055 : 0)))
            )
            .contentShape(RoundedRectangle(cornerRadius: Theme.Radius.control))
            .opacity(enabled ? 1 : 0.44)
            .onHover { hover = $0 }
    }
}

/// A filled button in the accent colour.
struct PrimaryStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View { Pressable(configuration: configuration, primary: true) }
}

/// A plain bordered button.
struct QuietStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View { Pressable(configuration: configuration, primary: false) }
}

/// A borderless icon button that shows its name as a tooltip and to VoiceOver.
struct IconButton: View {
    let title: String
    let systemImage: String
    var disabled = false
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            Image(systemName: systemImage)
                .font(.system(size: 14))
                .foregroundStyle(Theme.muted)
                .frame(width: 24, height: 24)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .disabled(disabled)
        .help(title)
        .accessibilityLabel(title)
    }
}

// MARK: - Small pieces

enum CheckState {
    case on, off, mixed
}

/// A checkbox in the accent colour (or a given tint), with a "some ticked" state for groups.
struct CheckBox: View {
    @Environment(\.appAccent) private var accent
    @Environment(\.colorScheme) private var scheme
    let state: CheckState
    var tint: Color?
    var disabled = false
    var label = "Select"
    let action: () -> Void

    var body: some View {
        let tint = tint ?? accent
        Button(action: action) {
            ZStack {
                RoundedRectangle(cornerRadius: 4.5)
                    .fill(state == .off ? Theme.surface : tint)
                RoundedRectangle(cornerRadius: 4.5)
                    .strokeBorder(state == .off ? Color.secondary.opacity(0.6) : tint, lineWidth: 1.2)
                if state != .off {
                    Image(systemName: state == .on ? "checkmark" : "minus")
                        .font(.system(size: 10, weight: .heavy))
                        .foregroundStyle(scheme == .light ? Color.white : Color.black)
                }
            }
            .frame(width: 18, height: 18)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .disabled(disabled)
        .opacity(disabled ? 0.35 : 1)
        .accessibilityLabel(label)
        .accessibilityValue(state == .on ? "Selected" : (state == .mixed ? "Partly selected" : "Not selected"))
        .accessibilityAddTraits(.isToggle)
    }
}

/// A small tag such as "Your call" or "Locked".
struct Tag: View {
    let text: String
    let color: Color

    var body: some View {
        Text(text)
            .font(.caption.weight(.medium))
            .lineLimit(1)
            .fixedSize()
            .foregroundStyle(color)
            .padding(.vertical, 3)
            .padding(.horizontal, 7)
            .background(color.opacity(0.10), in: RoundedRectangle(cornerRadius: 5))
    }
}

/// A small pill with an optional symbol, for status such as "Running".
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
        .background(Capsule().fill(color.opacity(0.13)))
        .foregroundStyle(color)
    }
}

/// A size such as "4.2 GB" with digits that don't jump around.
struct SizeText: View {
    let bytes: Int64
    var memory = false
    var font: Font = .system(size: 13)

    var body: some View {
        Text(memory ? ByteFormat.memory(bytes) : ByteFormat.string(bytes))
            .font(font)
            .monospacedDigit()
            .lineLimit(1)
            .fixedSize()
    }
}

/// A thin rounded bar for "how much of the biggest is this".
struct UsageBar: View {
    @Environment(\.appAccent) private var accent
    let fraction: Double
    var color: Color?
    var height: CGFloat = 5

    var body: some View {
        let color = color ?? accent
        GeometryReader { geo in
            Capsule().fill(Color.primary.opacity(0.07))
                .overlay(alignment: .leading) {
                    Capsule().fill(color)
                        .frame(width: max(fraction > 0 ? 3 : 0, geo.size.width * min(max(fraction, 0), 1)))
                }
        }
        .frame(height: height)
        .accessibilityHidden(true)
    }
}

/// One piece of a ribbon: a size and the colour it is drawn in.
struct RibbonPart: Identifiable {
    let title: String
    let bytes: Int64
    let color: Color
    var id: String { title }
}

/// A single bar split into mutually exclusive parts, with a legend that doesn't rely on colour alone.
struct Ribbon: View {
    let parts: [RibbonPart]
    var memory = false
    var height: CGFloat = 14

    var body: some View {
        let shown = parts.filter { $0.bytes > 0 }
        VStack(alignment: .leading, spacing: 12) {
            GeometryReader { geometry in
                let total = Double(max(1, shown.reduce(Int64(0)) { $0 + $1.bytes }))
                let usable = max(0, geometry.size.width - CGFloat(max(0, shown.count - 1)) * 2)
                HStack(spacing: 2) {
                    ForEach(shown) { part in
                        part.color
                            .frame(width: max(0, usable * CGFloat(Double(part.bytes) / total)))
                            .help("\(part.title) · \(format(part.bytes))")
                    }
                }
                .clipShape(RoundedRectangle(cornerRadius: Theme.Radius.bar, style: .continuous))
            }
            .frame(height: height)
            .accessibilityHidden(true)
            // A flow of legend items that wraps instead of squeezing when the window is narrow.
            ViewThatFits(in: .horizontal) {
                legend(shown, spacing: 22)
                VStack(alignment: .leading, spacing: 6) { ForEach(shown) { item($0) } }
            }
        }
    }

    private func legend(_ shown: [RibbonPart], spacing: CGFloat) -> some View {
        HStack(spacing: spacing) {
            ForEach(shown) { part in
                item(part)
                if part.id != shown.last?.id { Spacer(minLength: 0) }
            }
        }
    }

    private func item(_ part: RibbonPart) -> some View {
        HStack(spacing: 6) {
            Circle().fill(part.color).frame(width: 8, height: 8)
            Text(part.title).foregroundStyle(.secondary)
            Text(format(part.bytes)).fontWeight(.medium).monospacedDigit()
        }
        .font(.system(size: 12))
        .lineLimit(1)
        .accessibilityElement(children: .combine)
    }

    private func format(_ bytes: Int64) -> String { memory ? ByteFormat.memory(bytes) : ByteFormat.string(bytes) }
}

/// A rounded tile with a symbol, used as the icon of a row.
struct ActivityMark: View {
    let symbol: String
    var tint: Color?
    @Environment(\.appAccent) private var accent

    var body: some View {
        let tint = tint ?? accent
        Image(systemName: symbol)
            .font(.system(size: 15, weight: .medium))
            .foregroundStyle(tint)
            .frame(width: 31, height: 31)
            .background(tint.opacity(0.11), in: RoundedRectangle(cornerRadius: 8))
            .accessibilityHidden(true)
    }
}

/// The real app icon when we know the app, otherwise a symbol.
struct AppIconView: View {
    var bundleID: String?
    /// An .app path, used instead of the bundle id when given.
    var path: String?
    var fallback: String = "app.dashed"
    var size: CGFloat = 22
    /// Fixture runs never look at the real Mac, so they always show the symbol.
    @Environment(\.fixtureMode) private var fixtureMode

    var body: some View {
        if !fixtureMode, let image = path.map(Self.icon(atPath:)) ?? Self.icon(for: bundleID) {
            Image(nsImage: image)
                .resizable()
                .interpolation(.high)
                .frame(width: size, height: size)
                .accessibilityHidden(true)
        } else {
            Image(systemName: fallback)
                .font(.system(size: size * 0.62, weight: .medium))
                .foregroundStyle(.tint)
                .frame(width: size, height: size)
                .accessibilityHidden(true)
        }
    }

    @MainActor private static var cache: [String: NSImage] = [:]

    @MainActor static func icon(atPath path: String) -> NSImage? {
        if let hit = cache[path] { return hit }
        // A path that isn't an app (a cache folder, say) gets the plain symbol instead of a generic folder.
        guard path.hasSuffix(".app"), FileManager.default.fileExists(atPath: path) else { return nil }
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

private struct FixtureModeKey: EnvironmentKey {
    static let defaultValue = false
}

extension EnvironmentValues {
    /// True while the app runs on made-up data (screenshots and tests): nothing may look at the real Mac.
    var fixtureMode: Bool {
        get { self[FixtureModeKey.self] }
        set { self[FixtureModeKey.self] = newValue }
    }
}

/// Shows a soft background while the pointer is over the row.
struct HoverHighlight: ViewModifier {
    @State private var hovering = false

    func body(content: Content) -> some View {
        content
            .background(
                RoundedRectangle(cornerRadius: Theme.Radius.control)
                    .fill(hovering ? Color.primary.opacity(0.045) : .clear)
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
        HStack(alignment: .top, spacing: 9) {
            Image(systemName: kind.symbol).foregroundStyle(kind.color(accent: accent))
            // No fixedSize here: a long message once pushed the whole window out of place.
            Text(text)
                .font(.callout)
                .lineLimit(1...4)
                .frame(maxWidth: .infinity, alignment: .leading)
                .textSelection(.enabled)
            Button(action: close) { Image(systemName: "xmark") }
                .buttonStyle(.plain)
                .help("Dismiss")
                .accessibilityLabel("Dismiss message")
        }
        .padding(.horizontal, Theme.Space.page - 2)
        .padding(.vertical, 10)
        .background(kind.color(accent: accent).opacity(0.10))
        .accessibilityElement(children: .contain)
    }
}

/// A warning box inside a surface or sheet.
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
        .padding(.vertical, 8)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(RoundedRectangle(cornerRadius: Theme.Radius.control).fill(kind.color(accent: accent).opacity(0.1)))
    }
}

// MARK: - Review footer

/// The bar pinned under Clean Up and Big Files: what is selected and the button that reviews it.
struct ReviewFooter<Extra: View>: View {
    let count: Int
    let amount: String
    var emptyHint = "Choose items to review."
    var canSelectRebuildable = false
    var selectRebuildable: () -> Void = {}
    let clear: () -> Void
    let review: () -> Void
    @ViewBuilder var extra: Extra

    var body: some View {
        VStack(spacing: 0) {
            Rectangle().fill(Theme.line).frame(height: 1)
            HStack(spacing: Theme.Space.m) {
                VStack(alignment: .leading, spacing: 3) {
                    Text(count == 0 ? "Nothing selected" : "\(amount) selected")
                        .font(.system(size: 14, weight: .semibold))
                        .monospacedDigit()
                    Text(
                        count == 0
                            ? emptyHint
                            : "\(count) \(count == 1 ? "item" : "items") will go to the Trash first."
                    )
                    .font(.callout)
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
                }
                .accessibilityElement(children: .combine)
                Spacer(minLength: 4)
                extra
                if count > 0 {
                    Button("Clear selection", action: clear)
                        .buttonStyle(QuietStyle())
                } else if canSelectRebuildable {
                    Button("Select rebuildable", action: selectRebuildable)
                        .buttonStyle(QuietStyle())
                        .help("Select only files that apps can create again")
                }
                Button("Review selection", action: review)
                    .buttonStyle(PrimaryStyle())
                    .disabled(count == 0)
                    .keyboardShortcut(.delete, modifiers: .command)
                    .help("Review what will move to the Trash (⌘⌫)")
            }
            .padding(.vertical, 15)
            .padding(.horizontal, Theme.Space.page)
        }
        .background(Theme.canvas)
    }
}

extension ReviewFooter where Extra == EmptyView {
    init(
        count: Int, amount: String, emptyHint: String = "Choose items to review.", canSelectRebuildable: Bool = false,
        selectRebuildable: @escaping () -> Void = {}, clear: @escaping () -> Void, review: @escaping () -> Void
    ) {
        self.init(
            count: count, amount: amount, emptyHint: emptyHint, canSelectRebuildable: canSelectRebuildable,
            selectRebuildable: selectRebuildable, clear: clear, review: review, extra: { EmptyView() })
    }
}

/// A "i" button that opens a small popover with details.
struct InfoPopover<Content: View>: View {
    let title: String
    @ViewBuilder var content: Content
    @State private var shown = false

    var body: some View {
        Button {
            shown.toggle()
        } label: {
            Image(systemName: "info.circle")
                .font(.system(size: 15))
                .foregroundStyle(Theme.muted)
                .frame(width: 24, height: 24)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .help("Details: \(title)")
        .accessibilityLabel("Details for \(title)")
        .popover(isPresented: $shown, arrowEdge: .trailing) {
            content
                .padding(18)
                .frame(width: 320, alignment: .leading)
        }
    }
}
