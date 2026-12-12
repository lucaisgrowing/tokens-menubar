// Pure Foundation helpers shared by the app and the offline regression tests.
import Foundation

struct CLIReportParser {
    /// `submit --dry-run` is text, not JSON. Fail closed on missing/invalid totals;
    /// accepting an incomplete report as $0 would silently understate usage.
    static func parse(_ raw: String) -> (tokens: Int, cost: Double)? {
        let ansi = try! NSRegularExpression(pattern: "\\u001B\\[[0-?]*[ -/]*[@-~]")
        let text = ansi.stringByReplacingMatches(in: raw,
            range: NSRange(raw.startIndex..., in: raw), withTemplate: "")
        var tokens: Int?
        var cost: Double?
        for line in text.split(whereSeparator: \.isNewline)
            .map({ $0.trimmingCharacters(in: .whitespaces) }) {
            if line.hasPrefix("Total tokens:") {
                let value = line.dropFirst("Total tokens:".count)
                    .trimmingCharacters(in: .whitespaces).replacingOccurrences(of: ",", with: "")
                if !value.isEmpty && value.allSatisfy({ $0.isASCII && $0.isNumber }) {
                    tokens = Int(value)
                } else { return nil }
            } else if line.hasPrefix("Total cost:") {
                let value = line.dropFirst("Total cost:".count)
                    .trimmingCharacters(in: .whitespaces)
                guard value.hasPrefix("$") else { return nil }
                let amount = value.dropFirst().replacingOccurrences(of: ",", with: "")
                guard let parsed = Double(amount), parsed.isFinite, parsed >= 0 else { return nil }
                cost = parsed
            }
        }
        guard let tokens, let cost else { return nil }
        return (tokens, cost)
    }
}

func fmtShare(_ value: Int, total: Double) -> String {
    guard value > 0, total > 0 else { return "0%" }
    let percent = Double(value) / total * 100
    return percent < 1 ? "<1%" : String(format: "%.0f%%", min(100, percent))
}

func apiPollingInterval(_ value: TimeInterval) -> TimeInterval {
    value.isFinite ? max(60, value) : 300
}

/// Tokens are account- AND origin-scoped, and may only travel over HTTPS.
func readTokenAccount(apiBase: String, username: String) -> String? {
    guard !username.isEmpty, let url = URL(string: apiBase),
          url.scheme?.lowercased() == "https", let host = url.host?.lowercased(),
          url.user == nil, url.password == nil,
          url.query == nil, url.fragment == nil else { return nil }
    return "https://\(host):\(url.port ?? 443)|\(username)"
}

enum APIReadError: Error, Equatable {
    case invalidConfiguration, notFound, unauthorized, rateLimited, network, invalidResponse
    case http(Int)

    var message: String {
        switch self {
        case .invalidConfiguration: return t("api.configuration")
        case .notFound: return t("api.notFound")
        case .unauthorized: return t("api.unauthorized")
        case .rateLimited: return t("api.rateLimited")
        case .network: return t("api.network")
        case .invalidResponse: return t("api.invalidResponse")
        case .http(let status): return t("api.http", status)
        }
    }

    static func forStatus(_ status: Int) -> APIReadError? {
        switch status {
        case 200: return nil
        case 401, 403: return .unauthorized
        case 404: return .notFound
        case 429: return .rateLimited
        default: return .http(status)
        }
    }
}

struct APIFailure: Error, Equatable {
    let error: APIReadError
    let retryAfter: TimeInterval?

    init(_ error: APIReadError, retryAfter: TimeInterval? = nil) {
        self.error = error
        self.retryAfter = retryAfter
    }
}

