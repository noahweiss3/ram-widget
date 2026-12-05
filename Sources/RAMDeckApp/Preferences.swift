#if os(macOS)
import AppKit

/// The few settings RAMDeck remembers, all in `UserDefaults.standard`.
enum Preferences {
    private static let defaults = UserDefaults.standard

    private enum Key {
        static let widgetOrigin = "widgetTopLeft"   // [x, y] of the panel's top-left corner
        static let isLocked = "positionLocked"
        static let isWidgetVisible = "widgetVisible"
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
}
#endif
