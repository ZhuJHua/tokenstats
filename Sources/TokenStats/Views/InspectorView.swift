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
    private var costs: Bool { store.snapshot.map(store.costs) ?? false }
    private var category: String {
        switch store.inspection {
        case .model: "Model details"
        case .record(let row): row.record.path == nil ? "Session details" : "Project details"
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
                    case .model(let model):
                        title(
                            L10n.modelDisplayName(model.name, locale: locale),
                            store.snapshot.map { TDFormat.dateRange($0.range, locale: locale) } ?? "")
                        summary(model.usage, model: model)
                        modelDetails(model)
                    case .record(let row):
                        recordDetails(row.record)
                    case nil: EmptyView()
                    }
                }.frame(maxWidth: .infinity, alignment: .leading).textSelection(.enabled)
            }.scrollIndicators(.never)
        }.padding(20).labeledContentStyle(SettingLabel()).monospacedDigit().foregroundStyle(TDColor.ink).tint(
            TDColor.accent
        )
        .tdGlassSurface(RoundedRectangle(cornerRadius: 14)).padding(8)
    }

    private func title(_ name: String, _ subtitle: String) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(name).font(.system(size: 19, weight: .semibold)).accessibilityAddTraits(.isHeader)
            Text(subtitle).font(.system(size: 12)).foregroundStyle(TDColor.secondary)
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
            field("Cache hit", TDFormat.percent(usage.cacheHitPercent))
        }
    }

    @ViewBuilder private func modelDetails(_ model: ModelSummary) -> some View {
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
    }

    @ViewBuilder private func recordDetails(_ record: UsageRecord) -> some View {
        let agent = DashboardProjector.agentName(record.agent)
        title(record.name, agent + " · " + (record.path ?? TDFormat.fullDate(record.lastActive, locale: locale)))
        summary(record.usage)
        VStack(spacing: 0) {
            field("Active days", record.daysActive?.formatted() ?? "—")
            if let start = record.firstActive { field("Start date", TDFormat.fullDate(start, locale: locale)) }
            field(
                "Last active",
                TDFormat.fullDate(record.lastActive, locale: locale)
                    + (record.path == nil ? " " + TDFormat.shortTime(record.lastActive, locale: locale) : ""))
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
                modelDetails(model)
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
}
