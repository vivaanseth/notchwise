// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (C) 2026 Vorssaint

import AppKit
import Combine
import SwiftUI

/// While a list of pieces or a widget holding them shows, their states are
/// read again this often, so a switch flipped elsewhere shows here too.
private let notchPieceTick = Timer.publish(every: 4, on: .main, in: .common).autoconnect()

// MARK: - One piece

/// A piece to click: its mark in its colour over its name, filled with
/// that colour while it is on. One that asks first turns red and says so,
/// and a second click within a few seconds runs it.
struct NotchPieceChip: View {
    let info: NotchPieceInfo
    let service: NotchService
    var compact = false
    @ObservedObject private var l10n = L10n.shared
    @State private var armed = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        let text = FeatureStrings.notchPieces(l10n.language)
        Button(action: click) {
            VStack(spacing: compact ? 2 : 4) {
                Image(systemName: info.symbol)
                    .font(.system(size: compact ? 11 : 13, weight: .semibold))
                    .foregroundStyle(info.active ? Color.black : (armed ? Color.red : info.tint))
                    .frame(width: compact ? 22 : 28, height: compact ? 22 : 28)
                    .background(info.active ? AnyShapeStyle(info.tint) : AnyShapeStyle(info.tint.opacity(0.16)), in: Circle())
                    .contentTransition(.symbolEffect(.replace))
                // Small, the name still shows on one line, so a cell is never
                // only a glyph to guess at.
                Text(armed ? text.confirmAgain : (info.value ?? info.title))
                    .font(.system(size: compact ? 9 : 10, weight: .semibold))
                    .foregroundStyle(armed ? Color.red : NotchStyle.secondary)
                    .multilineTextAlignment(.center)
                    .lineLimit(compact ? 1 : 2)
                    .minimumScaleFactor(0.75)
            }
            .padding(.horizontal, 4)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .background(armed ? Color.red.opacity(0.14) : Color.clear,
                        in: RoundedRectangle(cornerRadius: 12, style: .continuous))
            .contentShape(Rectangle())
        }
        .buttonStyle(NotchButtonStyle(cornerRadius: 12))
        .notchPlatter(cornerRadius: 12)
        .animation(reduceMotion ? nil : NotchStyle.Motion.state, value: armed)
        .animation(reduceMotion ? nil : NotchStyle.Motion.state, value: info.active)
        .help(info.confirmation ?? (info.subtitle.isEmpty ? info.title : info.title + " · " + info.subtitle))
        .accessibilityLabel(info.title)
        .accessibilityValue(info.value ?? "")
        .accessibilityAddTraits(info.active ? .isSelected : [])
        .contextMenu { NotchPieceAddToHome(piece: info.piece) }
    }

    private func click() {
        if info.confirmation != nil, !armed {
            armed = true
            DispatchQueue.main.asyncAfter(deadline: .now() + 3) { armed = false }
            return
        }
        armed = false
        info.perform(in: service)
    }
}

/// Puts the piece in the home's last Mix widget, or a new one.
struct NotchPieceAddToHome: View {
    let piece: NotchPiece
    @ObservedObject private var l10n = L10n.shared

    var body: some View {
        let text = FeatureStrings.notchPieces(l10n.language)
        Button {
            NotchHomeLayout.shared.addPiece(piece)
            QuickToolHUD.show(icon: "plus.square.on.square", message: text.addedToHome)
        } label: {
            Label(text.addToHome, systemImage: "plus.square.on.square")
        }
    }
}

/// A level as its slider, the same one the Controls page draws.
struct NotchPieceLevel: View {
    let item: NotchControlItem
    @AppStorage(DefaultsKey.brightnessControlEnabled) private var brightnessEnabled = false
    @ObservedObject private var l10n = L10n.shared

    var body: some View {
        switch item {
        case .volume: NotchAudioControls()
        case .keyboardLight: NotchKeyboardLightControls()
        default:
            if brightnessEnabled {
                NotchBrightnessControls()
            } else {
                // Off in Settings: the sun and the way to turn it on.
                Button {
                    NotchService.shared.perform {
                        SettingsRouter.shared.request(AppFeature.brightness.settingsDestination)
                        (NSApp.delegate as? AppDelegate)?.openSettingsWindow()
                    }
                } label: {
                    HStack(spacing: 8) {
                        Image(systemName: "sun.max.fill").frame(width: 18)
                        Text(FeatureStrings.notch(l10n.language).brightness).lineLimit(1)
                        Spacer(minLength: 4)
                        Text(l10n.s.menuSettings).foregroundStyle(.secondary)
                    }
                    .font(.system(size: 12, weight: .semibold))
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
            }
        }
    }
}

/// A reading drawn live: the weather's sky and temperature, the battery's
/// charge, the time, the date or the Focus.
struct NotchPieceReadingView: View {
    let reading: NotchPieceReading
    let service: NotchService
    var compact = false
    @ObservedObject private var weather = NotchWeatherService.shared
    @ObservedObject private var focus = NotchFocusService.shared
    @ObservedObject private var l10n = L10n.shared

