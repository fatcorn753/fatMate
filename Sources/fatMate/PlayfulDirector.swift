import AppKit

/// 「わんぱく（活発）モード」の遊び道具とアクションを演出するディレクター
final class PlayfulDirector {
    private struct VineState {
        var phase: VinePhase
        var activeIndex: Int
        var swingsDone: Int
        var direction: Int
        var timer: TimeInterval
        var flightDuration: TimeInterval
        var roundsLeft: Int        // >0 なら端で壁キックして折り返しターザン！
        var extraSwing: Bool       // true なら1回後ろへ折り返してから次の前振りで飛ぶ
        var swungBack: Bool        // 後ろへ振れたかどうかの記録
    }

    private enum Routine {
        case idle(waitUntil: TimeInterval)
        case vines(VineState)
        case stairs(phase: StairsPhase, currentStep: Int, timer: TimeInterval)
        case trampoline(phase: TrampolinePhase, bouncesDone: Int, timer: TimeInterval)
        case ball(kicksDone: Int, timer: TimeInterval)
        case bubble(phase: BubblePhase, timer: TimeInterval, driftDir: CGFloat)
    }

    private enum VinePhase {
        case growing, approach, swinging, flyingToNext, flyingToWall, wallCling, retracting
    }
    private enum StairsPhase { case appearing, approach, climbing, leap, fading }
    private enum TrampolinePhase { case appearing, approach, bouncing, fading }
    private enum BubblePhase { case blowing, entering, floating }

    private let overlay = PlayPropsOverlayController()
    private var routine: Routine = .idle(waitUntil: 0)
    private var lastActivityKind: Int = -1

    private var vines: [VineProp] = []
    private var stairs: StairsProp?
    private var trampoline: TrampolineProp?
    private var ball: BallProp?
    private var bubbles: [SoapBubbleProp] = []
    private var sparks: [BubblePopSpark] = []

    var enableVines = true {
        didSet {
            if !enableVines, case .vines = routine { reset() }
        }
    }
    var enableStairs = true {
        didSet {
            if !enableStairs, case .stairs = routine { reset() }
        }
    }
    var enableTrampoline = true {
        didSet {
            if !enableTrampoline, case .trampoline = routine { reset() }
        }
    }
    var enableBall = true {
        didSet {
            if !enableBall, case .ball = routine { reset() }
        }
    }
    var enableBubble = true {
        didSet {
            if !enableBubble, case .bubble = routine { reset() }
        }
    }

    var isControllingCharacter: Bool {
        switch routine {
        case .idle: return false
        case .vines(let vs): return vs.phase != .retracting
        case .stairs(let phase, _, _): return phase != .fading
        case .trampoline(let phase, _, _): return phase != .fading
        case .ball: return true
        case .bubble: return true
        }
    }

    func reset() {
        routine = .idle(waitUntil: ProcessInfo.processInfo.systemUptime + 1.2)
        vines = []
        stairs = nil
        trampoline = nil
        ball = nil
        bubbles = []
        sparks = []
        overlay.hide()
    }

    func startImmediately() {
        routine = .idle(waitUntil: ProcessInfo.processInfo.systemUptime + 0.4)
    }

    /// 60fps ごとに PhysicsEngine から呼ばれる
    func tick(
        dt: CGFloat,
        screen: NSScreen,
        belowWindowNumber: Int,
        position: inout NSPoint,
        velocity: inout CGVector,
        isGrounded: inout Bool,
        facingRight: inout Bool,
        motion: inout String,
        windowController: CharacterWindowController
    ) {
        let now = ProcessInfo.processInfo.systemUptime
        let vf = screen.visibleFrame

        // 補助アニメーション更新（ツタのゆらぎ・トランポリン戻り・ボール物理）
        updateAmbientProps(dt: dt, vf: vf)

        switch routine {
        case .idle(let waitUntil):
            if now >= waitUntil && isGrounded {
                pickNextRoutine(vf: vf, charX: position.x, windowController: windowController)
            }

        case .vines(let vs):
            tickVines(
                state: vs,
                dt: dt, vf: vf, position: &position, velocity: &velocity,
                isGrounded: &isGrounded, facingRight: &facingRight, motion: &motion,
                windowController: windowController
            )

        case .stairs(let phase, let step, let timer):
            tickStairs(
                phase: phase, currentStep: step, timer: timer,
                dt: dt, vf: vf, position: &position, velocity: &velocity,
                isGrounded: &isGrounded, facingRight: &facingRight, motion: &motion,
                windowController: windowController
            )

        case .trampoline(let phase, let bounces, let timer):
            tickTrampoline(
                phase: phase, bouncesDone: bounces, timer: timer,
                dt: dt, vf: vf, position: &position, velocity: &velocity,
                isGrounded: &isGrounded, facingRight: &facingRight, motion: &motion,
                windowController: windowController
            )

        case .ball(let kicks, let timer):
            tickBall(
                kicksDone: kicks, timer: timer,
                dt: dt, vf: vf, position: &position, velocity: &velocity,
                isGrounded: &isGrounded, facingRight: &facingRight, motion: &motion,
                windowController: windowController
            )

        case .bubble(let phase, let timer, let driftDir):
            tickBubble(
                phase: phase, timer: timer, driftDir: driftDir,
                dt: dt, vf: vf, position: &position, velocity: &velocity,
                isGrounded: &isGrounded, facingRight: &facingRight, motion: &motion,
                windowController: windowController
            )
        }

        overlay.update(
            screen: screen,
            belowWindowNumber: belowWindowNumber,
            vines: vines,
            stairs: stairs,
            trampoline: trampoline,
            ball: ball,
            bubbles: bubbles,
            sparks: sparks
        )
    }

