import SwiftUI
import TokenStatsCore

struct OverviewView: View {
    let s: DashboardSnapshot
    let store: AppStore
    @Environment(\.locale) private var locale
    private var costs: Bool { store.costs(s) }
    private var unit: Granularity {
        (DashboardProjector.calendar().dateComponents([.day], from: s.range.lowerBound, to: s.range.upperBound).day
            ?? 0) > 90
            ? .weekly : .daily
    }
    private var resolvedCost: Double? {
        s.resolvedTotalCost ?? (s.totals.totalTokens == 0 ? 0 : nil)
    }

    var body: some View {
        VStack(spacing: 24) {
            metrics
            if s.isSingleDay {
                SingleDayHeroPanel(s: s, store: store, costs: costs)
            } else {
                VStack(spacing: 9) {
                    HStack(spacing: 10) {
                        Heading("Usage over time", range: s.range)
                        Spacer(minLength: 0)
                        if costs { CompositeLegend(average: unit == .daily ? s.trendAverage : nil) }
                    }
                    UsageChart(
                        rows: s.overviewBuckets, unit: unit, costs: costs, snapshot: s,
                        selectedDate: store.inspectedPeriodDate
                    ) { bucket in
                        store.inspectPeriod(bucket, unit: unit, clipRange: unit == .daily ? nil : s.range)
                    }
                    .frame(height: 159)
                }.panel()
            }
            let byCost = store.ranksByCost(s)
            ModelRanking(
                models: Array(s.modelDistribution(byCost: byCost).ranked.prefix(5)),
                byCost: byCost, costs: costs, canRankByCost: store.canRankByCost(s),
                hasUnpricedModels: s.models.contains(where: \.hasUnpricedUsage),
                totalCount: s.models.count, compactEmpty: s.isSingleDay, store: store)
        }
    }

    @ViewBuilder private var metrics: some View {
        if s.isSingleDay {
            singleDayMetrics
        } else {
            multiDayMetrics
        }
    }

    private var singleDayMetrics: some View {
        let tokens = TDFormat.tokens(s.totals.totalTokens)
        let hit = TDFormat.percent(s.totals.cacheHitPercent)
        let sessionValue = s.activeSessionCount > 0 ? s.activeSessionCount.formatted() : (s.totals.totalTokens > 0 ? "—" : "0")
        let sessionNote = singleDaySessionNote
        return MetricStrip {
            if costs {
                Metric(
                    title: "Total cost",
                    value: locale.money(resolvedCost),
                    note: singleDayCostNote)
                Metric(
                    title: "Total tokens",
                    value: tokens,
                    note: s.totals.totalTokens > 0
                        ? locale.format("Cache hit %@", hit) + savings
                        : locale.text("No tokens recorded"))
                singleDayBenchmarkMetric
                Metric(
                    title: "Active sessions",
                    value: sessionValue,
                    note: sessionNote,
                    action: { store.jumpToSessions(range: nil, search: nil) })
            } else {
                Metric(
                    title: "Total tokens",
                    value: tokens,
                    note: singleDayTokenNote)
                Metric(
                    title: "Cache hit",
                    value: s.totals.totalTokens > 0 ? hit : "—",
                    note: s.totals.totalTokens > 0
                        ? locale.format("%@ cached tokens", TDFormat.tokens(s.totals.cached))
                        : locale.text("No tokens recorded"))
                Metric(
                    title: "Active sessions",
                    value: sessionValue,
                    note: sessionNote,
                    action: { store.jumpToSessions(range: nil, search: nil) })
            }
        }
        .background(MetricDividers(count: costs ? 4 : 3).fill(TDColor.grid))
        .panel(0, horizontal: 24)
    }

