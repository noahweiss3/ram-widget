#if os(macOS)
import AppKit
import SwiftUI
import RAMCore

/// Sizes shared by the panel and the SwiftUI layout.
enum Layout {
    static let cardWidth: CGFloat = 288
    static let cornerRadius: CGFloat = 20
    /// Transparent margin around the card so its soft shadow isn't clipped by the window.
    static let shadowMargin: CGFloat = 24
    /// Fixed window size, tall enough for the ring, 8 apps, "Other" and the footer.
    /// The card is pinned to the top, so the window never has to resize as rows come and go.
    static let windowSize = NSSize(width: cardWidth + shadowMargin * 2, height: 700)
}

/// SwiftUI colors for RAMCore's color roles, switching automatically with light/dark mode.
enum Palette {
    private static let calm = dynamicColor(.calm)
    private static let caution = dynamicColor(.caution)
    private static let alert = dynamicColor(.alert)

    static func color(for role: ColorRole) -> Color {
        switch role {
        case .calm: return calm
        case .caution: return caution
        case .alert: return alert
        }
    }

    /// Built once per role; AppKit resolves the right variant whenever the appearance changes.
    private static func dynamicColor(_ role: ColorRole) -> Color {
        let nsColor = NSColor(name: nil) { appearance in
            let isDark = appearance.bestMatch(from: [.darkAqua, .aqua]) == .darkAqua
            let rgb = isDark ? role.dark : role.light
            return NSColor(srgbRed: rgb.red, green: rgb.green, blue: rgb.blue, alpha: 1)
        }
        return Color(nsColor: nsColor)
    }
}

extension Font {
    /// SF Rounded at a fixed point size. Spelled out on every Text so the rounded design
    /// holds even where an explicit size would otherwise override `.fontDesign(.rounded)`.
    static func rounded(_ size: CGFloat, _ weight: Font.Weight = .regular) -> Font {
        .system(size: size, weight: weight, design: .rounded)
    }
}

/// App icons from NSWorkspace, cached per bundle path so each is loaded only once.
@MainActor
final class AppIconCache {
    static let shared = AppIconCache()
    private var icons: [String: NSImage] = [:]

    func icon(forBundleAt path: String) -> NSImage {
        if let cached = icons[path] { return cached }
        let icon = NSWorkspace.shared.icon(forFile: path)
        icons[path] = icon
        return icon
    }
}
#endif
