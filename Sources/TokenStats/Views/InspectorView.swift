import AppKit
import SwiftUI
import TokenStatsCore

private extension ModelSummary {
    var pricingLabel: String {
        if isFullyUnpriced { return "Unpriced" }
        if isPartiallyPriced { return "Partially priced" }
        return switch provenance {
        case .calculated: "Calculated"
        case .estimated: "Estimated"
        case .unpriced: "Unpriced"
        case .stored: "Stored"
        }
    }
}

struct InspectorView: View {
    let store: AppStore
    @Environment(\.locale) private var locale
    @State private var copiedID: String?
    @State private var copyTask: Task<Void, Never>?

    private var costs: Bool { store.snapshot.map(store.costs) ?? false }
    private var category: String {
        switch store.inspection {
        case .model: "Model details"
        case .record(let row): row.record.path == nil ? "Session details" : "Project details"
        case .period(let p):
            switch p.unit {
            case .daily: "Day details"
            case .weekly: "Week details"
            case .monthly: "Month details"
            }
        case nil: "Inspector"
        }
    }

    var body: some View {
        VStack(spacing: 19) {
            HStack {
                Text(locale.text(category)).font(.system(size: 12, weight: .semibold))
                    .foregroundStyle(TDColor.secondary).accessibilityAddTraits(.isHeader)
                Spacer()
                Button {
                    store.inspection = nil
                } label: {
                    ToolIcon.close.frame(width: 17, height: 17).toolPill(iconOnly: true)
                }.keyboardShortcut(.cancelAction).buttonStyle(.plain)
                    .accessibilityLabel(locale.text("Close inspector"))
            }
            ScrollView {
                VStack(alignment: .leading, spacing: 16) {
                    switch store.inspection {
                    case .model(let model, let context):
                        let rangeSubtitle: String = {
                            if let context {
                                let dateText = TDFormat.dateRange(context.range, locale: locale)
                                if let agent = context.agent {
                                    return DashboardProjector.agentName(agent) + " · " + dateText
                                }
                                return dateText
                            }
                            return store.snapshot.map { TDFormat.dateRange($0.range, locale: locale) } ?? ""
                        }()
                        title(L10n.modelDisplayName(model.name, locale: locale), rangeSubtitle)
                        summary(model.usage, model: model)
                        modelDetails(model, showViewSessions: true, context: context)
                    case .record(let row):
                        recordDetails(row.record)
                    case .period(let period):
                        periodDetails(period)
                    case nil: EmptyView()
                    }
                }.frame(maxWidth: .infinity, alignment: .leading).textSelection(.enabled)
            }.scrollIndicators(.never)
        }.padding(20).labeledContentStyle(SettingLabel()).monospacedDigit().foregroundStyle(TDColor.ink).tint(
            TDColor.accent
        )
        .tdGlassSurface(RoundedRectangle(cornerRadius: 14)).padding(8)
        .onDisappear {
            copyTask?.cancel()
            copyTask = nil
            copiedID = nil
        }
    }

