Status: ready-for-agent

# GlassPulse v2 — Monochrome Frosted Glass, Resizable Cards, Settings Window & Supervisor

## Problem Statement

GlassPulse v1 shipped with multi-colored neon rings, sparkline fills, and colored drop-shadow glows that clash with a clean, quiet macOS desktop. Cards are also locked to a single fixed size (`248 × 148`), sparkline graphs and secondary smaller stats cannot be hidden, settings only live inside a cramped Menu Bar popover, and there is no built-in macOS Supervisor (LaunchAgent) to keep the app running across logins or crashes.

## Solution

Upgrade GlassPulse to default to **pure monochrome frosted glass with zero colored glow**, make every desktop **Card** smoothly resizable (both via drag-resize in **Arrange Mode** and via presets/sliders), add a full native **Settings Window** containing all **Menu Bar** controls plus **Appearance** customization (**Color Theme** selector with flat, glow-free monochrome default or optional flat custom tint, **Show Graphs** toggle, **Show Secondary Stats** toggle) and **Card** sizing controls, and ship a built-in macOS **Supervisor** (`LaunchAgent`) toggle + helper script.

## User Stories

1. As a macOS user, I want all desktop **Cards** to default to pure monochrome frosted glass with zero colors and zero glow, so that my desktop stays calm and distraction-free.
2. As a macOS user, I want zero colored glow shadows on rings, sparklines, or **Card** borders across every theme, including when I opt into a flat color tint.
3. As a macOS user, I want to drag-resize any desktop **Card** directly in **Arrange Mode** using a corner resize handle, so that I can fit **Cards** cleanly into any corner or strip on my screen.
4. As a macOS user, I want each **Card**'s resized dimensions to be clamped to sensible min/max limits (`156 × 84` to `420 × 280`), keep the **Card** inside visible display bounds, and persist automatically in my **Deck**.
5. As a macOS user, I want to open a dedicated **Settings Window** from the **Menu Bar** (or `⌘,`), so that I have a comfortable full-sized application window with every setting in one place.
6. As a macOS user, I want the **Settings Window** to include every **Menu Bar** action (toggle each of the 4 **Cards**, toggle **Arrange Mode**, toggle **Float on Top**, manage/snap/delete saved **Spots**, **Reset Layout**, and **Quit**), so I never have to hunt across two different places.
7. As a macOS user, I want to pick a **Color Theme** in the **Settings Window** (defaulting to **Monochrome**, with optional flat glow-free presets like Graphite, Silver, Ice, Sage, Sand, Cobalt, or a custom hex/color tint), so that I decide if and when any color appears.
8. As a macOS user, I want a **Show Graphs** toggle in the **Settings Window** (and **Menu Bar**) to hide or show sparkline graphs across **Cards**, with the **Card** layout collapsing cleanly when graphs are off.
9. As a macOS user, I want a **Show Secondary Stats** toggle in the **Settings Window** (and **Menu Bar**) to hide or show the smaller detail lines and badges (e.g., user/sys breakdown, active/wired/compressed RAM, renderer/tiler breakdown, thermal badge), so I can run ultra-minimal **Cards** showing only the primary metric and value.
10. As a macOS user, I want **Card Size** presets (`Compact`, `Standard`, `Large`) and Width/Height sliders in the **Settings Window** (applicable to all **Cards** or per-**Card**), synced live with desktop **Cards**.
11. As a macOS user, I want **Arrange Mode** to show each **Card**'s live `(x, y)` **Screen Point** and current `W×H` size while moving or resizing, keeping **Copy `(x, y)`**, **Save Spot**, and **Snap to Spot** (with occupied-Card swap) working cleanly at any **Card** size.
12. As a macOS user, I want a **Supervisor** (Launch at Login & Keep Alive) toggle in the **Settings Window** plus a CLI helper script (`scripts/install-supervisor.sh`) that manages a user `LaunchAgent` (`~/Library/LaunchAgents/com.glasspulse.app.plist`) cleanly without `sudo`.

## Implementation Decisions

