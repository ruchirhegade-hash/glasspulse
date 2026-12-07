import Foundation
import Testing
@testable import GlassPulseCore

@Suite("Appearance")
struct AppearanceTests {
    @Test("RGBColor clamps channels to 0...1, parses #RRGGBB and RRGGBB hex, and formats uppercase hexString")
    func rgbColorParsingClampingAndFormatting() throws {
        let clamped = RGBColor(red: -0.5, green: 1.8, blue: .nan)
        #expect(clamped.red == 0)
        #expect(clamped.green == 1)
        #expect(clamped.blue == 0)
        #expect(clamped.hexString == "#00FF00")

        let withHash = try #require(RGBColor(hex: "#3b82f6"))
        #expect(withHash.hexString == "#3B82F6")

        let withoutHash = try #require(RGBColor(hex: "  5a82c1 \n"))
        #expect(withoutHash.hexString == "#5A82C1")
        #expect(abs(withoutHash.red - (0x5A / 255.0)) < 0.0001)
        #expect(abs(withoutHash.green - (0x82 / 255.0)) < 0.0001)
        #expect(abs(withoutHash.blue - (0xC1 / 255.0)) < 0.0001)

        // Invalid hex strings are rejected
        #expect(RGBColor(hex: "") == nil)
        #expect(RGBColor(hex: "#FFF") == nil)
        #expect(RGBColor(hex: "#GGGGGG") == nil)
        #expect(RGBColor(hex: "+12345") == nil)
        #expect(RGBColor(hex: "#1234567") == nil)

        // Decoding out-of-range JSON values clamps channels
        let outOfRangeJSON = Data(#"{"red": 2.5, "green": -1.0, "blue": 0.5}"#.utf8)
        let decoded = try JSONDecoder().decode(RGBColor.self, from: outOfRangeJSON)
        #expect(decoded == RGBColor(red: 1, green: 0, blue: 0.5))
    }

    @Test("CardColorTheme defaults to pure monochrome with nil RGB tint and exposes six flat presets")
    func colorThemePresetsAndMonochromeDefault() throws {
        #expect(CardColorTheme.presets == [.monochrome, .graphite, .frost, .sage, .sand, .cobalt])
        #expect(CardColorTheme.monochrome.isMonochrome == true)
        #expect(CardColorTheme.monochrome.rgbColor == nil)
        #expect(CardColorTheme.monochrome.displayName == "Monochrome")

        for preset in CardColorTheme.presets where preset != .monochrome {
            #expect(preset.isMonochrome == false)
            #expect(preset.rgbColor != nil)
            #expect(!preset.displayName.isEmpty)
        }

        // Custom theme validates and normalizes hex
        let rawCustom = CardColorTheme.custom(hex: "3b82f6")
        #expect(rawCustom.isMonochrome == false)
        #expect(rawCustom.rgbColor?.hexString == "#3B82F6")
        #expect(rawCustom.normalized() == .custom(hex: "#3B82F6"))
        #expect(rawCustom.displayName == "Custom")

        // Invalid custom hex falls back to monochrome (nil RGB)
        let invalidCustom = CardColorTheme.custom(hex: "not-a-color")
        #expect(invalidCustom.isMonochrome == true)
        #expect(invalidCustom.rgbColor == nil)
        #expect(invalidCustom.normalized() == .monochrome)
    }

    @Test("CardColorTheme and AppearanceSettings round-trip through JSON and default missing fields cleanly")
    func appearanceJSONSerializationAndDefaults() throws {
        let defaults = AppearanceSettings.default
        #expect(defaults.colorTheme == .monochrome)
        #expect(defaults.showGraphs == true)
        #expect(defaults.showSecondaryStats == true)

        // Round-trip all built-in presets plus custom hex
        let themesToTest: [CardColorTheme] = CardColorTheme.presets + [.custom(hex: "#4C7A67")]
        for theme in themesToTest {
            let settings = AppearanceSettings(
                colorTheme: theme,
                showGraphs: false,
                showSecondaryStats: false
            )
            let data = try JSONEncoder().encode(settings)
            let decoded = try JSONDecoder().decode(AppearanceSettings.self, from: data)
            #expect(decoded == settings)
        }

        // Invalid or unknown theme strings in JSON fall back gracefully to .monochrome
        let unknownThemeJSON = Data(#"{"colorTheme": "neon-rainbow-future", "showGraphs": false}"#.utf8)
        let decodedUnknown = try JSONDecoder().decode(AppearanceSettings.self, from: unknownThemeJSON)
        #expect(decodedUnknown.colorTheme == .monochrome)
        #expect(decodedUnknown.showGraphs == false)
        #expect(decodedUnknown.showSecondaryStats == true)

        // Empty object defaults all fields
        let emptyJSON = Data("{}".utf8)
        let decodedEmpty = try JSONDecoder().decode(AppearanceSettings.self, from: emptyJSON)
        #expect(decodedEmpty == .default)

        // Custom lowercase hex without hash decodes normalized
        let customHexJSON = Data(#"{"colorTheme": "custom:5a82c1"}"#.utf8)
        let decodedCustom = try JSONDecoder().decode(AppearanceSettings.self, from: customHexJSON)
        #expect(decodedCustom.colorTheme == .custom(hex: "#5A82C1"))
    }

    @Test("GaugeStyle exposes all five styles with GLOSSARY display names and round-trips through JSON")
    func gaugeStyleCasesDisplayNamesAndCodable() throws {
        #expect(GaugeStyle.allCases == [.ring, .bar, .arc, .segmented, .numberOnly])
        #expect(GaugeStyle.ring.displayName == "Ring")
        #expect(GaugeStyle.bar.displayName == "Bar")
        #expect(GaugeStyle.arc.displayName == "Arc")
        #expect(GaugeStyle.segmented.displayName == "Segmented")
        #expect(GaugeStyle.numberOnly.displayName == "Number Only")
        #expect(Set(GaugeStyle.allCases.map(\.id)).count == 5)

        for style in GaugeStyle.allCases {
            #expect(style.id == style.rawValue)
            let data = try JSONEncoder().encode(style)
            let decoded = try JSONDecoder().decode(GaugeStyle.self, from: data)
            #expect(decoded == style)
        }
    }

    @Test("AppearanceSettings v3 clamps Background Opacity, Number Scale, and Gauge Scale including non-finite inputs")
    func appearanceV3ClampingAndNonFiniteGuards() {
        #expect(AppearanceSettings.backgroundOpacityRange == 0.0...1.0)
        #expect(AppearanceSettings.scaleRange == 0.65...1.60)

        let defaults = AppearanceSettings.default
        #expect(defaults.gaugeStyle == .ring)
        #expect(defaults.backgroundOpacity == 1.0)
        #expect(defaults.numberScale == 1.0)
        #expect(defaults.gaugeScale == 1.0)

        // Opacity clamping & non-finite guards
        #expect(AppearanceSettings.clampOpacity(-0.25) == 0.0)
        #expect(AppearanceSettings.clampOpacity(-0.0).sign == .plus)
        #expect(AppearanceSettings.clampOpacity(0.0) == 0.0)
        #expect(AppearanceSettings.clampOpacity(0.42) == 0.42)
        #expect(AppearanceSettings.clampOpacity(1.5) == 1.0)
        #expect(AppearanceSettings.clampOpacity(.nan) == 1.0)
        #expect(AppearanceSettings.clampOpacity(.infinity) == 1.0)
        #expect(AppearanceSettings.clampOpacity(-.infinity) == 1.0)

        // Scale clamping & non-finite guards
        #expect(AppearanceSettings.clampScale(0.1) == 0.65)
        #expect(AppearanceSettings.clampScale(0.65) == 0.65)
        #expect(AppearanceSettings.clampScale(1.25) == 1.25)
        #expect(AppearanceSettings.clampScale(2.5) == 1.60)
        #expect(AppearanceSettings.clampScale(.nan) == 1.0)
        #expect(AppearanceSettings.clampScale(.infinity) == 1.0)
        #expect(AppearanceSettings.clampScale(-.infinity) == 1.0)

        // Initializer clamps automatically
        let clamped = AppearanceSettings(
            colorTheme: .frost,
            showGraphs: false,
            showSecondaryStats: true,
            gaugeStyle: .segmented,
            backgroundOpacity: -0.4,
            numberScale: 3.0,
            gaugeScale: .nan
        )
        #expect(clamped.backgroundOpacity == 0.0)
        #expect(clamped.numberScale == 1.60)
        #expect(clamped.gaugeScale == 1.0)
        #expect(clamped.gaugeStyle == .segmented)

        // Backdrop hide threshold and normalized() helper canonicalize mutated fields
        #expect(AppearanceSettings.backdropHideThreshold == 0.02)
        var mutated = AppearanceSettings.default
        mutated.colorTheme = .custom(hex: "3b82f6")
        mutated.backgroundOpacity = 2.5
        mutated.numberScale = 0.1
        mutated.gaugeScale = .infinity
        let normalized = mutated.normalized()
        #expect(normalized.colorTheme == .custom(hex: "#3B82F6"))
        #expect(normalized.backgroundOpacity == 1.0)
        #expect(normalized.numberScale == 0.65)
        #expect(normalized.gaugeScale == 1.0)
    }

    @Test("AppearanceSettings v3 round-trips through JSON and migrates v2 payloads and invalid values cleanly")
    func appearanceV3JSONRoundTripAndV2Migration() throws {
        // Round-trip all GaugeStyles with custom opacity and independent scales
        for style in GaugeStyle.allCases {
            let settings = AppearanceSettings(
                colorTheme: .sage,
                showGraphs: false,
                showSecondaryStats: true,
                gaugeStyle: style,
                backgroundOpacity: 0.35,
                numberScale: 1.35,
                gaugeScale: 0.80
            )
            let data = try JSONEncoder().encode(settings)
            let decoded = try JSONDecoder().decode(AppearanceSettings.self, from: data)
            #expect(decoded == settings)
        }

        // Legacy v2 Appearance JSON (lacking gaugeStyle, backgroundOpacity, numberScale, gaugeScale)
        let v2JSON = Data(#"{"colorTheme": "cobalt", "showGraphs": false, "showSecondaryStats": true}"#.utf8)
        let migrated = try JSONDecoder().decode(AppearanceSettings.self, from: v2JSON)
        #expect(migrated.colorTheme == .cobalt)
        #expect(migrated.showGraphs == false)
        #expect(migrated.showSecondaryStats == true)
        #expect(migrated.gaugeStyle == .ring)
        #expect(migrated.backgroundOpacity == 1.0)
        #expect(migrated.numberScale == 1.0)
        #expect(migrated.gaugeScale == 1.0)

        // Out-of-range numeric values & unknown gaugeStyle in JSON clamp/fallback safely
        let outOfRangeJSON = Data(
            #"{"gaugeStyle": "future-dial", "backgroundOpacity": -0.5, "numberScale": 0.1, "gaugeScale": 9.9}"#.utf8
        )
        let decodedOutOfRange = try JSONDecoder().decode(AppearanceSettings.self, from: outOfRangeJSON)
        #expect(decodedOutOfRange.gaugeStyle == .ring)
        #expect(decodedOutOfRange.backgroundOpacity == 0.0)
        #expect(decodedOutOfRange.numberScale == 0.65)
        #expect(decodedOutOfRange.gaugeScale == 1.60)
    }
}
