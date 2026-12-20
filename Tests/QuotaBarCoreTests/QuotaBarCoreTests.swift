import Foundation
import Testing
@testable import QuotaBarCore

@Suite("QuotaBarCore Tests")
struct QuotaBarCoreTests {
    @Test("Antigravity JSON array parser extracts 5h and weekly buckets")
    func testAntigravityJSONBuckets() throws {
        let json = """
        {
          "buckets": [
            {
              "model_group": "Gemini",
              "window": "5h",
              "used_percent": 62.5,
              "reset_in_seconds": 5400
            },
            {
              "model_group": "Claude & GPT",
              "window": "weekly",
              "remaining_percent": 25,
              "reset_at": "2026-12-25T00:00:00Z"
            }
          ]
        }
        """
        let ref = Date(timeIntervalSince1970: 1_797_679_200)
        let buckets = try AntigravityUsageParser.parse(json, referenceDate: ref)
        #expect(buckets.count == 2)
        #expect(buckets[0].modelGroup == "Gemini")
        #expect(buckets[0].windowType == .fiveHour)
        #expect(buckets[0].usedPercent == 62.5)
        #expect(buckets[0].resetAt == ref.addingTimeInterval(5400))

        #expect(buckets[1].modelGroup == "Claude & GPT")
        #expect(buckets[1].windowType == .weekly)
        #expect(buckets[1].usedPercent == 75)
        #expect(buckets[1].resetAt != nil)
    }

    @Test("Antigravity real CLI command.data.groups schema parses weekly and 5h buckets")
    func testAntigravityRealCLISchema() throws {
        let json = """
        {
          "status": "SUCCESS",
          "command": {
            "name": "usage",
            "data": {
              "groups": [
                {
                  "name": "Gemini Models",
                  "buckets": [
                    {
                      "id": "gemini-weekly",
                      "name": "Weekly Limit Remaining",
                      "window": "weekly",
                      "remaining_fraction": 0.0034658499,
                      "reset_time": "2026-12-24T15:38:56Z"
                    },
                    {
                      "id": "gemini-5h",
                      "name": "Five Hour Limit Remaining",
                      "window": "5h",
                      "remaining_fraction": 1,
                      "reset_time": "2026-12-19T18:11:27Z"
                    }
                  ]
                },
                {
                  "name": "Claude and GPT models",
                  "buckets": [
                    {
                      "id": "3p-weekly",
                      "name": "Weekly Limit Remaining",
                      "window": "weekly",
                      "remaining_fraction": 1
                    },
                    {
                      "id": "3p-5h",
                      "name": "Five Hour Limit Remaining",
                      "window": "5h",
                      "remaining_fraction": 1
                    }
                  ]
                }
              ]
            }
          }
        }
        """
        let buckets = try AntigravityUsageParser.parse(json)
        #expect(buckets.count == 4)
        #expect(buckets[0].modelGroup == "Gemini")
        #expect(buckets[0].windowType == .weekly)
        #expect((buckets[0].usedPercent ?? 0) > 99.5)
        #expect(buckets[0].resetAt != nil)

        #expect(buckets[1].modelGroup == "Gemini")
        #expect(buckets[1].windowType == .fiveHour)
        #expect(buckets[1].usedPercent == 0)

        #expect(buckets[2].modelGroup == "Claude & GPT")
        #expect(buckets[2].windowType == .weekly)
        #expect(buckets[2].usedPercent == 0)

        #expect(buckets[3].modelGroup == "Claude & GPT")
        #expect(buckets[3].windowType == .fiveHour)
        #expect(buckets[3].usedPercent == 0)
    }

    @Test("Claude OAuth usage parser extracts five_hour and seven_day")
    func testClaudeUsageParser() throws {
        let json = """
        {
          "five_hour": {
            "utilization": 42.0,
            "resets_at": "2026-12-19T16:00:00Z"
          },
          "seven_day": {
            "utilization": 0.85,
            "resets_at": "2026-12-24T00:00:00Z"
          }
        }
        """
        let buckets = try ClaudeUsageParser.parse(Data(json.utf8))
        #expect(buckets.count == 2)
        #expect(buckets[0].windowType == .fiveHour)
        #expect(buckets[0].usedPercent == 42.0)
        #expect(buckets[1].windowType == .weekly)
        #expect(buckets[1].usedPercent == 85.0)
    }

