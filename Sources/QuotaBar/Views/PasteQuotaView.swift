import SwiftUI
import QuotaBarCore

/// Inline Liquid Glass paste-to-parse view.
struct PasteQuotaView: View {
    let account: Account
    let onCancel: () -> Void
    let onApply: (String) -> Int

    @State private var rawText: String = ""
    @State private var feedback: String? = nil

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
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
                Text("粘贴解析 · \(account.label)")
                    .font(.system(size: 13, weight: .semibold))
                    .foregroundStyle(LG.inkPrimary)
                    .lineLimit(1)
                Spacer()
                Color.clear.frame(width: 52, height: 1)
            }

            LGInsetCard {
                VStack(alignment: .leading, spacing: 8) {
                    Text("粘贴 `agy usage`、Claude `/usage`、Codex `/status` 或限额报错文本：")
                        .font(.system(size: 11))
                        .foregroundStyle(LG.inkSecondary)

                    TextEditor(text: $rawText)
                        .scrollContentBackground(.hidden)
                        .font(.system(size: 11, design: .monospaced))
                        .foregroundStyle(LG.inkPrimary)
                        .frame(height: 110)
                        .padding(6)
                        .background(RoundedRectangle(cornerRadius: 8, style: .continuous).fill(Color.black.opacity(0.35)))
                        .overlay(RoundedRectangle(cornerRadius: 8, style: .continuous).strokeBorder(LG.cardStroke, lineWidth: 0.75))

                    if let feedback {
                        Text(feedback)
                            .font(.system(size: 10.5))
                            .foregroundStyle(LG.amber)
                    }
                }
            }

            Button {
                let count = onApply(rawText)
                if count > 0 {
                    onCancel()
                } else {
                    feedback = "未在文本中识别到限额百分比或重置时间。"
                }
            } label: {
                Text("解析并保存")
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundStyle(Color(red: 0.05, green: 0.06, blue: 0.06))
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 8)
                    .background(RoundedRectangle(cornerRadius: 9, style: .continuous).fill(LG.emerald))
            }
            .buttonStyle(.plain)
            .disabled(rawText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
        }
        .padding(14)
    }
}