    @ViewBuilder private var singleDayBenchmarkMetric: some View {
        if let budget = s.dailyBudget, budget > 0 {
            if let spent = s.unfilteredDayResolvedCost {
                let ratio = spent / budget
                let over = spent > budget
                let budgetStr = TDFormat.compactCurrency(budget, locale: locale)
                Metric(
                    title: "Daily budget",
                    value: TDFormat.percent(ratio * 100),
                    note: over
                        ? locale.format("Over %@ budget by %@", budgetStr, locale.money(spent - budget))
                        : locale.format("Budget %@ · %@ left", budgetStr, locale.money(budget - spent)),
                    noteColor: over ? TDColor.warning : TDColor.secondary,
                    gauge: (ratio, over ? TDColor.warning : TDColor.accent))
            } else {
                Metric(
                    title: "Daily budget",
                    value: "—",
                    note: locale.text("Unpriced"),
                    gauge: (0, TDColor.accent))
            }
        } else {
            let note: String = {
                guard s.totals.totalTokens > 0, let spent = resolvedCost, let avg = s.context7dAvgCost, avg > 0 else {
                    return locale.text("No prior day")
                }
                return locale.format("vs. 7D avg %@", locale.signedPercent(100 * (spent - avg) / avg))
            }()
            Metric(
                title: "7-day average",
                value: locale.money(s.context7dAvgCost),
                note: note)
        }
    }

    private var singleDayCostNote: String {
        if s.totals.totalTokens > 0 {
            if let current = resolvedCost, let prior = s.priorDayResolvedCost, prior > 0 {
                let delta = 100 * (current - prior) / prior
                return locale.format(s.isToday ? "vs. yesterday %@" : "vs. prior day %@", locale.signedPercent(delta))
            }
            return locale.text("No prior day")
        }
        if let prior = s.priorDayUsage, prior.totalTokens > 0 {
            if let priorCost = s.priorDayResolvedCost {
                return locale.format(s.isToday ? "Yesterday %@" : "Prior day %@", locale.money(priorCost))
            }
            return locale.format(s.isToday ? "Yesterday %@" : "Prior day %@", TDFormat.tokens(prior.totalTokens))
        }
        return locale.text(s.isToday ? "No usage yet today" : "No prior day")
    }

    private var singleDayTokenNote: String {
        if s.totals.totalTokens > 0 {
            if let delta = s.tokenDeltaPercent {
                return locale.format(s.isToday ? "vs. yesterday %@" : "vs. prior day %@", locale.signedPercent(delta))
            }
            return locale.text("No prior day")
        }
        if let prior = s.priorDayUsage, prior.totalTokens > 0 {
            return locale.format(s.isToday ? "Yesterday %@" : "Prior day %@", TDFormat.tokens(prior.totalTokens))
        }
        return locale.text(s.isToday ? "No usage yet today" : "No prior day")
    }

    private var singleDaySessionNote: String {
        guard s.activeSessionCount > 0 else { return locale.text("No sessions yet") }
        var parts: [String] = []
        if s.activeAgentCount > 0 {
            let singleName = s.agentBreakdown.first?.displayName ?? store.filter.agent.map(DashboardProjector.agentName)
            parts.append(L10n.agentSummary(count: s.activeAgentCount, singleName: singleName, locale: locale))
        }
        if let latest = s.latestActivity {
            parts.append(locale.format("Last %@", TDFormat.shortTime(latest, locale: locale)))
        }
        return parts.isEmpty ? locale.sessionCount(s.activeSessionCount) : parts.joined(separator: " · ")
    }

