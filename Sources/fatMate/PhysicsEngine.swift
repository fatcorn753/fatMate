import AppKit

enum BehaviorMode: String, CaseIterable {
    case autonomous = "autonomous"
    case playful = "playful"
    case followCursor = "followCursor"
    case sit = "sit"
    case sleep = "sleep"

    var label: String {
        switch self {
        case .autonomous: return "じゆう（自律）"
        case .playful: return "わんぱく（あそぶ）"
        case .followCursor: return "カーソルおいかけ"
        case .sit: return "おすわり"
        case .sleep: return "おやすみ"
        }
    }
}

final class PhysicsEngine {
    let windowController: CharacterWindowController
    let perchMonitor: WindowPerchMonitor
    private let highlightController = PerchHighlightController()
    private let playfulDirector = PlayfulDirector()

    var mode: BehaviorMode = .autonomous {
        didSet {
            if mode == .playful {
                playfulDirector.startImmediately()
            } else {
                playfulDirector.reset()
            }
        }
    }
    var enableWindowPerch: Bool = true {
        didSet {
            if !enableWindowPerch && perchedWindowNumber != nil {
                perchedWindowNumber = nil
                isGrounded = false
            }
        }
    }

    // 外部モニタから渡される論理状態（例: working/idle/waiting/error/done + activity）
    var externalState: String = "relax"
    var externalActivity: String = "think"
    var onPositionUpdate: ((NSPoint) -> Void)?
    var pokeLinesProvider: (() -> [String])?

    var currentBottomCenter: NSPoint { position }

    private var timer: Timer?
    private var position: NSPoint = NSPoint(x: 420, y: 120) // bottomCenter
    private var velocity: CGVector = .zero
    private var isDragging = false
    private var isGrounded = true
    private var facingRight = true
    private var motion: String = "stand"

    // ウィンドウ上への着地状態
    private var perchedWindowNumber: Int?
    private var lastPerchOrigin: NSPoint = .zero

    // ドラッグ慣性計算用
    private var dragOffset: NSPoint = .zero
    private var lastDragPoint: NSPoint = .zero
    private var lastDragTime: TimeInterval = 0
    private var dragVelocity: CGVector = .zero

    // 自律行動タイマー
    private var nextDecisionTime: TimeInterval = 0
    private var walkTargetX: CGFloat?
    private var walkSpeed: CGFloat = 78

    // 物理定数
    private let gravity: CGFloat = -1650
    private let bounceThreshold: CGFloat = 340   // これ未満の着地速度ならバウンドせず静止
    private let bounceRestitution: CGFloat = 0.48
    private let dt: CGFloat = 1.0 / 60.0

    init(windowController: CharacterWindowController, perchMonitor: WindowPerchMonitor) {
        self.windowController = windowController
        self.perchMonitor = perchMonitor

        if let screen = NSScreen.main {
            let vf = screen.visibleFrame
            position = NSPoint(x: vf.midX, y: vf.minY)
        }
        windowController.setPosition(bottomCenter: position)
        scheduleNextDecision(delay: 1.5)
    }

    func start() {
        timer?.invalidate()
        timer = Timer.scheduledTimer(withTimeInterval: dt, repeats: true) { [weak self] _ in
            self?.tick()
        }
        if let timer {
            RunLoop.main.add(timer, forMode: .common)
        }
    }

    func stop() {
        timer?.invalidate()
        timer = nil
    }

    func resetToCenter() {
        perchedWindowNumber = nil
        isGrounded = false
        velocity = CGVector(dx: 0, dy: 180)
        if let screen = NSScreen.main {
            let vf = screen.visibleFrame
            position = NSPoint(x: vf.midX, y: vf.midY)
        }
        windowController.setPosition(bottomCenter: position)
        windowController.showBubble("ただいま！", tone: "normal", durationMs: 1800)
    }

    func hop(strength: CGFloat = 340) {
        guard !isDragging else { return }
        perchedWindowNumber = nil
        isGrounded = false
        velocity.dy = strength
    }

    // MARK: - ユーザー操作

    func beginDrag(at screenPoint: NSPoint) {
        playfulDirector.reset()
        isDragging = true
        isGrounded = false
        perchedWindowNumber = nil
        walkTargetX = nil
        velocity = .zero
        dragVelocity = .zero
        dragOffset = NSPoint(x: position.x - screenPoint.x, y: position.y - screenPoint.y)
        lastDragPoint = screenPoint
        lastDragTime = ProcessInfo.processInfo.systemUptime
        motion = "drag"
        syncVisuals(shy: false)
    }