    @Test("TextQuotaParser parses CLI output and rate-limit strings")
    func testTextQuotaParser() {
        let sample = """
        Gemini 5h limit: 80% used, resets in 2h 15m
        Weekly quota: 30% remaining, resets in 3d 4h
        """
        let ref = Date(timeIntervalSince1970: 1_797_679_200)
        let buckets = TextQuotaParser.parse(sample, referenceDate: ref)
        #expect(buckets.count == 2)
        #expect(buckets[0].modelGroup == "Gemini")
        #expect(buckets[0].windowType == .fiveHour)
        #expect(buckets[0].usedPercent == 80)
        #expect(buckets[0].resetAt == ref.addingTimeInterval(2 * 3600 + 15 * 60))

        #expect(buckets[1].windowType == .weekly)
        #expect(buckets[1].usedPercent == 70)
        #expect(buckets[1].resetAt == ref.addingTimeInterval(3 * 86400 + 4 * 3600))
    }

    @Test("Account availability respects exhausted buckets and reset time")
    func testAccountAvailability() {
        let now = Date(timeIntervalSince1970: 1_797_679_200)
        let exhausted = Account(
            provider: .antigravity,
            label: "Pro #1",
            buckets: [
                QuotaBucket(modelGroup: "Gemini", windowType: .fiveHour, usedPercent: 100, resetAt: now.addingTimeInterval(1800))
            ]
        )
        #expect(exhausted.isAvailable(at: now) == false)
        #expect(exhausted.isAvailable(at: now.addingTimeInterval(1801)) == true)
    }

    @Test("AccountStore persists and loads accounts cleanly")
    func testAccountStoreRoundTrip() throws {
        let tmpDir = FileManager.default.temporaryDirectory
            .appendingPathComponent("QuotaBarTests-\(UUID().uuidString)", isDirectory: true)
        let fileURL = tmpDir.appendingPathComponent("accounts.json")
        defer { try? FileManager.default.removeItem(at: tmpDir) }

        let store = AccountStore(fileURL: fileURL)
        let account = Account(
            provider: .antigravity,
            label: "Personal Pro",
            email: "me@example.com",
            plan: "AI Pro",
            profilePath: "/tmp/agy-pro-1",
            buckets: [
                QuotaBucket(modelGroup: "Gemini", windowType: .fiveHour, usedPercent: 40)
            ]
        )
        try store.save([account])
        let loaded = try store.load()
        #expect(loaded.count == 1)
        #expect(loaded[0].label == "Personal Pro")
        #expect(loaded[0].buckets.first?.usedPercent == 40)
    }