    private var multiDayMetrics: some View {
        let tokens = TDFormat.tokens(s.totals.totalTokens)
        let hit = TDFormat.percent(s.totals.cacheHitPercent)
        let average = s.trendAverage ?? (s.activeDays > 0 ? s.totals.cost.map { $0 / Double(s.activeDays) } : nil)
        let days = locale.activeDays(s.activeDays) + " · "
        return MetricStrip {
            if costs {
                Metric(
                    title: "Total cost", value: locale.money(resolvedCost),
                    note: comparison(s.costDeltaPercent))
                Metric(
                    title: "Total tokens", value: tokens,
                    note: locale.format("Cache hit %@", hit) + savings)
                Metric(
                    title: "Daily average", value: locale.money(average),
                    note: days + locale.format("Peak %@", locale.money(s.peakDayCost)))
            } else {
                Metric(title: "Total tokens", value: tokens, note: comparison(s.tokenDeltaPercent))
                Metric(
                    title: "Cache hit", value: hit,
                    note: locale.format("%@ cached tokens", TDFormat.tokens(s.totals.cached)))
            }
            Metric(
                title: "Tokens per day",
                value: s.dailyAvgTokens.map { TDFormat.tokens(Int($0.rounded())) } ?? "—",
                note: days + locale.format("Peak %@", s.peakDayTokens.map(TDFormat.tokens) ?? "—"))
        }
        .background(MetricDividers(count: costs ? 4 : 3).fill(TDColor.grid))
        .panel(0, horizontal: 24)
    }

    private var savings: String {
        s.estimatedCacheSavings.map { " · " + locale.format("Saved ~%@", locale.money($0)) } ?? ""
    }
    private func comparison(_ delta: Double?) -> String {
        guard let delta else { return locale.text("No full prior period") }
        return locale.format("vs. previous %@", locale.signedPercent(delta))
    }
}

private struct SingleDayHeroPanel: View {
    let s: DashboardSnapshot
    let store: AppStore
    let costs: Bool
    @Environment(\.locale) private var locale

    var body: some View {
        SingleDaySplitLayout {
            leftPane
            rightPane
            TDColor.grid.accessibilityHidden(true)
        }
        .panel()
    }

    private var leftPane: some View {
        VStack(alignment: .leading, spacing: 9) {
            HStack(spacing: 8) {
                Heading("7-day context")
                DayStepper(date: s.range.lowerBound, isToday: s.isToday) { store.stepDay(by: $0) }
                Spacer(minLength: 0)
                if costs {
                    ViewThatFits(in: .horizontal) {
                        CompositeLegend(average: s.context7dAvgCost)
                        EmptyView()
                    }
                }
            }
            UsageChart(
                rows: s.contextBuckets, unit: .daily, costs: costs, snapshot: s,
                rangeOverride: s.contextRange, averageOverride: s.context7dAvgCost,
                focalDate: s.range.lowerBound, selectedDate: store.inspectedPeriodDate
            ) { bucket in
                store.inspectPeriod(bucket, unit: .daily)
            }
            .frame(height: 170)
        }
    }

    private var rightPane: some View {
        VStack(alignment: .leading, spacing: 12) {
            Heading(s.isToday ? "Today's mix" : "Day breakdown")
            if s.totals.totalTokens > 0 {
                CompactTokenMix(usage: s.totals)
                Hairline()
                secondaryBreakdown
            } else {
                quietMorningEmpty
            }
        }
    }

    private func sortedAgents(byCost: Bool) -> [AgentUsageSummary] {
        guard byCost else { return Array(s.agentBreakdown.prefix(4)) }
        let ranked = s.agentBreakdown.sorted { lhs, rhs in
            let lc = lhs.resolvedCost ?? -1
            let rc = rhs.resolvedCost ?? -1
            return lc == rc ? lhs.usage.totalTokens > rhs.usage.totalTokens : lc > rc
        }
        return Array(ranked.prefix(4))
    }

    private func sortedProjects(byCost: Bool) -> [UsageRecord] {
        let ranked = s.overviewProjects.sorted { lhs, rhs in
            if byCost {
                return (lhs.usage.cost ?? -1) > (rhs.usage.cost ?? -1)
            }
            return lhs.usage.totalTokens > rhs.usage.totalTokens
        }
        return Array(ranked.prefix(3))
    }

