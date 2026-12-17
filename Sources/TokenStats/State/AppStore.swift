import AppKit
import SwiftUI
import TokenStatsCore

enum SectionPage: String, CaseIterable {
    case overview = "Overview"
    case trends = "Trends"
    case models = "Models"
    case sessions = "Sessions"
    case settings = "Settings"
    func title(locale: Locale) -> String { L10n.string(rawValue, locale: locale) }
}
struct ModelInspectionContext: Equatable, Sendable {
    let range: Range<Date>
    let unit: Granularity
    let date: Date
    let clipRange: Range<Date>?
    let agent: String?
}
enum Inspection {
    case model(ModelSummary, context: ModelInspectionContext? = nil)
    case record(RecordRow)
    case period(PeriodInspection)
}
extension Appearance {
    var scheme: ColorScheme? {
        switch self {
        case .system: nil
        case .light: .light
        case .dark: .dark
        }
    }
}
@Observable @MainActor final class AppStore {
    static let shared = AppStore()
    private static let preferencesKey = "tokenstats.preferences"
    var prefs: Preferences {
        didSet {
            if !prefs.showMenu && prefs.hideDock { prefs.hideDock = false }
            UserDefaults.standard.set(try? JSONEncoder().encode(prefs), forKey: Self.preferencesKey)
            if oldValue.showMenu != prefs.showMenu || oldValue.hideDock != prefs.hideDock {
                AppDelegate.applyPolicy(prefs)
            }
            if oldValue.interval != prefs.interval { schedule() }
            if oldValue.budget != prefs.budget { filter.dailyBudget = prefs.budget }
            if oldValue.cost != prefs.cost { filter.costMode = prefs.cost }
            if oldValue.offline != prefs.offline {
                refresh()
            }
        }
    }
    var filter = DashboardFilter() {
        didSet {
            if oldValue != filter {
                inspection = nil
                project()
                if oldValue.costMode != filter.costMode { refresh() }
            }
        }
    }
    var popRange: TimeRange = .today { didSet { project() } }
    var page: SectionPage = .overview { didSet { inspection = nil } }
    var showProjects = false {
        didSet {
            inspection = nil
            recordOrder = KeyPathComparator(\RecordRow.record.lastActive, order: .reverse)
        }
    }
    var recordOrder = KeyPathComparator(\RecordRow.record.lastActive, order: .reverse) {
        didSet { project() }
    }
    private(set) var records: [RecordRow] = []
    var effectiveLocale: Locale { prefs.language.effectiveLocale }
    var presetRange: TimeRange? {
        get {
            switch filter.timeRange {
            case .custom, .thisMonth: nil  // Not segments; reachable from the toolbar's Custom… menu.
            default: filter.timeRange
            }
        }
        set { if let newValue { filter.timeRange = newValue } }
    }
    var sessionSearchText: String {
        get { filter.sessionSearch ?? "" }
        set { filter.sessionSearch = newValue.isEmpty ? nil : newValue }
    }
    var selectedModelID: String? {
        get { if case .model(let model, _) = inspection { model.name } else { nil } }
        set { inspection = snapshot?.models.first { $0.name == newValue }.map { .model($0, context: nil) } }
    }
    var selectedRecordID: RecordRow.ID? {
        get { if case .record(let row) = inspection { row.id } else { nil } }
        set { inspection = records.first { $0.id == newValue }.map(Inspection.record) }
    }
    var isInspectorPresented: Bool {
        get { inspection != nil }
        set { if !newValue { inspection = nil } }
    }
    var inspectedPeriodDate: Date? {
        if case .period(let period) = inspection { period.date } else { nil }
    }
    func currentSingleDayRange(
        now: Date = .now, calendar: Calendar = DashboardProjector.calendar()
    ) -> Range<Date>? {
        switch filter.timeRange {
        case .today:
            let today = calendar.startOfDay(for: now)
            guard let tomorrow = calendar.date(byAdding: .day, value: 1, to: today) else { return nil }
            return today..<tomorrow
        case .custom(let start, let end):
            let lower = calendar.startOfDay(for: start)
            let upper = max(lower, calendar.startOfDay(for: end))
            let days = calendar.dateComponents([.day], from: lower, to: upper).day ?? 0
            return days == 1 ? lower..<upper : nil
        default:
            return nil
        }
    }
    var isSingleDayFilter: Bool {
        if currentSingleDayRange() != nil { return true }
        switch filter.timeRange {
        case .thisMonth, .allTime: return snapshot?.isSingleDay == true
        default: return false
        }
    }
    var isTodayFilter: Bool {
        if filter.timeRange == .today { return true }
        if let range = currentSingleDayRange() {
            return DashboardProjector.calendar().isDateInToday(range.lowerBound)
        }
        switch filter.timeRange {
        case .thisMonth, .allTime: return snapshot?.isToday == true
        default: return false
        }
    }
    func stepDay(by offset: Int, now: Date = .now, calendar: Calendar = DashboardProjector.calendar()) {
        guard let range = currentSingleDayRange(now: now, calendar: calendar)
                ?? (snapshot?.isSingleDay == true ? snapshot?.range : nil),
              let next = TimeRange.steppedSingleDay(from: range, by: offset, now: now, calendar: calendar)
        else { return }
        if next != filter.timeRange {
            filter.timeRange = next
        }
    }
    func inspectPeriod(
        _ bucket: UsageBucket, unit: Granularity, clipRange: Range<Date>? = nil, agent: String? = nil
    ) {
        inspectPeriod(date: bucket.date, unit: unit, clipRange: clipRange, agent: agent)
    }
    func inspectPeriod(
        date: Date, unit: Granularity, clipRange: Range<Date>? = nil, agent: String? = nil
    ) {
        let calendar = DashboardProjector.calendar()
        let start = unit.periodStart(date, calendar: calendar)
        if case .period(let current) = inspection,
           current.unit == unit, current.date == start,
           current.clipRange == clipRange, current.agent == agent
        {
            inspection = nil
            return
        }
        guard let raw,
              let period = DashboardProjector.inspectPeriod(
                  payload: raw, bucketDate: start, unit: unit, filter: filter,
                  clipRange: clipRange, agentOverride: agent, now: .now, calendar: calendar)
        else { return }
        inspection = .period(period)
    }
    func clampedFocusRange(
        _ range: Range<Date>, now: Date = .now, calendar: Calendar = DashboardProjector.calendar()
    ) -> Range<Date>? {
        let today = calendar.startOfDay(for: now)
        guard let tomorrow = calendar.date(byAdding: .day, value: 1, to: today) else { return nil }
        let lower = calendar.startOfDay(for: range.lowerBound)
        let upper = min(calendar.startOfDay(for: range.upperBound), tomorrow)
        guard lower < upper else { return nil }
        return lower..<upper
    }
    func focusPeriod(_ period: PeriodInspection, now: Date = .now, calendar: Calendar = DashboardProjector.calendar()) {
        guard let clamped = clampedFocusRange(period.range, now: now, calendar: calendar) else { return }
        let today = calendar.startOfDay(for: now)
        let days = calendar.dateComponents([.day], from: clamped.lowerBound, to: clamped.upperBound).day ?? 0
        let next: TimeRange =
            if days == 1 && calendar.isDate(clamped.lowerBound, inSameDayAs: today) {
                .today
            } else {
                .custom(start: clamped.lowerBound, end: clamped.upperBound)
            }
        inspection = nil
        if filter.timeRange != next { filter.timeRange = next }
    }
    func jumpToSessions(
        range: Range<Date>?, agent: String? = nil, search: String?,
        now: Date = .now, calendar: Calendar = DashboardProjector.calendar()
    ) {
        inspection = nil
        if showProjects { showProjects = false }
        var next = filter
        if let range, let clamped = clampedFocusRange(range, now: now, calendar: calendar) {
            let today = calendar.startOfDay(for: now)
            let days = calendar.dateComponents([.day], from: clamped.lowerBound, to: clamped.upperBound).day ?? 0
            if days == 1 && calendar.isDate(clamped.lowerBound, inSameDayAs: today) {
                next.timeRange = .today
            } else {
                next.timeRange = .custom(start: clamped.lowerBound, end: clamped.upperBound)
            }
        }
        if let agent { next.agent = agent }
        next.sessionSearch = search?.isEmpty == true ? nil : search
        if next != filter { filter = next }
        if page != .sessions { page = .sessions }
    }
    func openFromPopover(range: TimeRange, page: SectionPage = .overview, model: ModelSummary? = nil) {
        if filter.timeRange != range { filter.timeRange = range }
        if self.page != page { self.page = page }
        inspection = model.map { .model($0, context: nil) }
    }
    var rankModelsByTokens = true
    func canRankByCost(_ snapshot: DashboardSnapshot) -> Bool {
        costs(snapshot) && snapshot.models.contains { ($0.costShare ?? 0) > 0 }
    }
    func ranksByCost(_ snapshot: DashboardSnapshot) -> Bool {
        !rankModelsByTokens && canRankByCost(snapshot)
    }
    var searchFocus = 0
    var inspection: Inspection?
    var banner: String?
    var bannerDetail: String?
    var toast: String?
    // Dismissing the transient message does not restore the CLI connection.
    var syncWarning: String? {
        if let banner { return banner }
        switch cli {
        case .missing: return "Built-in ccusage is unavailable"
        case .error: return "Connection failed"
        case .ready, nil: return nil
        }
    }
    func dismissBanner() {
        banner = nil
        bannerDetail = nil
    }
    private(set) var raw: RawUsagePayload?
    private(set) var snapshot: DashboardSnapshot?
    private(set) var globalTodayCost: Double?
    private(set) var globalTodayDate: Date?
    private(set) var popSnapshot: DashboardSnapshot?
    private(set) var cli: CCUsageCLIStatus?
    private(set) var refreshing = false
    private(set) var lastUpdated: Date?
    @ObservationIgnored private var lastContentDigest: String?
    @ObservationIgnored private var cacheWritePending = false
    @ObservationIgnored private var refreshGeneration: UInt64 = 0
    @ObservationIgnored private var projectionGeneration: UInt64 = 0
    @ObservationIgnored private var ready = false
    @ObservationIgnored private var sleeping = false
    @ObservationIgnored private var started = false
    @ObservationIgnored private var manualToast = false
    @ObservationIgnored private var inFlight: UsageQueryOptions?
    @ObservationIgnored private var refreshTask: Task<Void, Never>?
    @ObservationIgnored private var timer: Task<Void, Never>?
    @ObservationIgnored private var toastTimer: Task<Void, Never>?
    @ObservationIgnored private var projection: Task<Void, Never>?
    @ObservationIgnored private var watcher: LogDirectoryWatcher?
    @ObservationIgnored private var provider: CCUsageCLIProvider
    @ObservationIgnored private var coordinator: RefreshCoordinator
    private(set) var pricingSyncedAt: Date?
    private(set) var hasAllPricingSources = false
    private(set) var pricingModelCount = 0
    private(set) var refreshingPricing = false
    private(set) var pricingError: PricingCatalogError?
    @ObservationIgnored private var attemptedAutoPricingSync = false
    private let pricingStore = PricingCatalogStore()
    private let cache: SnapshotDiskCache
    init(cache: SnapshotDiskCache = .init()) {
        self.cache = cache
        var p =
            UserDefaults.standard.data(forKey: Self.preferencesKey).flatMap {
                try? JSONDecoder().decode(Preferences.self, from: $0)
            } ?? Preferences()
        if !p.showMenu { p.hideDock = false }
        prefs = p
        let provider = CCUsageCLIProvider(pricingStore: pricingStore)
        self.provider = provider
        coordinator = RefreshCoordinator(provider: provider)
        filter.costMode = p.cost
        filter.dailyBudget = p.budget
    }
    func start() async {
        guard !started else { return }
        started = true
        if let entry = await cache.load() {
            refreshGeneration = entry.generation
            raw = entry.payload
            lastContentDigest = entry.contentDigest
            lastUpdated = entry.payload.fetchedAt
            project()
        }
        if let meta = await pricingStore.loadMeta() { applyPricing(meta) }
        ready = true
        watcher = LogDirectoryWatcher { [weak self] in Task { @MainActor in self?.refresh() } }
        schedule()
        refresh()
    }
    private func applyPricing(_ meta: PricingCatalogMeta) {
        pricingSyncedAt = meta.syncedAt
        pricingModelCount = meta.modelCount
        hasAllPricingSources = meta.hasAllSources
    }

