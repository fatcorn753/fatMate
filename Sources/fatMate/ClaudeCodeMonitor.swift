import Foundation

struct SubagentSnapshot: Equatable {
    let id: String
    let state: String       // working | error | waiting
    let activity: String    // code | read | terminal | web | think
}

struct ClaudeCodeSnapshot: Equatable {
    let active: Bool
    let state: String       // error | waiting | question | working | done | idle
    let activity: String    // code | read | terminal | web | delegate | think
    let summary: String
    let sessionCount: Int
    let subagents: [SubagentSnapshot]
}

final class ClaudeCodeMonitor {
    var onChange: ((ClaudeCodeSnapshot) -> Void)?

    private var timer: Timer?
    private(set) var current = ClaudeCodeSnapshot(active: false, state: "idle", activity: "think", summary: "", sessionCount: 0, subagents: [])

    private let claudeDir: URL
    private let roomPendingDir: URL

    private let editTools: Set<String> = ["Edit", "Write", "MultiEdit", "NotebookEdit"]
    private let readTools: Set<String> = ["Read", "Grep", "Glob", "LS"]
    private let termTools: Set<String> = ["Bash", "BashOutput", "KillShell", "Monitor"]
    private let webTools: Set<String> = ["WebSearch", "WebFetch"]
    private let delegateTools: Set<String> = ["Agent", "Task", "SendMessage"]
    private let questionTools: Set<String> = ["AskUserQuestion", "ExitPlanMode"]

    init() {
        let home = FileManager.default.homeDirectoryForCurrentUser
        claudeDir = home.appendingPathComponent(".claude", isDirectory: true)
        roomPendingDir = home.appendingPathComponent(".claude-room/pending", isDirectory: true)
    }

    func start() {
        timer?.invalidate()
        timer = Timer.scheduledTimer(withTimeInterval: 2.0, repeats: true) { [weak self] _ in
            self?.poll()
        }
        if let timer {
            RunLoop.main.add(timer, forMode: .common)
        }
        poll()
    }

    func stop() {
        timer?.invalidate()
        timer = nil
    }

    func poll() {
        DispatchQueue.global(qos: .utility).async { [weak self] in
            guard let self else { return }
            let snapshot = self.scan()
            DispatchQueue.main.async {
                if snapshot != self.current {
                    self.current = snapshot
                    self.onChange?(snapshot)
                }
            }
        }
    }

    private func scan() -> ClaudeCodeSnapshot {
        let fm = FileManager.default
        let sessionsDir = claudeDir.appendingPathComponent("sessions", isDirectory: true)
        guard let files = try? fm.contentsOfDirectory(at: sessionsDir, includingPropertiesForKeys: nil) else {
            return ClaudeCodeSnapshot(active: false, state: "idle", activity: "think", summary: "", sessionCount: 0, subagents: [])
        }

        struct Candidate {
            let priority: Int
            let state: String
            let activity: String
            let summary: String
        }

        var liveCount = 0
        var best: Candidate?
        var activeSubagents: [SubagentSnapshot] = []

        for file in files where file.pathExtension == "json" {
            let stem = file.deletingPathExtension().lastPathComponent
            guard let pid = Int32(stem), pidAlive(pid) else { continue }
            guard let data = try? Data(contentsOf: file),
                  let obj = try? JSONSerialization.jsonObject(with: data) as? [String: Any] else { continue }

            liveCount += 1
            let sessionId = (obj["sessionId"] as? String) ?? ""
            let status = (obj["status"] as? String) ?? "idle"
            let cwd = (obj["cwd"] as? String) ?? ""
            let name = (obj["name"] as? String) ?? URL(fileURLWithPath: cwd).lastPathComponent

            var state = (status == "busy") ? "working" : "idle"
            var activity = "think"
            var summary = name.isEmpty ? "Claude Code" : name

            // hooks の承認待ち印チェック
            if !sessionId.isEmpty && hasPendingMark(sessionId: sessionId) {
                state = "waiting"
                summary = "承認待ち！"
            } else if !sessionId.isEmpty, let logURL = findSessionLog(cwd: cwd, sessionId: sessionId) {
                let parsed = inspectLogTail(url: logURL, isBusy: status == "busy")
                if let s = parsed.state { state = s }
                activity = parsed.activity
                if let msg = parsed.summary { summary = msg }

                // 稼働中のサブエージェント（90秒以内に更新されたログ）を検出
                let subs = scanSubagents(sessionLogURL: logURL)
                activeSubagents.append(contentsOf: subs)
            }

            let prio = priority(of: state)
            if best == nil || prio > best!.priority {
                best = Candidate(priority: prio, state: state, activity: activity, summary: summary)
            }
        }

        guard let best, liveCount > 0 else {
            return ClaudeCodeSnapshot(active: false, state: "idle", activity: "think", summary: "", sessionCount: 0, subagents: [])
        }

        // 全セッション idle ならアプリ連動に譲るため active = false 扱い
        let isEngaged = best.state != "idle"
        return ClaudeCodeSnapshot(
            active: isEngaged,
            state: best.state,
            activity: best.activity,
            summary: best.summary,
            sessionCount: liveCount,
            subagents: Array(activeSubagents.prefix(3))
        )
    }

