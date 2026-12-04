# Desktop-Pinned Floating Panels Over WidgetKit

Status: accepted

GlassPulse renders each desktop Card as a borderless AppKit `NSPanel` hosting a SwiftUI view rather than a native macOS WidgetKit extension. WidgetKit throttles timeline refreshes and cannot support 1-second live sparklines, continuous pointer dragging with live coordinate readouts, or zero-Xcode SwiftPM builds.

## Consequences

- Cards update smoothly every second and support instant Arrange Mode dragging, click-through locking, and an optional Float on Top toggle.
- Cards do not appear in Apple's system Widget Gallery; visibility and layout are managed directly from the Menu Bar.
