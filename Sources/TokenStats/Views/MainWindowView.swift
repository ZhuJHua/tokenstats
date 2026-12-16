import SwiftUI
import TokenStatsCore

struct MainWindowView: View {
    @Bindable var store: AppStore
    @Environment(\.locale) private var locale

    var body: some View {
        HStack(spacing: 0) {
            Sidebar(store: store)
            VStack(spacing: 0) {
                HeaderBarLayout {
                    title
                    TDGlassContainer { HStack(spacing: 10) { tools } }
                }.padding(.top, 18).frame(minHeight: 88).padding(.horizontal, 32)
                if store.page == .settings {
                    SettingsView(store: store)
                } else if let snapshot = store.snapshot {
                    Feedback(store: store)
                    Group {
                        switch store.page {
                        case .overview:
                            ScrollView { OverviewView(s: snapshot, store: store).padding(.bottom, 32) }
                                .scrollIndicators(.never)
                        case .trends: TrendsView(s: snapshot, store: store)
                        case .models: ModelsView(s: snapshot, store: store)
                        case .sessions: SessionsView(s: snapshot, store: store)
                        case .settings: EmptyView()
                        }
                    }.padding(.horizontal, 32)
                } else if store.syncWarning != nil {
                    ScrollView { CLIOnboardingView(store: store).padding(28).frame(maxWidth: .infinity) }
                        .scrollIndicators(.never)
                } else {
                    ProgressView(locale.text("Reading local usage…")).frame(
                        maxWidth: .infinity, maxHeight: .infinity)
                }
            }.frame(minWidth: 780, maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
                .background(TDColor.canvas)
        }
        .ignoresSafeArea(.container, edges: .top)
        .frame(minHeight: 640)
        .foregroundStyle(TDColor.ink).tint(TDColor.accent).monospacedDigit()
        .modifier(SeamlessToolbar())
        .inspector(isPresented: $store.isInspectorPresented) {
            InspectorView(store: store).environment(\.locale, store.effectiveLocale)
                .inspectorColumnWidth(min: 320, ideal: 340, max: 380)
        }
    }

    private var title: some View {
        Text(store.page.title(locale: locale)).font(.system(size: 23, weight: .bold))
            .tracking(-0.6).fixedSize().accessibilityAddTraits(.isHeader)
    }

    @ViewBuilder private var tools: some View {
        if store.page != .settings {
            if let snapshot = store.snapshot { Filters(store: store, snapshot: snapshot) }
            Button {
                store.refresh(manual: true)
            } label: {
                ToolIcon.refresh.frame(width: 17, height: 17).toolPill(iconOnly: true)
            }.buttonStyle(.plain).accessibilityLabel(locale.text("Refresh usage"))
                .help(locale.text("Refresh usage") + "  ⌘R")
                .disabled(store.refreshing)
        }
    }
}

private struct HeaderBarLayout: Layout {
    private let rowSpacing: CGFloat = 6

    private func fits(_ title: CGSize, _ tools: CGSize, width: CGFloat) -> Bool {
        tools.width == 0 || title.width + 20 + tools.width <= width
    }

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        let title = subviews[0].sizeThatFits(.unspecified)
        let tools = subviews[1].sizeThatFits(.unspecified)
        let ideal = title.width + 20 + tools.width
        let width = proposal.width.flatMap { $0.isFinite ? $0 : nil } ?? ideal
        let height = fits(title, tools, width: width)
            ? max(title.height, tools.height) : title.height + rowSpacing + tools.height
        return CGSize(width: width, height: height)
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        let title = subviews[0].sizeThatFits(.unspecified)
        let tools = subviews[1].sizeThatFits(.unspecified)
        if fits(title, tools, width: bounds.width) {
            subviews[0].place(at: CGPoint(x: bounds.minX, y: bounds.midY), anchor: .leading, proposal: .unspecified)
            subviews[1].place(at: CGPoint(x: bounds.maxX, y: bounds.midY), anchor: .trailing, proposal: .unspecified)
        } else {
            subviews[0].place(at: bounds.origin, proposal: .unspecified)
            subviews[1].place(at: CGPoint(x: bounds.minX, y: bounds.minY + title.height + rowSpacing),
                              proposal: .unspecified)
        }
    }
}

private struct SeamlessToolbar: ViewModifier {
    func body(content: Content) -> some View {
        if #available(macOS 15.0, *) {
            content.toolbarBackgroundVisibility(.hidden, for: .windowToolbar)
        } else {
            content.toolbarBackground(.hidden, for: .windowToolbar)
        }
    }
}