    @ViewBuilder private var secondaryBreakdown: some View {
        let byCost = store.ranksByCost(s)
        if store.filter.agent == nil && s.agentBreakdown.count > 1 {
            let rankByCost = byCost && s.agentBreakdown.contains { ($0.costShare ?? 0) > 0 }
            let rows = sortedAgents(byCost: rankByCost)
            VStack(alignment: .leading, spacing: 6) {
                Text(locale.text("By agent"))
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundStyle(TDColor.secondary)
                ForEach(Array(rows.enumerated()), id: \.element.id) { index, agent in
                    let share = rankByCost ? (agent.costShare ?? 0) : agent.tokenShare
                    Button {
                        store.filter.agent = agent.id
                    } label: {
                        HStack(spacing: 8) {
                            Circle().fill(TDColor.agent(index)).frame(width: 7, height: 7)
                            Text(agent.displayName)
                                .font(.system(size: 12, weight: .medium))
                                .foregroundStyle(TDColor.ink)
                                .lineLimit(1)
                                .minimumScaleFactor(0.8)
                                .frame(minWidth: 74, alignment: .leading)
                            GaugeLine(fraction: share, color: TDColor.agent(index), height: 4)
                            HStack(spacing: 4) {
                                Text(TDFormat.tokens(agent.usage.totalTokens))
                                    .fontWeight(rankByCost ? .regular : .semibold)
                                    .foregroundStyle(rankByCost ? TDColor.secondary : TDColor.ink)
                                if costs {
                                    Text(locale.money(agent.resolvedCost))
                                        .fontWeight(rankByCost && agent.resolvedCost != nil ? .semibold : .regular)
                                        .foregroundStyle(rankByCost && agent.resolvedCost != nil ? TDColor.ink : TDColor.secondary)
                                }
                                Text(TDFormat.percent(share * 100))
                                    .foregroundStyle(TDColor.tertiary)
                                    .frame(width: 36, alignment: .trailing)
                            }
                            .font(.system(size: 11.5))
                            .fixedSize()
                        }
                        .padding(.vertical, 3)
                        .padding(.horizontal, 4)
                        .rowHover()
                    }
                    .buttonStyle(.plain)
                    .interactivePointer()
                    .help(locale.format("Filter by %@", agent.displayName))
                }
            }
        } else if !s.overviewProjects.isEmpty {
            let rows = sortedProjects(byCost: byCost)
            let maxVal: Double = {
                guard let top = rows.first else { return 1 }
                return max(1e-9, byCost ? (top.usage.cost ?? 0) : Double(top.usage.totalTokens))
            }()
            VStack(alignment: .leading, spacing: 6) {
                HStack {
                    Text(locale.text("Active projects"))
                        .font(.system(size: 12, weight: .semibold))
                        .foregroundStyle(TDColor.secondary)
                    Spacer()
                    if store.filter.agent != nil { clearAgentButton }
                }
                ForEach(Array(rows.enumerated()), id: \.element.id) { index, project in
                    let fraction = (byCost ? (project.usage.cost ?? 0) : Double(project.usage.totalTokens)) / maxVal
                    Button {
                        store.inspection = .record(
                            RecordRow(
                                record: project,
                                id: RecordRow.ID(agent: project.agent, session: project.id, occurrence: 0)))
                    } label: {
                        HStack(spacing: 8) {
                            Text(project.name)
                                .font(.system(size: 12, weight: .medium))
                                .foregroundStyle(TDColor.ink)
                                .lineLimit(1)
                                .minimumScaleFactor(0.8)
                                .frame(minWidth: 74, alignment: .leading)
                            GaugeLine(fraction: fraction, color: index == 0 ? TDColor.accent : TDColor.slate, height: 4)
                            HStack(spacing: 4) {
                                Text(TDFormat.tokens(project.usage.totalTokens))
                                    .fontWeight(byCost ? .regular : .semibold)
                                    .foregroundStyle(byCost ? TDColor.secondary : TDColor.ink)
                                if costs {
                                    Text(locale.money(project.usage.cost))
                                        .fontWeight(byCost ? .semibold : .regular)
                                        .foregroundStyle(byCost ? TDColor.ink : TDColor.secondary)
                                }
                            }
                            .font(.system(size: 11.5))
                            .fixedSize()
                        }
                        .padding(.vertical, 3)
                        .padding(.horizontal, 4)
                        .rowHover()
                    }
                    .buttonStyle(.plain)
                    .interactivePointer()
                    .help(project.path ?? project.name)
                }
            }
        } else {
            VStack(alignment: .leading, spacing: 7) {
                HStack {
                    Text(locale.text("Direct tokens")).foregroundStyle(TDColor.secondary)
                    Spacer()
                    Text(TDFormat.tokens(s.totals.direct)).fontWeight(.semibold).foregroundStyle(TDColor.ink)
                }
                HStack {
                    Text(locale.text("Cached")).foregroundStyle(TDColor.secondary)
                    Spacer()
                    Text(TDFormat.tokens(s.totals.cached)).fontWeight(.semibold).foregroundStyle(TDColor.ink)
                }
                if costs, let saved = s.estimatedCacheSavings, saved > 0 {
                    HStack {
                        Text(locale.text("Cache Efficiency")).foregroundStyle(TDColor.secondary)
                        Spacer()
                        Text(locale.format("Saved ~%@", locale.money(saved))).foregroundStyle(TDColor.ink)
                    }
                }
                if store.filter.agent != nil {
                    HStack {
                        Spacer()
                        clearAgentButton
                    }.padding(.top, 2)
                }
            }.font(.system(size: 12))
        }
    }

