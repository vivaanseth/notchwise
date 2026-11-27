// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (C) 2026 Vorssaint

import AppKit
import Foundation

/// The resting island steps aside for status items a menu bar manager such
/// as Ice reveals under it, and only for those.
enum NotchStatusItemClearanceTests {
    static func run(_ suite: TestSuite) {
        let screen = CGRect(x: 0, y: 0, width: 1440, height: 900)
        let island = CGRect(x: 599, y: 875, width: 241, height: 25)
        let level = Int(CGWindowLevelForKey(.statusWindow))
        func window(_ number: Int, x: CGFloat, width: CGFloat, y: CGFloat = 0, height: CGFloat = 24,
                    layer: Int? = nil, alpha: Double = 1) -> [String: Any] {
            [kCGWindowNumber as String: number, kCGWindowLayer as String: layer ?? level,
             kCGWindowAlpha as String: alpha,
             kCGWindowBounds as String: ["X": x, "Y": y, "Width": width, "Height": height] as [String: CGFloat]]
        }
        func covers(_ windows: [[String: Any]], own: Set<Int> = []) -> Bool {
            NotchMenuBarSpace.statusItemsOverlap(island, windows: windows, screen: screen, barHeight: 24,
                                                 primaryTop: 900, ownWindows: own)
        }
        suite.expect(covers([window(1, x: 795, width: 44)]), "a revealed item under the island covers it")
        suite.expect(!covers([window(2, x: 839, width: 33)]), "an item touching the island's edge leaves it room")
        suite.expect(!NotchMenuBarSpace.statusItemsOverlap(CGRect(x: 589, y: 875, width: 261, height: 25),
                                                          windows: [window(10, x: 839, width: 33)], screen: screen,
                                                          barHeight: 24, primaryTop: 900, ownWindows: []),
                     "a wider island clipping a neighbour's empty margin leaves it be")
        suite.expect(covers([window(11, x: 820, width: 44)]), "an item half under the island covers it")
        suite.expect(!covers([window(3, x: 599, width: 241, height: 25, layer: level + 1)], own: [3]),
                     "the island's own window never covers it")
        suite.expect(!covers([window(4, x: -60, width: 1500)]), "a manager's separator, grown across the bar, does not count")
        suite.expect(!covers([window(5, x: 680, width: 300, y: 814, height: 80)]), "a window taller than the bar is no status item")
        suite.expect(!covers([window(6, x: 700, width: 40, y: -148)]), "an item in another display's bar leaves this island be")
        suite.expect(!covers([window(7, x: 700, width: 40, alpha: 0)]), "an invisible item covers nothing")
        suite.expect(!covers([window(8, x: 700, width: 40, layer: 0)]), "an ordinary window is no status item")
        var indicator = window(9, x: 795, width: 44)
        indicator[kCGWindowName as String] = NotchMenuBarSpace.privacyIndicatorName
        suite.expect(!covers([indicator]),
                     "the privacy indicator, which the island's own music bars can light, never moves it aside")
    }
}
