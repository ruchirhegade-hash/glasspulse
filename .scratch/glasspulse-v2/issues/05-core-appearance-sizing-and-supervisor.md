# 05: Core Appearance, Per-Card Sizing & LaunchAgent Supervisor

**What to build:** Extend `GlassPulseCore` with **Appearance** settings (defaulting strictly to pure monochrome with zero glow, plus optional flat **Color Theme** choices and toggles for sparkline graphs & secondary stats), per-**Card** resizable dimensions with clamping & presets, backward-compatible **Deck** JSON persistence, and a testable macOS **Supervisor** (`LaunchAgent`) plist builder & manager.

**Blocked by:** None (can start immediately)

**Status:** ready-for-agent

- [ ] `CardColorTheme` defaults to `.monochrome` and supports flat opt-in presets plus custom hex strings (with hex validation/normalization)
- [ ] `AppearanceSettings` includes `colorTheme`, `showGraphs`, and `showSecondaryStats`, persisted on `Deck` with backward-compatible decoding for existing v1 `deck.json` files
- [ ] `CardSize` defines `minSize` (`156 × 84`), `maxSize` (`420 × 280`), presets (`compact`, `standard`, `large`), and clamping; `CardLayout` stores per-Card `size` (backward-compatible decoding defaulting to `.standard`)
- [ ] `DeckStore` supports `setColorTheme`, `setShowGraphs`, `setShowSecondaryStats`, `resizeCard` (clamping both size and position inside `DisplayBounds`), and `resizeAllCards`, persisting atomically
- [ ] `SupervisorManager` generates valid `LaunchAgent` XML plists (`com.glasspulse.app`, `RunAtLoad`, `KeepAlive`) and installs/uninstalls/checks status against an injectable directory & command runner seam
- [ ] TDD tests in `GlassPulseCoreTests` verify all new behaviors and pass cleanly under `swift test`
