// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (C) 2026 Vorssaint

import AppKit
import ApplicationServices

/// Geometry only: never reads menu titles, opens menus or requests permission.
/// Run off-main. Missing geometry fails closed rather than covering a menu.
enum NotchMenuBarSpace {
    static func measure(pid: pid_t, geometry: NotchGeometry, primaryTop: CGFloat,
                        ownWindow: Int) -> CGFloat? {
        guard AXIsProcessTrusted() else { return nil }
        let app = AXUIElementCreateApplication(pid)
        AXUIElementSetMessagingTimeout(app, 0.15)
        guard let rawMenu = value(app, kAXMenuBarAttribute),
              CFGetTypeID(rawMenu) == AXUIElementGetTypeID() else { return nil }
        let menu = unsafeBitCast(rawMenu, to: AXUIElement.self)
        guard let rawItems = value(menu, kAXChildrenAttribute),
              CFGetTypeID(rawItems) == CFArrayGetTypeID(),
              let items = rawItems as? [AXUIElement], !items.isEmpty, items.count <= 64 else { return nil }
        let deadline = Date().addingTimeInterval(0.25)
        var menuItems: [CGRect] = []
        for item in items {
            guard Date() < deadline, let rect = frame(item, primaryTop: primaryTop) else { return nil }
            menuItems.append(rect)
        }
        var statusItems: [CGRect] = []
        guard let windows = CGWindowListCopyWindowInfo(.optionOnScreenOnly, kCGNullWindowID) as? [[String: Any]] else { return nil }
        for window in windows {
            guard let number = window[kCGWindowNumber as String] as? Int, number != ownWindow,
                  let layer = window[kCGWindowLayer as String] as? Int,
                  layer >= Int(CGWindowLevelForKey(.statusWindow)),
                  layer <= Int(CGWindowLevelForKey(.statusWindow)) + 1,
                  (window[kCGWindowAlpha as String] as? Double ?? 1) > 0,
                  let bounds = window[kCGWindowBounds as String] as? [String: CGFloat],
                  let x = bounds["X"], let y = bounds["Y"],
                  let width = bounds["Width"], let height = bounds["Height"],
                  width > 0, width < geometry.screen.width - 2,
                  height > 0, height <= geometry.menuBarHeight + 2 else { continue }
            statusItems.append(CGRect(x: x, y: primaryTop - y - height, width: width, height: height))
        }
        // AX may describe only another display's menu bar. Require an item on
        // the selected display before status items can further constrain it.
        return NotchMenuBarLayout.measuredSideRoom(screen: geometry.screen, cameraWidth: geometry.cameraWidth,
                                                   barHeight: geometry.menuBarHeight,
                                                   menuItems: menuItems, statusItems: statusItems)
    }

    /// Whether a status item on the island's display reaches under `island`,
    /// as a menu bar manager such as Ice puts its hidden items back in the
    /// bar beside it. Only the bar's own windows count: items the width of a
    /// status item and no taller than the bar; a manager's separator, grown
    /// to push items off the screen, does not.
    static let minimumOverlap: CGFloat = 8
    /// The system's privacy indicator, which no manager reveals or hides and
    /// which the island's own live music bars light while they listen: the
    /// island stepping aside for it would let the bars stop, the indicator
    /// go, and the island come back, over and over.
    static let privacyIndicatorName = "AudioVideoModule"

    static func statusItemsOverlap(_ island: CGRect, screen: CGRect, barHeight: CGFloat, primaryTop: CGFloat,
                                   ownWindows: Set<Int>) -> Bool {
        guard let windows = CGWindowListCopyWindowInfo(.optionOnScreenOnly, kCGNullWindowID) as? [[String: Any]]
        else { return false }
        return statusItemsOverlap(island, windows: windows, screen: screen, barHeight: barHeight,
                                  primaryTop: primaryTop, ownWindows: ownWindows)
    }

    /// The same, over a window list as the window server describes it.
    static func statusItemsOverlap(_ island: CGRect, windows: [[String: Any]], screen: CGRect, barHeight: CGFloat,
                                   primaryTop: CGFloat, ownWindows: Set<Int>) -> Bool {
        let band = CGRect(x: island.minX, y: screen.maxY - barHeight, width: island.width, height: barHeight)
        let level = Int(CGWindowLevelForKey(.statusWindow))
        for window in windows {
            guard let number = window[kCGWindowNumber as String] as? Int, !ownWindows.contains(number),
                  let layer = window[kCGWindowLayer as String] as? Int, layer >= level, layer <= level + 1,
                  (window[kCGWindowAlpha as String] as? Double ?? 1) > 0,
                  let bounds = window[kCGWindowBounds as String] as? [String: CGFloat],
                  let x = bounds["X"], let y = bounds["Y"],
                  let width = bounds["Width"], let height = bounds["Height"],
                  width > 0, width < screen.width - 2, height > 0, height <= barHeight + 2,
                  window[kCGWindowName as String] as? String != privacyIndicatorName else { continue }
            // An item's window is wider than its icon, so the island may
            // clip a neighbour's empty margin; an item counts once a good
            // part of it is under the island.
            let shared = CGRect(x: x, y: primaryTop - y - height, width: width, height: height).intersection(band)
            if !shared.isNull, shared.height > 0, shared.width >= max(minimumOverlap, width * 0.4) { return true }
        }
        return false
    }

    private static func value(_ element: AXUIElement, _ attribute: String) -> CFTypeRef? {
        var result: CFTypeRef?
        guard AXUIElementCopyAttributeValue(element, attribute as CFString, &result) == .success else { return nil }
        return result
    }

    private static func frame(_ element: AXUIElement, primaryTop: CGFloat) -> CGRect? {
        guard let rawPosition = value(element, kAXPositionAttribute), CFGetTypeID(rawPosition) == AXValueGetTypeID(),
              let rawSize = value(element, kAXSizeAttribute), CFGetTypeID(rawSize) == AXValueGetTypeID() else { return nil }
        let position = unsafeBitCast(rawPosition, to: AXValue.self)
        let size = unsafeBitCast(rawSize, to: AXValue.self)
        var point = CGPoint.zero
        var dimensions = CGSize.zero
        guard AXValueGetValue(position, .cgPoint, &point), AXValueGetValue(size, .cgSize, &dimensions),
              point.x.isFinite, point.y.isFinite, dimensions.width.isFinite, dimensions.height.isFinite,
              dimensions.width > 0, dimensions.height > 0 else { return nil }
        return CGRect(x: point.x, y: primaryTop - point.y - dimensions.height,
                      width: dimensions.width, height: dimensions.height)
    }
}