    // MARK: - 次の遊びを選ぶ

    private func pickNextRoutine(vf: NSRect, charX: CGFloat, windowController: CharacterWindowController) {
        var enabled: [Int] = []
        if enableVines { enabled.append(contentsOf: [0, 0]) } // ツタを少し出やすく
        if enableStairs { enabled.append(1) }
        if enableTrampoline { enabled.append(2) }
        if enableBall { enabled.append(3) }
        if enableBubble { enabled.append(contentsOf: [4, 4]) } // シャボン玉も出やすく

        guard !enabled.isEmpty else {
            routine = .idle(waitUntil: ProcessInfo.processInfo.systemUptime + 3.0)
            return
        }

        // 複数種類が有効なときだけ連続回避
        let distinctCount = Set(enabled).count
        let pool = distinctCount > 1 ? enabled.filter { $0 != lastActivityKind } : enabled
        let choice = pool.randomElement() ?? enabled[0]
        lastActivityKind = choice

        switch choice {
        case 0:
            // 上からツタが 2〜4 本、毎回ちがうレイアウトで降ってくる！
            let topY = vf.maxY
            let span = vf.width
            let count = [3, 3, 4, 2].randomElement() ?? 3
            let layout = Int.random(in: 0..<3) // 0: ジグザグ, 1: 階段状に高く, 2: ランダム
            let baseLen = min(vf.height * 0.54, 420)
            let margin = span * 0.22
            let usable = max(200, span - margin * 2)

            vines = (0..<count).map { idx in
                let ratio = count == 1 ? 0.5 : CGFloat(idx) / CGFloat(count - 1)
                let jitter = CGFloat.random(in: -22...22)
                let x = vf.minX + margin + usable * ratio + jitter
                let len: CGFloat
                switch layout {
                case 0:
                    len = baseLen + (idx % 2 == 0 ? 35 : -55)
                case 1:
                    len = baseLen + 45 - CGFloat(idx) * 38
                default:
                    len = baseLen + CGFloat.random(in: -75...50)
                }
                return VineProp(
                    anchor: CGPoint(x: x, y: topY),
                    targetLength: max(180, min(vf.height * 0.66, len)),
                    grow: 0,
                    angle: CGFloat.random(in: -0.10...0.10),
                    angularVel: 0
                )
            }

            let startIdx = charX < vf.midX ? 0 : (count - 1)
            let dir = startIdx == 0 ? 1 : -1
            let wallKickRounds = Double.random(in: 0..<1) < 0.65 ? 1 : 0
            routine = .vines(VineState(
                phase: .growing,
                activeIndex: startIdx,
                swingsDone: 0,
                direction: dir,
                timer: 0,
                flightDuration: 0.5,
                roundsLeft: wallKickRounds,
                extraSwing: Bool.random(),
                swungBack: false
            ))
            let lines = ["わーい！ツタだー！", "ターザンするよー！", "ツタあそび！"]
            windowController.showBubble(lines.randomElement() ?? "わーい！ツタだー！", tone: "normal", durationMs: 2000)

        case 1:
            // ミニ階段が出現！
            let facingRight = charX < vf.midX
            let baseX: CGFloat = facingRight
                ? max(vf.minX + 70, min(vf.maxX - 300, charX + 40))
                : min(vf.maxX - 70, max(vf.minX + 300, charX - 40))
            stairs = StairsProp(baseX: baseX, baseY: vf.minY, steps: 5, stepWidth: 46, stepHeight: 34, facingRight: facingRight, alpha: 0)
            routine = .stairs(phase: .appearing, currentStep: 0, timer: 0)
            windowController.showBubble("かいだん登るよ！", tone: "normal", durationMs: 2000)

        case 2:
            // トランポリンが出現！
            let tx = max(vf.minX + 120, min(vf.maxX - 120, charX + CGFloat.random(in: -160...160)))
            trampoline = TrampolineProp(centerX: tx, bottomY: vf.minY, alpha: 0)
            routine = .trampoline(phase: .appearing, bouncesDone: 0, timer: 0)
            windowController.showBubble("ぴょんぴょんする〜！", tone: "normal", durationMs: 2000)

        case 3:
            // ボール遊び！
            let bx = max(vf.minX + 100, min(vf.maxX - 100, charX + (charX < vf.midX ? 180 : -180)))
            ball = BallProp(
                position: CGPoint(x: bx, y: vf.minY + 260),
                velocity: CGVector(dx: charX < bx ? -90 : 90, dy: 0),
                alpha: 1
            )
            routine = .ball(kicksDone: 0, timer: 0)
            windowController.showBubble("ボールあそび！", tone: "normal", durationMs: 2000)

        default:
            // シャボン玉づくり！
            let driftDir: CGFloat = charX < vf.midX ? 1 : -1
            let spawnX = charX + driftDir * 36
            let spawnY = vf.minY + 46
            bubbles.removeAll(where: { $0.isRideable })
            bubbles.append(SoapBubbleProp(
                position: CGPoint(x: spawnX, y: spawnY),
                velocity: .zero,
                radius: 8,
                phase: 0,
                wobble: 1.0,
                alpha: 1.0,
                isRideable: true
            ))
            routine = .bubble(phase: .blowing, timer: 0, driftDir: driftDir)
            windowController.showBubble("ふーっ…🫧", tone: "normal", durationMs: 2000)
        }
    }

