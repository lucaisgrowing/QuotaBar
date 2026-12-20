import Foundation

public enum ProviderKind: String, Codable, CaseIterable, Identifiable, Sendable {
    case antigravity
    case claude
    case openai

    public var id: String { rawValue }

    public var displayName: String {
        switch self {
        case .antigravity: return "Antigravity"
        case .claude: return "Claude"
        case .openai: return "OpenAI"
        }
    }

    public var symbolName: String {
        switch self {
        case .antigravity: return "sparkles"
        case .claude: return "brain.head.profile"
        case .openai: return "cpu"
        }
    }

    public var defaultBinaryName: String {
        switch self {
        case .antigravity: return "agy"
        case .claude: return "claude"
        case .openai: return "codex"
        }
    }

    public var profileEnvVarHint: String {
        switch self {
        case .antigravity: return "HOME (isolated profile dir)"
        case .claude: return "CLAUDE_CONFIG_DIR"
        case .openai: return "CODEX_HOME"
        }
    }
}

public enum QuotaWindowType: String, Codable, CaseIterable, Sendable {
    case fiveHour = "5h"
    case weekly = "weekly"
    case monthly = "monthly"
    case credits = "credits"
    case custom = "custom"

    public var shortLabel: String {
        switch self {
        case .fiveHour: return "5h"
        case .weekly: return "Weekly"
        case .monthly: return "Monthly"
        case .credits: return "Credits"
        case .custom: return "Quota"
        }
    }
}

public enum DataSourceKind: String, Codable, Sendable {
    case cli
    case oauth
    case paste
    case manual
}

public struct QuotaBucket: Identifiable, Codable, Equatable, Sendable {
    public var id: String
    public var modelGroup: String
    public var windowType: QuotaWindowType
    public var usedPercent: Double?
    public var resetAt: Date?
    public var note: String?

    public init(
        id: String = UUID().uuidString,
        modelGroup: String,
        windowType: QuotaWindowType,
        usedPercent: Double? = nil,
        resetAt: Date? = nil,
        note: String? = nil
    ) {
        self.id = id
        self.modelGroup = modelGroup
        self.windowType = windowType
        self.usedPercent = usedPercent.map { min(max($0, 0), 100) }
        self.resetAt = resetAt
        self.note = note
    }

    public var remainingPercent: Double? {
        guard let usedPercent else { return nil }
        return max(0, min(100, 100 - usedPercent))
    }

    public var isExhausted: Bool {
        if let usedPercent, usedPercent >= 99.5 {
            return true
        }
        return false
    }

    public func countdownText(relativeTo now: Date = .now) -> String {
        guard let resetAt else { return "—" }
        let interval = resetAt.timeIntervalSince(now)
        if interval <= 0 {
            return "Ready"
        }
        let totalMinutes = Int(ceil(interval / 60))
        let days = totalMinutes / (24 * 60)
        let hours = (totalMinutes % (24 * 60)) / 60
        let minutes = totalMinutes % 60

        if days > 0 {
            return "\(days)d \(hours)h"
        }
        if hours > 0 {
            return "\(hours)h \(minutes)m"
        }
        return "\(minutes)m"
    }

    /// Human-readable unlock wall-clock time (e.g. "21:30" if today, or "Dec 24 09:00").
    public func unlockClockText(relativeTo now: Date = .now) -> String {
        guard let resetAt else { return "—" }
        if resetAt <= now { return "Unlocked" }
        let cal = Calendar.current
        let formatter = DateFormatter()
        if cal.isDate(resetAt, inSameDayAs: now) {
            formatter.dateFormat = "HH:mm"
        } else if let tomorrow = cal.date(byAdding: .day, value: 1, to: now),
                  cal.isDate(resetAt, inSameDayAs: tomorrow) {
            formatter.dateFormat = "'明天' HH:mm"
        } else {
            formatter.dateFormat = "MM/dd HH:mm"
        }
        return formatter.string(from: resetAt)
    }
}

public struct Account: Identifiable, Codable, Equatable, Sendable {
    public var id: UUID
    public var provider: ProviderKind
    public var label: String
    public var email: String
    public var plan: String
    public var profilePath: String
    public var cliBinaryPath: String
    public var isEnabled: Bool
    public var buckets: [QuotaBucket]
    public var lastSyncedAt: Date?
    public var lastError: String?
    public var lastSource: DataSourceKind
    /// Antigravity only: read quota via the OAuth token that T3 Code stores (for accounts the `agy` CLI refuses).
    public var useT3Token: Bool?

    public init(
        id: UUID = UUID(),
        provider: ProviderKind,
        label: String,
        email: String = "",
        plan: String = "",
        profilePath: String = "",
        cliBinaryPath: String = "",
        isEnabled: Bool = true,
        buckets: [QuotaBucket] = [],
        lastSyncedAt: Date? = nil,
        lastError: String? = nil,
        lastSource: DataSourceKind = .manual,
        useT3Token: Bool? = nil
    ) {
        self.id = id
        self.provider = provider
        self.label = label
        self.email = email
        self.plan = plan
        self.profilePath = profilePath
        self.cliBinaryPath = cliBinaryPath
        self.isEnabled = isEnabled
        self.buckets = buckets
        self.lastSyncedAt = lastSyncedAt
        self.lastError = lastError
        self.lastSource = lastSource
        self.useT3Token = useT3Token
    }

    /// Earliest upcoming reset time among all buckets.
    public func nextResetAt(relativeTo now: Date = .now) -> Date? {
        buckets
            .compactMap(\.resetAt)
            .filter { $0 > now }
            .min()
    }

    /// Highest used percentage across active buckets (useful for warning badges).
    public var peakUsedPercent: Double? {
        buckets.compactMap(\.usedPercent).max()
    }

    /// True if all buckets are below 99.5% or have already passed their reset time.
    public func isAvailable(at now: Date = .now) -> Bool {
        guard !buckets.isEmpty else { return true }
        return !buckets.contains { bucket in
            guard bucket.isExhausted else { return false }
            if let resetAt = bucket.resetAt, resetAt <= now {
                return false
            }
            return true
        }
    }
}
