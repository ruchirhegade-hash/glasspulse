import AppKit
import SwiftUI

/// Wraps AppKit's `NSVisualEffectView` for authentic macOS frosted-glass vibrancy.
/// Defaults to `.hudWindow` material with `.behindWindow` blending and `.active` state
/// so desktop Cards remain crisp and translucent even when GlassPulse is unfocused.
struct VisualEffectBlurView: NSViewRepresentable {
    var material: NSVisualEffectView.Material
    var blendingMode: NSVisualEffectView.BlendingMode
    var state: NSVisualEffectView.State
    var isEmphasized: Bool

    init(
        material: NSVisualEffectView.Material = .hudWindow,
        blendingMode: NSVisualEffectView.BlendingMode = .behindWindow,
        state: NSVisualEffectView.State = .active,
        isEmphasized: Bool = false
    ) {
        self.material = material
        self.blendingMode = blendingMode
        self.state = state
        self.isEmphasized = isEmphasized
    }

    func makeNSView(context: Context) -> NSVisualEffectView {
        let view = CardVisualEffectView()
        view.material = material
        view.blendingMode = blendingMode
        view.state = state
        view.isEmphasized = isEmphasized
        view.wantsLayer = true
        return view
    }

    func updateNSView(_ nsView: NSVisualEffectView, context: Context) {
        if nsView.material != material {
            nsView.material = material
        }
        if nsView.blendingMode != blendingMode {
            nsView.blendingMode = blendingMode
        }
        if nsView.state != state {
            nsView.state = state
        }
        if nsView.isEmphasized != isEmphasized {
            nsView.isEmphasized = isEmphasized
        }
    }
}

/// Ensures dragging anywhere on the frosted-glass background smoothly moves the panel
/// whenever `NSPanel.isMovableByWindowBackground` is enabled in Arrange Mode.
private final class CardVisualEffectView: NSVisualEffectView {
    override var mouseDownCanMoveWindow: Bool { true }
}