    var body: some View {
        Group {
            switch reading {
            case .weather:
                stack(Image(systemName: weather.symbol).symbolRenderingMode(.multicolor),
                      weather.displayTemperature() ?? "–")
            case .battery:
                TimelineView(.periodic(from: .now, by: 30)) { _ in
                    let battery = LockBattery.read()
                    stack(Image(systemName: battery?.plugged == true ? "battery.100percent.bolt" : "battery.75percent")
                            .foregroundStyle(.green),
                          battery.map { "\($0.percent)%" } ?? "–")
                }
            case .time:
                TimelineView(.everyMinute) { context in
                    Text(context.date.formatted(.dateTime.hour().minute().locale(l10n.language.formattingLocale())))
                        .font(.system(size: compact ? 14 : 18, weight: .semibold, design: .rounded))
                        .monospacedDigit()
                }
            case .date:
                TimelineView(.everyMinute) { context in
                    VStack(spacing: 0) {
                        Text(context.date.formatted(.dateTime.weekday(.abbreviated).locale(l10n.language.formattingLocale())))
                            .font(.system(size: 9, weight: .bold))
                            .foregroundStyle(.red)
                        Text(context.date.formatted(.dateTime.day().locale(l10n.language.formattingLocale())))
                            .font(.system(size: compact ? 14 : 18, weight: .semibold, design: .rounded))
                    }
                }
            case .focus:
                stack(Image(systemName: focus.isFocused ? focus.symbol : "moon").foregroundStyle(.indigo),
                      focus.isFocused ? focus.modeName : FeatureStrings.notchExtras(l10n.language).off)
                    .onAppear { focus.setNeeded(true, by: "notch.piece.focus") }
                    .onDisappear { focus.setNeeded(false, by: "notch.piece.focus") }
            }
        }
        .foregroundStyle(NotchStyle.primary)
        .lineLimit(1)
        .minimumScaleFactor(0.6)
        .padding(4)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .notchPlatter(cornerRadius: 12)
    }

    private func stack(_ mark: some View, _ value: String) -> some View {
        VStack(spacing: 2) {
            mark.font(.system(size: compact ? 12 : 16, weight: .semibold))
            Text(value).font(.system(size: compact ? 10 : 12, weight: .semibold, design: .rounded))
        }
    }
}

/// Any piece as a cell: a reading drawn live, or a chip.
struct NotchPieceCell: View {
    let info: NotchPieceInfo
    let service: NotchService
    var compact = false

    var body: some View {
        if case .reading(let reading) = info.kind {
            NotchPieceReadingView(reading: reading, service: service, compact: compact)
                .help(info.title)
                .contextMenu { NotchPieceAddToHome(piece: info.piece) }
        } else {
            NotchPieceChip(info: info, service: service, compact: compact)
        }
    }
}

// MARK: - Every piece, in the island

/// The home's way to every control, out of the way while the home is edited.
struct NotchEverythingButton: View {
    let service: NotchService
    @ObservedObject private var layout = NotchHomeLayout.shared
    @ObservedObject private var l10n = L10n.shared

    var body: some View {
        if !layout.editing {
            NotchIconButton(symbol: "square.grid.3x3.fill", title: FeatureStrings.notchHub(l10n.language).allControls,
                            action: service.openEverything)
                .accessibilityIdentifier("notch.everything")
        }
    }
}

/// All controls: every piece the app has, by kind, found by typing. Shown
/// where the app panel shows, as a detail reached from the home and the
/// Controls page; a secondary click on any piece puts it on the home.
struct NotchEverythingView: View {
    @ObservedObject var service: NotchService
    let size: CGSize
    @ObservedObject private var store = NotchPieceStore.shared
    @ObservedObject private var l10n = L10n.shared
    @State private var query = ""
    @FocusState private var searching: Bool

