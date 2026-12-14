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

/// The colour themes people can pick in Settings. The stored raw values never change, so saved choices survive.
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
        case .blue: return Color(light: 0x1768DB, dark: 0x64A6FF)
        case .purple: return Color(light: 0x8E4EC6, dark: 0xBF7AF0)
        case .plum: return Color(light: 0x5B2A86, dark: 0xA57BD8)
        case .red: return Color(light: 0xD13B3B, dark: 0xFF6369)
        case .orange: return Color(light: 0xB45513, dark: 0xFFAB63)
        }
    }

    static let storageKey = "accentTheme"
    static let standard: AccentTheme = .violet
}

/// Follow the Mac's light/dark setting (the default), or force one.
enum AppearanceChoice: String, CaseIterable, Identifiable {
    case system, light, dark

    var id: String { rawValue }

    var name: String {
        switch self {
        case .system: return "Match Mac"
        case .light: return "Light"
        case .dark: return "Dark"
        }
    }

    var scheme: ColorScheme? {
        switch self {
        case .system: return nil
        case .light: return .light
        case .dark: return .dark
        }
    }

    static let storageKey = "appearanceChoice"
}

// MARK: - Tokens

/// Design tokens shared by every screen (the Native design).
enum Theme {
    static let ink = Color(light: 0x192536, dark: 0xF1F4FA)
    static let muted = Color(light: 0x58667A, dark: 0xB2BED0)
    static let surface = Color(light: 0xFFFFFF, dark: 0x272B33)
    static let canvas = Color(light: 0xF7F8FA, dark: 0x1B1E24)
    static let sidebar = Color(light: 0xEDF1F6, dark: 0x21252D)
    static let line = Color(light: 0xDBE1E9, dark: 0x393F4A)

    /// Good to clear: comes back by itself.
    static let safe = Color(light: 0x1B7754, dark: 0x68D4A6)
    /// Your own stuff: think first.
    static let yourCall = Color(light: 0xA45B10, dark: 0xFFC071)
    static let danger = Color(light: 0xCE2C31, dark: 0xFF6369)
    static let neutral = Color(light: 0xB4B4BA, dark: 0x5A5A63)
    /// The grey slice for "everything else" in bars.
    static let otherSlice = Color.secondary.opacity(0.65)
    /// The empty (free) part of a bar.
    static let freeSlice = Color(light: 0xE6E9EE, dark: 0x3A3F49)

    enum Radius {
        static let surface: CGFloat = 13
        static let control: CGFloat = 8
        static let bar: CGFloat = 5
    }

    enum Space {
        static let xs: CGFloat = 4
        static let s: CGFloat = 8
        static let m: CGFloat = 12
        static let l: CGFloat = 16
        static let xl: CGFloat = 22
        /// Padding around a whole page.
        static let page: CGFloat = 26
    }

    enum Size {
        static let sidebarWidth: CGFloat = 196
        static let toolbarHeight: CGFloat = 54
        static let minWindow = CGSize(width: 940, height: 644)
        static let launchWindow = CGSize(width: 1080, height: 720)
    }
}

// MARK: - Environment

private struct AppAccentKey: EnvironmentKey {
    static let defaultValue: Color = AccentTheme.standard.accent
}

extension EnvironmentValues {
    /// The accent colour from Settings, for custom drawing (native controls use `.tint`).
    var appAccent: Color {
        get { self[AppAccentKey.self] }
        set { self[AppAccentKey.self] = newValue }
    }
}