- **Pure Core Models (`GlassPulseCore`)**:
  - Add `CardColorTheme` (`monochrome` default, `graphite`, `frost`, `sage`, `sand`, `cobalt`, `custom(hex: String)`), `AppearanceSettings` (`colorTheme: CardColorTheme = .monochrome`, `showGraphs: Bool = true`, `showSecondaryStats: Bool = true`), and per-Card `size: CardSize` on `CardLayout` (defaulting to `CardSize.standard`, backward-compatible Codable decoding for existing `deck.json` files!).
  - Add `CardSize.minSize` (`156 × 84`), `CardSize.maxSize` (`420 × 280`), presets (`compact: 184 × 104`, `standard: 248 × 148`, `large: 320 × 192`), and `CardSize.clamped()` in `GlassPulseCore`.
  - Add pure `LaunchAgentPlistBuilder` + `SupervisorManager` in `GlassPulseCore` (with injectable LaunchAgents directory and command runner seam for headless TDD!) generating valid macOS LaunchAgent XML plists (`Label = com.glasspulse.app`, `ProgramArguments`, `RunAtLoad = true`, `KeepAlive = true`, `ProcessType = Interactive`).
  - Extend `DeckStore` with `setAppearance(_:)`, `setColorTheme(_:)`, `setShowGraphs(_:)`, `setShowSecondaryStats(_:)`, `resizeCard(_:to:bounds:)`, and `resizeAllCards(to:boundsResolver:)`, while preserving backward-compatible `Deck` JSON decoding when `appearance` or per-Card `size` are missing from v1 `deck.json`.
- **Zero-Glow Monochrome UI (`GlassPulse`)**:
  - Remove ALL `.shadow(color: ...)` glow effects and multi-color rainbow defaults from `MetricRingView`, `SparklineView`, and `GlassCardView`.
  - Render `CardColorTheme.monochrome` in pure crisp neutral white/graphite frosted glass (`.white.opacity(...)` / `.primary` / `.secondary`), and render any opt-in color theme as flat matte tint with **zero glow**.
  - Make `GlassCardView` fluid/responsive to its container `CardSize` (using `GeometryReader` / adaptive ring sizing & layout) and collapse space cleanly when `showGraphs == false` and/or `showSecondaryStats == false`.
  - Make `DesktopCardPanel` support live drag-resizing in **Arrange Mode** (bottom-right subtle monochrome resize grip that smoothly resizes the panel while respecting `CardSize.minSize...maxSize` and display bounds, calling `onFrameResized` / `onFrameResizeEnded`!).
- **Settings Window (`SettingsWindowController` + `SettingsView`)**:
  - Native macOS `NSWindow` (`.titled`, `.closable`, `.miniaturizable`, `.resizable`, modern sidebar/tabbed or clean grouped layout) opened from the **Menu Bar** (`Open Settings…`, `⌘,`), activating the app cleanly when open and returning cleanly when closed without leaving a broken state.
  - Exposes all **Menu Bar** actions + **Appearance** (**Color Theme** swatches + custom color picker, **Show Graphs** toggle, **Show Secondary Stats** toggle), **Card Sizing** (presets + Width/Height sliders + per-Card sizes), **Saved Spots** management, and **Supervisor** (Launch at Login / Keep Alive status & toggle).

## Testing Decisions

Tests stay strictly at high-value public seams in `GlassPulseCore`:
1. **`DeckStore` & `AppearanceSettings` / `CardSize` seam**:
   - Catches: default pure-monochrome appearance, v1→v2 backward-compatible JSON migration (missing `appearance` and `size` fields), `CardSize` min/max clamping, `resizeCard` keeping frames clamped inside `DisplayBounds`, `resizeAllCards`, toggling `showGraphs` / `showSecondaryStats` / `colorTheme` with JSON round-trip persistence, and `snapCard` swapping Cards cleanly with custom sizes.
2. **`SupervisorManager` / `LaunchAgentPlistBuilder` seam**:
   - Catches: valid macOS LaunchAgent plist generation (`Label`, `ProgramArguments`, `RunAtLoad`, `KeepAlive`), install/uninstall file creation and removal at an injectable temp directory, status detection, and safe escaping of executable paths with spaces.

## Out of Scope

- Colored glow / neon drop-shadow effects (explicitly banned by `CODING_STANDARDS.md`).
- System-wide root LaunchDaemons (user-level `~/Library/LaunchAgents/` needs zero `sudo`).
