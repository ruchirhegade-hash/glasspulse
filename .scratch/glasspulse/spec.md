Status: ready-for-agent

# GlassPulse — Minimal Frosted-Glass macOS Activity Monitor

## Problem Statement

macOS users who want a glanceable, aesthetic desktop activity monitor face a frustrating split: built-in Activity Monitor is a heavy windowed app, native macOS WidgetKit widgets cannot stream smooth 1-second sparklines or be dragged freely with exact coordinate reuse, and many third-party monitors either clutter the desktop with one rigid box or demand `sudo` permissions. Users want to pick exactly which hardware metrics sit on their desktop, drag them visually in place without typing coordinates, and reuse a favorite position for another metric card effortlessly.

## Solution

GlassPulse is a lightweight, native macOS SwiftUI + AppKit desktop activity monitor and Menu Bar app with a minimal frosted-glass aesthetic. It provides four independent desktop **Cards**—**CPU**, **Memory**, **GPU**, and **Power & Temps**—updated once per second via zero-`sudo` native Mach and IOKit telemetry. From the **Menu Bar**, users toggle which **Cards** appear, switch **Float on Top**, and enter **Arrange Mode**. In **Arrange Mode**, **Cards** unlock for smooth drag-and-drop placement, display a live top-left **Screen Point** `(x, y)` pill, allow one-click coordinate copying, and let users bookmark favorite positions as named **Spots** so any other **Card** can snap to that exact position (swapping automatically if occupied).

## User Stories

