import AppKit
import CoreGraphics

struct VineProp {
    var anchor: CGPoint       // 画面上端の固定点（AppKit 座標）
    var targetLength: CGFloat
    var grow: CGFloat         // 0.0 -> 1.0（上から降りてくる／戻っていく）
    var angle: CGFloat        // 振り子角度（ラジアン、0 が真下、+が右）
    var angularVel: CGFloat

    var currentLength: CGFloat { targetLength * max(0, min(1, grow)) }

    var tipPoint: CGPoint {
        let len = currentLength
        return CGPoint(
            x: anchor.x + sin(angle) * len,
            y: anchor.y - cos(angle) * len
        )
    }
}

struct StairsProp {
    var baseX: CGFloat        // 1段目の入り口 X
    var baseY: CGFloat        // 地面 Y
    var steps: Int = 5
    var stepWidth: CGFloat = 46
    var stepHeight: CGFloat = 34
    var facingRight: Bool = true
    var alpha: CGFloat = 0

    func stepTopCenter(_ index: Int) -> CGPoint {
        let dir: CGFloat = facingRight ? 1 : -1
        let x = baseX + dir * (CGFloat(index) * stepWidth + stepWidth * 0.5)
        let y = baseY + CGFloat(index + 1) * stepHeight
        return CGPoint(x: x, y: y)
    }
}

struct TrampolineProp {
    var centerX: CGFloat
    var bottomY: CGFloat
    var width: CGFloat = 104
    var height: CGFloat = 24
    var depress: CGFloat = 0  // 0...14（踏んだ瞬間に沈む量）
    var alpha: CGFloat = 0

    var topY: CGFloat { bottomY + height }
}

struct BallProp {
    var position: CGPoint
    var velocity: CGVector
    var radius: CGFloat = 15
    var rotation: CGFloat = 0
    var alpha: CGFloat = 0
}

struct SoapBubbleProp {
    var position: CGPoint
    var velocity: CGVector
    var radius: CGFloat
    var phase: CGFloat = 0        // 虹色きらめき＆ゆらぎ用
    var wobble: CGFloat = 0       // ぷるぷる変形
    var alpha: CGFloat = 1.0
    var isRideable: Bool = false  // メインの乗れるシャボン玉かどうか
}

struct BubblePopSpark {
    var position: CGPoint
    var velocity: CGVector
    var radius: CGFloat
    var hue: CGFloat
    var life: CGFloat             // 1.0 -> 0.0
}

private final class PlayPropsCanvasView: NSView {
    var vines: [VineProp] = []
    var stairs: StairsProp?
    var trampoline: TrampolineProp?
    var ball: BallProp?

    // 苔＋木目カラー
    private let vineStroke = NSColor(srgbRed: 0.30, green: 0.46, blue: 0.24, alpha: 1)
    private let leafFill = NSColor(srgbRed: 0.42, green: 0.60, blue: 0.33, alpha: 1)
    private let woodFill = NSColor(srgbRed: 0.94, green: 0.89, blue: 0.78, alpha: 1)
    private let woodTop = NSColor(srgbRed: 0.86, green: 0.76, blue: 0.60, alpha: 1)
    private let woodStroke = NSColor(srgbRed: 0.52, green: 0.40, blue: 0.26, alpha: 1)
    private let matFill = NSColor(srgbRed: 0.36, green: 0.53, blue: 0.30, alpha: 1)
    private let ballAccent = NSColor(srgbRed: 0.86, green: 0.58, blue: 0.28, alpha: 1)

    override func draw(_ dirtyRect: NSRect) {
        guard let ctx = NSGraphicsContext.current?.cgContext else { return }
        ctx.clear(bounds)
        ctx.setLineCap(.round)
        ctx.setLineJoin(.round)

        if let s = stairs, s.alpha > 0.01 {
            drawStairs(s, in: ctx)
        }
        if let t = trampoline, t.alpha > 0.01 {
            drawTrampoline(t, in: ctx)
        }
        if let b = ball, b.alpha > 0.01 {
            drawBall(b, in: ctx)
        }
        for v in vines where v.grow > 0.01 {
            drawVine(v, in: ctx)
        }
    }