    // MARK: - 1. ツタ・ターザン

    private func tickVines(
        state: VineState,
        dt: CGFloat, vf: NSRect,
        position: inout NSPoint, velocity: inout CGVector,
        isGrounded: inout Bool, facingRight: inout Bool, motion: inout String,
        windowController: CharacterWindowController
    ) {
        var vs = state
        vs.timer += Double(dt)
        let vineGravity: CGFloat = 1450

        switch vs.phase {
        case .growing:
            var allGrown = true
            for i in vines.indices {
                vines[i].grow = min(1.0, vines[i].grow + dt * 1.9)
                if vines[i].grow < 1.0 { allGrown = false }
            }
            if allGrown {
                vs.phase = .approach
                vs.timer = 0
            }
            routine = .vines(vs)

        case .approach:
            guard vines.indices.contains(vs.activeIndex) else { finishPlay(); return }
            let tip = vines[vs.activeIndex].tipPoint
            let targetX = tip.x - CGFloat(vs.direction) * 95
            let dx = targetX - position.x
            if abs(dx) > 14 && vs.timer < 2.2 {
                let speed: CGFloat = 185
                position.x += (dx > 0 ? 1 : -1) * min(abs(dx), speed * dt)
                facingRight = dx > 0
                motion = "walk"
                routine = .vines(vs)
            } else {
                isGrounded = false
                let targetPos = CGPoint(x: tip.x, y: tip.y - 44)
                let (vel, dur) = parabolicJump(from: position, to: targetPos, gravity: vineGravity, speedDiv: 560)
                velocity = vel
                facingRight = vs.direction > 0
                motion = "fall"
                vs.phase = .flyingToNext
                vs.timer = 0
                vs.flightDuration = dur
                routine = .vines(vs)
            }

        case .flyingToNext:
            guard vines.indices.contains(vs.activeIndex) else { finishPlay(); return }
            let tip = vines[vs.activeIndex].tipPoint
            let targetPos = CGPoint(x: tip.x, y: tip.y - 44)

            velocity.dy -= vineGravity * dt
            position.x += velocity.dx * dt
            position.y += velocity.dy * dt
            let remaining = vs.flightDuration - vs.timer
            if remaining < 0.12 && remaining > 0 {
                let blend = CGFloat(1.0 - remaining / 0.12) * 0.25
                position.x += (targetPos.x - position.x) * blend
                position.y += (targetPos.y - position.y) * blend
            }
            motion = "fall"

            let dist = hypot(position.x - targetPos.x, position.y - targetPos.y)
            if vs.timer >= vs.flightDuration || (vs.timer > 0.18 && dist < 16) {
                // ワープせず今のツタの角度のままキャッチし、飛び込んだ横速度をそのまま振り子角速度へ変換
                let len = max(120, vines[vs.activeIndex].currentLength)
                let injectedAngVel = (velocity.dx / len) * 1.15
                let minSwingVel: CGFloat = 1.95
                let signedVel = abs(injectedAngVel) >= minSwingVel
                    ? injectedAngVel
                    : CGFloat(vs.direction) * minSwingVel
                vines[vs.activeIndex].angularVel = max(-3.3, min(3.3, signedVel))
                position = targetPos
                windowController.triggerFx("poke", durationMs: 260)
                if vs.swingsDone == 0 {
                    windowController.showBubble("あーああー！", tone: "normal", durationMs: 1600)
                }
                vs.phase = .swinging
                vs.timer = 0
                vs.extraSwing = Bool.random()
                vs.swungBack = false
                routine = .vines(vs)
            } else {
                routine = .vines(vs)
            }

        case .swinging:
            guard vines.indices.contains(vs.activeIndex) else { finishPlay(); return }
            let len = max(120, vines[vs.activeIndex].currentLength)
            let acc = -(2200.0 / len) * sin(vines[vs.activeIndex].angle)
            vines[vs.activeIndex].angularVel += acc * dt

            // 最下点付近で進行方向へ振れているときに少しだけブランコを漕ぐ（失速防止）
            let angleInDir = vines[vs.activeIndex].angle * CGFloat(vs.direction)
            let velInDir = vines[vs.activeIndex].angularVel * CGFloat(vs.direction)
            if abs(vines[vs.activeIndex].angle) < 0.25 && velInDir > 0 && abs(vines[vs.activeIndex].angularVel) < 2.8 {
                vines[vs.activeIndex].angularVel += CGFloat(vs.direction) * 2.4 * dt
            }
            vines[vs.activeIndex].angularVel *= 0.997
            vines[vs.activeIndex].angle += vines[vs.activeIndex].angularVel * dt

            // 後ろ方向へ振れたことを記録（2回目スイング用）
            if angleInDir < -0.18 {
                vs.swungBack = true
            }

            let tip = vines[vs.activeIndex].tipPoint
            position = NSPoint(x: tip.x, y: tip.y - 44)
            isGrounded = false
            facingRight = vines[vs.activeIndex].angularVel >= 0
            motion = "drag"

            // 必ず「進行方向へ勢いよく前へ振り上がっている瞬間」にだけリリースする！
            let forwardMomentum = angleInDir > 0.30 && velInDir > 0.45
            let readyToRelease: Bool
            if vs.extraSwing {
                readyToRelease = vs.swungBack && forwardMomentum
            } else {
                readyToRelease = vs.timer > 0.20 && forwardMomentum
            }

            if readyToRelease {
                // たまに 1 本飛ばしのスーパーアクロバット！
                let skipTwo = vs.activeIndex + vs.direction * 2
                let step = (vines.indices.contains(skipTwo) && Double.random(in: 0..<1) < 0.22) ? 2 : 1
                let nextIdx = vs.activeIndex + vs.direction * step

                if vines.indices.contains(nextIdx) {
                    let nextTip = vines[nextIdx].tipPoint
                    let targetPos = CGPoint(x: nextTip.x, y: nextTip.y - 44)
                    let (vel, dur) = parabolicJump(from: position, to: targetPos, gravity: vineGravity, speedDiv: step == 2 ? 720 : 620)
                    velocity = vel
                    motion = "fall"
                    if step == 2 {
                        windowController.showBubble("だーいジャンプ！", tone: "normal", durationMs: 1400)
                    }
                    vs.phase = .flyingToNext
                    vs.activeIndex = nextIdx
                    vs.swingsDone += 1
                    vs.timer = 0
                    vs.flightDuration = dur
                    routine = .vines(vs)
                } else if vs.roundsLeft > 0 {
                    // 壁キック折り返しへ！画面端の壁めがけて飛び出す！
                    let wallX = vs.direction > 0 ? (vf.maxX - 38) : (vf.minX + 38)
                    let wallY = max(vf.minY + 140, min(vf.maxY - 120, position.y + 40))
                    let (vel, dur) = parabolicJump(from: position, to: CGPoint(x: wallX, y: wallY), gravity: vineGravity, speedDiv: 680)
                    velocity = vel
                    motion = "fall"
                    vs.phase = .flyingToWall
                    vs.timer = 0
                    vs.flightDuration = dur
                    routine = .vines(vs)
                } else {
                    // フィニッシュ！スイングの接線速度で気持ちよく大ジャンプ着地！
                    let tangentialVx = cos(vines[vs.activeIndex].angle) * vines[vs.activeIndex].angularVel * len
                    velocity = CGVector(
                        dx: max(-380, min(380, tangentialVx * 0.78 + CGFloat(vs.direction) * 130)),
                        dy: 480
                    )
                    motion = "fall"
                    windowController.triggerFx("cheer", durationMs: 750)
                    windowController.showBubble("やっほー！✨", tone: "normal", durationMs: 2000)
                    vs.phase = .retracting
                    vs.swingsDone += 1
                    vs.timer = 0
                    routine = .vines(vs)
                }
            } else {
                routine = .vines(vs)
            }

        case .flyingToWall:
            velocity.dy -= vineGravity * dt
            position.x += velocity.dx * dt
            position.y += velocity.dy * dt
            motion = "fall"

            let wallX = vs.direction > 0 ? (vf.maxX - 38) : (vf.minX + 38)
            let hitWall = (vs.direction > 0 && position.x >= wallX) || (vs.direction < 0 && position.x <= wallX)
            if hitWall || vs.timer >= vs.flightDuration {
                position.x = wallX
                velocity = .zero
                // 壁にペタッと張り付いて一瞬溜める
                facingRight = vs.direction < 0
                motion = "sit"
                windowController.triggerFx("land", durationMs: 220)
                vs.phase = .wallCling
                vs.timer = 0
                routine = .vines(vs)
            } else {
                routine = .vines(vs)
            }

        case .wallCling:
            motion = "sit"
            if vs.timer >= 0.22 {
                // 壁キック！逆方向へ蹴り返して、必ず画面内側にあるツタへ飛び乗る
                vs.direction = -vs.direction
                vs.roundsLeft -= 1

                let innerIdx = vs.activeIndex + vs.direction
                let returnIdx: Int
                if vines.indices.contains(innerIdx) {
                    returnIdx = innerIdx
                } else {
                    returnIdx = max(0, min(vines.count - 1, vs.activeIndex))
                }

                // 狙うツタがまだ壁側に傾いていれば自然な内側角度に収める
                let tip = vines[returnIdx].tipPoint
                let safeTargetX = vs.direction > 0
                    ? max(position.x + 120, tip.x)
                    : min(position.x - 120, tip.x)
                let targetPos = CGPoint(x: safeTargetX, y: tip.y - 44)
                let (vel, dur) = parabolicJump(from: position, to: targetPos, gravity: vineGravity, speedDiv: 680)
                velocity = vel
                facingRight = vs.direction > 0
                motion = "fall"
                windowController.triggerFx("poke", durationMs: 320)
                windowController.showBubble("かべキック！⚡", tone: "normal", durationMs: 1600)

                vs.phase = .flyingToNext
                vs.activeIndex = returnIdx
                vs.timer = 0
                vs.flightDuration = dur
                routine = .vines(vs)
            } else {
                routine = .vines(vs)
            }

        case .retracting:
            var anyLeft = false
            for i in vines.indices {
                vines[i].grow = max(0, vines[i].grow - dt * 1.4)
                if vines[i].grow > 0.01 { anyLeft = true }
            }
            if !anyLeft {
                vines = []
                finishPlay()
            } else {
                routine = .vines(vs)
            }
        }
    }

