// SPDX-License-Identifier: GPL-3.0-or-later
// Copyright (C) 2026 Vorssaint

import SwiftUI

/// A one-row rail whose columns do not all fit, shown a page of whole columns
/// at a time. A row of dots under it says how many pages there are and which
/// one shows, with arrows either side to turn them; swiping and the wheel
/// still scroll it, and each scroll comes to rest on a column's edge.
///
/// Columns that all fit once narrowed sit in one row with no dots.
struct NotchPagedRail<Item: Identifiable, Content: View>: View {
    let items: [Item]
    let paging: NotchRailPaging
    let width: CGFloat
    var spacing: CGFloat = 8
    @ViewBuilder let content: (Item) -> Content
    @ObservedObject private var l10n = L10n.shared
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var leading: Item.ID?

    private var leadingIndex: Int {
        leading.flatMap { id in items.firstIndex { $0.id == id } } ?? 0
    }
    private var page: Int {
        NotchLayout.railPage(leading: leadingIndex, perPage: paging.perPage, pages: paging.pages)
    }
    /// Columns the last page lacks. Their room stays empty, so every page,
    /// the last included, starts on a whole column.
    private var missingColumns: Int { paging.pages * paging.perPage - items.count }

    var body: some View {
        if paging.isPaged {
            VStack(spacing: NotchLayout.railPagerSpacing) {
                ScrollView(.horizontal) {
                    LazyHStack(alignment: .top, spacing: spacing) {
                        ForEach(items) { item in content(item).frame(width: paging.cellWidth) }
                        if missingColumns > 0 {
                            Color.clear
                                .frame(width: CGFloat(missingColumns) * (paging.cellWidth + spacing) - spacing, height: 1)
                                .accessibilityHidden(true)
                        }
                    }
                    .scrollTargetLayout()
                    .contentShape(Rectangle())
                }
                .scrollIndicators(.never)
                .scrollTargetBehavior(.viewAligned)
                .scrollPosition(id: $leading, anchor: .leading)
                .frame(width: width)
                pager
            }
            .frame(width: width)
        } else {
            HStack(alignment: .top, spacing: spacing) {
                ForEach(items) { item in content(item).frame(width: paging.cellWidth) }
            }
            .frame(width: width, alignment: .leading)
        }
    }

    private var strings: WallpaperFeatureStrings { FeatureStrings.wallpaper(l10n.language) }

    private var pager: some View {
        HStack(spacing: 6) {
            arrow("chevron.left", label: strings.previousPage, to: page - 1)
            HStack(spacing: 5) {
                ForEach(0..<paging.pages, id: \.self) { index in
                    Button { turn(to: index) } label: {
                        Capsule()
                            .fill(index == page ? NotchStyle.primary : NotchStyle.tertiary)
                            .frame(width: index == page ? 14 : 6, height: 6)
                            .frame(height: NotchLayout.railPagerHeight)
                            .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel("\(index + 1) / \(paging.pages)")
                    .accessibilityAddTraits(index == page ? .isSelected : [])
                }
            }
            .animation(reduceMotion ? nil : NotchStyle.Motion.state, value: page)
            arrow("chevron.right", label: strings.nextPage, to: page + 1)
        }
        .frame(height: NotchLayout.railPagerHeight)
    }

    private func arrow(_ symbol: String, label: String, to target: Int) -> some View {
        let available = (0..<paging.pages).contains(target)
        return Button { turn(to: target) } label: {
            Image(systemName: symbol)
                .font(.system(size: 9, weight: .bold))
                .foregroundStyle(available ? NotchStyle.primary : NotchStyle.tertiary)
                .frame(width: 24, height: NotchLayout.railPagerHeight)
                .contentShape(Rectangle())
        }
        .buttonStyle(NotchButtonStyle(cornerRadius: 5))
        .disabled(!available)
        .opacity(available ? 1 : 0.5)
        .help(label)
        .accessibilityLabel(label)
    }

    private func turn(to target: Int) {
        guard (0..<paging.pages).contains(target), !items.isEmpty else { return }
        let start = NotchLayout.railPageStart(target, perPage: paging.perPage, pages: paging.pages, count: items.count)
        withAnimation(reduceMotion ? nil : NotchStyle.Motion.scroll) { leading = items[start].id }
    }
}