    func updateDrag(at screenPoint: NSPoint) {
        guard isDragging else { return }
        let now = ProcessInfo.processInfo.systemUptime
        let elapsed = max(0.008, now - lastDragTime)
        let dx = (screenPoint.x - lastDragPoint.x) / elapsed
        let dy = (screenPoint.y - lastDragPoint.y) / elapsed
        dragVelocity = CGVector(
            dx: max(-950, min(950, dragVelocity.dx * 0.4 + dx * 0.6)),
            dy: max(-950, min(950, dragVelocity.dy * 0.4 + dy * 0.6))
        )
        lastDragPoint = screenPoint
        lastDragTime = now

        position = NSPoint(x: screenPoint.x + dragOffset.x, y: screenPoint.y + dragOffset.y)
        if abs(dx) > 30 {
            facingRight = dx > 0
        }
        windowController.setPosition(bottomCenter: position)

        // 着地可能なウィンドウ上端を白いラインでハイライト
        if enableWindowPerch, let candidate = perchMonitor.nearestSurfaceBelow(x: position.x, y: position.y) {
            highlightController.show(surface: candidate)
        } else {
            highlightController.hide()
        }
    }

    func endDrag(at screenPoint: NSPoint) {
        guard isDragging else { return }
        isDragging = false
        highlightController.hide()
        velocity = CGVector(dx: dragVelocity.dx * 0.55, dy: dragVelocity.dy * 0.45)
        motion = "fall"
        scheduleNextDecision(delay: 1.8)
    }

    func handlePoke() {
        let lines = pokeLinesProvider?() ?? ["わっ！", "なになに？", "くすぐったい〜", "いっしょにがんばろ！", "ぷにっ"]
        let msg = lines.randomElement() ?? "わっ！"
        windowController.triggerFx("poke", durationMs: 460)
        windowController.showBubble(msg, tone: "normal", durationMs: 2000)
        if isGrounded && mode != .sleep {
            hop(strength: 240)
        }
    }

    func handleDoubleClick() {
        let lines = ["えへへ ✨", "いい感じ！", "なでなで〜", "ひらめきそう！"]
        windowController.triggerFx("cheer", durationMs: 750)
        windowController.showBubble(lines.randomElement() ?? "えへへ ✨", tone: "normal", durationMs: 2200)
    }

    // MARK: - 60fps メインループ

