import SwiftUI
import QuotaBarCore

/// Inline Liquid Glass account editor (no white system `.sheet`).
/// Every account automatically gets an isolated login profile directory by default.
struct AccountFormView: View {
    let existing: Account?
    let onCancel: () -> Void
    let onSave: (Account, Bool) -> Void // (account, launchLoginAfterSave)

    @State private var accountID: UUID
    @State private var provider: ProviderKind
    @State private var label: String
    @State private var email: String
    @State private var plan: String
    @State private var showAdvanced: Bool = false
    @State private var reuseSystemDefault: Bool
    @State private var profilePath: String
    @State private var cliBinaryPath: String
    @State private var useT3Token: Bool

    init(
        existing: Account?,
        onCancel: @escaping () -> Void,
        onSave: @escaping (Account, Bool) -> Void
    ) {
        self.existing = existing
        self.onCancel = onCancel
        self.onSave = onSave

        let id = existing?.id ?? UUID()
        let prov = existing?.provider ?? .antigravity
        let existingPath = existing?.profilePath ?? ""

        _accountID = State(initialValue: id)
        _provider = State(initialValue: prov)
        _label = State(initialValue: existing?.label ?? "")
        _email = State(initialValue: existing?.email ?? "")
        _plan = State(initialValue: existing?.plan ?? "Pro")
        _reuseSystemDefault = State(initialValue: existing != nil && existingPath.isEmpty)
        _profilePath = State(initialValue: existingPath.isEmpty
            ? ProfileLoginHelper.defaultIsolatedProfilePath(for: prov, accountID: id)
            : existingPath)
        _cliBinaryPath = State(initialValue: existing?.cliBinaryPath ?? "")
        _useT3Token = State(initialValue: existing?.useT3Token ?? false)
    }

