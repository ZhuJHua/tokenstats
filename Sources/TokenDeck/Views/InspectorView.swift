import SwiftUI
import TokenDeckCore

extension PricingProvenance {
    var label: String {
        switch self {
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
    @Environment(\.dismiss) private var dismiss
    private var costs: Bool { store.snapshot.map(store.costs) ?? false }

    var body: some View {
        VStack(spacing: 0) {
            HStack {
                Heading("Inspector", "sidebar.right")
                Spacer()
                Button(locale.text("Close inspector"), systemImage: "xmark.circle.fill") {
                    dismiss()
                }.keyboardShortcut(.cancelAction).labelStyle(.iconOnly).buttonStyle(.plain).font(.title2)
            }.padding(18)
            Divider()
            ScrollView {
                VStack(alignment: .leading, spacing: 16) {
                    switch store.inspection {
                    case .model(let model):
                        Text(L10n.modelDisplayName(model.name, locale: locale)).font(.title.bold())
                        summary(model.usage)
                        ModelDetails(model: model, costs: costs)
                    case .record(let row):
                        let record = row.record
                        Text(record.name).font(.title2.monospaced().bold())
                        VStack(alignment: .leading, spacing: 9) {
                            LabeledContent(locale.text("Agent"), value: DashboardProjector.agentName(record.agent))
                            if let path = record.path {
                                Text(path).font(.callout.monospaced())
                            }
                            if let start = record.firstActive {
                                LabeledContent(
                                    locale.text("Start date"), value: TDFormat.fullDate(start, locale: locale))
                            }
                            LabeledContent(
                                locale.text("Last active"),
                                value: TDFormat.fullDate(record.lastActive, locale: locale)
                                    + (record.path == nil
                                        ? "  " + TDFormat.shortTime(record.lastActive, locale: locale) : ""))
                            if let days = record.daysActive { Text(locale.activeDays(days)) }
                        }.panel()
                        summary(record.usage)
                        TokenMix(usage: record.usage).panel()
                        Heading("Model mix", "square.stack.3d.up")
                        if record.modelMix.isEmpty {
                            Text(
                                record.models.isEmpty
                                    ? locale.text("Unavailable") : record.models.joined(separator: "\n"))
                        }
                        ForEach(record.modelMix, id: \.name) { model in
                            DisclosureGroup {
                                ModelDetails(model: model, costs: costs)
                            } label: {
                                HStack {
                                    Text(L10n.modelDisplayName(model.name, locale: locale)).bold()
                                    Spacer()
                                    Text(TDFormat.tokens(model.usage.totalTokens))
                                    if costs { Text(locale.money(model.usage.cost)) }
                                }
                            }.panel(12)
                        }
                    case nil: EmptyView()
                    }
                }.textSelection(.enabled).padding(18)
            }
        }.frame(width: 530, height: 554).background(TDColor.canvas).monospacedDigit()
    }
    private func summary(_ usage: UsageAmount) -> some View {
        HStack {
            Text(locale.format("%@ tokens", usage.totalTokens.formatted())).readout()
            Spacer()
            if costs { Text(locale.money(usage.cost)).readout().foregroundStyle(TDColor.iris) }
        }
    }
}

private struct ModelDetails: View {
    let model: ModelSummary
    let costs: Bool
    @Environment(\.locale) private var locale
    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            TokenMix(usage: model.usage)
            Divider()
            LabeledContent(locale.text("Cache hit rate"), value: TDFormat.percent(model.usage.cacheHitPercent))
            LabeledContent(locale.text("Token share"), value: TDFormat.percent(model.tokenShare * 100))
            if costs {
                LabeledContent(
                    locale.text("Cost share"), value: model.costShare.map { TDFormat.percent($0 * 100) } ?? "—")
                LabeledContent(
                    locale.text("Effective cost per million tokens"), value: locale.money(model.dollarsPerMillion))
                if model.name != "Other" {
                    LabeledContent(locale.text("Pricing provenance"), value: locale.text(model.provenance.label))
                }
            }
            ForEach(model.tiers.keys.sorted(), id: \.self) { tier in
                if let usage = model.tiers[tier] {
                    Divider()
                    DisclosureGroup(
                        locale.text(tier) + "   ·   "
                            + locale.format("%@ tokens", TDFormat.tokens(usage.totalTokens))
                    ) {
                        TokenMix(usage: usage).padding(.top, 10)
                    }
                }
            }
        }.panel()
    }
}