    private func tick() {
        let now = ProcessInfo.processInfo.systemUptime
        let mouse = NSEvent.mouseLocation
        let screen = currentScreen()
        let vf = screen.visibleFrame
        let halfW: CGFloat = max(36, windowController.characterSize * 0.4)

        if isDragging {
            windowController.updateMousePassthrough(mouseScreenPoint: mouse, forceInteractive: true)
            updateEyes(mouse: mouse)
            syncVisuals(shy: false)
            return
        }

        // 0. わんぱくモードの遊びディレクター更新
        if mode == .playful {
            playfulDirector.tick(
                dt: dt,
                screen: screen,
                belowWindowNumber: windowController.panel.windowNumber,
                position: &position,
                velocity: &velocity,
                isGrounded: &isGrounded,
                facingRight: &facingRight,
                motion: &motion,
                windowController: windowController
            )
            if playfulDirector.isControllingCharacter {
                perchedWindowNumber = nil
                walkTargetX = nil
                windowController.setPosition(bottomCenter: position)
                windowController.updateMousePassthrough(mouseScreenPoint: mouse, forceInteractive: false)
                onPositionUpdate?(position)
                let shy = updateEyes(mouse: mouse)
                syncVisuals(shy: shy)
                return
            }
        }

        // 1. 乗っているウィンドウの追従確認
        if let winNum = perchedWindowNumber {
            if enableWindowPerch, let surface = perchMonitor.surface(for: winNum) {
                let dx = surface.minX - lastPerchOrigin.x
                position.x += dx
                position.y = surface.topY - 4
                lastPerchOrigin = NSPoint(x: surface.minX, y: surface.topY)

                // ウィンドウの端からはみ出たら落下
                if position.x < surface.minX - 10 || position.x > surface.maxX + 10 {
                    perchedWindowNumber = nil
                    isGrounded = false
                }
            } else {
                // ウィンドウが消えた・最小化された
                perchedWindowNumber = nil
                isGrounded = false
            }
        }

        // 2. 空中物理（重力＆着地判定）
        if !isGrounded {
            let prevY = position.y
            velocity.dy += gravity * dt
            position.x += velocity.dx * dt
            position.y += velocity.dy * dt
            velocity.dx *= 0.992

            // 左右の画面端で軽くバウンド
            if position.x < vf.minX + halfW {
                position.x = vf.minX + halfW
                velocity.dx = abs(velocity.dx) * 0.55
                facingRight = true
            } else if position.x > vf.maxX - halfW {
                position.x = vf.maxX - halfW
                velocity.dx = -abs(velocity.dx) * 0.55
                facingRight = false
            }

            // 落下中ならウィンドウの上に着地できるかチェック
            if enableWindowPerch && velocity.dy <= 0,
               let surface = perchMonitor.landingSurface(x: position.x, prevY: prevY, nextY: position.y) {
                let impactSpeed = abs(velocity.dy)
                position.y = surface.topY - 4
                windowController.triggerFx("land", durationMs: 320)

                if impactSpeed >= bounceThreshold {
                    velocity.dy = min(impactSpeed * bounceRestitution, 780)
                    velocity.dx *= 0.72
                    perchedWindowNumber = nil
                    isGrounded = false
                    motion = "fall"
                } else {
                    velocity = .zero
                    isGrounded = true
                    perchedWindowNumber = surface.windowNumber
                    lastPerchOrigin = NSPoint(x: surface.minX, y: surface.topY)
                    motion = "sit"
                }
            } else if position.y <= vf.minY {
                // 画面下端（Dockの上）に着地 or バウンド
                let impactSpeed = abs(velocity.dy)
                position.y = vf.minY
                windowController.triggerFx("land", durationMs: 320)

                if impactSpeed >= bounceThreshold {
                    velocity.dy = min(impactSpeed * bounceRestitution, 780)
                    velocity.dx *= 0.72
                    perchedWindowNumber = nil
                    isGrounded = false
                    motion = "fall"
                } else {
                    velocity = .zero
                    isGrounded = true
                    perchedWindowNumber = nil
                    motion = "stand"
                }
            } else {
                motion = "fall"
            }
        } else {
            // 3. 接地中の行動（モード別）
            updateGroundedBehavior(now: now, mouse: mouse, vf: vf, halfW: halfW)
        }

        windowController.setPosition(bottomCenter: position)
        windowController.updateMousePassthrough(mouseScreenPoint: mouse, forceInteractive: false)
        onPositionUpdate?(position)
        let shy = updateEyes(mouse: mouse)
        syncVisuals(shy: shy)
    }

    private func updateGroundedBehavior(now: TimeInterval, mouse: NSPoint, vf: NSRect, halfW: CGFloat) {
        let boundsMinX: CGFloat
        let boundsMaxX: CGFloat
        if let winNum = perchedWindowNumber, let s = perchMonitor.surface(for: winNum) {
            boundsMinX = max(vf.minX + halfW, s.minX + 12)
            boundsMaxX = min(vf.maxX - halfW, s.maxX - 12)
        } else {
            boundsMinX = vf.minX + halfW
            boundsMaxX = vf.maxX - halfW
        }

        switch mode {
        case .sleep:
            walkTargetX = nil
            motion = perchedWindowNumber != nil ? "sit" : "stand"

        case .sit:
            walkTargetX = nil
            motion = "sit"

        case .followCursor:
            let dx = mouse.x - position.x
            let dist = abs(dx)
            if dist > 64 {
                let speed: CGFloat = dist > 260 ? 170 : 105
                let step = (dx > 0 ? 1 : -1) * min(dist - 40, speed * dt)
                let nextX = max(boundsMinX, min(boundsMaxX, position.x + step))
                if abs(nextX - position.x) > 0.2 {
                    position.x = nextX
                    facingRight = dx > 0
                    motion = "walk"
                } else {
                    motion = perchedWindowNumber != nil ? "sit" : "stand"
                }
            } else {
                motion = perchedWindowNumber != nil ? "sit" : "stand"
            }

        case .autonomous, .playful:
            // Claude Code がエラー・承認待ちのときは落ち着いてその場で呼ぶ
            if externalState == "error" || externalState == "waiting" || externalState == "question" {
                walkTargetX = nil
                motion = perchedWindowNumber != nil ? "sit" : "stand"
                return
            }

            if let target = walkTargetX {
                let dx = target - position.x
                if abs(dx) <= 4 {
                    walkTargetX = nil
                    motion = perchedWindowNumber != nil ? "sit" : "stand"
                    scheduleNextDecision(delay: Double.random(in: 3.0...7.5))
                } else {
                    let step = (dx > 0 ? 1 : -1) * min(abs(dx), walkSpeed * dt)
                    position.x = max(boundsMinX, min(boundsMaxX, position.x + step))
                    facingRight = dx > 0
                    motion = "walk"
                }
            } else {
                motion = perchedWindowNumber != nil ? "sit" : "stand"
                if now >= nextDecisionTime {
                    decideNextAutonomousAction(mouse: mouse, minX: boundsMinX, maxX: boundsMaxX)
                }
            }
        }
    }

