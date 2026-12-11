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
                    Heading("Inspector")
                    Spacer()
                    Button(locale.text("Close inspector"), systemImage: "xmark", action: close)
                        .labelStyle(.iconOnly).tdGlassButtonStyle().keyboardShortcut(.cancelAction)
                }
                Text(title).font(.headline.monospaced()).textSelection(.enabled)
                Text(locale.text(subtitle)).font(.caption).foregroundStyle(TDColor.sub)
                detail("Total tokens", TDFormat.tokens(usage.totalTokens))
                if costs { detail("Total Cost", locale.money(usage.cost)) }
                detail("Input", TDFormat.tokens(usage.input))
                detail("Output", TDFormat.tokens(usage.output))
                detail("Cache reads", TDFormat.tokens(usage.cacheRead))
                detail("Cache write", TDFormat.tokens(usage.cacheWrite))
                switch item {
                case .model(let m):
                    detail("Pricing provenance", locale.text(String(describing: m.provenance).capitalized))
                    if costs { detail("Effective cost per million tokens", locale.money(m.dollarsPerMillion)) }
                    tiers(m)
                case .record(let row):
                    let r = row.record
                    detail("Project", r.name)
                    detail("Agent", DashboardProjector.agentName(r.agent))
                    detail("Last active", TDFormat.fullDate(r.lastActive, locale: locale))
                    detail("Working directory", r.path ?? locale.text("Unavailable"))
                    detail(
                        "Activity span",
                        r.firstActive.map {
                            TDFormat.duration(
                                minutes: max(0, Int(r.lastActive.timeIntervalSince($0) / 60)), locale: locale)
                        } ?? locale.text("Unavailable"))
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
        }.scrollIndicators(.never).onExitCommand(perform: close)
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
    private func detail(_ label: String, _ value: String) -> some View {
        VStack(spacing: 8) {
            HStack(alignment: .firstTextBaseline) {
                Text(locale.text(label)).foregroundStyle(TDColor.sub)
                Spacer()
                Text(value).font(.caption.monospaced()).multilineTextAlignment(.trailing).textSelection(.enabled)
            }
            Divider()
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