    private var clearAgentButton: some View {
        Button(locale.text("Clear agent filter")) {
            store.filter.agent = nil
        }
        .buttonStyle(.plain)
        .font(.system(size: 11.5, weight: .medium))
        .foregroundStyle(TDColor.accent)
        .interactivePointer()
    }

    private var quietMorningEmpty: some View {
        VStack(alignment: .center, spacing: 8) {
            Text(locale.text(s.isToday ? "No usage recorded today yet." : "No usage recorded on this day."))
                .font(.system(size: 13, weight: .medium))
                .foregroundStyle(TDColor.ink)
                .multilineTextAlignment(.center)
            if let prior = s.priorDayUsage, prior.totalTokens > 0 {
                let summary: String = {
                    let tok = locale.format("%@ tokens", TDFormat.tokens(prior.totalTokens))
                    if costs, let priorCost = s.priorDayResolvedCost {
                        return locale.format(s.isToday ? "Yesterday %@" : "Prior day %@", locale.money(priorCost) + " · " + tok)
                    }
                    return locale.format(s.isToday ? "Yesterday %@" : "Prior day %@", tok)
                }()
                Text(summary)
                    .font(.system(size: 12))
                    .foregroundStyle(TDColor.secondary)
                    .multilineTextAlignment(.center)
                Button(locale.text(s.isToday ? "View yesterday" : "Previous day")) {
                    store.stepDay(by: -1)
                }
                .buttonStyle(.plain)
                .font(.system(size: 12, weight: .medium))
                .foregroundStyle(TDColor.accent)
                .padding(.top, 2)
                .interactivePointer()
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .center)
        .padding(.vertical, 24)
    }
}

private struct CompactTokenMix: View {
    let usage: UsageAmount
    @Environment(\.locale) private var locale