    func refreshPricingCatalog() { refreshPricingCatalog(silent: false) }

    private func refreshPricingCatalog(silent: Bool) {
        guard !refreshingPricing else { return }
        refreshingPricing = true
        attemptedAutoPricingSync = true
        if !silent { pricingError = nil }
        Task {
            defer { refreshingPricing = false }
            do {
                let previousSyncedAt = pricingSyncedAt
                let result = try await pricingStore.refreshDetailed()
                applyPricing(result.meta)
                if !silent || result.warning == nil { pricingError = result.warning }
                if !silent && result.warning == nil { notify("Pricing & models refreshed") }
                guard result.didUpdate || previousSyncedAt == nil || (!silent && result.warning == nil) else { return }
                // An in-flight query may already have read the previous catalog.
                if inFlight != nil { configureProvider() }
                refresh(manual: false)
            } catch let error as PricingCatalogError {
                if !silent { pricingError = error }
            } catch {
                if !silent { pricingError = .storage(error.localizedDescription) }
            }
        }
    }

    func sleep(_ value: Bool) {
        sleeping = value
        if value, inFlight != nil {
            refreshTask?.cancel()
            refreshTask = nil
            refreshGeneration += 1
            let previous = coordinator
            coordinator = RefreshCoordinator(provider: provider)
            Task { await previous.cancel() }
            inFlight = nil
            refreshing = false
            manualToast = false
        }
        schedule()
        if !value { refresh() }
    }
    private func schedule() {
        timer?.cancel()
        watcher?.stop()
        guard ready, !sleeping, prefs.interval > 0 else { return }
        _ = watcher?.start()
        let seconds = prefs.interval
        timer = Task { [weak self] in
            while !Task.isCancelled {
                do { try await Task.sleep(for: .seconds(seconds)) } catch { return }
                self?.refresh()
            }
        }
    }
    private func configureProvider() {
        refreshTask?.cancel()
        refreshTask = nil
        refreshGeneration += 1
        let previous = coordinator
        Task { await previous.cancel() }
        provider = CCUsageCLIProvider(pricingStore: pricingStore)
        coordinator = RefreshCoordinator(provider: provider)
        inFlight = nil
        cli = nil
    }
    func retry() {
        lastContentDigest = nil
        configureProvider()
        refresh(manual: true)
    }
    func refresh(manual: Bool = false) {
        guard ready, !sleeping else { return }
        manualToast = manualToast || manual
        var options = UsageQueryOptions()
        options.costMode = filter.costMode
        options.offline = prefs.offline
        options.timezoneIdentifier = TimeZone.current.identifier
        guard options != inFlight else { return }
        refreshTask?.cancel()
        refreshGeneration += 1
        let generation = refreshGeneration
        let provider = provider
        let coordinator = coordinator
        inFlight = options
        refreshing = true
        refreshTask = Task {
            guard !Task.isCancelled else { return }
            let status: CCUsageCLIStatus
            if case .ready = cli, let cli { status = cli } else { status = await provider.checkStatus() }
            guard generation == refreshGeneration else { return }
            cli = status
            defer {
                if generation == refreshGeneration {
                    refreshing = false
                    refreshTask = nil
                    inFlight = nil
                    manualToast = false
                }
            }
            switch status {
            case .missing:
                banner = "Built-in ccusage is unavailable"
                bannerDetail = nil
                return
            case .error(_, let diagnostic):
                banner = "Connection failed"
                bannerDetail = diagnostic.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ? nil : diagnostic
                return
            case .ready: break
            }
            let outcome = await coordinator.refreshIfChanged(options: options, previousDigest: raw == nil ? nil : lastContentDigest)
            guard generation == refreshGeneration else { return }
            switch outcome.result {
            case .success(let result):
                await applyRefresh(result)
            case .failure(let error):
                if error as? CCUsageError == .notInstalled { cli = .missing }
                switch error as? CCUsageError {
                case .notInstalled:
                    banner = "Built-in ccusage is unavailable"
                    bannerDetail = nil
                case .timeout:
                    banner = "ccusage timed out"
                    bannerDetail = String(describing: error)
                case .outputLimitExceeded:
                    banner = "The ccusage report exceeded the output limit"
                    bannerDetail = String(describing: error)
                case .invalidJSON:
                    banner = "ccusage returned an unreadable report"
                    bannerDetail = String(describing: error)
                case .launchFailed:
                    banner = "Could not start ccusage"
                    bannerDetail = String(describing: error)
                case .cancelled: break
                default:
                    banner = "Could not read usage from ccusage"
                    bannerDetail = String(describing: error)
                }
            }
        }
    }

