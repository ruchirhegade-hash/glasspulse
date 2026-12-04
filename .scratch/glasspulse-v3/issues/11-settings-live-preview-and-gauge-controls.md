# 11: Settings Window Live Preview, Gauge Style Picker, Opacity & Scale Sliders

**What to build:** Upgrade the **Settings Window** (`SettingsView.swift`) with a live interactive preview **Card** (over toggleable dark/light neutral wallpaper backdrops) and clean controls for **Gauge Style** (5 visual style chips), **Background Opacity** (`0%–100%` slider + quick snap chips), **Number Scale** (`65%–160%`), and **Gauge Scale** (`65%–160%`) with one-click scale reset.

**Blocked by:** 09: Core Gauge Style, Background Opacity, Scales & Layout Geometry Solver

**Status:** ready-for-agent

- [ ] `SettingsActions` adds `onSetGaugeStyle`, `onSetBackgroundOpacity`, `onSetNumberScale`, and `onSetGaugeScale` (with safe defaults so existing call sites compile until Ticket 12 wires them)
- [ ] Live preview **Card** inside **SettingsView** renders immediately over a toggleable dark/light neutral wallpaper swatch reflecting live `AppearanceSettings` (Gauge Style, Background Opacity, Number Scale, Gauge Scale, Color Theme, Graphs, Secondary Stats)
- [ ] **Gauge Style** selector displays all 5 styles (`Ring`, `Bar`, `Arc`, `Segmented`, `Number Only`) cleanly with zero colored glow
- [ ] **Background Opacity** slider (`0%–100%`) plus quick presets (`0%`, `50%`, `100%`) and independent **Number Scale** + **Gauge Scale** sliders (`65%–160%`) + `Reset Scales` button update smoothly without interrupting drags
- [ ] `swift build` and `swift test` pass cleanly with zero warnings
