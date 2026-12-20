import SwiftUI
import QuotaBarCore

private enum ActivePage {
    case main
    case settings
    case accountForm(Account?)
    case quickTimer(Account)
    case pasteQuota(Account)
}

struct MenuBarPopoverView: View {
    @Bindable var appState: AppState
    @State private var activePage: ActivePage = .main

    var body: some View {
        TimelineView(.periodic(from: .now, by: 30)) { context in
            let allExhausted = appState.isAllExhausted(at: context.date)
            LiquidGlassShell(aurora: allExhausted ? .warningAmber : .activeEmerald, cornerRadius: LG.radiusShell) {
                VStack(spacing: 0) {
                    switch activePage {
                    case .main:
                        mainPage(now: context.date)
                    case .settings:
                        settingsPage
                    case .accountForm(let existing):
                        AccountFormView(
                            existing: existing,
                            onCancel: { goMain() },
                            onSave: { account, launchLogin in
                                if existing == nil {
                                    appState.addAccount(account)
                                } else {
                                    appState.updateAccount(account)
                                }
                                goMain()
                                if launchLogin {
                                    ProfileLoginHelper.launchLoginInTerminal(for: account)
                                }
                            }
                        )
                    case .quickTimer(let account):
                        QuickUnlockTimerView(
                            account: account,
                            onCancel: { goMain() },
                            onSave: { fiveH, weekly in
                                appState.setManualUnlockTimers(
                                    for: account.id,
                                    fiveHourUnlockAt: fiveH,
                                    weeklyUnlockAt: weekly
                                )
                                goMain()
                            }
                        )
                    case .pasteQuota(let account):
                        PasteQuotaView(
                            account: account,
                            onCancel: { goMain() },
                            onApply: { text in
                                appState.applyPastedText(text, to: account.id)
                            }
                        )
                    }
                }
            }
        }
        .frame(width: 392)
    }

    private func goMain() {
        withAnimation(.easeOut(duration: 0.16)) {
            activePage = .main
        }
    }

    // MARK: - Main Page

    private func mainPage(now: Date) -> some View {
        VStack(spacing: 10) {
            headerBar(now: now)

            if let next = appState.nextUnlockSummary(at: now) {
                nextUnlockCard(account: next.account, bucket: next.bucket, now: now)
            }

            providerSegmentedBar

            if appState.filteredAccounts.isEmpty {
                emptyStateCard
            } else {
                ScrollView(.vertical, showsIndicators: false) {
                    LazyVStack(spacing: 8) {
                        ForEach(appState.filteredAccounts) { account in
                            AccountCardView(
                                account: account,
                                now: now,
                                showRemaining: appState.showRemainingPercent,
                                isRefreshing: appState.refreshingAccountIDs.contains(account.id),
                                onRefresh: {
                                    Task { await appState.refreshAccount(account.id) }
                                },
                                onSetTimer: {
                                    withAnimation(.easeOut(duration: 0.16)) {
                                        activePage = .quickTimer(account)
                                    }
                                },
                                onPaste: {
                                    withAnimation(.easeOut(duration: 0.16)) {
                                        activePage = .pasteQuota(account)
                                    }
                                },
                                onEdit: {
                                    withAnimation(.easeOut(duration: 0.16)) {
                                        activePage = .accountForm(account)
                                    }
                                },
                                onDelete: {
                                    appState.deleteAccount(account)
                                }
                            )
                        }
                    }
                    .padding(.bottom, 2)
                }
                .frame(maxHeight: 380)
            }

            footerBar
        }
        .padding(14)
    }

    private func headerBar(now: Date) -> some View {
        let enabled = appState.accounts.filter(\.isEnabled)
        let available = enabled.filter { $0.isAvailable(at: now) }.count

        return HStack(spacing: 8) {
            QuotaBarBrandIcon(size: 28)

            VStack(alignment: .leading, spacing: 1) {
                Text("QuotaBar")
                    .font(.system(size: 13.5, weight: .semibold))
                    .foregroundStyle(LG.inkPrimary)
                Text(enabled.isEmpty ? "Multi-Account Reset Tracker" : "\(available)/\(enabled.count) 账号可用")
                    .font(.system(size: 10.5))
                    .foregroundStyle(LG.inkSecondary)
            }

            Spacer()

            HStack(spacing: 6) {
                headerIconButton(
                    systemName: "arrow.clockwise",
                    help: "全部刷新",
                    isSpinning: appState.isRefreshing
                ) {
                    Task { await appState.refreshAll() }
                }

                headerIconButton(systemName: "plus", help: "添加账号") {
                    withAnimation(.easeOut(duration: 0.16)) {
                        activePage = .accountForm(nil)
                    }
                }

                headerIconButton(systemName: "gearshape", help: "设置") {
                    withAnimation(.easeOut(duration: 0.16)) {
                        activePage = .settings
                    }
                }
            }
        }
    }