    func applyRefresh(_ result: UsageFetchResult) async {
        if case .updated(let incoming, let digest) = result {
            raw = incoming.retainingFailedReports(from: raw)
            lastContentDigest = digest
        }
        guard let payload = raw else { return }
        if pricingSyncedAt == nil || !hasAllPricingSources, !attemptedAutoPricingSync, !refreshingPricing,
           prefs.cost != .hide, filter.costMode != .hide, !payload.unified.pricingStatus.missing.isEmpty {
            refreshPricingCatalog(silent: true)
        }
        banner = payload.warnings.isEmpty ? nil : "Some reports could not be refreshed"
        bannerDetail = payload.warnings.isEmpty ? nil : payload.warnings.joined(separator: "\n")
        if manualToast { notify("Usage refreshed via ccusage") }
        switch result {
        case .unchanged(let fetchedAt):
            lastUpdated = fetchedAt
            reprojectIfDayChanged()
        case .updated:
            lastUpdated = payload.fetchedAt
            project()
            cacheWritePending = true
        }
        guard cacheWritePending else { return }
        let generation = refreshGeneration
        do {
            let written = try await cache.write(payload, generation: generation, contentDigest: lastContentDigest)
            if generation == refreshGeneration && written { cacheWritePending = false }
        } catch {
            guard generation == refreshGeneration else { return }
            banner = "Could not save the usage cache"
            bannerDetail = error.localizedDescription
        }
    }

