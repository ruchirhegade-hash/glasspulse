import AppKit
import GlassPulseCore
import SwiftUI

/// Minimal frosted-glass floating banner displayed near the top of the primary display
/// while Arrange Mode is active, giving an obvious Done control and reliable Escape handling.
@MainActor
final class ArrangeModeBannerPanel: NSPanel {
    var onEscapePressed: (() -> Void)?

    init(contentRect: NSRect) {
        super.init(
            contentRect: contentRect,
            styleMask: [.borderless, .nonactivatingPanel],
            backing: .buffered,
            defer: false
        )
        configurePanel()
    }

    private func configurePanel() {
        isOpaque = false
        backgroundColor = .clear
        hasShadow = true
        isReleasedWhenClosed = false
        hidesOnDeactivate = false
        canHide = false
        animationBehavior = .none
        level = .floating
        ignoresMouseEvents = false
        isMovableByWindowBackground = false
        collectionBehavior = [
            .canJoinAllSpaces,
            .stationary,
            .ignoresCycle,
            .fullScreenAuxiliary,
        ]
    }

    override var canBecomeKey: Bool {
        true
    }

    override var canBecomeMain: Bool {
        false
    }

    override func cancelOperation(_ sender: Any?) {
        onEscapePressed?()
    }

    override func keyDown(with event: NSEvent) {
        if event.keyCode == 53 { // Escape key
            onEscapePressed?()
            return
        }
        super.keyDown(with: event)
    }
}

/// Owns the floating Arrange Mode Done Banner panel and positions it centered near
/// the top of the primary display's visible frame.
@MainActor
final class ArrangeModeBannerController {
    private let panel: ArrangeModeBannerPanel
    private let hostingView: NSHostingView<ArrangeModeBannerView>

    init(onDone: @escaping @MainActor () -> Void) {
        let rootView = ArrangeModeBannerView(onDone: onDone)
        let hostingView = NSHostingView(rootView: rootView)
        hostingView.wantsLayer = true
        hostingView.layer?.backgroundColor = NSColor.clear.cgColor

        let size = hostingView.fittingSize
        let panel = ArrangeModeBannerPanel(contentRect: NSRect(origin: .zero, size: size))
        panel.onEscapePressed = onDone
        hostingView.frame = NSRect(origin: .zero, size: size)
        panel.contentView = hostingView

        self.hostingView = hostingView
        self.panel = panel
    }

    func show(on screen: NSScreen?) {
        reposition(on: screen)
        panel.orderFrontRegardless()
        panel.makeKey()
        panel.invalidateShadow()
    }

    func reposition(on screen: NSScreen?) {
        let size = hostingView.fittingSize
        hostingView.frame = NSRect(origin: .zero, size: size)

        guard let targetScreen = screen ?? NSScreen.main ?? NSScreen.screens.first else {
            panel.setContentSize(size)
            return
        }

        let visible = targetScreen.visibleFrame
        let originX = (visible.midX - size.width * 0.5).rounded()
        let topInset: CGFloat = 16
        let originY = max(visible.minY, (visible.maxY - size.height - topInset).rounded())
        panel.setFrame(NSRect(origin: NSPoint(x: originX, y: originY), size: size), display: true)
    }

    func hide() {
        if panel.isKeyWindow {
            panel.resignKey()
        }
        panel.orderOut(nil)
    }

    func close() {
        panel.onEscapePressed = nil
        hide()
        panel.close()
    }
}

/// Frosted-glass pill view rendered inside `ArrangeModeBannerPanel`.
private struct ArrangeModeBannerView: View {
    let onDone: @MainActor () -> Void

    private let shape = Capsule(style: .continuous)

    var body: some View {
        ZStack {
            VisualEffectBlurView(
                material: .hudWindow,
                blendingMode: .behindWindow,
                state: .active
            )

            LinearGradient(
                colors: [
                    Color.white.opacity(0.12),
                    Color.white.opacity(0.02),
                    Color.black.opacity(0.05),
                ],
                startPoint: .top,
                endPoint: .bottom
            )
            .allowsHitTesting(false)

            HStack(spacing: 10) {
                Image(systemName: "arrow.up.and.down.and.arrow.left.and.right")
                    .font(.system(size: 11.5, weight: .semibold))
                    .foregroundStyle(MetricKind.cpu.primaryAccentColor)

                Text("Arrange Mode · Drag Cards to position")
                    .font(.system(size: 12, weight: .semibold, design: .rounded))
                    .foregroundStyle(.primary)
                    .lineLimit(1)

                Text("Esc")
                    .font(.system(size: 10, weight: .semibold, design: .monospaced))
                    .foregroundStyle(.secondary)
                    .padding(.horizontal, 6)
                    .padding(.vertical, 2.5)
                    .background(
                        RoundedRectangle(cornerRadius: 5, style: .continuous)
                            .fill(Color.primary.opacity(0.09))
                    )
                    .overlay(
                        RoundedRectangle(cornerRadius: 5, style: .continuous)
                            .strokeBorder(Color.white.opacity(0.14), lineWidth: 0.5)
                    )

                Button {
                    onDone()
                } label: {
                    Text("Done")
                        .font(.system(size: 11.5, weight: .semibold, design: .rounded))
                        .foregroundStyle(.white)
                        .padding(.horizontal, 12)
                        .padding(.vertical, 4.5)
                        .background(
                            Capsule(style: .continuous)
                                .fill(
                                    LinearGradient(
                                        colors: MetricKind.cpu.gradientColors,
                                        startPoint: .leading,
                                        endPoint: .trailing
                                    )
                                )
                        )
                        .overlay(
                            Capsule(style: .continuous)
                                .strokeBorder(Color.white.opacity(0.28), lineWidth: 0.6)
                        )
                }
                .buttonStyle(.plain)
                .keyboardShortcut(.escape, modifiers: [])
            }
            .padding(.leading, 14)
            .padding(.trailing, 8)
            .padding(.vertical, 7)
            .fixedSize()
        }
        .fixedSize()
        .clipShape(shape)
        .overlay {
            shape
                .strokeBorder(
                    LinearGradient(
                        colors: [
                            MetricKind.cpu.primaryAccentColor.opacity(0.85),
                            Color.white.opacity(0.45),
                            MetricKind.cpu.secondaryAccentColor.opacity(0.70),
                        ],
                        startPoint: .topLeading,
                        endPoint: .bottomTrailing
                    ),
                    lineWidth: 1.0
                )
                .allowsHitTesting(false)
        }
    }
}
