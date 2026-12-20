import Foundation

/// Fetches Antigravity quota by invoking `agy usage --json`.
/// Supports multi-account isolation by setting `HOME` to `account.profilePath` when configured.
public struct AntigravityAdapter: QuotaProviderAdapter {
    public let provider: ProviderKind = .antigravity

    public init() {}

    public func fetchQuota(for account: Account) async throws -> FetchResult {
        if account.useT3Token == true {
            let buckets = try await AntigravityT3TokenClient.fetchBuckets(for: account)
            return FetchResult(buckets: buckets, source: .oauth)
        }

        guard let binary = ProcessRunner.resolveExecutable(
            named: provider.defaultBinaryName,
            overridePath: account.cliBinaryPath
        ) else {
            throw AdapterError.binaryNotFound(
                name: "agy",
                hint: "Install Antigravity CLI (v1.5.22+) or set a custom binary path in account settings."
            )
        }

        var env: [String: String] = [:]
        let trimmedProfile = account.profilePath.trimmingCharacters(in: .whitespacesAndNewlines)
        if !trimmedProfile.isEmpty {
            env["HOME"] = NSString(string: trimmedProfile).expandingTildeInPath
        }

        let output = try await ProcessRunner.run(
            executablePath: binary,
            arguments: ["usage", "--json"],
            environmentOverrides: env
        )

        guard output.exitCode == 0 else {
            throw AdapterError.commandFailed(exitCode: output.exitCode, stderr: output.stderr)
        }

        let buckets = try AntigravityUsageParser.parse(output.stdout)
        return FetchResult(buckets: buckets, source: .cli)
    }
}

/// Resilient parser for `agy usage --json` (and plain-text fallback).
public enum AntigravityUsageParser {
    public static func parse(_ raw: String, referenceDate: Date = .now) throws -> [QuotaBucket] {
        let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else {
            throw AdapterError.parseFailed(detail: "Empty output from `agy usage --json`.")
        }

        if let data = trimmed.data(using: .utf8),
           let json = try? JSONSerialization.jsonObject(with: data) {
            let buckets = parseJSONObject(json, referenceDate: referenceDate)
            if !buckets.isEmpty {
                return buckets
            }
        }

        // Fallback to universal text parser if CLI returned human-readable text.
        let textBuckets = TextQuotaParser.parse(trimmed, referenceDate: referenceDate)
        if !textBuckets.isEmpty {
            return textBuckets
        }

        throw AdapterError.parseFailed(detail: "Unrecognized `agy usage` output format.")
    }

    private static func parseJSONObject(_ json: Any, referenceDate: Date) -> [QuotaBucket] {
        if let array = json as? [[String: Any]] {
            return array.enumerated().compactMap { idx, item in
                parseItem(item, index: idx, referenceDate: referenceDate)
            }
        }

        guard let dict = json as? [String: Any] else { return [] }

        // 1. Official `agy usage --json` schema: command.data.groups[].buckets[]
        if let command = dict["command"] as? [String: Any],
           let dataObj = command["data"] as? [String: Any],
           let groups = dataObj["groups"] as? [[String: Any]] {
            var parsed: [QuotaBucket] = []
            for group in groups {
                let rawGroupName = (group["name"] as? String) ?? "Gemini"
                let groupName = normalizeGroupName(rawGroupName)
                let groupDesc = (group["description"] as? String)?
                    .trimmingCharacters(in: .whitespacesAndNewlines)
                if let groupBuckets = group["buckets"] as? [[String: Any]] {
                    for (idx, item) in groupBuckets.enumerated() {
                        if let bucket = parseItem(
                            item,
                            defaultModelGroup: groupName,
                            defaultNote: groupDesc,
                            index: parsed.count + idx,
                            referenceDate: referenceDate
                        ) {
                            parsed.append(bucket)
                        }
                    }
                }
            }
            if !parsed.isEmpty { return parsed }
        }

        // 2. Look for known top-level array keys: buckets, quotas, models, groups, limits, pools
        for key in ["buckets", "quotas", "models", "groups", "limits", "pools", "usage"] {
            if let array = dict[key] as? [[String: Any]] {
                let parsed = array.enumerated().compactMap { idx, item in
                    parseItem(item, index: idx, referenceDate: referenceDate)
                }
                if !parsed.isEmpty { return parsed }
            }
        }

        // Look for keyed window objects: five_hour / fiveHour / weekly / seven_day
        var directBuckets: [QuotaBucket] = []
        let keyedWindows: [(keys: [String], window: QuotaWindowType)] = [
            (["five_hour", "fiveHour", "5h", "session"], .fiveHour),
            (["weekly", "seven_day", "sevenDay", "7d"], .weekly),
            (["monthly", "30d"], .monthly),
            (["credits", "ai_credits", "aiCredits"], .credits)
        ]

        for entry in keyedWindows {
            for key in entry.keys {
                if let sub = dict[key] as? [String: Any],
                   let bucket = parseItem(sub, defaultWindow: entry.window, index: directBuckets.count, referenceDate: referenceDate) {
                    directBuckets.append(bucket)
                    break
                }
            }
        }

        if !directBuckets.isEmpty { return directBuckets }

        // Single flat object fallback
        if let single = parseItem(dict, index: 0, referenceDate: referenceDate) {
            return [single]
        }

        return []
    }

