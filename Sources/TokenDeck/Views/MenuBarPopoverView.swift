import SwiftUI
import TokenDeckCore

struct MenuBarPopoverView: View {
    @Bindable var store: AppStore
    @Environment(\.locale) private var locale
    @Environment(\.openWindow) private var open
    @Environment(\.openSettings) private var settings
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack {
                Text(verbatim: "TokenDeck").font(.system(size: 15, weight: .semibold)).accessibilityAddTraits(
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
                MenuWeekChart(week: s.popover, costs: store.costs(s))
                Hairline().padding(.top, 16).padding(.bottom, 14)
                models(s)
            }
            Hairline().padding(.top, 10).padding(.bottom, 8)
            footer
        }.padding(.top, 16).padding(.horizontal, 18).padding(.bottom, 9).frame(width: 328)
            .font(.system(size: 12)).monospacedDigit().foregroundStyle(TDColor.ink).tint(TDColor.accent)
            .tdGlass(RoundedRectangle(cornerRadius: 14)).scrollIndicators(.never)
    }

    private func hero(_ s: DashboardSnapshot) -> some View {
        let costs = store.costs(s)
        let prefix = costs ? locale.format("%@ Tokens", TDFormat.tokens(s.totals.totalTokens)) + " · " : ""
        return VStack(alignment: .leading, spacing: 3) {
            Text(s.totals.metric(costs: costs, locale: locale)).readout(34)
                .accessibilityLabel(
                    locale.text(costs ? "Cost" : "Tokens") + " " + s.totals.metric(costs: costs, locale: locale))
            HStack {
                Text(prefix + locale.format("Cache %@", TDFormat.percent(s.totals.cacheHitPercent)))
                    .foregroundStyle(TDColor.secondary)
                if let agent = store.filter.agent {
                    Text(DashboardProjector.agentName(agent)).font(.caption)
                        .padding(.horizontal, 6).padding(.vertical, 2).background(TDColor.track, in: .capsule)
                }
            }.lineLimit(1).minimumScaleFactor(0.8)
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
                store.page = .models
                store.filter.timeRange = store.popRange
                store.inspection = .model(model)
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
            Button(action: dashboard) {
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
                Text(locale.text("Last 7 days")).foregroundStyle(TDColor.secondary)
                Spacer()
                Text(metrics(week.last7d, cost: week.resolvedWeekCost)).fontWeight(.semibold).fixedSize()
            }
            GeometryReader { geo in
                HStack(alignment: .bottom, spacing: 0) {
                    ForEach(week.dailyBars, id: \.date) { day in
                        let highlight = costs ? TDColor.slate : TDColor.accent
                        UnevenRoundedRectangle(topLeadingRadius: 3, topTrailingRadius: 3)
                            .fill(selected == day.date ? highlight : TDColor.bar)
                            .frame(width: 21, height: 51 * CGFloat(day.usage.totalTokens) / CGFloat(maximum))
                            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .bottom)
                            .contentShape(.rect)
                            .accessibilityElement(children: .ignore)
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
                if let focus {
                    HoverPill(
                        text: TDFormat.shortDate(focus.date, locale: locale) + " · " + metrics(focus.usage, cost: focus.resolvedChartCost),
                        x: geo.size.width / 2, width: geo.size.width
                    ).allowsHitTesting(false)
                }
            }.frame(height: 56)
        }.onDisappear { hover = nil }.onExitCommand { hover = nil }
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
