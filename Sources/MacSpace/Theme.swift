import AppKit
import SwiftUI

// MARK: - Colour

extension Color {
    /// A colour with its own light and dark mode values.
    init(light: UInt32, dark: UInt32) {
        self.init(
            nsColor: NSColor(name: nil) { appearance in
                let isDark = appearance.bestMatch(from: [.aqua, .darkAqua]) == .darkAqua
                return NSColor(hex: isDark ? dark : light)
            })
    }

    init(hex: UInt32) {
        self.init(nsColor: NSColor(hex: hex))
    }
}

extension NSColor {
    convenience init(hex: UInt32) {
        self.init(
            srgbRed: CGFloat((hex >> 16) & 0xFF) / 255, green: CGFloat((hex >> 8) & 0xFF) / 255,
            blue: CGFloat(hex & 0xFF) / 255, alpha: 1)
    }
}

/// The colour themes people can pick in Settings. Each has an accent and a matching set of ring colours.
enum AccentTheme: String, CaseIterable, Identifiable {
    case violet, blue, purple, plum, red, orange

    var id: String { rawValue }

    var name: String {
        switch self {
        case .violet: return "Violet"
        case .blue: return "Blue"
        case .purple: return "Purple"
        case .plum: return "Dark purple"
        case .red: return "Red"
        case .orange: return "Orange"
        }
    }

    var accent: Color {
        switch self {
        case .violet: return Color(light: 0x6E56CF, dark: 0x9E8CFC)
        case .blue: return Color(light: 0x0B6BCB, dark: 0x4C9EFF)
        case .purple: return Color(light: 0x8E4EC6, dark: 0xBF7AF0)
        case .plum: return Color(light: 0x5B2A86, dark: 0xA57BD8)
        case .red: return Color(light: 0xD13B3B, dark: 0xFF6369)
        case .orange: return Color(light: 0xD9620B, dark: 0xFF8B3E)
        }
    }

    /// Ring chart colours, biggest slice first. Neighbours differ clearly; all sit well with the accent.
    var ring: [Color] {
        switch self {
        case .violet:
            return hexes(
                [0x7C66DC, 0x3E8EF7, 0x22B5C9, 0xD6409F, 0xA855F7, 0x5B6CF0, 0x2FB57F, 0xF2A33A],
                [0x9E8CFC, 0x5EA6FF, 0x3DD4E6, 0xF060B8, 0xC084FC, 0x8191FF, 0x4CD69A, 0xFFBF5C])
        case .blue:
            return hexes(
                [0x0B6BCB, 0x22B5C9, 0x5B6CF0, 0x2FB57F, 0x8E4EC6, 0x3E8EF7, 0xF2A33A, 0xD6409F],
                [0x4C9EFF, 0x3DD4E6, 0x8191FF, 0x4CD69A, 0xBF7AF0, 0x7BB8FF, 0xFFBF5C, 0xF060B8])
        case .purple:
            return hexes(
                [0x8E4EC6, 0xD6409F, 0x5B6CF0, 0x22B5C9, 0xF2A33A, 0x6E56CF, 0x2FB57F, 0x3E8EF7],
                [0xBF7AF0, 0xF060B8, 0x8191FF, 0x3DD4E6, 0xFFBF5C, 0x9E8CFC, 0x4CD69A, 0x5EA6FF])
        case .plum:
            return hexes(
                [0x5B2A86, 0xB0417F, 0x3D5AB8, 0x1F8A9E, 0x8E4EC6, 0xC9822B, 0x2E8B65, 0x6E56CF],
                [0xA57BD8, 0xE070AE, 0x7B95EC, 0x45C2D6, 0xBF7AF0, 0xF0AF5C, 0x56C996, 0x9E8CFC])
        case .red:
            return hexes(
                [0xD13B3B, 0xE5793A, 0xD6409F, 0x8E4EC6, 0x3E8EF7, 0xE0B33A, 0x22B5C9, 0x5B6CF0],
                [0xFF6369, 0xFF9A5C, 0xF060B8, 0xBF7AF0, 0x5EA6FF, 0xFFD15C, 0x3DD4E6, 0x8191FF])
        case .orange:
            return hexes(
                [0xD9620B, 0xE0B33A, 0xD13B3B, 0x22B5C9, 0x8E4EC6, 0x2FB57F, 0x3E8EF7, 0xD6409F],
                [0xFF8B3E, 0xFFD15C, 0xFF6369, 0x3DD4E6, 0xBF7AF0, 0x4CD69A, 0x5EA6FF, 0xF060B8])
        }
    }

    private func hexes(_ light: [UInt32], _ dark: [UInt32]) -> [Color] {
        zip(light, dark).map { Color(light: $0, dark: $1) }
    }

    static let storageKey = "accentTheme"
    static let standard: AccentTheme = .violet
}

// MARK: - Tokens

/// Design tokens shared by every screen.
enum Theme {
    /// Good to clear: comes back by itself.
    static let safe = Color(light: 0x1F8A55, dark: 0x4CC38A)
    /// Your own stuff: think first.
    static let yourCall = Color(light: 0xB8650A, dark: 0xF0A34A)
    static let danger = Color(light: 0xCE2C31, dark: 0xFF6369)
    static let neutral = Color(light: 0xB4B4BA, dark: 0x5A5A63)

    /// Card fill and edge: a light lift off the window background in both modes.
    static let cardFill = Color(light: 0xFFFFFF, dark: 0x2A2A30)
    static let cardEdge = Color.primary.opacity(0.08)
    static let rowHover = Color.primary.opacity(0.045)

    enum Radius {
        static let card: CGFloat = 12
        static let control: CGFloat = 8
        static let bar: CGFloat = 4
    }

    enum Space {
        static let xs: CGFloat = 4
        static let s: CGFloat = 8
        static let m: CGFloat = 12
        static let l: CGFloat = 16
        static let xl: CGFloat = 24
        /// Padding around a whole page.
        static let page: CGFloat = 24
    }

    /// Readable width for pages on wide windows.
    static let pageMaxWidth: CGFloat = 980
}

// MARK: - Environment

private struct AppAccentKey: EnvironmentKey {
    static let defaultValue: Color = AccentTheme.standard.accent
}

private struct RingPaletteKey: EnvironmentKey {
    static let defaultValue: [Color] = AccentTheme.standard.ring
}

extension EnvironmentValues {
    /// The accent colour from Settings, for custom drawing (native controls use `.tint`).
    var appAccent: Color {
        get { self[AppAccentKey.self] }
        set { self[AppAccentKey.self] = newValue }
    }

    var ringPalette: [Color] {
        get { self[RingPaletteKey.self] }
        set { self[RingPaletteKey.self] = newValue }
    }
}
