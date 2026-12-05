import AppKit

/// ドラッグ中に着地可能なウィンドウ上端へ白いグロー付きラインを表示するオーバーレイ
final class PerchHighlightController {
    private let panel: CharacterPanel
    private let lineLayer = CALayer()
    private var currentWindowNumber: Int?
    private var isVisible = false

    init() {
        panel = CharacterPanel(
            contentRect: NSRect(x: 0, y: 0, width: 200, height: 18),
            styleMask: [.borderless, .nonactivatingPanel],
            backing: .buffered,
            defer: false
        )
        panel.isOpaque = false
        panel.backgroundColor = .clear
        panel.hasShadow = false
        panel.ignoresMouseEvents = true
        panel.level = .floating
        panel.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .stationary]
        panel.alphaValue = 0

        let content = NSView(frame: NSRect(x: 0, y: 0, width: 200, height: 18))
        content.wantsLayer = true
        content.layer?.backgroundColor = NSColor.clear.cgColor

        lineLayer.backgroundColor = NSColor.white.withAlphaComponent(0.92).cgColor
        lineLayer.cornerRadius = 2.0
        lineLayer.shadowColor = NSColor.white.cgColor
        lineLayer.shadowOffset = .zero
        lineLayer.shadowRadius = 5.0
        lineLayer.shadowOpacity = 0.95
        content.layer?.addSublayer(lineLayer)

        panel.contentView = content
    }

    func show(surface: PerchSurface) {
        let pad: CGFloat = 10
        let lineWidth = max(40, (surface.maxX - surface.minX) + 56)
        let frame = NSRect(
            x: surface.minX - 28 - pad,
            y: surface.topY - 9,
            width: lineWidth + pad * 2,
            height: 18
        )
        panel.setFrame(frame, display: true)

        CATransaction.begin()
        CATransaction.setDisableActions(true)
        lineLayer.frame = CGRect(x: pad, y: 7, width: lineWidth, height: 4)
        CATransaction.commit()

        if !isVisible || currentWindowNumber != surface.windowNumber {
            currentWindowNumber = surface.windowNumber
            isVisible = true
            panel.orderFrontRegardless()
            NSAnimationContext.runAnimationGroup { ctx in
                ctx.duration = 0.14
                panel.animator().alphaValue = 1.0
            }
        }
    }

    func hide() {
        guard isVisible else { return }
        isVisible = false
        currentWindowNumber = nil
        NSAnimationContext.runAnimationGroup({ ctx in
            ctx.duration = 0.16
            panel.animator().alphaValue = 0.0
        }, completionHandler: { [weak self] in
            if self?.isVisible == false {
                self?.panel.orderOut(nil)
            }
        })
    }
}