    private func headerIconButton(
        systemName: String,
        help: String,
        isSpinning: Bool = false,
        action: @escaping () -> Void
    ) -> some View {
        Button(action: action) {
            Group {
                if isSpinning {
                    ProgressView()
                        .controlSize(.mini)
                } else {
                    Image(systemName: systemName)
                        .font(.system(size: 11.5, weight: .medium))
                        .foregroundStyle(LG.inkPrimary)
                }
            }
            .frame(width: 26, height: 26)
            .background(
                RoundedRectangle(cornerRadius: 8, style: .continuous)
                    .fill(LG.statusPillFill)
            )
            .overlay(
                RoundedRectangle(cornerRadius: 8, style: .continuous)
                    .strokeBorder(LG.cardStroke, lineWidth: 0.75)
            )
        }
        .buttonStyle(.plain)
        .help(help)
        .disabled(isSpinning)
    }

    private func nextUnlockCard(account: Account, bucket: QuotaBucket, now: Date) -> some View {
        LGInsetCard(cornerRadius: LG.radiusMD) {
            HStack(spacing: 10) {
                ZStack {
                    Circle()
                        .fill(LG.amber.opacity(0.16))
                        .frame(width: 28, height: 28)
                    Image(systemName: "bell.badge")
                        .font(.system(size: 12, weight: .semibold))
                        .foregroundStyle(LG.amber)
                }

                VStack(alignment: .leading, spacing: 2) {
                    Text("下次解锁 · \(account.label)")
                        .font(.system(size: 11.5, weight: .semibold))
                        .foregroundStyle(LG.inkPrimary)
                        .lineLimit(1)
                    Text("\(account.provider.displayName) · \(bucket.windowType.shortLabel) 限额")
                        .font(.system(size: 10.5))
                        .foregroundStyle(LG.inkSecondary)
                }

                Spacer()

                VStack(alignment: .trailing, spacing: 2) {
                    Text(bucket.unlockClockText(relativeTo: now))
                        .font(.system(size: 13, weight: .bold).monospacedDigit())
                        .foregroundStyle(LG.amber)
                    Text("剩余 \(bucket.countdownText(relativeTo: now))")
                        .font(.system(size: 10).monospacedDigit())
                        .foregroundStyle(LG.inkSecondary)
                }
            }
        }
    }

    private var providerSegmentedBar: some View {
        HStack(spacing: 3) {
            SegmentTab(
                title: "全部",
                provider: nil,
                isSelected: appState.selectedProvider == nil
            ) {
                appState.selectedProvider = nil
            }
            ForEach(ProviderKind.allCases) { provider in
                SegmentTab(
                    title: provider.displayName,
                    provider: provider,
                    isSelected: appState.selectedProvider == provider
                ) {
                    appState.selectedProvider = provider
                }
            }
        }
        .padding(3)
        .background(
            RoundedRectangle(cornerRadius: LG.radiusSM, style: .continuous)
                .fill(LG.segmentTrackFill)
        )
        .overlay(
            RoundedRectangle(cornerRadius: LG.radiusSM, style: .continuous)
                .strokeBorder(LG.cardStroke, lineWidth: 0.75)
        )
    }

    private var emptyStateCard: some View {
        LGInsetCard(cornerRadius: LG.radiusLG) {
            VStack(spacing: 10) {
                Image(systemName: "clock.badge.checkmark")
                    .font(.system(size: 26))
                    .foregroundStyle(LG.emerald)
                Text("还没有添加账号")
                    .font(.system(size: 13, weight: .semibold))
                    .foregroundStyle(LG.inkPrimary)
                Text("添加多个 Antigravity / Claude / OpenAI 账号，统一查看 5 小时与周限额解锁时间并开启到期提醒。")
                    .font(.system(size: 11))
                    .foregroundStyle(LG.inkSecondary)
                    .multilineTextAlignment(.center)
                    .padding(.horizontal, 12)
                Button {
                    withAnimation(.easeOut(duration: 0.16)) {
                        activePage = .accountForm(nil)
                    }
                } label: {
                    Text("添加第一个账号")
                        .font(.system(size: 12, weight: .semibold))
                        .foregroundStyle(Color(red: 0.06, green: 0.06, blue: 0.06))
                        .padding(.horizontal, 14)
                        .padding(.vertical, 6)
                        .background(Capsule().fill(LG.emerald))
                }
                .buttonStyle(.plain)
            }
            .frame(maxWidth: .infinity)
            .padding(.vertical, 20)
        }
    }

