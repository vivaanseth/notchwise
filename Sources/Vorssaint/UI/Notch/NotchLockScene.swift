// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (C) 2026 Vorssaint

import AppKit
import Combine
import CoreImage
import IOKit.ps
import SwiftUI

/// The lock screen's scene, drawn over the whole main display: a clock in
/// Liquid Glass with the date, the widgets under it, and while a song plays
/// its cover, a glass player and its lyrics. Over the wallpaper it covers
/// only the clock's part of the screen, so the login controls stay in view.

private let lockSpace = "notch.lockscene"

enum LockPhase: Equatable { case wallpaper, art, fullArt, lyrics }

/// How the song's cover takes the lock screen.
enum NotchLockArtStyle: String, CaseIterable, Identifiable {
    case off, blurred, fullScreen
    var id: String { rawValue }

    static func stored(in defaults: UserDefaults = .standard) -> NotchLockArtStyle {
        NotchLockArtStyle(rawValue: defaults.string(forKey: DefaultsKey.notchLockArtStyle) ?? "") ?? .blurred
    }
}

/// The scene's options, read when it appears: preferences cannot change
/// while the Mac is locked.
struct NotchLockSceneOptions: Equatable {
    var artStyle = NotchLockArtStyle.blurred
    var lyrics = true
    var glassClock = true
    var clockFont = ClockFontStyle.serif
    var widgets = true
    var weather = false

    static func stored(in defaults: UserDefaults = .standard) -> NotchLockSceneOptions {
        NotchLockSceneOptions(
            artStyle: NotchLockArtStyle.stored(in: defaults),
            lyrics: defaults.bool(forKey: DefaultsKey.notchLockLyrics) && NotchLyricsSupport.isEnabled(in: defaults),
            glassClock: defaults.bool(forKey: DefaultsKey.notchLockGlassClock) && NotchLiquidGlass.isAvailable,
            clockFont: ClockFontStyle(rawValue: defaults.string(forKey: DefaultsKey.notchLockClockFont) ?? "") ?? .serif,
            widgets: defaults.bool(forKey: DefaultsKey.notchLockWidgets),
            weather: defaults.bool(forKey: DefaultsKey.notchWeatherEnabled))
    }
}

// MARK: - State

final class NotchLockSceneState: ObservableObject {
    @Published private(set) var phase: LockPhase = .wallpaper
    /// The phase it came from; the views take their timing from the pair.
    private(set) var previous: LockPhase = .wallpaper
    @Published private(set) var isPreview = false
    /// Shown from the Music page while unlocked: the cover and lyrics at
    /// once, whatever the lock screen's own choice of cover.
    @Published private(set) var isPlayer = false
    /// The player's Spotify library, searching and playlists, in place of
    /// the lyrics while it is open.
    @Published var showsLibrary = false
    /// Lyrics the person closed stay closed for this song; the next song's
    /// open on their own again.
    @Published var hidesLyrics = false
    @Published private(set) var options = NotchLockSceneOptions()
    /// The cover shown: the song's, or while a new song's is still on its way
    /// the last one, so a change of song never drops to black.
    @Published private(set) var artwork: NSImage?
    /// The cover lightly blurred, sharper through the middle band.
    @Published private(set) var artSoft: NSImage?
    /// The cover heavily blurred and darker, behind the lyrics.
    @Published private(set) var artHeavy: NSImage?
    /// The places on screen that take clicks: the players.
    var interactiveRects: [CGRect] = []

    let model: NotchLockScreenModel
    private var phaseSince = Date()
    private var shownAt = Date()
    private var timer: Timer?
    private var subscriptions = Set<AnyCancellable>()
    private var blurGeneration = 0

    init(model: NotchLockScreenModel) {
        self.model = model
    }

    var showsMusic: Bool {
        guard let playback = NotchMusicService.shared.playback else { return false }
        return isPreview ? true : model.showsMusic(playback)
    }

    func begin(preview: Bool, player: Bool = false) {
        isPreview = preview
        isPlayer = player
        var options = NotchLockSceneOptions.stored()
        if player {
            if options.artStyle == .off { options.artStyle = .blurred }
            options.lyrics = NotchLyricsSupport.isEnabled()
        }
        self.options = options
        previous = .wallpaper
        phase = .wallpaper
        phaseSince = Date()
        // The player takes the cover's layout at once.
        shownAt = player ? .distantPast : Date()
        subscriptions.removeAll()
        NotchMusicService.shared.$artwork
            .receive(on: DispatchQueue.main)
            .sink { [weak self] image in
                guard let self else { return }
                if let image {
                    self.artwork = image
                    self.makeBackgrounds(image)
                } else if self.artwork == nil {
                    self.makeBackgrounds(nil)
                }
            }
            .store(in: &subscriptions)
        NotchMusicService.shared.$playback
            .receive(on: DispatchQueue.main)
            .sink { [weak self] playback in
                guard let self, self.options.lyrics, self.options.artStyle != .off else { return }
                NotchLyricsService.shared.update(playback: playback, visible: playback != nil)
            }
            .store(in: &subscriptions)
        hidesLyrics = false
        NotchMusicService.shared.$playback
            .map { $0.map(NotchMusicIdentity.init) }
            .removeDuplicates()
            .dropFirst()
            .receive(on: DispatchQueue.main)
            .sink { [weak self] _ in self?.hidesLyrics = false }
            .store(in: &subscriptions)
        timer?.invalidate()
        let timer = Timer(timeInterval: 0.25, repeats: true) { [weak self] _ in self?.evaluate() }
        RunLoop.main.add(timer, forMode: .common)
        self.timer = timer
    }

    func end() {
        timer?.invalidate()
        timer = nil
        subscriptions.removeAll()
        if options.lyrics { NotchLyricsService.shared.hide() }
    }

    private func evaluate() {
        let lyrics = NotchLyricsService.shared
        let style = options.artStyle
        let dwell = Date().timeIntervalSince(phaseSince)
        // Asked for again on every tick until they come: the island's own
        // lyrics page, closing as the player opens, can call off a lookup
        // this scene still wants. Asking again changes nothing once loaded.
        if options.lyrics, style != .off, let playback = NotchMusicService.shared.playback {
            lyrics.update(playback: playback, visible: true)
        }
        let hasLyrics = options.lyrics && lyrics.state == .ready && lyrics.lyrics?.lines.isEmpty == false && !hidesLyrics
        var target = phase
        if isPlayer, showsLibrary {
            // The library takes the lyrics' place beside the cover.
            target = .lyrics
        } else if !showsMusic || style == .off {
            target = .wallpaper
        } else {
            switch phase {
            case .wallpaper:
                if Date().timeIntervalSince(shownAt) > 2 { target = style == .fullScreen ? .fullArt : .art }
            case .art, .fullArt:
                // The full-screen player opens on its lyrics as soon as they are
                // there; the lock screen lets the cover show first.
                if hasLyrics && dwell > (isPlayer ? 0 : 2.4) { target = .lyrics }
                if style == .fullScreen && phase == .art { target = .fullArt }
                if style == .blurred && phase == .fullArt { target = .art }
            case .lyrics:
                if !hasLyrics { target = style == .fullScreen ? .fullArt : .art }
                if isPlayer, !showsMusic { target = .wallpaper }
            }
        }
        guard target != phase else { return }
        previous = phase
        withAnimation(.easeOut(duration: 0.42)) { phase = target }
        phaseSince = Date()
    }

