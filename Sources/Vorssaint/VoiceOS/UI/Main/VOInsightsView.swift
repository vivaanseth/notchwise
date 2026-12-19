// SPDX-License-Identifier: GPL-3.0-or-later
// Ported from VoiceOS Clone (UI/Main/InsightsView.swift) into Vorssaint + VoiceOS.

import SwiftUI
import Charts

struct VOInsightsView: View {
    @ObservedObject private var history = VOHistoryStore.shared
    @ObservedObject private var providers = VOProviderManager.shared

    var body: some View {
        VOPageScaffold(title: "Insights") {
            HStack(spacing: 14) {
                VOStatTile(symbol: "speedometer", title: "Avg. speed", value: history.averageWPM > 0 ? "\(history.averageWPM) wpm" : "—")
                VOStatTile(symbol: "text.word.spacing", title: "This week", value: wordsThisWeek.formatted())
                VOStatTile(symbol: "flame", title: "Streak", value: "\(history.streakDays) day\(history.streakDays == 1 ? "" : "s")")
                VOStatTile(symbol: "clock", title: "Time saved", value: VODashboardView.duration(history.timeSavedMinutes))
            }

            VOCard {
                HStack {
                    Text("Words per day").font(.headline)
                    Spacer()
                    Text("Last 14 days").font(.caption).foregroundColor(Color.secondary)
                }
                Chart(history.wordsPerDay(last: 14), id: \.day) { d in
                    BarMark(x: .value("Day", d.day, unit: .day), y: .value("Words", d.words))
                        .foregroundStyle(Color.accentColor.gradient)
                        .cornerRadius(5)
                }
                .chartXAxis {
                    AxisMarks(values: .stride(by: .day, count: 2)) { _ in
                        AxisValueLabel(format: .dateTime.month(.abbreviated).day(), centered: true).foregroundStyle(Color.secondary)
                    }
                }
                .chartYAxis {
                    AxisMarks { _ in
                        AxisGridLine().foregroundStyle(Color.primary.opacity(0.08))
                        AxisValueLabel().foregroundStyle(Color.secondary)
                    }
                }
                .frame(height: 200)
            }

            HStack(alignment: .top, spacing: 16) {
                VOCard {
                    Text("When you talk").font(.headline)
                    let hours = history.hourHistogram()
                    Chart(Array(hours.enumerated()), id: \.offset) { h in
                        BarMark(x: .value("Hour", h.offset), y: .value("Sessions", h.element))
                            .foregroundStyle(Color.accentColor.opacity(0.7))
                            .cornerRadius(2)
                    }
                    .chartXAxis {
                        AxisMarks(values: [0, 6, 12, 18, 23]) { v in
                            AxisValueLabel { if let i = v.as(Int.self) { Text(i == 0 ? "12a" : i < 12 ? "\(i)a" : i == 12 ? "12p" : "\(i - 12)p") } }
                                .foregroundStyle(Color.secondary)
                        }
                    }
                    .chartYAxis(.hidden)
                    .frame(height: 120)
                }
                VOCard {
                    Text("Modes").font(.headline)
                    let modes = history.modeUsage().filter { $0.count > 0 }
                    if modes.isEmpty {
                        Text("No sessions yet.").font(.body).foregroundColor(Color.secondary).frame(height: 120)
                    } else {
                        Chart(modes, id: \.mode) { m in
                            SectorMark(angle: .value("Count", m.count), innerRadius: .ratio(0.62), angularInset: 2)
                                .foregroundStyle(by: .value("Mode", m.mode.label))
                                .cornerRadius(4)
                        }
                        .chartForegroundStyleScale(["Dictation Mode": Color.primary.opacity(0.55), "Edit Mode": Color.accentColor.opacity(0.5), "Assistant Mode": Color.accentColor])
                        .chartLegend(position: .trailing)
                        .frame(height: 120)
                    }
                }
            }

            HStack {
                VOSectionLabel(text: "AI usage")
                Spacer()
                Button {
                    providers.refreshUsage()
                } label: {
                    Label(providers.loadingUsage ? "Refreshing…" : "Refresh plan limits", systemImage: "arrow.clockwise")
                }
                .buttonStyle(.bordered)
                .disabled(providers.loadingUsage)
            }
            LazyVGrid(columns: [GridItem(.adaptive(minimum: 220), spacing: 12, alignment: .top)], spacing: 12) {
                ForEach(VOProviderID.allCases) { p in usageCard(p) }
            }
        }
    }

    private var wordsThisWeek: Int { history.wordsPerDay(last: 7).reduce(0) { $0 + $1.words } }

    private func usageCard(_ p: VOProviderID) -> some View {
        let t = providers.totals(for: p)
        return VOCard {
            HStack(spacing: 10) {
                VOProviderLogo(provider: p, size: 26)
                Text(p.displayName).font(.headline)
            }
            VOPlanUsageView(usage: p.isLocal ? VOPlanUsage(note: "Free — runs on this Mac, no limits.") : providers.planUsage[p])
            Divider()
            VStack(alignment: .leading, spacing: 6) {
                usageRow("Requests (30d)", "\(t.requests)")
                usageRow("Avg. response", t.requests > 0 ? String(format: "%.1fs", locale: .current, t.seconds / Double(t.requests)) : "—")
                usageRow("Failed", "\(t.failures)")
                usageRow("Text sent / received", "\(Self.compact(t.inputChars)) / \(Self.compact(t.outputChars)) chars")
            }
        }
    }

    private func usageRow(_ k: String, _ v: String) -> some View {
        HStack {
            Text(k).font(.caption).foregroundColor(Color.secondary)
            Spacer()
            Text(v).font(.caption.weight(.medium))
        }
    }

    static func compact(_ n: Int) -> String {
        n >= 1_000_000 ? String(format: "%.1fM", locale: .current, Double(n) / 1_000_000) : n >= 1000 ? String(format: "%.1fk", locale: .current, Double(n) / 1000) : "\(n)"
    }
}

/// Plan limit meters (session / weekly) reported by CodexBar.
struct VOPlanUsageView: View {
    let usage: VOPlanUsage?

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            if let usage, !usage.meters.isEmpty {
                ForEach(usage.meters) { m in
                    VStack(alignment: .leading, spacing: 5) {
                        HStack {
                            Text(m.label).font(.caption)
                            Spacer()
                            Text("\(Int(m.usedPercent.rounded()))% used").font(.caption.weight(.medium))
                                .foregroundColor(m.usedPercent > 85 ? Color.orange : Color.secondary)
                        }
                        VOUsageBar(fraction: m.usedPercent / 100, color: m.usedPercent > 85 ? Color.orange : Color.green, height: 5)
                        if let r = m.resets { Text("Resets \(r)").font(.caption).foregroundColor(VOStyle.tertiary) }
                    }
                }
            } else {
                Text(usage?.note ?? "Plan limits not loaded yet.")
                    .font(.caption).foregroundColor(Color.secondary)
                    .fixedSize(horizontal: false, vertical: true)
                    .lineLimit(3)
            }
        }
    }
}