    private var footerBar: some View {
        HStack {
            Text("右键菜单栏图标也可快速退出")
                .font(.system(size: 10))
                .foregroundStyle(LG.inkTertiary)
            Spacer()
            Button {
                NSApplication.shared.terminate(nil)
            } label: {
                HStack(spacing: 4) {
                    Image(systemName: "power")
                        .font(.system(size: 10, weight: .semibold))
                    Text("退出")
                        .font(.system(size: 11, weight: .semibold))
                }
                .foregroundStyle(LG.coral)
                .padding(.horizontal, 9)
                .padding(.vertical, 4)
                .background(Capsule().fill(LG.coral.opacity(0.14)))
            }
            .buttonStyle(.plain)
            .keyboardShortcut("q", modifiers: .command)
        }
        .padding(.top, 2)
    }

    // MARK: - Inline Settings Page (tokens-menubar style)

    private var settingsPage: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                Button {
                    goMain()
                } label: {
                    HStack(spacing: 4) {
                        Image(systemName: "chevron.left")
                            .font(.system(size: 11, weight: .semibold))
                        Text("返回")
                            .font(.system(size: 12, weight: .medium))
                    }
                    .foregroundStyle(LG.inkPrimary)
                    .padding(.horizontal, 8)
                    .padding(.vertical, 5)
                    .background(RoundedRectangle(cornerRadius: 8, style: .continuous).fill(LG.statusPillFill))
                }
                .buttonStyle(.plain)