    private func makeBackgrounds(_ image: NSImage?) {
        blurGeneration += 1
        let generation = blurGeneration
        guard let image, let cg = image.cgImage(forProposedRect: nil, context: nil, hints: nil) else {
            artSoft = nil
            artHeavy = nil
            return
        }
        DispatchQueue.global(qos: .userInitiated).async {
            let side: CGFloat = 1200
            var source = CIImage(cgImage: cg)
            source = source.transformed(by: CGAffineTransform(scaleX: side / source.extent.width, y: side / source.extent.height))
            let extent = source.extent
            // The square cover is cropped to the screen's shape, so the blur
            // grows toward the visible top and bottom and stays light between.
            func gradient(_ y0: CGFloat, _ c0: CIColor, _ y1: CGFloat, _ c1: CIColor) -> CIImage? {
                CIFilter(name: "CISmoothLinearGradient", parameters: [
                    "inputPoint0": CIVector(x: 0, y: y0), "inputPoint1": CIVector(x: 0, y: y1),
                    "inputColor0": c0, "inputColor1": c1])?.outputImage?.cropped(to: extent)
            }
            guard let upper = gradient(side * 0.80, .white, side * 0.56, .black),
                  let lower = gradient(side * 0.44, .black, side * 0.20, .white) else { return }
            let mask = upper.applyingFilter("CIMaximumCompositing", parameters: [kCIInputBackgroundImageKey: lower])
            let base = source.clampedToExtent().applyingFilter("CIGaussianBlur", parameters: [kCIInputRadiusKey: side * 0.004])
            let soft = base
                .applyingFilter("CIMaskedVariableBlur", parameters: ["inputMask": mask, kCIInputRadiusKey: side * 0.03])
                .cropped(to: extent)
                .applyingFilter("CIColorControls", parameters: [kCIInputSaturationKey: 1.08, kCIInputBrightnessKey: -0.04])
            let heavy = source.clampedToExtent()
                .applyingFilter("CIGaussianBlur", parameters: [kCIInputRadiusKey: side * 0.045])
                .cropped(to: extent)
                .applyingFilter("CIColorControls", parameters: [kCIInputSaturationKey: 1.2, kCIInputBrightnessKey: -0.16])
            let context = CIContext()
            guard let softImage = context.createCGImage(soft, from: extent),
                  let heavyImage = context.createCGImage(heavy, from: extent) else { return }
            let size = NSSize(width: side, height: side)
            DispatchQueue.main.async {
                guard self.blurGeneration == generation else { return }
                self.artSoft = NSImage(cgImage: softImage, size: size)
                self.artHeavy = NSImage(cgImage: heavyImage, size: size)
            }
        }
    }
}

// MARK: - Motion

private enum LockMotion {
    static func background(_ from: LockPhase, _ to: LockPhase) -> Animation {
        if from == .fullArt || to == .fullArt { return .easeInOut(duration: 0.22) }
        if to == .lyrics || from == .lyrics { return .easeInOut(duration: 0.4) }
        return .easeInOut(duration: 0.55).delay(0.1)
    }
    static func reveal(_ from: LockPhase, _ to: LockPhase) -> Animation {
        if from == .fullArt || to == .fullArt { return .easeInOut(duration: 0.22) }
        return .easeOut(duration: 0.42)
    }
    static let move = Animation.spring(response: 0.42, dampingFraction: 0.88)
    static let lyricsIn = Animation.easeOut(duration: 0.34).delay(0.16)
}

private struct LockFX: ViewModifier {
    var blur: CGFloat
    var opacity: Double
    var scale: CGFloat
    var dx: CGFloat = 0
    func body(content: Content) -> some View {
        content.scaleEffect(scale).blur(radius: blur).offset(x: dx).opacity(opacity)
    }
}

private extension AnyTransition {
    static func lockElement(from: LockPhase, to: LockPhase) -> AnyTransition {
        let fast = from == .fullArt || to == .fullArt
        let animation: Animation = fast ? .easeInOut(duration: 0.22) : .easeOut(duration: 0.42)
        return .asymmetric(
            insertion: .modifier(active: LockFX(blur: fast ? 0 : 10, opacity: 0, scale: fast ? 1 : 0.94),
                                 identity: LockFX(blur: 0, opacity: 1, scale: 1)).animation(animation.delay(fast ? 0 : 0.08)),
            removal: .modifier(active: LockFX(blur: fast ? 0 : 10, opacity: 0, scale: fast ? 1 : 0.96),
                               identity: LockFX(blur: 0, opacity: 1, scale: 1)).animation(.easeIn(duration: fast ? 0.18 : 0.22)))
    }

    static var lyricsColumn: AnyTransition {
        .asymmetric(
            insertion: .modifier(active: LockFX(blur: 10, opacity: 0, scale: 1, dx: 28),
                                 identity: LockFX(blur: 0, opacity: 1, scale: 1)).animation(LockMotion.lyricsIn),
            removal: .modifier(active: LockFX(blur: 8, opacity: 0, scale: 1),
                               identity: LockFX(blur: 0, opacity: 1, scale: 1)).animation(.easeIn(duration: 0.18)))
    }

    /// A new song's words and cover: the old blur out, the new blur in.
    static var trackSwap: AnyTransition {
        .asymmetric(
            insertion: .modifier(active: LockFX(blur: 8, opacity: 0, scale: 1), identity: LockFX(blur: 0, opacity: 1, scale: 1))
                .animation(.easeOut(duration: 0.18).delay(0.06)),
            removal: .modifier(active: LockFX(blur: 8, opacity: 0, scale: 1), identity: LockFX(blur: 0, opacity: 1, scale: 1))
                .animation(.easeIn(duration: 0.08)))
    }
}

private struct InteractiveRectsKey: PreferenceKey {
    static var defaultValue: [CGRect] = []
    static func reduce(value: inout [CGRect], nextValue: () -> [CGRect]) { value.append(contentsOf: nextValue()) }
}

private extension View {
    func reportsInteractiveRect() -> some View {
        background(GeometryReader { proxy in
            Color.clear.preference(key: InteractiveRectsKey.self, value: [proxy.frame(in: .named(lockSpace))])
        })
    }
}

// MARK: - Backdrop

/// Drawn once as the scene's background and again inside every glass element.
struct LockBackdrop: View {
    let wall: NSImage?
    let art: NSImage?
    let artSoft: NSImage?
    let artHeavy: NSImage?
    let phase: LockPhase
    let animation: Animation
    let size: CGSize

    var body: some View {
        ZStack {
            if let wall {
                fill(wall)
            } else {
                LinearGradient(colors: [Color(red: 0.11, green: 0.16, blue: 0.23), Color(red: 0.04, green: 0.07, blue: 0.09)],
                               startPoint: .top, endPoint: .bottom)
            }
            // In phase order, the lower art layer opaque beneath, so a change
            // between two layouts of the cover never shows the wallpaper.
            fill(artSoft ?? art, scale: 1.04).opacity(phase == .wallpaper ? 0 : 1)
            fill(artHeavy ?? artSoft ?? art, scale: 1.1).opacity(phase == .lyrics ? 1 : 0)
            fill(art).opacity(phase == .fullArt ? 1 : 0)
        }
        .frame(width: size.width, height: size.height)
        .clipped()
        .animation(animation, value: phase)
    }

    @ViewBuilder private func fill(_ image: NSImage?, scale: CGFloat = 1) -> some View {
        if let image {
            Image(nsImage: image)
                .resizable()
                .interpolation(.high)
                .aspectRatio(contentMode: .fill)
                .frame(width: size.width, height: size.height)
                .scaleEffect(scale)
                .clipped()
        } else {
            Color.black
        }
    }
}

// MARK: - The scene

struct NotchLockSceneView: View {
    @ObservedObject var state: NotchLockSceneState
    @ObservedObject var model: NotchLockScreenModel
    let screen: NSScreen
    var endPreview: () -> Void = {}
    @ObservedObject private var music = NotchMusicService.shared
    @ObservedObject private var lyrics = NotchLyricsService.shared
    @ObservedObject private var wallpaper = WallpaperProvider.shared
    @ObservedObject private var l10n = L10n.shared
    @State private var hintVisible = true

