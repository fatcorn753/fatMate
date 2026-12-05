import AppKit
import ServiceManagement

final class AppDelegate: NSObject, NSApplicationDelegate {
    private let windowController = CharacterWindowController()
    private let perchMonitor = WindowPerchMonitor()
    private lazy var physics = PhysicsEngine(windowController: windowController, perchMonitor: perchMonitor)
    private let activityMonitor = ActivityMonitor()
    private let inputMonitor = InputMonitor()
    private let claudeMonitor = ClaudeCodeMonitor()
    private let musicMonitor = MusicMonitor()
    private let subagentManager = SubagentMateManager()

    private var statusItem: NSStatusItem?

    // 設定（UserDefaults 永続化）
    private var enableAppSync = true
    private var enableTypingSync = true
    private var enableClaudeSync = true
    private var enableMusicSync = true
    private var accent = "koke"
    private var lastClaudeState = ""

    func applicationDidFinishLaunching(_ notification: Notification) {
        loadPreferences()
        setupStatusBar()
        setupInteractions()
        setupMonitors()

        windowController.setAccent(accent)
        subagentManager.setAccent(accent)
        windowController.show()
        physics.start()

        DispatchQueue.main.asyncAfter(deadline: .now() + 0.6) { [weak self] in
            guard let self else { return }
            self.windowController.showBubble(self.greetingForCurrentHour(), tone: "normal", durationMs: 2800)
        }
    }

    func applicationWillTerminate(_ notification: Notification) {
        physics.stop()
        activityMonitor.stop()
        inputMonitor.stop()
        claudeMonitor.stop()
        musicMonitor.stop()
        subagentManager.removeAll()
    }

    // MARK: - 初期化

    private func loadPreferences() {
        let d = UserDefaults.standard
        if let raw = d.string(forKey: "mode"), let m = BehaviorMode(rawValue: raw) {
            physics.mode = m
        }
        if d.object(forKey: "enableAppSync") != nil { enableAppSync = d.bool(forKey: "enableAppSync") }
        if d.object(forKey: "enableWindowPerch") != nil { physics.enableWindowPerch = d.bool(forKey: "enableWindowPerch") }
        if d.object(forKey: "enableTypingSync") != nil { enableTypingSync = d.bool(forKey: "enableTypingSync") }
        if d.object(forKey: "enableClaudeSync") != nil { enableClaudeSync = d.bool(forKey: "enableClaudeSync") }
        if d.object(forKey: "enableMusicSync") != nil { enableMusicSync = d.bool(forKey: "enableMusicSync") }
        if let savedAccent = d.string(forKey: "accent") { accent = savedAccent }
        let savedSize = d.double(forKey: "characterSize")
        if savedSize >= 70 && savedSize <= 180 {
            windowController.characterSize = CGFloat(savedSize)
        }
    }

    private func savePreferences() {
        let d = UserDefaults.standard
        d.set(physics.mode.rawValue, forKey: "mode")
        d.set(enableAppSync, forKey: "enableAppSync")
        d.set(physics.enableWindowPerch, forKey: "enableWindowPerch")
        d.set(enableTypingSync, forKey: "enableTypingSync")
        d.set(enableClaudeSync, forKey: "enableClaudeSync")
        d.set(enableMusicSync, forKey: "enableMusicSync")
        d.set(accent, forKey: "accent")
        d.set(Double(windowController.characterSize), forKey: "characterSize")
    }

    private func setupInteractions() {
        let overlay = windowController.overlay
        overlay.onDragStart = { [weak self] pt in self?.physics.beginDrag(at: pt) }
        overlay.onDragMove = { [weak self] pt in self?.physics.updateDrag(at: pt) }
        overlay.onDragEnd = { [weak self] pt in self?.physics.endDrag(at: pt) }
        overlay.onSingleClick = { [weak self] in self?.physics.handlePoke() }
        overlay.onDoubleClick = { [weak self] in self?.physics.handleDoubleClick() }
        overlay.onRightClick = { [weak self] event, view in
            guard let self else { return }
            let menu = self.buildMenu()
            NSMenu.popUpContextMenu(menu, with: event, for: view)
        }

        physics.onPositionUpdate = { [weak self] pos in
            self?.subagentManager.updateParentPosition(pos)
        }
        physics.pokeLinesProvider = { [weak self] in
            self?.pokeLinesForCurrentHour() ?? ["わっ！", "ぷにっ"]
        }
    }