1. As a macOS user, I want GlassPulse to launch immediately from a native `.app` bundle or SwiftPM build without asking for an administrator password (`sudo`), so that monitoring starts frictionlessly.
2. As a macOS user, I want a compact live summary in the **Menu Bar**, so that I can check system health even when desktop **Cards** are covered by full-screen apps.
3. As a macOS user, I want four independent frosted-glass **Cards** for **CPU**, **Memory**, **GPU**, and **Power & Temps**, so that I can choose the exact subset of metrics on my desktop.
4. As a macOS user, I want each **Card** to render with authentic macOS frosted-glass vibrancy, a circular progress ring, key numeric details, and a smooth 60-sample rolling sparkline, so that it feels native and calm on my wallpaper.
5. As a macOS user, I want the **CPU** **Card** to show total utilization percentage, user vs. system split, and core count, so that I understand compute load at a glance.
6. As a macOS user, I want the **Memory** **Card** to show used vs. total RAM in GB, percentage utilization, and memory pressure/breakdown (active, wired, compressed), so that I know when my Mac is running tight on RAM.
7. As a macOS user, I want the **GPU** **Card** to show live Apple Silicon/macOS GPU device utilization percentage plus renderer/tiler or allocated GPU memory stats via IOKit, so that I can see graphics load in real time.
8. As a macOS user, I want the **Power & Temps** **Card** to show battery percentage, charging/plugged status, live system power draw in Watts, sensor temperature in °C, and macOS thermal state (Nominal/Fair/Serious/Critical), so that I can monitor thermals and power draw together.
9. As a macOS user, I want to toggle any **Card** on or off from the **Menu Bar**, so that I only display the metrics I care about.
10. As a macOS user, I want locked **Cards** to sit pinned just above the desktop wallpaper, visible across all Spaces, and completely click-through, so that they never get in the way of normal windows or desktop clicks.
11. As a macOS user, I want a **Float on Top** toggle in the **Menu Bar**, so that I can temporarily keep **Cards** visible above other apps during heavy workloads.
12. As a macOS user, I want to toggle **Arrange Mode** from the **Menu Bar** (or with a keyboard shortcut while active), so that I can interactively reposition **Cards** directly on the desktop.
13. As a macOS user, I want to drag any **Card** freely across the screen while in **Arrange Mode** without ever typing `(x, y)` coordinates manually, so that positioning feels natural.
14. As a macOS user, I want every **Card** in **Arrange Mode** to show its live top-left **Screen Point** `(x, y)` badge updating continuously as I drag, so that I know its exact placement.
15. As a macOS user, I want a one-click **Copy `(x, y)`** action on a **Card** in **Arrange Mode**, so that I can inspect or share exact coordinates if needed.
16. As a macOS user, I want a one-click **Save Spot** action on a **Card** in **Arrange Mode**, so that I can bookmark a position I like as a reusable **Spot** (e.g., `Spot 1 · (24, 48)`).
17. As a macOS user, I want a **Snap to Spot** menu on every **Card** in **Arrange Mode** (and in the **Menu Bar**) listing all saved **Spots**, so that I can move any **Card** into a saved position with one click.
18. As a macOS user, I want snapping a **Card** to a **Spot** already occupied by another visible **Card** to swap their positions cleanly, so that two **Cards** never awkwardly stack on top of each other.
19. As a macOS user, I want **Cards** to stay clamped within the visible area of their display (clear of the menu bar and Dock), so that no **Card** can ever get lost off-screen.
20. As a macOS user, I want my entire **Deck** (visible **Cards**, each **Card**'s **Screen Point** and display ID, **Float on Top** setting, and saved **Spots**) persisted automatically across app restarts, so that my desktop layout survives reboots.
21. As a macOS user, I want to delete saved **Spots** I no longer need and have a **Reset Layout** option in the **Menu Bar**, so that I can recover a tidy default layout anytime.
22. As a macOS user, I want a single build script that compiles and packages `GlassPulse.app` (as an `LSUIElement` menu-bar + desktop agent app with no Dock icon clutter), so that I can launch or move it to `/Applications`.

## Implementation Decisions

- **Architecture split**: Separate pure, platform-testable core logic (`GlassPulseCore` library target) from AppKit/SwiftUI presentation (`GlassPulse` executable target). This allows fast headless `swift test` coverage of telemetry parsing, ring-buffer math, coordinate transforms, clamping, **Spot** swapping, and **Deck** JSON persistence.
- **Zero-`sudo` telemetry collectors**:
  - CPU: Mach `host_processor_info` (`PROCESSOR_CPU_LOAD_INFO`) delta ticks across user, system, nice, and idle states.
  - Memory: Mach `host_statistics64` (`HOST_VM_INFO64`) combined with `ProcessInfo.processInfo.physicalMemory` to compute active, wired, compressed, and used bytes plus pressure level.
  - GPU: IOKit `IOAccelerator` `PerformanceStatistics` dictionary (`Device Utilization %`, `Renderer Utilization %`, `Tiler Utilization %`, `In use system memory`, `Alloc system memory`), with graceful fallback to unavailable state on hardware lacking those keys.
  - Power & Temps: IOKit `AppleSmartBattery` properties (`CurrentCapacity`, `MaxCapacity`, `IsCharging`, `ExternalConnected`, `Temperature` in centi-degrees C, `PowerTelemetryData.SystemLoad` in mW, `AdapterDetails.Watts`) combined with `ProcessInfo.processInfo.thermalState`.
- **Coordinate model**: All persisted positions and UI badges use **Screen Point** (`x, y` integer/CGFloat points measured from the top-left of a display's `visibleFrame`, alongside a `displayID` string). Conversion to and from AppKit's bottom-left `NSRect` origin happens through a single pure converter that clamps within the target display's `visibleFrame`.
- **Windowing model**: Each visible **Card** owns one borderless, non-activating `NSPanel` configured with `canJoinAllSpaces`, `stationary`, `ignoresMouseEvents = !isArrangeMode`, transparent background, and window level `.desktopIcon + 1` (default) or `.floating` (when **Float on Top** or **Arrange Mode** is active).
- **Persistence**: The **Deck** serializes as JSON under `~/Library/Application Support/GlassPulse/deck.json` (with injectable file URL for tests) and provides a tidy default staggered grid on first launch.
- **No external third-party dependencies**: Pure Swift 6 / macOS 15 SDK frameworks (`Foundation`, `AppKit`, `SwiftUI`, `IOKit`, `Darwin`) for instant builds and zero supply-chain bloat.

## Testing Decisions

Tests live strictly at high-value public seams in `GlassPulseCore` and verify observable behavior without coupling to internal helpers:

1. **Telemetry seam (`TelemetryEngine` + parser/provider boundary)**:
   - Catches: CPU delta tick math (including first sample, steady load, and counter wrap/zero-delta guard), Memory byte & pressure calculations, `IOAccelerator` and `AppleSmartBattery` dictionary parsing (including missing keys / desktop Macs without batteries), and 60-sample rolling sparkline ring-buffer ordering/capping.
   - Misses: Kernel-level IOKit/Mach driver changes on future macOS versions (covered by a live smoke-test run on the local M1).
2. **Layout & Spots seam (`DeckStore` + `ScreenCoordinateConverter`)**:
   - Catches: Bidirectional top-left **Screen Point** ↔ AppKit bottom-left frame conversion (including non-zero menu bar & Dock offsets and secondary displays), clamping out-of-bounds drags, saving/deleting **Spots**, **Snap to Spot** moving an unoccupied target vs. swapping positions with an occupying **Card**, toggling **Card** visibility / **Float on Top**, default **Deck** generation, and JSON save/reload round-tripping.
   - Misses: AppKit live mouse drag gesture feel and `NSVisualEffectView` visual vibrancy (verified via app build and live launch check).

## Out of Scope

- Native macOS WidgetKit extension (explicitly rejected in ADR-0001).
- Privileged `sudo` helpers or `powermetrics` / SMC kernel extensions (explicitly rejected in ADR-0002).
- Network / Disk I/O cards or per-process killer UI (not requested; can be added later as additional **Metric Kinds**).
- Mac App Store sandboxing / notarization signing certificates (local `.app` bundle + SwiftPM build is the target).

## Further Notes

- Follow all domain terms in `GLOSSARY.md` (`Card`, `Metric Kind`, `Telemetry Sample`, `Arrange Mode`, `Screen Point`, `Spot`, `Deck`, `Float on Top`, `Menu Bar`) across code, tests, UI copy, and documentation.
