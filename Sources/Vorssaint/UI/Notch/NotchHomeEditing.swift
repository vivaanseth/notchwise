// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (C) 2026 Vorssaint

import SwiftUI

// MARK: - Into editing and out

/// The home's top bar: the pencil into editing; while editing, the plus for
/// the gallery and the check out of it.
struct NotchHomeEditButton: View {
    @ObservedObject private var layout = NotchHomeLayout.shared
    @ObservedObject private var l10n = L10n.shared

    var body: some View {
        let text = FeatureStrings.notchExtras(l10n.language)
        if layout.editing {
            NotchIconButton(symbol: "plus", title: text.addWidget, selected: layout.showingGallery) {
                layout.configuring = nil
                layout.showingGallery.toggle()
            }
            NotchIconButton(symbol: "checkmark", title: text.done) { layout.editing = false }
        } else {
            NotchIconButton(symbol: "pencil", title: text.editHome) { layout.editing = true }
        }
    }
}

// MARK: - Over each widget while editing

/// A dashed edge, the minus that removes the widget and the handle that
/// sizes it, on its corners, clear of what it shows.
struct NotchHomeEditChrome: View {
    let item: NotchHomeItem
    let lifted: Bool
    let resize: AnyGesture<DragGesture.Value>
    @ObservedObject private var layout = NotchHomeLayout.shared
    @ObservedObject private var l10n = L10n.shared

    var body: some View {
        let text = FeatureStrings.notchExtras(l10n.language)
        RoundedRectangle(cornerRadius: 15, style: .continuous)
            .strokeBorder(.white.opacity(lifted ? 0.7 : 0.3), style: StrokeStyle(lineWidth: 1, dash: [4, 3]))
            .overlay(alignment: .topLeading) {
                Button { layout.remove(item.id) } label: {
                    Image(systemName: "minus")
                        .font(.system(size: 9, weight: .heavy))
                        .foregroundStyle(.black)
                        .frame(width: 20, height: 20)
                        .background(Color(white: 0.85), in: Circle())
                        .shadow(color: .black.opacity(0.3), radius: 2, y: 1)
                }
                .buttonStyle(.plain)
                .offset(x: -6, y: -6)
                .help(text.remove)
                .accessibilityLabel(text.remove)
            }
            .overlay(alignment: .bottomTrailing) {
                // A quarter ring at the corner, as a window's size grip.
                Circle()
                    .trim(from: 0, to: 0.25)
                    .stroke(.white.opacity(0.9), style: StrokeStyle(lineWidth: 3, lineCap: .round))
                    .frame(width: 22, height: 22)
                    .padding(4)
                    .contentShape(Rectangle())
                    .highPriorityGesture(resize)
                    .onHover { inside in
                        if inside { NSCursor.crosshair.push() } else { NSCursor.pop() }
                    }
                    .help(text.resize)
                    .accessibilityLabel(text.resize)
            }
            .help(item.widget.title(l10n.language))
    }
}

/// A widget for something not running now, while editing: its mark, its
/// name and that it shows while in use.
struct NotchHomePlaceholder: View {
    let widget: NotchHomeWidget
    let size: CGSize
    @ObservedObject private var l10n = L10n.shared

    var body: some View {
        HStack(spacing: 9) {
            Image(systemName: widget.symbol)
                .font(.system(size: 15, weight: .semibold))
                .foregroundStyle(widget.tint)
            if size.width >= 110 {
                VStack(alignment: .leading, spacing: 0) {
                    Text(widget.title(l10n.language))
                        .font(.system(size: 12, weight: .semibold))
                        .foregroundStyle(NotchStyle.primary)
                    Text(FeatureStrings.notchExtras(l10n.language).showsWhenRunning)
                        .font(.system(size: 10, weight: .medium))
                        .foregroundStyle(NotchStyle.tertiary)
                }
                .lineLimit(1)
                .minimumScaleFactor(0.8)
            }
            if size.width >= 110 { Spacer(minLength: 0) }
        }
        .notchHomeCard(widget.tint)
    }
}

