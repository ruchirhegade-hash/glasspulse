# 09: Core Gauge Style, Background Opacity, Scales & Layout Geometry Solver

**What to build:** Extend `GlassPulseCore` with `GaugeStyle` (`ring`, `bar`, `arc`, `segmented`, `numberOnly`), `backgroundOpacity`, `numberScale`, and `gaugeScale` on `AppearanceSettings` (with backward-compatible v1/v2→v3 JSON decoding), `DeckStore` setters, and a pure-Swift `CardVisualGeometry` solver that guarantees clean, bounded layout geometry and zero ghost window shadow at low opacity across every Card size and scale combination.

**Blocked by:** None (can start immediately)

**Status:** ready-for-agent

- [ ] `GaugeStyle` defines all 5 styles (`ring`, `bar`, `arc`, `segmented`, `numberOnly`) with clean `displayName`s and `Codable`/`Sendable`/`CaseIterable` conformance
- [ ] `AppearanceSettings` adds `gaugeStyle` (default `.ring`), `backgroundOpacity` (clamped `0...1`, default `1.0`), `numberScale` (clamped `0.65...1.6`, default `1.0`), and `gaugeScale` (clamped `0.65...1.6`, default `1.0`) with backward-compatible v1/v2→v3 decoding
- [ ] `DeckStore` exposes `setGaugeStyle`, `setBackgroundOpacity`, `setNumberScale`, and `setGaugeScale`, persisting atomically
- [ ] Pure `CardVisualGeometry.solve(for:appearance:)` computes bounded positive dimensions across all `(CardSize, GaugeStyle, opacity, numberScale, gaugeScale, showGraphs, showSecondaryStats)` combinations and sets `shouldShowWindowShadow = false` when `backgroundOpacity <= 0.08`
- [ ] TDD tests in `GlassPulseCoreTests` cover all new Appearance fields, v2→v3 migration, `DeckStore` setters, and exhaustive `CardVisualGeometry` bounds invariants, passing cleanly under `swift test`
