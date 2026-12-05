/// macOS memory pressure, as `kern.memorystatus_vm_pressure_level` reports it.
public enum PressureLevel: Int, Equatable, Sendable, CaseIterable {
    case normal
    case warning
    case critical

    /// Maps the raw sysctl value. The kernel uses the dispatch memory-pressure flags:
    /// `1` = normal, `2` = warning, `4` = critical. The value is read as a bit mask
    /// (most severe bit wins) so unexpected combinations degrade safely, and anything
    /// unknown (`0`, negatives) is treated as normal rather than alarming the user.
    public init(sysctlValue: Int32) {
        if sysctlValue <= 0 {
            self = .normal
        } else if sysctlValue & 4 != 0 {
            self = .critical
        } else if sysctlValue & 2 != 0 {
            self = .warning
        } else {
            self = .normal
        }
    }

    /// Semantic color for the ring gauge.
    public var colorRole: ColorRole {
        switch self {
        case .normal: return .calm
        case .warning: return .caution
        case .critical: return .alert
        }
    }

    /// Short label for VoiceOver.
    public var accessibilityLabel: String {
        switch self {
        case .normal: return "Memory pressure normal"
        case .warning: return "Memory pressure elevated"
        case .critical: return "Memory pressure high"
        }
    }
}

/// A plain sRGB color, so palette rules can be unit-tested without AppKit.
public struct RGB: Equatable, Sendable {
    public var red: Double
    public var green: Double
    public var blue: Double

    public init(_ red: Double, _ green: Double, _ blue: Double) {
        self.red = red
        self.green = green
        self.blue = blue
    }

    /// HSB saturation in `0...1`. Neon colors sit near 1.
    public var saturation: Double {
        let high = max(red, green, blue), low = min(red, green, blue)
        return high == 0 ? 0 : (high - low) / high
    }
}

/// The three tints the widget uses. Soft, slightly desaturated tones that sit
/// quietly on a frosted background, with a lighter variant for dark mode.
public enum ColorRole: Equatable, Sendable, CaseIterable {
    case calm     // sage green
    case caution  // warm amber
    case alert    // muted coral red

    public var light: RGB {
        switch self {
        case .calm: return RGB(0.33, 0.68, 0.49)
        case .caution: return RGB(0.88, 0.63, 0.27)
        case .alert: return RGB(0.85, 0.39, 0.36)
        }
    }

    public var dark: RGB {
        switch self {
        case .calm: return RGB(0.45, 0.79, 0.59)
        case .caution: return RGB(0.95, 0.74, 0.40)
        case .alert: return RGB(0.94, 0.50, 0.46)
        }
    }
}
