import SwiftUI
import TokenStatsCore

struct MenuBarPopoverView: View {
    @Bindable var store: AppStore
    @Environment(\.locale) private var locale
    @Environment(\.openWindow) private var open
    @Environment(\.openSettings) private var settings
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack {
                Text(verbatim: "TokenStats").font(.system(size: 15, weight: .semibold)).accessibilityAddTraits(
                    .isHeader)
                Spacer()
                Segments(
                    options: [(TimeRange.today, "Today"), (.last7d, "7D"), (.last30d, "30D")],
                    selection: $store.popRange, title: "Time range", mini: true)
            }
            if let s = store.popSnapshot {
                hero(s)
            } else if store.syncWarning == nil {
                ProgressView(locale.text("Reading local usage…")).padding(.vertical)
            }
            if let warning = store.syncWarning {
                Label(locale.text(warning), systemImage: "exclamationmark.triangle")
                    .foregroundStyle(TDColor.warning).padding(.top, 10)
            } else if let toast = store.toast {
                Text(locale.text(toast)).foregroundStyle(TDColor.secondary).padding(.top, 10)
            }
            if let s = store.popSnapshot {
                Hairline().padding(.top, 16).padding(.bottom, 14)
                MenuWeekChart(week: s.popover, costs: store.costs(s)) { day in
                    let cal = DashboardProjector.calendar()
                    let range: TimeRange =
                        if cal.isDateInToday(day) {
                            .today
                        } else {
                            .custom(start: day, end: cal.date(byAdding: .day, value: 1, to: day) ?? day)
                        }
                    store.openFromPopover(range: range, page: .overview)
                    dashboard()
                }
                Hairline().padding(.top, 16).padding(.bottom, 14)
                models(s)
            }
            Hairline().padding(.top, 10).padding(.bottom, 8)
            footer
        }.padding(.top, 16).padding(.horizontal, 18).padding(.bottom, 9).frame(width: 328)
            .font(.system(size: 12)).monospacedDigit().foregroundStyle(TDColor.ink).tint(TDColor.accent)
            .tdGlassSurface(RoundedRectangle(cornerRadius: 14)).scrollIndicators(.never)
    }

    private func hero(_ s: DashboardSnapshot) -> some View {
        let costs = store.costs(s)
        let tokens = TDFormat.tokens(s.totals.totalTokens)
        let resolvedCost = s.resolvedTotalCost ?? (s.totals.totalTokens == 0 ? 0 : nil)
        let value = costs ? locale.money(resolvedCost) : tokens
        let prefix = costs ? locale.format("%@ Tokens", tokens) + " · " : ""
        return VStack(alignment: .leading, spacing: 3) {
            Text(value).readout(34)
                .accessibilityLabel(locale.text(costs ? "Cost" : "Tokens") + " " + value)
            HStack(spacing: 6) {
                Text(prefix + locale.format("Cache %@", TDFormat.percent(s.totals.cacheHitPercent)))
                    .foregroundStyle(TDColor.secondary)
                if let agent = store.filter.agent {
                    Button {
                        store.filter.agent = nil
                    } label: {
                        HStack(spacing: 4) {
                            Text(DashboardProjector.agentName(agent))
                            ToolIcon.close.frame(width: 9, height: 9).accessibilityHidden(true)
                        }
                        .font(.caption)
                        .foregroundStyle(TDColor.ink)
                        .padding(.horizontal, 7).padding(.vertical, 2)
                        .background(TDColor.track, in: .capsule)
                    }
                    .buttonStyle(.plain)
                    .interactivePointer()
                    .accessibilityLabel(locale.text("Clear agent filter"))
                    .help(locale.text("Clear agent filter"))
                }
            }.lineLimit(1).minimumScaleFactor(0.8)
            if store.popRange == .today, costs, let budget = s.dailyBudget, budget > 0, let spent = s.unfilteredDayResolvedCost {
                let ratio = spent / budget
                let over = spent > budget
                VStack(alignment: .leading, spacing: 4) {
                    GaugeLine(fraction: ratio, color: over ? TDColor.warning : TDColor.accent, height: 3)
                    let percentText = "\(Int((ratio * 100).rounded()))%"
                    let detail = over
                        ? locale.format("Over daily budget · %@", percentText)
                        : locale.format(
                            "Daily budget · %@",
                            "\(percentText) (\(locale.money(spent)) / \(TDFormat.compactCurrency(budget, locale: locale)))")
                    Text(detail)
                        .font(.system(size: 11))
                        .foregroundStyle(over ? TDColor.warning : TDColor.secondary)
                        .lineLimit(1)
                        .minimumScaleFactor(0.85)
                }.padding(.top, 8)
            }
        }.padding(.top, 18)
    }

    @ViewBuilder private func models(_ s: DashboardSnapshot) -> some View {
        Text(locale.text("Popular models")).fontWeight(.semibold).foregroundStyle(TDColor.secondary)
            .accessibilityAddTraits(.isHeader).padding(.bottom, 6)
        let byCost = store.ranksByCost(s)
        let ranked = Array(s.modelDistribution(byCost: byCost).ranked.prefix(3))
        if ranked.isEmpty { EmptyState() }
        ForEach(ranked, id: \.name) { model in
            Button {
                store.openFromPopover(range: store.popRange, page: .models, model: model)
                dashboard()
            } label: {
                HStack(spacing: 6) {
                    Text(L10n.modelDisplayName(model.name, locale: locale)).lineLimit(1).minimumScaleFactor(0.8)
                    Spacer(minLength: 0)
                    ModelMetrics(model: model, costs: store.costs(s), byCost: byCost, compact: true)
                        .fixedSize().layoutPriority(1)
                }.frame(height: 30).rowHover()
            }.buttonStyle(.plain).help(model.name)
        }
    }

    private var footer: some View {
        HStack(spacing: 3) {
            Button {
                store.openFromPopover(range: store.popRange)
                dashboard()
            } label: {
                HStack(spacing: 6) {
                    ToolIcon.open.frame(width: 15, height: 15).accessibilityHidden(true)
                    Text(locale.text("Open window"))
                }
            }
            .keyboardShortcut("d").help(locale.text("Open window") + "  ⌘D")
            Spacer(minLength: 0)
            Button {
                store.refresh(manual: true)
            } label: {
                ToolIcon.refresh.frame(width: 15, height: 15).frame(width: 32, height: 32).rowHover()
            }.keyboardShortcut("r").accessibilityLabel(locale.text("Refresh usage"))
                .disabled(store.refreshing).help(locale.text("Refresh usage") + "  ⌘R")
            Button(locale.text("Settings")) {
                dismiss()
                NSApp.activate()
                settings()
            }.padding(.horizontal, 6)
            Button(locale.text("Quit")) { NSApp.terminate(nil) }.padding(.horizontal, 6)
        }.buttonStyle(.plain).lineLimit(1)
    }

    private func dashboard() {
        dismiss()
        AppDelegate.dashboard(open)
    }
}

