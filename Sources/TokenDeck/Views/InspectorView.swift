import SwiftUI
import TokenDeckCore

struct InspectorView: View {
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
                    Text(kind).font(.caption2.bold()).tracking(0.9)
                    Spacer()
                    Button(action: close) { Image(systemName: "xmark") }.buttonStyle(.plain)
                        .accessibilityLabel("Close inspector").keyboardShortcut(.cancelAction)
                }
                Text(title).font(.system(size: 20, weight: .semibold))
                Text(subtitle).numeric().textSelection(.enabled)
                Divider()
                Heading("Total usage")
                Text(TDFormat.tokens(usage.totalTokens) + (costs ? " · " + money(usage.cost) : "")).numeric(
                    24, .semibold)
                Divider()
                Heading("Token breakdown")
                ForEach(usage.split, id: \.0) { label, n, c in
                    HStack {
                        Text(label)
                        Spacer()
                        Text(n.formatted()).numeric()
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
                        Text(money(m.dollarsPerMillion)).numeric()
                    }
                    tiers(m)
                case .record(let row):
                    let r = row.record
                    Heading("Working directory")
                    Text(r.path ?? "Unavailable").numeric().textSelection(.enabled)
                    Heading("Activity span")
                    Text(
                        r.firstActive.map {
                            TDFormat.duration(minutes: max(0, Int(r.lastActive.timeIntervalSince($0) / 60)))
                        } ?? "Unavailable"
                    ).numeric()
                    Divider()
                    Heading("Model mix")
                    ForEach(r.modelMix, id: \.name) { m in
                        HStack {
                            Text(m.name)
                            Spacer()
                            Text(percent(m.tokenShare * 100)).numeric()
                        }
                        tiers(m)
                    }
                }
            }.padding(18).frame(maxWidth: .infinity, alignment: .leading)
        }.frame(width: 342).background(TDColor.popoverSurface).background(.regularMaterial).overlay(
            alignment: .leading
        ) { Rectangle().fill(TDColor.elevatedBorder).frame(width: 1) }.shadow(
            color: TDColor.shadowPrimary, radius: 40, y: 14
        ).onExitCommand(perform: close)
    }
    private func tiers(_ m: ModelSummary) -> some View {
        ForEach(m.tiers.keys.sorted(), id: \.self) { tier in
            if let amount = m.tiers[tier] {
                LabeledContent(tier, value: "\(TDFormat.tokens(amount.totalTokens)) tok").numeric(10)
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
        case .model(let m): m.name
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
