import Foundation
import Security

public enum DiscoverySourceKind: String, Sendable, Equatable {
    case t3Antigravity
    case agyCLI
    case claudeCodeFile
    case claudeCodeKeychain
    case codexAuthFile
}

public struct DiscoveredLogin: Equatable, Sendable {
    public let provider: ProviderKind
    public let email: String
    public let suggestedLabel: String
    public let sourceKind: DiscoverySourceKind
    public let credentialData: Data
    public let sourcePath: String

    public init(
        provider: ProviderKind,
        email: String,
        suggestedLabel: String,
        sourceKind: DiscoverySourceKind,
        credentialData: Data,
        sourcePath: String
    ) {
        self.provider = provider
        self.email = email
        self.suggestedLabel = suggestedLabel
        self.sourceKind = sourceKind
        self.credentialData = credentialData
        self.sourcePath = sourcePath
    }

    public var identityKey: String {
        "\(provider.rawValue):\(email.trimmingCharacters(in: .whitespacesAndNewlines).lowercased())"
    }
}

public struct DiscoveryReconcileResult: Equatable, Sendable {
    public let accounts: [Account]
    public let addedAccountIDs: [UUID]
    public let updatedAccountIDs: [UUID]
    public let discoveredCount: Int
}

/// Discovers official subscription OAuth logins from local harnesses (T3 Code, `agy` CLI,
/// Claude Code, OpenAI Codex) and snapshots their credential JSON into QuotaBar's own
/// isolated profile directories so switching accounts preserves previously tracked accounts.
///
/// Only official subscription OAuth credentials are tracked; API-key / third-party relay
/// configurations are intentionally ignored.
public enum LocalAccountDiscoverer {
    public static let t3SnapshotFilename = "t3-antigravity-oauth-token.json"

    public static var defaultProfilesRoot: URL {
        let appSupport = FileManager.default.urls(
            for: .applicationSupportDirectory,
            in: .userDomainMask
        ).first ?? URL(fileURLWithPath: NSHomeDirectory()).appendingPathComponent("Library/Application Support")
        return appSupport
            .appendingPathComponent("QuotaBar", isDirectory: true)
            .appendingPathComponent("profiles", isDirectory: true)
    }

    public static func identityKey(for account: Account) -> String? {
        let normalized = account.email.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        guard !normalized.isEmpty else { return nil }
        return "\(account.provider.rawValue):\(normalized)"
    }

    /// Scans all supported official subscription login locations on this machine.
    public static func scan(
        homeDirectory: String = NSHomeDirectory(),
        includeKeychain: Bool = true
    ) -> [DiscoveredLogin] {
        var results: [DiscoveredLogin] = []
        results.append(contentsOf: scanAntigravityCLI(homeDirectory: homeDirectory))
        results.append(contentsOf: scanAntigravityT3(homeDirectory: homeDirectory))
        results.append(contentsOf: scanClaudeCode(homeDirectory: homeDirectory, includeKeychain: includeKeychain))
        results.append(contentsOf: scanCodexOpenAI(homeDirectory: homeDirectory))
        return results
    }

    /// Reconciles discovered logins into the existing account list, writing isolated credential
    /// snapshots (`0600`) for both new and existing matching accounts. Never deletes existing accounts.
    public static func reconcile(
        discovered: [DiscoveredLogin],
        into existingAccounts: [Account],
        profilesRoot: URL = defaultProfilesRoot,
        dismissedKeys: Set<String> = []
    ) -> DiscoveryReconcileResult {
        var accounts = existingAccounts
        var addedIDs: [UUID] = []
        var updatedIDs: [UUID] = []

        for item in discovered {
            let normalizedEmail = item.email.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
            guard !normalizedEmail.isEmpty else { continue }

            if let idx = accounts.firstIndex(where: {
                $0.provider == item.provider &&
                $0.email.trimmingCharacters(in: .whitespacesAndNewlines).lowercased() == normalizedEmail
            }) {
                var account = accounts[idx]
                let profileDir = ensureIsolatedProfilePath(for: &account, profilesRoot: profilesRoot)
                let didWrite = writeSnapshot(for: item, intoProfileDir: profileDir)

                // Keep existing mode intact; only fill in T3 mode if this account has never been configured
                // and has no CLI token in its profile.
                if item.sourceKind == .t3Antigravity && account.useT3Token == nil && !hasCLIToken(inProfileDir: profileDir) {
                    account.useT3Token = true
                }

                if account != accounts[idx] || didWrite {
                    accounts[idx] = account
                    if !updatedIDs.contains(account.id) {
                        updatedIDs.append(account.id)
                    }
                }
            } else {
                guard !dismissedKeys.contains(item.identityKey) else { continue }

                var newAccount = Account(
                    provider: item.provider,
                    label: item.suggestedLabel,
                    email: item.email,
                    lastSource: item.sourceKind == .agyCLI ? .cli : .oauth,
                    useT3Token: item.sourceKind == .t3Antigravity ? true : nil
                )
                let profileDir = ensureIsolatedProfilePath(for: &newAccount, profilesRoot: profilesRoot)
                _ = writeSnapshot(for: item, intoProfileDir: profileDir)
                accounts.append(newAccount)
                addedIDs.append(newAccount.id)
            }
        }

        return DiscoveryReconcileResult(
            accounts: accounts,
            addedAccountIDs: addedIDs,
            updatedAccountIDs: updatedIDs,
            discoveredCount: discovered.count
        )
    }