    private func drawVine(_ v: VineProp, in ctx: CGContext) {
        let len = v.currentLength
        guard len > 4 else { return }

        let start = convertFromScreen(v.anchor)
        let tip = convertFromScreen(v.tipPoint)

        // ツタのしなりを表現する制御点
        let midX = (start.x + tip.x) * 0.5 - sin(v.angle) * len * 0.12
        let midY = (start.y + tip.y) * 0.5

        ctx.saveGState()
        ctx.setShadow(offset: CGSize(width: 0, height: -2), blur: 4, color: NSColor(white: 0, alpha: 0.16).cgColor)

        // ツル本体
        ctx.setStrokeColor(vineStroke.cgColor)
        ctx.setLineWidth(4.5)
        ctx.move(to: start)
        ctx.addQuadCurve(to: tip, control: CGPoint(x: midX, y: midY))
        ctx.strokePath()

        // 途中の葉っぱ（5〜7枚）
        let leafCount = max(2, Int(len / 46))
        for i in 1...leafCount {
            let t = CGFloat(i) / CGFloat(leafCount + 1)
            let omt = 1 - t
            let px = omt * omt * start.x + 2 * omt * t * midX + t * t * tip.x
            let py = omt * omt * start.y + 2 * omt * t * midY + t * t * tip.y
            let side: CGFloat = (i % 2 == 0) ? 1 : -1

            ctx.saveGState()
            ctx.translateBy(x: px, y: py)
            ctx.rotate(by: v.angle + side * 0.65)
            let leaf = CGMutablePath()
            leaf.move(to: .zero)
            leaf.addQuadCurve(to: CGPoint(x: side * 14, y: 4), control: CGPoint(x: side * 7, y: 11))
            leaf.addQuadCurve(to: .zero, control: CGPoint(x: side * 7, y: -4))
            ctx.setFillColor(leafFill.cgColor)
            ctx.addPath(leaf)
            ctx.fillPath()
            ctx.setStrokeColor(vineStroke.cgColor)
            ctx.setLineWidth(1.2)
            ctx.addPath(leaf)
            ctx.strokePath()
            ctx.restoreGState()
        }

        // 先端のつかみループ（くるん）
        ctx.setFillColor(leafFill.cgColor)
        ctx.setStrokeColor(vineStroke.cgColor)
        ctx.setLineWidth(2.0)
        let tipRect = CGRect(x: tip.x - 5.5, y: tip.y - 5.5, width: 11, height: 11)
        ctx.fillEllipse(in: tipRect)
        ctx.strokeEllipse(in: tipRect)
        ctx.restoreGState()
    }

    private func drawStairs(_ s: StairsProp, in ctx: CGContext) {
        ctx.saveGState()
        ctx.setAlpha(s.alpha)
        ctx.setShadow(offset: CGSize(width: 0, height: -3), blur: 7, color: NSColor(white: 0, alpha: 0.16).cgColor)

        let dir: CGFloat = s.facingRight ? 1 : -1
        for i in 0..<s.steps {
            let x0 = s.baseX + dir * CGFloat(i) * s.stepWidth
            let x1 = x0 + dir * s.stepWidth
            let minX = min(x0, x1)
            let h = CGFloat(i + 1) * s.stepHeight
            let origin = convertFromScreen(CGPoint(x: minX, y: s.baseY))
            let rect = CGRect(x: origin.x, y: origin.y, width: s.stepWidth, height: h)

            // ステップ本体
            let bodyPath = CGPath(roundedRect: rect, cornerWidth: 4, cornerHeight: 4, transform: nil)
            ctx.setFillColor(woodFill.cgColor)
            ctx.addPath(bodyPath)
            ctx.fillPath()

            // 踏板（上面のアクセント）
            let topRect = CGRect(x: rect.minX - 2, y: rect.maxY - 8, width: rect.width + 4, height: 8)
            let topPath = CGPath(roundedRect: topRect, cornerWidth: 3, cornerHeight: 3, transform: nil)
            ctx.setFillColor(woodTop.cgColor)
            ctx.addPath(topPath)
            ctx.fillPath()

            ctx.setStrokeColor(woodStroke.cgColor)
            ctx.setLineWidth(1.6)
            ctx.addPath(bodyPath)
            ctx.strokePath()
            ctx.addPath(topPath)
            ctx.strokePath()
        }
        ctx.restoreGState()
    }

