import AppKit
import Foundation
import QuotaBarCore

/// Manages automatic isolated profile directories and launches interactive CLI OAuth login
/// in Terminal.app — automatically installing the official CLI first if not yet installed.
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

    static func installCommand(for provider: ProviderKind) -> String {
        switch provider {
        case .antigravity:
            return "curl -fsSL https://antigravity.google/cli/install.sh | bash"
        case .claude:
            return "curl -fsSL https://claude.ai/install.sh | bash"
        case .openai:
            return "npm install -g @openai/codex"
        }
    }

    static func loginCommand(for account: Account) -> String {
        let resolvedBin = ProcessRunner.resolveExecutable(
            named: account.provider.defaultBinaryName,
            overridePath: account.cliBinaryPath
        )

        let binName = resolvedBin.map(shellQuote) ?? account.provider.defaultBinaryName
        let trimmedProfile = account.profilePath.trimmingCharacters(in: .whitespacesAndNewlines)
        let expandedProfile = trimmedProfile.isEmpty
            ? ""
            : NSString(string: trimmedProfile).expandingTildeInPath

        var launchCmd: String
        switch account.provider {
        case .antigravity:
            launchCmd = expandedProfile.isEmpty
                ? binName
                : "mkdir -p \(shellQuote(expandedProfile)) && HOME=\(shellQuote(expandedProfile)) \(binName)"
        case .claude:
            launchCmd = expandedProfile.isEmpty
                ? binName
                : "mkdir -p \(shellQuote(expandedProfile)) && CLAUDE_CONFIG_DIR=\(shellQuote(expandedProfile)) \(binName)"
        case .openai:
            launchCmd = expandedProfile.isEmpty
                ? binName
                : "mkdir -p \(shellQuote(expandedProfile)) && CODEX_HOME=\(shellQuote(expandedProfile)) \(binName)"
        }

        var proxyPrefix = ""
        let proxy = ProcessRunner.globalProxyURL
        if !proxy.isEmpty {
            let qp = shellQuote(proxy)
            proxyPrefix = "export HTTP_PROXY=\(qp) HTTPS_PROXY=\(qp) ALL_PROXY=\(qp) && "
        }

        // If the CLI isn't installed yet, install it automatically first and then run login!
        if resolvedBin == nil {
            let install = installCommand(for: account.provider)
            return "\(proxyPrefix)echo '未检测到 \(account.provider.defaultBinaryName)，正在自动安装 \(account.provider.displayName) CLI...' && \(install) && export PATH=\"$HOME/.local/bin:$PATH\" && echo '安装完成，正在启动账号登录...' && \(launchCmd)"
        }

        return "\(proxyPrefix)\(launchCmd)"
    }

    /// Opens macOS Terminal.app and runs the install (if needed) + isolated login command.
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