    var body: some View {
        let text = FeatureStrings.notchPieces(l10n.language)
        let words = NotchEverythingView.words(query)
        let shown = store.pieces.filter { $0.matches(words) }
        let sections = NotchPieceSection.allCases.compactMap { section -> (NotchPieceSection, [NotchPieceInfo])? in
            let pieces = shown.filter { $0.section == section }
            return pieces.isEmpty ? nil : (section, pieces)
        }
        ScrollView {
            LazyVStack(alignment: .leading, spacing: 8) {
                ForEach(sections, id: \.0) { section, pieces in
                    Text(section.title(text).uppercased())
                        .font(.system(size: 10, weight: .bold))
                        .foregroundStyle(NotchStyle.tertiary)
                        .padding(.top, section == sections.first?.0 ? 2 : 6)
                    if section == .levels {
                        ForEach(pieces) { info in
                            if case .level(let item) = info.kind {
                                NotchPieceLevel(item: item)
                                    .padding(.horizontal, 10)
                                    .frame(height: 34)
                                    .notchPlatter(cornerRadius: 12)
                                    .contextMenu { NotchPieceAddToHome(piece: info.piece) }
                            }
                        }
                    } else {
                        LazyVGrid(columns: [GridItem(.adaptive(minimum: 82), spacing: 6)], spacing: 6) {
                            ForEach(pieces) { info in
                                NotchPieceCell(info: info, service: service).frame(height: 62)
                            }
                        }
                    }
                }
                if sections.isEmpty {
                    Text(text.noResults)
                        .font(.system(size: 12, weight: .semibold))
                        .foregroundStyle(NotchStyle.secondary)
                        .frame(maxWidth: .infinity)
                        .padding(.top, 30)
                }
            }
            .padding(.bottom, 6)
        }
        .scrollIndicators(.never)
        .notchScrollEdgeFade()
        .frame(width: size.width, height: size.height, alignment: .top)
        .notchBand(leading: { searchField(text) }, trailing: {
            NotchIconButton(symbol: "menubar.rectangle", title: text.fullPanel) {
                MenuPanelFocus.shared.showNormalPanel()
                service.showingEverything = false
            }
        })
        .onAppear {
            store.refresh(force: true)
            DispatchQueue.main.async { searching = true }
        }
        .onReceive(notchPieceTick) { _ in store.refresh() }
    }

    static func words(_ query: String) -> [String] {
        query.folding(options: [.caseInsensitive, .diacriticInsensitive], locale: nil)
            .split(whereSeparator: \.isWhitespace).map(String.init)
    }

    private func searchField(_ text: NotchPiecesStrings) -> some View {
        HStack(spacing: 4) {
            Image(systemName: "magnifyingglass")
                .font(.system(size: 11, weight: .medium))
                .foregroundStyle(NotchStyle.secondary)
            TextField(text.search, text: $query)
                .textFieldStyle(.plain)
                .font(.system(size: 12))
                .focused($searching)
                .accessibilityLabel(text.search)
            if !query.isEmpty {
                Button { query = ""; searching = true } label: {
                    Image(systemName: "xmark.circle.fill").foregroundStyle(.secondary)
                }
                .buttonStyle(.plain)
            }
        }
        .padding(.horizontal, 9)
        .frame(height: 26)
        .frame(maxWidth: 240)
        .background(NotchStyle.platter, in: Capsule())
    }
}

// MARK: - The Mix widget

/// The home's widget of any pieces at all: its levels as sliders across
/// it, then everything else in a grid of equal cells that fills its size.
struct NotchHomeMixWidget: View {
    let service: NotchService
    let pieces: [NotchPiece]
    let size: CGSize
    @ObservedObject private var store = NotchPieceStore.shared
    @ObservedObject private var l10n = L10n.shared

    var body: some View {
        let infos = pieces.compactMap(store.info)
        let levels = infos.filter(\.isLevel)
        let cells = infos.filter { !$0.isLevel }
        let padding: CGFloat = 6, spacing: CGFloat = 6, levelHeight: CGFloat = 30
        let width = max(0, size.width - padding * 2)
        let room = max(0, size.height - padding * 2 - CGFloat(levels.count) * (levelHeight + spacing))
        let columns = max(1, min(cells.count, Int((width + spacing) / (50 + spacing))))
        let rows = cells.isEmpty ? 0 : (cells.count + columns - 1) / columns
        let cellHeight = rows == 0 ? 0 : max(36, (room - CGFloat(rows - 1) * spacing) / CGFloat(rows))
        VStack(spacing: spacing) {
            ForEach(levels) { info in
                if case .level(let item) = info.kind {
                    NotchPieceLevel(item: item)
                        .padding(.horizontal, 8)
                        .frame(height: levelHeight)
                        .notchPlatter(cornerRadius: 10)
                }
            }
            if !cells.isEmpty {
                LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: spacing), count: columns), spacing: spacing) {
                    ForEach(cells) { info in
                        NotchPieceCell(info: info, service: service, compact: cellHeight < 54).frame(height: cellHeight)
                    }
                }
            }
            if infos.isEmpty {
                Text(store.pieces.isEmpty ? "" : FeatureStrings.notchPieces(l10n.language).emptyMix)
                    .font(.system(size: 11, weight: .semibold))
                    .foregroundStyle(NotchStyle.secondary)
                    .multilineTextAlignment(.center)
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
            }
        }
        .padding(padding)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
        .background(Color.purple.opacity(0.06))
        .notchPlatter(cornerRadius: 14)
        .onAppear { store.refresh() }
        .onReceive(notchPieceTick) { _ in store.refresh() }
    }
}