    private func parabolicJump(from start: CGPoint, to target: CGPoint, gravity: CGFloat, speedDiv: CGFloat) -> (CGVector, TimeInterval) {
        let dist = hypot(target.x - start.x, target.y - start.y)
        let dur = max(0.34, min(0.58, Double(dist / speedDiv)))
        let t = CGFloat(dur)
        let vx = (target.x - start.x) / t
        let vy = (target.y - start.y + 0.5 * gravity * t * t) / t
        return (CGVector(dx: vx, dy: vy), dur)
    }

    // MARK: - 2. ミニ階段あそび

    private func tickStairs(
        phase: StairsPhase, currentStep: Int, timer: TimeInterval,
        dt: CGFloat, vf: NSRect,
        position: inout NSPoint, velocity: inout CGVector,
        isGrounded: inout Bool, facingRight: inout Bool, motion: inout String,
        windowController: CharacterWindowController
    ) {
        guard var s = stairs else { finishPlay(); return }
        let nextTimer = timer + Double(dt)

        switch phase {
        case .appearing:
            s.alpha = min(1.0, s.alpha + dt * 3.0)
            stairs = s
            if s.alpha >= 1.0 {
                routine = .stairs(phase: .approach, currentStep: 0, timer: 0)
            } else {
                routine = .stairs(phase: .appearing, currentStep: 0, timer: nextTimer)
            }

        case .approach:
            let entryX = s.baseX - (s.facingRight ? 28 : -28)
            let dx = entryX - position.x
            if abs(dx) > 8 && nextTimer < 2.5 {
                position.x += (dx > 0 ? 1 : -1) * min(abs(dx), 145 * dt)
                facingRight = dx > 0
                motion = "walk"
                routine = .stairs(phase: .approach, currentStep: 0, timer: nextTimer)
            } else {
                facingRight = s.facingRight
                routine = .stairs(phase: .climbing, currentStep: 0, timer: 0)
            }

        case .climbing:
            let target = s.stepTopCenter(currentStep)
            let dur: TimeInterval = 0.28
            let u = CGFloat(min(1.0, nextTimer / dur))
            let prevPos = currentStep == 0
                ? CGPoint(x: s.baseX - (s.facingRight ? 20 : -20), y: s.baseY)
                : s.stepTopCenter(currentStep - 1)

            position.x = prevPos.x + (target.x - prevPos.x) * u
            position.y = prevPos.y + (target.y - prevPos.y) * u + sin(u * .pi) * 20
            facingRight = s.facingRight
            isGrounded = false
            motion = "walk"

            if u >= 1.0 {
                position = target
                windowController.triggerFx("land", durationMs: 180)
                if currentStep + 1 < s.steps {
                    routine = .stairs(phase: .climbing, currentStep: currentStep + 1, timer: 0)
                } else {
                    // 頂上に到着！少し間を置いて大ジャンプ！
                    routine = .stairs(phase: .leap, currentStep: currentStep, timer: 0)
                    windowController.showBubble("とぶよー！", tone: "normal", durationMs: 1600)
                }
            } else {
                routine = .stairs(phase: .climbing, currentStep: currentStep, timer: nextTimer)
            }

        case .leap:
            motion = "stand"
            if nextTimer >= 0.45 {
                let dir: CGFloat = s.facingRight ? 1 : -1
                velocity = CGVector(dx: dir * 210, dy: 520)
                isGrounded = false
                motion = "fall"
                windowController.triggerFx("cheer", durationMs: 700)
                routine = .stairs(phase: .fading, currentStep: currentStep, timer: 0)
            } else {
                routine = .stairs(phase: .leap, currentStep: currentStep, timer: nextTimer)
            }

        case .fading:
            s.alpha = max(0, s.alpha - dt * 1.4)
            stairs = s
            if s.alpha <= 0.01 {
                stairs = nil
                finishPlay()
            } else {
                routine = .stairs(phase: .fading, currentStep: currentStep, timer: nextTimer)
            }
        }
    }

