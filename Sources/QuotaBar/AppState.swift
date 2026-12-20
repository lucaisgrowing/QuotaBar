import AppKit
import Foundation
import Observation
import QuotaBarCore

@MainActor
@Observable
final class AppState {
    var accounts: [Account] = []
    var selectedProvider: ProviderKind? = nil
    var isRefreshing: Bool = false {
        didSet { updateMenuBarIcon() }
    }
    var refreshingAccountIDs: Set<UUID> = []
    var refreshIntervalMinutes: Int = 15
    var clockTick: Date = .now
    var menuBarIconImage: NSImage = MenuBarIconRenderer.renderTemplateIcon(fillFraction: 0.72)
    var notifyOnReset: Bool {
        didSet {
            UserDefaults.standard.set(notifyOnReset, forKey: "notifyOnReset")
            if notifyOnReset {
                NotificationManager.shared.requestAuthorizationIfNeeded()
            }
            NotificationManager.shared.syncResetReminders(for: accounts, enabled: notifyOnReset)
        }
    }
    var launchAtLogin: Bool = false
    var showMenuBarText: Bool {
        didSet {
            UserDefaults.standard.set(showMenuBarText, forKey: "showMenuBarText")
            updateMenuBarIcon()
        }
    }
    var showRemainingPercent: Bool {
        didSet {
            UserDefaults.standard.set(showRemainingPercent, forKey: "showRemainingPercent")
        }
    }
    var proxyURL: String {
        didSet {
            UserDefaults.standard.set(proxyURL, forKey: "proxyURL")
            ProcessRunner.globalProxyURL = proxyURL
        }
    }
    var autoDiscoverLocalLogins: Bool {
        didSet {
            UserDefaults.standard.set(autoDiscoverLocalLogins, forKey: "autoDiscoverLocalLogins")
            if autoDiscoverLocalLogins {
                Task { await discoverLocalLogins() }
            }
        }
    }
    var lastDiscoveryStatus: String?

    private var dismissedAutoDiscoverKeys: Set<String> {
        didSet {
            UserDefaults.standard.set(Array(dismissedAutoDiscoverKeys), forKey: "dismissedAutoDiscoverKeys")
        }
    }

    private let store: AccountStore
    private let registry: AdapterRegistry
    private var backgroundTask: Task<Void, Never>?
    private var clockTask: Task<Void, Never>?

    init(
        store: AccountStore = AccountStore(),
        registry: AdapterRegistry = AdapterRegistry()
    ) {
        self.store = store
        self.registry = registry
        self.notifyOnReset = UserDefaults.standard.object(forKey: "notifyOnReset") as? Bool ?? true
        // Default to compact icon-only mode so it fits cleanly on notched MacBook menu bars
        self.showMenuBarText = UserDefaults.standard.object(forKey: "showMenuBarText") as? Bool ?? false
        // Default to "剩余 %" (battery-style, matches Antigravity official UI)
        self.showRemainingPercent = UserDefaults.standard.object(forKey: "showRemainingPercent") as? Bool ?? true
        let savedProxy = UserDefaults.standard.string(forKey: "proxyURL") ?? ""
        self.proxyURL = savedProxy
        ProcessRunner.globalProxyURL = savedProxy
        self.autoDiscoverLocalLogins = UserDefaults.standard.object(forKey: "autoDiscoverLocalLogins") as? Bool ?? true
        self.dismissedAutoDiscoverKeys = Set(UserDefaults.standard.stringArray(forKey: "dismissedAutoDiscoverKeys") ?? [])
        self.launchAtLogin = LaunchAtLoginManager.shared.isEnabled
        loadAccounts()
        updateMenuBarIcon()
        if notifyOnReset {
            NotificationManager.shared.requestAuthorizationIfNeeded()
            NotificationManager.shared.syncResetReminders(for: accounts, enabled: true)
        }
        startClockLoop()
        startAutoRefreshLoop()
        if autoDiscoverLocalLogins {
            Task { await discoverLocalLogins() }
        }
    }

    func updateMenuBarIcon() {
        let now = clockTick
        menuBarIconImage = MenuBarIconRenderer.renderTemplateIcon(
            fillFraction: menuBarFillFraction(at: now),
            isRefreshing: isRefreshing,
            isExhausted: isAllExhausted(at: now)
        )
    }

    func setLaunchAtLogin(_ enabled: Bool) {
        if LaunchAtLoginManager.shared.setEnabled(enabled) {
            launchAtLogin = LaunchAtLoginManager.shared.isEnabled
        } else {
            launchAtLogin = LaunchAtLoginManager.shared.isEnabled
        }
    }

