import AppKit

/// 「わんぱく（活発）モード」の遊び道具とアクションを演出するディレクター
final class PlayfulDirector {
    private enum Routine {
        case idle(waitUntil: TimeInterval)
        case vines(phase: VinePhase, activeIndex: Int, swingsDone: Int, direction: Int, timer: TimeInterval)
        case stairs(phase: StairsPhase, currentStep: Int, timer: TimeInterval)
        case trampoline(phase: TrampolinePhase, bouncesDone: Int, timer: TimeInterval)
        case ball(kicksDone: Int, timer: TimeInterval)
    }

    private enum VinePhase { case growing, approach, swinging, flyingToNext, retracting }
    private enum StairsPhase { case appearing, approach, climbing, leap, fading }
    private enum TrampolinePhase { case appearing, approach, bouncing, fading }

    private let overlay = PlayPropsOverlayController()
    private var routine: Routine = .idle(waitUntil: 0)
    private var lastActivityKind: Int = -1

    private var vines: [VineProp] = []
    private var stairs: StairsProp?
    private var trampoline: TrampolineProp?
    private var ball: BallProp?

    var isControllingCharacter: Bool {
        switch routine {
        case .idle: return false
        case .vines(let phase, _, _, _, _): return phase != .retracting
        case .stairs(let phase, _, _): return phase != .fading
        case .trampoline(let phase, _, _): return phase != .fading
        case .ball: return true
        }
    }

    func reset() {
        routine = .idle(waitUntil: ProcessInfo.processInfo.systemUptime + 1.2)
        vines = []
        stairs = nil
        trampoline = nil
        ball = nil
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

        case .vines(let phase, let activeIdx, let swingsDone, let dir, let timer):
            tickVines(
                phase: phase, activeIndex: activeIdx, swingsDone: swingsDone, direction: dir, timer: timer,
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
        }

        overlay.update(
            screen: screen,
            belowWindowNumber: belowWindowNumber,
            vines: vines,
            stairs: stairs,
            trampoline: trampoline,
            ball: ball
        )
    }

    // MARK: - 次の遊びを選ぶ

    private func pickNextRoutine(vf: NSRect, charX: CGFloat, windowController: CharacterWindowController) {
        // 同じ遊びが連続しないようにランダム選択（ツタの確率を少し高め！）
        let pool = [0, 0, 1, 2, 3].filter { $0 != lastActivityKind }
        let choice = pool.randomElement() ?? 0
        lastActivityKind = choice

        switch choice {
        case 0:
            // 上からツタが 3 本降ってくる！
            let topY = vf.maxY
            let span = vf.width
            let xs = [vf.minX + span * 0.25, vf.minX + span * 0.50, vf.minX + span * 0.75]
            let lengths: [CGFloat] = [
                min(vf.height * 0.56, 420),
                min(vf.height * 0.50, 380),
                min(vf.height * 0.56, 420)
            ]
            vines = zip(xs, lengths).enumerated().map { idx, pair in
                VineProp(
                    anchor: CGPoint(x: pair.0, y: topY),
                    targetLength: pair.1,
                    grow: 0,
                    angle: CGFloat(idx - 1) * 0.08,
                    angularVel: 0
                )
            }
            let startIdx = charX < vf.midX ? 0 : 2
            let dir = startIdx == 0 ? 1 : -1
            routine = .vines(phase: .growing, activeIndex: startIdx, swingsDone: 0, direction: dir, timer: 0)
            windowController.showBubble("わーい！ツタだー！", tone: "normal", durationMs: 2200)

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

        default:
            // ボール遊び！
            let bx = max(vf.minX + 100, min(vf.maxX - 100, charX + (charX < vf.midX ? 180 : -180)))
            ball = BallProp(
                position: CGPoint(x: bx, y: vf.minY + 260),
                velocity: CGVector(dx: charX < bx ? -90 : 90, dy: 0),
                alpha: 1
            )
            routine = .ball(kicksDone: 0, timer: 0)
            windowController.showBubble("ボールあそび！", tone: "normal", durationMs: 2000)
        }
    }

    // MARK: - 1. ツタ・ターザン

