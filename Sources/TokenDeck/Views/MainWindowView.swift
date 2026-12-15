import SwiftUI
import TokenDeckCore

struct MainWindowView: View {
    @Bindable var store: AppStore
    @Environment(\.locale) private var locale

    var body: some View {
        HStack(spacing: 0) {
            DeckRail(store: store)
            VStack(spacing: 0) {
                HStack(spacing: 12) {
                    VStack(alignment: .leading, spacing: 3) {
                        Text(store.page.title(locale: locale)).font(.title2.bold())
                        if let snapshot = store.snapshot, store.page != .settings {
                            Text(TDFormat.dateRange(snapshot.range, locale: locale))
                                .font(.callout).foregroundStyle(TDColor.sub)
                        }
                    }
                    Spacer(minLength: 4)
                    if store.page != .settings {
                        if let snapshot = store.snapshot { Filters(store: store, snapshot: snapshot) }
                        Button(locale.text("Refresh usage"), systemImage: "arrow.clockwise") {
                            store.refresh(manual: true)
                        }.labelStyle(.iconOnly).help(locale.text("Refresh usage") + "  ⌘R")
                            .disabled(store.refreshing)
                    }
                }.padding(.horizontal, 24).padding(.vertical, 16)
                Divider()
                if store.page == .settings {
                    SettingsView(store: store)
                } else {
                    if let snapshot = store.snapshot {
                        Feedback(store: store)
                        if store.page == .sessions {
                            SessionsView(s: snapshot, store: store)
                                .frame(maxWidth: 1440).padding(.horizontal, 22).padding(.top, 22)
                        } else {
                            ScrollView {
                                Group {
                                    switch store.page {
                                    case .overview: OverviewView(s: snapshot, store: store)
                                    case .trends: TrendsView(s: snapshot, store: store)
                                    case .models: ModelsView(s: snapshot, store: store)
                                    case .sessions, .settings: EmptyView()
                                    }
                                }.frame(maxWidth: 1440).padding(22).frame(maxWidth: .infinity)
                            }.scrollIndicators(.never).id(store.page)
                        }
                    } else if store.banner != nil {
                        ScrollView { CLIOnboardingView(store: store).padding(28).frame(maxWidth: .infinity) }
                    } else {
                        ProgressView(locale.text("Reading local usage…")).frame(
                            maxWidth: .infinity, maxHeight: .infinity)
                    }
                }
            }.frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
        }
        .frame(minWidth: 900, minHeight: 640)
        .background(TDColor.canvas).tint(TDColor.iris).monospacedDigit()
        .sheet(isPresented: $store.isInspectorPresented) {
            InspectorView(store: store).environment(\.locale, store.effectiveLocale)
        }
    }
}

private struct DeckRail: View {
    let store: AppStore
    @Environment(\.locale) private var locale
    var body: some View {
        VStack(spacing: 9) {
            Brand().frame(width: 46, height: 46)
            Text(verbatim: "TokenDeck").font(.system(.headline, design: .rounded)).padding(.bottom, 24)
            ForEach(SectionPage.allCases, id: \.self) { page in
                if page == .settings { Spacer(minLength: 12) }
                let selected = page == store.page
                Button {
                    store.page = page
                } label: {
                    VStack(spacing: 6) {
                        Image(systemName: page.symbol).font(.title2)
                        Text(
                            locale.text(page == .sessions ? "Activity" : page == .trends ? "Trends" : page.rawValue)
                        )
                        .font(.callout.weight(.medium))
                    }
                    .frame(maxWidth: .infinity).padding(.vertical, 11)
                    .foregroundStyle(selected ? Color.white : Color.white.opacity(0.76))
                    .background(selected ? TDColor.action : .clear, in: .rect(cornerRadius: 14))
                    .contentShape(.rect)
                }.buttonStyle(.plain).help(page.title(locale: locale))
                    .accessibilityAddTraits(selected ? .isSelected : [])
            }
            Divider().overlay(.white.opacity(0.15))
            let warning = store.syncWarning
            if store.refreshing && warning == nil {
                ProgressView().controlSize(.small).colorScheme(.dark)
            } else if let date = store.lastUpdated {
                TimelineView(.periodic(from: .now, by: 30)) { context in
                    Label(
                        TDFormat.age(since: date, now: context.date, locale: locale),
                        systemImage: warning == nil ? "checkmark.circle" : "exclamationmark.triangle"
                    )
                    .font(.caption).foregroundStyle(warning == nil ? Color.mint : .orange)
                    .help(warning.map(locale.text) ?? store.engine(locale: locale))
                }
            } else if let warning {
                Image(systemName: "exclamationmark.triangle").foregroundStyle(.orange)
                    .accessibilityLabel(locale.text(warning)).help(locale.text(warning))
            }
        }.foregroundStyle(.white).padding(.vertical, 18).padding(.horizontal, 10).frame(width: 112)
            .background(TDColor.rail.ignoresSafeArea()).help(store.engine(locale: locale))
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
                        systemImage: store.banner == nil ? "checkmark.circle.fill" : "exclamationmark.triangle.fill"
                    )
                    Spacer()
                    if store.banner != nil {
                        if store.bannerDetail != nil {
                            Button(locale.text("Details")) { expanded.toggle() }
                        }
                        Button(locale.text("Retry connection"), action: store.retry)
                        Button(locale.text("Setup…")) { store.page = .settings }
                        Button(locale.text("Dismiss"), systemImage: "xmark", action: store.dismissBanner)
                            .labelStyle(.iconOnly)
                    }
                }
                if expanded, let detail = store.bannerDetail {
                    ScrollView { Text(detail).font(.caption.monospaced()).textSelection(.enabled) }.frame(
                        maxHeight: 96)
                }
            }.padding(10).background((store.banner == nil ? TDColor.jade : TDColor.ember).opacity(0.12))
        }
    }
}
