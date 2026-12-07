import Foundation

/// A pure sRGB color value with channels clamped to `0...1`.
public struct RGBColor: Codable, Hashable, Sendable {
    public var red: Double
    public var green: Double
    public var blue: Double

    public init(red: Double, green: Double, blue: Double) {
        self.red = Self.clampChannel(red)
        self.green = Self.clampChannel(green)
        self.blue = Self.clampChannel(blue)
    }

    /// Parses a 6-digit hexadecimal color string in `#RRGGBB` or `RRGGBB` format.
    public init?(hex: String) {
        let trimmed = hex.trimmingCharacters(in: .whitespacesAndNewlines)
        let raw = trimmed.hasPrefix("#") ? String(trimmed.dropFirst()) : trimmed
        guard raw.count == 6,
              raw.unicodeScalars.allSatisfy(Self.isASCIIHexDigit),
              let value = UInt32(raw, radix: 16)
        else {
            return nil
        }

        let r = Double((value >> 16) & 0xFF) / 255.0
        let g = Double((value >> 8) & 0xFF) / 255.0
        let b = Double(value & 0xFF) / 255.0
        self.init(red: r, green: g, blue: b)
    }

    public init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        let red = try container.decode(Double.self, forKey: .red)
        let green = try container.decode(Double.self, forKey: .green)
        let blue = try container.decode(Double.self, forKey: .blue)
        self.init(red: red, green: green, blue: blue)
    }

    /// Returns this color formatted as an uppercase `#RRGGBB` string.
    public var hexString: String {
        let r = Int((Self.clampChannel(red) * 255.0).rounded())
        let g = Int((Self.clampChannel(green) * 255.0).rounded())
        let b = Int((Self.clampChannel(blue) * 255.0).rounded())
        return String(format: "#%02X%02X%02X", r, g, b)
    }

    private enum CodingKeys: String, CodingKey {
        case red
        case green
        case blue
    }

    private static func clampChannel(_ value: Double) -> Double {
        guard !value.isNaN else { return 0 }
        let clamped = min(1, max(0, value))
        return clamped == 0 ? 0 : clamped
    }

    private static func isASCIIHexDigit(_ scalar: UnicodeScalar) -> Bool {
        switch scalar.value {
        case 0x30...0x39, 0x41...0x46, 0x61...0x66:
            return true
        default:
            return false
        }
    }
}

/// The flat, glow-free monochrome or user-chosen tint applied to Cards.
public enum CardColorTheme: Codable, Hashable, Sendable {
    /// Pure neutral frosted glass with zero color and zero glow (default).
    case monochrome
    /// Subtle cool slate-gray tint.
    case graphite
    /// Crisp ice neutral-blue tint.
    case frost
    /// Muted matte sage green tint.
    case sage
    /// Warm muted sandstone tint.
    case sand
    /// Clean flat blue tint.
    case cobalt
    /// User-chosen custom `#RRGGBB` flat tint; falls back to monochrome when invalid.
    case custom(hex: String)

    /// The six built-in Color Theme presets in presentation order.
    public static var presets: [CardColorTheme] {
        [.monochrome, .graphite, .frost, .sage, .sand, .cobalt]
    }

    /// Human-readable label for Settings Window and Menu Bar controls.
    public var displayName: String {
        switch self {
        case .monochrome:
            return "Monochrome"
        case .graphite:
            return "Graphite"
        case .frost:
            return "Frost"
        case .sage:
            return "Sage"
        case .sand:
            return "Sand"
        case .cobalt:
            return "Cobalt"
        case .custom:
            return "Custom"
        }
    }

    /// True when the Card should render in pure neutral monochrome frosted glass without color tinting.
    public var isMonochrome: Bool {
        rgbColor == nil
    }

    /// The flat sRGB tint color for this Color Theme, or `nil` for `.monochrome`
    /// (and for invalid custom hex values, which fall back to monochrome).
    public var rgbColor: RGBColor? {
        switch self {
        case .monochrome:
            return nil
        case .graphite:
            return RGBColor(hex: "#8E95A0")
        case .frost:
            return RGBColor(hex: "#A8C5DA")
        case .sage:
            return RGBColor(hex: "#8CA894")
        case .sand:
            return RGBColor(hex: "#C6B196")
        case .cobalt:
            return RGBColor(hex: "#5A82C1")
        case .custom(let hex):
            return RGBColor(hex: hex)
        }
    }

