# 03: Frosted-Glass Desktop Cards & Arrange Mode Panels

**What to build:** Build the minimal frosted-glass SwiftUI **Card** views (one cohesive visual system across CPU, Memory, GPU, and Power & Temps with native macOS vibrancy, circular ring gauge, live 60-sample sparkline, and metric details) plus the borderless AppKit desktop panel host that pins locked **Cards** above the wallpaper across all Spaces as click-through panels and unlocks them in **Arrange Mode** with smooth dragging, live `(x, y)` coordinate pills, Copy `(x, y)`, Save **Spot**, and Snap to **Spot** menus.

**Blocked by:** 01: SwiftPM Package & Zero-Sudo Telemetry Engine

**Status:** ready-for-agent

- [ ] Frosted-glass **Card** view uses native `NSVisualEffectView` vibrancy (`.hudWindow` / `.underWindowBackground`), subtle specular glass border, crisp typography, animated progress ring, and smooth 60-sample area/line sparkline
- [ ] Each of the four **Metric Kinds** (`CPU`, `Memory`, `GPU`, `Power & Temps`) renders tailored, legible secondary readouts (e.g., user/sys & cores; used/total GB & pressure; device/renderer/tiler % & GPU memory; battery %, Watts, °C & thermal state)
- [ ] In **Arrange Mode**, each **Card** clearly signals unlocked state (subtle glowing rim + drag cursor), shows a live top-left `(x, y)` **Screen Point** pill that updates continuously while dragging, and provides 1-click **Copy `(x, y)`**, **Save Spot**, and **Snap to Spot** controls
- [ ] Borderless `NSPanel` host pins locked **Cards** at desktop level (`canJoinAllSpaces`, `stationary`, `ignoresMouseEvents = true`), elevates them when **Float on Top** is enabled, and enables interactive dragging with live coordinate callbacks when **Arrange Mode** is active
- [ ] All code compiles cleanly (`swift build`) and existing tests pass (`swift test`)
