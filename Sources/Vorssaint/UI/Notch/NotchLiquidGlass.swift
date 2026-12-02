// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (C) 2026 Vorssaint

import AppKit
import CoreImage
import CoreText
import CoreVideo
import Metal
import MetalKit
import SwiftUI

/// Liquid Glass drawn by the app's own Metal shaders (Shaders/Glass.metal),
/// so the island and the lock screen bend what lies behind them on every
/// macOS the app runs on, not only where the system offers glass.
enum NotchLiquidGlass {
    static let libraryURL: URL? = Bundle.main.url(forResource: "Glass", withExtension: "metallib")
    static let shaders: ShaderLibrary? = libraryURL.map { ShaderLibrary(url: $0) }
    static let device: MTLDevice? = MTLCreateSystemDefaultDevice()
    static let isAvailable: Bool = libraryURL != nil && device != nil

    /// Whether the island draws glass: the person's choice, unless Reduce
    /// Transparency asks for solid surfaces or this Mac cannot draw it.
    static func shows(_ enabled: Bool, reduceTransparency: Bool) -> Bool {
        enabled && !reduceTransparency && isAvailable
    }
}

// MARK: - The lens

/// The glass's lens, fitted to reference screenshots of the island and the
/// lock screen's player against the original wallpaper. See Shaders/Glass.metal
/// for the model. Lengths are in points at the reference size and scale down
/// with the shape's height.
struct GlassLens: Equatable {
    var amount: CGFloat         // A: displacement at the rim (pt)
    var width: CGFloat          // W: depth where the lens ends (pt)
    var power: CGFloat          // k: falloff exponent
    var normalBlend: CGFloat    // b: 0 = straight toward the centre, 1 = straight in along the edge normal
    var centerYFraction: CGFloat  // lens centre, as a fraction of the height from the top
    var squircleRadius: CGFloat
    var exponent: CGFloat
    var chroma: CGFloat
    var gain: CGFloat
    var rim: CGFloat
    var rimWidth: CGFloat
    var rimInset: CGFloat
    var softening: CGFloat      // slight 4-tap blur radius (pt)
    var referenceHeight: CGFloat

    /// The open island (345 × 173 pt).
    static let island = GlassLens(amount: 52.1, width: 56.3, power: 3.65, normalBlend: 0.19, centerYFraction: 0.276,
                                  squircleRadius: 52, exponent: 4, chroma: 0.035, gain: 0.96,
                                  rim: 0.35, rimWidth: 0.4, rimInset: 0.45, softening: 0.3, referenceHeight: 173)

    /// The lock screen's player (345 × 186 pt).
    static let lockPlayer = GlassLens(amount: 41.6, width: 26.7, power: 2.63, normalBlend: 0.12, centerYFraction: 0.5,
                                      squircleRadius: 59.3, exponent: 4, chroma: 0.035, gain: 1.0,
                                      rim: 0.35, rimWidth: 0.4, rimInset: 0.45, softening: 0.3, referenceHeight: 186)

    /// The island's black fade: fractions of the height, and its gamma.
    static let fadeStartFraction: CGFloat = 0.1
    static let fadeEndFraction: CGFloat = 0.92
    static let fadeGamma: CGFloat = 1.1
    /// How far the body's glass is frosted: the mip level read deep inside,
    /// where what lies behind is a soft wash rather than shapes.
    static let frostLevel: CGFloat = 3.2
    /// The body's tint, deep inside, so what is on it reads over a bright window.
    static let bodyDim: CGFloat = 0.16

    /// Where the black lets go, in points from the top: black under the
    /// camera, easing out over most of the island, so no line shows where it
    /// clears, and clear only toward its lip.
    static func fade(height: CGFloat, strip: CGFloat) -> (start: CGFloat, end: CGFloat) {
        let start = max(height * fadeStartFraction, strip)
        return (start, max(start + 60, height * fadeEndFraction))
    }

    /// The same lens for a shape of another height: a smaller shape gets a
    /// proportionally smaller lens.
    func scaled(toHeight h: CGFloat) -> GlassLens {
        let k = min(1, max(h, 1) / referenceHeight)
        var lens = self
        lens.amount *= k; lens.width *= k; lens.squircleRadius *= k
        return lens
    }
}

/// The clock's glyph lens keeps an edge-normal profile, which suits thin
/// strokes (A·e^(−u/λ)·(1 − u/W), scaled to the stroke).
struct GlyphLens {
    var amount: CGFloat
    var falloff: CGFloat
    var width: CGFloat
    var chroma: CGFloat

    static func forFontSize(_ size: CGFloat) -> GlyphLens {
        let k = max(size * 0.085, 1) / 35
        return GlyphLens(amount: 78.79 * k, falloff: 20.97 * k, width: 33.55 * k, chroma: 0.045)
    }
}

/// Tuning for a glass panel.
struct GlassStyle: Equatable {
    var cornerRadius: CGFloat
    var lens: GlassLens

    init(cornerRadius: CGFloat, height: CGFloat = 186) {
        self.cornerRadius = cornerRadius
        self.lens = GlassLens.lockPlayer.scaled(toHeight: height)
    }

    static func panel(radius: CGFloat, height: CGFloat = 186) -> GlassStyle { GlassStyle(cornerRadius: radius, height: height) }
}

// MARK: - A glass panel over a drawn backdrop