    var body: some View {
        let size = screen.frame.size
        let width = size.width, height = size.height
        let phase = state.phase
        let from = state.previous
        let backdrop = LockBackdrop(wall: wallpaper.image(for: screen), art: state.artwork ?? music.artwork, artSoft: state.artSoft,
                                    artHeavy: state.artHeavy, phase: phase,
                                    animation: LockMotion.background(from, phase), size: size)
        let showsMusic = state.showsMusic && music.playback != nil
        let aspect = LockLayout.aspect(of: state.artwork ?? music.artwork)

        ZStack(alignment: .topLeading) {
            // Over the wallpaper only the clock's part is covered, so the
            // system's login controls stay in view; the cover takes it all.
            backdrop.mask(backgroundMask)

            LockClockBlock(state: state, size: size, backdrop: backdrop)

            if state.options.widgets {
                VStack(spacing: 14) {
                    LockWidgetsRow(options: state.options)
                    NotchLockScreenActivities(model: model, size: CGSize(width: min(width - 64, 1000), height: 30))
                }
                .position(x: width / 2, y: height * 0.28 + 22)
                .opacity(phase == .wallpaper ? 1 : 0)
                .animation(.easeInOut(duration: 0.3), value: phase)
                .allowsHitTesting(false)
            }

            if showsMusic {
                LockArtCard(artwork: state.artwork ?? music.artwork, phase: phase, from: from, width: width, height: height)
                if phase == .wallpaper || phase == .fullArt {
                    LockWallpaperPlayer(phase: phase, width: width, height: height, backdrop: backdrop)
                        .transition(.lockElement(from: from, to: phase))
                }
                if phase == .art || phase == .lyrics {
                    LockCompactArtPlayer(phase: phase, width: width, height: height, aspect: aspect, backdrop: backdrop)
                        .transition(.lockElement(from: from, to: phase))
                }
                if phase == .lyrics, !state.showsLibrary, let lines = lyrics.lyrics?.lines, !lines.isEmpty {
                    LockLyricsColumn(lines: lines, offset: lyrics.offset, width: width, height: height, aspect: aspect)
                        .transition(.lyricsColumn)
                }
            }
            if state.isPlayer {
                if state.showsLibrary, phase == .lyrics {
                    let art = LockLayout.artFrame(phase: .lyrics, width: width, height: height, aspect: aspect)
                    let panelX = LockLayout.columnX(width: width, art: art)
                    let panelWidth = max(280, min(460, width * 0.36, width - panelX - 48))
                    let panelHeight = min(height * 0.62, art.height + 28 + 113)
                    NotchSpotifyLibraryPanel(backdrop: backdrop, screenSize: size)
                        .frame(width: panelWidth, height: panelHeight)
                        .position(x: panelX + panelWidth / 2, y: art.minY + panelHeight / 2)
                        .transition(.lyricsColumn)
                }
                LockPanelButtons(state: state)
                    .position(x: libraryButtonX(width: width, height: height),
                              y: libraryButtonY(width: width, height: height))
                    .animation(LockMotion.move, value: phase)
            }

            if state.isPreview && hintVisible {
                Text(state.isPlayer ? FeatureStrings.notchExtras(l10n.language).playerHint
                     : FeatureStrings.notchExtras(l10n.language).previewHint)
                    .font(.system(size: 12, weight: .medium))
                    .foregroundStyle(.white.opacity(0.75))
                    .padding(.horizontal, 14).padding(.vertical, 7)
                    .background(Capsule().fill(.black.opacity(0.35)))
                    .position(x: width / 2, y: height - 40)
                    .transition(.opacity)
            }
        }
        .frame(width: width, height: height)
        .coordinateSpace(name: lockSpace)
        .onPreferenceChange(InteractiveRectsKey.self) { state.interactiveRects = $0 }
        .contentShape(Rectangle())
        .onTapGesture { if state.isPreview { endPreview() } }
        .environment(\.colorScheme, .dark)
        .onAppear {
            DispatchQueue.main.asyncAfter(deadline: .now() + 3.5) {
                withAnimation(.easeOut(duration: 0.6)) { hintVisible = false }
            }
        }
    }

    /// Under the player, wherever the cover's layout puts it.
    private func libraryButtonX(width: CGFloat, height: CGFloat) -> CGFloat {
        let phase = state.phase == .wallpaper || state.phase == .fullArt ? LockPhase.art : state.phase
        return LockLayout.artFrame(phase: phase, width: width, height: height,
                                   aspect: LockLayout.aspect(of: state.artwork ?? music.artwork)).midX
    }

    private func libraryButtonY(width: CGFloat, height: CGFloat) -> CGFloat {
        if state.phase == .wallpaper { return height * 0.706 + 88 + 30 }
        if state.phase == .fullArt { return height * 0.8 + 88 + 30 }
        let art = LockLayout.artFrame(phase: state.phase, width: width, height: height)
        return art.maxY + 28 + 113 + 30
    }

    private var backgroundMask: some View {
        let full = state.isPreview || state.phase != .wallpaper
        return ZStack(alignment: .top) {
            Rectangle().opacity(full ? 1 : 0)
            LinearGradient(stops: [.init(color: .black, location: 0), .init(color: .black, location: 0.36),
                                   .init(color: .clear, location: 0.47)],
                           startPoint: .top, endPoint: .bottom)
        }
        .animation(.easeInOut(duration: 0.3), value: full)
    }
}

// MARK: - Clock and date

private struct LockClockBlock: View {
    @ObservedObject var state: NotchLockSceneState
    let size: CGSize
    let backdrop: LockBackdrop
    @ObservedObject private var music = NotchMusicService.shared

    var body: some View {
        let width = size.width, height = size.height
        let style = state.options.clockFont
        let tinted = state.phase == .art || state.phase == .lyrics
        let fontSize: CGFloat = {
            switch style {
            case .serif: return (height * 0.122).rounded()
            case .sans: return (height * 0.142).rounded()
            case .rounded: return (height * 0.134).rounded()
            }
        }()
        let tint = music.artworkTint
        let tintVector = SIMD4<Float>(Float(tint?.red ?? 1), Float(tint?.green ?? 1), Float(tint?.blue ?? 1), 0.42)
        let whiteVector = SIMD4<Float>(0.66, 0.84, 1.0, 0.34)
        let tintColor = tint.map { Color(.sRGB, red: 0.4 + $0.red * 0.6, green: 0.4 + $0.green * 0.6, blue: 0.4 + $0.blue * 0.6) }

        TimelineView(.everyMinute) { context in
            let parts = LockClockParts.timeParts(context.date)
            ZStack {
                ZStack {
                    Text(LockClockParts.dateString(context.date))
                        .foregroundStyle(.white.opacity(0.92))
                        .opacity(tinted ? 0 : 1)
                    Text(LockClockParts.dateString(context.date))
                        .foregroundStyle(tintColor ?? .white)
                        .opacity(tinted ? 1 : 0)
                }
                .font(style.dateFont(size: (height * 0.0265).rounded()))
                .shadow(color: .black.opacity(0.15), radius: 6, y: 2)
                .position(x: width / 2, y: height * 0.1065)

                Group {
                    if state.options.glassClock {
                        ZStack {
                            GlassClock(hours: parts.0, minutes: parts.1, style: style, fontSize: fontSize, tint: whiteVector,
                                       space: lockSpace, screenSize: size) { backdrop }
                                .opacity(tinted ? 0 : 1)
                            GlassClock(hours: parts.0, minutes: parts.1, style: style, fontSize: fontSize, tint: tintVector,
                                       space: lockSpace, screenSize: size) { backdrop }
                                .opacity(tinted ? 1 : 0)
                        }
                    } else {
                        Text("\(parts.0):\(parts.1)")
                            .font(Font(style.font(size: fontSize)))
                            .foregroundStyle(.white.opacity(0.92))
                    }
                }
                .position(x: width / 2, y: height * 0.19)
            }
            .animation(LockMotion.background(state.previous, state.phase), value: tinted)
        }
        .frame(width: width, height: height)
        .accessibilityHidden(true)
    }
}

enum LockClockParts {
    static func timeParts(_ date: Date) -> (String, String) {
        let template = DateFormatter.dateFormat(fromTemplate: "j", options: 0, locale: .current) ?? "h"
        let twelve = template.contains("h") || template.contains("K")
        let hours = DateFormatter()
        hours.dateFormat = twelve ? "h" : "H"
        let minutes = DateFormatter()
        minutes.dateFormat = "mm"
        return (hours.string(from: date), minutes.string(from: date))
    }

    static func dateString(_ date: Date) -> String {
        let formatter = DateFormatter()
        formatter.setLocalizedDateFormatFromTemplate("EEE MMM d")
        return formatter.string(from: date).replacingOccurrences(of: ",", with: "")
    }
}

// MARK: - The cover

private enum LockLayout {
    /// A cover's shape: a wide one, as a video's, keeps it up to 16:9; any
    /// other is cropped square.
    static func aspect(of image: NSImage?) -> CGFloat {
        guard let size = image?.size, size.width > 0, size.height > 0 else { return 1 }
        return min(16.0 / 9, max(1, size.width / size.height))
    }

    /// The cover's place: its height from the screen, its width from its shape.
    static func artFrame(phase: LockPhase, width: CGFloat, height: CGFloat, aspect: CGFloat = 1) -> CGRect {
        switch phase {
        case .lyrics:
            let side = min(height * 0.34, width * 0.24).rounded()
            let wide = (side * aspect).rounded()
            // Centred where a square one is, clear of the screen's edge.
            let midX = max(width * 0.3, 48 + wide / 2)
            return CGRect(x: midX - wide / 2, y: height * 0.3, width: wide, height: side)
        default:
            let side = (height * 0.424).rounded()
            let wide = min((side * aspect).rounded(), width - 160)
            return CGRect(x: (width - wide) / 2, y: height * 0.29, width: wide, height: side)
        }
    }

    /// Where the lyrics or the library begin: right of the cover, however wide it is.
    static func columnX(width: CGFloat, art: CGRect) -> CGFloat { max(width * 0.47, art.maxX + 44) }
}

private struct LockArtCard: View {
    let artwork: NSImage?
    let phase: LockPhase
    let from: LockPhase
    let width: CGFloat
    let height: CGFloat
    @ObservedObject private var music = NotchMusicService.shared

