import SwiftUI
import QuotaBarCore

/// Quick sheet to manually set 5-hour and/or weekly unlock times for an account.
struct QuickUnlockTimerView: View {
    @Environment(\.dismiss) private var dismiss

    let account: Account
    let onSave: (Date?, Date?) -> Void

    @State private var enableFiveHour: Bool
    @State private var fiveHourUnlockAt: Date
    @State private var enableWeekly: Bool
    @State private var weeklyUnlockAt: Date

    init(account: Account, onSave: @escaping (Date?, Date?) -> Void) {
        self.account = account
        self.onSave = onSave

        let existing5h = account.buckets.first(where: { $0.windowType == .fiveHour })?.resetAt
        let existingWeekly = account.buckets.first(where: { $0.windowType == .weekly })?.resetAt

        _enableFiveHour = State(initialValue: existing5h != nil || existingWeekly == nil)
        _fiveHourUnlockAt = State(initialValue: existing5h ?? Date().addingTimeInterval(5 * 3600))
        _enableWeekly = State(initialValue: existingWeekly != nil)
        _weeklyUnlockAt = State(initialValue: existingWeekly ?? Date().addingTimeInterval(7 * 86_400))
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            Text("设置限额解锁时间 — \(account.label)")
                .font(.headline)

            Form {
                Section("5 小时限额") {
                    Toggle("记录 5 小时解锁时间", isOn: $enableFiveHour)
                    if enableFiveHour {
                        DatePicker("解锁时间", selection: $fiveHourUnlockAt, in: Date()...)
                        HStack(spacing: 8) {
                            Button("+5 小时") {
                                fiveHourUnlockAt = Date().addingTimeInterval(5 * 3600)
                            }
                            Button("+3 小时") {
                                fiveHourUnlockAt = Date().addingTimeInterval(3 * 3600)
                            }
                            Button("+1 小时") {
                                fiveHourUnlockAt = Date().addingTimeInterval(1 * 3600)
                            }
                        }
                        .controlSize(.small)
                    }
                }

                Section("周限额") {
                    Toggle("记录周限额解锁时间", isOn: $enableWeekly)
                    if enableWeekly {
                        DatePicker("解锁时间", selection: $weeklyUnlockAt, in: Date()...)
                        HStack(spacing: 8) {
                            Button("+7 天") {
                                weeklyUnlockAt = Date().addingTimeInterval(7 * 86_400)
                            }
                            Button("+3 天") {
                                weeklyUnlockAt = Date().addingTimeInterval(3 * 86_400)
                            }
                            Button("+1 天") {
                                weeklyUnlockAt = Date().addingTimeInterval(86_400)
                            }
                        }
                        .controlSize(.small)
                    }
                }
            }
            .formStyle(.grouped)

            HStack {
                Spacer()
                Button("取消") { dismiss() }
                    .keyboardShortcut(.cancelAction)
                Button("保存并开启到期提醒") {
                    onSave(
                        enableFiveHour ? fiveHourUnlockAt : nil,
                        enableWeekly ? weeklyUnlockAt : nil
                    )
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