                Spacer()
                Text("设置")
                    .font(.system(size: 13, weight: .semibold))
                    .foregroundStyle(LG.inkPrimary)
                Spacer()
                Color.clear.frame(width: 52, height: 1)
            }

            LGInsetCard {
                VStack(spacing: 10) {
                    Toggle(isOn: $appState.autoDiscoverLocalLogins) {
                        VStack(alignment: .leading, spacing: 2) {
                            Text("自动追踪本机官方登录")
                                .font(.system(size: 12.5, weight: .medium))
                                .foregroundStyle(LG.inkPrimary)
                            Text("自动扫描本机已安装的 CLI / Harness（agy、Claude Code、Codex、OpenCode、T3 Code 等）官方订阅并保留旧号快照")
                                .font(.system(size: 10.5))
                                .foregroundStyle(LG.inkSecondary)
                        }
                    }
                    .toggleStyle(.switch)
                    .controlSize(.small)

                    HStack(spacing: 8) {
                        Button("立即扫描本机登录") {
                            Task {
                                _ = await appState.discoverLocalLogins(ignoreDismissed: true)
                            }
                        }
                        .buttonStyle(.plain)
                        .font(.system(size: 10.5, weight: .medium))
                        .foregroundStyle(LG.inkPrimary)
                        .padding(.horizontal, 9)
                        .padding(.vertical, 4)
                        .background(Capsule().fill(Color.white.opacity(0.10)))

                        if let status = appState.lastDiscoveryStatus {
                            Text(status)
                                .font(.system(size: 10))
                                .foregroundStyle(LG.emerald)
                                .lineLimit(1)
                        }
                        Spacer()
                    }

                    Divider().overlay(LG.hairline)

                    Toggle(isOn: $appState.notifyOnReset) {
                        VStack(alignment: .leading, spacing: 2) {
                            Text("限额解锁通知")
                                .font(.system(size: 12.5, weight: .medium))
                                .foregroundStyle(LG.inkPrimary)
                            Text("5 小时或周限额重置时推送 macOS 提醒")
                                .font(.system(size: 10.5))
                                .foregroundStyle(LG.inkSecondary)
                        }
                    }
                    .toggleStyle(.switch)
                    .controlSize(.small)

                    Toggle(isOn: $appState.showRemainingPercent) {
                        VStack(alignment: .leading, spacing: 2) {
                            Text("按剩余额度显示")
                                .font(.system(size: 12.5, weight: .medium))
                                .foregroundStyle(LG.inkPrimary)
                            Text("开启显示「剩余 %」（满格可用），关闭显示「已用 %」")
                                .font(.system(size: 10.5))
                                .foregroundStyle(LG.inkSecondary)
                        }
                    }
                    .toggleStyle(.switch)
                    .controlSize(.small)

                    Divider().overlay(LG.hairline)

                    Toggle(isOn: $appState.showMenuBarText) {
                        VStack(alignment: .leading, spacing: 2) {
                            Text("菜单栏显示计数")
                                .font(.system(size: 12.5, weight: .medium))
                                .foregroundStyle(LG.inkPrimary)
                            Text("关闭后菜单栏仅显示双环图标（适合刘海屏）")
                                .font(.system(size: 10.5))
                                .foregroundStyle(LG.inkSecondary)
                        }
                    }
                    .toggleStyle(.switch)
                    .controlSize(.small)

                    Divider().overlay(LG.hairline)

                    VStack(alignment: .leading, spacing: 5) {
                        Text("CLI 代理地址（可选）")
                            .font(.system(size: 12, weight: .medium))
                            .foregroundStyle(LG.inkPrimary)
                        TextField("如 http://127.0.0.1:7890", text: $appState.proxyURL)
                            .textFieldStyle(.plain)
                            .font(.system(size: 11, design: .monospaced))
                            .foregroundStyle(LG.inkPrimary)
                            .padding(.horizontal, 8)
                            .padding(.vertical, 6)
                            .background(RoundedRectangle(cornerRadius: 7, style: .continuous).fill(Color.black.opacity(0.35)))
                            .overlay(RoundedRectangle(cornerRadius: 7, style: .continuous).strokeBorder(LG.cardStroke, lineWidth: 0.75))
                        Text("解决终端 agy/claude 报地区不支持，自动注入 HTTP_PROXY / HTTPS_PROXY")
                            .font(.system(size: 10))
                            .foregroundStyle(LG.inkTertiary)
                    }

                    if LaunchAtLoginManager.shared.isSupported {
                        Divider().overlay(LG.hairline)
                        Toggle(isOn: Binding(
                            get: { appState.launchAtLogin },
                            set: { appState.setLaunchAtLogin($0) }
                        )) {
                            VStack(alignment: .leading, spacing: 2) {
                                Text("开机自动启动")
                                    .font(.system(size: 12.5, weight: .medium))
                                    .foregroundStyle(LG.inkPrimary)
                                Text("登录 macOS 时自动驻留菜单栏")
                                    .font(.system(size: 10.5))
                                    .foregroundStyle(LG.inkSecondary)
                            }
                        }
                        .toggleStyle(.switch)
                        .controlSize(.small)
                    }
                }
            }

            LGInsetCard {
                HStack {
                    VStack(alignment: .leading, spacing: 2) {
                        Text("QuotaBar v0.2.1")
                            .font(.system(size: 12, weight: .semibold))
                            .foregroundStyle(LG.inkPrimary)
                        Text("开源多账号 AI 限额追踪 · MIT License")
                            .font(.system(size: 10.5))
                            .foregroundStyle(LG.inkSecondary)
                    }
                    Spacer()
                    Button("退出应用") {
                        NSApplication.shared.terminate(nil)
                    }
                    .buttonStyle(.plain)
                    .font(.system(size: 11, weight: .semibold))
                    .foregroundStyle(LG.coral)
                    .padding(.horizontal, 10)
                    .padding(.vertical, 5)
                    .background(Capsule().fill(LG.coral.opacity(0.15)))
                }
            }
        }
        .padding(14)
    }
}

private struct SegmentTab: View {
    let title: String
    let provider: ProviderKind?
    let isSelected: Bool
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            HStack(spacing: 4) {
                if let provider {
                    ProviderLogoView(provider: provider, size: 11.5)
                }
                Text(title)
                    .font(.system(size: 10.5, weight: isSelected ? .semibold : .medium))
                    .foregroundStyle(isSelected ? LG.inkPrimary : LG.inkSecondary)
                    .lineLimit(1)
                    .minimumScaleFactor(0.85)
            }
            .padding(.horizontal, 6)
            .padding(.vertical, 5)
            .frame(maxWidth: .infinity)
            .background(
                RoundedRectangle(cornerRadius: 7, style: .continuous)
                    .fill(isSelected ? Color.white.opacity(0.14) : Color.clear)
            )
        }
        .buttonStyle(.plain)
    }
}