    @Test("T3 token client parses summary + per-model quota and python-repr token file")
    func testT3TokenClient() throws {
        let now = Date(timeIntervalSince1970: 1_797_771_000)
        let summary = #"{"groups":[{"displayName":"Claude and GPT models","description":"Models within this group: Claude Opus 5.5","buckets":[{"bucketId":"3p-weekly","window":"weekly","resetTime":"2026-12-27T12:55:21Z","remainingFraction":0.72},{"bucketId":"3p-5h","window":"5h","resetTime":"2026-12-20T17:55:21Z","remainingFraction":0.44}]}]}"#
        let buckets = try AntigravityT3TokenClient.parseSummary(Data(summary.utf8), now: now)
        #expect(buckets.count == 2)
        #expect(buckets.first { $0.windowType == .weekly }?.modelGroup == "Claude & GPT")
        #expect(abs((buckets.first { $0.windowType == .weekly }?.remainingPercent ?? 0) - 72) < 0.01)

        let perModel = #"{"buckets":[{"modelId":"gemini-3-flash","resetTime":"2026-12-20T18:08:06Z","remainingFraction":0.99},{"modelId":"claude-opus-5-5-high","resetTime":"2026-12-20T18:10:15Z","remainingFraction":1},{"modelId":"tab_flash_lite_preview","remainingFraction":1},{"modelId":"tab_jump_flash_lite_preview","remainingFraction":1}]}"#
        let extra = AntigravityT3TokenClient.parsePerModel(Data(perModel.utf8), now: now)
        #expect(extra.contains { $0.modelGroup == "Gemini" && $0.windowType == .fiveHour })
        #expect(extra.count == 2)
        #expect(!extra.contains { $0.modelGroup.hasPrefix("tab_") })

        let tokenFile = #"{"token":"{'access_token': 'abc', 'expiry': '2099-01-01T00:00:00+08:00'}","auth_method":"consumer"}"#
        #expect(try AntigravityT3TokenClient.accessToken(fromTokenFile: Data(tokenFile.utf8), now: now) == "abc")
        let expired = #"{"token":"{'access_token': 'abc', 'expiry': '2020-01-01T00:00:00+08:00'}"}"#
        #expect(throws: AdapterError.self) {
            try AntigravityT3TokenClient.accessToken(fromTokenFile: Data(expired.utf8), now: now)
        }
    }

    @Test("LocalAccountDiscoverer snapshots official logins, keeps old accounts on switch, and ignores API-key relays")
    func testLocalAccountDiscoveryAndSnapshotting() throws {
        let tmp = FileManager.default.temporaryDirectory
            .appendingPathComponent("QuotaBarDiscover-\(UUID().uuidString)", isDirectory: true)
        let fakeHome = tmp.appendingPathComponent("home", isDirectory: true)
        let profilesRoot = tmp.appendingPathComponent("profiles", isDirectory: true)
        defer { try? FileManager.default.removeItem(at: tmp) }

        // 1. T3 Antigravity login (userA)
        let t3Dir = fakeHome.appendingPathComponent(".t3/userdata/providers/antigravity/inst1/antigravity-acp", isDirectory: true)
        try FileManager.default.createDirectory(at: t3Dir, withIntermediateDirectories: true)
        let t3TokenPath = t3Dir.appendingPathComponent("antigravity-oauth-token")
        try Data(#"{"id_token_email":"userA@gmail.com","token":{"access_token":"tokA","expiry":"2099-01-01T00:00:00Z"}}"#.utf8)
            .write(to: t3TokenPath)

        // 2. Claude official OAuth login
        let claudeDir = fakeHome.appendingPathComponent(".claude", isDirectory: true)
        try FileManager.default.createDirectory(at: claudeDir, withIntermediateDirectories: true)
        try Data(#"{"claudeAiOauth":{"accessToken":"claudeTok","email":"c@example.com"}}"#.utf8)
            .write(to: claudeDir.appendingPathComponent(".credentials.json"))

        // 3. Codex API-key-only file (relay/non-subscription) -> MUST be ignored
        let codexDir = fakeHome.appendingPathComponent(".codex", isDirectory: true)
        try FileManager.default.createDirectory(at: codexDir, withIntermediateDirectories: true)
        try Data(#"{"OPENAI_API_KEY":"sk-relay-only"}"#.utf8)
            .write(to: codexDir.appendingPathComponent("auth.json"))

        let firstScan = LocalAccountDiscoverer.scan(homeDirectory: fakeHome.path, includeKeychain: false)
        #expect(firstScan.count == 2)
        #expect(firstScan.contains { $0.provider == .antigravity && $0.email == "userA@gmail.com" })
        #expect(firstScan.contains { $0.provider == .claude && $0.email == "c@example.com" })

        let firstReconcile = LocalAccountDiscoverer.reconcile(
            discovered: firstScan,
            into: [],
            profilesRoot: profilesRoot
        )
        #expect(firstReconcile.accounts.count == 2)
        #expect(firstReconcile.addedAccountIDs.count == 2)

        let userAAccount = try #require(firstReconcile.accounts.first { $0.email == "userA@gmail.com" })
        #expect(userAAccount.useT3Token == true)
        let userASnapshot = URL(fileURLWithPath: userAAccount.profilePath)
            .appendingPathComponent(LocalAccountDiscoverer.t3SnapshotFilename)
        #expect(FileManager.default.fileExists(atPath: userASnapshot.path))

        // 4. Switch T3 to userB -> userA MUST remain preserved and isolated from userB!
        try Data(#"{"id_token_email":"userB@gmail.com","token":{"access_token":"tokB","expiry":"2099-01-01T00:00:00Z"}}"#.utf8)
            .write(to: t3TokenPath)

        let secondScan = LocalAccountDiscoverer.scan(homeDirectory: fakeHome.path, includeKeychain: false)
        let secondReconcile = LocalAccountDiscoverer.reconcile(
            discovered: secondScan,
            into: firstReconcile.accounts,
            profilesRoot: profilesRoot
        )
        #expect(secondReconcile.accounts.count == 3)
        #expect(secondReconcile.accounts.contains { $0.email == "userA@gmail.com" })
        #expect(secondReconcile.accounts.contains { $0.email == "userB@gmail.com" })

        // Verify userA resolves to its own snapshot (tokA), NOT userB's live T3 file (tokB)!
        let resolvedForA = AntigravityT3TokenClient.locateTokenFile(for: userAAccount, homeDirectory: fakeHome.path)
        #expect(resolvedForA == userASnapshot.path)

        // Verify manual delete cleans up managed snapshot dir
        LocalAccountDiscoverer.removeSnapshotDirectoryIfManaged(profilePath: userAAccount.profilePath, profilesRoot: profilesRoot)
        #expect(!FileManager.default.fileExists(atPath: userAAccount.profilePath))
    }

    @Test("LocalAccountDiscoverer scans OpenCode OAuth subscriptions while skipping API-key entries")
    func testOpenCodeOAuthDiscovery() throws {
        let tmp = FileManager.default.temporaryDirectory
            .appendingPathComponent("QuotaBarOpenCode-\(UUID().uuidString)", isDirectory: true)
        let fakeHome = tmp.appendingPathComponent("home", isDirectory: true)
        defer { try? FileManager.default.removeItem(at: tmp) }

        let openCodeDir = fakeHome.appendingPathComponent(".local/share/opencode", isDirectory: true)
        try FileManager.default.createDirectory(at: openCodeDir, withIntermediateDirectories: true)
        try Data("""
        {
          "anthropic": { "type": "oauth", "access": "oc-claude-tok", "refresh": "r1", "email": "dev@anthropic-user.com" },
          "openai": { "type": "api", "key": "sk-relay-ignored" }
        }
        """.utf8).write(to: openCodeDir.appendingPathComponent("auth.json"))

        let found = LocalAccountDiscoverer.scan(homeDirectory: fakeHome.path, includeKeychain: false)
        #expect(found.count == 1)
        #expect(found[0].provider == .claude)
        #expect(found[0].email == "dev@anthropic-user.com")
        #expect(found[0].sourceKind == .openCodeClaude)
    }

    @Test("LocalAccountDiscoverer auto-detects Claude (Pro/Max 5x/20x) and OpenAI (Plus/Pro) plans without overwriting manual notes")
    func testPlanDetectionAndManualPreservation() throws {
        let tmp = FileManager.default.temporaryDirectory
            .appendingPathComponent("QuotaBarPlan-\(UUID().uuidString)", isDirectory: true)
        let fakeHome = tmp.appendingPathComponent("home", isDirectory: true)
        let profilesRoot = tmp.appendingPathComponent("profiles", isDirectory: true)
        defer { try? FileManager.default.removeItem(at: tmp) }

        // Claude Max 20x
        let claudeDir = fakeHome.appendingPathComponent(".claude", isDirectory: true)
        try FileManager.default.createDirectory(at: claudeDir, withIntermediateDirectories: true)
        try Data(#"{"claudeAiOauth":{"accessToken":"t","email":"max20@claude.ai","subscriptionType":"max","rateLimitTier":"default_claude_max_20x"}}"#.utf8)
            .write(to: claudeDir.appendingPathComponent(".credentials.json"))

        // OpenAI Plus via JWT payload
        let jwtPayload = #"{"email":"u@openai.com","https://api.openai.com/auth":{"chatgpt_plan_type":"plus"}}"#
        let b64 = Data(jwtPayload.utf8).base64EncodedString()
            .replacingOccurrences(of: "+", with: "-")
            .replacingOccurrences(of: "/", with: "_")
            .replacingOccurrences(of: "=", with: "")
        let fakeJWT = "eyJhbGciOiJSUzI1NiJ9.\(b64).sig"
        let codexDir = fakeHome.appendingPathComponent(".codex", isDirectory: true)
        try FileManager.default.createDirectory(at: codexDir, withIntermediateDirectories: true)
        try Data(#"{"tokens":{"access_token":"oa-tok","id_token":"\#(fakeJWT)"}}"#.utf8)
            .write(to: codexDir.appendingPathComponent("auth.json"))

        let scanned = LocalAccountDiscoverer.scan(homeDirectory: fakeHome.path, includeKeychain: false)
        let claudeLogin = try #require(scanned.first { $0.provider == .claude })
        #expect(claudeLogin.detectedPlan == "Max 20x")

        let openaiLogin = try #require(scanned.first { $0.provider == .openai })
        #expect(openaiLogin.detectedPlan == "Plus")

        // Existing account with manual plan ("Custom") must NOT be overwritten; blank plan IS filled.
        let existing = [
            Account(provider: .claude, label: "My Claude", email: "max20@claude.ai", plan: "Custom"),
            Account(provider: .openai, label: "My OpenAI", email: "u@openai.com", plan: "")
        ]
        let reconciled = LocalAccountDiscoverer.reconcile(discovered: scanned, into: existing, profilesRoot: profilesRoot)
        #expect(reconciled.accounts.first { $0.provider == .claude }?.plan == "Custom")
        #expect(reconciled.accounts.first { $0.provider == .openai }?.plan == "Plus")
    }
}
