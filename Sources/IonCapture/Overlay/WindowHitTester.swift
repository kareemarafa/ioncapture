import AppKit

/// A capturable window on screen, from the CGWindowList (front-to-back order).
struct HitTestWindow {
    let windowID: CGWindowID
    /// Global top-left-origin points (CG coordinates, as reported by kCGWindowBounds).
    let bounds: CGRect
    let title: String
    let appName: String
}

/// Front-to-back window hit testing for window-pick mode. CGWindowList is used
/// (rather than SCShareableContent) because its z-order is documented.
enum WindowHitTester {

    /// Windows eligible for capture: on screen, normal layer, not ours,
    /// and large enough to be a real window.
    static func capturableWindows() -> [HitTestWindow] {
        let options: CGWindowListOption = [.optionOnScreenOnly, .excludeDesktopElements]
        guard let info = CGWindowListCopyWindowInfo(options, kCGNullWindowID)
            as? [[CFString: Any]]
        else {
            return []
        }

        let ownPID = ProcessInfo.processInfo.processIdentifier
        return info.compactMap { entry in
            guard
                let windowID = entry[kCGWindowNumber] as? CGWindowID,
                let layer = entry[kCGWindowLayer] as? Int, layer == 0,
                let ownerPID = entry[kCGWindowOwnerPID] as? pid_t, ownerPID != ownPID,
                let boundsDict = entry[kCGWindowBounds] as? [String: CGFloat]
            else {
                return nil
            }
            let bounds = CGRect(
                x: boundsDict["X"] ?? 0,
                y: boundsDict["Y"] ?? 0,
                width: boundsDict["Width"] ?? 0,
                height: boundsDict["Height"] ?? 0)
            guard bounds.width >= 40, bounds.height >= 40 else { return nil }
            return HitTestWindow(
                windowID: windowID,
                bounds: bounds,
                title: entry[kCGWindowName] as? String ?? "",
                appName: entry[kCGWindowOwnerName] as? String ?? "")
        }
    }

    /// Frontmost capturable window under a global top-left-origin point.
    static func window(
        at globalTopLeftPoint: CGPoint,
        in windows: [HitTestWindow]
    ) -> HitTestWindow? {
        windows.first { $0.bounds.contains(globalTopLeftPoint) }
    }
}