private struct MenuWeekChart: View {
    let week: PopoverSummary
    let costs: Bool
    let onSelectDay: (Date) -> Void
    @Environment(\.locale) private var locale
    @State private var hover: Date?

    private func metrics(_ usage: UsageAmount, cost: Double?) -> String {
        let tokens = TDFormat.tokens(usage.totalTokens)
        return costs ? tokens + " · " + locale.money(cost) : tokens
    }

    var body: some View {
        let maximum = max(1, week.dailyBars.map(\.usage.totalTokens).max() ?? 0)
        let focus = week.dailyBars.first { $0.date == hover }
        let selected = focus?.date ?? week.dailyBars.last?.date
        VStack(spacing: 6) {
            HStack {
                if let focus {
                    Text(TDFormat.shortDate(focus.date, locale: locale))
                        .fontWeight(.semibold)
                        .foregroundStyle(TDColor.ink)
                    Spacer()
                    Text(metrics(focus.usage, cost: focus.resolvedChartCost))
                        .fontWeight(.semibold)
                        .fixedSize()
                } else {
                    Text(locale.text("7-day trend")).foregroundStyle(TDColor.secondary)
                    Spacer()
                    Text(metrics(week.last7d, cost: week.resolvedWeekCost)).fontWeight(.semibold).fixedSize()
                }
            }
            ZStack {
                HStack(alignment: .bottom, spacing: 0) {
                    ForEach(week.dailyBars, id: \.date) { day in
                        let highlight = costs ? TDColor.slate : TDColor.accent
                        Button {
                            onSelectDay(day.date)
                        } label: {
                            UnevenRoundedRectangle(topLeadingRadius: 3, topTrailingRadius: 3)
                                .fill(selected == day.date ? highlight : TDColor.bar)
                                .frame(width: 21, height: 51 * CGFloat(day.usage.totalTokens) / CGFloat(maximum))
                                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .bottom)
                                .contentShape(.rect)
                        }
                        .buttonStyle(.plain)
                        .interactivePointer()
                        .accessibilityLabel(TDFormat.fullDate(day.date, locale: locale))
                        .accessibilityValue(metrics(day.usage, cost: day.resolvedChartCost))
                        .onHover { inside in
                            if inside { hover = day.date } else if hover == day.date { hover = nil }
                        }
                    }
                }
                if costs {
                    costLine(selected: selected).allowsHitTesting(false).accessibilityHidden(true)
                }
            }.frame(height: 56)
        }.onDisappear { hover = nil }.onExitCommand(perform: hover != nil ? { hover = nil } : nil)
    }

    @ViewBuilder private func costLine(selected: Date?) -> some View {
        let days = week.dailyBars
        if !days.isEmpty {
            let segments = UsageBucket.chartCostSegments(days)
            let maximum = segments.joined().map(\.cost).max() ?? 0
            Canvas { context, size in
                for segment in segments {
                    let points = segment.map { point in
                        let ratio = maximum > 0 ? point.cost / maximum : 0
                        return CGPoint(x: (CGFloat(point.index) + 0.5) * size.width / CGFloat(days.count),
                                       y: 4 + (size.height - 8) * (1 - ratio))
                    }
                    let line = Path { $0.addLines(points) }
                    context.stroke(line, with: .color(TDColor.accent),
                                   style: StrokeStyle(lineWidth: 1.75, lineCap: .round, lineJoin: .round))
                    for (point, center) in zip(segment, points) {
                        let diameter: CGFloat = days[point.index].date == selected ? 7 : 5
                        let dot = Path(ellipseIn: CGRect(x: center.x - diameter / 2, y: center.y - diameter / 2,
                                                         width: diameter, height: diameter))
                        context.fill(dot, with: .color(TDColor.accent))
                        context.stroke(dot, with: .color(TDColor.surface), lineWidth: 1)
                    }
                }
            }
        }
    }
}
