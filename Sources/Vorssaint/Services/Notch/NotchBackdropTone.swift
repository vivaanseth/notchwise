// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (C) 2026 Vorssaint

import AppKit
import ImageIO

/// Whether what lies behind the resting island is dark. The island is black;
/// over a black wallpaper and the dark menu bar it takes on, it would vanish,
/// so its edge then catches light. Read from the wallpaper, as the glass
/// already loads it: nothing on screen is recorded. Beside the menu bar the
/// wallpaper is what shows, since macOS tints the bar after it.
enum NotchBackdropTone {
    /// Dark below this luma, light again only above the higher one, so a
    /// backdrop on the line does not make the edge flicker.
    static let darkBelow = 0.18
    static let lightAbove = 0.24

    static func isDark(luma: Double, wasDark: Bool) -> Bool {
        wasDark ? luma < lightAbove : luma < darkBelow
    }

    /// Where `island` falls in a wallpaper drawn to fill `screen`, scaled to
    /// cover it and centred, as Fill Screen draws it. Both in AppKit's screen
    /// coordinates; the result is in the image's unit space, its origin at
    /// the top left.
    static func unitRect(island: CGRect, screen: CGRect, imageSize: CGSize) -> CGRect {
        guard screen.width > 0, screen.height > 0, imageSize.width > 0, imageSize.height > 0 else { return .null }
        let scale = max(screen.width / imageSize.width, screen.height / imageSize.height)
        let drawn = CGSize(width: imageSize.width * scale, height: imageSize.height * scale)
        let crop = CGPoint(x: (drawn.width - screen.width) / 2, y: (drawn.height - screen.height) / 2)
        let rect = CGRect(x: (island.minX - screen.minX + crop.x) / drawn.width,
                          y: (screen.maxY - island.maxY + crop.y) / drawn.height,
                          width: island.width / drawn.width, height: island.height / drawn.height)
        return rect.intersection(CGRect(x: 0, y: 0, width: 1, height: 1))
    }

    /// The mean luma of a region of `image`, given in its unit space with the
    /// origin at the top left, read from a few pixels' worth of it.
    static func luma(of image: CGImage, in unit: CGRect) -> Double? {
        guard !unit.isNull, !unit.isEmpty else { return nil }
        let width = CGFloat(image.width), height = CGFloat(image.height)
        let crop = CGRect(x: unit.minX * width, y: unit.minY * height,
                          width: max(1, unit.width * width), height: max(1, unit.height * height)).integral
        guard let region = image.cropping(to: crop),
              let space = CGColorSpace(name: CGColorSpace.sRGB) else { return nil }
        let columns = 16, rows = 4
        var pixels = [UInt8](repeating: 0, count: columns * rows * 4)
        let drawn = pixels.withUnsafeMutableBytes { buffer -> Bool in
            guard let context = CGContext(data: buffer.baseAddress, width: columns, height: rows, bitsPerComponent: 8,
                                          bytesPerRow: columns * 4, space: space,
                                          bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue) else { return false }
            context.interpolationQuality = .medium
            context.draw(region, in: CGRect(x: 0, y: 0, width: columns, height: rows))
            return true
        }
        guard drawn else { return nil }
        var total = 0.0
        for index in stride(from: 0, to: pixels.count, by: 4) {
            total += 0.2126 * Double(pixels[index]) + 0.7152 * Double(pixels[index + 1]) + 0.0722 * Double(pixels[index + 2])
        }
        return total / 255 / Double(columns * rows)
    }

    /// Without a wallpaper to read, or with Reduce Transparency making the
    /// menu bar solid, the bar is as dark as the system's appearance.
    static func fallbackIsDark(appearance: NSAppearance = NSApp.effectiveAppearance) -> Bool {
        appearance.bestMatch(from: [.darkAqua, .aqua]) == .darkAqua
    }
}

/// The wallpaper the island reads its tone from, kept small and read again
/// only when it changes. The picture itself when reading it asks nothing;
/// one in a protected folder, such as the Desktop, would ask for access, so
/// then the copy macOS renders of it in the user's cache, as long as that
/// copy is no older than the wallpaper choice it belongs to.
final class NotchWallpaperTone {
    static let shared = NotchWallpaperTone()

    /// The picture as last read, at most a few hundred pixels across.
    private(set) var image: CGImage?
    private var timer: Timer?
    private var observers: [(NotificationCenter, NSObjectProtocol)] = []
    private var listener: (() -> Void)?
    /// What was read last, by path and modification date; only on `queue`.
    private var stamp = ""
    private let queue = DispatchQueue(label: "notch.wallpaperTone", qos: .utility)

    /// Starts watching; `changed` runs on the main queue whenever the picture,
    /// the appearance or Reduce Transparency changes what the tone may be.
    func start(_ changed: @escaping () -> Void) {
        listener = changed
        defer { check() }
        guard timer == nil else { return }
        // macOS says nothing when the wallpaper changes on the same Space;
        // a look at two dates now and then notices it.
        let timer = Timer(timeInterval: 20, repeats: true) { [weak self] _ in self?.check() }
        timer.tolerance = 5
        RunLoop.main.add(timer, forMode: .common)
        self.timer = timer
        let workspace = NSWorkspace.shared.notificationCenter
        for name in [NSWorkspace.activeSpaceDidChangeNotification, NSWorkspace.didWakeNotification] {
            observers.append((workspace, workspace.addObserver(forName: name, object: nil, queue: .main) { [weak self] _ in
                self?.check()
            }))
        }
        observers.append((workspace, workspace.addObserver(
            forName: NSWorkspace.accessibilityDisplayOptionsDidChangeNotification, object: nil, queue: .main) { [weak self] _ in
                self?.listener?()
            }))
        let distributed = DistributedNotificationCenter.default()
        observers.append((distributed, distributed.addObserver(
            forName: Notification.Name("AppleInterfaceThemeChangedNotification"), object: nil, queue: .main) { [weak self] _ in
                self?.listener?()
            }))
    }