    private func drawTrampoline(_ t: TrampolineProp, in ctx: CGContext) {
        ctx.saveGState()
        ctx.setAlpha(t.alpha)
        ctx.setShadow(offset: CGSize(width: 0, height: -2), blur: 6, color: NSColor(white: 0, alpha: 0.18).cgColor)

        let leftBottom = convertFromScreen(CGPoint(x: t.centerX - t.width * 0.44, y: t.bottomY))
        let rightBottom = convertFromScreen(CGPoint(x: t.centerX + t.width * 0.44, y: t.bottomY))
        let leftTop = convertFromScreen(CGPoint(x: t.centerX - t.width * 0.5, y: t.topY))
        let rightTop = convertFromScreen(CGPoint(x: t.centerX + t.width * 0.5, y: t.topY))
        let midTop = CGPoint(x: (leftTop.x + rightTop.x) * 0.5, y: leftTop.y - t.depress)

        // 脚
        ctx.setStrokeColor(woodStroke.cgColor)
        ctx.setLineWidth(4.0)
        ctx.move(to: leftBottom); ctx.addLine(to: CGPoint(x: leftTop.x + 6, y: leftTop.y - 2))
        ctx.move(to: rightBottom); ctx.addLine(to: CGPoint(x: rightTop.x - 6, y: rightTop.y - 2))
        ctx.strokePath()

        // しなるマット面
        ctx.setStrokeColor(matFill.cgColor)
        ctx.setLineWidth(7.0)
        ctx.move(to: leftTop)
        ctx.addQuadCurve(to: rightTop, control: midTop)
        ctx.strokePath()

        ctx.setStrokeColor(vineStroke.cgColor)
        ctx.setLineWidth(2.0)
        ctx.move(to: leftTop)
        ctx.addQuadCurve(to: rightTop, control: midTop)
        ctx.strokePath()

        ctx.restoreGState()
    }

    private func drawBall(_ b: BallProp, in ctx: CGContext) {
        let p = convertFromScreen(b.position)
        let r = b.radius
        ctx.saveGState()
        ctx.setAlpha(b.alpha)
        ctx.setShadow(offset: CGSize(width: 0, height: -2), blur: 5, color: NSColor(white: 0, alpha: 0.18).cgColor)
        ctx.translateBy(x: p.x, y: p.y)
        ctx.rotate(by: b.rotation)

        let rect = CGRect(x: -r, y: -r, width: r * 2, height: r * 2)
        ctx.setFillColor(NSColor(srgbRed: 0.97, green: 0.98, blue: 0.94, alpha: 1).cgColor)
        ctx.fillEllipse(in: rect)

        // クリップしてツートン模様
        ctx.saveGState()
        ctx.addEllipse(in: rect)
        ctx.clip()
        ctx.setFillColor(leafFill.cgColor)
        ctx.fill(CGRect(x: -r, y: 0, width: r, height: r))
        ctx.setFillColor(ballAccent.cgColor)
        ctx.fill(CGRect(x: 0, y: -r, width: r, height: r))
        ctx.restoreGState()

        ctx.setStrokeColor(vineStroke.cgColor)
        ctx.setLineWidth(2.0)
        ctx.strokeEllipse(in: rect)
        ctx.restoreGState()
    }

    private func convertFromScreen(_ screenPt: CGPoint) -> CGPoint {
        guard let win = window else { return screenPt }
        return CGPoint(x: screenPt.x - win.frame.minX, y: screenPt.y - win.frame.minY)
    }
}

/// キャラの前面に重ねて「シャボン玉越しに見えている感」を演出する専用キャンバス
private final class ForegroundBubbleCanvasView: NSView {
    var bubbles: [SoapBubbleProp] = []
    var sparks: [BubblePopSpark] = []

    override func draw(_ dirtyRect: NSRect) {
        guard let ctx = NSGraphicsContext.current?.cgContext else { return }
        ctx.clear(bounds)
        ctx.setLineCap(.round)
        ctx.setLineJoin(.round)

        for b in bubbles where b.alpha > 0.01 && b.radius > 1.5 {
            drawSoapBubble(b, in: ctx)
        }
        for sp in sparks where sp.life > 0.01 {
            drawSpark(sp, in: ctx)
        }
    }