    var body: some View {
        let frame = LockLayout.artFrame(phase: phase, width: width, height: height, aspect: LockLayout.aspect(of: artwork))
        let shown = phase == .art || phase == .lyrics
        LockBigArtwork(image: artwork, radius: frame.width * 0.026)
            .id(music.playback?.track.title ?? "")
            .transition(.trackSwap)
            .frame(width: frame.width, height: frame.height)
            .position(x: frame.midX, y: frame.midY)
            .animation(LockMotion.move, value: phase)
            .scaleEffect(shown ? 1 : (phase == .fullArt ? 1.02 : 0.95), anchor: .center)
            .blur(radius: shown ? 0 : (phase == .fullArt ? 0 : 10))
            .opacity(shown ? 1 : 0)
            .animation(LockMotion.reveal(from, phase), value: phase)
            .allowsHitTesting(false)
    }
}

private struct LockBigArtwork: View {
    var image: NSImage?
    var radius: CGFloat

    var body: some View {
        ZStack {
            if let image {
                Image(nsImage: image).resizable().interpolation(.high).aspectRatio(contentMode: .fill)
            } else {
                Color.white.opacity(0.1)
                Image(systemName: "music.note").font(.system(size: 80, weight: .semibold)).foregroundStyle(.white.opacity(0.4))
            }
        }
        // Cropped to its place: filling it, the cover never reaches past it.
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .clipShape(RoundedRectangle(cornerRadius: radius, style: .continuous))
        .shadow(color: .black.opacity(0.28), radius: 26, y: 12)
    }
}

// MARK: - The players

/// The island's player on a pane of glass, over the wallpaper and floating
/// over a full-screen cover.
private struct LockWallpaperPlayer: View {
    let phase: LockPhase
    let width: CGFloat
    let height: CGFloat
    let backdrop: LockBackdrop

    var body: some View {
        let y = phase == .fullArt ? height * 0.8 : height * 0.706
        ZStack {
            LiquidGlassPanel(style: .panel(radius: 32, height: 176), space: lockSpace,
                             screenSize: CGSize(width: width, height: height)) { backdrop }
            NotchGlassPlayerView(showsRemaining: true)
        }
        .frame(width: 345, height: 176)
        .reportsInteractiveRect()
        .position(x: width / 2, y: y)
        .animation(LockMotion.move, value: phase)
    }
}

/// The small centred player under the cover.
private struct LockCompactArtPlayer: View {
    let phase: LockPhase
    let width: CGFloat
    let height: CGFloat
    var aspect: CGFloat = 1
    let backdrop: LockBackdrop

    var body: some View {
        let art = LockLayout.artFrame(phase: phase, width: width, height: height, aspect: aspect)
        let playerWidth = phase == .lyrics ? max(236, (art.height * 0.78).rounded()) : 274
        let playerHeight: CGFloat = 113
        ZStack {
            LiquidGlassPanel(style: GlassStyle(cornerRadius: 24, height: 113), space: lockSpace,
                             screenSize: CGSize(width: width, height: height)) { backdrop }
            LockCompactPlayerContent(width: playerWidth, height: playerHeight)
        }
        .frame(width: playerWidth, height: playerHeight)
        .reportsInteractiveRect()
        .position(x: art.midX, y: art.maxY + 28 + playerHeight / 2)
        .animation(LockMotion.move, value: phase)
    }
}

private struct LockCompactPlayerContent: View {
    var width: CGFloat
    var height: CGFloat
    @ObservedObject private var music = NotchMusicService.shared
    @ObservedObject private var l10n = L10n.shared

    var body: some View {
        let scale = width / 274
        let text = FeatureStrings.radialMenu(l10n.language)
        ZStack(alignment: .topLeading) {
            if let playback = music.playback {
                VStack(spacing: 1.5) {
                    Text(playback.track.title ?? text.mediaNowPlaying)
                        .font(.system(size: 12.5, weight: .semibold))
                        .foregroundStyle(.white)
                    Text(playback.track.artist ?? playback.track.album ?? "")
                        .font(.system(size: 12, weight: .medium))
                        .foregroundStyle(.white.opacity(0.8))
                }
                .lineLimit(1)
                .frame(width: width - 96)
                .id(playback.track.title ?? "")
                .transition(.trackSwap)
                .position(x: width / 2, y: 30)

                NotchEqualizerBars(isPlaying: playback.isPlaying, bars: 4, barWidth: 1.6, height: 10,
                                   tint: music.artworkTint?.color ?? .white)
                    .frame(width: 20, height: 12)
                    .position(x: width - 28, y: 26)

                GlassTimeline(playback: playback, compact: true, showsRemaining: true)
                    .padding(.horizontal, 22)
                    .frame(width: width)
                    .position(x: width / 2, y: 55)

                GlassTransport(playback: playback, spacing: 53 * scale, compact: true)
                    .position(x: width / 2, y: 86)
            }
        }
        .frame(width: width, height: height)
    }
}

/// The island's player as a card of 345 × 174 points: the cover, the song,
/// its bars, a timeline that seeks and the player's buttons.
struct NotchGlassPlayerView: View {
    var showsRemaining = false
    @ObservedObject private var music = NotchMusicService.shared
    @ObservedObject private var l10n = L10n.shared

    var body: some View {
        let text = FeatureStrings.radialMenu(l10n.language)
        ZStack(alignment: .topLeading) {
            if let playback = music.playback {
                NotchArtwork(image: music.artwork, size: 56, source: playback.track)
                    .id(playback.track.title ?? "")
                    .transition(.trackSwap)
                    .offset(x: 18, y: 19)

                VStack(alignment: .leading, spacing: 1.5) {
                    Text(playback.track.title ?? text.mediaNowPlaying)
                        .font(.system(size: 13, weight: .semibold))
                        .foregroundStyle(.white)
                        .frame(height: 16)
                    Text(playback.track.artist ?? playback.track.album ?? "")
                        .font(.system(size: 12))
                        .foregroundStyle(.white.opacity(0.72))
                        .frame(height: 15)
                }
                .lineLimit(1)
                .frame(width: 198, alignment: .leading)
                .id(playback.track.title ?? "")
                .transition(.trackSwap)
                .offset(x: 90, y: 40.5)

                NotchEqualizerBars(isPlaying: playback.isPlaying, bars: 4, barWidth: 2.2, height: 15,
                                   tint: music.artworkTint?.color ?? .white)
                    .frame(width: 22, height: 15)
                    .position(x: 310, y: 44.75)

                GlassTimeline(playback: playback, compact: false, showsRemaining: showsRemaining)
                    .frame(width: 300)
                    .position(x: 172.5, y: 93)

                GlassTransport(playback: playback, spacing: 65, compact: false)
                    .position(x: 172.5, y: 133)
            }
        }
        .frame(width: 345, height: 174, alignment: .topLeading)
    }
}

/// Elapsed time, a bar that seeks and the time left or the length.
private struct GlassTimeline: View {
    let playback: NotchPlayback
    let compact: Bool
    let showsRemaining: Bool
    @ObservedObject private var music = NotchMusicService.shared
    @State private var dragging: Double?

    var body: some View {
        TimelineView(.periodic(from: .now, by: 0.25)) { context in
            let elapsed = dragging.map { $0 * playback.duration } ?? playback.position(at: context.date)
            let progress = playback.duration > 0 ? elapsed / playback.duration : 0
            HStack(spacing: compact ? 7 : 8) {
                Text(NotchLockScreenSupport.timestamp(elapsed))
                    .frame(width: compact ? 24 : 34, alignment: .leading)
                GeometryReader { proxy in
                    let barHeight: CGFloat = compact ? 4.5 : 6
                    ZStack(alignment: .leading) {
                        Capsule().fill(.white.opacity(0.22))
                        Capsule().fill(.white.opacity(0.72))
                            .frame(width: max(barHeight, proxy.size.width * min(1, max(0, progress))))
                    }
                    .frame(height: barHeight)
                    .frame(maxHeight: .infinity)
                    .contentShape(Rectangle())
                    .gesture(DragGesture(minimumDistance: 0)
                        .onChanged { value in dragging = min(1, max(0, value.location.x / max(1, proxy.size.width))) }
                        .onEnded { value in
                            let fraction = min(1, max(0, value.location.x / max(1, proxy.size.width)))
                            music.seek(to: fraction * playback.duration, in: playback.track, context: playback.commandContext)
                            dragging = nil
                        })
                    .allowsHitTesting(music.canSeek)
                }
                .frame(height: compact ? 14 : 18)
                Text(showsRemaining ? "-" + NotchLockScreenSupport.timestamp(max(0, playback.duration - elapsed))
                     : NotchLockScreenSupport.timestamp(playback.duration))
                    .frame(width: compact ? 30 : 38, alignment: .trailing)
            }
            .font(.system(size: compact ? 9 : 9.5, weight: .semibold).monospacedDigit())
            .foregroundStyle(.white.opacity(0.62))
        }
    }
}