// MARK: - The gallery

/// Every widget the island offers, to add one; a widget may be added more
/// than once, each with its own choices.
struct NotchHomeGallery: View {
    let service: NotchService
    @ObservedObject private var layout = NotchHomeLayout.shared
    @ObservedObject private var l10n = L10n.shared

    var body: some View {
        let text = FeatureStrings.notchExtras(l10n.language)
        let widgets = NotchHomeWidget.allCases.filter { widget in
            (widget.module.map(service.hubModules.contains) ?? true) && widget.isAvailable
        }
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                Text(text.widgets)
                    .font(.system(size: 13, weight: .semibold))
                    .foregroundStyle(NotchStyle.primary)
                Spacer()
                NotchPillButton(title: text.done, prominent: true) { layout.showingGallery = false }
            }
            LazyVGrid(columns: [GridItem(.adaptive(minimum: 104), spacing: 8)], spacing: 8) {
                ForEach(widgets) { widget in
                    Button {
                        let id = layout.add(widget)
                        layout.showingGallery = false
                        // A Mix holds nothing until it is told what to.
                        if widget == .mix { layout.configuring = id }
                    } label: {
                        VStack(spacing: 6) {
                            Image(systemName: widget.symbol)
                                .font(.system(size: 13, weight: .semibold))
                                .foregroundStyle(widget.tint)
                                .frame(width: 28, height: 28)
                                .background(widget.tint.opacity(0.16), in: Circle())
                            Text(widget.title(l10n.language))
                                .font(.system(size: 11, weight: .semibold))
                                .foregroundStyle(NotchStyle.primary)
                                .lineLimit(1)
                                .minimumScaleFactor(0.75)
                        }
                        .frame(maxWidth: .infinity)
                        .frame(height: 60)
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .notchPlatter(cornerRadius: 14)
                    .help(text.addWidget + ": " + widget.title(l10n.language))
                }
            }
            HStack {
                Spacer()
                NotchPillButton(title: text.resetLayout) {
                    layout.reset()
                    layout.showingGallery = false
                }
            }
        }
    }
}

// MARK: - A widget's own choices

/// Edit Widget: its size, exactly, and what it shows.
struct NotchHomeWidgetEditor: View {
    let service: NotchService
    let item: NotchHomeItem
    @ObservedObject private var layout = NotchHomeLayout.shared
    @ObservedObject private var l10n = L10n.shared

    var body: some View {
        let text = FeatureStrings.notchExtras(l10n.language)
        VStack(alignment: .leading, spacing: 12) {
            HStack(spacing: 9) {
                Image(systemName: item.widget.symbol)
                    .font(.system(size: 14, weight: .semibold))
                    .foregroundStyle(item.widget.tint)
                    .frame(width: 30, height: 30)
                    .background(item.widget.tint.opacity(0.16), in: Circle())
                VStack(alignment: .leading, spacing: 0) {
                    Text(text.editWidget)
                        .font(.system(size: 10, weight: .semibold))
                        .foregroundStyle(NotchStyle.tertiary)
                    Text(item.widget.title(l10n.language))
                        .font(.system(size: 13, weight: .semibold))
                        .foregroundStyle(NotchStyle.primary)
                }
                Spacer()
                NotchPillButton(title: text.done, prominent: true) { layout.configuring = nil }
            }
            section(text.width) {
                HStack(spacing: 6) {
                    ForEach(1...NotchHomeLayout.columns, id: \.self) { columns in
                        choice("\(columns)/\(NotchHomeLayout.columns)", selected: item.columns == columns) {
                            layout.resize(item.id, columns: columns, height: item.height)
                            layout.save()
                        }
                    }
                }
            }
            section(text.height) {
                NotchHomeStepper(value: "\(Int(item.height)) pt",
                                 decrease: { setHeight(item.height - 8) }, increase: { setHeight(item.height + 8) })
            }
            options
            HStack {
                Spacer()
                Button(role: .destructive) { layout.remove(item.id) } label: {
                    Label(text.remove, systemImage: "minus.circle.fill")
                        .font(.system(size: 11, weight: .semibold))
                        .foregroundStyle(Color.red)
                }
                .buttonStyle(.plain)
            }
        }
    }

