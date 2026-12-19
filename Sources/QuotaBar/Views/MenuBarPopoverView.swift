import SwiftUI
import QuotaBarCore

struct MenuBarPopoverView: View {
    @Bindable var appState: AppState
    @State private var showingAddSheet = false
    @State private var editingAccount: Account? = nil
    @State private var pastingAccount: Account? = nil
    @State private var timerAccount: Account? = nil

    var body: some View {
        VStack(spacing: 0) {
            headerBar
            Divider()
            providerFilterBar
            Divider()

            TimelineView(.periodic(from: .now, by: 30)) { context in
                VStack(spacing: 0) {
                    if let next = appState.nextUnlockSummary(at: context.date) {
                        nextUnlockBanner(account: next.account, bucket: next.bucket, now: context.date)
                        Divider()
                    }

                    if appState.filteredAccounts.isEmpty {
                        emptyStateView
                    } else {
                        ScrollView {
                            LazyVStack(spacing: 10) {
                                ForEach(appState.filteredAccounts) { account in
                                    AccountCardView(
                                        account: account,
                                        now: context.date,
                                        isRefreshing: appState.refreshingAccountIDs.contains(account.id),
                                        onRefresh: {
                                            Task { await appState.refreshAccount(account.id) }
                                        },
                                        onSetTimer: {
                                            timerAccount = account
                                        },
                                        onPaste: {
                                            pastingAccount = account
                                        },
                                        onEdit: {
                                            editingAccount = account
                                        },
                                        onDelete: {
                                            appState.deleteAccount(account)
                                        }
                                    )
                                }
                            }
                            .padding(12)
                        }
                        .frame(maxHeight: 400)
                    }
                }
            }

            Divider()
            footerBar
        }
        .frame(width: 390)
        .sheet(isPresented: $showingAddSheet) {
            AccountFormView(existing: nil) { newAccount in
                appState.addAccount(newAccount)
            }
        }
        .sheet(item: $editingAccount) { account in
            AccountFormView(existing: account) { updated in
                appState.updateAccount(updated)
            }
        }
        .sheet(item: $pastingAccount) { account in
            PasteQuotaView(account: account) { text in
                appState.applyPastedText(text, to: account.id)
            }
        }
        .sheet(item: $timerAccount) { account in
            QuickUnlockTimerView(account: account) { fiveH, weekly in
                appState.setManualUnlockTimers(for: account.id, fiveHourUnlockAt: fiveH, weeklyUnlockAt: weekly)
            }
        }
    }

    private func nextUnlockBanner(account: Account, bucket: QuotaBucket, now: Date) -> some View {
        HStack(spacing: 8) {
            Image(systemName: "bell.badge.clock")
                .foregroundStyle(.orange)
                .font(.caption)
            Text("下次解锁: \(account.label) (\(bucket.windowType.shortLabel))")
                .font(.caption.weight(.medium))
                .lineLimit(1)
            Spacer()
            Text("\(bucket.unlockClockText(relativeTo: now)) · \(bucket.countdownText(relativeTo: now))")
                .font(.caption.monospacedDigit().weight(.semibold))
                .foregroundStyle(.orange)
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 7)
        .background(Color.orange.opacity(0.08))
    }

    private var headerBar: some View {
        HStack {
            HStack(spacing: 7) {
                QuotaBarBrandIcon(size: 22)
                Text("QuotaBar")
                    .font(.headline)
            }

            Spacer()

            Button {
                Task { await appState.refreshAll() }
            } label: {
                if appState.isRefreshing {
                    ProgressView()
                        .controlSize(.small)
                } else {
                    Image(systemName: "arrow.clockwise")
                }
            }
            .buttonStyle(.borderless)
            .help("Refresh all accounts")
            .disabled(appState.isRefreshing)

            Button {
                showingAddSheet = true
            } label: {
                Image(systemName: "plus.circle.fill")
            }
            .buttonStyle(.borderless)
            .help("Add account")
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 10)
    }

    private var providerFilterBar: some View {
        HStack(spacing: 6) {
            FilterPill(title: "All", isSelected: appState.selectedProvider == nil) {
                appState.selectedProvider = nil
            }
            ForEach(ProviderKind.allCases) { provider in
                FilterPill(
                    title: provider.displayName,
                    isSelected: appState.selectedProvider == provider
                ) {
                    appState.selectedProvider = provider
                }
            }
            Spacer()
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 8)
    }

    private var emptyStateView: some View {
        VStack(spacing: 10) {
            Image(systemName: "tray")
                .font(.system(size: 28))
                .foregroundStyle(.secondary)
            Text("No accounts tracked yet")
                .font(.subheadline.weight(.medium))
            Text("Add your Antigravity, Claude, or OpenAI accounts to monitor 5-hour and weekly reset timers.")
                .font(.caption)
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.center)
                .padding(.horizontal, 24)
            Button("Add Account") {
                showingAddSheet = true
            }
            .buttonStyle(.borderedProminent)
            .controlSize(.small)
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 36)
    }

    private var footerBar: some View {
        HStack(spacing: 10) {
            Text("\(appState.accounts.count) account(s)")
                .font(.caption)
                .foregroundStyle(.secondary)

            Spacer()

            Menu {
                Toggle("Notify on Reset", isOn: $appState.notifyOnReset)
                if LaunchAtLoginManager.shared.isSupported {
                    Toggle("Launch at Login", isOn: Binding(
                        get: { appState.launchAtLogin },
                        set: { appState.setLaunchAtLogin($0) }
                    ))
                }
                Divider()
                Button("Quit QuotaBar") {
                    NSApplication.shared.terminate(nil)
                }
            } label: {
                Image(systemName: "gearshape")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
            .menuStyle(.borderlessButton)
            .fixedSize()
            .help("Settings & Quit")
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 8)
    }
}

