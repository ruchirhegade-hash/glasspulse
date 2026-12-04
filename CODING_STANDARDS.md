# Coding Standards

Enforced by `/code-review` on every change in GlassPulse.

## Visual & Design Standards

1. **Monochrome frosted glass by default — zero colored glow.**
   - Default Card styling MUST be pure neutral monochrome frosted glass (white/gray/graphite inks over native macOS vibrancy).
   - Never apply colored glow shadows (e.g., `.shadow(color: accent...)`), neon outer halos, or unsolicited multi-color gradients on rings, sparklines, or borders.
   - Any color accent MUST be strictly opt-in via the user's `CardStyle` / `ColorTheme` setting in `Deck`, rendered as clean flat/matte tint with zero glow.
2. **Clean progressive disclosure.**
   - Every visual sub-element (sparkline graphs, secondary detail stats) MUST respect `Deck.appearance` toggles cleanly so hidden elements collapse space rather than leaving empty holes.
3. **Domain vocabulary.**
   - Follow `GLOSSARY.md` strictly across public types, UI copy, comments, tests, and docs. Never use terms listed under `_Avoid_`.
4. **Core/UI boundary.**
   - `GlassPulseCore` MUST stay pure Swift (zero `AppKit` or `SwiftUI` imports) so all domain, telemetry, coordinate, sizing, appearance, and persistence logic runs under fast headless `swift test`.
   - Never duplicate coordinate formatting, Card dimension constants, or persistence lock/write helpers across `GlassPulseCore` and `GlassPulse`.