/// Parses an HTTP `Retry-After` header (either integer delta-seconds or an
/// RFC 7231 HTTP-date). Returns a clamped delay in seconds, or nil if absent/invalid.
func parseRetryAfter(_ raw: String?, now: Date = Date()) -> TimeInterval? {
    guard let raw else { return nil }
    let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
    guard !trimmed.isEmpty else { return nil }
    if let secs = Double(trimmed), secs.isFinite, secs > 0 {
        return min(3600, max(1, secs))
    }
    let formats = [
        "EEE, dd MMM yyyy HH:mm:ss zzz",
        "EEEE, dd-MMM-yy HH:mm:ss zzz",
        "EEE MMM d HH:mm:ss yyyy",
    ]
    for format in formats {
        let f = DateFormatter()
        f.locale = Locale(identifier: "en_US_POSIX")
        f.timeZone = TimeZone(secondsFromGMT: 0)
        f.dateFormat = format
        if let date = f.date(from: trimmed) {
            let delta = date.timeIntervalSince(now)
            if delta > 0 { return min(3600, max(1, delta)) }
            return nil
        }
    }
    return nil
}

/// Computes the cooldown before the next automatic server poll after HTTP 429.
/// Honours a server-provided `Retry-After` (clamped to 10s…1h), otherwise backs
/// off exponentially from 60s up to 10 minutes.
func rateLimitBackoff(retryAfter: TimeInterval?, attempt: Int) -> TimeInterval {
    if let retryAfter, retryAfter.isFinite, retryAfter > 0 {
        return min(3600, max(10, retryAfter))
    }
    let power = max(0, min(attempt - 1, 5))
    return min(600, 60 * pow(2.0, Double(power)))
}

/// Whether fetching `/api/leaderboard` for `period` can yield a standing for this user.
/// Skips pointless multi-page scans for private profiles, unranked all-time accounts,
/// and days with zero submitted usage.
func shouldScanLeaderboard(isPrivateAccount: Bool, profileRank: Int,
                           hasTodayUsage: Bool, period: String) -> Bool {
    guard !isPrivateAccount else { return false }
    if period == "today" { return hasTodayUsage }
    if period == "all" { return profileRank > 0 }
    return true
}

/// tokens.ci read tokens are minted with the `tkr_` prefix.
func looksLikeReadToken(_ token: String) -> Bool {
    token.hasPrefix("tkr_") && token.count > 4
}

/// Compares dot-separated numeric versions; missing components count as 0,
/// so 1.1 and 1.1.0 are equal and 1.10 beats 1.9.
func isNewerVersion(_ candidate: String, than current: String) -> Bool {
    func parts(_ s: String) -> [Int] {
        s.trimmingCharacters(in: CharacterSet(charactersIn: "vV "))
            .split(separator: ".")
            .map { Int($0.prefix(while: \.isNumber)) ?? 0 }
    }
    let a = parts(candidate), b = parts(current)
    for i in 0..<max(a.count, b.count) {
        let x = i < a.count ? a[i] : 0
        let y = i < b.count ? b[i] : 0
        if x != y { return x > y }
    }
    return false
}

/// 1-based leaderboard page containing `rank` for a given `pageSize`.
func leaderboardPage(forRank rank: Int, pageSize: Int = 100) -> Int {
    guard rank > 0, pageSize > 0 else { return 1 }
    return (rank - 1) / pageSize + 1
}

/// Finds a matching entry on a leaderboard page while preserving the neighbour
/// directly above it even when the entry sits at index 0 of page 2+ (e.g. #101).
func findLeaderboardEntry<T>(in items: [T], previousLast: T?,
                             where match: (T) -> Bool) -> (item: T, above: T?, below: T?)? {
    guard let i = items.firstIndex(where: match) else { return nil }
    let above = i > 0 ? items[i - 1] : previousLast
    let below = i + 1 < items.count ? items[i + 1] : nil
    return (items[i], above, below)
}

