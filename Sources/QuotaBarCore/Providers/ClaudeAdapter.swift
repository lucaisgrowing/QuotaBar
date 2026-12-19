import Foundation
import Security

/// Extensible adapter for Claude (Claude Code / Claude.ai subscriptions).
/// Reads the local OAuth token from an isolated `CLAUDE_CONFIG_DIR/.credentials.json`
/// (or macOS Keychain `"Claude Code-credentials"` / `~/.claude/.credentials.json`)
/// and performs a read-only query to Anthropic's usage endpoint.
public struct ClaudeAdapter: QuotaProviderAdapter {
    public let provider: ProviderKind = .claude

    public init() {}

    public func fetchQuota(for account: Account) async throws -> FetchResult {
        let token = try loadOAuthAccessToken(profilePath: account.profilePath)

        var request = URLRequest(url: URL(string: "https://api.anthropic.com/api/oauth/usage")!)
        request.httpMethod = "GET"
        request.timeoutInterval = 15
        request.setValue("Bearer \(token)", forHTTPHeaderField: "Authorization")
        request.setValue("oauth-2025-04-20", forHTTPHeaderField: "anthropic-beta")
        request.setValue("application/json", forHTTPHeaderField: "Accept")

        let (data, response): (Data, URLResponse)
        do {
            (data, response) = try await URLSession.shared.data(for: request)
        } catch {
            throw AdapterError.networkError(detail: error.localizedDescription)
        }

        if let http = response as? HTTPURLResponse, !(200...299).contains(http.statusCode) {
            throw AdapterError.networkError(detail: "HTTP \(http.statusCode) from Anthropic usage endpoint.")
        }

        let buckets = try ClaudeUsageParser.parse(data)
        return FetchResult(buckets: buckets, source: .oauth)
    }

    private func loadOAuthAccessToken(profilePath: String) throws -> String {
        let trimmed = profilePath.trimmingCharacters(in: .whitespacesAndNewlines)
        let baseDir = trimmed.isEmpty
            ? "\(NSHomeDirectory())/.claude"
            : NSString(string: trimmed).expandingTildeInPath

        // 1. Check `.credentials.json` inside the profile dir (works for isolated multi-account dirs)
        let credPath = (baseDir as NSString).appendingPathComponent(".credentials.json")
        if FileManager.default.fileExists(atPath: credPath),
           let data = try? Data(contentsOf: URL(fileURLWithPath: credPath)),
           let token = extractToken(from: data) {
            return token
        }

        // 2. For default Claude Code profile on macOS, check Keychain ("Claude Code-credentials") read-only
        if trimmed.isEmpty, let keychainData = readClaudeKeychainCredentials(),
           let token = extractToken(from: keychainData) {
            return token
        }

        throw AdapterError.credentialsNotFound(
            hint: "Run `CLAUDE_CONFIG_DIR=\(baseDir) claude` to sign in, or use Paste / Manual update."
        )
    }

    private func extractToken(from data: Data) -> String? {
        guard let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any] else {
            return nil
        }
        if let oauth = json["claudeAiOauth"] as? [String: Any],
           let accessToken = oauth["accessToken"] as? String,
           !accessToken.isEmpty {
            return accessToken
        }
        if let accessToken = json["accessToken"] as? String, !accessToken.isEmpty {
            return accessToken
        }
        return nil
    }

    private func readClaudeKeychainCredentials() -> Data? {
        let query: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: "Claude Code-credentials",
            kSecReturnData as String: true,
            kSecMatchLimit as String: kSecMatchLimitOne
        ]
        var result: AnyObject?
        let status = SecItemCopyMatching(query as CFDictionary, &result)
        guard status == errSecSuccess, let data = result as? Data else {
            return nil
        }
        return data
    }
}

public enum ClaudeUsageParser {
    public static func parse(_ data: Data, referenceDate: Date = .now) throws -> [QuotaBucket] {
        guard let dict = try? JSONSerialization.jsonObject(with: data) as? [String: Any] else {
            throw AdapterError.parseFailed(detail: "Invalid JSON from Anthropic usage API.")
        }

        var buckets: [QuotaBucket] = []
        let mappings: [(key: String, label: String, window: QuotaWindowType)] = [
            ("five_hour", "Claude", .fiveHour),
            ("seven_day", "Claude", .weekly),
            ("seven_day_opus", "Claude Opus", .weekly),
            ("seven_day_sonnet", "Claude Sonnet", .weekly)
        ]

        for entry in mappings {
            guard let sub = dict[entry.key] as? [String: Any] else { continue }
            let rawUtil = (sub["utilization"] as? Double)
                ?? (sub["utilization"] as? Int).map(Double.init)
            let usedPercent = rawUtil.map { $0 <= 1.0 ? $0 * 100.0 : $0 }

            var resetAt: Date?
            if let resetStr = sub["resets_at"] as? String {
                resetAt = TextQuotaParser.extractResetDate(in: resetStr, referenceDate: referenceDate)
            }

            if usedPercent != nil || resetAt != nil {
                buckets.append(
                    QuotaBucket(
                        id: "claude-\(entry.key)",
                        modelGroup: entry.label,
                        windowType: entry.window,
                        usedPercent: usedPercent,
                        resetAt: resetAt
                    )
                )
            }
        }

        guard !buckets.isEmpty else {
            throw AdapterError.parseFailed(detail: "No quota windows found in Anthropic usage response.")
        }

        return buckets
    }
}
