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
    static let cardPadding: CGFloat = 20
    static let headerHeight: CGFloat = 26
    static let headerSpacing: CGFloat = 7
    static let summarySpacing: CGFloat = 8
    static let disclosureHeight: CGFloat = 26
    static let breakdownSpacing: CGFloat = 4
    static let footerHeight: CGFloat = 40
    static let windowWidth = cardWidth + shadowMargin * 2

    static func summaryHeight(appearance: WidgetAppearance) -> CGFloat {
        switch appearance.chartStyle {
        case .ring: return 174
        case .stacked: return 138
        case .ranked: return 68
        }
    }

    static func rowHeight(appearance: WidgetAppearance) -> CGFloat {
        switch appearance.chartStyle {
        case .ring: return 29
        case .stacked: return 23
        case .ranked: return 26
        }
    }

    static func disclosureTop(appearance: WidgetAppearance) -> CGFloat {
        shadowMargin + cardPadding + headerHeight + headerSpacing
            + summaryHeight(appearance: appearance) + summarySpacing
    }

    static func windowSize(appearance: WidgetAppearance, isBreakdownExpanded: Bool) -> NSSize {
        var height = disclosureTop(appearance: appearance) + disclosureHeight + cardPadding + shadowMargin
        if isBreakdownExpanded {
            // Reserve one row for Other so the window stays steady as processes come and go.
            height += breakdownSpacing + CGFloat(appearance.appCount + 1) * rowHeight(appearance: appearance)
        }
        if appearance.showsFooterStats { height += footerHeight }
        return NSSize(width: windowWidth, height: height)
    }
}

/// SwiftUI colors for RAMCore's color roles, switching automatically with light/dark mode.
enum Palette {
    private static let calm = dynamicColor(.calm)
    private static let caution = dynamicColor(.caution)
    private static let alert = dynamicColor(.alert)
    private static let appSegmentColors: [Color] = [
        chartColor(0x378f6c, 0x75e4b3),
        chartColor(0x237963, 0x4bb795),
        chartColor(0x548e79, 0x9ddfc5),
        chartColor(0x32938a, 0x6ecdae),
        chartColor(0x347e57, 0x4fa98b),
        chartColor(0x4c9a77, 0x93edce),
        chartColor(0x2b8476, 0x57bf9e),
        chartColor(0x5c8570, 0xa2d1ba),
        chartColor(0x528346, 0x83c68e),
        chartColor(0x387e87, 0x82d4d6)
    ]
    static let otherSegment = chartColor(0x9d682e, 0xd1b37d)
    static let systemSegment = chartColor(0x637b9b, 0x8296ab)
    static let availableSegment = chartColor(0xc1cbcc, 0x3b565e)

    static func appSegment(at index: Int) -> Color {
        appSegmentColors[index % appSegmentColors.count]
    }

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

    private static func chartColor(_ light: UInt32, _ dark: UInt32) -> Color {
        Color(nsColor: NSColor(name: nil) { appearance in
            let hex = appearance.bestMatch(from: [.darkAqua, .aqua]) == .darkAqua ? dark : light
            return NSColor(srgbRed: Double((hex >> 16) & 0xff) / 255,
                           green: Double((hex >> 8) & 0xff) / 255,
                           blue: Double(hex & 0xff) / 255, alpha: 1)
        })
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