/// A Liquid Glass rounded rectangle. `backdrop` draws the whole screen's
/// backdrop (`screenSize`) in the coordinate space named `space`; the panel
/// bends the part of it behind itself.
struct LiquidGlassPanel<Backdrop: View>: View {
    var style: GlassStyle
    var space: String
    var screenSize: CGSize
    @ViewBuilder var backdrop: () -> Backdrop

    var body: some View {
        GeometryReader { proxy in
            let frame = proxy.frame(in: .named(space))
            let lens = style.lens
            let margin: CGFloat = 4
            let reach = ceil(lens.amount * (1 + lens.chroma) + 2)
            if let shaders = NotchLiquidGlass.shaders {
                backdrop()
                    .frame(width: screenSize.width, height: screenSize.height)
                    .offset(x: -frame.minX + margin, y: -frame.minY + margin)
                    .frame(width: frame.width + 2 * margin, height: frame.height + 2 * margin, alignment: .topLeading)
                    .clipped()
                    .layerEffect(
                        shaders.glassRect(
                            .float4(margin, margin, frame.width, frame.height),
                            .float4(min(lens.squircleRadius, min(frame.width, frame.height) / 2), lens.amount, lens.width, lens.power),
                            .float4(lens.chroma, lens.gain, lens.rim, lens.rimWidth),
                            .float4(lens.exponent, lens.rimInset, lens.softening, lens.normalBlend),
                            .float4(margin + frame.width / 2, margin + frame.height * lens.centerYFraction, 0, 0)),
                        maxSampleOffset: CGSize(width: reach, height: reach))
                    .frame(width: frame.width + 2 * margin, height: frame.height + 2 * margin)
                    .offset(x: -margin, y: -margin)
            } else {
                RoundedRectangle(cornerRadius: style.cornerRadius, style: .continuous).fill(Color(white: 0.12))
            }
        }
        .allowsHitTesting(false)
    }
}

// MARK: - The glass clock

struct ClockGlyphs {
    let image: CGImage      // R = blurred height field, G = sharp coverage
    let size: CGSize        // points
    let scale: CGFloat
}

enum ClockFontStyle: String, CaseIterable, Identifiable {
    case serif, sans, rounded
    var id: String { rawValue }

    func font(size: CGFloat) -> NSFont {
        switch self {
        case .serif:
            let base = NSFont.systemFont(ofSize: size, weight: .heavy)
            return NSFont(descriptor: base.fontDescriptor.withDesign(.serif) ?? base.fontDescriptor, size: size) ?? base
        case .sans:
            return NSFont.systemFont(ofSize: size, weight: .medium)
        case .rounded:
            let base = NSFont.systemFont(ofSize: size, weight: .semibold)
            return NSFont(descriptor: base.fontDescriptor.withDesign(.rounded) ?? base.fontDescriptor, size: size) ?? base
        }
    }

    func dateFont(size: CGFloat) -> Font {
        switch self {
        case .serif: return .system(size: size, weight: .bold, design: .serif)
        case .sans: return .system(size: size, weight: .semibold)
        case .rounded: return .system(size: size, weight: .semibold, design: .rounded)
        }
    }

    /// The colon is two spheres in the serif design, round dots matched to
    /// the stroke otherwise.
    var sphereScale: CGFloat { self == .serif ? 0.165 : 0.115 }
}

/// Renders "7:30" into a height map: glyph outlines from Core Text, the colon as two spheres.
final class ClockGlyphRenderer {
    static let shared = ClockGlyphRenderer()
    private var cache: [String: ClockGlyphs] = [:]

    func glyphs(hours: String, minutes: String, style: ClockFontStyle, fontSize: CGFloat, scale: CGFloat = 2) -> ClockGlyphs {
        let key = "\(hours):\(minutes)|\(style.rawValue)|\(fontSize)|\(scale)"
        if let cached = cache[key] { return cached }
        let glyphs = render(hours: hours, minutes: minutes, style: style, fontSize: fontSize, scale: scale)
        if cache.count > 8 { cache.removeAll() }
        cache[key] = glyphs
        return glyphs
    }