    func stop() {
        timer?.invalidate()
        timer = nil
        for (center, observer) in observers { center.removeObserver(observer) }
        observers.removeAll()
        listener = nil
    }

    /// Whether the wallpaper behind `island` is dark, on a display whose
    /// frame is `screen`, both in AppKit's screen coordinates.
    func isDark(behind island: CGRect, screen: CGRect, wasDark: Bool) -> Bool {
        guard !NSWorkspace.shared.accessibilityDisplayShouldReduceTransparency, let image else {
            return NotchBackdropTone.fallbackIsDark()
        }
        let unit = NotchBackdropTone.unitRect(island: island, screen: screen,
                                              imageSize: CGSize(width: image.width, height: image.height))
        guard let luma = NotchBackdropTone.luma(of: image, in: unit) else { return NotchBackdropTone.fallbackIsDark() }
        return NotchBackdropTone.isDark(luma: luma, wasDark: wasDark)
    }

    /// Reads the picture again if it changed.
    func check() {
        let desktop = NSScreen.main.flatMap { NSWorkspace.shared.desktopImageURL(for: $0) }
        queue.async { [weak self] in
            guard let self else { return }
            let source = Self.source(desktop: desktop)
            let stamp = source.map { "\($0.url.path)|\($0.date)" } ?? ""
            guard stamp != self.stamp else { return }
            self.stamp = stamp
            let image = source.flatMap { Self.load($0.url) }
            DispatchQueue.main.async {
                self.image = image
                self.listener?()
            }
        }
    }

    private static func source(desktop: URL?) -> (url: URL, date: TimeInterval)? {
        if var url = desktop, !isProtected(url) {
            var isDirectory: ObjCBool = false
            if FileManager.default.fileExists(atPath: url.path, isDirectory: &isDirectory),
               isDirectory.boolValue || url.pathExtension == "madesktop" {
                // Aerial and dynamic pictures are bundles; macOS keeps a still of each.
                let name = url.deletingPathExtension().lastPathComponent
                url = URL(fileURLWithPath: "/System/Library/Desktop Pictures/.thumbnails/\(name).heic")
            }
            if let date = modified(url) { return (url, date) }
        }
        guard let rendering = newestRendering() else { return nil }
        // A rendering left from an earlier picture, of a kind macOS keeps no
        // copy of, says nothing about this one.
        let chosen = modified(FileManager.default.homeDirectoryForCurrentUser
            .appendingPathComponent("Library/Application Support/com.apple.wallpaper/Store/Index.plist")) ?? 0
        return rendering.date >= chosen - 10 ? rendering : nil
    }

    /// Folders macOS asks before an app reads from.
    private static func isProtected(_ url: URL) -> Bool {
        let home = FileManager.default.homeDirectoryForCurrentUser.path
        let path = url.standardizedFileURL.path
        return ["Desktop", "Documents", "Downloads", "Library/Mobile Documents"].contains { path.hasPrefix("\(home)/\($0)/") }
            || path.hasPrefix("/Volumes/")
    }

    /// The newest picture macOS rendered for a wallpaper, in the user's cache.
    private static func newestRendering() -> (url: URL, date: TimeInterval)? {
        var buffer = [CChar](repeating: 0, count: Int(PATH_MAX))
        guard confstr(_CS_DARWIN_USER_CACHE_DIR, &buffer, buffer.count) > 0 else { return nil }
        let root = URL(fileURLWithPath: String(cString: buffer)).appendingPathComponent("com.apple.wallpaper.caches")
        let manager = FileManager.default
        guard let folders = try? manager.contentsOfDirectory(at: root, includingPropertiesForKeys: nil) else { return nil }
        var newest: (url: URL, date: TimeInterval)?
        for folder in folders where folder.lastPathComponent.hasPrefix("extension-") {
            let files = (try? manager.contentsOfDirectory(at: folder, includingPropertiesForKeys: [.contentModificationDateKey])) ?? []
            for file in files where ["png", "heic", "jpg", "jpeg"].contains(file.pathExtension.lowercased()) {
                guard let date = modified(file) else { continue }
                if date > newest?.date ?? -.infinity { newest = (file, date) }
            }
        }
        return newest
    }

    private static func modified(_ url: URL) -> TimeInterval? {
        (try? url.resourceValues(forKeys: [.contentModificationDateKey]).contentModificationDate)?.timeIntervalSince1970
    }

    private static func load(_ url: URL) -> CGImage? {
        guard let source = CGImageSourceCreateWithURL(url as CFURL, nil) else { return nil }
        return CGImageSourceCreateThumbnailAtIndex(source, 0, [
            kCGImageSourceCreateThumbnailFromImageAlways: true,
            kCGImageSourceThumbnailMaxPixelSize: 480,
            kCGImageSourceCreateThumbnailWithTransform: true
        ] as CFDictionary)
    }
}