    // MARK: - 3. トランポリン連続ジャンプ

    private func tickTrampoline(
        phase: TrampolinePhase, bouncesDone: Int, timer: TimeInterval,
        dt: CGFloat, vf: NSRect,
        position: inout NSPoint, velocity: inout CGVector,
        isGrounded: inout Bool, facingRight: inout Bool, motion: inout String,
        windowController: CharacterWindowController
    ) {
        guard var t = trampoline else { finishPlay(); return }
        let nextTimer = timer + Double(dt)

        switch phase {
        case .appearing:
            t.alpha = min(1.0, t.alpha + dt * 3.0)
            trampoline = t
            if t.alpha >= 1.0 {
                routine = .trampoline(phase: .approach, bouncesDone: 0, timer: 0)
            } else {
                routine = .trampoline(phase: .appearing, bouncesDone: 0, timer: nextTimer)
            }

        case .approach:
            let dx = t.centerX - position.x
            if abs(dx) > 10 && nextTimer < 2.5 {
                position.x += (dx > 0 ? 1 : -1) * min(abs(dx), 155 * dt)
                facingRight = dx > 0
                motion = "walk"
                routine = .trampoline(phase: .approach, bouncesDone: 0, timer: nextTimer)
            } else {
                position.x = t.centerX
                position.y = t.topY
                isGrounded = false
                velocity = CGVector(dx: 0, dy: 520)
                t.depress = 14
                trampoline = t
                windowController.triggerFx("land", durationMs: 250)
                routine = .trampoline(phase: .bouncing, bouncesDone: 1, timer: 0)
            }

        case .bouncing:
            velocity.dy -= 1650 * dt
            position.x += velocity.dx * dt
            position.y += velocity.dy * dt
            motion = "fall"

            if velocity.dy < 0 && position.y <= t.topY {
                position.y = t.topY
                t.depress = 14
                trampoline = t
                windowController.triggerFx("land", durationMs: 260)

                if bouncesDone < 3 {
                    let power: CGFloat = bouncesDone == 1 ? 680 : 820
                    velocity = CGVector(dx: 0, dy: power)
                    if bouncesDone == 2 {
                        windowController.triggerFx("cheer", durationMs: 800)
                        windowController.showBubble("たかーい！✨", tone: "normal", durationMs: 1800)
                    }
                    routine = .trampoline(phase: .bouncing, bouncesDone: bouncesDone + 1, timer: 0)
                } else {
                    // 最後は横へ飛び降りてバウンド着地！
                    velocity = CGVector(dx: facingRight ? 160 : -160, dy: 340)
                    routine = .trampoline(phase: .fading, bouncesDone: bouncesDone, timer: 0)
                }
            } else {
                routine = .trampoline(phase: .bouncing, bouncesDone: bouncesDone, timer: nextTimer)
            }

        case .fading:
            t.alpha = max(0, t.alpha - dt * 1.4)
            trampoline = t
            if t.alpha <= 0.01 {
                trampoline = nil
                finishPlay()
            } else {
                routine = .trampoline(phase: .fading, bouncesDone: bouncesDone, timer: nextTimer)
            }
        }
    }