    private func render(hours: String, minutes: String, style: ClockFontStyle, fontSize fs: CGFloat, scale: CGFloat) -> ClockGlyphs {
        let font = style.font(size: fs)
        let white = CGColor(gray: 1, alpha: 1)
        let attributes: [NSAttributedString.Key: Any] = [
            .font: font,
            .kern: style == .serif ? -fs * 0.02 : 0,
            NSAttributedString.Key(kCTForegroundColorAttributeName as String): white,
        ]
        let hourLine = CTLineCreateWithAttributedString(NSAttributedString(string: hours, attributes: attributes))
        let minuteLine = CTLineCreateWithAttributedString(NSAttributedString(string: minutes, attributes: attributes))
        let hourBounds = CTLineGetBoundsWithOptions(hourLine, .useGlyphPathBounds)
        let minuteBounds = CTLineGetBoundsWithOptions(minuteLine, .useGlyphPathBounds)
        let top = max(hourBounds.maxY, minuteBounds.maxY)
        let bottom = min(hourBounds.minY, minuteBounds.minY, 0)
        let glyphHeight = top - bottom

        let dot = fs * style.sphereScale
        let gap = fs * (style == .serif ? 0.2 : 0.22)
        let side = fs * (style == .serif ? 0.045 : 0.07)
        let colonWidth = dot + side * 2
        let pad = ceil(fs * 0.16)
        let width = ceil(hourBounds.width + colonWidth + minuteBounds.width + pad * 2)
        let height = ceil(glyphHeight + pad * 2)
        let pixelWidth = Int(width * scale), pixelHeight = Int(height * scale)
        let empty = ClockGlyphs(image: Self.blank, size: CGSize(width: 10, height: 10), scale: scale)

        // 1. Sharp coverage.
        guard let context = CGContext(data: nil, width: pixelWidth, height: pixelHeight, bitsPerComponent: 8, bytesPerRow: 0,
                                      space: CGColorSpaceCreateDeviceGray(), bitmapInfo: CGImageAlphaInfo.none.rawValue) else { return empty }
        context.scaleBy(x: scale, y: scale)
        context.setFillColor(gray: 0, alpha: 1)
        context.fill(CGRect(x: 0, y: 0, width: width, height: height))
        context.setFillColor(white)
        let baseline = pad - bottom
        context.textPosition = CGPoint(x: pad - hourBounds.minX, y: baseline)
        CTLineDraw(hourLine, context)
        let colonX = pad + hourBounds.width + side
        let middle = baseline + (top + bottom) / 2
        for dy in [gap / 2 + dot / 2, -(gap / 2 + dot / 2)] {
            context.fillEllipse(in: CGRect(x: colonX, y: middle + dy - dot / 2, width: dot, height: dot))
        }
        context.textPosition = CGPoint(x: pad + hourBounds.width + colonWidth - minuteBounds.minX, y: baseline)
        CTLineDraw(minuteLine, context)
        guard let sharp = context.makeImage() else { return empty }

        // 2. Height field: the coverage blurred, drawn back into a bitmap of the same layout.
        let image = CIImage(cgImage: sharp)
        let blurred = image.clampedToExtent()
            .applyingFilter("CIGaussianBlur", parameters: [kCIInputRadiusKey: fs * 0.07 * scale])
            .cropped(to: image.extent)
        let ciContext = CIContext(options: [.workingColorSpace: NSNull(), .outputColorSpace: NSNull()])
        guard let blurredImage = ciContext.createCGImage(blurred, from: image.extent),
              let blurContext = CGContext(data: nil, width: pixelWidth, height: pixelHeight, bitsPerComponent: 8, bytesPerRow: 0,
                                          space: CGColorSpaceCreateDeviceGray(), bitmapInfo: CGImageAlphaInfo.none.rawValue) else { return empty }
        blurContext.draw(blurredImage, in: CGRect(x: 0, y: 0, width: pixelWidth, height: pixelHeight))

        // 3. Packed: R = height, G = coverage.
        guard let sharpData = context.data?.assumingMemoryBound(to: UInt8.self),
              let blurData = blurContext.data?.assumingMemoryBound(to: UInt8.self) else { return empty }
        let sharpRow = context.bytesPerRow, blurRow = blurContext.bytesPerRow
        var rgba = [UInt8](repeating: 0, count: pixelWidth * pixelHeight * 4)
        for y in 0..<pixelHeight {
            for x in 0..<pixelWidth {
                let offset = (y * pixelWidth + x) * 4
                rgba[offset] = blurData[y * blurRow + x]
                rgba[offset + 1] = sharpData[y * sharpRow + x]
                rgba[offset + 3] = 255
            }
        }
        guard let provider = CGDataProvider(data: Data(rgba) as CFData),
              let packed = CGImage(width: pixelWidth, height: pixelHeight, bitsPerComponent: 8, bitsPerPixel: 32,
                                   bytesPerRow: pixelWidth * 4, space: CGColorSpaceCreateDeviceRGB(),
                                   bitmapInfo: CGBitmapInfo(rawValue: CGImageAlphaInfo.noneSkipLast.rawValue),
                                   provider: provider, decode: nil, shouldInterpolate: true, intent: .defaultIntent)
        else { return empty }
        return ClockGlyphs(image: packed, size: CGSize(width: width, height: height), scale: scale)
    }

    private static let blank: CGImage = {
        let context = CGContext(data: nil, width: 4, height: 4, bitsPerComponent: 8, bytesPerRow: 16,
                                space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue)!
        return context.makeImage()!
    }()
}

/// A clock whose digits and colon bend the backdrop behind them.
struct GlassClock<Backdrop: View>: View {
    var hours: String
    var minutes: String
    var style: ClockFontStyle
    var fontSize: CGFloat
    /// The colour mixed into the bent backdrop, and how much (w).
    var tint: SIMD4<Float>
    var light: Float = 0.5
    var space: String
    var screenSize: CGSize
    @ViewBuilder var backdrop: () -> Backdrop

