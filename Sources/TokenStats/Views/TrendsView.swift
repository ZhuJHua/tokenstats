import SwiftUI
import TokenStatsCore

private struct LedgerEntry: Sendable, Identifiable {
    struct ID: Hashable {
        let date: Date
        let agent: String?
    }
    let date: Date
    let agent: String?
    let usage: UsageAmount
    var id: ID { ID(date: date, agent: agent) }
    var name: String { agent.map(DashboardProjector.agentName) ?? "" }
    var cost: Double { usage.cost ?? -1 }
}

struct TrendsView: View {
    let s: DashboardSnapshot
    @Bindable var store: AppStore
    @Environment(\.locale) private var locale
    @State private var order = KeyPathComparator(\LedgerEntry.date, order: .reverse)
    @State private var groupByAgent = false
    private var costs: Bool { store.costs(s) }

    var body: some View {
        let single = s.isSingleDay
        let cal = DashboardProjector.calendar()
        let effectiveUnit: Granularity = single ? .daily : store.filter.granularity
        let chartBuckets = single ? s.contextBuckets : s.ledger
        let chartRange = single ? s.contextRange : s.range
        let ledgerBuckets = single
            ? s.contextBuckets.filter { $0.usage.totalTokens > 0 || cal.isDate($0.date, inSameDayAs: s.range.lowerBound) }
            : s.ledger
        let agents = Set(chartBuckets.flatMap { $0.byAgent.keys }).sorted()
        let canGroup = store.filter.agent == nil && agents.count > 1
        let grouped = canGroup && groupByAgent
        let rows = entries(grouped, from: ledgerBuckets)
        let average = effectiveUnit == .daily ? (single ? s.context7dAvgCost : s.trendAverage) : nil

        VStack(spacing: 24) {
            VStack(spacing: 9) {
                HStack(spacing: 10) {
                    if single {
                        Heading("7-day context", range: s.contextRange)
                        DayStepper(date: s.range.lowerBound, isToday: s.isToday, onStep: { store.stepDay(by: $0) }, showDate: false)
                        Button(locale.text("Switch to 7D")) {
                            store.filter.timeRange = .last7d
                        }
                        .buttonStyle(.plain)
                        .font(.system(size: 12, weight: .medium))
                        .foregroundStyle(TDColor.accent)
                        .interactivePointer()
                        .fixedSize()
                    } else {
                        Segments(
                            options: [(Granularity.daily, "Day"), (.weekly, "Week"), (.monthly, "Grain month")],
                            selection: $store.filter.granularity, title: "Group by", compact: false)
                    }
                    Spacer()
                    if grouped {
                        let hasOther = rows.contains { $0.agent == nil && ($0.usage.totalTokens > 0 || $0.cost > 0) }
                        let legend = ChartLegend(
                            labels: agents.map(DashboardProjector.agentName) + (hasOther ? [locale.text("Other")] : []),
                            colors: agents.indices.map(TDColor.agent) + (hasOther ? [TDColor.tertiary] : []))
                        ViewThatFits(in: .horizontal) {
                            legend.fixedSize()
                            ScrollView(.horizontal) { legend }.scrollIndicators(.never)
                                .fixedSize(horizontal: false, vertical: true)
                        }
                        Spacer()
                    } else if costs {
                        ViewThatFits(in: .horizontal) {
                            CompositeLegend(average: average)
                            EmptyView()
                        }
                        if canGroup { Spacer() }
                    }
                    if canGroup {
                        Toggle(locale.text("Group by agent"), isOn: $groupByAgent)
                            .toggleStyle(.switch).controlSize(.small).font(.system(size: 12))
                            .foregroundStyle(TDColor.secondary).fixedSize()
                    }
                }
                let clipRange: Range<Date>? = (!single && effectiveUnit != .daily) ? s.range : nil
                UsageChart(
                    rows: chartBuckets, unit: effectiveUnit, costs: costs, snapshot: s,
                    agents: grouped ? agents : [], byCost: store.ranksByCost(s),
                    rangeOverride: single ? s.contextRange : nil,
                    averageOverride: single ? s.context7dAvgCost : nil,
                    focalDate: single ? s.range.lowerBound : nil,
                    selectedDate: store.inspectedPeriodDate
                ) { bucket in
                    store.inspectPeriod(bucket, unit: effectiveUnit, clipRange: clipRange)
                }
                .frame(height: 180)
            }.panel()
            VStack(spacing: 10) {
                let clipRange: Range<Date>? = (!single && effectiveUnit != .daily) ? s.range : nil
                Heading(single ? "Recent 7-day ledger" : "Usage ledger", range: chartRange, trailing: true)
                Ledger(
                    rows: rows.sorted(using: order), id: \.id, columns: columns(grouped, unit: effectiveUnit),
                    order: $order,
                    inspect: { entry in
                        if grouped && entry.agent == nil { return }
                        store.inspectPeriod(
                            date: entry.date, unit: effectiveUnit, clipRange: clipRange, agent: entry.agent)
                    },
                    isFocal: single ? { cal.isDate($0.date, inSameDayAs: s.range.lowerBound) } : nil
                )
            }.panel()
        }.padding(.bottom, 32)
            .onChange(of: canGroup) { if !canGroup { groupByAgent = false } }
            .onChange(of: grouped) {
                if !grouped && order.keyPath == \LedgerEntry.name {
                    order = KeyPathComparator(\LedgerEntry.date, order: .reverse)
                }
            }
            .onChange(of: costs, initial: true) {
                if !costs && order.keyPath == \LedgerEntry.cost {
                    order = KeyPathComparator(\LedgerEntry.date, order: .reverse)
                }
            }
    }

    private func entries(_ grouped: Bool, from buckets: [UsageBucket]) -> [LedgerEntry] {
        buckets.flatMap { bucket -> [LedgerEntry] in
            if !grouped || bucket.byAgent.isEmpty {
                return [LedgerEntry(date: bucket.date, agent: nil, usage: bucket.usage)]
            }
            var rows = bucket.byAgent.sorted { $0.key < $1.key }.map {
                LedgerEntry(date: bucket.date, agent: $0.key, usage: $0.value)
            }
            if let remainder = bucket.unattributedUsage {
                rows.append(LedgerEntry(date: bucket.date, agent: nil, usage: remainder))
            }
            return rows
        }
    }

    private func columns(_ grouped: Bool, unit: Granularity) -> [LedgerColumn<LedgerEntry>] {
        var columns: [LedgerColumn<LedgerEntry>] = [
            .init("Date", 135, \.date) { unit.date($0.date, locale: $1) }
        ]
        if grouped {
            columns.append(.init("Agent", 122, \.name) { $0.agent == nil ? $1.text("Other") : $0.name })
        }
        columns += [
            .init("Input / Output", 155, \.usage.direct) { row, _ in row.usage.ioLabel },
            .init("Cached", 100, \.usage.cached) { row, _ in TDFormat.tokens(row.usage.cached) },
            .init("Cache hit", 100, \.usage.cacheHitPercent) { row, _ in
                TDFormat.percent(row.usage.cacheHitPercent)
            },
            .init("Tokens", 100, \.usage.totalTokens) { row, _ in TDFormat.tokens(row.usage.totalTokens) },
        ]
        if costs { columns.append(.init("Cost", 110, \.cost) { $1.money($0.usage.cost) }) }
        return columns
    }
}
