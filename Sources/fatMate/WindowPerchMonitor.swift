import AppKit
import CoreGraphics

struct PerchSurface {
    let windowNumber: Int
    let ownerName: String
    let minX: CGFloat
    let maxX: CGFloat
    let topY: CGFloat // AppKit 座標系（左下原点）でのウィンドウ上端 Y
    let rect: CGRect  // AppKit 座標系でのウィンドウ矩形（重なり判定用）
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

            let appKitRect = CGRect(
                x: cgRect.origin.x,
                y: primaryHeight - (cgRect.origin.y + cgRect.height),
                width: cgRect.width,
                height: cgRect.height
            )

            result.append(PerchSurface(
                windowNumber: windowNumber,
                ownerName: owner,
                minX: minX,
                maxX: maxX,
                topY: topY,
                rect: appKitRect
            ))
        }

        cachedSurfaces = result
        return result
    }

    func surface(for windowNumber: Int) -> PerchSurface? {
        surfaces().first(where: { $0.windowNumber == windowNumber })
    }

    /// 落下中に通過したウィンドウ上端があれば返す（手前のウィンドウに隠れていないもののみ）
    func landingSurface(x: CGFloat, prevY: CGFloat, nextY: CGFloat) -> PerchSurface? {
        let list = surfaces()
        for (idx, s) in list.enumerated() {
            if x >= s.minX && x <= s.maxX {
                if prevY >= s.topY - 6 && nextY <= s.topY + 4 {
                    if !isOccluded(x: x, y: s.topY - 2, byFrontSurfaces: list[..<idx]) {
                        return s
                    }
                }
            }
        }
        return nil
    }

    /// ドラッグ中に真下にある着地候補ウィンドウ（最も近く、隠れていないもの）を返す
    func nearestSurfaceBelow(x: CGFloat, y: CGFloat) -> PerchSurface? {
        let list = surfaces()
        var best: PerchSurface?
        for (idx, s) in list.enumerated() {
            guard x >= s.minX && x <= s.maxX else { continue }
            guard s.topY <= y + 18 else { continue }
            if isOccluded(x: x, y: s.topY - 2, byFrontSurfaces: list[..<idx]) { continue }
            if best == nil || s.topY > best!.topY {
                best = s
            }
        }
        return best
    }

    /// 自律ジャンプで飛び乗れる近くのウィンドウ上端候補を返す
    func jumpCandidate(from x: CGFloat, y: CGFloat, excludeWindow: Int?) -> (surface: PerchSurface, targetX: CGFloat)? {
        let list = surfaces()
        var candidates: [(PerchSurface, CGFloat)] = []
        for (idx, s) in list.enumerated() {
            if let ex = excludeWindow, s.windowNumber == ex { continue }
            let dy = s.topY - y
            guard dy >= 50 && dy <= 920 else { continue }
            let clampedX = max(s.minX + 18, min(s.maxX - 18, x + CGFloat.random(in: -140...140)))
            let dx = abs(clampedX - x)
            guard dx <= 560 else { continue }
            if isOccluded(x: clampedX, y: s.topY - 2, byFrontSurfaces: list[..<idx]) { continue }
            candidates.append((s, clampedX))
        }
        return candidates.randomElement()
    }

    private func isOccluded(x: CGFloat, y: CGFloat, byFrontSurfaces front: ArraySlice<PerchSurface>) -> Bool {
        let pt = CGPoint(x: x, y: y)
        for f in front {
            if f.rect.contains(pt) {
                return true
            }
        }
        return false
    }

    private func screenContaining(x: CGFloat, y: CGFloat) -> NSScreen? {
        let pt = NSPoint(x: x, y: y)
        return NSScreen.screens.first(where: { $0.frame.contains(pt) }) ?? NSScreen.main
    }
}