    /// Safely removes an account's isolated snapshot directory ONLY if it lives inside `profilesRoot`.
    public static func removeSnapshotDirectoryIfManaged(
        profilePath: String,
        profilesRoot: URL = defaultProfilesRoot
    ) {
        let trimmed = profilePath.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return }
        let expanded = URL(fileURLWithPath: NSString(string: trimmed).expandingTildeInPath).standardizedFileURL
        let root = profilesRoot.standardizedFileURL
        let rootPrefix = root.path.hasSuffix("/") ? root.path : root.path + "/"
        guard expanded.path.hasPrefix(rootPrefix) else { return }
        try? FileManager.default.removeItem(at: expanded)
    }

    // MARK: - Provider Scanners

    static func scanAntigravityT3(homeDirectory: String) -> [DiscoveredLogin] {
        let base = (homeDirectory as NSString).appendingPathComponent(".t3/userdata/providers/antigravity")
        guard let dirs = try? FileManager.default.contentsOfDirectory(atPath: base) else { return [] }

        var found: [(login: DiscoveredLogin, mtime: Date)] = []
        for dir in dirs {
            let path = "\(base)/\(dir)/antigravity-acp/antigravity-oauth-token"
            guard let data = FileManager.default.contents(atPath: path),
                  let email = extractAntigravityEmailIfValidOAuth(from: data) else {
                continue
            }
            let mtime = (try? FileManager.default.attributesOfItem(atPath: path)[.modificationDate] as? Date) ?? .distantPast
            found.append((
                DiscoveredLogin(
                    provider: .antigravity,
                    email: email,
                    suggestedLabel: labelFromEmail(email),
                    sourceKind: .t3Antigravity,
                    credentialData: data,
                    sourcePath: path
                ),
                mtime
            ))
        }
        return found.sorted { $0.mtime > $1.mtime }.map(\.login)
    }

    static func scanAntigravityCLI(homeDirectory: String) -> [DiscoveredLogin] {
        let path = (homeDirectory as NSString)
            .appendingPathComponent(".gemini/antigravity-cli/antigravity-oauth-token-unified")
        guard let data = FileManager.default.contents(atPath: path),
              let email = extractAntigravityEmailIfValidOAuth(from: data) else {
            return []
        }
        return [
            DiscoveredLogin(
                provider: .antigravity,
                email: email,
                suggestedLabel: labelFromEmail(email),
                sourceKind: .agyCLI,
                credentialData: data,
                sourcePath: path
            )
        ]
    }

    static func scanClaudeCode(homeDirectory: String, includeKeychain: Bool) -> [DiscoveredLogin] {
        let credPath = (homeDirectory as NSString).appendingPathComponent(".claude/.credentials.json")
        if let data = FileManager.default.contents(atPath: credPath),
           let login = parseClaudeOAuth(data: data, homeDirectory: homeDirectory, sourceKind: .claudeCodeFile, sourcePath: credPath) {
            return [login]
        }

        if includeKeychain,
           let keychainData = readClaudeKeychainCredentials(),
           let login = parseClaudeOAuth(data: keychainData, homeDirectory: homeDirectory, sourceKind: .claudeCodeKeychain, sourcePath: "keychain://Claude Code-credentials") {
            return [login]
        }

        return []
    }

    static func scanCodexOpenAI(homeDirectory: String) -> [DiscoveredLogin] {
        let authPath = (homeDirectory as NSString).appendingPathComponent(".codex/auth.json")
        guard let data = FileManager.default.contents(atPath: authPath),
              let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
              let tokens = json["tokens"] as? [String: Any],
              let accessToken = tokens["access_token"] as? String,
              !accessToken.isEmpty else {
            return []
        }

        // Only official ChatGPT OAuth subscriptions (skip pure OPENAI_API_KEY / relay configs).
        let email = (tokens["id_token"] as? String).flatMap(extractEmailFromJWT)
            ?? (json["email"] as? String)
            ?? "chatgpt-codex"
        let trimmedEmail = email.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmedEmail.isEmpty else { return [] }

        return [
            DiscoveredLogin(
                provider: .openai,
                email: trimmedEmail,
                suggestedLabel: labelFromEmail(trimmedEmail),
                sourceKind: .codexAuthFile,
                credentialData: data,
                sourcePath: authPath
            )
        ]
    }

    // MARK: - Parsers & Snapshot Helpers

    static func extractAntigravityEmailIfValidOAuth(from data: Data) -> String? {
        guard let root = try? JSONSerialization.jsonObject(with: data) as? [String: Any] else {
            return nil
        }
        guard let rawEmail = root["id_token_email"] as? String else { return nil }
        let email = rawEmail.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !email.isEmpty else { return nil }

        // Ensure it actually contains an OAuth access_token (not an empty or invalid stub).
        if let tokenObj = root["token"] as? [String: Any],
           let access = tokenObj["access_token"] as? String,
           !access.isEmpty {
            return email
        }
        if let tokenStr = root["token"] as? String,
           tokenStr.contains("access_token") {
            return email
        }
        return nil
    }

    private static func parseClaudeOAuth(
        data: Data,
        homeDirectory: String,
        sourceKind: DiscoverySourceKind,
        sourcePath: String
    ) -> DiscoveredLogin? {
        guard let root = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
              let oauth = root["claudeAiOauth"] as? [String: Any],
              let accessToken = oauth["accessToken"] as? String,
              !accessToken.isEmpty else {
            return nil
        }

        let email = (oauth["email"] as? String)
            ?? (root["email"] as? String)
            ?? readClaudeConfigEmail(homeDirectory: homeDirectory)
            ?? "claude-subscription"
        let trimmedEmail = email.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmedEmail.isEmpty else { return nil }

        return DiscoveredLogin(
            provider: .claude,
            email: trimmedEmail,
            suggestedLabel: labelFromEmail(trimmedEmail),
            sourceKind: sourceKind,
            credentialData: data,
            sourcePath: sourcePath
        )
    }

    private static func readClaudeConfigEmail(homeDirectory: String) -> String? {
        let path = (homeDirectory as NSString).appendingPathComponent(".claude.json")
        guard let data = FileManager.default.contents(atPath: path),
              let root = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
              let oauthAccount = root["oauthAccount"] as? [String: Any],
              let email = oauthAccount["emailAddress"] as? String,
              !email.isEmpty else {
            return nil
        }
        return email
    }

    private static func readClaudeKeychainCredentials() -> Data? {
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

    static func extractEmailFromJWT(_ jwt: String) -> String? {
        let parts = jwt.split(separator: ".")
        guard parts.count >= 2 else { return nil }
        var base64 = String(parts[1])
            .replacingOccurrences(of: "-", with: "+")
            .replacingOccurrences(of: "_", with: "/")
        let remainder = base64.count % 4
        if remainder > 0 {
            base64 += String(repeating: "=", count: 4 - remainder)
        }
        guard let payloadData = Data(base64Encoded: base64),
              let payload = try? JSONSerialization.jsonObject(with: payloadData) as? [String: Any] else {
            return nil
        }
        if let email = payload["email"] as? String, !email.isEmpty {
            return email
        }
        if let profile = payload["https://api.openai.com/profile"] as? [String: Any],
           let email = profile["email"] as? String, !email.isEmpty {
            return email
        }
        return nil
    }

    private static func ensureIsolatedProfilePath(for account: inout Account, profilesRoot: URL) -> URL {
        let trimmed = account.profilePath.trimmingCharacters(in: .whitespacesAndNewlines)
        if !trimmed.isEmpty {
            return URL(fileURLWithPath: NSString(string: trimmed).expandingTildeInPath)
        }
        let shortID = account.id.uuidString.prefix(8).lowercased()
        let dir = profilesRoot.appendingPathComponent("\(account.provider.rawValue)-\(shortID)", isDirectory: true)
        account.profilePath = dir.path
        return dir
    }

    private static func hasCLIToken(inProfileDir profileDir: URL) -> Bool {
        let cliToken = profileDir
            .appendingPathComponent(".gemini/antigravity-cli/antigravity-oauth-token-unified")
        return FileManager.default.fileExists(atPath: cliToken.path)
    }

    @discardableResult
    private static func writeSnapshot(for item: DiscoveredLogin, intoProfileDir profileDir: URL) -> Bool {
        let dest: URL
        switch item.sourceKind {
        case .t3Antigravity:
            dest = profileDir.appendingPathComponent(t3SnapshotFilename)
        case .agyCLI:
            dest = profileDir
                .appendingPathComponent(".gemini", isDirectory: true)
                .appendingPathComponent("antigravity-cli", isDirectory: true)
                .appendingPathComponent("antigravity-oauth-token-unified")
        case .claudeCodeFile, .claudeCodeKeychain:
            dest = profileDir.appendingPathComponent(".credentials.json")
        case .codexAuthFile:
            dest = profileDir.appendingPathComponent("auth.json")
        }

        if let existing = try? Data(contentsOf: dest), existing == item.credentialData {
            return false
        }

        do {
            try FileManager.default.createDirectory(
                at: dest.deletingLastPathComponent(),
                withIntermediateDirectories: true
            )
            try item.credentialData.write(to: dest, options: .atomic)
            try? FileManager.default.setAttributes([.posixPermissions: 0o600], ofItemAtPath: dest.path)
            return true
        } catch {
            return false
        }
    }

    private static func labelFromEmail(_ email: String) -> String {
        if let at = email.firstIndex(of: "@") {
            let prefix = String(email[..<at])
            if !prefix.isEmpty { return prefix }
        }
        return email
    }
}
