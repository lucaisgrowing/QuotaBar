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
}
