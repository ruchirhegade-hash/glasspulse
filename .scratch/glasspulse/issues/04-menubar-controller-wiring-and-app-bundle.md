# 04: Menu Bar Controller, Full App Wiring, `.app` Bundle & README

**What to build:** Wire the telemetry engine, **Deck** persistence store, frosted-glass desktop **Card** panels, and native macOS **Menu Bar** controller into a complete runnable application, plus a packaging script to build a standalone clickable `GlassPulse.app` bundle (`LSUIElement=true`) and concise user documentation in `README.md`.

**Blocked by:** 02: Deck Persistence, Top-Left Screen Points & Reusable Spots, 03: Frosted-Glass Desktop Cards & Arrange Mode Panels

**Status:** ready-for-agent

- [ ] App launches as a clean macOS agent app (`LSUIElement` / `.accessory` activation policy — no Dock clutter) with a live compact **Menu Bar** status readout (e.g., CPU/RAM summary icon + text)
- [ ] **Menu Bar** popover/menu lets the user toggle each of the four **Cards** independently, toggle **Arrange Mode** (with keyboard shortcut / quick Done banner), toggle **Float on Top**, inspect/manage/delete saved **Spots**, snap any **Card** to any saved **Spot**, reset layout, and quit
- [ ] Dragging any **Card** in **Arrange Mode** clamps inside visible display bounds, updates its live `(x, y)` pill smoothly in real time, and persists the updated **Deck** automatically
- [ ] Clicking **Save Spot**, **Snap to Spot** (including swapping if occupied), or **Copy `(x, y)`** works end-to-end across all visible **Cards** and updates the macOS pasteboard on copy
- [ ] `scripts/build-app.sh` builds a release binary and assembles `dist/GlassPulse.app` with valid `Info.plist` (`LSUIElement = true`, bundle ID, version)
- [ ] `README.md` documents features, Arrange Mode + Spots workflow, zero-`sudo` telemetry notes, and build/run instructions
- [ ] Full `swift test` and `swift build` pass with zero errors