    private func setupMonitors() {
        activityMonitor.onChange = { [weak self] snap in
            self?.refreshLogicalState(appSnap: snap)
        }
        activityMonitor.start()

        inputMonitor.onKeystroke = { [weak self] in
            guard let self, self.enableTypingSync, self.physics.mode != .sleep else { return }
            self.windowController.typingPulse()
        }
        if enableTypingSync {
            inputMonitor.start()
        }

        claudeMonitor.onChange = { [weak self] snap in
            self?.subagentManager.sync(subagents: snap.subagents, enabled: self?.enableClaudeSync ?? false)
            self?.refreshLogicalState(announceClaude: true, claudeSnap: snap)
        }
        claudeMonitor.start()

        musicMonitor.onChange = { [weak self] _ in
            self?.refreshLogicalState()
        }
        musicMonitor.start()
    }

    private func refreshLogicalState(
        appSnap: UserActivitySnapshot? = nil,
        announceClaude: Bool = false,
        claudeSnap: ClaudeCodeSnapshot? = nil
    ) {
        let cSnap = claudeSnap ?? claudeMonitor.current
        let aSnap = appSnap ?? activityMonitor.current

        // 1. Claude Code がアクティブ（作業中・承認待ち・エラー等）なら優先
        if enableClaudeSync && cSnap.active {
            physics.externalState = cSnap.state
            physics.externalActivity = cSnap.activity
            if announceClaude && cSnap.state != lastClaudeState {
                lastClaudeState = cSnap.state
                switch cSnap.state {
                case "error":
                    windowController.showBubble("Claude Code エラー！", tone: "error", durationMs: 3600)
                    physics.hop(strength: 260)
                case "waiting", "question":
                    windowController.showBubble(cSnap.summary.isEmpty ? "承認待ちだよ！" : cSnap.summary, tone: "warning", durationMs: 3600)
                    physics.hop(strength: 220)
                case "working":
                    windowController.triggerFx("idea", durationMs: 1200)
                default:
                    break
                }
            }
            return
        }
        lastClaudeState = ""

        // 2. アクティブアプリ連動（居眠り・作業中）
        if enableAppSync {
            if aSnap.state == "idle" {
                // 音楽再生中なら居眠りせずリズムに乗る
                if enableMusicSync && musicMonitor.isPlaying {
                    physics.externalState = "working"
                    physics.externalActivity = "music"
                } else {
                    physics.externalState = "idle"
                    physics.externalActivity = "think"
                }
                return
            }
            if aSnap.state == "working" {
                physics.externalState = aSnap.state
                physics.externalActivity = aSnap.activity
                return
            }
        }

        // 3. リラックス中に音楽再生中なら音符を出してノリノリ
        if enableMusicSync && musicMonitor.isPlaying {
            physics.externalState = "working"
            physics.externalActivity = "music"
        } else {
            physics.externalState = "relax"
            physics.externalActivity = "think"
        }
    }

    // MARK: - 時間帯リアクション

    private func greetingForCurrentHour() -> String {
        let hour = Calendar.current.component(.hour, from: Date())
        switch hour {
        case 5..<11: return "おはよ〜！今日もがんばろ"
        case 11..<17: return "やっほー！いっしょに作業しよ"
        case 17..<21: return "おつかれさま〜！"
        default: return "こんばんは！無理しすぎないでね"
        }
    }

    private func pokeLinesForCurrentHour() -> [String] {
        let hour = Calendar.current.component(.hour, from: Date())
        var base = ["わっ！", "なになに？", "くすぐったい〜", "ぷにっ"]
        switch hour {
        case 5..<11:
            base.append(contentsOf: ["いい朝だね〜", "コーヒー飲む？"])
        case 11..<17:
            base.append(contentsOf: ["いっしょにがんばろ！", "ひと休みする？"])
        case 17..<21:
            base.append(contentsOf: ["今日もえらい！", "おつかれさま〜"])
        default:
            base.append(contentsOf: ["もう遅いよ〜", "ねむいかも…", "ほどほどにね！"])
        }
        return base
    }

    // MARK: - メニューバー & コンテキストメニュー