    private static func normalizeGroupName(_ raw: String) -> String {
        let lower = raw.lowercased()
        if lower.contains("gemini") { return "Gemini" }
        if lower.contains("claude") && lower.contains("gpt") { return "Claude & GPT" }
        if lower.contains("claude") { return "Claude" }
        return raw
    }

    private static func parseItem(
        _ item: [String: Any],
        defaultModelGroup: String? = nil,
        defaultWindow: QuotaWindowType? = nil,
        defaultNote: String? = nil,
        index: Int,
        referenceDate: Date
    ) -> QuotaBucket? {
        let modelGroup = defaultModelGroup
            ?? (item["model_group"] as? String)
            ?? (item["modelGroup"] as? String)
            ?? (item["group"] as? String)
            ?? (item["model"] as? String)
            ?? (item["name"] as? String)
            ?? (item["label"] as? String)
            ?? "Gemini"

        let rawWindow = (item["window"] as? String)
            ?? (item["window_type"] as? String)
            ?? (item["windowType"] as? String)
            ?? (item["period"] as? String)
            ?? (item["bucket"] as? String)
            ?? (item["name"] as? String)
            ?? ""

        let windowType: QuotaWindowType = defaultWindow ?? (rawWindow.isEmpty ? .fiveHour : TextQuotaParser.detectWindow(in: rawWindow))

        let usedPercent: Double? = extractPercent(from: item)
        let resetAt: Date? = extractResetDate(from: item, referenceDate: referenceDate)

        guard usedPercent != nil || resetAt != nil else { return nil }

        let note = defaultNote ?? (item["description"] as? String)
        let stableID = (item["id"] as? String) ?? "\(modelGroup.lowercased())-\(windowType.rawValue)-\(index)"
        return QuotaBucket(
            id: stableID,
            modelGroup: modelGroup,
            windowType: windowType,
            usedPercent: usedPercent,
            resetAt: resetAt,
            note: note
        )
    }

    private static func extractPercent(from item: [String: Any]) -> Double? {
        for key in ["remaining_fraction", "remainingFraction"] {
            if let num = asDouble(item[key]) {
                let remainingPct = num <= 1.0 ? num * 100.0 : num
                return max(0, min(100, 100 - remainingPct))
            }
        }
        for key in ["used_fraction", "usedFraction"] {
            if let num = asDouble(item[key]) {
                let usedPct = num <= 1.0 ? num * 100.0 : num
                return max(0, min(100, usedPct))
            }
        }
        for key in ["used_percent", "usedPercent", "utilization", "percent_used", "percentUsed"] {
            if let num = asDouble(item[key]) {
                return num <= 1.0 && key == "utilization" ? num * 100.0 : num
            }
        }
        for key in ["remaining_percent", "remainingPercent", "percent_remaining", "percentRemaining"] {
            if let num = asDouble(item[key]) {
                let normalized = num <= 1.0 ? num * 100.0 : num
                return max(0, min(100, 100 - normalized))
            }
        }
        return nil
    }

    private static func extractResetDate(from item: [String: Any], referenceDate: Date) -> Date? {
        for key in ["reset_at", "resetAt", "resets_at", "resetsAt", "reset_time", "resetTime"] {
            if let str = item[key] as? String, let parsed = TextQuotaParser.extractResetDate(in: str, referenceDate: referenceDate) {
                return parsed
            }
            if let epoch = asDouble(item[key]), epoch > 1_000_000_000 {
                return Date(timeIntervalSince1970: epoch)
            }
        }
        for key in ["reset_in_seconds", "resetInSeconds", "resets_in_seconds", "ttl_seconds"] {
            if let secs = asDouble(item[key]), secs >= 0 {
                return referenceDate.addingTimeInterval(secs)
            }
        }
        return nil
    }

    private static func asDouble(_ value: Any?) -> Double? {
        if let d = value as? Double { return d }
        if let i = value as? Int { return Double(i) }
        if let s = value as? String { return Double(s) }
        return nil
    }
}
