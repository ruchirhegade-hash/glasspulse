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
    var cornerRadius: CGFloat?
    var opacity: Double

    init(
        material: NSVisualEffectView.Material = .hudWindow,
        blendingMode: NSVisualEffectView.BlendingMode = .behindWindow,
        state: NSVisualEffectView.State = .active,
        isEmphasized: Bool = false,
        cornerRadius: CGFloat? = nil,
        opacity: Double = 1.0
    ) {
        self.material = material
        self.blendingMode = blendingMode
        self.state = state
        self.isEmphasized = isEmphasized
        self.cornerRadius = cornerRadius
        self.opacity = opacity
    }

    private var clampedOpacity: Double {
        guard opacity.isFinite else { return 1.0 }
        return min(max(opacity, 0.0), 1.0)
    }

    func makeNSView(context: Context) -> NSVisualEffectView {
        let view = CardVisualEffectView()
        view.wantsLayer = true
        applyProperties(to: view)
        return view
    }

    func updateNSView(_ nsView: NSVisualEffectView, context: Context) {
        applyProperties(to: nsView)
    }

    private func applyProperties(to nsView: NSVisualEffectView) {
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

        let resolvedOpacity = clampedOpacity
        let shouldHide = resolvedOpacity <= 0.02
        let targetAlpha: CGFloat = shouldHide ? 0.0 : CGFloat(resolvedOpacity)
        if abs(nsView.alphaValue - targetAlpha) > 0.0001 {
            nsView.alphaValue = targetAlpha
        }
        if nsView.isHidden != shouldHide {
            nsView.isHidden = shouldHide
        }

        if let cornerRadius, let layer = nsView.layer {
            let clampedRadius = max(0, cornerRadius)
            if abs(layer.cornerRadius - clampedRadius) > 0.01 {
                layer.cornerRadius = clampedRadius
            }
            if layer.cornerCurve != .continuous {
                layer.cornerCurve = .continuous
            }
            let shouldMask = clampedRadius > 0
            if layer.masksToBounds != shouldMask {
                layer.masksToBounds = shouldMask
            }
        }
    }
}

/// Ensures dragging anywhere on the frosted-glass background smoothly moves the panel
/// whenever `NSPanel.isMovableByWindowBackground` is enabled in Arrange Mode.
private final class CardVisualEffectView: NSVisualEffectView {
    override var mouseDownCanMoveWindow: Bool { true }
}