    var body: some View {
        let known = [usage.input, usage.output, usage.cacheRead, usage.cacheWrite]
        let subtotal = known.reduce(0, +)
        let total = Double(max(1, usage.totalTokens, subtotal))
        let amounts = usage.totalTokens > subtotal ? known + [usage.totalTokens - subtotal] : known
        let labels = ["Input", "Output", "Cache read", "Cache write", "Other"]
        let colors = [TDColor.accent, TDColor.slate, TDColor.bar, TDColor.cache, TDColor.tertiary]

        VStack(alignment: .leading, spacing: 10) {
            GeometryReader { proxy in
                HStack(spacing: 0) {
                    ForEach(amounts.indices, id: \.self) { i in
                        colors[i].frame(width: proxy.size.width * Double(amounts[i]) / total)
                    }
                }.background(TDColor.track).clipShape(.capsule)
            }.frame(height: 9).background(TDColor.track, in: .capsule).accessibilityHidden(true)

            LazyVGrid(columns: [GridItem(.flexible(), spacing: 10), GridItem(.flexible(), spacing: 10)], spacing: 8) {
                ForEach(amounts.indices, id: \.self) { i in
                    VStack(alignment: .leading, spacing: 2) {
                        HStack(spacing: 5) {
                            Circle().fill(colors[i]).frame(width: 7, height: 7)
                            Text(locale.text(labels[i]))
                                .font(.system(size: 11))
                                .foregroundStyle(TDColor.secondary)
                                .lineLimit(1)
                                .minimumScaleFactor(0.85)
                        }
                        HStack(spacing: 4) {
                            Text(TDFormat.tokens(amounts[i]))
                                .font(.system(size: 11.5, weight: .semibold))
                                .foregroundStyle(TDColor.ink)
                            Text(verbatim: "·")
                                .font(.system(size: 11))
                                .foregroundStyle(TDColor.tertiary)
                            Text(TDFormat.percent(Double(amounts[i]) * 100 / total))
                                .font(.system(size: 11))
                                .foregroundStyle(TDColor.tertiary)
                        }
                        .padding(.leading, 12)
                        .lineLimit(1)
                        .minimumScaleFactor(0.85)
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .accessibilityElement(children: .combine)
                }
            }
        }
    }
}

private struct SingleDaySplitLayout: Layout {
    static let breakWidth: CGFloat = 620
    static let horizontalGutter: CGFloat = 24
    static let verticalGutter: CGFloat = 20

    static func splitX(for width: CGFloat) -> CGFloat {
        (width * 0.56).rounded()
    }

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        let width = proposal.width.flatMap { $0.isFinite ? $0 : nil } ?? 680
        guard subviews.count >= 2 else { return .zero }
        if width >= Self.breakWidth {
            let split = Self.splitX(for: width)
            let halfGutter = Self.horizontalGutter / 2
            let leftW = max(0, split - halfGutter)
            let rightW = max(0, width - split - halfGutter)
            let leftH = subviews[0].sizeThatFits(.init(width: leftW, height: nil)).height
            let rightH = subviews[1].sizeThatFits(.init(width: rightW, height: nil)).height
            return CGSize(width: width, height: max(leftH, rightH))
        }
        let topH = subviews[0].sizeThatFits(.init(width: width, height: nil)).height
        let bottomH = subviews[1].sizeThatFits(.init(width: width, height: nil)).height
        return CGSize(width: width, height: topH + Self.verticalGutter + bottomH)
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        guard subviews.count >= 2 else { return }
        if bounds.width >= Self.breakWidth {
            let split = Self.splitX(for: bounds.width)
            let halfGutter = Self.horizontalGutter / 2
            let leftW = max(0, split - halfGutter)
            let rightW = max(0, bounds.width - split - halfGutter)
            subviews[0].place(
                at: CGPoint(x: bounds.minX, y: bounds.minY),
                proposal: .init(width: leftW, height: bounds.height))
            subviews[1].place(
                at: CGPoint(x: bounds.minX + split + halfGutter, y: bounds.minY),
                proposal: .init(width: rightW, height: bounds.height))
            if subviews.count > 2 {
                subviews[2].place(
                    at: CGPoint(x: bounds.minX + split, y: bounds.minY),
                    proposal: .init(width: 1, height: bounds.height))
            }
        } else {
            let topH = subviews[0].sizeThatFits(.init(width: bounds.width, height: nil)).height
            subviews[0].place(
                at: CGPoint(x: bounds.minX, y: bounds.minY),
                proposal: .init(width: bounds.width, height: topH))
            if subviews.count > 2 {
                subviews[2].place(
                    at: CGPoint(x: bounds.minX, y: bounds.minY + topH + (Self.verticalGutter / 2).rounded()),
                    proposal: .init(width: bounds.width, height: 1))
            }
            subviews[1].place(
                at: CGPoint(x: bounds.minX, y: bounds.minY + topH + Self.verticalGutter),
                proposal: .init(width: bounds.width, height: nil))
        }
    }
}

private struct Metric: View {
    let title: String
    let value: String
    let note: String
    var noteColor: Color = TDColor.secondary
    var gauge: (fraction: Double, color: Color)? = nil
    var action: (() -> Void)? = nil
    @Environment(\.locale) private var locale

