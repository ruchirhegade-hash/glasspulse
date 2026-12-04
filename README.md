# GlassPulse

A minimal frosted-glass macOS desktop activity monitor that displays live system telemetry on independently positionable, resizable desktop **Cards** controlled from the **Menu Bar** and a native **Settings Window**.

Built in pure Swift 6 with SwiftUI, AppKit, Mach, and IOKit—no Xcode project required, no third-party dependencies, and no `sudo` prompts.

## Features

- **Pure Monochrome Frosted Glass by Default**: Every **Card** renders in calm, neutral monochrome frosted glass (white and graphite inks over native macOS vibrancy) with zero colored glow.
- **Four Independent Desktop Cards**: Toggle any combination of **Metric Kinds**—**CPU**, **Memory**, **GPU**, and **Power & Temps**—each displaying its **Gauge**, optional secondary detail stats, and an optional 60-sample rolling sparkline updated every second.
- **Five Zero-Glow Gauge Styles**: Switch every **Card**'s **Gauge Style** from the **Settings Window** or the **Menu Bar**:
  - **Ring**: Circular Ring **Gauge** with centered percentage readout (default).
  - **Bar**: Clean horizontal bar **Gauge**.
  - **Arc**: Open 240° radial arc **Gauge**.
  - **Segmented**: Crisp discrete hardware segments.
  - **Number Only**: Pure typographic percentage readout with no meter shape.
- **Decoupled Background Opacity (`0%–100%`)**: Dial each **Card**'s frosted-glass backdrop from full `100%` glass down to `0%` completely transparent floating typography—with zero ghost box, zero border, and zero macOS drop shadow when locked, while **Arrange Mode** still displays a subtle neutral outline for effortless dragging and resizing.
- **Independent Number Scale & Gauge Scale (`65%–160%`)**: Independently resize the primary percentage typography (**Number Scale**) and the **Gauge** shape (**Gauge Scale**) with a one-click reset to `100%`, governed by `CardVisualGeometry` so extreme scale combinations never clip or overflow across any **Card** size.
- **Drag-Resizable Cards & Size Presets**:
  - In **Arrange Mode**, drag the bottom-right corner grip on any **Card** to resize it smoothly between `156×84` and `420×280` while keeping it clamped inside the display's visible frame.
  - Or resize all **Cards** (or individual **Cards**) from the **Settings Window** using **Compact** (`184×104`), **Standard** (`248×148`), and **Large** (`320×192`) presets or live Width and Height sliders.
- **Dedicated Settings Window (`⌘,`) with Live Preview**: Open the full native **Settings Window** via **Open Settings…** in the **Menu Bar** (or `⌘,`) to access every **Menu Bar** action plus:
  - **Live Preview Card**: Preview any **Metric Kind** over toggleable Dark and Light neutral wallpaper swatches as you adjust **Gauge Style**, **Background Opacity**, **Number Scale**, **Gauge Scale**, **Color Theme**, graphs, and secondary stats in real time.
  - **Appearance**: Pick a **Gauge Style** (**Ring**, **Bar**, **Arc**, **Segmented**, **Number Only**), adjust **Background Opacity** (`0%–100%` with `0%`, `50%`, and `100%` presets), tune **Number Scale** and **Gauge Scale** (`65%–160%`), switch **Color Theme** from the default **Monochrome** to opt-in flat, glow-free tints (**Graphite**, **Frost**, **Sage**, **Sand**, **Cobalt**, or a custom hex color), and toggle **Show Graphs** and **Show Secondary Stats** cleanly with zero empty space left behind.
  - **Card Size**: Apply presets or drag live Width/Height sliders synced immediately with desktop **Cards**.
  - **Saved Spots**: Inspect, snap any **Card** to a saved **Spot**, or delete **Spots**.
  - **Supervisor**: Toggle Launch at Login & Keep Alive (`com.glasspulse.app`) directly from the **Settings Window**.
