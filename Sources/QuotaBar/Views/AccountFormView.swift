import SwiftUI
import QuotaBarCore

struct AccountFormView: View {
    @Environment(\.dismiss) private var dismiss

    let existing: Account?
    let onSave: (Account) -> Void

    @State private var accountID: UUID
    @State private var provider: ProviderKind
    @State private var label: String
    @State private var email: String
    @State private var plan: String
    @State private var useIsolatedProfile: Bool
    @State private var profilePath: String
    @State private var cliBinaryPath: String

    init(existing: Account?, onSave: @escaping (Account) -> Void) {
        self.existing = existing
        self.onSave = onSave
        let id = existing?.id ?? UUID()
        let prov = existing?.provider ?? .antigravity
        let existingPath = existing?.profilePath ?? ""

        _accountID = State(initialValue: id)
        _provider = State(initialValue: prov)
        _label = State(initialValue: existing?.label ?? "")
        _email = State(initialValue: existing?.email ?? "")
        _plan = State(initialValue: existing?.plan ?? "Pro")
        _useIsolatedProfile = State(initialValue: existing == nil ? true : !existingPath.isEmpty)
        _profilePath = State(initialValue: existingPath.isEmpty
            ? ProfileLoginHelper.defaultIsolatedProfilePath(for: prov, accountID: id)
            : existingPath)
        _cliBinaryPath = State(initialValue: existing?.cliBinaryPath ?? "")
    }

    private var previewAccount: Account {
        let trimmedLabel = label.trimmingCharacters(in: .whitespacesAndNewlines)
        return Account(
            id: accountID,
            provider: provider,
            label: trimmedLabel.isEmpty ? "\(provider.displayName) Account" : trimmedLabel,
            email: email.trimmingCharacters(in: .whitespacesAndNewlines),
            plan: plan.trimmingCharacters(in: .whitespacesAndNewlines),
            profilePath: useIsolatedProfile ? profilePath.trimmingCharacters(in: .whitespacesAndNewlines) : "",
            cliBinaryPath: cliBinaryPath.trimmingCharacters(in: .whitespacesAndNewlines),
            isEnabled: existing?.isEnabled ?? true,
            buckets: existing?.buckets ?? [],
            lastSyncedAt: existing?.lastSyncedAt,
            lastError: existing?.lastError,
            lastSource: existing?.lastSource ?? .manual
        )
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            Text(existing == nil ? "添加账号" : "编辑账号")
                .font(.headline)

            Form {
                Picker("平台", selection: $provider) {
                    ForEach(ProviderKind.allCases) { p in
                        Text(p.displayName).tag(p)
                    }
                }
                .onChange(of: provider) { _, newProvider in
                    if existing == nil {
                        profilePath = ProfileLoginHelper.defaultIsolatedProfilePath(for: newProvider, accountID: accountID)
                    }
                }

                TextField("备注名称（如 工作号 #1）", text: $label)
                TextField("邮箱（可选）", text: $email)
                TextField("套餐（如 Pro / Ultra / Max）", text: $plan)

                Section("多账号登录隔离") {
                    Toggle("为此账号使用独立登录目录（多账号必选）", isOn: $useIsolatedProfile)
                    if useIsolatedProfile {
                        TextField("Profile 目录", text: $profilePath)
                            .font(.caption.monospaced())
                        Text("登录时自动隔离 \(provider.profileEnvVarHint)，互不覆盖其他账号。")
                            .font(.caption2)
                            .foregroundStyle(.secondary)
                    } else {
                        Text("将直接读取本机默认已登录的 \(provider.defaultBinaryName) 账号凭据。")
                            .font(.caption2)
                            .foregroundStyle(.secondary)
                    }
                }

                TextField("自定义 CLI 路径（可选，默认 \(provider.defaultBinaryName)）", text: $cliBinaryPath)
            }
            .formStyle(.grouped)

            HStack {
                Button {
                    let acc = previewAccount
                    onSave(acc)
                    ProfileLoginHelper.launchLoginInTerminal(for: acc)
                    dismiss()
                } label: {
                    Label("保存并打开终端登录", systemImage: "person.badge.key")
                }
                .help("在终端启动 \(provider.defaultBinaryName) 完成 OAuth 登录，登录完成后点刷新即可自动拉取限额 JSON")

                Spacer()

                Button("取消") { dismiss() }
                    .keyboardShortcut(.cancelAction)

                Button("仅保存") {
                    onSave(previewAccount)
                    dismiss()
                }
                .keyboardShortcut(.defaultAction)
                .buttonStyle(.borderedProminent)
            }
        }
        .padding(16)
        .frame(width: 440)
    }
}