    // MARK: - 4. ボール追いかけっこ

    private func tickBall(
        kicksDone: Int, timer: TimeInterval,
        dt: CGFloat, vf: NSRect,
        position: inout NSPoint, velocity: inout CGVector,
        isGrounded: inout Bool, facingRight: inout Bool, motion: inout String,
        windowController: CharacterWindowController
    ) {
        guard var b = ball else { finishPlay(); return }
        let nextTimer = timer + Double(dt)

        if kicksDone >= 3 || nextTimer > 12.0 {
            b.alpha = max(0, b.alpha - dt * 1.8)
            ball = b
            if b.alpha <= 0.01 {
                ball = nil
                finishPlay()
            } else {
                routine = .ball(kicksDone: kicksDone, timer: nextTimer)
            }
            return
        }

        // ボールに向かってトコトコ走る
        let dx = b.position.x - position.x
        if abs(dx) > 34 {
            let speed: CGFloat = 185
            position.x += (dx > 0 ? 1 : -1) * min(abs(dx) - 24, speed * dt)
            facingRight = dx > 0
            motion = "walk"
            routine = .ball(kicksDone: kicksDone, timer: nextTimer)
        } else if abs(b.position.y - (vf.minY + b.radius)) < 48 {
            // ボールをポーンと蹴り上げる！
            let kickDir: CGFloat = (position.x < vf.midX) ? 1 : -1
            b.velocity = CGVector(dx: kickDir * CGFloat.random(in: 240...360), dy: CGFloat.random(in: 420...560))
            ball = b
            facingRight = kickDir > 0
            windowController.triggerFx("poke", durationMs: 360)
            if kicksDone == 0 {
                windowController.showBubble("えいっ！", tone: "normal", durationMs: 1400)
            } else if kicksDone == 2 {
                windowController.triggerFx("cheer", durationMs: 700)
                windowController.showBubble("たのしかった〜！", tone: "normal", durationMs: 1800)
            }
            routine = .ball(kicksDone: kicksDone + 1, timer: nextTimer)
        } else {
            motion = "stand"
            routine = .ball(kicksDone: kicksDone, timer: nextTimer)
        }
    }