/// The Mix widget's choices: what it holds, in order, and every piece to
/// add, found by typing.
struct NotchHomeMixOptions: View {
    let item: NotchHomeItem
    @ObservedObject private var layout = NotchHomeLayout.shared
    @ObservedObject private var store = NotchPieceStore.shared
    @ObservedObject private var l10n = L10n.shared
    @State private var query = ""

    var body: some View {
        let text = FeatureStrings.notchPieces(l10n.language)
        let chosen = item.pieces
        let words = NotchEverythingView.words(query)
        let offered = store.pieces.filter { $0.matches(words) }
        VStack(alignment: .leading, spacing: 8) {
            Text(text.choosePieces)
                .font(.system(size: 10, weight: .semibold))
                .foregroundStyle(NotchStyle.tertiary)
            if !chosen.isEmpty {
                ScrollView(.horizontal) {
                    HStack(spacing: 6) {
                        ForEach(Array(chosen.enumerated()), id: \.element) { index, piece in
                            chosenPiece(piece, index: index, count: chosen.count, text: text)
                        }
                    }
                    .padding(.vertical, 1)
                }
                .scrollIndicators(.never)
            }
            HStack(spacing: 4) {
                Image(systemName: "magnifyingglass").font(.system(size: 11)).foregroundStyle(NotchStyle.secondary)
                TextField(text.search, text: $query).textFieldStyle(.plain).font(.system(size: 12))
            }
            .padding(.horizontal, 9)
            .frame(height: 26)
            .background(NotchStyle.control, in: Capsule())
            ScrollView {
                LazyVGrid(columns: [GridItem(.adaptive(minimum: 150), spacing: 6)], spacing: 6) {
                    ForEach(offered) { info in choice(info, on: chosen.contains(info.piece)) }
                }
            }
            .frame(height: 170)
            .scrollIndicators(.never)
        }
        .onAppear { store.refresh() }
    }

    private func chosenPiece(_ piece: NotchPiece, index: Int, count: Int, text: NotchPiecesStrings) -> some View {
        let info = store.info(piece)
        return HStack(spacing: 4) {
            if index > 0 {
                Button { move(piece, by: -1) } label: { Image(systemName: "chevron.left") }
                    .buttonStyle(.plain).help(text.moveEarlier)
            }
            Image(systemName: info?.symbol ?? "questionmark").foregroundStyle(info?.tint ?? .gray)
            Text(info?.title ?? piece.id).lineLimit(1)
            if index < count - 1 {
                Button { move(piece, by: 1) } label: { Image(systemName: "chevron.right") }
                    .buttonStyle(.plain).help(text.moveLater)
            }
            Button { toggle(piece) } label: { Image(systemName: "xmark.circle.fill").foregroundStyle(.secondary) }
                .buttonStyle(.plain)
                .help(FeatureStrings.notchExtras(l10n.language).remove)
        }
        .font(.system(size: 11, weight: .semibold))
        .foregroundStyle(NotchStyle.primary)
        .padding(.horizontal, 8)
        .frame(height: 26)
        .background((info?.tint ?? .gray).opacity(0.16), in: Capsule())
    }

    private func choice(_ info: NotchPieceInfo, on: Bool) -> some View {
        Button { toggle(info.piece) } label: {
            HStack(spacing: 6) {
                Image(systemName: on ? "checkmark.circle.fill" : "circle")
                    .foregroundStyle(on ? info.tint : NotchStyle.tertiary)
                Image(systemName: info.symbol).foregroundStyle(info.tint).frame(width: 16)
                Text(info.title).foregroundStyle(NotchStyle.primary).lineLimit(1)
                Spacer(minLength: 0)
            }
            .font(.system(size: 11, weight: .semibold))
            .padding(.horizontal, 8)
            .frame(height: 28)
            .background(on ? AnyShapeStyle(info.tint.opacity(0.16)) : AnyShapeStyle(NotchStyle.control),
                        in: RoundedRectangle(cornerRadius: 9, style: .continuous))
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .help(info.subtitle.isEmpty ? info.title : info.title + " · " + info.subtitle)
    }

    private func toggle(_ piece: NotchPiece) {
        layout.update(item.id) { item in
            var pieces = item.pieces
            if let index = pieces.firstIndex(of: piece) { pieces.remove(at: index) } else { pieces.append(piece) }
            item.options.pieces = pieces
        }
    }

    private func move(_ piece: NotchPiece, by offset: Int) {
        layout.update(item.id) { item in
            var pieces = item.pieces
            guard let index = pieces.firstIndex(of: piece) else { return }
            let target = min(max(0, index + offset), pieces.count - 1)
            pieces.swapAt(index, target)
            item.options.pieces = pieces
        }
    }
}