    var body: some View {
        let glyphs = ClockGlyphRenderer.shared.glyphs(hours: hours, minutes: minutes, style: style, fontSize: fontSize)
        let lens = GlyphLens.forFontSize(fontSize)
        let sigma = fontSize * 0.07
        GeometryReader { proxy in
            let frame = proxy.frame(in: .named(space))
            let margin: CGFloat = 4
            let reach = ceil(lens.amount * (1 + lens.chroma) + 2)
            if let shaders = NotchLiquidGlass.shaders {
                backdrop()
                    .frame(width: screenSize.width, height: screenSize.height)
                    .offset(x: -frame.minX + margin, y: -frame.minY + margin)
                    .frame(width: frame.width + 2 * margin, height: frame.height + 2 * margin, alignment: .topLeading)
                    .clipped()
                    .layerEffect(
                        shaders.glassGlyphs(
                            .image(Image(decorative: glyphs.image, scale: glyphs.scale)),
                            .float4(margin, margin, frame.width, frame.height),
                            .float4(lens.amount, lens.falloff, lens.width, sigma),
                            .float4(Float(lens.chroma * 1.5), 1.1, 0.28, light * 0.4),
                            .float4(tint.x, tint.y, tint.z, tint.w),
                            .float4(Float(fontSize * 0.022), 0.12, 0, 0)),
                        maxSampleOffset: CGSize(width: reach, height: reach))
                    .frame(width: frame.width + 2 * margin, height: frame.height + 2 * margin)
                    .offset(x: -margin, y: -margin)
            }
        }
        .frame(width: glyphs.size.width, height: glyphs.size.height)
        .shadow(color: .black.opacity(0.18), radius: fontSize * 0.08, y: fontSize * 0.04)
        .allowsHitTesting(false)
    }
}

// MARK: - The desktop picture

/// Each display's desktop picture, the lock screen's backdrop and the
/// island's when nothing better is at hand. Read only once something needs
/// it: the picture can live in a protected folder, and reading it there asks.
final class WallpaperProvider: ObservableObject {
    static let shared = WallpaperProvider()
    @Published private(set) var images: [CGDirectDisplayID: NSImage] = [:]
    private var urls: [CGDirectDisplayID: URL] = [:]
    private var needed = false
    private var observer: NSObjectProtocol?

    func image(for screen: NSScreen?) -> NSImage? {
        guard let screen else { return nil }
        if !needed {
            needed = true
            observer = NSWorkspace.shared.notificationCenter.addObserver(
                forName: NSWorkspace.activeSpaceDidChangeNotification, object: nil, queue: .main) { [weak self] _ in
                    self?.refresh()
                }
            DispatchQueue.main.async { self.refresh() }
        }
        return images[screen.notchDisplayID]
    }

    func refresh() {
        for screen in NSScreen.screens {
            guard var url = NSWorkspace.shared.desktopImageURL(for: screen) else { continue }
            let id = screen.notchDisplayID
            if urls[id] == url, images[id] != nil { continue }
            urls[id] = url
            let target = NSSize(width: screen.frame.width * 1.5, height: screen.frame.height * 1.5)
            DispatchQueue.global(qos: .utility).async {
                var isDirectory: ObjCBool = false
                guard FileManager.default.fileExists(atPath: url.path, isDirectory: &isDirectory) else { return }
                if isDirectory.boolValue || url.pathExtension == "madesktop" {
                    // Aerial and dynamic pictures are bundles; macOS keeps a still of each.
                    let name = url.deletingPathExtension().lastPathComponent
                    url = URL(fileURLWithPath: "/System/Library/Desktop Pictures/.thumbnails/\(name).heic")
                }
                guard let image = NSImage(contentsOf: url) else { return }
                let scaled = Self.resize(image, toFill: target) ?? image
                DispatchQueue.main.async { self.images[id] = scaled }
            }
        }
    }

    private static func resize(_ image: NSImage, toFill target: NSSize) -> NSImage? {
        guard let cg = image.cgImage(forProposedRect: nil, context: nil, hints: nil) else { return nil }
        let width = CGFloat(cg.width), height = CGFloat(cg.height)
        let scale = max(target.width / width, target.height / height)
        guard scale < 1 else { return image }
        let newWidth = Int(width * scale), newHeight = Int(height * scale)
        guard let context = CGContext(data: nil, width: newWidth, height: newHeight, bitsPerComponent: 8, bytesPerRow: 0,
                                      space: CGColorSpaceCreateDeviceRGB(),
                                      bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue) else { return nil }
        context.interpolationQuality = .high
        context.draw(cg, in: CGRect(x: 0, y: 0, width: newWidth, height: newHeight))
        guard let output = context.makeImage() else { return nil }
        return NSImage(cgImage: output, size: NSSize(width: newWidth, height: newHeight))
    }
}

// MARK: - What lies behind the island

/// The pixels behind the island while it shows glass, read from the window
/// server about twenty times a second: every window under the island but the
/// app's own, at one pixel a point. It needs Screen Recording, as any reading
/// of other apps' windows does, but it is no ScreenCaptureKit session, so
/// macOS never lists Notchwise as sharing the screen, and there is no session
/// left to outlive the island. It runs only while the island is open, and
/// stops soon after it closes.
final class ScreenBackdrop {
    static let shared = ScreenBackdrop()

    struct Source {
        let texture: MTLTexture
        /// uv = screen point * xy + zw (screen points, top-left origin)
        let uv: SIMD4<Float>
    }

    private let lock = NSLock()
    private var liveTexture: MTLTexture?
    private var liveRect: CGRect = .zero
    private var lastLiveFrame = Date.distantPast
    /// The reading loop, while it runs. On the main thread.
    private var timer: DispatchSourceTimer?
    private var captureDisplay: CGDirectDisplayID = 0
    private var captureWindow: CGWindowID = 0
    /// Whether the island still wants the capture: a glass view shows clear
    /// glass and the island itself is open.
    private var wanted: Bool { users > 0 && islandOpen }
    /// Glass views that show clear glass now; the capture runs while any does.
    private var users = 0
    /// Whether the island is open with glass now, as the island says. A glass
    /// view left behind anywhere else never keeps the capture running.
    private var islandOpen = false
    /// The display and window of the last glass view to ask.
    private var requestedScreen: NSScreen?
    private var requestedWindow: CGWindowID = 0
    private var stopWork: DispatchWorkItem?
    private let queue = DispatchQueue(label: "notch.glass.backdrop", qos: .userInteractive)
    /// Builds each reading's smaller copies, on the GPU.
    private lazy var mipQueue = NotchLiquidGlass.device?.makeCommandQueue()
    /// Views to redraw as each live frame arrives.
    private var listeners: [ObjectIdentifier: () -> Void] = [:]

