import AppKit
import ServiceManagement
import SwiftUI

final class AppDelegate: NSObject, NSApplicationDelegate {
    private let windowController = CharacterWindowController()
    private let perchMonitor = WindowPerchMonitor()
    private lazy var physics = PhysicsEngine(windowController: windowController, perchMonitor: perchMonitor)
    private let activityMonitor = ActivityMonitor()
    private let inputMonitor = InputMonitor()
    private let claudeMonitor = ClaudeCodeMonitor()
    private let musicMonitor = MusicMonitor()
    private let subagentManager = SubagentMateManager()
    private let settingsModel = MateSettingsModel()
    private let popover = NSPopover()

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
        setupSettingsModel()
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
        if d.object(forKey: "playVines") != nil { physics.playfulDirector.enableVines = d.bool(forKey: "playVines") }
        if d.object(forKey: "playStairs") != nil { physics.playfulDirector.enableStairs = d.bool(forKey: "playStairs") }
        if d.object(forKey: "playTrampoline") != nil { physics.playfulDirector.enableTrampoline = d.bool(forKey: "playTrampoline") }
        if d.object(forKey: "playBall") != nil { physics.playfulDirector.enableBall = d.bool(forKey: "playBall") }
        if d.object(forKey: "playBubble") != nil { physics.playfulDirector.enableBubble = d.bool(forKey: "playBubble") }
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
        d.set(physics.playfulDirector.enableVines, forKey: "playVines")
        d.set(physics.playfulDirector.enableStairs, forKey: "playStairs")
        d.set(physics.playfulDirector.enableTrampoline, forKey: "playTrampoline")
        d.set(physics.playfulDirector.enableBall, forKey: "playBall")
        d.set(physics.playfulDirector.enableBubble, forKey: "playBubble")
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
            button.toolTip = "fatMate 設定"
            button.action = #selector(togglePopover(_:))
            button.target = self
        }
        popover.behavior = .transient
        popover.animates = true
        popover.contentViewController = NSHostingController(rootView: MenuPopoverView(model: settingsModel))
        statusItem = item
    }

    private func setupSettingsModel() {
        syncSettingsModelFromState()

        settingsModel.onModeChange = { [weak self] mode in
            guard let self else { return }
            self.physics.mode = mode
            self.savePreferences()
            self.announceMode(mode)
        }
        settingsModel.onToysChange = { [weak self] in
            guard let self else { return }
            self.physics.playfulDirector.enableVines = self.settingsModel.enableVines
            self.physics.playfulDirector.enableStairs = self.settingsModel.enableStairs
            self.physics.playfulDirector.enableTrampoline = self.settingsModel.enableTrampoline
            self.physics.playfulDirector.enableBall = self.settingsModel.enableBall
            self.physics.playfulDirector.enableBubble = self.settingsModel.enableBubble
            self.savePreferences()
        }
        settingsModel.onSyncChange = { [weak self] in
            guard let self else { return }
            self.enableAppSync = self.settingsModel.enableAppSync
            self.physics.enableWindowPerch = self.settingsModel.enableWindowPerch
            self.enableMusicSync = self.settingsModel.enableMusicSync
            self.enableClaudeSync = self.settingsModel.enableClaudeSync
            self.subagentManager.sync(subagents: self.claudeMonitor.current.subagents, enabled: self.enableClaudeSync)
            self.savePreferences()
            self.refreshLogicalState()
        }
        settingsModel.onTypingToggle = { [weak self] newVal in
            guard let self else { return }
            if !self.inputMonitor.isAccessibilityGranted {
                self.inputMonitor.requestAccessibilityPrompt()
                self.settingsModel.enableTypingSync = false
                return
            }
            self.enableTypingSync = newVal
            if newVal { self.inputMonitor.start() } else { self.inputMonitor.stop() }
            self.savePreferences()
        }
        settingsModel.onOpenAccessibility = { [weak self] in
            self?.openAccessibility()
        }
        settingsModel.onAppearanceChange = { [weak self] in
            guard let self else { return }
            self.windowController.characterSize = CGFloat(self.settingsModel.characterSize)
            self.accent = self.settingsModel.accent
            self.windowController.setAccent(self.accent)
            self.subagentManager.setAccent(self.accent)
            self.savePreferences()
        }
        settingsModel.onLaunchAtLoginToggle = { [weak self] _ in
            self?.toggleLaunchAtLogin()
            self?.settingsModel.launchAtLogin = (SMAppService.mainApp.status == .enabled)
        }
        settingsModel.onResetPosition = { [weak self] in
            self?.physics.resetToCenter()
        }
        settingsModel.onQuit = { [weak self] in
            self?.quitApp()
        }
    }

    private func syncSettingsModelFromState() {
        settingsModel.mode = physics.mode
        settingsModel.enableVines = physics.playfulDirector.enableVines
        settingsModel.enableStairs = physics.playfulDirector.enableStairs
        settingsModel.enableTrampoline = physics.playfulDirector.enableTrampoline
        settingsModel.enableBall = physics.playfulDirector.enableBall
        settingsModel.enableBubble = physics.playfulDirector.enableBubble

        settingsModel.enableAppSync = enableAppSync
        settingsModel.enableWindowPerch = physics.enableWindowPerch
        settingsModel.enableMusicSync = enableMusicSync
        settingsModel.enableTypingSync = enableTypingSync
        settingsModel.enableClaudeSync = enableClaudeSync

        settingsModel.characterSize = Double(windowController.characterSize)
        settingsModel.accent = accent
        settingsModel.launchAtLogin = (SMAppService.mainApp.status == .enabled)

        settingsModel.isAccessibilityGranted = inputMonitor.isAccessibilityGranted
        settingsModel.isMusicPlaying = musicMonitor.isPlaying
        settingsModel.claudeSessionCount = claudeMonitor.current.sessionCount
        settingsModel.claudeSubagentCount = claudeMonitor.current.subagents.count
    }

    @objc private func togglePopover(_ sender: AnyObject?) {
        guard let button = statusItem?.button else { return }
        if popover.isShown {
            popover.performClose(sender)
        } else {
            syncSettingsModelFromState()
            if let vc = popover.contentViewController {
                vc.view.layoutSubtreeIfNeeded()
                let fit = vc.view.fittingSize
                popover.contentSize = NSSize(width: max(296, fit.width), height: fit.height)
            }
            popover.show(relativeTo: button.bounds, of: button, preferredEdge: .minY)
            popover.contentViewController?.view.window?.makeKey()
        }
    }

    private func announceMode(_ mode: BehaviorMode) {
        switch mode {
        case .autonomous: windowController.showBubble("自由にうろうろするね！", durationMs: 1800)
        case .playful: windowController.showBubble("いっぱいあそぶよー！✨", durationMs: 2000)
        case .followCursor: windowController.showBubble("ついてくよ〜！", durationMs: 1800)
        case .sit: windowController.showBubble("ここで見守ってるね", durationMs: 1800)
        case .sleep: windowController.showBubble("おやすみ…", durationMs: 1800)
        }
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

        // わんぱくモードの遊び道具 ON/OFF サブメニュー
        let toysMenu = NSMenu()
        let toySpecs: [(String, String, Bool)] = [
            ("ツタ・ターザン", "vines", physics.playfulDirector.enableVines),
            ("ミニ階段", "stairs", physics.playfulDirector.enableStairs),
            ("トランポリン", "trampoline", physics.playfulDirector.enableTrampoline),
            ("ボール遊び", "ball", physics.playfulDirector.enableBall),
            ("シャボン玉", "bubble", physics.playfulDirector.enableBubble)
        ]
        for (title, key, isOn) in toySpecs {
            let item = NSMenuItem(title: title, action: #selector(togglePlayToy(_:)), keyEquivalent: "")
            item.target = self
            item.representedObject = key
            item.state = isOn ? .on : .off
            toysMenu.addItem(item)
        }
        let toysRoot = NSMenuItem(title: "あそび道具", action: nil, keyEquivalent: "")
        toysRoot.submenu = toysMenu
        menu.addItem(toysRoot)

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
        syncSettingsModelFromState()
        savePreferences()
        announceMode(mode)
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

    @objc private func togglePlayToy(_ sender: NSMenuItem) {
        guard let key = sender.representedObject as? String else { return }
        switch key {
        case "vines": physics.playfulDirector.enableVines.toggle()
        case "stairs": physics.playfulDirector.enableStairs.toggle()
        case "trampoline": physics.playfulDirector.enableTrampoline.toggle()
        case "ball": physics.playfulDirector.enableBall.toggle()
        case "bubble": physics.playfulDirector.enableBubble.toggle()
        default: break
        }
        savePreferences()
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
