import Foundation

/// Experimental source for Antigravity accounts that `agy usage` refuses
/// ("not available in your location" eligibility check) but that work through T3 Code's ACP login.
///
/// It reads the OAuth access token T3 Code keeps on disk (read-only, never written back or stored)
/// and calls `v1internal:fetchAvailableModels`, which returns a per-model `quotaInfo`
/// (`remainingFraction` + `resetTime`). Only the 5h window is exposed by this endpoint — no weekly.
public enum AntigravityT3TokenClient {
    static let baseURL = "https://cloudcode-pa.googleapis.com/v1internal"

    // MARK: - Public

    public static func fetchBuckets(for account: Account? = nil, now: Date = .now) async throws -> [QuotaBucket] {
        guard let tokenPath = locateTokenFile(for: account) else {
            throw AdapterError.credentialsNotFound(
                hint: "未找到该账号在 T3 Code 中的登录凭据，请先在 T3 Code 里登录 Antigravity。"
            )
        }
        let accessToken = try readAccessToken(at: tokenPath, now: now)

        // 1. Summary: same groups / weekly + 5h buckets that `agy usage --json` prints.
        let summaryData = try await post("retrieveUserQuotaSummary", token: accessToken)
        var buckets = try parseSummary(summaryData, now: now)

        // 2. Per-model quota: used to fill in groups the summary doesn't list (e.g. Gemini, 5h only).
        if let perModel = try? await post("retrieveUserQuota", token: accessToken) {
            let extra = parsePerModel(perModel, now: now)
            for bucket in extra where !buckets.contains(where: { $0.modelGroup == bucket.modelGroup }) {
                buckets.append(bucket)
            }
        }

        guard !buckets.isEmpty else {
            throw AdapterError.parseFailed(detail: "接口没有返回任何额度信息。")
        }
        return buckets
    }

    private static func post(_ method: String, token: String) async throws -> Data {
        var request = URLRequest(url: URL(string: "\(baseURL):\(method)")!)
        request.httpMethod = "POST"
        request.timeoutInterval = 20
        request.httpBody = Data("{}".utf8)
        request.setValue("Bearer \(token)", forHTTPHeaderField: "Authorization")
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        request.setValue("antigravity", forHTTPHeaderField: "User-Agent")

        let (data, response): (Data, URLResponse)
        do {
            (data, response) = try await URLSession.shared.data(for: request)
        } catch {
            throw AdapterError.networkError(detail: error.localizedDescription)
        }
        if let http = response as? HTTPURLResponse, http.statusCode != 200 {
            if http.statusCode == 401 || http.statusCode == 403 {
                throw AdapterError.credentialsNotFound(
                    hint: "T3 Code 的登录态已失效（HTTP \(http.statusCode)），请打开 T3 Code 使用一次 Antigravity 后再刷新。"
                )
            }
            throw AdapterError.networkError(detail: "HTTP \(http.statusCode)")
        }
        return data
    }

    // MARK: - Token file

    static func locateTokenFile(
        for account: Account? = nil,
        homeDirectory: String = NSHomeDirectory()
    ) -> String? {
        let targetEmail = account?.email.trimmingCharacters(in: .whitespacesAndNewlines).lowercased() ?? ""
        let snapshotPath: String? = {
            guard let raw = account?.profilePath.trimmingCharacters(in: .whitespacesAndNewlines),
                  !raw.isEmpty else { return nil }
            let expanded = NSString(string: raw).expandingTildeInPath
            let candidate = (expanded as NSString).appendingPathComponent(LocalAccountDiscoverer.t3SnapshotFilename)
            return FileManager.default.fileExists(atPath: candidate) ? candidate : nil
        }()

        // 1. Check live T3 token files; if account has an email, require an exact email match
        //    so switching accounts in T3 never leaks another account's quota onto this card.
        let base = (homeDirectory as NSString).appendingPathComponent(".t3/userdata/providers/antigravity")
        if let dirs = try? FileManager.default.contentsOfDirectory(atPath: base) {
            var bestMatch: (path: String, date: Date)?
            var bestAny: (path: String, date: Date)?
            for dir in dirs {
                let path = "\(base)/\(dir)/antigravity-acp/antigravity-oauth-token"
                guard let attrs = try? FileManager.default.attributesOfItem(atPath: path),
                      let date = attrs[.modificationDate] as? Date else { continue }
                if bestAny == nil || date > bestAny!.date { bestAny = (path, date) }
                if !targetEmail.isEmpty,
                   let data = FileManager.default.contents(atPath: path),
                   let email = LocalAccountDiscoverer.extractAntigravityEmailIfValidOAuth(from: data)?.lowercased(),
                   email == targetEmail {
                    if bestMatch == nil || date > bestMatch!.date { bestMatch = (path, date) }
                }
            }
            if let matched = bestMatch {
                return matched.path
            }
            if targetEmail.isEmpty, snapshotPath == nil, let any = bestAny {
                return any.path
            }
        }

        // 2. Fall back to this account's isolated snapshot (preserved after switching away in T3).
        return snapshotPath
    }

    static func readAccessToken(at path: String, now: Date) throws -> String {
        guard let data = FileManager.default.contents(atPath: path) else {
            throw AdapterError.credentialsNotFound(hint: "无法读取 T3 Code 登录文件。")
        }
        return try accessToken(fromTokenFile: data, now: now)
    }

