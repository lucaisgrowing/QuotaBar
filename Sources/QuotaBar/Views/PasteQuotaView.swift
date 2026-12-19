import SwiftUI
import QuotaBarCore

struct PasteQuotaView: View {
    @Environment(\.dismiss) private var dismiss

    let account: Account
    let onApply: (String) -> Int

    @State private var rawText: String = ""
    @State private var feedback: String? = nil

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("Paste Quota Output — \(account.label)")
                .font(.headline)

            Text("Paste output from `agy usage`, Claude `/usage`, Codex `/status`, or a rate-limit message (e.g. \"5h limit: 80% used, resets in 2h 15m\").")
                .font(.caption)
                .foregroundStyle(.secondary)

            TextEditor(text: $rawText)
                .font(.system(.caption, design: .monospaced))
                .frame(height: 120)
                .overlay(
                    RoundedRectangle(cornerRadius: 6)
                        .stroke(Color.secondary.opacity(0.25), lineWidth: 1)
                )

            if let feedback {
                Text(feedback)
                    .font(.caption)
                    .foregroundStyle(.orange)
            }

            HStack {
                Spacer()
                Button("Cancel") { dismiss() }
                    .keyboardShortcut(.cancelAction)
                Button("Parse & Save") {
                    let count = onApply(rawText)
                    if count > 0 {
                        dismiss()
                    } else {
                        feedback = "Could not detect any percentage or reset time in the pasted text."
                    }
                }
                .keyboardShortcut(.defaultAction)
                .buttonStyle(.borderedProminent)
                .disabled(rawText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
            }
        }
        .padding(16)
        .frame(width: 420)
    }
}