private struct FilterPill: View {
    let title: String
    let isSelected: Bool
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            Text(title)
                .font(.caption.weight(isSelected ? .semibold : .regular))
                .padding(.horizontal, 8)
                .padding(.vertical, 4)
                .background(
                    Capsule()
                        .fill(isSelected ? Color.accentColor.opacity(0.18) : Color.secondary.opacity(0.1))
                )
                .foregroundStyle(isSelected ? Color.accentColor : Color.primary)
        }
        .buttonStyle(.plain)
    }
}

private struct AccountCardView: View {
    let account: Account
    let now: Date
    let isRefreshing: Bool
    let onRefresh: () -> Void
    let onSetTimer: () -> Void
    let onPaste: () -> Void
    let onEdit: () -> Void
    let onDelete: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(alignment: .center, spacing: 8) {
                ProviderBadgeIcon(provider: account.provider, size: 26)

                VStack(alignment: .leading, spacing: 1) {
                    HStack(spacing: 6) {
                        Text(account.label)
                            .font(.subheadline.weight(.semibold))
                            .lineLimit(1)
                        if !account.plan.isEmpty {
                            Text(account.plan)
                                .font(.caption2)
                                .padding(.horizontal, 5)
                                .padding(.vertical, 1)
                                .background(Capsule().fill(Color.secondary.opacity(0.14)))
                                .foregroundStyle(.secondary)
                        }
                    }
                    if !account.email.isEmpty {
                        Text(account.email)
                            .font(.caption2)
                            .foregroundStyle(.secondary)
                            .lineLimit(1)
                    }
                }

                Spacer()

                statusDot

                Button(action: onSetTimer) {
                    Image(systemName: "clock.badge.plus")
                        .font(.caption)
                }
                .buttonStyle(.borderless)
                .help("设置 5小时/周限额解锁时间")

                Button(action: onRefresh) {
                    if isRefreshing {
                        ProgressView().controlSize(.mini)
                    } else {
                        Image(systemName: "arrow.clockwise")
                            .font(.caption)
                    }
                }
                .buttonStyle(.borderless)
                .help("自动同步限额")

                Menu {
                    Button("设置 5h / 周解锁时间…", action: onSetTimer)
                    Button("粘贴 CLI / 报错文本解析…", action: onPaste)
                    Button("编辑账号…", action: onEdit)
                    Divider()
                    Button("删除", role: .destructive, action: onDelete)
                } label: {
                    Image(systemName: "ellipsis.circle")
                        .font(.caption)
                }
                .menuStyle(.borderlessButton)
                .frame(width: 18)
            }

            if account.buckets.isEmpty {
                Text("No quota data yet — click refresh or paste CLI output.")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            } else {
                VStack(spacing: 6) {
                    ForEach(account.buckets) { bucket in
                        QuotaBucketRow(bucket: bucket, now: now)
                    }
                }
            }

            if let err = account.lastError, !err.isEmpty {
                Text(err)
                    .font(.caption2)
                    .foregroundStyle(.orange)
                    .lineLimit(2)
            }

            if let synced = account.lastSyncedAt {
                Text("Updated \(synced.formatted(.relative(presentation: .named))) via \(account.lastSource.rawValue)")
                    .font(.caption2)
                    .foregroundStyle(.tertiary)
            }
        }
        .padding(10)
        .background(
            RoundedRectangle(cornerRadius: 10)
                .fill(Color(nsColor: .controlBackgroundColor))
        )
        .overlay(
            RoundedRectangle(cornerRadius: 10)
                .stroke(Color.primary.opacity(0.08), lineWidth: 1)
        )
    }

    private var statusDot: some View {
        Circle()
            .fill(account.isAvailable(at: now) ? Color.green : Color.red)
            .frame(width: 7, height: 7)
            .help(account.isAvailable(at: now) ? "Available" : "Rate-limited")
    }

    private var providerColor: Color {
        switch account.provider {
        case .antigravity: return .blue
        case .claude: return .orange
        case .openai: return .green
        }
    }
}

private struct QuotaBucketRow: View {
    let bucket: QuotaBucket
    let now: Date

    var body: some View {
        VStack(alignment: .leading, spacing: 3) {
            HStack {
                Text("\(bucket.modelGroup) · \(bucket.windowType.shortLabel)")
                    .font(.caption.weight(.medium))
                Spacer()
                if let used = bucket.usedPercent {
                    Text("\(Int(used.rounded()))% used")
                        .font(.caption2.monospacedDigit())
                        .foregroundStyle(barColor(for: used))
                }
                if bucket.resetAt != nil {
                    Text("\(bucket.unlockClockText(relativeTo: now)) 解锁 · \(bucket.countdownText(relativeTo: now))")
                        .font(.caption2.monospacedDigit())
                        .foregroundStyle(.secondary)
                }
            }

            if let used = bucket.usedPercent {
                GeometryReader { geo in
                    ZStack(alignment: .leading) {
                        Capsule()
                            .fill(Color.secondary.opacity(0.16))
                        Capsule()
                            .fill(barColor(for: used))
                            .frame(width: max(4, geo.size.width * CGFloat(used / 100.0)))
                    }
                }
                .frame(height: 5)
            }
        }
    }

    private func barColor(for used: Double) -> Color {
        if used >= 90 { return .red }
        if used >= 75 { return .orange }
        return .accentColor
    }
}