- **Menu Bar Controls**: Launches as an `LSUIElement` menu-bar agent (no Dock clutter) with a compact monospaced live summary (`CPU% · RAM%`), quick toggles for **Arrange Mode** (`⌘⇧A`), **Float on Top**, **Graphs**, **Details**, quick **Gauge Style** switching, per-**Card** visibility with live **Screen Point** `(x, y)` and `W×H` dimensions, saved **Spots**, **Open Settings…** (`⌘,`), **Reset Layout**, and **Quit**.
- **Arrange Mode & Reusable Spots**:
  - Toggle **Arrange Mode** from the **Menu Bar** or **Settings Window** (`⌘⇧A`) to unlock **Cards** for dragging and corner-resizing (press `Esc` or click **Done** in the floating banner to re-lock).
  - Every **Card** shows its live top-left **Screen Point** `(x, y)` (measured from the top-left of the display's visible frame, below the macOS menu bar and clear of the Dock) alongside its live `W×H` dimensions.
  - Click **Copy** to put `(x, y)` on your clipboard, **Save** to record a named **Spot** (e.g., `Spot 1 · (24, 48)`), or **Spots** to snap any **Card** into a saved **Spot**—automatically swapping positions if another visible **Card** occupies it.
- **Desktop-Pinned or Float on Top**: Locked **Cards** sit just above your desktop wallpaper across all Spaces and remain completely click-through. Enable **Float on Top** whenever you want locked **Cards** elevated above normal application windows.
- **Persisted Deck**: Visible **Cards**, **Screen Points** (with display identifiers), per-**Card** sizes, **Appearance**, **Float on Top**, and saved **Spots** persist automatically to `~/Library/Application Support/GlassPulse/deck.json`.
- **macOS Supervisor (`LaunchAgent`)**: Keep GlassPulse running and auto-started at login via the user-level `~/Library/LaunchAgents/com.glasspulse.app.plist` agent—no `sudo` required.
- **Zero-`sudo` Apple Silicon / macOS Telemetry**:
  - **CPU**: Mach `host_processor_info` delta usage (total, user/system split, logical core count).
  - **Memory**: Mach `host_statistics64` + physical RAM (used/total GB, active, wired, compressed, pressure band).
  - **GPU**: IOKit `IOAccelerator` `PerformanceStatistics` (device, renderer, tiler utilization, and GPU memory when exposed).
  - **Power & Temps**: IOKit `AppleSmartBattery` (battery percentage, charging/AC state, live system power in Watts, and battery/chassis temperature in °C) paired with `ProcessInfo.thermalState`—no privileged `powermetrics` or SMC tools required.

## Quick Start

Requires macOS 14+ and Swift 6.

### Run directly via SwiftPM

```bash
swift run
```

### Build and launch a standalone `GlassPulse.app` bundle

```bash
./scripts/build-app.sh
open dist/GlassPulse.app
```

### Install with the macOS Supervisor (`LaunchAgent`, zero `sudo`)

To build `GlassPulse.app`, copy it to `/Applications/GlassPulse.app`, and register the user **Supervisor** (`~/Library/LaunchAgents/com.glasspulse.app.plist`) so GlassPulse launches at login and restarts automatically:

```bash
./scripts/install-supervisor.sh
```

To unload and remove the **Supervisor**:

```bash
./scripts/install-supervisor.sh --uninstall
```

You can also toggle the **Supervisor** directly inside the **Settings Window** (`Open Settings…` / `⌘,`).

## Running Tests

```bash
swift test
```

## Architecture & ADRs

- `Sources/GlassPulseCore`: Pure Swift core library (zero AppKit/SwiftUI imports) covering domain models, **Appearance** (**Color Theme**, **Gauge Style**, **Background Opacity**, **Number Scale**, **Gauge Scale**), the `CardVisualGeometry` layout solver, Mach/IOKit **Telemetry Sample** collectors and parsers, rolling 60-sample history, bidirectional top-left **Screen Point** conversion & `CardSize` clamping, JSON **Deck** persistence with **Spot** swapping, and the `LaunchAgent` **Supervisor** manager.
- `Sources/GlassPulse`: AppKit + SwiftUI desktop **Card** hosts, monochrome frosted-glass views with all five **Gauge Styles**, `GlassPulseController`, the **Menu Bar** controller, and the standalone **Settings Window** with live preview.
- [GLOSSARY.md](GLOSSARY.md): Shared domain vocabulary (`Card`, `Metric Kind`, `Telemetry Sample`, `Arrange Mode`, `Screen Point`, `Spot`, `Deck`, `Appearance`, `Gauge`, `Gauge Style`, `Background Opacity`, `Number Scale`, `Gauge Scale`, `Color Theme`, `Settings Window`, `Supervisor`, `Float on Top`, `Menu Bar`).
- Architecture Decision Records:
  - [ADR 0001: Desktop-Pinned Floating Panels Over WidgetKit](docs/adr/0001-desktop-panels-over-widgetkit.md)
  - [ADR 0002: Zero-Sudo Native Mach and IOKit Telemetry](docs/adr/0002-zero-sudo-mach-iokit-telemetry.md)
  - [ADR 0003: Top-Left Visible-Frame Screen Points](docs/adr/0003-top-left-display-relative-coordinates.md)