/// The player's own buttons. Never a permission prompt: one asked here
/// would open behind the lock screen, where no one can answer it.
private struct GlassTransport: View {
    let playback: NotchPlayback
    let spacing: CGFloat
    let compact: Bool
    @ObservedObject private var music = NotchMusicService.shared
    @ObservedObject private var l10n = L10n.shared

    var body: some View {
        let text = FeatureStrings.radialMenu(l10n.language)
        HStack(spacing: spacing - (compact ? 34 : 40)) {
            button("backward.fill", size: compact ? 14 : 17, hit: compact ? 34 : 40, title: text.mediaPrevious, command: .previous)
                .opacity(music.lacksTrackSkipping(.previous) ? 0.35 : 1)
            button(playback.isPlaying ? "pause.fill" : "play.fill", size: compact ? 20 : 26, hit: compact ? 40 : 46,
                   title: text.mediaPlayPause, command: .toggle)
            button("forward.fill", size: compact ? 14 : 17, hit: compact ? 34 : 40, title: text.mediaNext, command: .next)
                .opacity(music.lacksTrackSkipping(.next) ? 0.35 : 1)
        }
    }

    private func button(_ symbol: String, size: CGFloat, hit: CGFloat, title: String, command: NotchMusicService.Command) -> some View {
        Button {
            _ = music.send(command, context: playback.commandContext)
        } label: {
            Image(systemName: symbol)
                .font(.system(size: size, weight: .semibold))
                .foregroundStyle(.white)
                .contentTransition(.symbolEffect(.replace))
                .frame(width: hit, height: hit)
                .contentShape(Circle())
        }
        .buttonStyle(NotchButtonStyle(cornerRadius: hit / 2))
        .disabled(!music.canPerform(command))
        .accessibilityLabel(title)
    }
}

// MARK: - Widgets

/// Weather, the Mac's battery, headphones and Focus, under the clock as a
/// phone keeps its lock screen widgets.
private struct LockWidgetsRow: View {
    let options: NotchLockSceneOptions
    @ObservedObject private var weather = NotchWeatherService.shared
    @ObservedObject private var focus = NotchFocusService.shared
    @ObservedObject private var monitor = SystemMonitor.shared
    @State private var battery = LockBattery.read()

    var body: some View {
        TimelineView(.periodic(from: .now, by: 30)) { _ in
            HStack(spacing: 40) {
                if options.weather, let temperature = weather.displayTemperature() {
                    item(weather.symbol, temperature)
                }
                if let battery {
                    item(battery.plugged ? "bolt.fill" : Self.batterySymbol(battery.percent), "\(battery.percent)%")
                }
                if let headphones = monitor.snapshot.peripheralBatterySample.devices.first(where: { $0.kind == .audio }) {
                    item(NotchAccessorySupport.symbol(for: headphones.kind, name: headphones.name), "\(headphones.percent)%")
                }
                if focus.isFocused {
                    Image(systemName: focus.symbol).font(.system(size: 20, weight: .semibold))
                }
            }
            .foregroundStyle(.white.opacity(0.8))
            .shadow(color: .black.opacity(0.18), radius: 4, y: 1)
            .onAppear { battery = LockBattery.read() }
        }
        .onAppear {
            NotchFocusService.shared.setNeeded(true, by: "lockscreen")
            if options.weather { NotchWeatherService.shared.syncWithPreferences() }
        }
        .onDisappear { NotchFocusService.shared.setNeeded(false, by: "lockscreen") }
    }

    static func batterySymbol(_ level: Int) -> String {
        switch level {
        case ..<13: return "battery.0percent"
        case ..<38: return "battery.25percent"
        case ..<63: return "battery.50percent"
        case ..<88: return "battery.75percent"
        default: return "battery.100percent"
        }
    }

    private func item(_ symbol: String, _ text: String) -> some View {
        HStack(spacing: 9) {
            Image(systemName: symbol).font(.system(size: 19, weight: .semibold)).symbolRenderingMode(.monochrome)
            if !text.isEmpty {
                Text(text).font(.system(size: 21, weight: .semibold, design: .rounded)).monospacedDigit()
            }
        }
    }
}

/// The internal battery, read from the power sources directly: the island's
/// own sampling may be paused while the Mac is locked.
enum LockBattery {
    struct Reading: Equatable {
        var percent: Int
        var plugged: Bool
    }

    static func read() -> Reading? {
        guard let info = IOPSCopyPowerSourcesInfo()?.takeRetainedValue(),
              let list = IOPSCopyPowerSourcesList(info)?.takeRetainedValue() as? [CFTypeRef] else { return nil }
        for source in list {
            guard let description = IOPSGetPowerSourceDescription(info, source)?.takeUnretainedValue() as? [String: Any],
                  description[kIOPSTypeKey] as? String == kIOPSInternalBatteryType,
                  let current = description[kIOPSCurrentCapacityKey] as? Int,
                  let maximum = description[kIOPSMaxCapacityKey] as? Int, maximum > 0 else { continue }
            let state = description[kIOPSPowerSourceStateKey] as? String
            return Reading(percent: Int((Double(current) / Double(maximum) * 100).rounded()),
                           plugged: state == kIOPSACPowerValue)
        }
        return nil
    }
}

// MARK: - Lyrics

/// Publishes the current line only as it changes, so the column redraws once a line.
private final class LyricsClock: ObservableObject {
    @Published private(set) var index = -1
    private var timer: Timer?

    func start(lines: [NotchLyricLine], offset: Double) {
        timer?.invalidate()
        let timer = Timer(timeInterval: 1 / 20, repeats: true) { [weak self] _ in
            guard let self, let playback = NotchMusicService.shared.playback else { return }
            // The same reading of the offset as the island's lyrics: a later
            // offset holds each line back.
            let position = playback.position(at: Date()) - offset
            let index = (lines.lastIndex { $0.time <= position }) ?? -1
            if index != self.index { self.index = index }
        }
        RunLoop.main.add(timer, forMode: .common)
        self.timer = timer
    }

    func stop() { timer?.invalidate(); timer = nil }
}

private struct LineHeightsKey: PreferenceKey {
    static var defaultValue: [Int: CGFloat] = [:]
    static func reduce(value: inout [Int: CGFloat], nextValue: () -> [Int: CGFloat]) { value.merge(nextValue()) { $1 } }
}

private struct LockLyricsColumn: View {
    let lines: [NotchLyricLine]
    let offset: Double
    let width: CGFloat
    let height: CGFloat
    var aspect: CGFloat = 1
    @StateObject private var clock = LyricsClock()
    @State private var heights: [Int: CGFloat] = [:]

    var body: some View {
        let art = LockLayout.artFrame(phase: .lyrics, width: width, height: height, aspect: aspect)
        let columnX = LockLayout.columnX(width: width, art: art)
        let columnWidth = max(240, min(width * 0.34, width - columnX - 48))
        let columnHeight = min(height * 0.5, height * 0.92 - art.midY + height * 0.25)
        let fontSize = (height * 0.026).rounded()
        let spacing = fontSize * 0.78
        let current = max(clock.index, 0)
        let before = (0..<min(current, lines.count)).reduce(CGFloat(0)) { $0 + (heights[$1] ?? fontSize * 1.25) + spacing }
        let anchor = columnHeight * 0.38

        VStack(alignment: .leading, spacing: spacing) {
            ForEach(Array(lines.enumerated()), id: \.offset) { index, line in
                LockLyricRow(line: line, next: index + 1 < lines.count ? lines[index + 1].time : nil,
                             distance: index - clock.index, offset: offset, fontSize: fontSize)
                    .frame(width: columnWidth - 16, alignment: .leading)
                    .background(GeometryReader { proxy in
                        Color.clear.preference(key: LineHeightsKey.self, value: [index: proxy.size.height])
                    })
            }
        }
        .offset(y: anchor - before - (heights[current] ?? fontSize * 1.25) / 2)
        .animation(.spring(response: 0.4, dampingFraction: 0.9), value: current)
        .frame(width: columnWidth, height: columnHeight, alignment: .topLeading)
        .clipped()
        .onPreferenceChange(LineHeightsKey.self) { heights = $0 }
        .mask(LinearGradient(stops: [.init(color: .clear, location: 0), .init(color: .black, location: 0.2),
                                     .init(color: .black, location: 0.74), .init(color: .clear, location: 1)],
                             startPoint: .top, endPoint: .bottom))
        .position(x: columnX + columnWidth / 2, y: art.midY + height * 0.02)
        .allowsHitTesting(false)
        .onAppear { clock.start(lines: lines, offset: offset) }
        .onDisappear { clock.stop() }
    }
}

