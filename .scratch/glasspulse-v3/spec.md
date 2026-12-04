Status: ready-for-agent

# GlassPulse v3 — Gauge Styles, Background Opacity, Independent Scales & Live Preview

## Problem Statement

Users want finer control over how each desktop **Card** looks on their wallpaper: the frosted-glass background box is always at full opacity (leaving a visible box even when they want floating metrics), the **Gauge** is locked to a circular **Ring** with no plain bar or alternative minimal styles, and the primary percentage number and **Gauge** size cannot be scaled independently.

## Solution

Extend **Appearance** and the **Settings Window** with:
1. **Background Opacity** (`0%–100%`), decoupling the frosted-glass backdrop, border, and macOS panel shadow from foreground content so `0%` leaves zero ghost rectangle or drop shadow while text and **Gauges** remain razor-sharp.
2. Five monochrome-first, zero-glow **Gauge Styles**: **Ring** (circular Ring Gauge), **Bar** (clean horizontal bar), **Arc** (open 240° radial arc), **Segmented** (crisp discrete hardware ticks), and **Number Only** (pure typographic readout).
3. Independent **Number Scale** (`65%–160%`) and **Gauge Scale** (`65%–160%`) sliders governed by a pure-Swift layout geometry solver in `GlassPulseCore` so extreme scale combinations never clip or overflow across any **Card** size (`156×84` to `420×280`).
4. A **live preview Card** inside the **Settings Window** over toggleable dark/light neutral wallpaper swatches so users see changes to **Gauge Style**, **Background Opacity**, **Number Scale**, **Gauge Scale**, **Color Theme**, graphs, and secondary stats immediately.

## User Stories

1. As a macOS user, I want a **Background Opacity** slider (`0%–100%`) in the **Settings Window**, so that I can dial the frosted-glass box from full glass down to completely transparent floating stats.
2. As a macOS user, I want `0%` **Background Opacity** to completely hide the backdrop blur, glass border, and macOS window drop shadow when locked, so that no faint ghost rectangle remains on my wallpaper while foreground numbers stay 100% crisp.
3. As a macOS user, I want **Arrange Mode** to still show a subtle neutral outline around `0%`-opacity **Cards**, so that I can always see, drag, and resize invisible-box **Cards** cleanly.
4. As a macOS user, I want to pick a **Gauge Style** in the **Settings Window** from **Ring**, **Bar**, **Arc**, **Segmented**, and **Number Only**, so that I can switch between circular, horizontal bar, open arc, hardware-tick, or pure-number aesthetics.
5. As a macOS user, I want every **Gauge Style** to follow [CODING_STANDARDS.md](../../CODING_STANDARDS.md): pure monochrome frosted glass by default with zero colored glow in every theme.
6. As a macOS user, I want an independent **Number Scale** slider (`65%–160%`) to make the percentage number smaller or larger without forcing the whole **Card** to resize.
7. As a macOS user, I want an independent **Gauge Scale** slider (`65%–160%`) to make the **Ring** / **Bar** / **Arc** / **Segmented** gauge smaller or larger independently of the percentage number, plus a one-click reset to `100%`.
8. As a macOS user, I want a live preview **Card** inside the **Settings Window** (with a dark/light neutral backdrop toggle), so that I can dial in **Background Opacity**, **Gauge Style**, **Number Scale**, and **Gauge Scale** with immediate visual feedback.
9. As a macOS user, I want my existing v2 `deck.json` layout to upgrade seamlessly with sensible defaults (`gaugeStyle = .ring`, `backgroundOpacity = 1.0`, `numberScale = 1.0`, `gaugeScale = 1.0`).

## Implementation Decisions

- **Pure Core Models & Geometry Solver (`GlassPulseCore`)**:
  - `GaugeStyle` enum (`ring`, `bar`, `arc`, `segmented`, `numberOnly`) conforming to `CaseIterable, Identifiable, Codable, Hashable, Sendable`.
  - Extend `AppearanceSettings` with `gaugeStyle` (default `.ring`), `backgroundOpacity` (clamped `0.0...1.0`, default `1.0`), `numberScale` (clamped `0.65...1.60`, default `1.0`), and `gaugeScale` (clamped `0.65...1.60`, default `1.0`), maintaining full v1/v2→v3 backward-compatible `Decodable` decoding.
  - Pure `CardVisualGeometry` solver computing non-overlapping dimensions (padding, cornerRadius, primary font size, secondary font size, ring/arc diameter, gauge stroke width, bar height, segmented tick count, sparkline height, surface border alpha, glass backdrop opacity, and `shouldShowWindowShadow: Bool` which is `false` when `backgroundOpacity <= 0.08`) from `(CardSize, AppearanceSettings)`.
  - Extend `DeckStore` with `setGaugeStyle(_:)`, `setBackgroundOpacity(_:)`, `setNumberScale(_:)`, and `setGaugeScale(_:)`.
- **Zero-Ghost-Box Opacity & 5 Gauge Styles (`GlassPulse`)**:
  - `VisualEffectBlurView` sets `nsView.alphaValue = opacity` and `nsView.isHidden = opacity <= 0.02`; `DesktopCardPanel` sets `hasShadow = shouldShowWindowShadow || isArrangeMode` and calls `invalidateShadow()` when shadow state changes.
  - `MetricGaugeView` renders all 5 **Gauge Styles** cleanly using `CardPalette` (zero glow) and `CardVisualGeometry` (so `numberScale` and `gaugeScale` stay cleanly bounded inside any Card size).
- **Visual Verification Contact Sheet**:
  - Render an offscreen PNG contact sheet (all 5 **Gauge Styles** × `0%` / `50%` / `100%` opacity × compact/standard/large × extreme scales) using SwiftUI `ImageRenderer` and inspect it visually before sign-off.

## Testing Decisions

Tests live at public seams in `GlassPulseCore`:
1. **`AppearanceSettings` & `DeckStore` v3 seam**:
   - Catches: `GaugeStyle` serialization, clamping of `backgroundOpacity` (`0...1`), `numberScale` (`0.65...1.6`), `gaugeScale` (`0.65...1.6`), non-finite guards, v1 & v2 → v3 `deck.json` backward-compatible decoding, and atomic JSON persistence.
2. **`CardVisualGeometry` solver seam**:
   - Catches: every combination of `(CardSize.minimum / compact / standard / large / maximum) × (all 5 GaugeStyles) × (opacity 0 / 0.5 / 1) × (numberScale 0.65 / 1.0 / 1.6) × (gaugeScale 0.65 / 1.0 / 1.6) × (showGraphs / showSecondaryStats)` produces positive, non-overflowing metrics, monotonic scaling response, and `shouldShowWindowShadow == false` when `backgroundOpacity <= 0.08`.

## Out of Scope

- Per-Card independent Gauge Styles or per-Card independent Opacity (Appearance stays unified across the Deck for clean visual consistency).
- Colored glow effects (permanently banned by `CODING_STANDARDS.md`).