private struct Sidebar: View {
    let store: AppStore
    @Environment(\.locale) private var locale

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack(spacing: 8) {
                Brand().frame(width: 24, height: 24)
                Text(verbatim: "TokenStats").font(.system(size: 17, weight: .semibold)).tracking(-0.55)
            }.padding(.leading, 20).padding(.top, 18).frame(height: 88)
            List {
                ForEach(SectionPage.allCases.filter { $0 != .settings }, id: \.self) { page in
                    row(page).listRowBackground(Color.clear).listRowSeparator(.hidden)
                        .listRowInsets(EdgeInsets(top: 2, leading: 0, bottom: 2, trailing: 0))
                }
            }.listStyle(.sidebar).scrollContentBackground(.hidden).scrollIndicators(.never)
                .contentMargins(.vertical, 0, for: .scrollContent)
                .padding(.top, -10).padding(.horizontal, -2)
            row(.settings).padding(.horizontal, 14)
            status.padding(.leading, 26).padding(.top, 14).padding(.bottom, 20)
        }.frame(width: 192).background(TDColor.sidebar).background(.regularMaterial)
            .overlay(alignment: .trailing) { TDColor.border.frame(width: 1) }
    }

    private func row(_ page: SectionPage) -> some View {
        let selected = page == store.page
        return Button {
            store.page = page
        } label: {
            HStack(spacing: 11) {
                NavigationIcon(page: page).frame(width: 18, height: 18).accessibilityHidden(true)
                Text(page.title(locale: locale)).font(.system(size: 14, weight: selected ? .semibold : .medium))
            }.foregroundStyle(selected ? TDColor.accent : TDColor.secondary)
                .padding(.horizontal, 13).frame(width: 164, height: 37, alignment: .leading)
                .background(selected ? TDColor.tint : .clear, in: .rect(cornerRadius: 10)).rowHover()
        }.buttonStyle(.plain).accessibilityAddTraits(selected ? .isSelected : [])
            .frame(maxWidth: .infinity)
    }

    private var status: some View {
        let warning = store.syncWarning
        return HStack(spacing: 7) {
            if store.refreshing && warning == nil {
                ProgressView().controlSize(.mini).accessibilityLabel(locale.text("Syncing…"))
            } else {
                Circle().fill(warning == nil ? TDColor.tertiary : TDColor.warning)
                    .frame(width: 6, height: 6).accessibilityHidden(true)
            }
            TimelineView(.periodic(from: .now, by: 30)) { context in
                Text("ccusage · " + statusLabel(context.date)).lineLimit(1)
            }
        }.font(.system(size: 11)).foregroundStyle(TDColor.secondary)
            .accessibilityElement(children: .combine).accessibilityHint(warning.map(locale.text) ?? "")
            .help(warning.map(locale.text) ?? store.engine(locale: locale))
    }

    private func statusLabel(_ now: Date) -> String {
        if store.syncWarning != nil { return locale.text("Last sync issue") }
        guard let date = store.lastUpdated else { return locale.text("Syncing…") }
        return now.timeIntervalSince(date) < 60
            ? locale.text("Just synced")
            : TDFormat.age(since: date, now: now, locale: locale)
    }
}
struct Feedback: View {
    let store: AppStore
    @Environment(\.locale) private var locale
    @State private var expanded = false
    var body: some View {
        if let message = store.banner ?? store.toast {
            VStack(alignment: .leading) {
                HStack {
                    Label(
                        locale.text(message),
                        systemImage: store.banner == nil
                            ? "checkmark.circle.fill" : "exclamationmark.triangle.fill"
                    )
                    Spacer()
                    if store.banner != nil {
                        if store.bannerDetail != nil {
                            Button(locale.text("Details")) { expanded.toggle() }
                        }
                        Button(locale.text("Retry"), action: store.retry)
                        Button(locale.text("Dismiss"), systemImage: "xmark", action: store.dismissBanner)
                            .labelStyle(.iconOnly)
                    }
                }
                if expanded, let detail = store.bannerDetail {
                    ScrollView { Text(detail).font(.caption.monospaced()).textSelection(.enabled) }
                        .scrollIndicators(.never).frame(
                            maxHeight: 96)
                }
            }.padding(10).background((store.banner == nil ? TDColor.secondary : TDColor.warning).opacity(0.12))
        }
    }
}