    func notify(_ text: String) {
        toastTimer?.cancel()
        toast = text
        toastTimer = Task {
            do {
                try await Task.sleep(for: .seconds(3))
                toast = nil
            } catch {}
        }
    }
    func reprojectIfDayChanged() {
        guard let date = globalTodayDate, !DashboardProjector.calendar().isDateInToday(date) else { return }
        project()
    }

    private func project() {
        guard let raw else { return }
        projectionGeneration += 1
        projection?.cancel()
        let stamp = projectionGeneration
        let filter = filter
        let popRange = popRange
        let showProjects = showProjects
        struct PeriodTarget: Equatable, Sendable {
            let date: Date
            let unit: Granularity
            let clipRange: Range<Date>?
            let agent: String?
        }
        let sessionSort = [recordOrder]
        let capturedPeriodTarget: PeriodTarget? =
            if case .period(let p) = inspection {
                PeriodTarget(date: p.date, unit: p.unit, clipRange: p.clipRange, agent: p.agent)
            } else {
                nil
            }
        let capturedModelContext: ModelInspectionContext? =
            if case .model(_, let context) = inspection { context } else { nil }
        projection = Task {
            await Task.yield()
            guard !Task.isCancelled else { return }
            let now = Date()
            let (main, rows, todayCost, refreshedPeriod, refreshedModelPeriod) = await Task.detached(priority: .userInitiated) {
                let main = DashboardProjector.project(payload: raw, filter: filter, now: now)
                let todayCost: Double?
                if filter.agent == nil {
                    todayCost = main.popover.today.cost
                } else {
                    var global = filter
                    global.agent = nil
                    global.timeRange = .today
                    todayCost = DashboardProjector.project(payload: raw, filter: global, now: now).popover.today.cost
                }
                let refreshedPeriod = capturedPeriodTarget.flatMap {
                    DashboardProjector.inspectPeriod(
                        payload: raw, bucketDate: $0.date, unit: $0.unit, filter: filter,
                        clipRange: $0.clipRange, agentOverride: $0.agent, now: now)
                }
                let refreshedModelPeriod = capturedModelContext.flatMap {
                    DashboardProjector.inspectPeriod(
                        payload: raw, bucketDate: $0.date, unit: $0.unit, filter: filter,
                        clipRange: $0.clipRange, agentOverride: $0.agent, now: now)
                }
                let rows = RecordRow.rows(showProjects ? main.projects : main.sessions)
                // Core already orders records by last activity. Avoid sorting at launch.
                if sessionSort == [KeyPathComparator(\RecordRow.record.lastActive, order: .reverse)] {
                    return (main, rows, todayCost, refreshedPeriod, refreshedModelPeriod)
                }
                return (main, rows.sorted(using: sessionSort), todayCost, refreshedPeriod, refreshedModelPeriod)
            }.value
            guard stamp == projectionGeneration else { return }
            records = rows
            snapshot = main
            globalTodayCost = todayCost
            globalTodayDate = DashboardProjector.calendar().startOfDay(for: now)
            switch inspection {
            case .record(let row):
                if row.record.path != nil {
                    let projectMatch = RecordRow.rows(main.projects).first { $0.id == row.id }
                        ?? RecordRow.rows(main.overviewProjects).first { $0.id == row.id }
                    inspection = projectMatch.map(Inspection.record)
                } else {
                    let sessionRows = showProjects ? RecordRow.rows(main.sessions) : rows
                    inspection = sessionRows.first { $0.id == row.id }.map(Inspection.record)
                }
            case .model(let model, let liveContext):
                if let liveContext {
                    let effectiveClip = liveContext.clipRange != nil ? main.range : nil
                    let period: PeriodInspection? =
                        if liveContext == capturedModelContext && effectiveClip == liveContext.clipRange {
                            refreshedModelPeriod
                        } else {
                            DashboardProjector.inspectPeriod(
                                payload: raw, bucketDate: liveContext.date, unit: liveContext.unit,
                                filter: filter, clipRange: effectiveClip,
                                agentOverride: liveContext.agent, now: now)
                        }
                    if let period, let match = period.models.first(where: { $0.name == model.name }) {
                        let updatedContext = ModelInspectionContext(
                            range: period.range, unit: period.unit, date: period.date,
                            clipRange: period.clipRange, agent: period.agent)
                        inspection = .model(match, context: updatedContext)
                    } else {
                        inspection = nil
                    }
                } else {
                    let matches =
                        main.models.first { $0.name == model.name }
                        ?? main.modelDistribution(byCost: ranksByCost(main)).donut.first { $0.name == model.name }
                    inspection = matches.map { .model($0, context: nil) }
                }
            case .period(let live):
                let effectiveClip = live.clipRange != nil ? main.range : nil
                let liveTarget = PeriodTarget(
                    date: live.date, unit: live.unit, clipRange: effectiveClip, agent: live.agent)
                if liveTarget == capturedPeriodTarget {
                    inspection = refreshedPeriod.map(Inspection.period)
                } else {
                    inspection = DashboardProjector.inspectPeriod(
                        payload: raw, bucketDate: live.date, unit: live.unit, filter: filter,
                        clipRange: effectiveClip, agentOverride: live.agent, now: now
                    ).map(Inspection.period)
                }
            case nil: break
            }
            var compact = filter
            compact.timeRange = popRange
            compact.sessionSearch = nil
            if compact == filter {
                popSnapshot = main
                return
            }
            let pop = await Task.detached(priority: .userInitiated) { [compact] in
                DashboardProjector.project(payload: raw, filter: compact, now: now)
            }.value
            guard stamp == projectionGeneration else { return }
            popSnapshot = pop
        }
    }
    var menuText: String {
        MenuBarLabelFormatter.format(style: prefs.menuLabel, snapshot: popSnapshot,
                                     costVisible: popSnapshot.map { costs($0) } ?? false, locale: effectiveLocale)
    }
    func engine(locale: Locale) -> String {
        switch cli {
        case .ready(let command, let version):
            locale.format(command.isBundled ? "Built-in ccusage v%@" : "ccusage v%@ (dev)", version)
        case .missing: locale.text("Engine unavailable")
        case .error: locale.text("Connection failed")
        case nil: locale.text("Detecting ccusage…")
        }
    }
}
func percent(_ value: Double?) -> String { value.map { "\(Int($0.rounded()))%" } ?? "—" }
