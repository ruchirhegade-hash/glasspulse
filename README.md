# GlassPulse

A minimal frosted-glass macOS desktop activity monitor that displays live system telemetry on independently positionable desktop **Cards** controlled from the **Menu Bar**.

Built in pure Swift 6 with SwiftUI, AppKit, Mach, and IOKit—no Xcode project required, no third-party dependencies, and no `sudo` prompts.

## Features

- **Four Independent Frosted-Glass Cards**: Toggle any combination of **Metric Kinds** on your desktop—**CPU**, **Memory**, **GPU**, and **Power & Temps**—each rendered with native macOS vibrancy, a circular progress ring, tailored live readouts, and a smooth 60-sample rolling sparkline updated every second.
- **Menu Bar Control Center**: Launches cleanly as an `LSUIElement` menu-bar agent (no Dock clutter) with a compact monospaced live readout (`CPU% · RAM%`) and a frosted popover for toggling **Cards**, **Arrange Mode**, **Float on Top**, saved **Spots**, and **Reset Layout**.
- **Arrange Mode & Reusable Spots**:
  - Toggle **Arrange Mode** from the **Menu Bar** to unlock **Cards** for smooth drag-and-drop placement (press `Esc` or click **Done Arranging** to re-lock).
  - Every **Card** displays its live top-left **Screen Point** `(x, y)` measured from the top-left corner of the display's visible frame (below the menu bar and clear of the Dock), automatically clamped so **Cards** never drift off-screen.
  - Click **Copy** to put `(x, y)` on your clipboard, **Save** to bookmark the position as a named **Spot** (e.g., `Spot 1 · (24, 48)`), or **Spots** to snap any **Card** into a saved **Spot**—automatically swapping positions if another visible **Card** occupies it.
- **Desktop-Pinned or Float on Top**: Locked **Cards** sit just above your desktop wallpaper across all Spaces and remain completely click-through. Toggle **Float on Top** from the **Menu Bar** whenever you want **Cards** elevated above normal windows.
- **Persisted Deck**: Visible **Cards**, **Screen Points** (with display identifiers), **Float on Top**, and saved **Spots** are saved automatically to `~/Library/Application Support/GlassPulse/deck.json`.
- **Zero-`sudo` Apple Silicon / macOS Telemetry**:
  - **CPU**: Mach `host_processor_info` delta ticks (total, user/system split, logical core count).
  - **Memory**: Mach `host_statistics64` + physical RAM (used/total GB, wired, compressed, pressure band).
  - **GPU**: IOKit `IOAccelerator` `PerformanceStatistics` (device, renderer, tiler utilization, and GPU memory when exposed).
  - **Power & Temps**: IOKit `AppleSmartBattery` (battery percentage, charging/AC state, live system power in Watts, and battery/chassis temperature in °C) paired with `ProcessInfo.thermalState`—no privileged `powermetrics` or SMC helpers required.

## Quick Start

Requires macOS 14+ and Swift 6.

### Run directly via SwiftPM

```bash
swift run
```

### Headless telemetry & Deck smoke test

```bash
swift run GlassPulse --smoke-test
```

### Build and launch a standalone `GlassPulse.app` bundle

```bash
./scripts/build-app.sh
open dist/GlassPulse.app
```

To keep GlassPulse in your Applications folder:

```bash
cp -R dist/GlassPulse.app /Applications/
```

## Running Tests

```bash
swift test
```

## Architecture & ADRs

- `Sources/GlassPulseCore`: Pure, platform-testable core library covering domain models, Mach/IOKit telemetry collectors and parsers, rolling 60-sample history, bidirectional top-left **Screen Point** coordinate conversion & clamping, and JSON **Deck** persistence with **Spot** swapping.
- `Sources/GlassPulse`: AppKit + SwiftUI desktop **Card** panels, frosted-glass views, `GlassPulseController`, and the macOS **Menu Bar** controller.
- [GLOSSARY.md](GLOSSARY.md): Shared domain vocabulary (`Card`, `Metric Kind`, `Telemetry Sample`, `Arrange Mode`, `Screen Point`, `Spot`, `Deck`, `Float on Top`, `Menu Bar`).
- Architecture Decision Records:
  - [ADR 0001: Desktop-Pinned Floating Panels Over WidgetKit](docs/adr/0001-desktop-panels-over-widgetkit.md)
  - [ADR 0002: Zero-Sudo Native Mach and IOKit Telemetry](docs/adr/0002-zero-sudo-mach-iokit-telemetry.md)
  - [ADR 0003: Top-Left Visible-Frame Screen Points](docs/adr/0003-top-left-display-relative-coordinates.md)
