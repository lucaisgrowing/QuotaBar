import Foundation

/// Extensible adapter for OpenAI / Codex CLI accounts.
/// Supports `CODEX_HOME` isolation and reads status/rate-limit snapshots when available.
public struct OpenAIAdapter: QuotaProviderAdapter {
    public let provider: ProviderKind = .openai

    public init() {}

    public func fetchQuota(for account: Account) async throws -> FetchResult {
        guard let binary = ProcessRunner.resolveExecutable(
            named: provider.defaultBinaryName,
            overridePath: account.cliBinaryPath
        ) else {
            throw AdapterError.binaryNotFound(
                name: "codex",
                hint: "Install OpenAI Codex CLI or use Paste / Manual update for ChatGPT/Codex limits."
            )
        }

        var env: [String: String] = [:]
        let trimmedProfile = account.profilePath.trimmingCharacters(in: .whitespacesAndNewlines)
        if !trimmedProfile.isEmpty {
            env["CODEX_HOME"] = NSString(string: trimmedProfile).expandingTildeInPath
        }

        // Attempt non-interactive status query if supported by the installed Codex CLI version.
        let output = try await ProcessRunner.run(
            executablePath: binary,
            arguments: ["status", "--json"],
            environmentOverrides: env,
            timeoutSeconds: 12
        )

        if output.exitCode == 0 {
            if let buckets = try? AntigravityUsageParser.parse(output.stdout), !buckets.isEmpty {
                return FetchResult(buckets: buckets, source: .cli)
            }
        }

        throw AdapterError.notImplementedYet(
            hint: "Auto-fetch for this Codex CLI version isn't available yet. Use 'Paste Output' from `/status` or chatgpt.com/codex/settings/usage."
        )
    }
}
