import AppKit
import CoreGraphics

struct PerchSurface {
    let windowNumber: Int
    let ownerName: String
    let minX: CGFloat
    let maxX: CGFloat
    let topY: CGFloat // AppKit 座標系（左下原点）でのウィンドウ上端 Y
}

final class WindowPerchMonitor {
    private let ownPID = ProcessInfo.processInfo.processIdentifier
    private var cachedSurfaces: [PerchSurface] = []
    private var lastFetchTime: TimeInterval = 0

    /// 画面上に表示されている通常ウィンドウの上端リストを取得（AppKit 座標系）
    func surfaces(forceRefresh: Bool = false) -> [PerchSurface] {
        let now = ProcessInfo.processInfo.systemUptime
        if !forceRefresh && (now - lastFetchTime) < 0.08 {
            return cachedSurfaces
        }
        lastFetchTime = now

        guard let primaryHeight = NSScreen.screens.first?.frame.height else {
            cachedSurfaces = []
            return []
        }

        let options: CGWindowListOption = [.optionOnScreenOnly, .excludeDesktopElements]
        guard let infoList = CGWindowListCopyWindowInfo(options, kCGNullWindowID) as? [[String: Any]] else {
            cachedSurfaces = []
            return []
        }

        var result: [PerchSurface] = []
        for info in infoList {
            guard let layer = info[kCGWindowLayer as String] as? Int, layer == 0 else { continue }
            guard let pid = info[kCGWindowOwnerPID as String] as? pid_t, pid != ownPID else { continue }
            guard let windowNumber = info[kCGWindowNumber as String] as? Int else { continue }
            guard let alpha = info[kCGWindowAlpha as String] as? Double, alpha > 0.1 else { continue }
            guard let boundsDict = info[kCGWindowBounds as String] as? NSDictionary else { continue }

            var cgRect = CGRect.zero
            guard CGRectMakeWithDictionaryRepresentation(boundsDict, &cgRect) else { continue }
            if cgRect.width < 180 || cgRect.height < 100 { continue }

            let owner = (info[kCGWindowOwnerName as String] as? String) ?? ""
            if owner == "Window Server" || owner == "Dock" || owner == "Wallpaper" { continue }

            // CG 座標（メイン画面左上原点） -> AppKit 座標（メイン画面左下原点）
            let topY = primaryHeight - cgRect.origin.y
            let minX = cgRect.origin.x + 28
            let maxX = cgRect.origin.x + cgRect.width - 28
            if maxX <= minX { continue }

            // 画面の一番上に張り付いているフルスクリーン系は頭が切れるので除外
            if let screen = screenContaining(x: (minX + maxX) / 2, y: topY),
               topY > screen.visibleFrame.maxY - 64 {
                continue
            }

            result.append(PerchSurface(
                windowNumber: windowNumber,
                ownerName: owner,
                minX: minX,
                maxX: maxX,
                topY: topY
            ))
        }

        cachedSurfaces = result
        return result
    }

    func surface(for windowNumber: Int) -> PerchSurface? {
        surfaces().first(where: { $0.windowNumber == windowNumber })
    }

    /// 落下中に通過したウィンドウ上端があれば返す（手前のウィンドウ優先）
    func landingSurface(x: CGFloat, prevY: CGFloat, nextY: CGFloat) -> PerchSurface? {
        for s in surfaces() {
            if x >= s.minX && x <= s.maxX {
                if prevY >= s.topY - 6 && nextY <= s.topY + 4 {
                    return s
                }
            }
        }
        return nil
    }

    private func screenContaining(x: CGFloat, y: CGFloat) -> NSScreen? {
        let pt = NSPoint(x: x, y: y)
        return NSScreen.screens.first(where: { $0.frame.contains(pt) }) ?? NSScreen.main
    }
}
