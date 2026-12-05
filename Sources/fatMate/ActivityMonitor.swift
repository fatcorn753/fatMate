import AppKit
import CoreGraphics

struct UserActivitySnapshot: Equatable {
    let state: String       // working | relax | idle
    let activity: String    // code | terminal | web | read | think
    let appName: String
}

final class ActivityMonitor {
    var onChange: ((UserActivitySnapshot) -> Void)?
    var relaxThresholdSeconds: TimeInterval = 12
    var idleThresholdSeconds: TimeInterval = 120
    var propMaxDuration: TimeInterval = 20       // 1回あたりの小物表示時間
    var propCooldownDuration: TimeInterval = 180 // 同じアプリ内で一度しまった後の待機時間（3分）

    private var timer: Timer?
    private var observer: NSObjectProtocol?
    private(set) var current = UserActivitySnapshot(state: "relax", activity: "think", appName: "")

    private var lastAppBundle = ""
    private var propShowingSince: TimeInterval?
    private var propCooldownUntil: TimeInterval = 0

    func start() {
        observer = NSWorkspace.shared.notificationCenter.addObserver(
            forName: NSWorkspace.didActivateApplicationNotification,
            object: nil,
            queue: .main
        ) { [weak self] _ in
            self?.poll()
        }

        timer = Timer.scheduledTimer(withTimeInterval: 1.0, repeats: true) { [weak self] _ in
            self?.poll()
        }
        if let timer {
            RunLoop.main.add(timer, forMode: .common)
        }
        poll()
    }

    func stop() {
        if let observer {
            NSWorkspace.shared.notificationCenter.removeObserver(observer)
            self.observer = nil
        }
        timer?.invalidate()
        timer = nil
    }

    func poll() {
        let now = ProcessInfo.processInfo.systemUptime
        let idleSec = CGEventSource.secondsSinceLastEventType(.combinedSessionState, eventType: CGEventType(rawValue: ~0)!)
        let app = NSWorkspace.shared.frontmostApplication
        let bundle = (app?.bundleIdentifier ?? "").lowercased()
        let name = app?.localizedName ?? ""
        let lowerName = name.lowercased()

        // 別アプリに切り替えたら小物の表示タイマーとクールダウンをリセット
        if bundle != lastAppBundle {
            lastAppBundle = bundle
            propShowingSince = nil
            propCooldownUntil = 0
        }

        // 深夜（22時〜4時）は少し眠そうになりやすくする
        let hour = Calendar.current.component(.hour, from: Date())
        let effectiveIdle = (hour >= 22 || hour < 5) ? min(idleThresholdSeconds, 60) : idleThresholdSeconds

        let snapshot: UserActivitySnapshot
        if idleSec >= effectiveIdle {
            propShowingSince = nil
            snapshot = UserActivitySnapshot(state: "idle", activity: "think", appName: name)
        } else if idleSec >= relaxThresholdSeconds {
            // 道具を出している途中で手を止めたらしまい、同じアプリ内ですぐ再登場させない
            if propShowingSince != nil {
                propShowingSince = nil
                propCooldownUntil = now + propCooldownDuration
            }
            snapshot = UserActivitySnapshot(state: "relax", activity: "think", appName: name)
        } else {
            let (rawState, rawActivity) = classify(bundle: bundle, name: lowerName)
            if rawState == "working" {
                if now < propCooldownUntil {
                    snapshot = UserActivitySnapshot(state: "relax", activity: "think", appName: name)
                } else {
                    if propShowingSince == nil {
                        propShowingSince = now
                    }
                    if let started = propShowingSince, (now - started) >= propMaxDuration {
                        propShowingSince = nil
                        propCooldownUntil = now + propCooldownDuration
                        snapshot = UserActivitySnapshot(state: "relax", activity: "think", appName: name)
                    } else {
                        snapshot = UserActivitySnapshot(state: rawState, activity: rawActivity, appName: name)
                    }
                }
            } else {
                propShowingSince = nil
                snapshot = UserActivitySnapshot(state: rawState, activity: rawActivity, appName: name)
            }
        }

        if snapshot != current {
            current = snapshot
            onChange?(snapshot)
        }
    }

    private func classify(bundle: String, name: String) -> (String, String) {
        let codeKeys = [
            "vscode", "com.microsoft.vscode", "cursor", "antigravity", "xcode",
            "zed", "windsurf", "jetbrains", "intellij", "pycharm", "webstorm",
            "sublime", "neovide", "nova", "android.studio", "fleet"
        ]
        if matches(bundle, name, codeKeys) {
            return ("working", "code")
        }

        let termKeys = [
            "com.apple.terminal", "iterm", "ghostty", "warp", "kitty",
            "alacritty", "wezterm", "hyper", "rio", "tabby"
        ]
        if matches(bundle, name, termKeys) {
            return ("working", "terminal")
        }

        let webKeys = [
            "safari", "chrome", "arc", "firefox", "brave", "edgemac",
            "vivaldi", "orion", "opera", "dia", "zen"
        ]
        if matches(bundle, name, webKeys) {
            return ("working", "web")
        }

        let readKeys = [
            "com.apple.preview", "ibooks", "books", "pdf", "obsidian", "notion",
            "bear", "craft", "pages", "word", "kindle", "goodnotes", "anki",
            "zotero", "skim", "mdview"
        ]
        if matches(bundle, name, readKeys) {
            return ("working", "read")
        }

        let thinkKeys = [
            "slack", "discord", "messages", "mail", "line", "claude",
            "chatgpt", "notes", "freeform", "figma", "miro"
        ]
        if matches(bundle, name, thinkKeys) {
            return ("working", "think")
        }

        return ("relax", "think")
    }

    private func matches(_ bundle: String, _ name: String, _ keywords: [String]) -> Bool {
        for k in keywords {
            if bundle.contains(k) || name.contains(k) {
                return true
            }
        }
        return false
    }
}
