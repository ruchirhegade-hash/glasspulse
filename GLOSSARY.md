# GlassPulse

A minimal frosted-glass macOS desktop activity monitor that displays live system telemetry on independently positionable desktop Cards controlled from the menu bar.

## Language

**Card**:
A single frosted-glass desktop widget displaying one **Metric Kind** with its current readout and rolling history sparkline.
_Avoid_: Window, tile, panel, widget (in domain code)

**Metric Kind**:
One of the four monitored hardware domains: CPU, Memory, GPU, or Power & Temps.
_Avoid_: Stat type, sensor category, widget type

**Telemetry Sample**:
A single point-in-time snapshot of live readings across all four **Metric Kinds**.
_Avoid_: Reading, tick, metric payload

**Arrange Mode**:
An interactive layout state toggled from the **Menu Bar** in which **Cards** unlock from the desktop layer, accept pointer dragging, and display their live **Screen Point** and **Spot** controls.
_Avoid_: Edit mode, drag mode, layout mode

**Screen Point**:
A display-relative `(x, y)` coordinate measured in points from the top-left corner of a display's visible frame (below the macOS menu bar and clear of the Dock).
_Avoid_: Frame origin, window point, AppKit coordinate

**Spot**:
A saved, named **Screen Point** (with its display identifier) that any **Card** can snap to in one click so users can reuse favored desktop positions without manual coordinate entry.
_Avoid_: Bookmark, anchor, preset slot

**Deck**:
The persisted user configuration recording which **Cards** are visible, each **Card**'s **Screen Point** and size, **Appearance**, whether **Float on Top** is enabled, and the list of saved **Spots**.
_Avoid_: Config, settings, state blob

**Appearance**:
The **Deck** visual configuration controlling **Color Theme**, **Gauge Style**, **Background Opacity**, **Number Scale**, **Gauge Scale**, whether sparkline graphs are shown, and whether secondary detail stats are shown.
_Avoid_: Skin, style bag, theme config

**Gauge**:
The primary visual meter inside a **Card** representing the current **Metric Kind** level (e.g., a Ring Gauge, horizontal Bar, Arc, or Segmented ticks).
_Avoid_: Circle thing, dial widget, chart

**Gauge Style**:
The selectable visual form of a **Card**'s **Gauge**: **Ring**, **Bar**, **Arc**, **Segmented**, or **Number Only**.
_Avoid_: Meter mode, circle style

**Background Opacity**:
The translucency level (`0%` to `100%`) of a **Card**'s frosted-glass background box, decoupled from foreground text and **Gauge** legibility so `0%` renders floating typography with no ghost box or drop shadow.
_Avoid_: Card alpha, window opacity

**Number Scale**:
The independent scale multiplier (`0.65×` to `1.60×`) applied to a **Card**'s primary percentage readout typography.
_Avoid_: Font zoom, text multiplier

**Gauge Scale**:
The independent scale multiplier (`0.65×` to `1.60×`) applied to a **Card**'s **Gauge** visual size.
_Avoid_: Ring zoom, icon scale

**Color Theme**:
The flat, glow-free monochrome or user-chosen tint applied to **Cards** (default: monochrome).
_Avoid_: Neon accent, glow theme

**Settings Window**:
The standalone native macOS application window exposing all **Menu Bar** controls plus **Appearance**, **Card** sizing, and **Supervisor** (Launch at Login / Keep Alive) settings.
_Avoid_: Preferences dialog, control panel

**Supervisor**:
The optional macOS LaunchAgent (`com.glasspulse.app`) that keeps GlassPulse running and auto-starts it at login.
_Avoid_: Daemon helper, background watchdog

**Float on Top**:
A **Deck** display preference that elevates locked **Cards** above normal application windows instead of pinning them just above the desktop wallpaper.
_Avoid_: Always on top, pinned mode, HUD mode

**Menu Bar**:
The macOS status-bar controller providing a compact live summary, **Card** visibility toggles, **Arrange Mode** toggle, **Float on Top** toggle, and saved **Spot** management.
_Avoid_: Tray, status item, popover menu