    var filteredAccounts: [Account] {
        let base = selectedProvider == nil
            ? accounts
            : accounts.filter { $0.provider == selectedProvider }

        // Sort available accounts first, then by lowest peak usage, then soonest reset
        return base.sorted { lhs, rhs in
            let lAvail = lhs.isAvailable()
            let rAvail = rhs.isAvailable()
            if lAvail != rAvail { return lAvail }

            let lPeak = lhs.peakUsedPercent ?? 0
            let rPeak = rhs.peakUsedPercent ?? 0
            if abs(lPeak - rPeak) > 0.1 { return lPeak < rPeak }

            return lhs.label.localizedCaseInsensitiveCompare(rhs.label) == .orderedAscending
        }
    }

    var menuBarIconName: String {
        if isRefreshing { return "arrow.triangle.2.circlepath" }
        if accounts.isEmpty { return "gauge.with.dots.needle.33percent" }
        let anyAvailable = accounts.contains { $0.isEnabled && $0.isAvailable() }
        return anyAvailable ? "gauge.with.dots.needle.67percent" : "clock.badge.exclamationmark"
    }

    func menuBarFillFraction(at now: Date) -> Double {
        let enabled = accounts.filter(\.isEnabled)
        guard !enabled.isEmpty else { return 0.72 }
        let availableCount = enabled.filter { $0.isAvailable(at: now) }.count
        return Double(availableCount) / Double(enabled.count)
    }

    func isAllExhausted(at now: Date) -> Bool {
        let enabled = accounts.filter(\.isEnabled)
        guard !enabled.isEmpty else { return false }
        return enabled.allSatisfy { !$0.isAvailable(at: now) }
    }

    func menuBarBadgeText(at now: Date) -> String? {
        guard showMenuBarText else { return nil }
        let enabled = accounts.filter(\.isEnabled)
        guard !enabled.isEmpty else { return nil }

        let availableCount = enabled.filter { $0.isAvailable(at: now) }.count
        if availableCount == 0,
           let soonest = enabled.compactMap({ $0.nextResetAt(relativeTo: now) }).min() {
            let bucket = QuotaBucket(modelGroup: "", windowType: .fiveHour, resetAt: soonest)
            return bucket.countdownText(relativeTo: now)
        }
        return "\(availableCount)/\(enabled.count)"
    }

    func loadAccounts() {
        do {
            var loaded = try store.load()
            // Clean up any stale internal `tab_*` helper buckets cached by older builds
            var didClean = false
            for i in loaded.indices where loaded[i].provider == .antigravity {
                let filtered = loaded[i].buckets.filter { !$0.modelGroup.lowercased().hasPrefix("tab_") }
                if filtered.count != loaded[i].buckets.count {
                    loaded[i].buckets = filtered
                    didClean = true
                }
            }
            accounts = loaded
            if didClean {
                try? store.save(accounts)
            }
        } catch {
            accounts = []
        }
    }

    func saveAccounts() {
        try? store.save(accounts)
        updateMenuBarIcon()
        NotificationManager.shared.syncResetReminders(for: accounts, enabled: notifyOnReset)
    }

    func addAccount(_ account: Account) {
        accounts.append(account)
        saveAccounts()
    }

    func updateAccount(_ account: Account) {
        if let idx = accounts.firstIndex(where: { $0.id == account.id }) {
            accounts[idx] = account
            saveAccounts()
        }
    }

    func deleteAccount(_ account: Account) {
        if let key = LocalAccountDiscoverer.identityKey(for: account) {
            dismissedAutoDiscoverKeys.insert(key)
        }
        LocalAccountDiscoverer.removeSnapshotDirectoryIfManaged(profilePath: account.profilePath)
        accounts.removeAll { $0.id == account.id }
        saveAccounts()
    }

    @discardableResult
    func discoverLocalLogins(ignoreDismissed: Bool = false, triggerRefreshForNew: Bool = true) async -> DiscoveryReconcileResult {
        if ignoreDismissed {
            dismissedAutoDiscoverKeys.removeAll()
        }
        let discovered = await Task.detached(priority: .utility) {
            LocalAccountDiscoverer.scan()
        }.value

        let result = LocalAccountDiscoverer.reconcile(
            discovered: discovered,
            into: accounts,
            dismissedKeys: dismissedAutoDiscoverKeys
        )

        if result.accounts != accounts {
            accounts = result.accounts
            saveAccounts()
        }

        if ignoreDismissed {
            if result.discoveredCount == 0 {
                lastDiscoveryStatus = "未发现本机官方订阅登录"
            } else if !result.addedAccountIDs.isEmpty {
                lastDiscoveryStatus = "发现 \(result.discoveredCount) 个登录，已新增 \(result.addedAccountIDs.count) 个账号"
            } else {
                lastDiscoveryStatus = "发现 \(result.discoveredCount) 个登录，已全部同步快照"
            }
        }

        if triggerRefreshForNew && !result.addedAccountIDs.isEmpty {
            for id in result.addedAccountIDs {
                await refreshAccount(id)
            }
        }

        return result
    }