/// Computes current and longest UTC active-day streaks from `yyyy-MM-dd` keys.
/// If today has no submission yet, an active yesterday still keeps the current
/// streak alive so it does not drop to 0 right after 00:00 UTC.
func computeStreaks(activeDayKeys: Set<String>, todayKey: String) -> (current: Int, longest: Int) {
    guard !activeDayKeys.isEmpty else { return (0, 0) }
    var cal = Calendar(identifier: .gregorian)
    cal.timeZone = TimeZone(secondsFromGMT: 0) ?? .current
    let fmt = DateFormatter()
    fmt.calendar = cal
    fmt.timeZone = cal.timeZone
    fmt.locale = Locale(identifier: "en_US_POSIX")
    fmt.dateFormat = "yyyy-MM-dd"

    let dates = activeDayKeys.compactMap { fmt.date(from: $0) }.sorted()
    guard !dates.isEmpty else { return (0, 0) }

    var longest = 1
    var run = 1
    for i in 1..<dates.count {
        let prev = dates[i - 1]
        if let nextDay = cal.date(byAdding: .day, value: 1, to: prev),
           cal.isDate(nextDay, inSameDayAs: dates[i]) {
            run += 1
            if run > longest { longest = run }
        } else if !cal.isDate(prev, inSameDayAs: dates[i]) {
            run = 1
        }
    }

    var current = 0
    if let today = fmt.date(from: todayKey) {
        var cursor: Date?
        if activeDayKeys.contains(todayKey) {
            cursor = today
        } else if let yesterday = cal.date(byAdding: .day, value: -1, to: today),
                  activeDayKeys.contains(fmt.string(from: yesterday)) {
            cursor = yesterday
        }
        while let day = cursor, activeDayKeys.contains(fmt.string(from: day)) {
            current += 1
            cursor = cal.date(byAdding: .day, value: -1, to: day)
        }
    }
    return (current, longest)
}

/// Prompt cache hit ratio: cacheRead / (input + cacheRead + cacheWrite).
func cacheHitRate(input: Int, cacheRead: Int, cacheWrite: Int) -> Double? {
    let promptTotal = max(0, input) + max(0, cacheRead) + max(0, cacheWrite)
    guard promptTotal > 0, cacheRead > 0 else { return nil }
    return min(1.0, Double(cacheRead) / Double(promptTotal))
}

/// Normalised token composition (input / output / cache / reasoning) summing to 1.0.
struct TokenComposition: Equatable {
    let input: Double
    let output: Double
    let cache: Double
    let reasoning: Double
}

func computeTokenComposition(input: Int, output: Int, cacheRead: Int,
                             cacheWrite: Int, reasoning: Int) -> TokenComposition? {
    let i = max(0, input)
    let o = max(0, output)
    let c = max(0, cacheRead) + max(0, cacheWrite)
    let r = max(0, reasoning)
    let total = i + o + c + r
    guard total > 0 else { return nil }
    let d = Double(total)
    return TokenComposition(input: Double(i) / d, output: Double(o) / d,
                            cache: Double(c) / d, reasoning: Double(r) / d)
}

/// Week-over-week percentage delta comparing the trailing 7 UTC days ending on
/// `todayKey` against the preceding 7 UTC days (`-13…-7`). Returns nil when the
/// baseline week has zero tokens so division by zero or misleading +∞ never appears.
func computeWeekOverWeekDelta(dailyTokens: [String: Int], todayKey: String) -> Double? {
    var cal = Calendar(identifier: .gregorian)
    cal.timeZone = TimeZone(secondsFromGMT: 0) ?? .current
    let fmt = DateFormatter()
    fmt.calendar = cal
    fmt.timeZone = cal.timeZone
    fmt.locale = Locale(identifier: "en_US_POSIX")
    fmt.dateFormat = "yyyy-MM-dd"
    guard let today = fmt.date(from: todayKey) else { return nil }

    var currentWeek = 0
    var previousWeek = 0
    for offset in 0..<7 {
        if let d = cal.date(byAdding: .day, value: -offset, to: today) {
            currentWeek += max(0, dailyTokens[fmt.string(from: d)] ?? 0)
        }
        if let d = cal.date(byAdding: .day, value: -(offset + 7), to: today) {
            previousWeek += max(0, dailyTokens[fmt.string(from: d)] ?? 0)
        }
    }
    guard previousWeek > 0, currentWeek > 0 else { return nil }
    return Double(currentWeek - previousWeek) / Double(previousWeek)
}