    private func decideNextAutonomousAction(mouse: NSPoint, minX: CGFloat, maxX: CGFloat) {
        // 居眠り中はあまり動かない
        if externalState == "idle" {
            scheduleNextDecision(delay: Double.random(in: 6.0...12.0))
            return
        }

        let roll = Double.random(in: 0..<1)
        let jumpChance = (perchedWindowNumber == nil) ? 0.32 : 0.14
        if roll < jumpChance && enableWindowPerch,
           let jump = perchMonitor.jumpCandidate(from: position.x, y: position.y, excludeWindow: perchedWindowNumber) {
            // 近くのウィンドウ上端へ放物線ジャンプで飛び乗る（画面上端に収まるよう調整）
            let g = abs(gravity)
            let screenTop = currentScreen().visibleFrame.maxY - 20
            let clearance = max(24, min(52, screenTop - jump.surface.topY))
            let rise = max(60, (jump.surface.topY + clearance) - position.y)
            let vy = sqrt(2 * g * rise)
            let tUp = vy / g
            let tDown = sqrt(2 * clearance / g)
            let totalT = max(0.25, tUp + tDown)
            let vx = max(-520, min(520, (jump.targetX - position.x) / totalT))

            perchedWindowNumber = nil
            isGrounded = false
            facingRight = vx >= 0
            velocity = CGVector(dx: vx, dy: vy)
            motion = "fall"
            scheduleNextDecision(delay: Double.random(in: 4.5...9.0))
        } else if roll < 0.60 && (maxX - minX) > 90 {
            // ランダムな場所へトコトコ散歩
            let delta = CGFloat.random(in: -220...220)
            let candidate = max(minX, min(maxX, position.x + delta))
            if abs(candidate - position.x) > 35 {
                walkTargetX = candidate
                walkSpeed = CGFloat.random(in: 64...98)
            } else {
                scheduleNextDecision(delay: Double.random(in: 2.5...5.0))
            }
        } else if roll < 0.70 && (maxX - minX) > 90 {
            // たまにカーソルの方へちょっと歩み寄る
            let clamped = max(minX, min(maxX, mouse.x + CGFloat.random(in: -70...70)))
            if abs(clamped - position.x) > 45 {
                walkTargetX = clamped
                walkSpeed = 88
            } else {
                scheduleNextDecision(delay: Double.random(in: 3.0...6.0))
            }
        } else if roll < 0.80 && perchedWindowNumber != nil {
            // たまにウィンドウの上からぴょんと飛び降りる
            perchedWindowNumber = nil
            isGrounded = false
            velocity = CGVector(dx: facingRight ? 90 : -90, dy: 240)
            scheduleNextDecision(delay: Double.random(in: 4.0...8.0))
        } else {
            // その場で作業を見守る・休憩
            scheduleNextDecision(delay: Double.random(in: 3.5...8.0))
        }
    }

    private func scheduleNextDecision(delay: TimeInterval) {
        nextDecisionTime = ProcessInfo.processInfo.systemUptime + delay
    }

    @discardableResult
    private func updateEyes(mouse: NSPoint) -> Bool {
        let center = windowController.characterCenterOnScreen
        let dx = mouse.x - center.x
        let dy = center.y - mouse.y // SVG は下向きが +Y
        let dist = hypot(dx, dy)
        let maxShift: CGFloat = 2.6

        if dist < 1 {
            windowController.setEye(dx: 0, dy: 0)
            return true
        }
        let scale = min(1.0, dist / 160.0) * maxShift
        let ex = (dx / dist) * scale
        let ey = (dy / dist) * scale
        windowController.setEye(dx: ex, dy: ey)
        return dist < 78 && !isDragging && mode != .sleep
    }

    private func syncVisuals(shy: Bool) {
        let effectiveState: String
        if mode == .sleep {
            effectiveState = "idle"
        } else {
            effectiveState = externalState
        }
        windowController.setState(
            state: effectiveState,
            activity: externalActivity,
            motion: motion,
            facing: facingRight ? "right" : "left",
            shy: shy
        )
    }

    private func currentScreen() -> NSScreen {
        if let hit = NSScreen.screens.first(where: { $0.frame.contains(position) }) {
            return hit
        }
        return NSScreen.main ?? NSScreen.screens[0]
    }
}