    private func drawSoapBubble(_ b: SoapBubbleProp, in ctx: CGContext) {
        let p = convertFromScreen(b.position)
        let r = b.radius
        let cs = CGColorSpaceCreateDeviceRGB()

        // ぷるぷる揺れる楕円スケール
        let sx = 1.0 + sin(b.phase * 2.4) * 0.035 * (1.0 + b.wobble)
        let sy = 1.0 - sin(b.phase * 2.4) * 0.035 * (1.0 + b.wobble)

        ctx.saveGState()
        ctx.setAlpha(b.alpha)
        ctx.translateBy(x: p.x, y: p.y)
        ctx.scaleBy(x: sx, y: sy)

        let circleRect = CGRect(x: -r, y: -r, width: r * 2, height: r * 2)

        // 1. 中心はほぼ透明（シャボン玉越しにキャラや背景が透ける）、縁に向かって淡い虹色膜
        ctx.saveGState()
        ctx.addEllipse(in: circleRect)
        ctx.clip()

        let shift = (sin(b.phase) * 0.5 + 0.5) * 0.12
        let rimColors = [
            NSColor(srgbRed: 0.96, green: 0.99, blue: 1.0, alpha: 0.05).cgColor,
            NSColor(srgbRed: 0.72, green: 0.93, blue: 1.0, alpha: 0.12).cgColor,
            NSColor(srgbRed: 0.98, green: 0.76, blue: 0.94, alpha: 0.24).cgColor,
            NSColor(srgbRed: 0.70, green: 0.98, blue: 0.88, alpha: 0.34).cgColor
        ] as CFArray
        if let grad = CGGradient(colorsSpace: cs, colors: rimColors, locations: [0.0, 0.58 - shift, 0.84, 1.0]) {
            ctx.drawRadialGradient(
                grad,
                startCenter: CGPoint(x: -r * 0.16, y: r * 0.16),
                startRadius: 0,
                endCenter: .zero,
                endRadius: r,
                options: []
            )
        }

        // 2. 上側と下側に薄い虹色の反射バンド（シャボン玉の薄膜干渉っぽさ）
        let topArc = CGMutablePath()
        topArc.addArc(center: .zero, radius: r * 0.88, startAngle: .pi * 0.20, endAngle: .pi * 0.82, clockwise: false)
        ctx.setStrokeColor(NSColor(srgbRed: 0.65, green: 0.95, blue: 1.0, alpha: 0.42).cgColor)
        ctx.setLineWidth(max(2.0, r * 0.08))
        ctx.addPath(topArc)
        ctx.strokePath()

        let botArc = CGMutablePath()
        botArc.addArc(center: .zero, radius: r * 0.86, startAngle: -.pi * 0.75, endAngle: -.pi * 0.20, clockwise: false)
        ctx.setStrokeColor(NSColor(srgbRed: 1.0, green: 0.75, blue: 0.90, alpha: 0.36).cgColor)
        ctx.setLineWidth(max(1.8, r * 0.07))
        ctx.addPath(botArc)
        ctx.strokePath()

        // 3. 左上のプルッとした白いハイライト（メイン＆小ドット）
        ctx.saveGState()
        ctx.translateBy(x: -r * 0.38, y: r * 0.38)
        ctx.rotate(by: .pi * 0.22)
        ctx.setFillColor(NSColor(white: 1.0, alpha: 0.76).cgColor)
        ctx.fillEllipse(in: CGRect(x: -r * 0.20, y: -r * 0.10, width: r * 0.40, height: r * 0.20))
        ctx.restoreGState()

        ctx.setFillColor(NSColor(white: 1.0, alpha: 0.65).cgColor)
        let dotR = max(1.6, r * 0.065)
        ctx.fillEllipse(in: CGRect(x: -r * 0.16 - dotR, y: r * 0.58 - dotR, width: dotR * 2, height: dotR * 2))

        // 4. 右下のやわらかい反射ハイライト
        ctx.saveGState()
        ctx.translateBy(x: r * 0.42, y: -r * 0.40)
        ctx.rotate(by: .pi * 0.22)
        ctx.setFillColor(NSColor(srgbRed: 0.95, green: 1.0, blue: 0.85, alpha: 0.35).cgColor)
        ctx.fillEllipse(in: CGRect(x: -r * 0.14, y: -r * 0.06, width: r * 0.28, height: r * 0.12))
        ctx.restoreGState()

        ctx.restoreGState() // end clip

        // 5. シャボン玉の繊細な外周リム
        ctx.setStrokeColor(NSColor(white: 1.0, alpha: 0.62).cgColor)
        ctx.setLineWidth(max(1.2, r * 0.028))
        ctx.strokeEllipse(in: circleRect)

        ctx.restoreGState()
    }

