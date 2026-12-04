# 06: Monochrome Zero-Glow Responsive Cards & Drag-Resize Panels

**What to build:** Strip all colored glows and default neon gradients from desktop **Cards**, make every **Card** render in crisp pure monochrome frosted glass by default (with optional flat glow-free tint when chosen), hide/collapse sparkline graphs and secondary smaller stats cleanly when toggled off, and add smooth bottom-right corner drag-resizing in **Arrange Mode** with live `(x, y) · W×H` readout.

**Blocked by:** 05: Core Appearance, Per-Card Sizing & LaunchAgent Supervisor

**Status:** ready-for-agent

- [ ] Zero colored glow shadows (`.shadow(color: ...)`) or rainbow gradients exist on rings, sparklines, or Card borders in any theme
- [ ] Default `.monochrome` **Color Theme** renders pure neutral white/graphite frosted glass across all 4 **Cards**; opt-in themes apply clean flat matte tint with zero glow
- [ ] Toggling `showGraphs == false` completely removes the sparkline and collapses vertical space cleanly; toggling `showSecondaryStats == false` removes the smaller detail lines and badges cleanly
- [ ] `GlassCardView` scales responsively across the full `CardSize.minSize...maxSize` range (from ultra-compact to large) with zero text clipping or overlap
- [ ] In **Arrange Mode**, each **Card** panel exposes a subtle bottom-right monochrome drag-resize handle that smoothly resizes the `DesktopCardPanel` within `minSize...maxSize` and reports live resize/end callbacks (`onFrameResized`, `onFrameResizeEnded`), while showing live `(x, y)` and `W×H` dimensions
- [ ] `swift build` and `swift test` pass cleanly with zero warnings
