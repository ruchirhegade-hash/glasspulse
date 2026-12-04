# 02: Deck Persistence, Top-Left Screen Points & Reusable Spots

**What to build:** Deliver the pure-Swift **Deck** state store and top-left **Screen Point** coordinate engine so users can toggle **Cards**, drag them safely inside visible display bounds, bookmark favorite positions as named **Spots**, snap any **Card** to a saved **Spot** (with automatic swap when another **Card** is already there), copy formatted `(x, y)` coordinates, and persist the entire **Deck** across launches.

**Blocked by:** 01: SwiftPM Package & Zero-Sudo Telemetry Engine

**Status:** ready-for-agent

- [ ] Bidirectional conversion between top-left display-relative **Screen Point** and AppKit bottom-left window frame origin accurately handles menu-bar height, Dock insets, and multi-monitor visible frames
- [ ] Clamping guarantees any **Card** frame stays fully inside its display's visible frame
- [ ] Saving a **Spot** records a clean auto-numbered or custom label with its `(x, y)` **Screen Point** and `displayID`, and deleting a **Spot** removes it without disturbing current **Card** positions
- [ ] Snapping a **Card** to a **Spot** moves that **Card** directly to the **Spot**; if another visible **Card** already sits at that **Spot** (within a small tolerance on the same display), the two **Cards** cleanly swap positions
- [ ] Toggling individual **Card** visibility, toggling **Float on Top**, formatting `(x, y)` text for clipboard copy, and resetting to a clean default **Deck** layout all work cleanly
- [ ] **Deck** persists to and reloads from JSON (with injectable storage URL for deterministic tests), falling back gracefully to defaults if missing or corrupt
- [ ] TDD tests at the `DeckStore` and coordinate-converter seam verify all behaviors above and pass under `swift test`
