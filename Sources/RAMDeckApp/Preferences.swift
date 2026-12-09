#if os(macOS)
import AppKit

enum WidgetChartStyle: String, CaseIterable {
    case ring
    case stacked
    case ranked
}

struct WidgetAppearance: Equatable {
    static let appCountRange = 1...10

    var chartStyle: WidgetChartStyle
    var appCount: Int {
        didSet { appCount = Self.clampedAppCount(appCount) }
    }
    var showsFooterStats: Bool

    init(chartStyle: WidgetChartStyle = .ring, appCount: Int = 8, showsFooterStats: Bool = true) {
        self.chartStyle = chartStyle
        self.appCount = Self.clampedAppCount(appCount)
        self.showsFooterStats = showsFooterStats
    }

    private static func clampedAppCount(_ count: Int) -> Int {
        min(appCountRange.upperBound, max(appCountRange.lowerBound, count))
    }
}

/// The settings RAMDeck remembers across launches.
enum Preferences {
    private static let defaults = UserDefaults.standard

    private enum Key {
        static let widgetOrigin = "widgetTopLeft"   // [x, y] of the panel's top-left corner
        static let isLocked = "positionLocked"
        static let isWidgetVisible = "widgetVisible"
        static let chartStyle = "widgetChartStyle"
        static let appCount = "widgetAppCount"
        static let showsFooterStats = "widgetShowsFooterStats"
    }

    /// Top-left corner of the panel in screen coordinates, or `nil` before the first move.
    static var widgetTopLeft: NSPoint? {
        get {
            guard let pair = defaults.array(forKey: Key.widgetOrigin) as? [Double], pair.count == 2 else {
                return nil
            }
            return NSPoint(x: pair[0], y: pair[1])
        }
        set {
            if let point = newValue {
                defaults.set([Double(point.x), Double(point.y)], forKey: Key.widgetOrigin)
            } else {
                defaults.removeObject(forKey: Key.widgetOrigin)
            }
        }
    }

    /// When locked, holding Option does nothing and the widget can't be dragged.
    static var isPositionLocked: Bool {
        get { defaults.bool(forKey: Key.isLocked) }
        set { defaults.set(newValue, forKey: Key.isLocked) }
    }

    /// Defaults to `true` so the widget appears on first launch.
    static var isWidgetVisible: Bool {
        get { defaults.object(forKey: Key.isWidgetVisible) as? Bool ?? true }
        set { defaults.set(newValue, forKey: Key.isWidgetVisible) }
    }

    static func loadAppearance(from defaults: UserDefaults) -> WidgetAppearance {
        let fallback = WidgetAppearance()
        return WidgetAppearance(
            chartStyle: defaults.string(forKey: Key.chartStyle).flatMap(WidgetChartStyle.init(rawValue:))
                ?? fallback.chartStyle,
            appCount: defaults.object(forKey: Key.appCount) as? Int ?? fallback.appCount,
            showsFooterStats: defaults.object(forKey: Key.showsFooterStats) as? Bool ?? fallback.showsFooterStats
        )
    }

    static func saveAppearance(_ appearance: WidgetAppearance, to defaults: UserDefaults) {
        defaults.set(appearance.chartStyle.rawValue, forKey: Key.chartStyle)
        defaults.set(appearance.appCount, forKey: Key.appCount)
        defaults.set(appearance.showsFooterStats, forKey: Key.showsFooterStats)
    }
}
#endif