    /// The `token` field is either a JSON object or a Python-repr style string (`{'access_token': '…'}`).
    static func accessToken(fromTokenFile data: Data, now: Date) throws -> String {
        guard let root = try? JSONSerialization.jsonObject(with: data) as? [String: Any] else {
            throw AdapterError.parseFailed(detail: "T3 登录文件格式无法识别。")
        }
        var tokenObj: [String: Any]?
        if let obj = root["token"] as? [String: Any] {
            tokenObj = obj
        } else if let str = root["token"] as? String {
            let candidates = [str, str.replacingOccurrences(of: "'", with: "\"")
                .replacingOccurrences(of: "None", with: "null")
                .replacingOccurrences(of: "True", with: "true")
                .replacingOccurrences(of: "False", with: "false")]
            for c in candidates {
                if let d = c.data(using: .utf8),
                   let obj = try? JSONSerialization.jsonObject(with: d) as? [String: Any] {
                    tokenObj = obj
                    break
                }
            }
        }
        guard let tokenObj, let access = tokenObj["access_token"] as? String, !access.isEmpty else {
            throw AdapterError.parseFailed(detail: "T3 登录文件里没有 access_token。")
        }
        if let expiry = tokenObj["expiry"] as? String, let date = parseISODate(expiry), date <= now {
            throw AdapterError.credentialsNotFound(
                hint: "T3 Code 的登录态已过期（约 1 小时有效），请打开 T3 Code 使用一次 Antigravity 后再刷新。"
            )
        }
        return access
    }

    // MARK: - Parsing

    static func groupName(from raw: String) -> String {
        let lower = raw.lowercased()
        if lower.contains("claude") || lower.contains("gpt") || lower.contains("openai") { return "Claude & GPT" }
        if lower.contains("gemini") { return "Gemini" }
        return raw
    }

    /// `retrieveUserQuotaSummary`: `{ groups: [{ displayName, description, buckets: [{ window, resetTime, remainingFraction }] }] }`
    public static func parseSummary(_ data: Data, now: Date = .now) throws -> [QuotaBucket] {
        guard let root = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
              let groups = root["groups"] as? [[String: Any]] else {
            throw AdapterError.parseFailed(detail: "retrieveUserQuotaSummary 返回格式无法识别。")
        }
        var out: [QuotaBucket] = []
        for group in groups {
            let name = groupName(from: (group["displayName"] as? String) ?? "Gemini")
            let note = (group["description"] as? String)?.trimmingCharacters(in: .whitespacesAndNewlines)
            for b in (group["buckets"] as? [[String: Any]]) ?? [] {
                let window = ((b["window"] as? String) ?? (b["bucketId"] as? String) ?? "").lowercased()
                let type: QuotaWindowType = window.contains("week") ? .weekly
                    : (window.contains("5h") || window.contains("five")) ? .fiveHour : .custom
                let reset = (b["resetTime"] as? String).flatMap(parseISODate)
                let remaining = remainingFraction(b["remainingFraction"], reset: reset, now: now)
                out.append(QuotaBucket(
                    id: "t3-\(name.lowercased().replacingOccurrences(of: " ", with: "-"))-\(type.rawValue)",
                    modelGroup: name,
                    windowType: type,
                    usedPercent: (1 - remaining) * 100,
                    resetAt: reset,
                    note: note
                ))
            }
        }
        return out
    }

    /// `retrieveUserQuota`: `{ buckets: [{ modelId, resetTime, remainingFraction }] }` — 5h only, no weekly.
    /// Collapsed into one bucket per group (lowest remaining wins).
    public static func parsePerModel(_ data: Data, now: Date = .now) -> [QuotaBucket] {
        guard let root = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
              let items = root["buckets"] as? [[String: Any]] else { return [] }
        var best: [String: (remaining: Double, reset: Date?)] = [:]
        for item in items {
            guard let modelId = item["modelId"] as? String else { continue }
            // Skip internal helper models (e.g. `tab_flash_lite_preview` autocomplete) — only user-facing groups.
            let lower = modelId.lowercased()
            guard lower.hasPrefix("gemini") || lower.hasPrefix("claude") || lower.hasPrefix("gpt") else { continue }
            let name = groupName(from: lower.hasPrefix("gemini") ? "Gemini" : modelId)
            let reset = (item["resetTime"] as? String).flatMap(parseISODate)
            let remaining = remainingFraction(item["remainingFraction"], reset: reset, now: now)
            if best[name] == nil || remaining < best[name]!.remaining {
                best[name] = (remaining, reset)
            }
        }
        return best.keys.sorted().map { name in
            let e = best[name]!
            return QuotaBucket(
                id: "t3-\(name.lowercased().replacingOccurrences(of: " ", with: "-"))-5h",
                modelGroup: name,
                windowType: .fiveHour,
                usedPercent: (1 - e.remaining) * 100,
                resetAt: e.reset,
                note: "\(name) 组所有模型共享此 5h 池（该接口不提供 \(name) 周限额）"
            )
        }
    }

    private static func remainingFraction(_ raw: Any?, reset: Date?, now: Date) -> Double {
        if let f = (raw as? NSNumber)?.doubleValue { return max(0, min(1, f)) }
        if let reset, reset <= now { return 1 }   // window just rolled over
        return 0                                  // field omitted by the server == 0
    }

    static func parseISODate(_ s: String) -> Date? {
        let f = ISO8601DateFormatter()
        f.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
        if let d = f.date(from: s) { return d }
        f.formatOptions = [.withInternetDateTime]
        return f.date(from: s)
    }
}
