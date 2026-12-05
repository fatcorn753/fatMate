import AppKit

/// Claude Code のサブエージェント稼働に合わせて小さい仲間をスポーン・追従・退室させるマネージャ
final class SubagentMateManager {
    private final class MiniMate {
        let id: String
        let controller: CharacterWindowController
        var slotIndex: Int
        var position: NSPoint
        var isLeaving = false

        init(id: String, controller: CharacterWindowController, slotIndex: Int, position: NSPoint) {
            self.id = id
            self.controller = controller
            self.slotIndex = slotIndex
            self.position = position
        }
    }

    private var mates: [String: MiniMate] = [:]
    private var parentPosition: NSPoint = NSPoint(x: 420, y: 120)
    private var accent = "koke"

    func setAccent(_ accent: String) {
        self.accent = accent
        for mate in mates.values {
            mate.controller.setAccent(accent)
        }
    }

    func updateParentPosition(_ pos: NSPoint) {
        parentPosition = pos
        guard !mates.isEmpty else { return }

        let activeMates = mates.values.filter { !$0.isLeaving }.sorted { $0.slotIndex < $1.slotIndex }
        for (idx, mate) in activeMates.enumerated() {
            let target = slotPosition(for: idx, around: pos)
            let dx = target.x - mate.position.x
            let dy = target.y - mate.position.y
            mate.position.x += dx * 0.10
            mate.position.y += dy * 0.14
            mate.controller.setPosition(bottomCenter: mate.position)

            if abs(dx) > 4 {
                mate.controller.setState(
                    state: "working",
                    activity: "think",
                    motion: "walk",
                    facing: dx >= 0 ? "right" : "left",
                    shy: false
                )
            }
        }
    }

    func sync(subagents: [SubagentSnapshot], enabled: Bool) {
        let targets = enabled ? subagents : []
        let targetIDs = Set(targets.map { $0.id })

        // 終了したサブエージェントをニコニコ＋「できたよ！」で退室させる
        for (id, mate) in mates where !targetIDs.contains(id) && !mate.isLeaving {
            mate.isLeaving = true
            mate.controller.setState(state: "done", activity: "think", motion: "stand", facing: "right", shy: false)
            mate.controller.triggerFx("cheer", durationMs: 750)
            mate.controller.showBubble("できたよ！", tone: "normal", durationMs: 2000)

            DispatchQueue.main.asyncAfter(deadline: .now() + 2.2) { [weak self] in
                guard let self, let leaving = self.mates[id] else { return }
                NSAnimationContext.runAnimationGroup({ ctx in
                    ctx.duration = 0.35
                    leaving.controller.panel.animator().alphaValue = 0.0
                }, completionHandler: { [weak self] in
                    leaving.controller.panel.orderOut(nil)
                    self?.mates.removeValue(forKey: id)
                })
            }
        }

        // 新規スポーン＆既存更新
        for (idx, sub) in targets.enumerated() {
            if let existing = mates[sub.id], !existing.isLeaving {
                existing.slotIndex = idx
                existing.controller.setState(
                    state: sub.state,
                    activity: sub.activity,
                    motion: "stand",
                    facing: idx % 2 == 0 ? "left" : "right",
                    shy: false
                )
            } else if mates[sub.id] == nil {
                let ctrl = CharacterWindowController()
                ctrl.characterSize = 68
                ctrl.setAccent(accent)
                let startPos = slotPosition(for: idx, around: parentPosition)
                ctrl.setPosition(bottomCenter: startPos)
                ctrl.panel.alphaValue = 0
                ctrl.show()
                ctrl.setState(
                    state: sub.state,
                    activity: sub.activity,
                    motion: "stand",
                    facing: idx % 2 == 0 ? "left" : "right",
                    shy: false
                )
                ctrl.triggerFx("poke", durationMs: 500)
                ctrl.showBubble("おてつだい！", tone: "normal", durationMs: 2200)

                NSAnimationContext.runAnimationGroup { ctx in
                    ctx.duration = 0.25
                    ctrl.panel.animator().alphaValue = 1.0
                }

                mates[sub.id] = MiniMate(id: sub.id, controller: ctrl, slotIndex: idx, position: startPos)
            }
        }
    }

    func removeAll() {
        for mate in mates.values {
            mate.controller.panel.orderOut(nil)
        }
        mates.removeAll()
    }

    private func slotPosition(for index: Int, around parent: NSPoint) -> NSPoint {
        let offsets: [CGFloat] = [74, -74, 138]
        let ox = offsets[index % offsets.count]
        return NSPoint(x: parent.x + ox, y: parent.y)
    }
}
