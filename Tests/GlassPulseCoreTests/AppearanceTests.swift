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
}
