import Foundation

/// Universal fallback parser that extracts quota percentages and reset times
/// from pasted CLI output (e.g. `agy usage`, Claude `/usage`, Codex `/status`, or rate-limit errors).
public enum TextQuotaParser {
    public static func parse(_ text: String, referenceDate: Date = .now) -> [QuotaBucket] {
        let lines = text
            .components(separatedBy: .newlines)
            .map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
            .filter { !$0.isEmpty }

        var buckets: [QuotaBucket] = []

        for line in lines {
            let window = detectWindow(in: line)
            let used = extractUsedPercent(in: line)
            let resetAt = extractResetDate(in: line, referenceDate: referenceDate)

            if used != nil || resetAt != nil {
                let modelGroup = extractModelGroup(in: line) ?? "Default"
                buckets.append(
                    QuotaBucket(
                        id: "\(modelGroup.lowercased())-\(window.rawValue)-\(buckets.count)",
                        modelGroup: modelGroup,
                        windowType: window,
                        usedPercent: used,
                        resetAt: resetAt
                    )
                )
            }
        }

        // If line-by-line missed a combined single-block error message, try parsing the whole string once.
        if buckets.isEmpty {
            let used = extractUsedPercent(in: text)
            let resetAt = extractResetDate(in: text, referenceDate: referenceDate)
            if used != nil || resetAt != nil {
                buckets.append(
                    QuotaBucket(
                        id: "default-\(detectWindow(in: text).rawValue)",
                        modelGroup: "Default",
                        windowType: detectWindow(in: text),
                        usedPercent: used ?? (resetAt != nil ? 100 : nil),
                        resetAt: resetAt
                    )
                )
            }
        }

        return buckets
    }

    public static func detectWindow(in text: String) -> QuotaWindowType {
        let lower = text.lowercased()
        if lower.contains("5h") || lower.contains("5-hour") || lower.contains("5 hour") || lower.contains("session") || lower.contains("5小时") {
            return .fiveHour
        }
        if lower.contains("week") || lower.contains("7d") || lower.contains("7-day") || lower.contains("周") {
            return .weekly
        }
        if lower.contains("month") || lower.contains("30d") || lower.contains("月") {
            return .monthly
        }
        if lower.contains("credit") || lower.contains("积分") {
            return .credits
        }
        return .fiveHour
    }

    public static func extractModelGroup(in line: String) -> String? {
        let lower = line.lowercased()
        if lower.contains("gemini") { return "Gemini" }
        if lower.contains("claude") { return "Claude" }
        if lower.contains("gpt") || lower.contains("codex") || lower.contains("openai") { return "OpenAI" }
        return nil
    }

    public static func extractUsedPercent(in text: String) -> Double? {
        let pattern = #"(\d{1,3}(?:\.\d+)?)\s*%"#
        guard let regex = try? NSRegularExpression(pattern: pattern, options: .caseInsensitive) else {
            return nil
        }
        let range = NSRange(text.startIndex..<text.endIndex, in: text)
        guard let match = regex.firstMatch(in: text, range: range),
              let numRange = Range(match.range(at: 1), in: text),
              let value = Double(text[numRange]) else {
            return nil
        }

        let lower = text.lowercased()
        if lower.contains("remaining") || lower.contains("left") || lower.contains("剩余") {
            return max(0, min(100, 100 - value))
        }
        return max(0, min(100, value))
    }

    public static func extractResetDate(in text: String, referenceDate: Date = .now) -> Date? {
        // 1. ISO-8601 timestamp
        let isoPattern = #"\d{4}-\d{2}-\d{2}T\d{2}:\d{2}:\d{2}(?:\.\d+)?(?:Z|[+-]\d{2}:\d{2})"#
        if let regex = try? NSRegularExpression(pattern: isoPattern),
           let match = regex.firstMatch(in: text, range: NSRange(text.startIndex..<text.endIndex, in: text)),
           let r = Range(match.range, in: text) {
            let iso = ISO8601DateFormatter()
            iso.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
            if let d = iso.date(from: String(text[r])) {
                return d
            }
            iso.formatOptions = [.withInternetDateTime]
            if let d = iso.date(from: String(text[r])) {
                return d
            }
        }

        // 2. Relative duration: e.g. "2d 3h 15m", "3h 42m", "45m", "4小时30分"
        let relPattern = #"(?:(\d+)\s*(?:d|days?|天)\s*)?(?:(\d+)\s*(?:h|hr|hrs|hours?|小时)\s*)?(?:(\d+)\s*(?:m|min|mins|minutes?|分钟?))?"#
        if let regex = try? NSRegularExpression(pattern: relPattern, options: .caseInsensitive) {
            let nsRange = NSRange(text.startIndex..<text.endIndex, in: text)
            for match in regex.matches(in: text, range: nsRange) {
                var seconds: TimeInterval = 0
                if let r = Range(match.range(at: 1), in: text), let d = Double(text[r]) {
                    seconds += d * 86_400
                }
                if let r = Range(match.range(at: 2), in: text), let h = Double(text[r]) {
                    seconds += h * 3_600
                }
                if let r = Range(match.range(at: 3), in: text), let m = Double(text[r]) {
                    seconds += m * 60
                }
                if seconds > 0 {
                    // Ignore bare "5h" when it's clearly the window label ("5h limit" / "5-hour")
                    if let fullRange = Range(match.range, in: text) {
                        let matchedStr = text[fullRange].trimmingCharacters(in: .whitespaces).lowercased()
                        let afterIdx = fullRange.upperBound
                        let trailing = text[afterIdx...].trimmingCharacters(in: .whitespaces).lowercased()
                        if matchedStr == "5h" && (trailing.hasPrefix("limit") || trailing.hasPrefix("window") || trailing.hasPrefix(":")) {
                            continue
                        }
                    }
                    return referenceDate.addingTimeInterval(seconds)
                }
            }
        }

        // 3. Clock time like "21:30" or "3:45 PM"
        let clockPattern = #"(?:at|重置于?|reset[s]?\s*(?:at)?)\s*(\d{1,2}):(\d{2})\s*(am|pm)?"#
        if let regex = try? NSRegularExpression(pattern: clockPattern, options: .caseInsensitive),
           let match = regex.firstMatch(in: text, range: NSRange(text.startIndex..<text.endIndex, in: text)),
           let hrRange = Range(match.range(at: 1), in: text),
           let minRange = Range(match.range(at: 2), in: text),
           var hour = Int(text[hrRange]),
           let minute = Int(text[minRange]) {
            if let ampmRange = Range(match.range(at: 3), in: text) {
                let ampm = text[ampmRange].lowercased()
                if ampm == "pm" && hour < 12 { hour += 12 }
                if ampm == "am" && hour == 12 { hour = 0 }
            }
            var comps = Calendar.current.dateComponents([.year, .month, .day], from: referenceDate)
            comps.hour = hour
            comps.minute = minute
            comps.second = 0
            if let candidate = Calendar.current.date(from: comps) {
                return candidate > referenceDate
                    ? candidate
                    : Calendar.current.date(byAdding: .day, value: 1, to: candidate)
            }
        }

        return nil
    }
}