    // MARK: - 5. シャボン玉ふわふわ浮遊

    private func tickBubble(
        phase: BubblePhase, timer: TimeInterval, driftDir: CGFloat,
        dt: CGFloat, vf: NSRect,
        position: inout NSPoint, velocity: inout CGVector,
        isGrounded: inout Bool, facingRight: inout Bool, motion: inout String,
        windowController: CharacterWindowController
    ) {
        guard let rideIdx = bubbles.firstIndex(where: { $0.isRideable }) else {
            finishPlay()
            return
        }
        let nextTimer = timer + Double(dt)
        let targetRadius = max(56, windowController.characterSize * 0.60)
        let charCenterOffsetY = windowController.characterSize * (26.0 / 64.0)

        switch phase {
        case .blowing:
            facingRight = driftDir > 0
            motion = "stand"
            let growDuration: TimeInterval = 1.4
            let u = CGFloat(min(1.0, nextTimer / growDuration))
            bubbles[rideIdx].radius = 8 + (targetRadius - 8) * (1 - pow(1 - u, 2))
            bubbles[rideIdx].position = CGPoint(
                x: position.x + driftDir * (26 + bubbles[rideIdx].radius * 0.72),
                y: position.y + charCenterOffsetY + u * 26
            )
            bubbles[rideIdx].wobble = 0.8

            // 途中で飾りシャボン玉も 2〜3 個ぷかぷか追加（壁に当たるまで消えない！）
            if (timer < 0.45 && nextTimer >= 0.45) || (timer < 0.95 && nextTimer >= 0.95) {
                bubbles.append(SoapBubbleProp(
                    position: CGPoint(x: position.x + driftDir * 28, y: position.y + charCenterOffsetY + 12),
                    velocity: CGVector(dx: driftDir * CGFloat.random(in: 24...58), dy: CGFloat.random(in: 34...62)),
                    radius: CGFloat.random(in: 12...22),
                    phase: CGFloat.random(in: 0...6),
                    wobble: 0.4,
                    alpha: 0.95,
                    isRideable: false
                ))
            }

            if nextTimer >= growDuration {
                windowController.triggerFx("poke", durationMs: 320)
                windowController.showBubble("はいるよー！🫧", tone: "normal", durationMs: 1800)
                routine = .bubble(phase: .entering, timer: 0, driftDir: driftDir)
            } else {
                routine = .bubble(phase: .blowing, timer: nextTimer, driftDir: driftDir)
            }

        case .entering:
            // シャボン玉の中へぴょんと飛び込む！
            let dur: TimeInterval = 0.36
            let u = CGFloat(min(1.0, nextTimer / dur))
            let destX = bubbles[rideIdx].position.x
            let destY = bubbles[rideIdx].position.y - charCenterOffsetY
            position.x += (destX - position.x) * min(1, dt * 11)
            position.y += (destY - position.y) * min(1, dt * 11) + sin(u * .pi) * 2.5
            isGrounded = false
            motion = "fall"

            if nextTimer >= dur {
                position = NSPoint(x: destX, y: destY)
                bubbles[rideIdx].velocity = CGVector(
                    dx: driftDir * CGFloat.random(in: 38...68),
                    dy: CGFloat.random(in: 34...52)
                )
                bubbles[rideIdx].wobble = 1.2
                windowController.triggerFx("cheer", durationMs: 650)
                windowController.showBubble("ふわふわ〜✨", tone: "normal", durationMs: 2200)
                routine = .bubble(phase: .floating, timer: 0, driftDir: driftDir)
            } else {
                routine = .bubble(phase: .entering, timer: nextTimer, driftDir: driftDir)
            }

        case .floating:
            // 壁（画面の上端・左端・右端）に触れるまで割れずにふわふわ浮遊！
            bubbles[rideIdx].phase += dt * 2.2
            bubbles[rideIdx].wobble = max(0, bubbles[rideIdx].wobble - dt * 1.4)

            let swayX = sin(bubbles[rideIdx].phase * 0.9) * 28
            let swayY = cos(bubbles[rideIdx].phase * 1.3) * 10
            bubbles[rideIdx].position.x += (bubbles[rideIdx].velocity.dx + swayX) * dt
            bubbles[rideIdx].position.y += (bubbles[rideIdx].velocity.dy + swayY) * dt

            // キャラをシャボン玉の中心にすっぽり配置
            position = NSPoint(
                x: bubbles[rideIdx].position.x,
                y: bubbles[rideIdx].position.y - charCenterOffsetY
            )
            isGrounded = false
            facingRight = (bubbles[rideIdx].velocity.dx + swayX) >= 0
            motion = "sit"

            // 壁（画面の上端・左右端）に触れたらパチン！と割れる
            let b = bubbles[rideIdx]
            let hitWall = (b.position.x - b.radius <= vf.minX)
                || (b.position.x + b.radius >= vf.maxX)
                || (b.position.y + b.radius >= vf.maxY)

            if hitWall {
                spawnPopSparks(at: b.position, radius: b.radius, count: 14)
                bubbles.remove(at: rideIdx)
                velocity = CGVector(dx: -b.velocity.dx * 0.3, dy: 90)
                motion = "fall"
                windowController.triggerFx("poke", durationMs: 420)
                windowController.showBubble("パチン！🫧", tone: "normal", durationMs: 1800)
                finishPlay()
            } else {
                routine = .bubble(phase: .floating, timer: nextTimer, driftDir: driftDir)
            }
        }
    }