    private func setHeight(_ height: CGFloat) {
        layout.resize(item.id, columns: item.columns, height: height)
        layout.save()
    }

    @ViewBuilder private var options: some View {
        switch item.widget {
        case .mix: NotchHomeMixOptions(item: item)
        case .shortcuts: shortcutOptions
        case .pomodoro: NotchHomePomodoroOptions()
        case .worldClock: zoneOptions
        case .vitals: metricOptions
        case .aiSpend: periodOptions
        default: EmptyView()
        }
    }

    private var shortcutOptions: some View {
        let chosen = item.actions
        let offered = NotchHomeAction.allCases.filter { $0.isAvailable(service) }
        return section(FeatureStrings.notchExtras(l10n.language).shortcuts) {
            LazyVGrid(columns: [GridItem(.adaptive(minimum: 150), spacing: 6)], spacing: 6) {
                ForEach(offered) { action in shortcutChoice(action, on: chosen.contains(action)) }
            }
        }
    }

    /// A shortcut to add to the widget or take off it.
    private func shortcutChoice(_ action: NotchHomeAction, on: Bool) -> some View {
        Button {
            layout.update(item.id) { item in
                var actions = item.actions
                if on { actions.removeAll { $0 == action } } else { actions.append(action) }
                item.options.actions = actions
            }
        } label: {
            HStack(spacing: 6) {
                Image(systemName: on ? "checkmark.circle.fill" : "circle")
                    .foregroundStyle(on ? action.tint : NotchStyle.tertiary)
                Image(systemName: action.symbol).foregroundStyle(action.tint)
                Text(action.title(l10n.language))
                    .foregroundStyle(NotchStyle.primary)
                    .lineLimit(1)
                Spacer(minLength: 0)
            }
            .font(.system(size: 11, weight: .semibold))
            .padding(.horizontal, 8)
            .frame(height: 28)
            .background(on ? AnyShapeStyle(action.tint.opacity(0.16)) : AnyShapeStyle(NotchStyle.control),
                        in: RoundedRectangle(cornerRadius: 9, style: .continuous))
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }

    private var zoneOptions: some View {
        section(FeatureStrings.notchExtras(l10n.language).timeZone) {
            LazyVGrid(columns: [GridItem(.adaptive(minimum: 96), spacing: 6)], spacing: 6) {
                ForEach(NotchHomeTimeZones.all, id: \.self) { zone in
                    choice(NotchHomeTimeZones.city(zone), selected: item.timeZone == zone) {
                        layout.update(item.id) { $0.options.timeZone = zone }
                    }
                }
            }
        }
    }

    private var metricOptions: some View {
        let chosen = item.metrics
        return section(FeatureStrings.notchExtras(l10n.language).vitals) {
            HStack(spacing: 6) {
                ForEach(NotchHomeMetric.allCases) { metric in
                    let on = chosen.contains(metric)
                    choice(metric.title(l10n.language), selected: on) {
                        layout.update(item.id) { item in
                            var metrics = item.metrics
                            if on { metrics.removeAll { $0 == metric } } else { metrics.append(metric) }
                            // Always at least one reading.
                            item.options.metrics = metrics.isEmpty ? [metric] : metrics
                        }
                    }
                }
            }
        }
    }

    private var periodOptions: some View {
        section(FeatureStrings.notchExtras(l10n.language).aiSpend) {
            HStack(spacing: 6) {
                ForEach(AgentPeriod.allCases) { period in
                    choice(FeatureStrings.notchAgents(l10n.language).period(period), selected: item.period == period) {
                        layout.update(item.id) { $0.options.period = period.rawValue }
                    }
                }
            }
        }
    }

    private func section<Content: View>(_ title: String, @ViewBuilder content: () -> Content) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(title)
                .font(.system(size: 10, weight: .semibold))
                .foregroundStyle(NotchStyle.tertiary)
            content()
        }
    }

    private func choice(_ title: String, selected: Bool, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Text(title)
                .font(.system(size: 11, weight: .semibold))
                .foregroundStyle(selected ? Color.black : NotchStyle.primary)
                .lineLimit(1)
                .minimumScaleFactor(0.75)
                .frame(maxWidth: .infinity)
                .frame(height: 26)
                .background(selected ? AnyShapeStyle(Color.white) : AnyShapeStyle(NotchStyle.control),
                            in: RoundedRectangle(cornerRadius: 8, style: .continuous))
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }
}

