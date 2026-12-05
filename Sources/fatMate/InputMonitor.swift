import AppKit
import ApplicationServices

final class InputMonitor {
    var onKeystroke: (() -> Void)?

    private var globalMonitor: Any?
    private var lastKeystrokeTime: TimeInterval = 0

    var isAccessibilityGranted: Bool {
        AXIsProcessTrusted()
    }

    func start() {
        stop()
        globalMonitor = NSEvent.addGlobalMonitorForEvents(matching: .keyDown) { [weak self] _ in
            guard let self else { return }
            let now = ProcessInfo.processInfo.systemUptime
            if now - self.lastKeystrokeTime < 0.08 { return }
            self.lastKeystrokeTime = now
            DispatchQueue.main.async {
                self.onKeystroke?()
            }
        }
    }

    func stop() {
        if let globalMonitor {
            NSEvent.removeMonitor(globalMonitor)
            self.globalMonitor = nil
        }
    }

    func requestAccessibilityPrompt() {
        let key = kAXTrustedCheckOptionPrompt.takeUnretainedValue() as String
        let options = [key: true] as CFDictionary
        _ = AXIsProcessTrustedWithOptions(options)
    }

    func openAccessibilitySettings() {
        if let url = URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_Accessibility") {
            NSWorkspace.shared.open(url)
        }
    }
}