    private func scanSubagents(sessionLogURL: URL) -> [SubagentSnapshot] {
        let fm = FileManager.default
        let sessionDir = sessionLogURL.deletingPathExtension()
        let subDir = sessionDir.appendingPathComponent("subagents", isDirectory: true)
        guard let files = try? fm.contentsOfDirectory(
            at: subDir,
            includingPropertiesForKeys: [.contentModificationDateKey]
        ) else {
            return []
        }

        let now = Date()
        var out: [SubagentSnapshot] = []
        for f in files where f.pathExtension == "jsonl" && f.lastPathComponent.hasPrefix("agent-") {
            guard let mdate = (try? f.resourceValues(forKeys: [.contentModificationDateKey]))?.contentModificationDate,
                  now.timeIntervalSince(mdate) < 90 else {
                continue
            }
            let parsed = inspectLogTail(url: f, isBusy: true)
            let state = parsed.state ?? "working"
            let id = f.deletingPathExtension().lastPathComponent
            out.append(SubagentSnapshot(id: id, state: state, activity: parsed.activity))
        }
        return out
    }

    private func priority(of state: String) -> Int {
        switch state {
        case "error": return 5
        case "waiting": return 4
        case "question": return 4
        case "working": return 3
        case "done": return 2
        default: return 1
        }
    }

    private func pidAlive(_ pid: Int32) -> Bool {
        if kill(pid, 0) == 0 { return true }
        return errno == EPERM
    }

    private func hasPendingMark(sessionId: String) -> Bool {
        let fm = FileManager.default
        guard let files = try? fm.contentsOfDirectory(at: roomPendingDir, includingPropertiesForKeys: [.contentModificationDateKey]) else {
            return false
        }
        let now = Date()
        for f in files where f.lastPathComponent.hasPrefix(sessionId) && f.pathExtension == "json" {
            if let mdate = (try? f.resourceValues(forKeys: [.contentModificationDateKey]))?.contentModificationDate,
               now.timeIntervalSince(mdate) < 3600 {
                return true
            }
        }
        return false
    }

    private func findSessionLog(cwd: String, sessionId: String) -> URL? {
        let fm = FileManager.default
        let projectsDir = claudeDir.appendingPathComponent("projects", isDirectory: true)
        if !cwd.isEmpty {
            let encoded = cwd.replacingOccurrences(of: "/", with: "-")
                .replacingOccurrences(of: "_", with: "-")
                .replacingOccurrences(of: ".", with: "-")
            let direct = projectsDir.appendingPathComponent(encoded).appendingPathComponent("\(sessionId).jsonl")
            if fm.fileExists(atPath: direct.path) { return direct }
        }
        guard let dirs = try? fm.contentsOfDirectory(at: projectsDir, includingPropertiesForKeys: nil) else {
            return nil
        }
        for d in dirs {
            let candidate = d.appendingPathComponent("\(sessionId).jsonl")
            if fm.fileExists(atPath: candidate.path) { return candidate }
        }
        return nil
    }

    private func inspectLogTail(url: URL, isBusy: Bool) -> (state: String?, activity: String, summary: String?) {
        guard let fh = try? FileHandle(forReadingFrom: url) else {
            return (nil, "think", nil)
        }
        defer { try? fh.close() }

        let size = (try? fh.seekToEnd()) ?? 0
        let tailLen: UInt64 = 64 * 1024
        if size > tailLen {
            try? fh.seek(toOffset: size - tailLen)
        } else {
            try? fh.seek(toOffset: 0)
        }
        guard let data = try? fh.readToEnd(),
              let text = String(data: data, encoding: .utf8) else {
            return (nil, "think", nil)
        }

        var lastTool = ""
        var lastWasText = false
        var lastIsError = false
        var pendingQuestion = false

        let lines = text.split(separator: "\n", omittingEmptySubsequences: true)
        for line in lines.suffix(40) {
            guard let ldata = line.data(using: .utf8),
                  let obj = try? JSONSerialization.jsonObject(with: ldata) as? [String: Any] else { continue }
            guard let msg = obj["message"] as? [String: Any],
                  let content = msg["content"] as? [[String: Any]] else { continue }

            for item in content {
                let type = (item["type"] as? String) ?? ""
                if type == "tool_use" {
                    let name = (item["name"] as? String) ?? ""
                    lastTool = name
                    lastWasText = false
                    lastIsError = false
                    pendingQuestion = questionTools.contains(name)
                } else if type == "tool_result" {
                    lastIsError = (item["is_error"] as? Bool) ?? false
                    pendingQuestion = false
                } else if type == "text" {
                    lastWasText = true
                }
            }
        }

        if pendingQuestion {
            return ("question", "think", "質問に答えて〜")
        }
        if lastIsError && isBusy {
            return ("error", "think", "エラーが出たよ！")
        }
        if isBusy {
            let act = activityOf(tool: lastTool, lastWasText: lastWasText)
            return ("working", act, nil)
        }
        return (nil, "think", nil)
    }

    private func activityOf(tool: String, lastWasText: Bool) -> String {
        if lastWasText || tool.isEmpty { return "think" }
        if editTools.contains(tool) { return "code" }
        if readTools.contains(tool) { return "read" }
        if termTools.contains(tool) { return "terminal" }
        let low = tool.lowercased()
        if webTools.contains(tool) || low.contains("browser") || low.contains("chrome") { return "web" }
        if delegateTools.contains(tool) { return "delegate" }
        return "think"
    }
}