    func applyPastedText(_ text: String, to accountID: UUID) -> Int {
        let parsed = TextQuotaParser.parse(text)
        guard !parsed.isEmpty,
              let idx = accounts.firstIndex(where: { $0.id == accountID }) else {
            return 0
        }
        accounts[idx].buckets = parsed
        accounts[idx].lastSyncedAt = .now
        accounts[idx].lastError = nil
        accounts[idx].lastSource = .paste
        saveAccounts()
        return parsed.count
    }

    func setManualUnlockTimers(for accountID: UUID, fiveHourUnlockAt: Date?, weeklyUnlockAt: Date?) {
        guard let idx = accounts.firstIndex(where: { $0.id == accountID }) else { return }
        var buckets: [QuotaBucket] = []
        if let fiveHourUnlockAt {
            buckets.append(QuotaBucket(
                id: "manual-5h",
                modelGroup: accounts[idx].provider.displayName,
                windowType: .fiveHour,
                usedPercent: 100,
                resetAt: fiveHourUnlockAt
            ))
        }
        if let weeklyUnlockAt {
            buckets.append(QuotaBucket(
                id: "manual-weekly",
                modelGroup: accounts[idx].provider.displayName,
                windowType: .weekly,
                usedPercent: 100,
                resetAt: weeklyUnlockAt
            ))
        }
        accounts[idx].buckets = buckets
        accounts[idx].lastSyncedAt = .now
        accounts[idx].lastError = nil
        accounts[idx].lastSource = .manual
        saveAccounts()
    }

    /// Returns the soonest upcoming unlock across rate-limited buckets (prioritizing actually exhausted buckets).
    func nextUnlockSummary(at now: Date) -> (account: Account, bucket: QuotaBucket)? {
        var bestExhausted: (Account, QuotaBucket, Date)?
        var bestAny: (Account, QuotaBucket, Date)?

        for account in accounts where account.isEnabled {
            for bucket in account.buckets {
                guard let resetAt = bucket.resetAt, resetAt > now else { continue }
                if bucket.isExhausted {
                    if bestExhausted == nil || resetAt < bestExhausted!.2 {
                        bestExhausted = (account, bucket, resetAt)
                    }
                } else if (bucket.usedPercent ?? 0) > 0 {
                    if bestAny == nil || resetAt < bestAny!.2 {
                        bestAny = (account, bucket, resetAt)
                    }
                }
            }
        }
        return (bestExhausted ?? bestAny).map { ($0.0, $0.1) }
    }

    func refreshAll() async {
        guard !isRefreshing else { return }
        isRefreshing = true
        defer { isRefreshing = false }

        if autoDiscoverLocalLogins {
            _ = await discoverLocalLogins(triggerRefreshForNew: false)
        }

        let targets = accounts.filter(\.isEnabled)
        await withTaskGroup(of: Void.self) { group in
            for account in targets {
                group.addTask { [weak self] in
                    await self?.refreshAccount(account.id)
                }
            }
        }
    }

    func refreshAccount(_ accountID: UUID) async {
        guard let idx = accounts.firstIndex(where: { $0.id == accountID }) else { return }
        let account = accounts[idx]
        guard let adapter = registry.adapter(for: account.provider) else { return }

        refreshingAccountIDs.insert(accountID)
        defer { refreshingAccountIDs.remove(accountID) }

        do {
            let wasAvailable = account.isAvailable()
            let result = try await adapter.fetchQuota(for: account)
            if let currentIdx = accounts.firstIndex(where: { $0.id == accountID }) {
                accounts[currentIdx].buckets = result.buckets
                accounts[currentIdx].lastSyncedAt = .now
                accounts[currentIdx].lastError = nil
                accounts[currentIdx].lastSource = result.source
                saveAccounts()
                if notifyOnReset && !wasAvailable && accounts[currentIdx].isAvailable() {
                    NotificationManager.shared.notifyBecameAvailable(account: accounts[currentIdx])
                }
            }
        } catch {
            if let currentIdx = accounts.firstIndex(where: { $0.id == accountID }) {
                accounts[currentIdx].lastError = error.localizedDescription
                saveAccounts()
            }
        }
    }

    private func startClockLoop() {
        clockTask?.cancel()
        clockTask = Task { [weak self] in
            while !Task.isCancelled {
                try? await Task.sleep(for: .seconds(60))
                guard !Task.isCancelled else { break }
                self?.clockTick = .now
                self?.updateMenuBarIcon()
                if self?.autoDiscoverLocalLogins == true {
                    _ = await self?.discoverLocalLogins()
                }
            }
        }
    }

    private func startAutoRefreshLoop() {
        backgroundTask?.cancel()
        backgroundTask = Task { [weak self] in
            while !Task.isCancelled {
                let interval = max(5, self?.refreshIntervalMinutes ?? 15)
                try? await Task.sleep(for: .seconds(interval * 60))
                guard !Task.isCancelled else { break }
                await self?.refreshAll()
            }
        }
    }
}