/// A line, the same text whether sung or not, so it never rewraps; the sung
/// one lights up letter by letter across the time it is sung, so a line that
/// wraps lights its first row before its second, as it is read.
private struct LockLyricRow: View {
    let line: NotchLyricLine
    let next: Double?
    let distance: Int
    let offset: Double
    var fontSize: CGFloat

    var body: some View {
        let words = line.text.isEmpty ? "♪" : line.text
        // One view for every line, so becoming the sung one swaps nothing;
        // only the sung line's clock runs.
        TimelineView(.animation(minimumInterval: 1.0 / 30, paused: distance != 0)) { context in
            let position = (NotchMusicService.shared.playback?.position(at: context.date) ?? 0) - offset
            Text(distance == 0 ? lit(words, progress: progress(at: position)) : AttributedString(words))
        }
        .font(.system(size: fontSize, weight: .bold))
        .foregroundStyle(.white)
        .lineSpacing(1)
        .fixedSize(horizontal: false, vertical: true)
        .opacity(distance == 0 ? 1 : (distance < 0 ? 0.3 : 0.42))
        .blur(radius: abs(distance) <= 1 ? 0 : min(3.2, CGFloat(abs(distance) - 1) * 1.1))
        .animation(.spring(response: 0.4, dampingFraction: 0.9), value: distance)
    }

    /// How far through its time the line is, from 0 to 1.
    private func progress(at time: Double) -> Double {
        let length = max(0.6, min(8, (next ?? line.time + 4) - line.time) * 0.9)
        return min(1, max(0, (time - line.time) / length))
    }

    /// The words lit up to `progress` in reading order: the letters sung in
    /// full white, the one being sung brightening, the rest dim.
    private func lit(_ words: String, progress: Double) -> AttributedString {
        let letters = Array(words)
        let reached = progress * Double(letters.count)
        let full = min(letters.count, Int(reached))
        var text = AttributedString(String(letters[0..<full]))
        if full < letters.count {
            var current = AttributedString(String(letters[full]))
            current.foregroundColor = .white.opacity(0.5 + 0.5 * (reached - Double(full)))
            var rest = AttributedString(String(letters[(full + 1)...]))
            rest.foregroundColor = .white.opacity(0.5)
            text += current
            text += rest
        }
        return text
    }
}

// MARK: - Spotify library

/// What goes beside the cover: the lyrics, which open on their own once
/// found, and the library. Each opens and closes here; the lyrics say while
/// they are being found, and when there are none.
private struct LockPanelButtons: View {
    @ObservedObject var state: NotchLockSceneState
    @ObservedObject private var lyrics = NotchLyricsService.shared
    @ObservedObject private var l10n = L10n.shared

    private var hasLines: Bool { lyrics.state == .ready && lyrics.lyrics?.lines.isEmpty == false }
    private var lyricsShown: Bool { state.phase == .lyrics && !state.showsLibrary && hasLines && !state.hidesLyrics }
    /// None for this song: none found, the lookup failed, or an instrumental.
    private var lyricsMissing: Bool {
        lyrics.state == .unavailable || lyrics.state == .failed || (lyrics.state == .ready && !hasLines)
    }

    var body: some View {
        let extras = FeatureStrings.notchExtras(l10n.language)
        let music = FeatureStrings.notchMusicExtras(l10n.language)
        HStack(spacing: 8) {
            if state.options.lyrics {
                pill(extras.lyricsTitle, symbol: lyricsShown ? "quote.bubble.fill" : "quote.bubble",
                     selected: lyricsShown, busy: lyrics.state == .loading, dimmed: lyricsMissing, action: toggleLyrics)
                    .help(lyrics.state == .loading ? music.loading : lyrics.state == .failed ? "\(music.failed) \(music.retry)"
                          : lyricsMissing ? (lyrics.state == .ready ? music.instrumental : music.unavailable) : extras.lyricsTitle)
            }
            pill(extras.library, symbol: "music.note.list", selected: state.showsLibrary, busy: false, dimmed: false) {
                withAnimation(LockMotion.move) { state.showsLibrary.toggle() }
            }
        }
    }

    /// Back from the library to the lyrics; otherwise open or close them,
    /// trying again where finding them failed.
    private func toggleLyrics() {
        withAnimation(LockMotion.move) {
            if state.showsLibrary {
                state.showsLibrary = false
                state.hidesLyrics = false
            } else if lyricsShown {
                state.hidesLyrics = true
            } else {
                state.hidesLyrics = false
                if lyrics.state == .failed { lyrics.retry() }
            }
        }
    }

    private func pill(_ title: String, symbol: String, selected: Bool, busy: Bool, dimmed: Bool,
                      action: @escaping () -> Void) -> some View {
        Button(action: action) {
            HStack(spacing: 7) {
                if busy {
                    ProgressView().controlSize(.small).scaleEffect(0.75).frame(width: 16, height: 16)
                } else {
                    Image(systemName: symbol).font(.system(size: 13, weight: .semibold))
                }
                Text(title).font(.system(size: 13, weight: .semibold))
            }
            .foregroundStyle(.white.opacity(dimmed ? 0.45 : 1))
            .padding(.horizontal, 14)
            .frame(height: 32)
            .background(.black.opacity(0.35), in: Capsule())
            .background(.white.opacity(selected ? 0.2 : 0), in: Capsule())
            .overlay(Capsule().strokeBorder(.white.opacity(selected ? 0.32 : 0.18), lineWidth: 0.5))
            .contentShape(Capsule())
            .animation(LockMotion.move, value: selected)
        }
        .buttonStyle(NotchButtonStyle(cornerRadius: 16))
    }
}

/// Finding a song and playing it in Spotify, or one of the person's
/// playlists, on a pane of glass beside the cover.
struct NotchSpotifyLibraryPanel: View {
    let backdrop: LockBackdrop
    let screenSize: CGSize
    @ObservedObject private var spotify = NotchSpotifyService.shared
    @ObservedObject private var l10n = L10n.shared
    @State private var query = ""
    @State private var link = ""
    /// The playlist being renamed, and the name typed so far.
    @State private var renaming: String?
    @State private var draft = ""
    @ObservedObject private var music = NotchMusicService.shared

    private var text: NotchExtrasStrings { FeatureStrings.notchExtras(l10n.language) }

    var body: some View {
        ZStack {
            LiquidGlassPanel(style: .panel(radius: 28, height: 300), space: lockSpace, screenSize: screenSize) { backdrop }
            RoundedRectangle(cornerRadius: 28, style: .continuous).fill(.black.opacity(0.42))
            VStack(alignment: .leading, spacing: 12) {
                HStack(spacing: 6) {
                    tabButton(text.searchSongs, symbol: "magnifyingglass", index: 0)
                    tabButton(text.playlists, symbol: "music.note.list", index: 1)
                    Spacer()
                }
                if spotify.tab == 0 { search } else { playlists }
            }
            .padding(18)
        }
        // A click inside never closes the player.
        .contentShape(RoundedRectangle(cornerRadius: 28, style: .continuous))
        .onTapGesture { }
        .foregroundStyle(.white)
    }

    private var search: some View {
        VStack(alignment: .leading, spacing: 12) {
            field(symbol: "magnifyingglass", prompt: text.searchSongs, text: $query, busy: spotify.loading)
                .onChange(of: query) { spotify.search(query) }
            ScrollView(.vertical, showsIndicators: false) {
                VStack(spacing: 4) {
                    ForEach(spotify.results) { track in
                        Button { spotify.play(track) } label: {
                            row(image: track.image, title: track.name, subtitle: track.artists)
                        }
                        .buttonStyle(NotchButtonStyle(cornerRadius: 10))
                    }
                }
            }
        }
    }

    @ViewBuilder private var playlists: some View {
        if let id = spotify.opened, let playlist = openedPlaylist(id) {
            page(playlist)
                .transition(.move(edge: .trailing).combined(with: .opacity))
        } else {
            playlistList
                .transition(.move(edge: .leading).combined(with: .opacity))
        }
    }

    /// An open page's playlist: one added by link, or from the library.
    private func openedPlaylist(_ id: String) -> NotchSpotifyService.Playlist? {
        spotify.playlists.first { $0.id == id } ?? spotify.library.first { $0.id == id }.map(spotify.playlist(for:))
    }

    private func open(_ playlist: NotchSpotifyService.Playlist) {
        withAnimation(.snappy(duration: 0.3)) { spotify.opened = playlist.id }
        spotify.load(playlist)
    }