/// A value between a minus and a plus.
struct NotchHomeStepper: View {
    let value: String
    let decrease: () -> Void
    let increase: () -> Void

    var body: some View {
        HStack(spacing: 0) {
            Button(action: decrease) { Image(systemName: "minus").frame(width: 30, height: 26).contentShape(Rectangle()) }
                .buttonStyle(.plain)
            Text(value)
                .font(.system(size: 11, weight: .semibold, design: .rounded))
                .monospacedDigit()
                .frame(minWidth: 64)
            Button(action: increase) { Image(systemName: "plus").frame(width: 30, height: 26).contentShape(Rectangle()) }
                .buttonStyle(.plain)
        }
        .font(.system(size: 11, weight: .bold))
        .foregroundStyle(NotchStyle.primary)
        .background(NotchStyle.control, in: Capsule())
    }
}

/// The pomodoro's lengths, shared with the Timer page.
private struct NotchHomePomodoroOptions: View {
    @AppStorage(DefaultsKey.notchPomodoroFocusMinutes) private var focus = 25
    @AppStorage(DefaultsKey.notchPomodoroShortBreakMinutes) private var shortBreak = 5
    @AppStorage(DefaultsKey.notchPomodoroLongBreakMinutes) private var longBreak = 15
    @AppStorage(DefaultsKey.notchPomodoroTotalSessions) private var sessions = 4
    @ObservedObject private var l10n = L10n.shared

    var body: some View {
        let strings = FeatureStrings.notchActivities(l10n.language)
        VStack(alignment: .leading, spacing: 8) {
            row(strings.focus, minutes: $focus, step: 5, range: NotchPomodoroConfiguration.focusRange)
            row(strings.shortBreak, minutes: $shortBreak, step: 1, range: NotchPomodoroConfiguration.breakRange)
            row(strings.longBreak, minutes: $longBreak, step: 5, range: NotchPomodoroConfiguration.breakRange)
            HStack {
                Text(strings.totalSessions)
                    .font(.system(size: 11, weight: .semibold))
                    .foregroundStyle(NotchStyle.secondary)
                Spacer()
                NotchHomeStepper(value: "\(sessions)",
                                 decrease: { sessions = max(NotchPomodoroConfiguration.sessionRange.lowerBound, sessions - 1) },
                                 increase: { sessions = min(NotchPomodoroConfiguration.sessionRange.upperBound, sessions + 1) })
            }
        }
    }

    private func row(_ title: String, minutes: Binding<Int>, step: Int, range: ClosedRange<Int>) -> some View {
        let label = Measurement(value: Double(minutes.wrappedValue), unit: UnitDuration.minutes)
            .formatted(.measurement(width: .abbreviated, usage: .asProvided).locale(l10n.language.formattingLocale()))
        return HStack {
            Text(title)
                .font(.system(size: 11, weight: .semibold))
                .foregroundStyle(NotchStyle.secondary)
            Spacer()
            NotchHomeStepper(value: label,
                             decrease: { minutes.wrappedValue = max(range.lowerBound, minutes.wrappedValue - step) },
                             increase: { minutes.wrappedValue = min(range.upperBound, minutes.wrappedValue + step) })
        }
    }
}
