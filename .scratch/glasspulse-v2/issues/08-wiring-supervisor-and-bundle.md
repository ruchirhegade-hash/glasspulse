# 08: Wire Resizing, Settings Window, Supervisor, App Bundle & README

**What to build:** Wire per-Card resizing, **Appearance** updates, the **Settings Window** (`Open Settings…` / `⌘,`), and the **Supervisor** (`LaunchAgent` + `scripts/install-supervisor.sh`) end-to-end into `GlassPulseController` and `MenuBarPopoverView`, update `README.md`, and rebuild & verify `dist/GlassPulse.app`.

**Blocked by:** 06: Monochrome Zero-Glow Responsive Cards & Drag-Resize Panels, 07: Full GlassPulse Settings Window

**Status:** ready-for-agent

- [ ] `GlassPulseController` wires live Card resize callbacks (`onFrameResized`, `onFrameResizeEnded`), `Appearance` updates (`colorTheme`, `showGraphs`, `showSecondaryStats`), `SettingsWindowController` open/close, and `SupervisorManager` enable/disable
- [ ] `MenuBarPopoverView` adds **Open Settings…** (`⌘,`) plus quick toggles for **Show Graphs** and **Show Secondary Stats** while staying sleek and monochrome-first
- [ ] Arrange Mode drag, drag-resize, Save Spot, Snap to Spot (with swap), and clamping all stay synchronized between desktop **Cards**, **Menu Bar**, and **Settings Window**
- [ ] `scripts/install-supervisor.sh` builds/installs `GlassPulse.app` and loads/unloads the user `LaunchAgent` cleanly without `sudo`
- [ ] `README.md` documents monochrome default, resizable Cards, Settings Window, Appearance toggles, and Supervisor setup using `GLOSSARY.md` terms
- [ ] Full `swift test`, `swift build`, and `./scripts/build-app.sh` pass with zero errors and zero warnings