    // On `queue`: what each reading draws into and uploads from.
    private var context: CGContext?
    private var textures: [MTLTexture] = []
    private var nextTexture = 0
    private var windows: CFArray?
    private var windowsRead = Date.distantPast

    private init() {}

    func listen(_ owner: AnyObject, _ handler: @escaping () -> Void) { listeners[ObjectIdentifier(owner)] = handler }
    func stopListening(_ owner: AnyObject) { listeners[ObjectIdentifier(owner)] = nil }

    /// The permission check calls into the privacy daemon, so it is cached
    /// and refreshed off the main thread.
    private static var cachedPermission: Bool?
    private static var lastPermissionCheck = Date.distantPast
    private static let permissionQueue = DispatchQueue(label: "notch.glass.permission", qos: .utility)

    static var hasPermission: Bool {
        // Unknown on the first open after launch: asked on the spot, so the
        // glass bends from its first frame instead of from the next opening.
        if cachedPermission == nil {
            cachedPermission = CGPreflightScreenCaptureAccess()
            lastPermissionCheck = Date()
        } else if Date().timeIntervalSince(lastPermissionCheck) > 15 {
            lastPermissionCheck = Date()
            permissionQueue.async {
                let allowed = CGPreflightScreenCaptureAccess()
                DispatchQueue.main.async { cachedPermission = allowed }
            }
        }
        return cachedPermission ?? false
    }

    /// The window server's picture of a list of windows, resolved at run time:
    /// the SDK marks it as replaced by ScreenCaptureKit, whose sessions are
    /// what put the sharing icon in the menu bar.
    private typealias CreateImageFromArray = @convention(c) (CGRect, CFArray, UInt32) -> Unmanaged<CGImage>?
    private static let createImage: CreateImageFromArray? = {
        guard let symbol = dlsym(UnsafeMutableRawPointer(bitPattern: -2), "CGWindowListCreateImageFromArray") else { return nil }
        return unsafeBitCast(symbol, to: CreateImageFromArray.self)
    }()
    /// kCGWindowImageNominalResolution: one pixel a point, as the glass needs.
    private static let nominalResolution: UInt32 = 1 << 4

    /// The live frame, when one is fresh.
    func liveSource() -> Source? {
        lock.lock()
        let texture = liveTexture
        let rect = liveRect
        let fresh = timer != nil || Date().timeIntervalSince(lastLiveFrame) < 2
        lock.unlock()
        guard let texture, fresh, rect.width > 0, rect.height > 0 else { return nil }
        return Source(texture: texture,
                      uv: SIMD4<Float>(Float(1 / rect.width), Float(1 / rect.height),
                                       Float(-rect.minX / rect.width), Float(-rect.minY / rect.height)))
    }

    /// Starts reading the top of `screen` under `window` while the island
    /// shows glass; a request to stop waits a little, so opening again soon
    /// finds it running.
    func setActive(_ active: Bool, screen: NSScreen?, window: NSWindow? = nil) {
        if active {
            users += 1
            if let screen { requestedScreen = screen }
            if let window, window.windowNumber > 0 { requestedWindow = CGWindowID(window.windowNumber) }
        } else {
            users = max(0, users - 1)
        }
        update()
    }

    /// The island says whether it is open with glass. Closed, the capture
    /// stops whatever glass views remain.
    func setIslandOpen(_ open: Bool) {
        guard open != islandOpen else { return }
        islandOpen = open
        update()
    }

    private func update() {
        guard wanted else { scheduleStop(); return }
        stopWork?.cancel()
        stopWork = nil
        guard let screen = requestedScreen, Self.hasPermission, Self.createImage != nil else { return }
        let display = screen.notchDisplayID
        let window = requestedWindow
        if timer != nil, display == captureDisplay, window == captureWindow { return }
        stop()
        // Only the strip the island can cover, with room for the lens to reach.
        let width = min(screen.frame.width, 860), height = min(screen.frame.height, 560)
        let local = CGRect(x: ((screen.frame.width - width) / 2).rounded(), y: 0, width: width, height: height)
        let bounds = CGDisplayBounds(display)
        let global = local.offsetBy(dx: bounds.minX, dy: bounds.minY)
        captureDisplay = display
        captureWindow = window
        // A new start lists the windows again at its first reading.
        queue.async { [weak self] in self?.windows = nil }
        let timer = DispatchSource.makeTimerSource(queue: queue)
        // Twenty readings a second: the glass softens and bends what it
        // shows, so more only costs the Mac.
        timer.schedule(deadline: .now(), repeating: .milliseconds(50), leeway: .milliseconds(10))
        timer.setEventHandler { [weak self] in self?.read(global: global, local: local, below: window) }
        timer.resume()
        self.timer = timer
    }

    /// Nothing to end with the system: the readings simply stop.
    func stopBeforeQuit() {
        stopWork?.cancel()
        stopWork = nil
        users = 0
        islandOpen = false
        stop()
    }