    /// What keeps Notchwise from reading the Spotify app, and the way past
    /// it: Accessibility, or a Spotify started without Notchwise, which has
    /// to restart once.
    @ViewBuilder private var spotifyNotices: some View {
        if spotify.needsAccessibility {
            HStack(spacing: 8) {
                Text(text.spotifyAccessibilityHint)
                    .font(.system(size: 11, weight: .medium))
                    .foregroundStyle(.orange)
                    .fixedSize(horizontal: false, vertical: true)
                Spacer(minLength: 0)
                Button(text.openSettings) {
                    NotchLockScreenService.shared.endPreview()
                    Permissions.shared.openAccessibilitySettings()
                }
                .font(.system(size: 11, weight: .semibold))
                .buttonStyle(.borderless)
            }
        }
        if spotify.needsRestart || spotify.restarting {
            HStack(spacing: 10) {
                Text(text.restartSpotifyHint)
                    .font(.system(size: 11, weight: .medium))
                    .foregroundStyle(.white.opacity(0.7))
                    .fixedSize(horizontal: false, vertical: true)
                Spacer(minLength: 0)
                Button { spotify.restartSpotify() } label: {
                    HStack(spacing: 5) {
                        if spotify.restarting { ProgressView().controlSize(.mini) }
                        Text(text.restartSpotify)
                    }
                    .font(.system(size: 11, weight: .semibold))
                    .foregroundStyle(.black)
                    .padding(.horizontal, 10)
                    .frame(height: 24)
                    .background(Color.green, in: Capsule())
                }
                .buttonStyle(.plain)
                .disabled(spotify.restarting)
            }
            .padding(10)
            .background(.white.opacity(0.06), in: RoundedRectangle(cornerRadius: 10, style: .continuous))
        }
    }

    /// Your Library from the Spotify app: once imported, every playlist and
    /// album in it, private ones too; before, the way to bring it in.
    @ViewBuilder private var librarySection: some View {
        HStack(spacing: 6) {
            Text(text.yourLibrary)
                .font(.system(size: 11, weight: .semibold))
                .foregroundStyle(.white.opacity(0.55))
            Spacer(minLength: 0)
            if !spotify.library.isEmpty {
                Button { spotify.importLibrary() } label: {
                    Group {
                        if spotify.importing { ProgressView().controlSize(.mini) } else { Image(systemName: "arrow.clockwise") }
                    }
                    .frame(width: 24, height: 24)
                }
                .buttonStyle(NotchButtonStyle(cornerRadius: 12))
                .help(text.importLibrary)
            }
        }
        .padding(.top, 2)
        spotifyNotices
        if spotify.library.isEmpty {
            VStack(alignment: .leading, spacing: 8) {
                Text(text.importLibraryHint)
                    .font(.system(size: 11, weight: .medium))
                    .foregroundStyle(.white.opacity(0.6))
                    .fixedSize(horizontal: false, vertical: true)
                Button { spotify.importLibrary() } label: {
                    HStack(spacing: 6) {
                        if spotify.importing { ProgressView().controlSize(.small) }
                        Label(spotify.importing ? text.readingSpotify : text.importLibrary, systemImage: "square.and.arrow.down")
                    }
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundStyle(.black)
                    .padding(.horizontal, 14)
                    .frame(height: 30)
                    .background(Color.green, in: Capsule())
                }
                .buttonStyle(.plain)
                .disabled(spotify.importing)
            }
            .padding(.vertical, 4)
        } else {
            ForEach(spotify.library) { item in
                let playlist = spotify.playlist(for: item)
                HStack(spacing: 6) {
                    Button { open(playlist) } label: {
                        HStack(spacing: 0) {
                            row(image: spotify.covers[item.id], title: item.name, subtitle: item.detail)
                            Image(systemName: "chevron.right")
                                .font(.system(size: 11, weight: .semibold))
                                .foregroundStyle(.white.opacity(0.4))
                                .padding(.trailing, 6)
                        }
                    }
                    .buttonStyle(NotchButtonStyle(cornerRadius: 10))
                    Button { spotify.play(playlist) } label: {
                        Image(systemName: "play.fill").frame(width: 28, height: 28)
                    }
                    .buttonStyle(NotchButtonStyle(cornerRadius: 14))
                    .help(FeatureStrings.radialMenu(l10n.language).mediaPlayPause)
                }
            }
        }
    }

    private var playlistList: some View {
        VStack(alignment: .leading, spacing: 10) {
            field(symbol: "link", prompt: text.addPlaylist, text: $link, busy: spotify.adding)
                .onSubmit {
                    spotify.addPlaylist(link)
                    if !spotify.failure { link = "" }
                }
            if spotify.playlists.isEmpty || spotify.failure {
                Text(text.playlistHint)
                    .font(.system(size: 11, weight: .medium))
                    .foregroundStyle(spotify.failure ? .orange : .white.opacity(0.6))
                    .fixedSize(horizontal: false, vertical: true)
            }
            if spotify.controlDenied {
                // macOS was asked once and said no: the setting is the way back.
                HStack(spacing: 8) {
                    Text(text.spotifyControlHint)
                        .font(.system(size: 11, weight: .medium))
                        .foregroundStyle(.orange)
                        .fixedSize(horizontal: false, vertical: true)
                    Spacer(minLength: 0)
                    Button(text.openSettings) {
                        NotchLockScreenService.shared.endPreview()
                        Permissions.shared.openAutomationSettings()
                    }
                    .font(.system(size: 11, weight: .semibold))
                    .buttonStyle(.borderless)
                }
            } else if spotify.playlists.contains(where: \.unnamed) {
                Text(text.privatePlaylistHint)
                    .font(.system(size: 11, weight: .medium))
                    .foregroundStyle(.white.opacity(0.6))
                    .fixedSize(horizontal: false, vertical: true)
            }
            ScrollView(.vertical, showsIndicators: false) {
                VStack(alignment: .leading, spacing: 4) {
                    librarySection
                    let added = spotify.playlists.filter { playlist in !spotify.library.contains { $0.id == playlist.id } }
                    if !added.isEmpty {
                        Text(text.playlists)
                            .font(.system(size: 11, weight: .semibold))
                            .foregroundStyle(.white.opacity(0.55))
                            .padding(.top, 8)
                    }
                    ForEach(added) { playlist in
                        if renaming == playlist.id {
                            field(symbol: "pencil", prompt: text.privatePlaylist, text: $draft, busy: false)
                                .onSubmit {
                                    spotify.rename(playlist, to: draft)
                                    renaming = nil
                                }
                                .onExitCommand { renaming = nil }
                        } else {
                            HStack(spacing: 6) {
                                Button { open(playlist) } label: {
                                    HStack(spacing: 0) {
                                        row(image: playlist.image, title: playlist.unnamed ? text.privatePlaylist : playlist.name,
                                            subtitle: "Spotify")
                                        Image(systemName: "chevron.right")
                                            .font(.system(size: 11, weight: .semibold))
                                            .foregroundStyle(.white.opacity(0.4))
                                            .padding(.trailing, 6)
                                    }
                                }
                                .buttonStyle(NotchButtonStyle(cornerRadius: 10))
                                Button { spotify.play(playlist) } label: {
                                    Image(systemName: "play.fill").frame(width: 28, height: 28)
                                }
                                .buttonStyle(NotchButtonStyle(cornerRadius: 14))
                                .help(FeatureStrings.radialMenu(l10n.language).mediaPlayPause)
                            }
                            .contextMenu {
                                Button(text.rename) {
                                    draft = playlist.unnamed ? "" : playlist.name
                                    renaming = playlist.id
                                }
                                Button(text.remove, role: .destructive) { spotify.remove(playlist) }
                            }
                        }
                    }
                }
            }
        }
        .onAppear { spotify.refreshNames() }
    }