/// Returns the newly crossed budget alert level (1 = 100%, 2 = 150%) if the user
/// has not yet been notified at or above this severity today, otherwise nil.
func budgetAlertThreshold(severity: Int, lastNotifiedSeverity: Int,
                          todayKey: String, lastNotifiedDay: String) -> Int? {
    guard severity > 0 else { return nil }
    if todayKey != lastNotifiedDay { return severity }
    return severity > lastNotifiedSeverity ? severity : nil
}

/// Condenses GitHub Release markdown notes into clean plain-text bullet lines
/// for the in-app update confirmation sheet (stops before Build/Install/SHA sections).
func summarizeReleaseNotes(_ markdown: String, maxLines: Int = 8) -> String {
    var out: [String] = []
    for raw in markdown.split(whereSeparator: \.isNewline) {
        let trimmed = raw.trimmingCharacters(in: .whitespaces)
        guard !trimmed.isEmpty else { continue }
        if trimmed.hasPrefix("## ") {
            let lower = trimmed.lowercased()
            if lower.contains("build") || lower.contains("install") || lower.contains("sha-256") {
                break
            }
            continue
        }
        if trimmed.hasPrefix("### ") || trimmed.hasPrefix("[") || trimmed.hasPrefix("```") {
            continue
        }
        var line = trimmed
        if line.hasPrefix("- ") || line.hasPrefix("* ") {
            line = "• " + line.dropFirst(2)
        }
        line = line.replacingOccurrences(of: "**", with: "")
            .replacingOccurrences(of: "`", with: "")
        out.append(line)
        if out.count >= maxLines { break }
    }
    return out.joined(separator: "\n")
}

/// Whether the running app bundle sits on a normal disk volume where in-place
/// hot replacement is safe (excludes read-only mounted .dmg volumes).
func canHotReplaceBundle(atPath path: String) -> Bool {
    !path.isEmpty && !path.hasPrefix("/Volumes/")
}

/// Extracts a release tag (e.g. `v1.13.1`) from a GitHub release URL such as
/// `https://github.com/owner/repo/releases/tag/v1.13.1`.
func parseGitHubReleaseTag(from url: URL) -> String? {
    let parts = url.pathComponents
    guard let idx = parts.firstIndex(of: "tag"), idx + 1 < parts.count else { return nil }
    let tag = parts[idx + 1].trimmingCharacters(in: .whitespacesAndNewlines)
    return tag.isEmpty ? nil : tag
}

/// Adjustable dark feathered gradient curve over native `.clear` Liquid Glass
/// (Duoasa/Liquid-Glass-Design-Spec §2.4): Hermite smoothstep + power exponent
/// from `startOpacity` at the top anchor down to `floorOpacity` at the bottom.
struct GlassFeatherCurve: Equatable {
    let startOpacity: Double
    let floorOpacity: Double
    let anchorFraction: Double
    let featherFraction: Double
    let exponent: Double

    static func forPreset(_ preset: String) -> GlassFeatherCurve {
        switch preset {
        case "clear": return forIntensity(0.25)
        case "deep":  return forIntensity(0.88)
        default:      return forIntensity(0.60)
        }
    }

    /// Continuously interpolates a dark-feather scrim curve from `level` in `0…1`
    /// (`0` = ultra-airy clear glass, `0.6` = balanced default, `1` = deep obsidian).
    static func forIntensity(_ level: Double) -> GlassFeatherCurve {
        let t = min(1.0, max(0.0, level))
        func lerp(_ a: Double, _ b: Double) -> Double { a + (b - a) * t }
        return GlassFeatherCurve(
            startOpacity: lerp(0.46, 0.96),
            floorOpacity: lerp(0.14, 0.78),
            anchorFraction: lerp(0.06, 0.50),
            featherFraction: lerp(0.64, 0.42),
            exponent: lerp(2.0, 1.30)
        )
    }