    private func spawnPopSparks(at center: CGPoint, radius: CGFloat, count: Int) {
        for i in 0..<count {
            let angle = (CGFloat(i) / CGFloat(count)) * .pi * 2 + CGFloat.random(in: -0.2...0.2)
            let speed = CGFloat.random(in: 75...195)
            sparks.append(BubblePopSpark(
                position: CGPoint(x: center.x + cos(angle) * radius * 0.85, y: center.y + sin(angle) * radius * 0.85),
                velocity: CGVector(dx: cos(angle) * speed, dy: sin(angle) * speed),
                radius: CGFloat.random(in: 3.0...6.5),
                hue: CGFloat.random(in: 0.45...0.92),
                life: 1.0
            ))
        }
    }

    // MARK: - 補助物理

    private func updateAmbientProps(dt: CGFloat, vf: NSRect) {
        // 空いているツタも風にゆらゆら揺れる
        for i in vines.indices {
            if case .vines(let vs) = routine, vs.phase == .swinging, i == vs.activeIndex {
                continue
            }
            let len = max(120, vines[i].currentLength)
            let acc = -(1450.0 / len) * sin(vines[i].angle)
            vines[i].angularVel += acc * dt
            vines[i].angularVel *= 0.982
            let nextAngle = vines[i].angle + vines[i].angularVel * dt
            if nextAngle > 0.72 {
                vines[i].angle = 0.72
                if vines[i].angularVel > 0 { vines[i].angularVel = 0 }
            } else if nextAngle < -0.72 {
                vines[i].angle = -0.72
                if vines[i].angularVel < 0 { vines[i].angularVel = 0 }
            } else {
                vines[i].angle = nextAngle
            }
        }

        // トランポリンのしなり戻し
        if var t = trampoline, t.depress > 0.1 {
            t.depress *= 0.82
            trampoline = t
        }

        // ボールの重力＆バウンド＆転がり
        if var b = ball {
            b.velocity.dy -= 1300 * dt
            b.position.x += b.velocity.dx * dt
            b.position.y += b.velocity.dy * dt
            b.rotation -= (b.velocity.dx * dt) / b.radius

            let floorY = vf.minY + b.radius
            if b.position.y <= floorY {
                b.position.y = floorY
                if abs(b.velocity.dy) > 120 {
                    b.velocity.dy = abs(b.velocity.dy) * 0.62
                } else {
                    b.velocity.dy = 0
                }
                b.velocity.dx *= 0.985
            }
            if b.position.x < vf.minX + b.radius {
                b.position.x = vf.minX + b.radius
                b.velocity.dx = abs(b.velocity.dx) * 0.78
            } else if b.position.x > vf.maxX - b.radius {
                b.position.x = vf.maxX - b.radius
                b.velocity.dx = -abs(b.velocity.dx) * 0.78
            }
            ball = b
        }

        // 飾りシャボン玉（壁に触れるまでずっと消えずにふわふわ漂う）
        for i in stride(from: bubbles.count - 1, through: 0, by: -1) {
            guard !bubbles[i].isRideable else { continue }
            bubbles[i].phase += dt * 2.4
            let sway = sin(bubbles[i].phase) * 20
            bubbles[i].position.x += (bubbles[i].velocity.dx + sway) * dt
            bubbles[i].position.y += bubbles[i].velocity.dy * dt

            let b = bubbles[i]
            if b.position.x - b.radius <= vf.minX
                || b.position.x + b.radius >= vf.maxX
                || b.position.y + b.radius >= vf.maxY {
                spawnPopSparks(at: b.position, radius: b.radius, count: 6)
                bubbles.remove(at: i)
            }
        }

        // パチンッと弾けたしぶきパーティクル
        for i in stride(from: sparks.count - 1, through: 0, by: -1) {
            sparks[i].velocity.dy -= 420 * dt
            sparks[i].position.x += sparks[i].velocity.dx * dt
            sparks[i].position.y += sparks[i].velocity.dy * dt
            sparks[i].life -= dt * 2.1
            if sparks[i].life <= 0 {
                sparks.remove(at: i)
            }
        }
    }

    private func finishPlay() {
        routine = .idle(waitUntil: ProcessInfo.processInfo.systemUptime + Double.random(in: 3.5...6.5))
    }
}