    /// A playlist as Spotify shows it: its cover, name and length, play,
    /// shuffle and open in Spotify, and its songs, the one playing lit.
    private func page(_ playlist: NotchSpotifyService.Playlist) -> some View {
        let state = spotify.pages[playlist.id] ?? .loading
        let online: [NotchSpotifyService.PlaylistTrack] = if case .loaded(let tracks) = state { tracks } else { [] }
        // A private playlist's songs, as last read in the Spotify app.
        let saved = spotify.appSongs[playlist.id] ?? []
        let tracks = online.isEmpty ? saved.map {
            NotchSpotifyService.PlaylistTrack(id: "app:\($0.number)", title: $0.title, artists: $0.artists,
                                              duration: $0.duration, explicit: $0.explicit, playable: true)
        } : online
        let playing = music.playback
        return VStack(alignment: .leading, spacing: 12) {
            Button { withAnimation(.snappy(duration: 0.3)) { spotify.opened = nil } } label: {
                Label(text.playlists, systemImage: "chevron.left")
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundStyle(.white.opacity(0.75))
            }
            .buttonStyle(.plain)
            HStack(alignment: .bottom, spacing: 14) {
                AsyncImage(url: playlist.image ?? spotify.covers[playlist.id]) { picture in
                    picture.resizable().aspectRatio(contentMode: .fill)
                } placeholder: {
                    Color.white.opacity(0.1).overlay(Image(systemName: playlist.isAlbum ? "square.stack" : "music.note.list").font(.system(size: 22))
                        .foregroundStyle(.white.opacity(0.4)))
                }
                .frame(width: 84, height: 84)
                .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
                .shadow(color: .black.opacity(0.35), radius: 10, y: 4)
                VStack(alignment: .leading, spacing: 6) {
                    Text(playlist.unnamed ? text.privatePlaylist : playlist.name)
                        .font(.system(size: 19, weight: .bold))
                        .lineLimit(2)
                    if !tracks.isEmpty {
                        let total = Duration.seconds(tracks.reduce(0) { $0 + $1.duration })
                        Label("\(tracks.count) · \(total.formatted(.units(allowed: [.hours, .minutes], width: .abbreviated)))",
                              systemImage: "music.note")
                            .font(.system(size: 11, weight: .semibold))
                            .foregroundStyle(.white.opacity(0.6))
                    }
                    HStack(spacing: 8) {
                        Button { spotify.play(playlist) } label: {
                            Image(systemName: "play.fill")
                                .font(.system(size: 14, weight: .bold))
                                .foregroundStyle(.black)
                                .frame(width: 36, height: 36)
                                .background(Color.green, in: Circle())
                        }
                        .buttonStyle(.plain)
                        .help(FeatureStrings.radialMenu(l10n.language).mediaPlayPause)
                        pageButton("shuffle", title: FeatureStrings.notchMusicExtras(l10n.language).shuffle) {
                            spotify.play(playlist, shuffled: true)
                        }
                        pageButton("arrow.up.right", title: FeatureStrings.notchMusicExtras(l10n.language).openPlayer) {
                            spotify.openInSpotify(playlist)
                        }
                    }
                }
                Spacer(minLength: 0)
            }
            switch state {
            case .loading:
                ProgressView().controlSize(.small).frame(maxWidth: .infinity, minHeight: 60)
            case .unavailable where tracks.isEmpty:
                // Private online: the Spotify app can still say.
                VStack(alignment: .leading, spacing: 10) {
                    spotifyNotices
                    Text(text.loadSongsHint)
                        .font(.system(size: 11, weight: .medium))
                        .foregroundStyle(.white.opacity(0.6))
                        .fixedSize(horizontal: false, vertical: true)
                    loadButton(playlist, prominent: true)
                }
            case .unavailable, .loaded:
                if online.isEmpty {
                    spotifyNotices
                    loadButton(playlist, prominent: false)
                }
                ScrollView(.vertical, showsIndicators: false) {
                    LazyVStack(spacing: 2) {
                        ForEach(Array(tracks.enumerated()), id: \.element.id) { index, track in
                            let current = playing?.track.title == track.title
                            Button {
                                if let song = saved.first(where: { "app:\($0.number)" == track.id }), online.isEmpty {
                                    spotify.play(song, in: playlist)
                                } else {
                                    spotify.play(track, in: playlist)
                                }
                            } label: {
                                trackRow(track, number: index + 1, current: current, playing: current && playing?.isPlaying == true)
                            }
                            .buttonStyle(NotchButtonStyle(cornerRadius: 8))
                            .disabled(!track.playable)
                        }
                    }
                }
                .mask(LinearGradient(stops: [.init(color: .black, location: 0), .init(color: .black, location: 0.92),
                                             .init(color: .clear, location: 1)], startPoint: .top, endPoint: .bottom))
            }
        }
        .onAppear { spotify.load(playlist) }
    }

    /// Reads the playlist's songs in the Spotify app: large before any are
    /// known, small over a list read before, to read it again.
    private func loadButton(_ playlist: NotchSpotifyService.Playlist, prominent: Bool) -> some View {
        let busy = spotify.reading == playlist.id
        return Button { spotify.loadSongs(playlist) } label: {
            HStack(spacing: 6) {
                if busy { ProgressView().controlSize(prominent ? .small : .mini) }
                Label(busy ? text.readingSpotify : text.loadSongs, systemImage: prominent ? "square.and.arrow.down" : "arrow.clockwise")
            }
            .font(.system(size: prominent ? 12 : 11, weight: .semibold))
            .foregroundStyle(prominent ? Color.black : .white.opacity(0.7))
            .padding(.horizontal, prominent ? 14 : 0)
            .frame(height: prominent ? 30 : 20)
            .background(prominent ? AnyShapeStyle(Color.green) : AnyShapeStyle(Color.clear), in: Capsule())
        }
        .buttonStyle(.plain)
        .disabled(spotify.reading != nil)
    }

    private func trackRow(_ track: NotchSpotifyService.PlaylistTrack, number: Int, current: Bool, playing: Bool) -> some View {
        HStack(spacing: 10) {
            Group {
                if playing {
                    NotchEqualizerBars(isPlaying: true, bars: 3, barWidth: 2, height: 10, tint: .green)
                } else {
                    Text("\(number)")
                        .font(.system(size: 11, weight: .semibold))
                        .monospacedDigit()
                        .foregroundStyle(current ? Color.green : .white.opacity(0.45))
                }
            }
            .frame(width: 22)
            VStack(alignment: .leading, spacing: 1) {
                Text(track.title)
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundStyle(current ? Color.green : .white)
                HStack(spacing: 4) {
                    if track.explicit {
                        Text("E")
                            .font(.system(size: 8, weight: .heavy))
                            .foregroundStyle(.black)
                            .frame(width: 12, height: 12)
                            .background(.white.opacity(0.6), in: RoundedRectangle(cornerRadius: 2))
                    }
                    Text(track.artists)
                        .font(.system(size: 11, weight: .medium))
                        .foregroundStyle(.white.opacity(0.55))
                }
            }
            .lineLimit(1)
            Spacer(minLength: 6)
            Text(Duration.seconds(track.duration).formatted(.time(pattern: .minuteSecond)))
                .font(.system(size: 11, weight: .medium))
                .monospacedDigit()
                .foregroundStyle(.white.opacity(0.45))
        }
        .padding(.horizontal, 6)
        .frame(height: 38)
        .opacity(track.playable ? 1 : 0.4)
        .contentShape(Rectangle())
    }

    private func pageButton(_ symbol: String, title: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: symbol)
                .font(.system(size: 13, weight: .semibold))
                .frame(width: 32, height: 32)
                .background(.white.opacity(0.12), in: Circle())
        }
        .buttonStyle(.plain)
        .help(title)
        .accessibilityLabel(title)
    }

    private func field(symbol: String, prompt: String, text: Binding<String>, busy: Bool) -> some View {
        HStack(spacing: 8) {
            Image(systemName: symbol).foregroundStyle(.white.opacity(0.6))
            TextField(prompt, text: text)
                .textFieldStyle(.plain)
                .font(.system(size: 14, weight: .medium))
            if busy { ProgressView().controlSize(.small) }
        }
        .padding(.horizontal, 12)
        .frame(height: 34)
        .background(.white.opacity(0.1), in: Capsule())
    }

    private func tabButton(_ title: String, symbol: String, index: Int) -> some View {
        Button { spotify.tab = index } label: {
            Label(title, systemImage: symbol)
                .font(.system(size: 12, weight: .semibold))
                .padding(.horizontal, 12)
                .frame(height: 28)
                .background(.white.opacity(spotify.tab == index ? 0.2 : 0.06), in: Capsule())
        }
        .buttonStyle(.plain)
    }

    private func row(image: URL?, title: String, subtitle: String) -> some View {
        HStack(spacing: 10) {
            AsyncImage(url: image) { picture in
                picture.resizable().aspectRatio(contentMode: .fill)
            } placeholder: {
                Color.white.opacity(0.1).overlay(Image(systemName: "music.note").foregroundStyle(.white.opacity(0.4)))
            }
            .frame(width: 36, height: 36)
            .clipShape(RoundedRectangle(cornerRadius: 6, style: .continuous))
            VStack(alignment: .leading, spacing: 1) {
                Text(title).font(.system(size: 13, weight: .semibold))
                Text(subtitle).font(.system(size: 11, weight: .medium)).foregroundStyle(.white.opacity(0.6))
            }
            .lineLimit(1)
            Spacer(minLength: 0)
        }
        .padding(.horizontal, 6)
        .padding(.vertical, 4)
        .contentShape(Rectangle())
    }
}