    /// Evaluates opacity at normalised vertical position `y` in `0…1`.
    func opacity(at y: Double) -> Double {
        let clampedY = min(1.0, max(0.0, y))
        let anchor = min(0.95, max(0.0, anchorFraction))
        let feather = max(0.01, min(1.0 - anchor, featherFraction))
        if clampedY <= anchor { return startOpacity }
        let rawT = min(1.0, max(0.0, (clampedY - anchor) / feather))
        let smooth = rawT * rawT * (3.0 - 2.0 * rawT) // Hermite smoothstep
        let decay = pow(1.0 - smooth, max(0.1, exponent))
        return floorOpacity + (startOpacity - floorOpacity) * decay
    }

    func stops(samples: Int = 12) -> [(location: Double, opacity: Double)] {
        let n = max(2, samples)
        return (0...n).map { i in
            let loc = Double(i) / Double(n)
            return (loc, opacity(at: loc))
        }
    }
}

struct CLIVersionParser {
    /// Extracts semantic version from `tokens --version` output like `tokens 27.4.1`.
    static func parse(_ raw: String) -> String? {
        for line in raw.split(whereSeparator: \.isNewline) {
            let trimmed = line.trimmingCharacters(in: .whitespaces)
            guard !trimmed.isEmpty else { continue }
            for token in trimmed.split(whereSeparator: \.isWhitespace) {
                let cleaned = token.trimmingCharacters(in: CharacterSet(charactersIn: "vV"))
                let parts = cleaned.split(separator: ".")
                if parts.count >= 2,
                   parts.allSatisfy({ !$0.isEmpty && $0.allSatisfy({ $0.isASCII && $0.isNumber }) }) {
                    return cleaned
                }
            }
        }
        return nil
    }
}

struct CLIServiceStatus: Equatable {
    let serveRunning: Bool
    let intervalMinutes: Int?
    let username: String?
    let apiURL: String?
}

struct CLIServiceStatusParser {
    /// Parses structured `tokens status --json` output (supported by missuo/tokens).
    static func parseJSON(_ data: Data) -> CLIServiceStatus? {
        guard let obj = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
              let service = obj["service"] as? [String: Any],
              let running = service["serveRunning"] as? Bool
        else { return nil }
        let interval = (service["intervalMinutes"] as? NSNumber)?.intValue
        let auth = obj["auth"] as? [String: Any]
        let loggedIn = (auth?["loggedIn"] as? Bool) ?? false
        let rawUser = (auth?["username"] as? String)?.trimmingCharacters(in: .whitespacesAndNewlines)
        let username = (loggedIn && !(rawUser ?? "").isEmpty) ? rawUser : nil
        let rawAPI = (obj["apiUrl"] as? String)?.trimmingCharacters(in: .whitespacesAndNewlines)
        let apiURL = (rawAPI?.isEmpty == false) ? rawAPI : nil
        return CLIServiceStatus(
            serveRunning: running,
            intervalMinutes: interval.flatMap { $0 > 0 ? $0 : nil },
            username: username,
            apiURL: apiURL)
    }

    /// Fallback for older CLI versions without `status --json`.
    static func isServeRunning(_ raw: String) -> Bool {
        let lower = raw.lowercased()
        return lower.contains("tokens serve running") || lower.contains("service: running")
    }
}

struct SHA256SumsParser {
    /// Parses a `SHA256SUMS.txt` file and returns the expected lowercase hex digest for `filename`.
    static func expectedHash(for filename: String, in text: String) -> String? {
        for rawLine in text.split(whereSeparator: \.isNewline) {
            let line = rawLine.trimmingCharacters(in: .whitespaces)
            guard !line.isEmpty else { continue }
            let parts = line.split(maxSplits: 1, whereSeparator: \.isWhitespace)
            guard parts.count == 2 else { continue }
            let hash = String(parts[0]).lowercased()
            var name = String(parts[1]).trimmingCharacters(in: .whitespaces)
            if name.hasPrefix("*") { name.removeFirst() }
            if name.hasPrefix("./") { name.removeFirst(2) }
            guard name == filename, hash.count == 64,
                  hash.allSatisfy({ ("0"..."9").contains($0) || ("a"..."f").contains($0) })
            else { continue }
            return hash
        }
        return nil
    }
}
