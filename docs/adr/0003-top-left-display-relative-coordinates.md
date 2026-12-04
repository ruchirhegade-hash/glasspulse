# Top-Left Visible-Frame Screen Points

Status: accepted

GlassPulse represents and displays every Card position and saved Spot as a **Screen Point** measured from the top-left of a display's visible frame rather than AppKit's native bottom-left global screen origin. Users expect `(0, 0)` to mean the top-left corner below the menu bar, and storing display-relative offsets keeps Cards anchored cleanly across menu-bar height changes and multi-monitor arrangements.

## Consequences

- All coordinate math passes through a pure bidirectional converter between `ScreenPoint` and AppKit `NSRect` origins, clamped to the display's visible frame so Cards never drift off-screen.
