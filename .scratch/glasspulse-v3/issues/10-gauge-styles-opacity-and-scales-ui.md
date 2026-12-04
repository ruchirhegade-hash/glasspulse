# 10: Five Monochrome Gauge Styles, Decoupled Background Opacity & Independent Scaling UI

**What to build:** Build `MetricGaugeView` implementing all 5 zero-glow **Gauge Styles** (**Ring**, **Bar**, **Arc**, **Segmented**, **Number Only**) driven by `CardVisualGeometry` and `CardPalette`, decouple **Background Opacity** from foreground content in `VisualEffectBlurView`, `GlassCardView`, and `DesktopCardPanel` (eliminating blur, border, and panel shadow cleanly at `0%` opacity when locked while keeping a subtle outline in Arrange Mode), and wire independent **Number Scale** and **Gauge Scale** rendering.

**Blocked by:** 09: Core Gauge Style, Background Opacity, Scales & Layout Geometry Solver

**Status:** ready-for-agent

- [ ] `MetricGaugeView` renders all 5 **Gauge Styles** (`ring`, `bar`, `arc`, `segmented`, `numberOnly`) in pure monochrome by default or flat matte tint for opt-in themes with zero colored glow (`0` matches for `shadow(color`)
- [ ] `numberScale` visibly scales the percentage number and `gaugeScale` visibly scales the gauge graphic independently, bounded by `CardVisualGeometry` so no text truncates or overlaps across `CardSize.minimum...maximum`
- [ ] `VisualEffectBlurView` supports `opacity: Double` (hiding the vibrancy view cleanly when `opacity <= 0.02`), and `GlassCardView` scales background border & inner sheen with `backgroundOpacity` while keeping foreground text & gauges 100% crisp
- [ ] `DesktopCardPanel` updates `hasShadow` cleanly based on `shouldShowWindowShadow || isArrangeMode` (calling `invalidateShadow()`) so `0%`-opacity locked Cards leave zero ghost box or drop shadow on the wallpaper
- [ ] `swift build` and `swift test` pass cleanly with zero warnings
