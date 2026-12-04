# 07: Full GlassPulse Settings Window

**What to build:** Build a dedicated native macOS **Settings Window** (`SettingsView` + `SettingsWindowController`) that gives users a clean full-window application containing every **Menu Bar** control plus **Appearance** (**Color Theme** swatches + custom color picker, **Show Graphs** toggle, **Show Secondary Stats** toggle), **Card Sizing** presets & sliders, **Saved Spots** management, and **Supervisor** (Launch at Login / Keep Alive) controls.

**Blocked by:** 05: Core Appearance, Per-Card Sizing & LaunchAgent Supervisor

**Status:** ready-for-agent

- [ ] `SettingsWindowController` manages a single reusable native macOS `NSWindow` (titled, closable, resizable, clean frosted vibrancy) that brings itself to front cleanly on `open()` without breaking `.accessory` behavior
- [ ] `SettingsView` includes all **Menu Bar** controls: per-Card visibility toggles with live readings, **Arrange Mode** toggle, **Float on Top** toggle, **Saved Spots** list (snap any Card / delete Spot), **Reset Layout**, and **Quit**
- [ ] **Appearance** section offers **Color Theme** selection (Monochrome default + flat presets + SwiftUI `ColorPicker` for custom tint, zero glow), **Show Graphs** toggle, and **Show Secondary Stats** toggle
- [ ] **Sizing** section offers `Compact` / `Standard` / `Large` presets, live Width & Height sliders (apply to all Cards), and per-Card current `W×H` display
- [ ] **Supervisor** section shows LaunchAgent status and lets the user enable/disable Keep Alive & Launch at Login in one click with clear status feedback
- [ ] `swift build` and `swift test` pass cleanly with zero warnings
