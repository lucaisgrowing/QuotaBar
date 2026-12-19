import AppKit
import Foundation
import QuotaBarCore

/// Manages automatic isolated profile directories and launches interactive CLI OAuth login
/// in Terminal.app so users can sign in multiple accounts with one click.
@MainActor
enum ProfileLoginHelper {
    static func defaultIsolatedProfilePath(for provider: ProviderKind, accountID: UUID) -> String {
        let appSupport = FileManager.default.urls(
            for: .applicationSupportDirectory,
            in: .userDomainMask
        ).first ?? URL(fileURLWithPath: NSHomeDirectory()).appendingPathComponent("Library/Application Support")
        let shortID = String(accountID.uuidString.prefix(8)).lowercased()
        let dir = appSupport
            .appendingPathComponent("QuotaBar", isDirectory: true)
            .appendingPathComponent("profiles", isDirectory: true)
            .appendingPathComponent("\(provider.rawValue)-\(shortID)", isDirectory: true)
        return dir.path
    }

    static func loginCommand(for account: Account) -> String {
        let bin = ProcessRunner.resolveExecutable(
            named: account.provider.defaultBinaryName,
            overridePath: account.cliBinaryPath
        ) ?? account.provider.defaultBinaryName

        let trimmedProfile = account.profilePath.trimmingCharacters(in: .whitespacesAndNewlines)
        let expandedProfile = trimmedProfile.isEmpty
            ? ""
            : NSString(string: trimmedProfile).expandingTildeInPath

        let quotedBin = shellQuote(bin)
        switch account.provider {
        case .antigravity:
            if expandedProfile.isEmpty {
                return "\(quotedBin)"
            }
            return "mkdir -p \(shellQuote(expandedProfile)) && HOME=\(shellQuote(expandedProfile)) \(quotedBin)"
        case .claude:
            if expandedProfile.isEmpty {
                return "\(quotedBin)"
            }
            return "mkdir -p \(shellQuote(expandedProfile)) && CLAUDE_CONFIG_DIR=\(shellQuote(expandedProfile)) \(quotedBin)"
        case .openai:
            if expandedProfile.isEmpty {
                return "\(quotedBin)"
            }
            return "mkdir -p \(shellQuote(expandedProfile)) && CODEX_HOME=\(shellQuote(expandedProfile)) \(quotedBin)"
        }
    }

    /// Opens macOS Terminal.app and runs the isolated login command for this account.
    static func launchLoginInTerminal(for account: Account) {
        let cmd = loginCommand(for: account)
        let escaped = cmd
            .replacingOccurrences(of: "\\", with: "\\\\")
            .replacingOccurrences(of: "\"", with: "\\\"")

        let script = """
        tell application "Terminal"
            activate
            do script "\(escaped)"
        end tell
        """

        let proc = Process()
        proc.executableURL = URL(fileURLWithPath: "/usr/bin/osascript")
        proc.arguments = ["-e", script]
        try? proc.run()
    }

    private static func shellQuote(_ s: String) -> String {
        "'" + s.replacingOccurrences(of: "'", with: "'\\''") + "'"
    }
}
