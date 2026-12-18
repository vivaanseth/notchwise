// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (C) 2026 Vorssaint

import AppKit
import SwiftUI

/// Apple's own Liquid Glass (macOS 26), reached while the app runs.
///
/// The app is built with whatever SDK the building Mac has. Before the
/// macOS 26 SDK there is no glass API to call, and every `glassEffect` in
/// the app sits behind `#if compiler(>=6.2)`, so such a build never drew
/// Apple's glass even on a Mac that has it. AppKit's glass view is looked up
/// by name instead: on macOS 26 the system draws it from whatever lies
/// behind, with no screen capture of the app's own; anywhere else nothing
/// is found and the app keeps its own surfaces.
enum SystemGlass {
    private static let viewClass: NSObject.Type? = NSClassFromString("NSGlassEffectView") as? NSObject.Type

    /// Whether this Mac draws Apple's glass.
    static let isAvailable: Bool = {
        let tahoe = OperatingSystemVersion(majorVersion: 26, minorVersion: 0, patchVersion: 0)
        return ProcessInfo.processInfo.isOperatingSystemAtLeast(tahoe) && viewClass != nil
    }()

    /// The glass's two looks: the standard one, and the clearer one over
    /// media.
    enum Style: Int {
        case regular = 0
        case clear = 1
    }

    /// A glass view, or nil where the system has none.
    static func makeView() -> NSView? {
        guard isAvailable, let type = viewClass else { return nil }
        return type.init() as? NSView
    }

    /// Sets one of the glass's properties only where the view has it, so an
    /// AppKit that renames one leaves plain glass rather than an exception.
    static func set(_ view: NSView, _ key: String, _ value: Any?) {
        let setter = "set" + key.prefix(1).uppercased() + key.dropFirst() + ":"
        guard view.responds(to: NSSelectorFromString(setter)) else { return }
        view.setValue(value, forKey: key)
    }
}

/// Apple's Liquid Glass as a SwiftUI background, in a rounded rectangle or
/// a capsule. Before macOS 26 it draws nothing, so callers check
/// `SystemGlass.isAvailable` and keep their own surface otherwise.
struct SystemGlassView: NSViewRepresentable {
    var cornerRadius: CGFloat = 0
    var capsule = false
    var style: SystemGlass.Style = .regular
    var tint: NSColor? = nil

    func makeNSView(context: Context) -> SystemGlassHostView { SystemGlassHostView() }

    func updateNSView(_ view: SystemGlassHostView, context: Context) {
        view.configure(cornerRadius: cornerRadius, capsule: capsule, style: style, tint: tint)
    }
}

/// Holds the glass and keeps it the size of the space SwiftUI gives it.
/// Decoration only: clicks pass through to what is drawn over it.
final class SystemGlassHostView: NSView {
    private let glass = SystemGlass.makeView()
    private var cornerRadius: CGFloat = 0
    private var capsule = false
    private var style = SystemGlass.Style.regular
    private var tint: NSColor?

    override init(frame: NSRect) {
        super.init(frame: frame)
        wantsLayer = true
        if let glass {
            glass.autoresizingMask = [.width, .height]
            glass.frame = bounds
            addSubview(glass)
        }
    }

    required init?(coder: NSCoder) { nil }

    override func hitTest(_ point: NSPoint) -> NSView? { nil }

    func configure(cornerRadius: CGFloat, capsule: Bool, style: SystemGlass.Style, tint: NSColor?) {
        guard cornerRadius != self.cornerRadius || capsule != self.capsule || style != self.style || tint != self.tint else { return }
        self.cornerRadius = cornerRadius
        self.capsule = capsule
        self.style = style
        self.tint = tint
        apply()
    }

    override func layout() {
        super.layout()
        glass?.frame = bounds
        apply()
    }

    private func apply() {
        guard let glass else { return }
        let radius = capsule ? min(bounds.width, bounds.height) / 2 : cornerRadius
        SystemGlass.set(glass, "cornerRadius", radius)
        SystemGlass.set(glass, "style", style.rawValue)
        SystemGlass.set(glass, "tintColor", tint)
    }
}

extension View {
    /// Apple's Liquid Glass behind the view where the Mac draws it, in a
    /// rounded rectangle, or a capsule with `capsule`.
    func systemGlassBackground(cornerRadius: CGFloat = 0, capsule: Bool = false,
                               style: SystemGlass.Style = .regular, tint: NSColor? = nil) -> some View {
        background(SystemGlassView(cornerRadius: cornerRadius, capsule: capsule, style: style, tint: tint)
            .allowsHitTesting(false)
            .accessibilityHidden(true))
    }
}
