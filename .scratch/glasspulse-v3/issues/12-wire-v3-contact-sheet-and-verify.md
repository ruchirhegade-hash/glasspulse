# 12: Wire v3 Appearance Controls, Contact Sheet Visual Verification & README

**What to build:** Wire `setGaugeStyle`, `setBackgroundOpacity`, `setNumberScale`, `setGaugeScale`, and panel shadow updates end-to-end in `GlassPulseController` and `MenuBarPopoverView`, update `README.md`, and generate an offscreen PNG contact sheet verifying all 5 **Gauge Styles**, `0%`/`50%`/`100%` **Background Opacity**, and extreme **Number Scale** / **Gauge Scale** combinations across light and dark backdrops.

**Blocked by:** 10: Five Monochrome Gauge Styles, Decoupled Background Opacity & Independent Scaling UI, 11: Settings Window Live Preview, Gauge Style Picker, Opacity & Scale Sliders

**Status:** resolved

- [x] `GlassPulseController` wires `setGaugeStyle`, `setBackgroundOpacity`, `setNumberScale`, and `setGaugeScale` to `DeckStore`, updates all desktop Card panels (including `hasShadow` via `CardVisualGeometry`), and updates `SettingsWindowController` live
- [x] `MenuBarPopoverView` stays sleek and exposes quick **Gauge Style** switching (or clean current style summary) alongside **Open Settings…** (`⌘,`)
- [x] Offscreen PNG contact sheet generated via SwiftUI `ImageRenderer` renders all 5 **Gauge Styles** across `0%`/`50%`/`100%` opacity and compact/large/extreme scales cleanly with zero clipping and zero ghost box at `0%`
- [x] `README.md` documents **Gauge Styles**, **Background Opacity**, **Number Scale**, **Gauge Scale**, and live Settings preview using `GLOSSARY.md` terms
- [x] `swift test`, `swift build`, and `./scripts/build-app.sh` pass with zero warnings and zero colored glow violations