    /// Returns a canonicalized Color Theme where valid custom hex strings are formatted as
    /// uppercase `#RRGGBB` and invalid custom hex strings fall back to `.monochrome`.
    public func normalized() -> CardColorTheme {
        switch self {
        case .custom(let hex):
            guard let rgb = RGBColor(hex: hex) else {
                return .monochrome
            }
            return .custom(hex: rgb.hexString)
        default:
            return self
        }
    }

    public init(from decoder: Decoder) throws {
        let container = try decoder.singleValueContainer()
        let raw = try container.decode(String.self)
        let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)

        switch trimmed.lowercased() {
        case "monochrome":
            self = .monochrome
        case "graphite":
            self = .graphite
        case "frost":
            self = .frost
        case "sage":
            self = .sage
        case "sand":
            self = .sand
        case "cobalt":
            self = .cobalt
        default:
            let hexCandidate: String
            if trimmed.lowercased().hasPrefix("custom:") {
                hexCandidate = String(trimmed.dropFirst("custom:".count))
            } else {
                hexCandidate = trimmed
            }
            if let rgb = RGBColor(hex: hexCandidate) {
                self = .custom(hex: rgb.hexString)
            } else {
                self = .monochrome
            }
        }
    }

    public func encode(to encoder: Encoder) throws {
        var container = encoder.singleValueContainer()
        switch self {
        case .monochrome:
            try container.encode("monochrome")
        case .graphite:
            try container.encode("graphite")
        case .frost:
            try container.encode("frost")
        case .sage:
            try container.encode("sage")
        case .sand:
            try container.encode("sand")
        case .cobalt:
            try container.encode("cobalt")
        case .custom(let hex):
            if let rgb = RGBColor(hex: hex) {
                try container.encode(rgb.hexString)
            } else {
                try container.encode("monochrome")
            }
        }
    }
}

/// The selectable visual form of a Card's Gauge.
public enum GaugeStyle: String, CaseIterable, Identifiable, Codable, Hashable, Sendable {
    /// Circular Ring Gauge with centered percentage readout (default).
    case ring
    /// Clean horizontal bar Gauge.
    case bar
    /// Open 240-degree radial arc Gauge.
    case arc
    /// Discrete hardware-style segmented ticks.
    case segmented
    /// Pure typographic percentage readout with no meter shape.
    case numberOnly

    public var id: String { rawValue }

    /// Human-readable label for Settings Window controls.
    public var displayName: String {
        switch self {
        case .ring:
            return "Ring"
        case .bar:
            return "Bar"
        case .arc:
            return "Arc"
        case .segmented:
            return "Segmented"
        case .numberOnly:
            return "Number Only"
        }
    }
}

/// The selectable display mode for the Monitor tab in the GlassPulse application window.
public enum MonitorDisplayMode: String, CaseIterable, Identifiable, Codable, Hashable, Sendable {
    /// Full Monitor dashboard with Gauges, 60-sample charts, breakdowns, and the 30-row Process List (default).
    case full
    /// Compact Side Mode displaying only live percentages and the single #1 highest-using process.
    case side

    public var id: String { rawValue }

    /// Human-readable label for Monitor chrome and Settings controls.
    public var displayName: String {
        switch self {
        case .full:
            return "Full"
        case .side:
            return "Side"
        }
    }
}

/// The Deck visual configuration controlling Color Theme (defaulting to pure monochrome
/// with zero glow), Gauge Style, Background Opacity, Number Scale, Gauge Scale, sparkline
/// graph visibility, secondary detail stat visibility, Monitor display mode, and App Window Opacity.
public struct AppearanceSettings: Codable, Hashable, Sendable {
    public static let backgroundOpacityRange: ClosedRange<Double> = 0.0...1.0
    public static let scaleRange: ClosedRange<Double> = 0.65...1.60
    /// Opacity at or below this threshold fully hides the frosted-glass backdrop.
    public static let backdropHideThreshold: Double = 0.02

    public var colorTheme: CardColorTheme
    public var showGraphs: Bool
    public var showSecondaryStats: Bool
    public var gaugeStyle: GaugeStyle
    public var backgroundOpacity: Double
    public var numberScale: Double
    public var gaugeScale: Double
    public var monitorMode: MonitorDisplayMode
    public var windowOpacity: Double