    private func drawSpark(_ sp: BubblePopSpark, in ctx: CGContext) {
        let p = convertFromScreen(sp.position)
        let r = sp.radius * (0.4 + 0.6 * sp.life)
        let color = NSColor(calibratedHue: sp.hue, saturation: 0.45, brightness: 1.0, alpha: sp.life * 0.85)
        ctx.saveGState()
        ctx.setFillColor(color.cgColor)
        ctx.fillEllipse(in: CGRect(x: p.x - r, y: p.y - r, width: r * 2, height: r * 2))
        ctx.setStrokeColor(NSColor(white: 1.0, alpha: sp.life * 0.9).cgColor)
        ctx.setLineWidth(1.0)
        ctx.strokeEllipse(in: CGRect(x: p.x - r, y: p.y - r, width: r * 2, height: r * 2))
        ctx.restoreGState()
    }

    private func convertFromScreen(_ screenPt: CGPoint) -> CGPoint {
        guard let win = window else { return screenPt }
        return CGPoint(x: screenPt.x - win.frame.minX, y: screenPt.y - win.frame.minY)
    }
}

final class PlayPropsOverlayController {
    private let panel: CharacterPanel
    private let canvas: PlayPropsCanvasView
    private var isShown = false

    // シャボン玉などキャラの手前に重ねる前景パネル
    private let fgPanel: CharacterPanel
    private let fgCanvas: ForegroundBubbleCanvasView
    private var isFgShown = false

    init() {
        let screenFrame = NSScreen.main?.frame ?? NSRect(x: 0, y: 0, width: 1440, height: 900)
        panel = CharacterPanel(
            contentRect: screenFrame,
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

        canvas = PlayPropsCanvasView(frame: NSRect(origin: .zero, size: screenFrame.size))
        canvas.autoresizingMask = [.width, .height]
        panel.contentView = canvas

        fgPanel = CharacterPanel(
            contentRect: screenFrame,
            styleMask: [.borderless, .nonactivatingPanel],
            backing: .buffered,
            defer: false
        )
        fgPanel.isOpaque = false
        fgPanel.backgroundColor = .clear
        fgPanel.hasShadow = false
        fgPanel.ignoresMouseEvents = true
        fgPanel.level = .floating
        fgPanel.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .stationary]

        fgCanvas = ForegroundBubbleCanvasView(frame: NSRect(origin: .zero, size: screenFrame.size))
        fgCanvas.autoresizingMask = [.width, .height]
        fgPanel.contentView = fgCanvas
    }

    func update(
        screen: NSScreen,
        belowWindowNumber: Int,
        vines: [VineProp],
        stairs: StairsProp?,
        trampoline: TrampolineProp?,
        ball: BallProp?,
        bubbles: [SoapBubbleProp] = [],
        sparks: [BubblePopSpark] = []
    ) {
        let hasBack = !vines.isEmpty || stairs != nil || trampoline != nil || ball != nil
        if !hasBack {
            if isShown {
                isShown = false
                canvas.vines = []
                canvas.stairs = nil
                canvas.trampoline = nil
                canvas.ball = nil
                panel.orderOut(nil)
            }
        } else {
            if panel.frame != screen.frame {
                panel.setFrame(screen.frame, display: false)
            }
            canvas.vines = vines
            canvas.stairs = stairs
            canvas.trampoline = trampoline
            canvas.ball = ball
            canvas.needsDisplay = true

            if !isShown {
                isShown = true
                panel.order(.below, relativeTo: belowWindowNumber)
            }
        }

        let hasFront = !bubbles.isEmpty || !sparks.isEmpty
        if !hasFront {
            if isFgShown {
                isFgShown = false
                fgCanvas.bubbles = []
                fgCanvas.sparks = []
                fgPanel.orderOut(nil)
            }
        } else {
            if fgPanel.frame != screen.frame {
                fgPanel.setFrame(screen.frame, display: false)
            }
            fgCanvas.bubbles = bubbles
            fgCanvas.sparks = sparks
            fgCanvas.needsDisplay = true

            if !isFgShown {
                isFgShown = true
                fgPanel.order(.above, relativeTo: belowWindowNumber)
            }
        }
    }

    func hide() {
        if isShown {
            isShown = false
            canvas.vines = []
            canvas.stairs = nil
            canvas.trampoline = nil
            canvas.ball = nil
            panel.orderOut(nil)
        }
        if isFgShown {
            isFgShown = false
            fgCanvas.bubbles = []
            fgCanvas.sparks = []
            fgPanel.orderOut(nil)
        }
    }
}
