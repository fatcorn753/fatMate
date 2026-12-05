import AppKit
import WebKit

final class CharacterPanel: NSPanel {
    override var canBecomeKey: Bool { false }
    override var canBecomeMain: Bool { false }
}

final class PassThroughContainerView: NSView {
    weak var interactionView: InteractionOverlayView?
    var characterSize: CGFloat = 104

    override func hitTest(_ point: NSPoint) -> NSView? {
        // SVG (viewBox 64x64) の丸い体 (cx=32, cy=38, rx=20, ry=18) にピッタリ合わせた楕円判定
        // 範囲外は nil を返すことで WKWebView にも渡さず背後へ 100% クリックスルーする
        let centerX = bounds.midX
        let centerY = 6.0 + characterSize * (26.0 / 64.0)
        let rx = characterSize * (21.5 / 64.0)
        let ry = characterSize * (20.5 / 64.0)

        let nx = (point.x - centerX) / rx
        let ny = (point.y - centerY) / ry
        if (nx * nx + ny * ny) <= 1.0 {
            return interactionView
        }
        return nil
    }
}

final class InteractionOverlayView: NSView {
    var onDragStart: ((NSPoint) -> Void)?
    var onDragMove: ((NSPoint) -> Void)?
    var onDragEnd: ((NSPoint) -> Void)?
    var onSingleClick: (() -> Void)?
    var onDoubleClick: (() -> Void)?
    var onRightClick: ((NSEvent, NSView) -> Void)?

    private var mouseDownScreenPoint: NSPoint = .zero
    private var didDrag = false
    private var clickWorkItem: DispatchWorkItem?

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
    private let container: PassThroughContainerView

    private var isLoaded = false
    private var pendingJS: [String] = []
    private var lastStateKey = ""
    private var lastEyeX: CGFloat = 0
    private var lastEyeY: CGFloat = 0

    var characterSize: CGFloat = 104 {
        didSet {
            container.characterSize = characterSize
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
        panel.ignoresMouseEvents = true
        panel.isMovableByWindowBackground = false

        let config = WKWebViewConfiguration()
        config.suppressesIncrementalRendering = false
        webView = WKWebView(frame: NSRect(origin: .zero, size: initialSize), configuration: config)
        webView.setValue(false, forKey: "drawsBackground")
        webView.autoresizingMask = [.width, .height]

        overlay = InteractionOverlayView(frame: NSRect(origin: .zero, size: initialSize))
        overlay.autoresizingMask = [.width, .height]

        container = PassThroughContainerView(frame: NSRect(origin: .zero, size: initialSize))
        container.interactionView = overlay
        container.characterSize = 104

        super.init()

        webView.navigationDelegate = self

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

    /// ウィンドウ下端から SVG の体の一番下（y=57/64）までの余白
    private var footInset: CGFloat {
        6.0 + characterSize * (7.0 / 64.0)
    }

    func setPosition(bottomCenter: NSPoint) {
        let size = panel.frame.size
        let origin = NSPoint(x: bottomCenter.x - size.width / 2, y: bottomCenter.y - footInset)
        panel.setFrameOrigin(origin)
    }

    var bottomCenter: NSPoint {
        let f = panel.frame
        return NSPoint(x: f.midX, y: f.minY + footInset)
    }

    var characterCenterOnScreen: NSPoint {
        let f = panel.frame
        return NSPoint(x: f.midX, y: f.minY + 6.0 + characterSize * (26.0 / 64.0))
    }

    /// カーソルがキャラの丸い体（楕円）の中にあるときだけマウスイベントを受け取り、外は OS レベルで完全透過する
    func updateMousePassthrough(mouseScreenPoint: NSPoint, forceInteractive: Bool = false) {
        if forceInteractive {
            if panel.ignoresMouseEvents {
                panel.ignoresMouseEvents = false
            }
            return
        }
        let f = panel.frame
        let centerX = f.midX
        let centerY = f.minY + 6.0 + characterSize * (26.0 / 64.0)
        let rx = characterSize * (20.5 / 64.0)
        let ry = characterSize * (18.5 / 64.0)

        let nx = (mouseScreenPoint.x - centerX) / rx
        let ny = (mouseScreenPoint.y - centerY) / ry
        let inside = (nx * nx + ny * ny) <= 1.0
        let shouldIgnore = !inside
        if panel.ignoresMouseEvents != shouldIgnore {
            panel.ignoresMouseEvents = shouldIgnore
        }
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
