import SwiftUI
import TokenDeckCore

struct InspectorView: View {
    @Environment(\.locale) private var locale
    let item: Inspection, costs: Bool, close: () -> Void
    private var usage: UsageAmount {
        switch item {
        case .model(let m): m.usage
        case .record(let r): r.record.usage
        }
    }
    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 12) {
                HStack {
                    Text(locale.text(kind)).font(.caption.bold()).tracking(0.9)
                    Spacer()
                    Button(locale.text("Close inspector"), systemImage: "xmark", action: close).labelStyle(
                        .iconOnly
                    ).buttonStyle(.plain)
                        .accessibilityLabel(locale.text("Close inspector")).keyboardShortcut(.cancelAction)
                }
                Text(title).font(.title2.bold())
                Text(locale.text(subtitle)).font(.caption.monospacedDigit()).textSelection(.enabled)
                Divider()
                Heading("Total usage")
                Text(TDFormat.tokens(usage.totalTokens) + (costs ? " · " + locale.money(usage.cost) : "")).font(
                    .title.bold().monospacedDigit())
                Divider()
                Heading("Token breakdown")
                ForEach(usage.split, id: \.0) { label, n, c in
                    HStack {
                        Text(locale.text(label))
                        Spacer()
                        Text(n.formatted(.number.locale(locale))).font(.caption.monospacedDigit())
                    }
                    Rail(fraction: Double(n) / Double(max(1, usage.totalTokens)), color: c)
                }
                Divider()
                switch item {
                case .model(let m):
                    Heading("Pricing provenance")
                    ProvenancePill(value: m.provenance)
                    if costs {
                        Heading("Effective cost per million tokens")
                        Text(locale.money(m.dollarsPerMillion)).font(.caption.monospacedDigit())
                    }
                    tiers(m)
                case .record(let row):
                    let r = row.record
                    Heading("Working directory")
                    Text(r.path ?? locale.text("Unavailable")).font(.caption.monospacedDigit()).textSelection(
                        .enabled)
                    Heading("Activity span")
                    Text(
                        r.firstActive.map {
                            TDFormat.duration(
                                minutes: max(0, Int(r.lastActive.timeIntervalSince($0) / 60)), locale: locale)
                        } ?? locale.text("Unavailable")
                    ).font(.caption.monospacedDigit())
                    Divider()
                    Heading("Model mix")
                    ForEach(r.modelMix, id: \.name) { m in
                        HStack {
                            Text(m.name)
                            Spacer()
                            Text(percent(m.tokenShare * 100)).font(.caption.monospacedDigit())
                        }
                        tiers(m)
                    }
                }
            }.padding(18).frame(maxWidth: .infinity, alignment: .leading)
        }.onExitCommand(perform: close)
    }
    private func tiers(_ m: ModelSummary) -> some View {
        ForEach(m.tiers.keys.sorted(), id: \.self) { tier in
            if let amount = m.tiers[tier] {
                LabeledContent(
                    locale.text(tier), value: locale.format("%@ tokens", TDFormat.tokens(amount.totalTokens))
                ).font(.caption.monospacedDigit())
            }
        }
    }
    private var kind: String {
        switch item {
        case .model: "MODEL INSPECTOR"
        case .record: "SESSION & PROJECT INSPECTOR"
        }
    }
    private var title: String {
        switch item {
        case .model(let m): L10n.modelDisplayName(m.name, locale: locale)
        case .record(let r): r.record.name
        }
    }
    private var subtitle: String {
        switch item {
        case .model: "Model usage in selected period"
        case .record(let r): "\(DashboardProjector.agentName(r.record.agent)) · \(r.record.id)"
        }
    }
}
