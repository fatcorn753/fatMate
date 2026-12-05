import AppKit
import Foundation

final class MusicMonitor {
    var onChange: ((Bool) -> Void)?
    private(set) var isPlaying = false

    private var timer: Timer?
    private var isChecking = false

    func start() {
        timer?.invalidate()
        timer = Timer.scheduledTimer(withTimeInterval: 4.0, repeats: true) { [weak self] _ in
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
        guard !isChecking else { return }

        // 起動しているアプリだけを確認する（未起動のアプリを AppleScript で起こさない）
        let running = Set(NSWorkspace.shared.runningApplications.compactMap { $0.bundleIdentifier })
        let hasMusic = running.contains("com.apple.Music")
        let hasSpotify = running.contains("com.spotify.client")

        if !hasMusic && !hasSpotify {
            update(playing: false)
            return
        }

        isChecking = true
        DispatchQueue.global(qos: .utility).async { [weak self] in
            defer {
                DispatchQueue.main.async { self?.isChecking = false }
            }
            var playing = false
            if hasMusic && Self.checkPlayer(appName: "Music") {
                playing = true
            } else if hasSpotify && Self.checkPlayer(appName: "Spotify") {
                playing = true
            }
            DispatchQueue.main.async {
                self?.update(playing: playing)
            }
        }
    }

    private func update(playing: Bool) {
        if playing != isPlaying {
            isPlaying = playing
            onChange?(playing)
        }
    }

    private static func checkPlayer(appName: String) -> Bool {
        let proc = Process()
        proc.executableURL = URL(fileURLWithPath: "/usr/bin/osascript")
        proc.arguments = ["-e", "tell application \"\(appName)\" to get player state as string"]
        let pipe = Pipe()
        proc.standardOutput = pipe
        proc.standardError = Pipe()
        do {
            try proc.run()
            proc.waitUntilExit()
            guard proc.terminationStatus == 0 else { return false }
            let data = pipe.fileHandleForReading.readDataToEndOfFile()
            let out = (String(data: data, encoding: .utf8) ?? "").trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
            return out == "playing"
        } catch {
            return false
        }
    }
}