private struct AccountCardView: View {
    let account: Account
    let now: Date
    let showRemaining: Bool
    let isRefreshing: Bool
    let onRefresh: () -> Void
    let onSetTimer: () -> Void
    let onPaste: () -> Void
    let onEdit: () -> Void
    let onDelete: () -> Void

    var body: some View {
        let available = account.isAvailable(at: now)
        let accent = LG.providerColor(account.provider)

        LGInsetCard(cornerRadius: LG.radiusLG) {
            VStack(alignment: .leading, spacing: 9) {
                HStack(alignment: .center, spacing: 8) {
                    Circle()
                        .fill(available ? LG.emerald : LG.coral)
                        .frame(width: 7, height: 7)
                        .shadow(color: (available ? LG.emerald : LG.coral).opacity(0.6), radius: 3)

                    VStack(alignment: .leading, spacing: 1) {
                        HStack(spacing: 6) {
                            Text(account.label)
                                .font(.system(size: 12.5, weight: .semibold))
                                .foregroundStyle(LG.inkPrimary)
                                .lineLimit(1)

                            HStack(spacing: 3.5) {
                                ProviderLogoView(provider: account.provider, size: 9.5)
                                Text(account.provider.displayName)
                                    .font(.system(size: 9.5, weight: .semibold))
                                    .foregroundStyle(accent)
                            }
                            .padding(.horizontal, 5.5)
                            .padding(.vertical, 1.5)
                            .background(Capsule().fill(accent.opacity(0.14)))

                            if !account.plan.isEmpty {
                                Text(account.plan)
                                    .font(.system(size: 9.5, weight: .medium))
                                    .foregroundStyle(LG.inkSecondary)
                                    .padding(.horizontal, 5)
                                    .padding(.vertical, 1.5)
                                    .background(Capsule().fill(Color.white.opacity(0.08)))
                            }
                        }
                        if !account.email.isEmpty {
                            Text(account.email)
                                .font(.system(size: 10))
                                .foregroundStyle(LG.inkTertiary)
                                .lineLimit(1)
                        }
                    }

                    Spacer()

                    HStack(spacing: 8) {
                        Button {
                            ProfileLoginHelper.launchLoginInTerminal(for: account)
                        } label: {
                            Image(systemName: "person.badge.key")
                                .font(.system(size: 11))
                                .foregroundStyle(LG.inkSecondary)
                        }
                        .buttonStyle(.plain)
                        .help("打开终端登录此账号")

                        Button(action: onSetTimer) {
                            Image(systemName: "timer")
                                .font(.system(size: 11))
                                .foregroundStyle(LG.inkSecondary)
                        }
                        .buttonStyle(.plain)
                        .help("手动设置 5h / 周解锁时间")

                        Button(action: onRefresh) {
                            if isRefreshing {
                                ProgressView().controlSize(.mini)
                            } else {
                                Image(systemName: "arrow.clockwise")
                                    .font(.system(size: 11))
                                    .foregroundStyle(LG.inkSecondary)
                            }
                        }
                        .buttonStyle(.plain)
                        .help("自动同步限额 JSON")

                        Menu {
                            Button("打开终端登录此账号…") {
                                ProfileLoginHelper.launchLoginInTerminal(for: account)
                            }
                            Button("设置 5h / 周解锁时间…", action: onSetTimer)
                            Button("粘贴 CLI / 报错文本解析…", action: onPaste)
                            Button("编辑账号…", action: onEdit)
                            Divider()
                            Button("删除", role: .destructive, action: onDelete)
                        } label: {
                            Image(systemName: "ellipsis")
                                .font(.system(size: 11, weight: .semibold))
                                .foregroundStyle(LG.inkSecondary)
                                .frame(width: 18, height: 18)
                        }
                        .menuStyle(.borderlessButton)
                        .fixedSize()
                    }
                }

                if account.buckets.isEmpty {
                    HStack(spacing: 8) {
                        Text("暂无限额数据")
                            .font(.system(size: 10.5))
                            .foregroundStyle(LG.inkTertiary)
                        Spacer()
                        Button("登录获取") {
                            ProfileLoginHelper.launchLoginInTerminal(for: account)
                        }
                        .buttonStyle(.plain)
                        .font(.system(size: 10.5, weight: .semibold))
                        .foregroundStyle(LG.emerald)
                        .padding(.horizontal, 8)
                        .padding(.vertical, 3)
                        .background(Capsule().fill(LG.emerald.opacity(0.14)))

                        Button("手动定时") {
                            onSetTimer()
                        }
                        .buttonStyle(.plain)
                        .font(.system(size: 10.5, weight: .medium))
                        .foregroundStyle(LG.inkSecondary)
                        .padding(.horizontal, 8)
                        .padding(.vertical, 3)
                        .background(Capsule().fill(Color.white.opacity(0.08)))
                    }
                } else {
                    VStack(spacing: 7) {
                        ForEach(account.buckets) { bucket in
                            QuotaBucketRow(
                                bucket: bucket,
                                accent: accent,
                                showRemaining: showRemaining,
                                now: now
                            )
                        }
                    }
                }

                if let err = account.lastError, !err.isEmpty {
                    Text(err)
                        .font(.system(size: 10))
                        .foregroundStyle(LG.amber)
                        .lineLimit(2)
                }
            }
        }
    }
}