    private func buildAccount() -> Account {
        let trimmedLabel = label.trimmingCharacters(in: .whitespacesAndNewlines)
        return Account(
            id: accountID,
            provider: provider,
            label: trimmedLabel.isEmpty ? "\(provider.displayName) Account" : trimmedLabel,
            email: email.trimmingCharacters(in: .whitespacesAndNewlines),
            plan: plan.trimmingCharacters(in: .whitespacesAndNewlines),
            profilePath: reuseSystemDefault ? "" : profilePath.trimmingCharacters(in: .whitespacesAndNewlines),
            cliBinaryPath: cliBinaryPath.trimmingCharacters(in: .whitespacesAndNewlines),
            isEnabled: existing?.isEnabled ?? true,
            buckets: existing?.buckets ?? [],
            lastSyncedAt: existing?.lastSyncedAt,
            lastError: existing?.lastError,
            lastSource: existing?.lastSource ?? .manual,
            useT3Token: (provider == .antigravity && useT3Token) ? true : nil
        )
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            // Inline page header
            HStack {
                Button(action: onCancel) {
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
                Text(existing == nil ? "添加账号" : "编辑账号")
                    .font(.system(size: 13, weight: .semibold))
                    .foregroundStyle(LG.inkPrimary)
                Spacer()
                Color.clear.frame(width: 52, height: 1)
            }

            // Provider segmented selector
            HStack(spacing: 3) {
                ForEach(ProviderKind.allCases) { p in
                    let selected = provider == p
                    Button {
                        provider = p
                        if existing == nil {
                            profilePath = ProfileLoginHelper.defaultIsolatedProfilePath(for: p, accountID: accountID)
                        }
                    } label: {
                        Text(p.displayName)
                            .font(.system(size: 11.5, weight: selected ? .semibold : .medium))
                            .foregroundStyle(selected ? LG.inkPrimary : LG.inkSecondary)
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 6)
                            .background(
                                RoundedRectangle(cornerRadius: 7, style: .continuous)
                                    .fill(selected ? Color.white.opacity(0.15) : Color.clear)
                            )
                    }
                    .buttonStyle(.plain)
                }
            }
            .padding(3)
            .background(RoundedRectangle(cornerRadius: LG.radiusSM, style: .continuous).fill(LG.segmentTrackFill))
            .overlay(RoundedRectangle(cornerRadius: LG.radiusSM, style: .continuous).strokeBorder(LG.cardStroke, lineWidth: 0.75))

            // Account details card
            LGInsetCard {
                VStack(spacing: 10) {
                    darkField(title: "备注名称", placeholder: "例如：工作号 #1", text: $label)
                    Divider().overlay(LG.hairline)
                    darkField(title: "邮箱（可选）", placeholder: "you@example.com", text: $email)
                    Divider().overlay(LG.hairline)
                    darkField(title: "套餐", placeholder: "Pro / Ultra / Max", text: $plan)
                }
            }

            // Collapsed advanced options (multi-account isolation is automatic by default)
            LGInsetCard {
                VStack(alignment: .leading, spacing: 8) {
                    Button {
                        withAnimation(.easeOut(duration: 0.16)) {
                            showAdvanced.toggle()
                        }
                    } label: {
                        HStack {
                            Text("高级选项（默认已自动独立隔离登录）")
                                .font(.system(size: 11, weight: .medium))
                                .foregroundStyle(LG.inkSecondary)
                            Spacer()
                            Image(systemName: showAdvanced ? "chevron.up" : "chevron.down")
                                .font(.system(size: 10, weight: .semibold))
                                .foregroundStyle(LG.inkTertiary)
                        }
                    }
                    .buttonStyle(.plain)

                    if showAdvanced {
                        Divider().overlay(LG.hairline)
                        if provider == .antigravity {
                            Toggle(isOn: $useT3Token) {
                                VStack(alignment: .leading, spacing: 2) {
                                    Text("读取 T3 Code 的登录态（实验）")
                                        .font(.system(size: 11.5, weight: .medium))
                                        .foregroundStyle(LG.inkPrimary)
                                    Text("agy 命令行提示「地区不可用」但 T3 能用的账号（如 iOS 订阅号）开这个；无需再登录，需 T3 近 1 小时内用过 Antigravity")
                                        .font(.system(size: 10))
                                        .foregroundStyle(LG.inkTertiary)
                                }
                            }
                            .toggleStyle(.switch)
                            .controlSize(.small)
                            Divider().overlay(LG.hairline)
                        }

                        Toggle(isOn: $reuseSystemDefault) {
                            VStack(alignment: .leading, spacing: 2) {
                                Text("复用本机默认 CLI 登录（仅限单个主号）")
                                    .font(.system(size: 11.5, weight: .medium))
                                    .foregroundStyle(LG.inkPrimary)
                                Text("不隔离目录，直接读取系统默认 \(provider.defaultBinaryName) 登录态")
                                    .font(.system(size: 10))
                                    .foregroundStyle(LG.inkTertiary)
                            }
                        }
                        .toggleStyle(.switch)
                        .controlSize(.small)

                        Divider().overlay(LG.hairline)
                        darkField(
                            title: "自定义 CLI 路径",
                            placeholder: "留空自动检测 \(provider.defaultBinaryName)",
                            text: $cliBinaryPath
                        )
                    }
                }
            }

            // Action buttons
            HStack(spacing: 8) {
                Button {
                    onSave(buildAccount(), !(provider == .antigravity && useT3Token))
                } label: {
                    HStack(spacing: 5) {
                        Image(systemName: "person.badge.key")
                            .font(.system(size: 11, weight: .semibold))
                        Text("保存并登录")
                            .font(.system(size: 12, weight: .semibold))
                    }
                    .foregroundStyle(Color(red: 0.05, green: 0.06, blue: 0.06))
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 8)
                    .background(RoundedRectangle(cornerRadius: 9, style: .continuous).fill(LG.emerald))
                }
                .buttonStyle(.plain)

                Button {
                    onSave(buildAccount(), false)
                } label: {
                    Text("仅保存")
                        .font(.system(size: 12, weight: .medium))
                        .foregroundStyle(LG.inkPrimary)
                        .padding(.horizontal, 14)
                        .padding(.vertical, 8)
                        .background(RoundedRectangle(cornerRadius: 9, style: .continuous).fill(LG.statusPillFill))
                        .overlay(RoundedRectangle(cornerRadius: 9, style: .continuous).strokeBorder(LG.cardStroke, lineWidth: 0.75))
                }
                .buttonStyle(.plain)
            }
        }
        .padding(14)
    }

    private func darkField(title: String, placeholder: String, text: Binding<String>) -> some View {
        HStack(spacing: 10) {
            Text(title)
                .font(.system(size: 11.5, weight: .medium))
                .foregroundStyle(LG.inkSecondary)
                .frame(width: 82, alignment: .leading)
            TextField(placeholder, text: text)
                .textFieldStyle(.plain)
                .font(.system(size: 12))
                .foregroundStyle(LG.inkPrimary)
        }
    }
}