    var body: some View {
        let bodyContent = VStack(alignment: .leading, spacing: 3) {
            Text(locale.text(title)).font(.system(size: 13, weight: .medium)).foregroundStyle(TDColor.secondary)
                .lineLimit(1).minimumScaleFactor(0.72)
            Text(value).readout(minimumScale: 0.72)
            if let gauge {
                GaugeLine(fraction: gauge.fraction, color: gauge.color, height: 3)
                    .padding(.vertical, 2)
            }
            Text(note).font(.system(size: 11.5)).foregroundStyle(noteColor)
                .minimumScaleFactor(0.72).lineLimit(2).fixedSize(horizontal: false, vertical: true)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .accessibilityElement(children: .combine)

        if let action {
            Button(action: action) {
                bodyContent
                    .padding(.vertical, 12)
                    .padding(.horizontal, 6)
                    .rowHover()
                    .padding(.vertical, 6)
            }
            .buttonStyle(.plain)
            .interactivePointer()
        } else {
            bodyContent.padding(.vertical, 18)
        }
    }
}

private struct MetricStrip: Layout {
    // Use the same rounded boundaries for measurement, placement and 1 pt dividers.
    static func edges(width: CGFloat, count: Int) -> [CGFloat] {
        if count == 4 && width < 680 { return [0, (width / 2).rounded(), width] }
        let unit = width / (CGFloat(count) + 0.2)
        return [0, unit.rounded()] + (2..<count).map { (unit * (CGFloat($0) + 0.2)).rounded() } + [width]
    }

    private func columns(width: CGFloat, count: Int) -> [CGRect] {
        let edges = Self.edges(width: width, count: count)
        let inset = min(14, width / 60)
        return (0..<(edges.count - 1)).map { index in
            let left = edges[index] + (index == 0 ? 0 : inset)
            let right = edges[index + 1] - (index == edges.count - 2 ? 0 : inset)
            return CGRect(x: left, y: 0, width: max(0, right - left), height: 0)
        }
    }

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        let width = proposal.width.flatMap { $0.isFinite ? $0 : nil } ?? 680
        let columns = columns(width: width, count: subviews.count)
        let height = subviews.enumerated().map { index, view in
            view.sizeThatFits(.init(width: columns[index % columns.count].width, height: nil)).height
        }.max() ?? 0
        return CGSize(width: width, height: height * CGFloat(subviews.count / columns.count))
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        let columns = columns(width: bounds.width, count: subviews.count)
        let height = bounds.height / CGFloat(subviews.count / columns.count)
        for (index, view) in subviews.enumerated() {
            let column = columns[index % columns.count]
            let y = bounds.minY + CGFloat(index / columns.count) * height
            view.place(at: CGPoint(x: bounds.minX + column.minX, y: y),
                       proposal: .init(width: column.width, height: nil))
        }
    }
}

private struct MetricDividers: Shape {
    let count: Int

    func path(in rect: CGRect) -> Path {
        let edges = MetricStrip.edges(width: rect.width, count: count)
        var path = Path()
        for edge in edges.dropFirst().dropLast() {
            path.addRect(CGRect(x: rect.minX + edge, y: rect.minY, width: 1, height: rect.height))
        }
        if edges.count - 1 < count {
            path.addRect(CGRect(x: rect.minX, y: rect.midY, width: rect.width, height: 1))
        }
        return path
    }
}