private struct QuotaBucketRow: View {
    let bucket: QuotaBucket
    let accent: Color
    let showRemaining: Bool
    let now: Date

    @State private var isHovering = false

    private var modelListTooltip: String? {
        guard let raw = bucket.note?.trimmingCharacters(in: .whitespacesAndNewlines),
              !raw.isEmpty else { return nil }
        return raw.replacingOccurrences(of: "Models within this group:", with: "包含模型：")
    }

    var body: some View {
        let displayPercent: Double? = showRemaining ? bucket.remainingPercent : bucket.usedPercent
        let barTint = tintColor(usedPercent: bucket.usedPercent)

        VStack(alignment: .leading, spacing: 4) {
            HStack(alignment: .firstTextBaseline, spacing: 4) {
                Text("\(bucket.windowType.shortLabel) · \(bucket.modelGroup)")
                    .font(.system(size: 11, weight: .medium))
                    .foregroundStyle(LG.inkPrimary)

                if modelListTooltip != nil {
                    Image(systemName: "info.circle")
                        .font(.system(size: 9))
                        .foregroundStyle(isHovering ? LG.inkPrimary : LG.inkTertiary)
                }

                Spacer()

                if let pct = displayPercent {
                    Text("\(showRemaining ? "剩余" : "已用") \(Int(pct.rounded()))%")
                        .font(.system(size: 10.5, weight: .semibold).monospacedDigit())
                        .foregroundStyle(barTint)
                }

                if bucket.resetAt != nil {
                    Text("\(bucket.unlockClockText(relativeTo: now)) 解锁 · \(bucket.countdownText(relativeTo: now))")
                        .font(.system(size: 10.5).monospacedDigit())
                        .foregroundStyle(LG.inkSecondary)
                }
            }

            if let pct = displayPercent {
                GeometryReader { geo in
                    ZStack(alignment: .leading) {
                        Capsule()
                            .fill(Color.white.opacity(0.09))
                        if pct > 0.5 {
                            Capsule()
                                .fill(
                                    LinearGradient(
                                        colors: [barTint.opacity(0.85), barTint],
                                        startPoint: .leading,
                                        endPoint: .trailing
                                    )
                                )
                                .frame(width: max(5, geo.size.width * CGFloat(pct / 100.0)))
                        }
                    }
                }
                .frame(height: 5)
            }

            if isHovering, let tip = modelListTooltip {
                Text(tip)
                    .font(.system(size: 10))
                    .foregroundStyle(LG.inkSecondary)
                    .fixedSize(horizontal: false, vertical: true)
                    .padding(.top, 2)
                    .transition(.opacity)
            }
        }
        .contentShape(Rectangle())
        .onHover { hovering in
            withAnimation(.easeOut(duration: 0.14)) {
                isHovering = hovering
            }
        }
        .help(modelListTooltip ?? "")
    }

    private func tintColor(usedPercent: Double?) -> Color {
        guard let usedPercent else { return accent }
        if usedPercent >= 95 { return LG.coral }
        if usedPercent >= 75 { return LG.amber }
        return showRemaining ? LG.emerald : accent
    }
}