    private func tickVines(
        phase: VinePhase, activeIndex: Int, swingsDone: Int, direction: Int, timer: TimeInterval,
        dt: CGFloat, vf: NSRect,
        position: inout NSPoint, velocity: inout CGVector,
        isGrounded: inout Bool, facingRight: inout Bool, motion: inout String,
        windowController: CharacterWindowController
    ) {
        let nextTimer = timer + Double(dt)

        switch phase {
        case .growing:
            var allGrown = true
            for i in vines.indices {
                vines[i].grow = min(1.0, vines[i].grow + dt * 1.9)
                if vines[i].grow < 1.0 { allGrown = false }
            }
            if allGrown {
                routine = .vines(phase: .approach, activeIndex: activeIndex, swingsDone: 0, direction: direction, timer: 0)
            } else {
                routine = .vines(phase: .growing, activeIndex: activeIndex, swingsDone: 0, direction: direction, timer: nextTimer)
            }

        case .approach:
            guard vines.indices.contains(activeIndex) else { finishPlay(); return }
            let tip = vines[activeIndex].tipPoint
            let targetX = tip.x - CGFloat(direction) * 60
            let dx = targetX - position.x
            if abs(dx) > 16 && nextTimer < 2.2 {
                let speed: CGFloat = 175
                position.x += (dx > 0 ? 1 : -1) * min(abs(dx), speed * dt)
                facingRight = dx > 0
                motion = "walk"
                routine = .vines(phase: .approach, activeIndex: activeIndex, swingsDone: swingsDone, direction: direction, timer: nextTimer)
            } else {
                // ツタへ向かってぴょんと飛びつく！
                isGrounded = false
                let dy = max(80, tip.y - position.y)
                velocity = CGVector(dx: (tip.x - position.x) * 2.2, dy: sqrt(2 * 1650 * (dy + 30)))
                facingRight = direction > 0
                motion = "fall"
                routine = .vines(phase: .flyingToNext, activeIndex: activeIndex, swingsDone: swingsDone, direction: direction, timer: 0)
            }

        case .flyingToNext:
            guard vines.indices.contains(activeIndex) else { finishPlay(); return }
            let tip = vines[activeIndex].tipPoint
            velocity.dy -= 1650 * dt
            position.x += velocity.dx * dt
            position.y += velocity.dy * dt
            motion = "fall"

            // ツタ先端に近づいたらキャッチ！
            let dist = hypot(position.x - tip.x, (position.y + 42) - tip.y)
            if dist < 58 || nextTimer > 0.65 {
                // 振り子に勢いを付けてスイング開始！
                vines[activeIndex].angle = -CGFloat(direction) * 0.52
                vines[activeIndex].angularVel = CGFloat(direction) * 2.5
                windowController.triggerFx("poke", durationMs: 360)
                if swingsDone == 0 {
                    windowController.showBubble("あーああー！", tone: "normal", durationMs: 1800)
                }
                routine = .vines(phase: .swinging, activeIndex: activeIndex, swingsDone: swingsDone, direction: direction, timer: 0)
            } else {
                routine = .vines(phase: .flyingToNext, activeIndex: activeIndex, swingsDone: swingsDone, direction: direction, timer: nextTimer)
            }

        case .swinging:
            guard vines.indices.contains(activeIndex) else { finishPlay(); return }
            let len = max(120, vines[activeIndex].currentLength)
            let acc = -(980.0 / len) * sin(vines[activeIndex].angle)
            vines[activeIndex].angularVel += acc * dt
            vines[activeIndex].angularVel *= 0.996
            vines[activeIndex].angle += vines[activeIndex].angularVel * dt

            let tip = vines[activeIndex].tipPoint
            position = NSPoint(x: tip.x, y: tip.y - 44)
            isGrounded = false
            facingRight = vines[activeIndex].angularVel >= 0
            motion = "drag" // ツタにぶら下がって手足を揺らす可愛い姿勢

            // スイングが進んで進行方向に振り切ったら次のツタへ飛び移る or 大ジャンプ着地！
            let swungTowardDir = (direction > 0 && vines[activeIndex].angle > 0.44 && vines[activeIndex].angularVel > 0)
                || (direction < 0 && vines[activeIndex].angle < -0.44 && vines[activeIndex].angularVel < 0)

            if (swungTowardDir && nextTimer > 0.55) || nextTimer > 1.8 {
                let nextIdx = activeIndex + direction
                if vines.indices.contains(nextIdx) {
                    // 隣のツタへ飛び移る！
                    let nextTip = vines[nextIdx].tipPoint
                    velocity = CGVector(
                        dx: (nextTip.x - position.x) * 2.1,
                        dy: 420
                    )
                    motion = "fall"
                    routine = .vines(phase: .flyingToNext, activeIndex: nextIdx, swingsDone: swingsDone + 1, direction: direction, timer: 0)
                } else {
                    // フィニッシュ！大ジャンプして着地＆バウンド！
                    velocity = CGVector(dx: CGFloat(direction) * 240, dy: 460)
                    motion = "fall"
                    windowController.triggerFx("cheer", durationMs: 750)
                    windowController.showBubble("やっほー！✨", tone: "normal", durationMs: 2000)
                    routine = .vines(phase: .retracting, activeIndex: activeIndex, swingsDone: swingsDone + 1, direction: direction, timer: 0)
                }
            } else {
                routine = .vines(phase: .swinging, activeIndex: activeIndex, swingsDone: swingsDone, direction: direction, timer: nextTimer)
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
                routine = .vines(phase: .retracting, activeIndex: activeIndex, swingsDone: swingsDone, direction: direction, timer: nextTimer)
            }
        }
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

    // MARK: - 補助物理

    private func updateAmbientProps(dt: CGFloat, vf: NSRect) {
        // 空いているツタも風にゆらゆら揺れる
        for i in vines.indices {
            if case .vines(.swinging, let activeIdx, _, _, _) = routine, i == activeIdx {
                continue
            }
            let len = max(120, vines[i].currentLength)
            let acc = -(650.0 / len) * sin(vines[i].angle)
            vines[i].angularVel += acc * dt
            vines[i].angularVel *= 0.985
            vines[i].angle += vines[i].angularVel * dt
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
    }

    private func finishPlay() {
        routine = .idle(waitUntil: ProcessInfo.processInfo.systemUptime + Double.random(in: 3.5...6.5))
    }
}