    private func title(_ name: String, _ subtitle: String) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(name).font(.system(size: 19, weight: .semibold)).accessibilityAddTraits(.isHeader)
            if !subtitle.isEmpty {
                Text(subtitle).font(.system(size: 12)).foregroundStyle(TDColor.secondary)
            }
        }.fixedSize(horizontal: false, vertical: true)
    }

    private func field(_ key: String, _ value: String) -> some View {
        LabeledContent(locale.text(key), value: value).frame(minHeight: 39)
            .overlay(alignment: .top) { Hairline() }
    }

    @ViewBuilder private func summary(_ usage: UsageAmount, model: ModelSummary? = nil) -> some View {
        let showCost = costs && model?.isFullyUnpriced != true
        Text(usage.metric(costs: showCost, locale: locale)).readout()
            .accessibilityLabel(
                locale.text(showCost ? "Cost" : "Tokens") + " " + usage.metric(costs: showCost, locale: locale))
        VStack(spacing: 0) {
            if showCost {
                field("Tokens", TDFormat.tokens(usage.totalTokens))
            } else if costs, let model {
                field("Cost", model.costLabel(locale: locale)).foregroundStyle(TDColor.secondary)
            }
            field("Input", TDFormat.tokens(usage.input))
            field("Output", TDFormat.tokens(usage.output))
            field("Cached", TDFormat.tokens(usage.cached))
            field("Cache hit", usage.totalTokens > 0 ? TDFormat.percent(usage.cacheHitPercent) : "—")
        }
    }

    @ViewBuilder private func modelDetails(
        _ model: ModelSummary, showViewSessions: Bool = false, context: ModelInspectionContext? = nil
    ) -> some View {
        if costs {
            VStack(spacing: 0) {
                field("$/1M tok", model.costLabel(locale: locale, perMillion: true))
                    .foregroundStyle(model.isFullyUnpriced ? TDColor.secondary : TDColor.ink)
                field("Pricing provenance", locale.text(model.pricingLabel))
            }
        }
        TokenMix(usage: model.usage)
        if !model.tiers.isEmpty {
            Heading("Tiers")
            ForEach(model.tiers.keys.sorted(), id: \.self) { tier in
                if let usage = model.tiers[tier] {
                    DisclosureGroup(
                        locale.text(tier) + " · " + locale.format("%@ tokens", TDFormat.tokens(usage.totalTokens))
                    ) {
                        TokenMix(usage: usage).padding(.top, 10)
                    }
                }
            }
        }
        if showViewSessions {
            inspectorButton(locale.text("View sessions"), prominent: false) {
                store.jumpToSessions(range: context?.range, agent: context?.agent, search: model.name)
            }
        }
    }

    @ViewBuilder private func recordDetails(_ record: UsageRecord) -> some View {
        let agent = DashboardProjector.agentName(record.agent)
        let isSession = record.path == nil
        let subtitle = agent + " · " + (record.path ?? TDFormat.fullDate(record.lastActive, locale: locale))
        HStack(alignment: .top, spacing: 8) {
            title(record.name, subtitle)
            if isSession {
                Spacer(minLength: 4)
                let copied = copiedID == record.id
                Button {
                    copySessionID(record.id)
                } label: {
                    Group {
                        if copied {
                            ToolIcon.check.frame(width: 14, height: 14).foregroundStyle(TDColor.accent)
                        } else {
                            ToolIcon.copy.frame(width: 14, height: 14).foregroundStyle(TDColor.secondary)
                        }
                    }
                    .frame(width: 26, height: 26)
                    .rowHover()
                }
                .buttonStyle(.plain)
                .interactivePointer()
                .accessibilityLabel(locale.text("Copy session ID"))
                .help(locale.text("Copy session ID"))
            }
        }
        summary(record.usage)
        if isSession {
            Text(locale.text("Session totals reflect full session lifetime."))
                .font(.system(size: 11))
                .foregroundStyle(TDColor.tertiary)
                .fixedSize(horizontal: false, vertical: true)
        }
        VStack(spacing: 0) {
            if let days = record.daysActive {
                field("Active days", days.formatted())
            }
            if let start = record.firstActive { field("Start date", TDFormat.fullDate(start, locale: locale)) }
            field(
                "Last active",
                TDFormat.fullDate(record.lastActive, locale: locale)
                    + (isSession ? " " + TDFormat.shortTime(record.lastActive, locale: locale) : ""))
        }
        TokenMix(usage: record.usage)
        Heading("Models")
        if record.modelMix.isEmpty {
            Text(
                record.models.isEmpty
                    ? locale.text("Unavailable")
                    : record.models.map { L10n.modelDisplayName($0, locale: locale) }.joined(separator: "\n"))
        }
        ForEach(record.modelMix, id: \.name) { model in
            DisclosureGroup {
                field("Cache hit", TDFormat.percent(model.usage.cacheHitPercent))
                if costs { field("Tokens", TDFormat.tokens(model.usage.totalTokens)) }
                modelDetails(model, showViewSessions: false)
            } label: {
                HStack {
                    Text(L10n.modelDisplayName(model.name, locale: locale))
                    Spacer()
                    Text(costs ? model.costLabel(locale: locale) : TDFormat.tokens(model.usage.totalTokens))
                        .foregroundStyle(costs && model.isFullyUnpriced ? TDColor.secondary : TDColor.ink)
                        .fixedSize()
                }
            }
        }
    }

    @ViewBuilder private func periodDetails(_ period: PeriodInspection) -> some View {
        let heading: String = switch period.unit {
        case .daily: TDFormat.fullDate(period.date, locale: locale)
        case .weekly: TDFormat.dateRange(period.range, locale: locale)
        case .monthly: TDFormat.monthYear(period.date, locale: locale)
        }
        let subtitle: String = {
            var parts: [String] = []
            if !period.byAgent.isEmpty {
                parts.append(
                    L10n.agentSummary(
                        count: period.byAgent.count, singleName: period.byAgent.first?.displayName, locale: locale))
            }
            if period.activeSessionCount > 0 {
                parts.append(locale.sessionCount(period.activeSessionCount))
            }
            if let latest = period.latestActivity {
                parts.append(locale.format("Last %@", TDFormat.shortTime(latest, locale: locale)))
            }
            return parts.joined(separator: " · ")
        }()
        title(heading, subtitle)

        let heroText = costs ? locale.money(period.resolvedCost) : TDFormat.tokens(period.usage.totalTokens)
        Text(heroText).readout()
            .accessibilityLabel(locale.text(costs ? "Cost" : "Tokens") + " " + heroText)

        VStack(spacing: 0) {
            if costs {
                field("Tokens", TDFormat.tokens(period.usage.totalTokens))
            }
            field("Input", TDFormat.tokens(period.usage.input))
            field("Output", TDFormat.tokens(period.usage.output))
            field("Cached", TDFormat.tokens(period.usage.cached))
            field("Cache hit", period.usage.totalTokens > 0 ? TDFormat.percent(period.usage.cacheHitPercent) : "—")
            if period.unit == .daily, let delta = period.vs7dAveragePercent {
                field("7-day average", locale.signedPercent(delta))
            }
        }

        if costs, let savings = period.estimatedCacheSavings, savings > 0 {
            Text(locale.format("Estimated savings %@", locale.money(savings)))
                .font(.system(size: 11.5))
                .foregroundStyle(TDColor.secondary)
        }

        if period.usage.totalTokens > 0 {
            TokenMix(usage: period.usage)
        }

        let byCost = store.snapshot.map(store.ranksByCost) ?? false
        if period.byAgent.count > 1 {
            let rankByCost = byCost && period.byAgent.contains { ($0.costShare ?? 0) > 0 }
            Heading("By agent")
            VStack(spacing: 6) {
                ForEach(Array(period.byAgent.enumerated()), id: \.element.id) { index, agent in
                    let share = rankByCost ? (agent.costShare ?? 0) : agent.tokenShare
                    HStack(spacing: 8) {
                        Circle().fill(TDColor.agent(index)).frame(width: 7, height: 7)
                        Text(agent.displayName)
                            .font(.system(size: 12, weight: .medium))
                            .lineLimit(1)
                            .minimumScaleFactor(0.8)
                        Spacer(minLength: 4)
                        Text(TDFormat.tokens(agent.usage.totalTokens))
                            .font(.system(size: 12, weight: rankByCost ? .regular : .semibold))
                            .foregroundStyle(rankByCost ? TDColor.secondary : TDColor.ink)
                        if costs {
                            Text(locale.money(agent.resolvedCost))
                                .font(.system(size: 12, weight: rankByCost && agent.resolvedCost != nil ? .semibold : .regular))
                                .foregroundStyle(rankByCost && agent.resolvedCost != nil ? TDColor.ink : TDColor.secondary)
                        }
                        Text(TDFormat.percent(share * 100))
                            .font(.system(size: 11.5))
                            .foregroundStyle(TDColor.tertiary)
                            .frame(width: 38, alignment: .trailing)
                    }.fixedSize(horizontal: false, vertical: true)
                }
            }
        }

        if !period.models.isEmpty {
            let ranked = byCost ? period.models : period.models.sorted { $0.ranksBefore($1, byCost: false) }
            Heading("Models")
            VStack(spacing: 2) {
                ForEach(Array(ranked.prefix(5)), id: \.name) { model in
                    Button {
                        let context = ModelInspectionContext(
                            range: period.range, unit: period.unit, date: period.date,
                            clipRange: period.clipRange, agent: period.agent)
                        store.inspection = .model(model, context: context)
                    } label: {
                        HStack(spacing: 6) {
                            Text(L10n.modelDisplayName(model.name, locale: locale))
                                .font(.system(size: 12, weight: .medium))
                                .lineLimit(1)
                                .minimumScaleFactor(0.8)
                            Spacer(minLength: 4)
                            ModelMetrics(model: model, costs: costs, byCost: byCost, compact: true).fixedSize()
                            ToolIcon.chevronRight.frame(width: 11, height: 11)
                                .foregroundStyle(TDColor.tertiary)
                                .accessibilityHidden(true)
                        }
                        .padding(.vertical, 5)
                        .padding(.horizontal, 4)
                        .rowHover()
                    }
                    .buttonStyle(.plain)
                    .interactivePointer()
                    .help(model.name)
                }
            }
        }

        let focusTitle: String = switch period.unit {
        case .daily: "Focus this day"
        case .weekly: "Focus this week"
        case .monthly: "Focus this month"
        }
        let clampedFocus = store.clampedFocusRange(period.range)
        let canFocus = clampedFocus != nil && store.snapshot?.range != clampedFocus
        VStack(spacing: 8) {
            if canFocus {
                inspectorButton(locale.text(focusTitle), prominent: true) {
                    store.focusPeriod(period)
                }
            }
            inspectorButton(locale.text("View sessions"), prominent: false, disabled: period.activeSessionCount == 0) {
                store.jumpToSessions(range: period.range, agent: period.agent, search: nil)
            }
        }.padding(.top, 4)
    }

    private func inspectorButton(
        _ title: String, prominent: Bool, disabled: Bool = false, action: @escaping () -> Void
    ) -> some View {
        Button(action: action) {
            Text(title)
                .font(.system(size: 12.5, weight: .medium))
                .foregroundStyle(
                    disabled ? TDColor.tertiary : (prominent ? TDColor.buttonInk : TDColor.accent)
                )
                .frame(maxWidth: .infinity)
                .frame(height: 32)
                .background(
                    disabled ? TDColor.track : (prominent ? TDColor.accent : TDColor.tint),
                    in: .rect(cornerRadius: 8)
                )
                .contentShape(.rect(cornerRadius: 8))
        }
        .buttonStyle(.plain)
        .disabled(disabled)
        .interactivePointer(!disabled)
    }

    private func copySessionID(_ id: String) {
        NSPasteboard.general.clearContents()
        NSPasteboard.general.setString(id, forType: .string)
        copiedID = id
        copyTask?.cancel()
        copyTask = Task {
            try? await Task.sleep(for: .milliseconds(1500))
            if !Task.isCancelled, copiedID == id {
                copiedID = nil
            }
        }
    }
}