    private func scheduleStop() {
        guard timer != nil, stopWork == nil else { return }
        let work = DispatchWorkItem { [weak self] in
            guard let self else { return }
            self.stopWork = nil
            if !self.wanted { self.stop() }
        }
        stopWork = work
        DispatchQueue.main.asyncAfter(deadline: .now() + 1.5, execute: work)
    }

    private func stop() {
        guard let timer else { return }
        self.timer = nil
        timer.cancel()
        lock.lock(); liveTexture = nil; lock.unlock()
    }

    /// One reading, on `queue`: the windows under the island but the app's
    /// own, listed again twice a second, drawn into the next texture.
    private func read(global: CGRect, local: CGRect, below window: CGWindowID) {
        guard let createImage = Self.createImage, let device = NotchLiquidGlass.device else { return }
        if windows == nil || Date().timeIntervalSince(windowsRead) > 0.5 {
            windows = Self.windows(under: window, in: global)
            windowsRead = Date()
        }
        guard let windows, CFArrayGetCount(windows) > 0,
              let image = createImage(global, windows, Self.nominalResolution)?.takeRetainedValue(),
              image.width > 0, image.height > 0 else { return }
        let width = image.width, height = image.height
        if context?.width != width || context?.height != height {
            context = CGContext(data: nil, width: width, height: height, bitsPerComponent: 8, bytesPerRow: width * 4,
                                space: image.colorSpace ?? CGColorSpaceCreateDeviceRGB(),
                                bitmapInfo: CGImageAlphaInfo.premultipliedFirst.rawValue | CGBitmapInfo.byteOrder32Little.rawValue)
            // Mipmapped, so the body can read a frosted wash of it cheaply.
            let descriptor = MTLTextureDescriptor.texture2DDescriptor(pixelFormat: .bgra8Unorm, width: width, height: height,
                                                                      mipmapped: true)
            descriptor.usage = [.shaderRead, .renderTarget]
            descriptor.storageMode = .managed
            // Three in turn, so a reading never writes the one being drawn.
            textures = (0..<3).compactMap { _ in device.makeTexture(descriptor: descriptor) }
            nextTexture = 0
        }
        guard let context, let pixels = context.data, textures.count == 3 else { return }
        context.setBlendMode(.copy)
        context.draw(image, in: CGRect(x: 0, y: 0, width: width, height: height))
        let texture = textures[nextTexture]
        nextTexture = (nextTexture + 1) % textures.count
        texture.replace(region: MTLRegionMake2D(0, 0, width, height), mipmapLevel: 0,
                        withBytes: pixels, bytesPerRow: context.bytesPerRow)
        if texture.mipmapLevelCount > 1, let buffer = mipQueue?.makeCommandBuffer(),
           let blit = buffer.makeBlitCommandEncoder() {
            blit.generateMipmaps(for: texture)
            blit.endEncoding()
            buffer.commit()
            buffer.waitUntilCompleted()
        }
        lock.lock()
        liveTexture = texture
        liveRect = local
        lastLiveFrame = Date()
        lock.unlock()
        DispatchQueue.main.async { self.listeners.values.forEach { $0() } }
    }

    /// The windows on screen under `window` that reach into `rect`, front to
    /// back, as the window server's list of their numbers, the app's own left out.
    private static func windows(under window: CGWindowID, in rect: CGRect) -> CFArray? {
        let options: CGWindowListOption = window != 0 ? .optionOnScreenBelowWindow : .optionOnScreenOnly
        guard let info = CGWindowListCopyWindowInfo(options, window) as? [[String: Any]] else { return nil }
        let own = getpid()
        let numbers: [CGWindowID] = info.compactMap { entry in
            guard (entry[kCGWindowOwnerPID as String] as? pid_t) != own,
                  let number = entry[kCGWindowNumber as String] as? CGWindowID,
                  let boundsInfo = entry[kCGWindowBounds as String] as? NSDictionary,
                  let bounds = CGRect(dictionaryRepresentation: boundsInfo),
                  bounds.intersects(rect) else { return nil }
            return number
        }
        var pointers = numbers.map { UnsafeRawPointer(bitPattern: UInt($0)) }
        return CFArrayCreate(nil, &pointers, pointers.count, nil)
    }
}

// MARK: - The island's glass

/// The island's outline as the shader draws it, in the glass view's own
/// points: the view covers the island's box.
struct IslandGlassParams: Equatable {
    var size: CGSize = .zero
    /// From the top of the screen to the top of the box: a floating capsule's gap.
    var topOffset: CGFloat = 0
    var floating = false
    var stripHeight: CGFloat = 32
    var opacity: CGFloat = 1

    /// The island's body between its shoulders, its lower corners and its ears.
    var shoulder: CGFloat { floating ? 0 : min(NotchLayout.shoulder(height: size.height), size.width / 2) }
    var bodyWidth: CGFloat { max(0, size.width - shoulder * 2) }
    /// The glass keeps the fitted island's own corners, continuous ones as
    /// wide as its lens, which the lens was fitted against: on the island's
    /// tighter round corner it pinched what it bent. A floating capsule keeps
    /// its round ends.
    var radius: CGFloat {
        floating ? min(NotchLayout.capsuleRadius(height: size.height), size.width / 2)
            : min(GlassLens.island.scaled(toHeight: size.height).squircleRadius, size.height, bodyWidth / 2)
    }
    var exponent: CGFloat { floating ? 2 : GlassLens.island.exponent }
}

