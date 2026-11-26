// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (C) 2026 Vorssaint

import AppKit
import Foundation

enum NotchBackdropToneTests {
    static func run(_ suite: TestSuite) {
        mappingContracts(suite)
        lumaContracts(suite)
        hysteresisContracts(suite)
        fallbackContracts(suite)
    }

    private static func mappingContracts(_ suite: TestSuite) {
        let screen = CGRect(x: 0, y: 0, width: 1440, height: 900)
        let band = CGRect(x: 620, y: 860, width: 200, height: 40)
        let same = NotchBackdropTone.unitRect(island: band, screen: screen, imageSize: CGSize(width: 2880, height: 1800))
        suite.expect(abs(same.minX - 620.0 / 1440) < 0.0001 && abs(same.minY) < 0.0001
                     && abs(same.height - 40.0 / 900) < 0.0001,
                     "a wallpaper shaped like the display maps the island's band straight across, from its top")
        // Wider than the display: Fill Screen crops its sides evenly.
        let wide = NotchBackdropTone.unitRect(island: band, screen: screen, imageSize: CGSize(width: 2000, height: 1000))
        suite.expect(abs(wide.minX - 800.0 / 1800) < 0.0001 && abs(wide.width - 200.0 / 1800) < 0.0001,
                     "a wider wallpaper is read where Fill Screen draws it, its sides cropped")
        // A second display above and to the right still reads from its own top.
        let other = CGRect(x: 1440, y: 900, width: 1920, height: 1080)
        let raised = NotchBackdropTone.unitRect(island: CGRect(x: 2300, y: 1940, width: 200, height: 40), screen: other,
                                                imageSize: CGSize(width: 1920, height: 1080))
        suite.expect(abs(raised.minY) < 0.0001 && abs(raised.minX - 860.0 / 1920) < 0.0001,
                     "a display placed elsewhere maps its own band, in its own coordinates")
        suite.expect(NotchBackdropTone.unitRect(island: band, screen: .zero, imageSize: CGSize(width: 10, height: 10)).isNull,
                     "a display with no size gives nothing to read")
    }

    private static func lumaContracts(_ suite: TestSuite) {
        guard let image = halves() else {
            suite.expect(false, "a test picture can be drawn")
            return
        }
        let top = NotchBackdropTone.luma(of: image, in: CGRect(x: 0, y: 0, width: 1, height: 0.5)) ?? 1
        let bottom = NotchBackdropTone.luma(of: image, in: CGRect(x: 0, y: 0.5, width: 1, height: 0.5)) ?? 0
        suite.expect(top < 0.02, "a black band reads black")
        suite.expect(bottom > 0.98, "a white band reads white")
        suite.expect(NotchBackdropTone.luma(of: image, in: .null) == nil, "nothing to read reads nothing")
    }

    private static func hysteresisContracts(_ suite: TestSuite) {
        suite.expect(NotchBackdropTone.isDark(luma: 0.05, wasDark: false), "a near-black backdrop is dark")
        suite.expect(!NotchBackdropTone.isDark(luma: 0.6, wasDark: true), "a light backdrop is light")
        suite.expect(NotchBackdropTone.isDark(luma: 0.2, wasDark: true) && !NotchBackdropTone.isDark(luma: 0.2, wasDark: false),
                     "a backdrop on the line keeps the edge as it was, so it never flickers")
    }

    private static func fallbackContracts(_ suite: TestSuite) {
        if let dark = NSAppearance(named: .darkAqua), let light = NSAppearance(named: .aqua) {
            suite.expect(NotchBackdropTone.fallbackIsDark(appearance: dark) && !NotchBackdropTone.fallbackIsDark(appearance: light),
                         "without a wallpaper to read, the menu bar is as dark as the appearance")
        }
    }

    /// Black above, white below.
    private static func halves() -> CGImage? {
        let width = 64, height = 32
        guard let space = CGColorSpace(name: CGColorSpace.sRGB),
              let context = CGContext(data: nil, width: width, height: height, bitsPerComponent: 8, bytesPerRow: 0,
                                      space: space, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue) else { return nil }
        // A context's origin is at the bottom left.
        context.setFillColor(CGColor(srgbRed: 1, green: 1, blue: 1, alpha: 1))
        context.fill(CGRect(x: 0, y: 0, width: width, height: height / 2))
        context.setFillColor(CGColor(srgbRed: 0, green: 0, blue: 0, alpha: 1))
        context.fill(CGRect(x: 0, y: height / 2, width: width, height: height / 2))
        return context.makeImage()
    }
}
