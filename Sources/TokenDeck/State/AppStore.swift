import AppKit
import SwiftUI
import TokenDeckCore

enum SectionPage: String, CaseIterable {
    case overview = "Overview"
    case trends = "Trends"
    case models = "Models"
    case sessions = "Sessions"
    case settings = "Settings"
    func title(locale: Locale) -> String { L10n.string(rawValue, locale: locale) }
}
enum Inspection {
    case model(ModelSummary)
    case record(RecordRow)
}
enum ExecutableChoice: String, CaseIterable, Codable {
    case bundled = "Built-in (ccusage)"
    case auto = "Auto-detect (ccusage)"
    case custom = "Custom Path"
    case bunx = "bunx ccusage"
    case npx = "npx -y ccusage"
}
enum Appearance: String, CaseIterable, Codable {
    case system = "System"
    case light = "Light"
    case dark = "Dark"
    var scheme: ColorScheme? {
        switch self {
        case .system: nil
        case .light: .light
        case .dark: .dark
        }
    }
}
struct Preferences: Codable, Equatable {
    var executable: ExecutableChoice = .bundled, path = "", interval = 60, offline = true, cost: CostMode = .auto
    var menuLabel: MenuBarLabelStyle = .todayCost, showMenu = true, hideDock = false,
        appearance: Appearance = .system, budget = 30.0
    var language: AppLanguage = .system
    init() {}
    init(from decoder: Decoder) throws {
        let values = try decoder.container(keyedBy: CodingKeys.self)
        language = try values.decodeIfPresent(AppLanguage.self, forKey: .language) ?? language
        executable = try values.decodeIfPresent(ExecutableChoice.self, forKey: .executable) ?? executable
        path = try values.decodeIfPresent(String.self, forKey: .path) ?? path
        interval = try values.decodeIfPresent(Int.self, forKey: .interval) ?? interval
        offline = try values.decodeIfPresent(Bool.self, forKey: .offline) ?? offline
        cost = try values.decodeIfPresent(CostMode.self, forKey: .cost) ?? cost
        menuLabel = try values.decodeIfPresent(MenuBarLabelStyle.self, forKey: .menuLabel) ?? menuLabel
        showMenu = try values.decodeIfPresent(Bool.self, forKey: .showMenu) ?? showMenu
        hideDock = try values.decodeIfPresent(Bool.self, forKey: .hideDock) ?? hideDock
        appearance = try values.decodeIfPresent(Appearance.self, forKey: .appearance) ?? appearance
        budget = try values.decodeIfPresent(Double.self, forKey: .budget) ?? budget
    }
    var mode: CCUsageExecutableMode {
        switch executable {
        case .bundled: .bundled
        case .auto: .autoDetect
        case .custom: .customPath(path)
        case .bunx: .bunx
        case .npx: .npx
        }
    }
}
@Observable @MainActor final class AppStore {
    static let shared = AppStore()
    var prefs: Preferences {
        didSet {
            if !prefs.showMenu && prefs.hideDock { prefs.hideDock = false }
            UserDefaults.standard.set(try? JSONEncoder().encode(prefs), forKey: "preferences")
            if oldValue.showMenu != prefs.showMenu || oldValue.hideDock != prefs.hideDock {
                AppDelegate.applyPolicy(prefs)
            }
            if oldValue.interval != prefs.interval { schedule() }
            if oldValue.budget != prefs.budget { filter.dailyBudget = prefs.budget }
            if oldValue.cost != prefs.cost { filter.costMode = prefs.cost }
            if oldValue.mode != prefs.mode { configureProvider() }
            if oldValue.mode != prefs.mode || oldValue.offline != prefs.offline {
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
        get { if case .model(let model) = inspection { model.name } else { nil } }
        set { inspection = snapshot?.models.first { $0.name == newValue }.map(Inspection.model) }
    }
    var selectedRecordID: RecordRow.ID? {
        get { if case .record(let row) = inspection { row.id } else { nil } }
        set { inspection = records.first { $0.id == newValue }.map(Inspection.record) }
    }
    var isInspectorPresented: Bool {
        get { inspection != nil }
        set { if !newValue { inspection = nil } }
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
        case .missing: return "ccusage CLI not found"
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
            UserDefaults.standard.data(forKey: "preferences").flatMap {
                try? JSONDecoder().decode(Preferences.self, from: $0)
            } ?? Preferences()
        if !p.showMenu { p.hideDock = false }
        prefs = p
        let provider = CCUsageCLIProvider(mode: p.mode, allowPackageRunners: true, pricingStore: pricingStore)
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
            lastUpdated = entry.payload.fetchedAt
            project()
        }
        if let catalog = await pricingStore.load() { applyPricing(catalog) }
        ready = true
        watcher = LogDirectoryWatcher { [weak self] in Task { @MainActor in self?.refresh() } }
        schedule()
        refresh()
    }
    private func applyPricing(_ catalog: PricingCatalog) {
        pricingSyncedAt = catalog.syncedAt
        pricingModelCount = catalog.modelCount
        hasAllPricingSources = !catalog.litellmEntries.isEmpty && !catalog.modelsDevEntries.isEmpty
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
                applyPricing(result.catalog)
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
        provider = CCUsageCLIProvider(mode: prefs.mode, allowPackageRunners: true, pricingStore: pricingStore)
        coordinator = RefreshCoordinator(provider: provider)
        inFlight = nil
        cli = nil
    }
    func retry() {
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
                banner = "ccusage CLI not found"
                bannerDetail = nil
                return
            case .error(_, let diagnostic):
                banner = "Connection failed"
                bannerDetail = diagnostic.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ? nil : diagnostic
                return
            case .ready: break
            }
            let outcome = await coordinator.refresh(options: options)
            guard generation == refreshGeneration else { return }
            switch outcome.result {
            case .success(let incoming):
                let payload = incoming.retainingFailedReports(from: raw)
                raw = payload
                if pricingSyncedAt == nil || !hasAllPricingSources, !attemptedAutoPricingSync, !refreshingPricing,
                   prefs.cost != .hide, filter.costMode != .hide, !payload.unified.pricingStatus.missing.isEmpty {
                    refreshPricingCatalog(silent: true)
                }
                lastUpdated = payload.fetchedAt
                banner = payload.warnings.isEmpty ? nil : "Some reports could not be refreshed"
                bannerDetail = payload.warnings.isEmpty ? nil : payload.warnings.joined(separator: "\n")
                project()
                if manualToast { notify("Usage refreshed via ccusage") }
                do { try await cache.write(payload, generation: generation) } catch {
                    if generation == refreshGeneration {
                        banner = "Could not save the usage cache"
                        bannerDetail = error.localizedDescription
                    }
                }
            case .failure(let error):
                if error as? CCUsageError == .notInstalled { cli = .missing }
                switch error as? CCUsageError {
                case .notInstalled:
                    banner = "ccusage CLI not found"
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
        let sessionSort = [recordOrder]
        projection = Task {
            await Task.yield()
            guard !Task.isCancelled else { return }
            let now = Date()
            let (main, rows, todayCost) = await Task.detached(priority: .userInitiated) {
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
                let rows = RecordRow.rows(showProjects ? main.projects : main.sessions)
                // Core already orders records by last activity. Avoid sorting at launch.
                if sessionSort == [KeyPathComparator(\RecordRow.record.lastActive, order: .reverse)] {
                    return (main, rows, todayCost)
                }
                return (main, rows.sorted(using: sessionSort), todayCost)
            }.value
            guard stamp == projectionGeneration else { return }
            records = rows
            snapshot = main
            globalTodayCost = todayCost
            globalTodayDate = DashboardProjector.calendar().startOfDay(for: now)
            switch inspection {
            case .record(let row): inspection = rows.first { $0.id == row.id }.map(Inspection.record)
            case .model(let model):
                let matches =
                    main.models.first { $0.name == model.name }
                    ?? main.modelDistribution(byCost: ranksByCost(main)).donut.first { $0.name == model.name }
                inspection = matches.map(Inspection.model)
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
        switch prefs.menuLabel {
        case .iconOnly: return ""
        case .todayCost:
            guard let popSnapshot else { return "" }
            guard filter.costMode != .hide, popSnapshot.costVisible else {
                return TDFormat.tokens(popSnapshot.popover.today.totalTokens)
            }
            return effectiveLocale.money(popSnapshot.popover.today.cost)
        }
    }
    func engine(locale: Locale) -> String {
        switch cli {
        case .ready(let cmd, let v):
            if cmd.isBundled { return locale.format("Built-in ccusage v%@", v) }
            let label = "\(cmd.isPackageRunner ? cmd.displayName : "ccusage") v\(v)"
            return prefs.executable == .bundled ? locale.format("%@ (fallback)", label) : label
        case .missing: return locale.text("Not installed")
        case .error: return locale.text("Connection failed")
        case nil: return raw?.cliVersion ?? locale.text("Detecting ccusage…")
        }
    }
}
func percent(_ value: Double?) -> String { value.map { "\(Int($0.rounded()))%" } ?? "—" }
