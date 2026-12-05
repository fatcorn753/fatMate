import AppKit
import WebKit

final class CharacterPanel: NSPanel {
    override var canBecomeKey: Bool { false }
    override var canBecomeMain: Bool { false }
}

final class InteractionOverlayView: NSView {
    var onDragStart: ((NSPoint) -> Void)?
    var onDragMove: ((NSPoint) -> Void)?
    var onDragEnd: ((NSPoint) -> Void)?
    var onSingleClick: (() -> Void)?
    var onDoubleClick: (() -> Void)?
    var onRightClick: ((NSEvent, NSView) -> Void)?

    var hitRadiusRatio: CGFloat = 0.42
    var characterCenterYRatio: CGFloat = 0.38

    private var mouseDownScreenPoint: NSPoint = .zero
    private var didDrag = false
    private var clickWorkItem: DispatchWorkItem?

    override func hitTest(_ point: NSPoint) -> NSView? {
        // キャラクターの円形領域だけイベントを受け取り、余白はクリックスルーにする
        let center = NSPoint(x: bounds.midX, y: bounds.height * characterCenterYRatio)
        let radius = min(bounds.width, bounds.height) * hitRadiusRatio
        let dx = point.x - center.x
        let dy = point.y - center.y
        if (dx * dx + dy * dy) <= (radius * radius) {
            return self
        }
        return nil
    }

    override func mouseDown(with event: NSEvent) {
        mouseDownScreenPoint = NSEvent.mouseLocation
        didDrag = false
    }

    override func mouseDragged(with event: NSEvent) {
        let current = NSEvent.mouseLocation
        let dist = hypot(current.x - mouseDownScreenPoint.x, current.y - mouseDownScreenPoint.y)
        if !didDrag && dist > 4 {
            didDrag = true
            clickWorkItem?.cancel()
            onDragStart?(current)
        }
        if didDrag {
            onDragMove?(current)
        }
    }

    override func mouseUp(with event: NSEvent) {
        let current = NSEvent.mouseLocation
        if didDrag {
            didDrag = false
            onDragEnd?(current)
            return
        }

        if event.clickCount >= 2 {
            clickWorkItem?.cancel()
            onDoubleClick?()
        } else {
            clickWorkItem?.cancel()
            let item = DispatchWorkItem { [weak self] in
                self?.onSingleClick?()
            }
            clickWorkItem = item
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.22, execute: item)
        }
    }

    override func rightMouseDown(with event: NSEvent) {
        onRightClick?(event, self)
    }
}

final class CharacterWindowController: NSObject, WKNavigationDelegate {
    let panel: CharacterPanel
    let webView: WKWebView
    let overlay: InteractionOverlayView

    private var isLoaded = false
    private var pendingJS: [String] = []
    private var lastStateKey = ""
    private var lastEyeX: CGFloat = 0
    private var lastEyeY: CGFloat = 0

    var characterSize: CGFloat = 104 {
        didSet {
            updateWindowSize()
            eval("window.mate?.setSize(\(Int(characterSize)));")
        }
    }

    override init() {
        let initialSize = NSSize(width: 176, height: 152)
        panel = CharacterPanel(
            contentRect: NSRect(origin: NSPoint(x: 400, y: 200), size: initialSize),
            styleMask: [.borderless, .nonactivatingPanel],
            backing: .buffered,
            defer: false
        )
        panel.isOpaque = false
        panel.backgroundColor = .clear
        panel.hasShadow = false
        panel.level = .floating
        panel.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .stationary]
        panel.ignoresMouseEvents = false
        panel.isMovableByWindowBackground = false

        let config = WKWebViewConfiguration()
        config.suppressesIncrementalRendering = false
        webView = WKWebView(frame: NSRect(origin: .zero, size: initialSize), configuration: config)
        webView.setValue(false, forKey: "drawsBackground")
        webView.autoresizingMask = [.width, .height]

        overlay = InteractionOverlayView(frame: NSRect(origin: .zero, size: initialSize))
        overlay.autoresizingMask = [.width, .height]

        super.init()

        webView.navigationDelegate = self

        let container = NSView(frame: NSRect(origin: .zero, size: initialSize))
        container.wantsLayer = true
        container.layer?.backgroundColor = NSColor.clear.cgColor
        container.addSubview(webView)
        container.addSubview(overlay)

        panel.contentView = container
        webView.loadHTMLString(CharacterHTML.html, baseURL: nil)
    }

    func show() {
        panel.orderFrontRegardless()
    }

    func updateWindowSize() {
        let w = max(160, characterSize + 72)
        let h = characterSize + 48
        var frame = panel.frame
        let centerX = frame.midX
        let bottomY = frame.minY
        frame.size = NSSize(width: w, height: h)
        frame.origin.x = centerX - w / 2
        frame.origin.y = bottomY
        panel.setFrame(frame, display: true)
    }

    func setPosition(bottomCenter: NSPoint) {
        let size = panel.frame.size
        let origin = NSPoint(x: bottomCenter.x - size.width / 2, y: bottomCenter.y)
        panel.setFrameOrigin(origin)
    }

    var bottomCenter: NSPoint {
        let f = panel.frame
        return NSPoint(x: f.midX, y: f.minY)
    }

    var characterCenterOnScreen: NSPoint {
        let f = panel.frame
        return NSPoint(x: f.midX, y: f.minY + characterSize * 0.5)
    }

    // MARK: - JS Bridge

    func setState(state: String, activity: String, motion: String, facing: String, shy: Bool) {
        let key = "\(state)|\(activity)|\(motion)|\(facing)|\(shy)"
        guard key != lastStateKey else { return }
        lastStateKey = key
        eval("window.mate?.setState('\(state)','\(activity)','\(motion)','\(facing)',\(shy ? "true" : "false"));")
    }

    func setEye(dx: CGFloat, dy: CGFloat) {
        if abs(dx - lastEyeX) < 0.08 && abs(dy - lastEyeY) < 0.08 { return }
        lastEyeX = dx
        lastEyeY = dy
        eval(String(format: "window.mate?.setEye(%.2f,%.2f);", dx, dy))
    }

    func setAccent(_ accent: String) {
        eval("window.mate?.setAccent('\(accent)');")
    }

    func triggerFx(_ name: String, durationMs: Int = 700) {
        eval("window.mate?.triggerFx('\(name)',\(durationMs));")
    }

    func typingPulse() {
        eval("window.mate?.typingPulse();")
    }

    func showBubble(_ text: String, tone: String = "normal", durationMs: Int = 2600) {
        let escaped = text
            .replacingOccurrences(of: "\\", with: "\\\\")
            .replacingOccurrences(of: "'", with: "\\'")
            .replacingOccurrences(of: "\n", with: " ")
        eval("window.mate?.showBubble('\(escaped)','\(tone)',\(durationMs));")
    }

    private func eval(_ js: String) {
        if !isLoaded {
            pendingJS.append(js)
            return
        }
        webView.evaluateJavaScript(js, completionHandler: nil)
    }

    func webView(_ webView: WKWebView, didFinish navigation: WKNavigation!) {
        isLoaded = true
        eval("window.mate?.setSize(\(Int(characterSize)));")
        for script in pendingJS {
            webView.evaluateJavaScript(script, completionHandler: nil)
        }
        pendingJS.removeAll()
    }
}
