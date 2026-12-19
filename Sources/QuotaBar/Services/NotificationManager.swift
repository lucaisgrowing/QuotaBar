import Foundation
import UserNotifications
import QuotaBarCore

@MainActor
final class NotificationManager {
    static let shared = NotificationManager()

    private var isAvailable: Bool {
        Bundle.main.bundleIdentifier != nil
    }

    private init() {}

    func requestAuthorizationIfNeeded() {
        guard isAvailable else { return }
        UNUserNotificationCenter.current().requestAuthorization(options: [.alert, .sound]) { _, _ in }
    }

    func syncResetReminders(for accounts: [Account], enabled: Bool) {
        guard isAvailable else { return }
        let center = UNUserNotificationCenter.current()
        center.removeAllPendingNotificationRequests()
        guard enabled else { return }

        let now = Date()
        for account in accounts where account.isEnabled {
            for bucket in account.buckets where bucket.isExhausted {
                guard let resetAt = bucket.resetAt, resetAt > now else { continue }
                let interval = max(1, resetAt.timeIntervalSince(now))

                let content = UNMutableNotificationContent()
                content.title = "\(account.label) quota reset"
                content.body = "\(account.provider.displayName) (\(bucket.modelGroup) · \(bucket.windowType.shortLabel)) is ready to use again."
                content.sound = .default

                let trigger = UNTimeIntervalNotificationTrigger(timeInterval: interval, repeats: false)
                let requestID = "reset-\(account.id.uuidString)-\(bucket.id)"
                let request = UNNotificationRequest(identifier: requestID, content: content, trigger: trigger)
                center.add(request)
            }
        }
    }

    func notifyBecameAvailable(account: Account) {
        guard isAvailable else { return }
        let content = UNMutableNotificationContent()
        content.title = "\(account.label) is available"
        content.body = "\(account.provider.displayName) quota has refreshed and is ready."
        content.sound = .default

        let request = UNNotificationRequest(
            identifier: "avail-\(account.id.uuidString)-\(Int(Date().timeIntervalSince1970))",
            content: content,
            trigger: nil
        )
        UNUserNotificationCenter.current().add(request)
    }
}