    public static let `default` = AppearanceSettings()

    /// Clamps opacity values to `0.0...1.0`, falling back to `1.0` for non-finite values.
    public static func clampOpacity(_ value: Double) -> Double {
        guard value.isFinite else { return 1.0 }
        let clamped = min(backgroundOpacityRange.upperBound, max(backgroundOpacityRange.lowerBound, value))
        return clamped == 0 ? 0 : clamped
    }

    /// Clamps Number Scale or Gauge Scale to `0.65...1.60`, falling back to `1.0` for non-finite values.
    public static func clampScale(_ value: Double) -> Double {
        guard value.isFinite else { return 1.0 }
        return min(scaleRange.upperBound, max(scaleRange.lowerBound, value))
    }

    /// Returns a canonicalized copy with normalized Color Theme and clamped
    /// Background Opacity, Number Scale, Gauge Scale, and App Window Opacity.
    public func normalized() -> AppearanceSettings {
        AppearanceSettings(
            colorTheme: colorTheme,
            showGraphs: showGraphs,
            showSecondaryStats: showSecondaryStats,
            gaugeStyle: gaugeStyle,
            backgroundOpacity: backgroundOpacity,
            numberScale: numberScale,
            gaugeScale: gaugeScale,
            monitorMode: monitorMode,
            windowOpacity: windowOpacity
        )
    }

    public init(
        colorTheme: CardColorTheme = .monochrome,
        showGraphs: Bool = true,
        showSecondaryStats: Bool = true,
        gaugeStyle: GaugeStyle = .ring,
        backgroundOpacity: Double = 1.0,
        numberScale: Double = 1.0,
        gaugeScale: Double = 1.0,
        monitorMode: MonitorDisplayMode = .full,
        windowOpacity: Double = 1.0
    ) {
        self.colorTheme = colorTheme.normalized()
        self.showGraphs = showGraphs
        self.showSecondaryStats = showSecondaryStats
        self.gaugeStyle = gaugeStyle
        self.backgroundOpacity = Self.clampOpacity(backgroundOpacity)
        self.numberScale = Self.clampScale(numberScale)
        self.gaugeScale = Self.clampScale(gaugeScale)
        self.monitorMode = monitorMode
        self.windowOpacity = Self.clampOpacity(windowOpacity)
    }

    public init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        let decodedTheme = try container.decodeIfPresent(CardColorTheme.self, forKey: .colorTheme) ?? .monochrome
        let showGraphs = try container.decodeIfPresent(Bool.self, forKey: .showGraphs) ?? true
        let showSecondaryStats = try container.decodeIfPresent(Bool.self, forKey: .showSecondaryStats) ?? true
        let rawGaugeStyle = try container.decodeIfPresent(String.self, forKey: .gaugeStyle)
        let gaugeStyle = rawGaugeStyle.flatMap(GaugeStyle.init(rawValue:)) ?? .ring
        let backgroundOpacity = try container.decodeIfPresent(Double.self, forKey: .backgroundOpacity) ?? 1.0
        let numberScale = try container.decodeIfPresent(Double.self, forKey: .numberScale) ?? 1.0
        let gaugeScale = try container.decodeIfPresent(Double.self, forKey: .gaugeScale) ?? 1.0
        let rawMonitorMode = try container.decodeIfPresent(String.self, forKey: .monitorMode)
        let monitorMode = rawMonitorMode.flatMap(MonitorDisplayMode.init(rawValue:)) ?? .full
        let windowOpacity = try container.decodeIfPresent(Double.self, forKey: .windowOpacity) ?? 1.0

        self.init(
            colorTheme: decodedTheme,
            showGraphs: showGraphs,
            showSecondaryStats: showSecondaryStats,
            gaugeStyle: gaugeStyle,
            backgroundOpacity: backgroundOpacity,
            numberScale: numberScale,
            gaugeScale: gaugeScale,
            monitorMode: monitorMode,
            windowOpacity: windowOpacity
        )
    }

    private enum CodingKeys: String, CodingKey {
        case colorTheme
        case showGraphs
        case showSecondaryStats
        case gaugeStyle
        case backgroundOpacity
        case numberScale
        case gaugeScale
        case monitorMode
        case windowOpacity
    }
}