private struct IslandUniforms {
    var a: SIMD4<Float>
    var b: SIMD4<Float>
    var c: SIMD4<Float>
    var d: SIMD4<Float>
    var e: SIMD4<Float>
    var f: SIMD4<Float>
    var g: SIMD4<Float>
    var h: SIMD4<Float>
    var i: SIMD4<Float>
}

/// Draws the glass with the island's shader. With a live capture it bends
/// the real screen; without one the window server's own backdrop shows what
/// is behind it unbent, and the shader adds only the fade and the rim.
final class IslandGlassNSView: NSView {
    var params = IslandGlassParams() {
        didSet {
            guard params != oldValue else { return }
            syncCapture()
            renderNow()
        }
    }
    /// Whether this view holds the screen capture now.
    private var capturing = false
    private var pipeline: MTLRenderPipelineState?
    private var commandQueue: MTLCommandQueue?
    private var link: CADisplayLink?
    private var needsRender = true
    private let metalLayer = CAMetalLayer()
    private let liveBackdrop: CALayer? = (NSClassFromString("CABackdropLayer") as? CALayer.Type)?.init()
    private let backdropMask = CAShapeLayer()
    private var blankTexture: MTLTexture?
    private var showingLiveBackdrop = false

    override init(frame: NSRect) {
        super.init(frame: frame)
        wantsLayer = true
        layer?.backgroundColor = NSColor.clear.cgColor
        if let backdrop = liveBackdrop {
            backdrop.setValue(true, forKey: "windowServerAware")
            backdrop.setValue(1.0, forKey: "scale")
            backdrop.mask = backdropMask
            backdrop.isHidden = true
            layer?.addSublayer(backdrop)
        }
        metalLayer.isOpaque = false
        metalLayer.pixelFormat = .bgra8Unorm
        metalLayer.framebufferOnly = true
        metalLayer.maximumDrawableCount = 3
        metalLayer.allowsNextDrawableTimeout = true
        metalLayer.presentsWithTransaction = true
        metalLayer.backgroundColor = NSColor.clear.cgColor
        layer?.addSublayer(metalLayer)
        setupMetal()
        ScreenBackdrop.shared.listen(self) { [weak self] in self?.needsRender = true }
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { nil }

    deinit {
        link?.invalidate()
        ScreenBackdrop.shared.stopListening(self)
        if capturing { ScreenBackdrop.shared.setActive(false, screen: nil) }
    }

    /// The screen behind is captured only while this glass shows clear glass:
    /// on screen, opened past the black strip and not faded out. A glass left
    /// behind in the closed island, all black, never keeps it running.
    private func syncCapture() {
        // The strip's height can read as nothing while the island rests, so
        // a closed island is never taken for an open one.
        let strip = max(params.stripHeight, 32)
        let wants = window != nil && params.opacity > 0.01 && params.size.height >= strip + 24
        guard wants != capturing else { return }
        capturing = wants
        ScreenBackdrop.shared.setActive(wants, screen: window?.screen, window: window)
    }

    override var isFlipped: Bool { true }
    override func hitTest(_ point: NSPoint) -> NSView? { nil }

    private func setupMetal() {
        guard let device = NotchLiquidGlass.device, let url = NotchLiquidGlass.libraryURL,
              let library = try? device.makeLibrary(URL: url) else { return }
        metalLayer.device = device
        let descriptor = MTLTextureDescriptor.texture2DDescriptor(pixelFormat: .bgra8Unorm, width: 1, height: 1, mipmapped: false)
        blankTexture = device.makeTexture(descriptor: descriptor)
        commandQueue = device.makeCommandQueue()
        let pipelineDescriptor = MTLRenderPipelineDescriptor()
        pipelineDescriptor.vertexFunction = library.makeFunction(name: "islandVertex")
        pipelineDescriptor.fragmentFunction = library.makeFunction(name: "islandFragment")
        pipelineDescriptor.colorAttachments[0].pixelFormat = .bgra8Unorm
        pipelineDescriptor.colorAttachments[0].isBlendingEnabled = false
        pipeline = try? device.makeRenderPipelineState(descriptor: pipelineDescriptor)
    }

    override func viewDidMoveToWindow() {
        super.viewDidMoveToWindow()
        link?.invalidate()
        link = nil
        syncCapture()
        guard window != nil else { return }
        let displayLink = displayLink(target: self, selector: #selector(tick))
        displayLink.add(to: .main, forMode: .common)
        link = displayLink
        needsRender = true
    }

    override func layout() {
        super.layout()
        layoutLayers()
        renderNow()
    }

    private func layoutLayers() {
        let scale = window?.backingScaleFactor ?? 2
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        metalLayer.frame = bounds
        metalLayer.contentsScale = scale
        metalLayer.drawableSize = CGSize(width: max(1, bounds.width * scale), height: max(1, bounds.height * scale))
        liveBackdrop?.frame = bounds
        backdropMask.frame = bounds
        backdropMask.path = outline()
        CATransaction.commit()
    }

    /// The island's outline in the view (y down), for the unbent backdrop.
    private func outline() -> CGPath {
        let rect = CGRect(origin: .zero, size: params.size)
        guard rect.width > 0, rect.height > 0 else { return CGMutablePath() }
        if params.floating { return CGPath(roundedRect: rect, cornerWidth: params.radius, cornerHeight: params.radius, transform: nil) }
        // The body between the shoulders, open at the top, with the glass's
        // continuous lower corners.
        let x0 = params.shoulder, width = params.bodyWidth, height = rect.height
        let r = params.radius, n = Double(params.exponent)
        let path = CGMutablePath()
        path.move(to: CGPoint(x: x0, y: -1))
        path.addLine(to: CGPoint(x: x0, y: height - r))
        for step in 0...24 {
            let a = Double(step) / 24 * .pi / 2
            path.addLine(to: CGPoint(x: x0 + r - r * CGFloat(pow(cos(a), 2 / n)), y: height - r + r * CGFloat(pow(sin(a), 2 / n))))
        }
        for step in 0...24 {
            let a = Double(24 - step) / 24 * .pi / 2
            path.addLine(to: CGPoint(x: x0 + width - r + r * CGFloat(pow(cos(a), 2 / n)), y: height - r + r * CGFloat(pow(sin(a), 2 / n))))
        }
        path.addLine(to: CGPoint(x: x0 + width, y: -1))
        path.closeSubpath()
        return path
    }

    @objc private func tick() {
        guard needsRender else { return }
        render()
    }

    private func renderNow() {
        if bounds.size != CGSize(width: metalLayer.frame.width, height: metalLayer.frame.height) { layoutLayers() }
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        backdropMask.path = outline()
        CATransaction.commit()
        render()
    }

    private func setLiveBackdropVisible(_ visible: Bool) {
        guard visible != showingLiveBackdrop else { return }
        showingLiveBackdrop = visible
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        liveBackdrop?.isHidden = !visible
        CATransaction.commit()
    }

    private func render() {
        needsRender = false
        guard let window, let screen = window.screen, let pipeline, let commandQueue,
              bounds.width > 0, bounds.height > 0 else { return }
        let live = ScreenBackdrop.shared.liveSource()
        let overlayOnly = live == nil
        setLiveBackdropVisible(overlayOnly && liveBackdrop != nil)
        guard let texture = live?.texture ?? blankTexture, let drawable = metalLayer.nextDrawable() else {
            needsRender = true
            return
        }
        let scale = Float(window.backingScaleFactor)
        let p = params
        let inWindow = convert(bounds, to: nil)
        let originX = window.frame.minX + inWindow.minX - screen.frame.minX
        let originY = screen.frame.maxY - (window.frame.minY + inWindow.maxY)
        // Black down to about a seventh of the open island and clear by three
        // quarters, as the fitted reference. Short shapes, a strip or a notice
        // beside the camera, stay black so they read as part of the housing.
        let strip = p.stripHeight
        let height = p.size.height
        let (start, end) = GlassLens.fade(height: height, strip: strip)
        var fadeStart = start, fadeEnd = end
        if height < strip + 24 { fadeStart = height + 1; fadeEnd = height + 2 }
        let lens = GlassLens.island.scaled(toHeight: height)
        var uniforms = IslandUniforms(
            a: SIMD4(Float(bounds.width), Float(bounds.height), scale, Float(p.opacity)),
            b: SIMD4(Float(p.shoulder), Float(p.bodyWidth), Float(height), Float(p.radius)),
            c: SIMD4(Float(p.shoulder), Float(lens.amount), Float(lens.width), Float(lens.power)),
            d: SIMD4(Float(originX), Float(originY), Float(fadeStart), Float(fadeEnd)),
            e: live?.uv ?? SIMD4(0, 0, 0, 0),
            f: SIMD4(Float(lens.chroma), Float(lens.gain), Float(GlassLens.fadeGamma), Float(lens.rim)),
            g: SIMD4(Float(lens.rimWidth), Float(lens.rimInset), Float(p.exponent), Float(lens.normalBlend)),
            h: SIMD4(Float(lens.softening), overlayOnly ? 1 : 0, Float(height * lens.centerYFraction),
                     p.floating ? 0 : -4000),
            i: SIMD4(Float(GlassLens.frostLevel), Float(GlassLens.bodyDim), 0, 0))

        let pass = MTLRenderPassDescriptor()
        pass.colorAttachments[0].texture = drawable.texture
        pass.colorAttachments[0].loadAction = .clear
        pass.colorAttachments[0].clearColor = MTLClearColor(red: 0, green: 0, blue: 0, alpha: 0)
        pass.colorAttachments[0].storeAction = .store
        guard let buffer = commandQueue.makeCommandBuffer(),
              let encoder = buffer.makeRenderCommandEncoder(descriptor: pass) else { return }
        encoder.setRenderPipelineState(pipeline)
        encoder.setFragmentBytes(&uniforms, length: MemoryLayout<IslandUniforms>.stride, index: 0)
        encoder.setFragmentTexture(texture, index: 0)
        encoder.drawPrimitives(type: .triangle, vertexStart: 0, vertexCount: 3)
        encoder.endEncoding()
        // Shown with the transaction that moves the island's mask, so the
        // glass and the outline change on the same frame.
        buffer.commit()
        buffer.waitUntilScheduled()
        drawable.present()
    }
}

/// The island's glass, sized to the island's box.
struct NotchIslandGlass: NSViewRepresentable {
    var params: IslandGlassParams

    func makeNSView(context: Context) -> IslandGlassNSView { IslandGlassNSView(frame: .zero) }
    func updateNSView(_ view: IslandGlassNSView, context: Context) { view.params = params }
}
