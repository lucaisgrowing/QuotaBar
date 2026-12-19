import SwiftUI
import QuotaBarCore

/// Inline Liquid Glass view to manually set 5-hour and/or weekly unlock times.
struct QuickUnlockTimerView: View {
    let account: Account
    let onCancel: () -> Void
    let onSave: (Date?, Date?) -> Void

    @State private var enableFiveHour: Bool
    @State private var fiveHourUnlockAt: Date
    @State private var enableWeekly: Bool
    @State private var weeklyUnlockAt: Date

    init(
        account: Account,
        onCancel: @escaping () -> Void,
        onSave: @escaping (Date?, Date?) -> Void
    ) {
        self.account = account
        self.onCancel = onCancel
        self.onSave = onSave

        let existing5h = account.buckets.first(where: { $0.windowType == .fiveHour })?.resetAt
        let existingWeekly = account.buckets.first(where: { $0.windowType == .weekly })?.resetAt

        _enableFiveHour = State(initialValue: existing5h != nil || existingWeekly == nil)
        _fiveHourUnlockAt = State(initialValue: existing5h ?? Date().addingTimeInterval(5 * 3600))
        _enableWeekly = State(initialValue: existingWeekly != nil)
        _weeklyUnlockAt = State(initialValue: existingWeekly ?? Date().addingTimeInterval(7 * 86_400))
    }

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
                Text("解锁定时 · \(account.label)")
                    .font(.system(size: 13, weight: .semibold))
                    .foregroundStyle(LG.inkPrimary)
                    .lineLimit(1)
                Spacer()
                Color.clear.frame(width: 52, height: 1)
            }

            LGInsetCard {
                VStack(alignment: .leading, spacing: 9) {
                    Toggle("5 小时限额解锁时间", isOn: $enableFiveHour)
                        .font(.system(size: 12, weight: .semibold))
                        .foregroundStyle(LG.inkPrimary)
                        .toggleStyle(.switch)
                        .controlSize(.small)

                    if enableFiveHour {
                        DatePicker("解锁时间", selection: $fiveHourUnlockAt, in: Date()...)
                            .font(.system(size: 11.5))
                            .foregroundStyle(LG.inkSecondary)

                        HStack(spacing: 6) {
                            quickChip("+5 小时") { fiveHourUnlockAt = Date().addingTimeInterval(5 * 3600) }
                            quickChip("+3 小时") { fiveHourUnlockAt = Date().addingTimeInterval(3 * 3600) }
                            quickChip("+1 小时") { fiveHourUnlockAt = Date().addingTimeInterval(1 * 3600) }
                        }
                    }
                }
            }

            LGInsetCard {
                VStack(alignment: .leading, spacing: 9) {
                    Toggle("周限额解锁时间", isOn: $enableWeekly)
                        .font(.system(size: 12, weight: .semibold))
                        .foregroundStyle(LG.inkPrimary)
                        .toggleStyle(.switch)
                        .controlSize(.small)

                    if enableWeekly {
                        DatePicker("解锁时间", selection: $weeklyUnlockAt, in: Date()...)
                            .font(.system(size: 11.5))
                            .foregroundStyle(LG.inkSecondary)

                        HStack(spacing: 6) {
                            quickChip("+7 天") { weeklyUnlockAt = Date().addingTimeInterval(7 * 86_400) }
                            quickChip("+3 天") { weeklyUnlockAt = Date().addingTimeInterval(3 * 86_400) }
                            quickChip("+1 天") { weeklyUnlockAt = Date().addingTimeInterval(86_400) }
                        }
                    }
                }
            }

            Button {
                onSave(
                    enableFiveHour ? fiveHourUnlockAt : nil,
                    enableWeekly ? weeklyUnlockAt : nil
                )
            } label: {
                Text("保存并开启到期提醒")
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundStyle(Color(red: 0.05, green: 0.06, blue: 0.06))
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 8)
                    .background(RoundedRectangle(cornerRadius: 9, style: .continuous).fill(LG.emerald))
            }
            .buttonStyle(.plain)
        }
        .padding(14)
    }

    private func quickChip(_ title: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Text(title)
                .font(.system(size: 10.5, weight: .medium))
                .foregroundStyle(LG.inkPrimary)
                .padding(.horizontal, 9)
                .padding(.vertical, 4)
                .background(Capsule().fill(Color.white.opacity(0.10)))
        }
        .buttonStyle(.plain)
    }
}
