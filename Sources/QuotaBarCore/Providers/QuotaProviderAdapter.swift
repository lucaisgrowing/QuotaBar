import Foundation

public enum AdapterError: LocalizedError, Sendable {
    case binaryNotFound(name: String, hint: String)
    case commandFailed(exitCode: Int32, stderr: String)
    case parseFailed(detail: String)
    case credentialsNotFound(hint: String)
    case networkError(detail: String)
    case notImplementedYet(hint: String)

    public var errorDescription: String? {
        switch self {
        case .binaryNotFound(let name, let hint):
            return "CLI '\(name)' not found. \(hint)"
        case .commandFailed(let exitCode, let stderr):
            let trimmed = stderr.trimmingCharacters(in: .whitespacesAndNewlines)
            return trimmed.isEmpty
                ? "Command exited with status \(exitCode)."
                : "Command failed (\(exitCode)): \(trimmed)"
        case .parseFailed(let detail):
            return "Could not parse quota response: \(detail)"
        case .credentialsNotFound(let hint):
            return "Credentials not found. \(hint)"
        case .networkError(let detail):
            return "Network request failed: \(detail)"
        case .notImplementedYet(let hint):
            return hint
        }
    }
}

public struct FetchResult: Sendable {
    public var buckets: [QuotaBucket]
    public var source: DataSourceKind

    public init(buckets: [QuotaBucket], source: DataSourceKind) {
        self.buckets = buckets
        self.source = source
    }
}

public protocol QuotaProviderAdapter: Sendable {
    var provider: ProviderKind { get }
    func fetchQuota(for account: Account) async throws -> FetchResult
}

public struct CommandOutput: Sendable {
    public var exitCode: Int32
    public var stdout: String
    public var stderr: String
}

public enum ProcessRunner {
    private static let proxyLock = NSLock()
    nonisolated(unsafe) private static var _globalProxyURL: String = ""

    public static var globalProxyURL: String {
        get {
            proxyLock.lock()
            defer { proxyLock.unlock() }
            return _globalProxyURL
        }
        set {
            proxyLock.lock()
            defer { proxyLock.unlock() }
            _globalProxyURL = newValue.trimmingCharacters(in: .whitespacesAndNewlines)
        }
    }

    public static func resolveExecutable(named name: String, overridePath: String = "") -> String? {
        let trimmed = overridePath.trimmingCharacters(in: .whitespacesAndNewlines)
        if !trimmed.isEmpty {
            let expanded = NSString(string: trimmed).expandingTildeInPath
            if FileManager.default.isExecutableFile(atPath: expanded) {
                return expanded
            }
            return nil
        }

        let home = NSHomeDirectory()
        var candidates: [String] = [
            "/opt/homebrew/bin/\(name)",
            "/usr/local/bin/\(name)",
            "\(home)/.local/bin/\(name)",
            "\(home)/.antigravity/bin/\(name)",
            "\(home)/.npm-global/bin/\(name)"
        ]

        if let pathEnv = ProcessInfo.processInfo.environment["PATH"] {
            for dir in pathEnv.split(separator: ":") {
                candidates.append("\(dir)/\(name)")
            }
        }

        // Also scan ~/.nvm/versions/node/*/bin so GUI-launched .app finds node CLIs (e.g. codex)
        let nvmDir = "\(home)/.nvm/versions/node"
        if let versions = try? FileManager.default.contentsOfDirectory(atPath: nvmDir) {
            for v in versions.sorted().reversed() {
                candidates.append("\(nvmDir)/\(v)/bin/\(name)")
            }
        }

        for candidate in candidates {
            if FileManager.default.isExecutableFile(atPath: candidate) {
                return candidate
            }
        }
        return nil
    }

    public static func run(
        executablePath: String,
        arguments: [String],
        environmentOverrides: [String: String] = [:],
        timeoutSeconds: TimeInterval = 20
    ) async throws -> CommandOutput {
        try await withCheckedThrowingContinuation { continuation in
            let process = Process()
            process.executableURL = URL(fileURLWithPath: executablePath)
            process.arguments = arguments

            var env = ProcessInfo.processInfo.environment
            let proxy = ProcessRunner.globalProxyURL
            if !proxy.isEmpty {
                env["HTTP_PROXY"] = proxy
                env["HTTPS_PROXY"] = proxy
                env["ALL_PROXY"] = proxy
                env["http_proxy"] = proxy
                env["https_proxy"] = proxy
                env["all_proxy"] = proxy
            }
            for (k, v) in environmentOverrides {
                env[k] = v
            }
            process.environment = env

            let stdoutPipe = Pipe()
            let stderrPipe = Pipe()
            process.standardOutput = stdoutPipe
            process.standardError = stderrPipe

            let flag = LockedFlag()

            let timer = DispatchSource.makeTimerSource(queue: .global(qos: .utility))
            timer.schedule(deadline: .now() + timeoutSeconds)
            timer.setEventHandler {
                if !flag.isFinished && process.isRunning {
                    process.terminate()
                }
            }
            timer.resume()

            process.terminationHandler = { proc in
                timer.cancel()
                guard flag.markFinished() else { return }

                let outData = stdoutPipe.fileHandleForReading.readDataToEndOfFile()
                let errData = stderrPipe.fileHandleForReading.readDataToEndOfFile()
                let outStr = String(data: outData, encoding: .utf8) ?? ""
                let errStr = String(data: errData, encoding: .utf8) ?? ""
                continuation.resume(returning: CommandOutput(
                    exitCode: proc.terminationStatus,
                    stdout: outStr,
                    stderr: errStr
                ))
            }

            do {
                try process.run()
            } catch {
                timer.cancel()
                if flag.markFinished() {
                    continuation.resume(throwing: error)
                }
            }
        }
    }
}

private final class LockedFlag: @unchecked Sendable {
    private let lock = NSLock()
    private var finished = false

    var isFinished: Bool {
        lock.lock()
        defer { lock.unlock() }
        return finished
    }

    func markFinished() -> Bool {
        lock.lock()
        defer { lock.unlock() }
        if finished { return false }
        finished = true
        return true
    }
}

public final class AdapterRegistry: Sendable {
    private let adapters: [ProviderKind: any QuotaProviderAdapter]

    public init(adapters: [any QuotaProviderAdapter] = [
        AntigravityAdapter(),
        ClaudeAdapter(),
        OpenAIAdapter()
    ]) {
        var map: [ProviderKind: any QuotaProviderAdapter] = [:]
        for adapter in adapters {
            map[adapter.provider] = adapter
        }
        self.adapters = map
    }

    public func adapter(for provider: ProviderKind) -> (any QuotaProviderAdapter)? {
        adapters[provider]
    }
}