    private func setupStatusBar() {
        let item = NSStatusBar.system.statusItem(withLength: NSStatusItem.squareLength)
        if let button = item.button {
            if let img = NSImage(systemSymbolName: "leaf.fill", accessibilityDescription: "fatMate") {
                img.isTemplate = true
                button.image = img
            } else {
                button.title = "🌱"
            }
            button.toolTip = "fatMate"
        }
        let menu = NSMenu()
        menu.delegate = self
        populateMenu(menu)
        item.menu = menu
        statusItem = item
    }

    private func buildMenu() -> NSMenu {
        let menu = NSMenu()
        populateMenu(menu)
        return menu
    }

    private func populateMenu(_ menu: NSMenu) {
        menu.removeAllItems()

        // モード選択
        let modeHeader = NSMenuItem(title: "うごきモード", action: nil, keyEquivalent: "")
        modeHeader.isEnabled = false
        menu.addItem(modeHeader)

        for mode in BehaviorMode.allCases {
            let item = NSMenuItem(title: mode.label, action: #selector(selectMode(_:)), keyEquivalent: "")
            item.target = self
            item.representedObject = mode.rawValue
            item.state = (physics.mode == mode) ? .on : .off
            menu.addItem(item)
        }

        menu.addItem(.separator())

        // 連動機能トグル
        let appItem = NSMenuItem(title: "アクティブアプリ連動", action: #selector(toggleAppSync), keyEquivalent: "")
        appItem.target = self
        appItem.state = enableAppSync ? .on : .off
        menu.addItem(appItem)

        let perchItem = NSMenuItem(title: "ウィンドウの上に乗る", action: #selector(toggleWindowPerch), keyEquivalent: "")
        perchItem.target = self
        perchItem.state = physics.enableWindowPerch ? .on : .off
        menu.addItem(perchItem)

        let musicTitle = musicMonitor.isPlaying ? "音楽再生連動（♪ 再生中）" : "音楽再生連動"
        let musicItem = NSMenuItem(title: musicTitle, action: #selector(toggleMusicSync), keyEquivalent: "")
        musicItem.target = self
        musicItem.state = enableMusicSync ? .on : .off
        menu.addItem(musicItem)

        let typingTitle = inputMonitor.isAccessibilityGranted
            ? "タイピング連動"
            : "タイピング連動（権限が必要）"
        let typingItem = NSMenuItem(title: typingTitle, action: #selector(toggleTypingSync), keyEquivalent: "")
        typingItem.target = self
        typingItem.state = (enableTypingSync && inputMonitor.isAccessibilityGranted) ? .on : .off
        menu.addItem(typingItem)

        if !inputMonitor.isAccessibilityGranted {
            let permItem = NSMenuItem(title: "  ↳ アクセシビリティ設定を開く…", action: #selector(openAccessibility), keyEquivalent: "")
            permItem.target = self
            menu.addItem(permItem)
        }

        let subCount = claudeMonitor.current.subagents.count
        let claudeTitle: String
        if claudeMonitor.current.sessionCount > 0 {
            let subPart = subCount > 0 ? "・子\(subCount)体" : ""
            claudeTitle = "Claude Code 連動（\(claudeMonitor.current.sessionCount)件\(subPart)）"
        } else {
            claudeTitle = "Claude Code 連動"
        }
        let claudeItem = NSMenuItem(title: claudeTitle, action: #selector(toggleClaudeSync), keyEquivalent: "")
        claudeItem.target = self
        claudeItem.state = enableClaudeSync ? .on : .off
        menu.addItem(claudeItem)

        menu.addItem(.separator())

        // 見た目（サイズ・色）
        let sizeMenu = NSMenu()
        for (label, px) in [("小 (84px)", 84.0), ("中 (104px)", 104.0), ("大 (136px)", 136.0)] {
            let si = NSMenuItem(title: label, action: #selector(selectSize(_:)), keyEquivalent: "")
            si.target = self
            si.representedObject = px
            si.state = abs(Double(windowController.characterSize) - px) < 2 ? .on : .off
            sizeMenu.addItem(si)
        }
        let sizeRoot = NSMenuItem(title: "サイズ", action: nil, keyEquivalent: "")
        sizeRoot.submenu = sizeMenu
        menu.addItem(sizeRoot)

        let themeMenu = NSMenu()
        for (label, id) in [("苔（みどり）", "koke"), ("琥珀（あんばー）", "kohaku")] {
            let ti = NSMenuItem(title: label, action: #selector(selectAccent(_:)), keyEquivalent: "")
            ti.target = self
            ti.representedObject = id
            ti.state = (accent == id) ? .on : .off
            themeMenu.addItem(ti)
        }
        let themeRoot = NSMenuItem(title: "カラー", action: nil, keyEquivalent: "")
        themeRoot.submenu = themeMenu
        menu.addItem(themeRoot)

        menu.addItem(.separator())

        let loginItem = NSMenuItem(title: "ログイン時に起動", action: #selector(toggleLaunchAtLogin), keyEquivalent: "")
        loginItem.target = self
        loginItem.state = (SMAppService.mainApp.status == .enabled) ? .on : .off
        menu.addItem(loginItem)

        let centerItem = NSMenuItem(title: "画面中央に呼び戻す", action: #selector(resetPosition), keyEquivalent: "")
        centerItem.target = self
        menu.addItem(centerItem)

        let quitItem = NSMenuItem(title: "fatMate を終了", action: #selector(quitApp), keyEquivalent: "q")
        quitItem.target = self
        menu.addItem(quitItem)
    }

    // MARK: - Actions

    @objc private func selectMode(_ sender: NSMenuItem) {
        guard let raw = sender.representedObject as? String, let mode = BehaviorMode(rawValue: raw) else { return }
        physics.mode = mode
        savePreferences()
        switch mode {
        case .autonomous: windowController.showBubble("自由にうろうろするね！", durationMs: 1800)
        case .playful: windowController.showBubble("いっぱいあそぶよー！✨", durationMs: 2000)
        case .followCursor: windowController.showBubble("ついてくよ〜！", durationMs: 1800)
        case .sit: windowController.showBubble("ここで見守ってるね", durationMs: 1800)
        case .sleep: windowController.showBubble("おやすみ…", durationMs: 1800)
        }
    }

    @objc private func toggleAppSync() {
        enableAppSync.toggle()
        savePreferences()
        refreshLogicalState()
    }

    @objc private func toggleWindowPerch() {
        physics.enableWindowPerch.toggle()
        savePreferences()
    }

    @objc private func toggleMusicSync() {
        enableMusicSync.toggle()
        savePreferences()
        refreshLogicalState()
    }

    @objc private func toggleTypingSync() {
        if !inputMonitor.isAccessibilityGranted {
            inputMonitor.requestAccessibilityPrompt()
            return
        }
        enableTypingSync.toggle()
        if enableTypingSync {
            inputMonitor.start()
        } else {
            inputMonitor.stop()
        }
        savePreferences()
    }

    @objc private func openAccessibility() {
        inputMonitor.requestAccessibilityPrompt()
        inputMonitor.openAccessibilitySettings()
    }

    @objc private func toggleClaudeSync() {
        enableClaudeSync.toggle()
        savePreferences()
        subagentManager.sync(subagents: claudeMonitor.current.subagents, enabled: enableClaudeSync)
        refreshLogicalState()
    }

    @objc private func toggleLaunchAtLogin() {
        do {
            if SMAppService.mainApp.status == .enabled {
                try SMAppService.mainApp.unregister()
                windowController.showBubble("自動起動をオフにしたよ", durationMs: 1800)
            } else {
                try SMAppService.mainApp.register()
                windowController.showBubble("ログイン時に起きるね！", durationMs: 2000)
            }
        } catch {
            windowController.showBubble("設定できなかったよ…", tone: "warning", durationMs: 2200)
        }
    }

    @objc private func selectSize(_ sender: NSMenuItem) {
        guard let px = sender.representedObject as? Double else { return }
        windowController.characterSize = CGFloat(px)
        savePreferences()
    }

    @objc private func selectAccent(_ sender: NSMenuItem) {
        guard let id = sender.representedObject as? String else { return }
        accent = id
        windowController.setAccent(id)
        subagentManager.setAccent(id)
        savePreferences()
    }

    @objc private func resetPosition() {
        physics.resetToCenter()
    }

    @objc private func quitApp() {
        NSApp.terminate(nil)
    }
}

extension AppDelegate: NSMenuDelegate {
    func menuNeedsUpdate(_ menu: NSMenu) {
        populateMenu(menu)
    }
}
