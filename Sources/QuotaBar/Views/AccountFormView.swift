import SwiftUI
import QuotaBarCore

struct AccountFormView: View {
    @Environment(\.dismiss) private var dismiss

    let existing: Account?
    let onSave: (Account) -> Void

    @State private var provider: ProviderKind
    @State private var label: String
    @State private var email: String
    @State private var plan: String
    @State private var profilePath: String
    @State private var cliBinaryPath: String

    init(existing: Account?, onSave: @escaping (Account) -> Void) {
        self.existing = existing
        self.onSave = onSave
        _provider = State(initialValue: existing?.provider ?? .antigravity)
        _label = State(initialValue: existing?.label ?? "")
        _email = State(initialValue: existing?.email ?? "")
        _plan = State(initialValue: existing?.plan ?? "Pro")
        _profilePath = State(initialValue: existing?.profilePath ?? "")
        _cliBinaryPath = State(initialValue: existing?.cliBinaryPath ?? "")
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            Text(existing == nil ? "Add Account" : "Edit Account")
                .font(.headline)

            Form {
                Picker("Provider", selection: $provider) {
                    ForEach(ProviderKind.allCases) { p in
                        Text(p.displayName).tag(p)
                    }
                }

                TextField("Label (e.g. Work #1)", text: $label)
                TextField("Email (optional)", text: $email)
                TextField("Plan (e.g. Pro / Ultra / Max)", text: $plan)

                VStack(alignment: .leading, spacing: 4) {
                    TextField("Isolated Profile Dir (optional)", text: $profilePath)
                    Text("Used as \(provider.profileEnvVarHint) for multi-account CLI isolation.")
                        .font(.caption2)
                        .foregroundStyle(.secondary)
                }

                TextField("Custom CLI Path (optional, default: \(provider.defaultBinaryName))", text: $cliBinaryPath)
            }
            .formStyle(.grouped)

            HStack {
                Spacer()
                Button("Cancel") { dismiss() }
                    .keyboardShortcut(.cancelAction)
                Button("Save") {
                    let trimmedLabel = label.trimmingCharacters(in: .whitespacesAndNewlines)
                    var account = existing ?? Account(provider: provider, label: trimmedLabel)
                    account.provider = provider
                    account.label = trimmedLabel.isEmpty ? "\(provider.displayName) Account" : trimmedLabel
                    account.email = email.trimmingCharacters(in: .whitespacesAndNewlines)
                    account.plan = plan.trimmingCharacters(in: .whitespacesAndNewlines)
                    account.profilePath = profilePath.trimmingCharacters(in: .whitespacesAndNewlines)
                    account.cliBinaryPath = cliBinaryPath.trimmingCharacters(in: .whitespacesAndNewlines)
                    onSave(account)
                    dismiss()
                }
                .keyboardShortcut(.defaultAction)
                .buttonStyle(.borderedProminent)
            }
        }
        .padding(16)
        .frame(width: 400)
    }
}
