import Foundation

var checks = 0
func expect(_ condition: @autoclosure () -> Bool, _ label: String) {
    checks += 1
    if !condition() { fatalError("FAIL: \(label)") }
}
let fixture = try String(contentsOfFile: "Tests/fixtures/dry-run.txt", encoding: .utf8)
let parsed = CLIReportParser.parse(fixture)
expect(parsed?.tokens == 6_941_007, "grouped token total")
expect(parsed?.cost == 6.55, "cost total")
expect(CLIReportParser.parse("Total tokens: 0\nTotal cost: $0.00")?.tokens == 0, "valid zero")
expect(CLIReportParser.parse("\u{001B}[32mTotal tokens: 1,234\u{001B}[0m\r\nTotal cost: $1,234.56")?.cost == 1234.56, "ANSI/CRLF/grouped cost")
for invalid in ["", "Total tokens: 4", "Total cost: $1", "Total tokens: -5\nTotal cost: $1", "Total tokens: x\nTotal cost: $1", "Total tokens: 4\nTotal cost: $nan", "Total tokens: 4\nTotal cost: $inf", "Total tokens: 4\nTotal cost: $-1", "Total tokens: 4\nTotal cost: 1"] {
    expect(CLIReportParser.parse(invalid) == nil, "reject incomplete/invalid report")
}
expect(fmtShare(0, total: 100) == "0%", "zero share")
expect(fmtShare(1, total: 1000) == "<1%", "tiny share")
expect(fmtShare(10, total: 1000) == "1%", "one percent")
expect(fmtShare(1000, total: 1000) == "100%", "whole share")
expect(apiPollingInterval(30) == 60, "API floor")
expect(apiPollingInterval(60) == 60, "60s allowed")
expect(apiPollingInterval(300) == 300, "default retained")
expect(apiPollingInterval(.nan) == 300, "non-finite rejected")
expect(readTokenAccount(apiBase: "https://tokens.ci", username: "a") == "https://tokens.ci:443|a", "token origin")
expect(readTokenAccount(apiBase: "http://tokens.ci", username: "a") == nil, "no token over HTTP")
expect(readTokenAccount(apiBase: "https://tokens.ci?token=x", username: "a") == nil, "no credential query")
expect(readTokenAccount(apiBase: "https://tokens.ci", username: "") == nil, "no empty account")
expect(readTokenAccount(apiBase: "https://tokens.ci", username: "a") != readTokenAccount(apiBase: "https://other.example", username: "a"), "origins isolated")
expect(readTokenAccount(apiBase: "https://tokens.ci", username: "a") != readTokenAccount(apiBase: "https://tokens.ci", username: "b"), "users isolated")
expect(APIReadError.forStatus(200) == nil, "HTTP success")
expect(APIReadError.forStatus(404) == .notFound, "404 ambiguous account/private")
expect(APIReadError.forStatus(401) == .unauthorized, "401 credentials")
expect(APIReadError.forStatus(403) == .unauthorized, "403 credentials")
expect(APIReadError.forStatus(429) == .rateLimited, "429 rate limit")
expect(APIReadError.forStatus(503) == .http(503), "server status retained")
for language in Lang.allCases {
    L10n.current = language
    for error in [APIReadError.network, .notFound, .unauthorized, .rateLimited, .invalidResponse, .http(503)] {
        expect(!error.message.hasPrefix("api."), "localized API feedback")
    }
}
// Month labels near a clipped opening month, across year and leap-day boundaries.
var monthCal = Calendar(identifier: .gregorian)
monthCal.timeZone = TimeZone(secondsFromGMT: 0)!
let monthParser = DateFormatter()
monthParser.calendar = monthCal
monthParser.timeZone = monthCal.timeZone
monthParser.locale = Locale(identifier: "en_US_POSIX")
monthParser.dateFormat = "yyyy-MM-dd"
for (first, expected) in [("2025-10-27", [10, 11, 12, 1]),
                          ("2023-12-25", [12, 1, 2, 3]),
                          ("2024-02-26", [2, 3, 4, 5]),
                          ("2026-06-01", [6, 7, 8])] {
    let candidates = heatmapMonthCandidates(firstMonday: monthParser.date(from: first)!, columns: 14, calendar: monthCal)
    expect(candidates.map { monthCal.component(.month, from: $0.date) } == expected, "month boundaries \(first)")
    let positions = candidates.map { Double($0.column * 13) }
    for width in [18.0, 25.0, 36.0] {
        let widths = Array(repeating: width, count: positions.count)
        let visible = heatmapVisibleMonthIndices(positions: positions, widths: widths, rightEdge: 182)
        expect(zip(visible, visible.dropFirst()).allSatisfy { positions[$0] + widths[$0] + 4 <= positions[$1] }, "no collision \(first) width \(width)")
        expect(visible.allSatisfy { positions[$0] + widths[$0] <= 182 }, "no clipping \(first)")
    }
}
expect(heatmapVisibleMonthIndices(positions: [0, 13, 65], widths: [25, 25, 25], rightEdge: 100) == [1, 2], "favor next month over short opening month")
expect(heatmapVisibleMonthIndices(positions: [0], widths: [25], rightEdge: 24).isEmpty, "skip clipped final label")
expect(heatmapVisibleMonthIndices(positions: [0], widths: [], rightEdge: 100).isEmpty, "mismatched labels rejected")

// Version comparison.
expect(isNewerVersion("v1.12.0", than: "1.11.1"), "newer minor")
expect(isNewerVersion("27.4.1", than: "27.1.1"), "newer cli version")
expect(!isNewerVersion("1.11.1", than: "1.11.1"), "equal version")
expect(!isNewerVersion("1.9.9", than: "1.10.0"), "numeric not lexicographic")

// Leaderboard pagination & #101 boundary preservation.
expect(leaderboardPage(forRank: 1) == 1, "rank 1 on page 1")
expect(leaderboardPage(forRank: 100) == 1, "rank 100 on page 1")
expect(leaderboardPage(forRank: 101) == 2, "rank 101 on page 2")
expect(leaderboardPage(forRank: 650) == 7, "rank 650 beyond old 6-page cap")
let boundaryHit = findLeaderboardEntry(in: ["u101", "u102"], previousLast: "u100") { $0 == "u101" }
expect(boundaryHit?.item == "u101", "boundary item matched")
expect(boundaryHit?.above == "u100", "boundary #101 keeps #100 from previous page")
expect(boundaryHit?.below == "u102", "boundary captures trailing neighbour")
let midHit = findLeaderboardEntry(in: ["u1", "u2", "u3"], previousLast: nil) { $0 == "u2" }
expect(midHit?.above == "u1" && midHit?.below == "u3", "in-page neighbours")

// UTC active-day streaks.
let s1 = computeStreaks(activeDayKeys: ["2026-11-25", "2026-11-26", "2026-11-27"], todayKey: "2026-11-27")
expect(s1.current == 3 && s1.longest == 3, "streak active today")
let s2 = computeStreaks(activeDayKeys: ["2026-11-24", "2026-11-25", "2026-11-26"], todayKey: "2026-11-27")
expect(s2.current == 3 && s2.longest == 3, "streak stays alive before today's first submit")
let s3 = computeStreaks(activeDayKeys: ["2026-11-20", "2026-11-21", "2026-11-22", "2026-11-25"], todayKey: "2026-11-27")
expect(s3.current == 0 && s3.longest == 3, "broken streak retains longest")
let s4 = computeStreaks(activeDayKeys: [], todayKey: "2026-11-27")
expect(s4.current == 0 && s4.longest == 0, "empty streak")

// Prompt cache hit rate.
expect(cacheHitRate(input: 100, cacheRead: 900, cacheWrite: 0) == 0.9, "90% cache hit")
expect(cacheHitRate(input: 100, cacheRead: 0, cacheWrite: 0) == nil, "no cache reads returns nil")

// CLI version & serve status parsers.
expect(CLIVersionParser.parse("tokens 27.4.1\n") == "27.4.1", "parse tokens --version")
expect(CLIVersionParser.parse("invalid output") == nil, "reject non-version")
expect(CLIServiceStatusParser.isServeRunning("  Service: tokens serve running (pid 792)\n"), "detect running serve")
expect(!CLIServiceStatusParser.isServeRunning("  Service: stopped\n"), "detect stopped serve")
let statusJSON = """
{
  "apiUrl": "https://tokens.ci",
  "auth": { "loggedIn": true, "username": "alice" },
  "service": { "serveRunning": true, "intervalMinutes": 30 }
}
""".data(using: .utf8)!
let parsedStatus = CLIServiceStatusParser.parseJSON(statusJSON)
expect(parsedStatus == CLIServiceStatus(serveRunning: true, intervalMinutes: 30, username: "alice", apiURL: "https://tokens.ci"), "parse tokens status --json")
let loggedOutJSON = """
{
  "apiUrl": "https://tokens.ci",
  "auth": { "loggedIn": false, "username": "alice" },
  "service": { "serveRunning": false, "intervalMinutes": 0 }
}
""".data(using: .utf8)!
let parsedLoggedOut = CLIServiceStatusParser.parseJSON(loggedOutJSON)
expect(parsedLoggedOut?.serveRunning == false && parsedLoggedOut?.intervalMinutes == nil && parsedLoggedOut?.username == nil, "ignore logged-out username and zero interval")
expect(CLIServiceStatusParser.parseJSON("not json".data(using: .utf8)!) == nil, "reject malformed status json")

// Retry-After & 429 rate-limit backoff.
let refDate = Date(timeIntervalSince1970: 1_795_770_000) // Fri, 27 Nov 2026 09:00:00 GMT
expect(parseRetryAfter("120", now: refDate) == 120, "numeric Retry-After")
expect(parseRetryAfter("  45  ", now: refDate) == 45, "trimmed Retry-After")
expect(parseRetryAfter("99999", now: refDate) == 3600, "Retry-After capped at 1h")
expect(parseRetryAfter("0", now: refDate) == nil, "non-positive Retry-After ignored")
expect(parseRetryAfter("garbage", now: refDate) == nil, "invalid Retry-After ignored")
let futureHTTPDate = "Fri, 27 Nov 2026 09:02:30 GMT"
expect(abs((parseRetryAfter(futureHTTPDate, now: refDate) ?? 0) - 150) < 1, "HTTP-date Retry-After")
expect(parseRetryAfter("Fri, 27 Nov 2026 08:59:00 GMT", now: refDate) == nil, "past HTTP-date ignored")
expect(rateLimitBackoff(retryAfter: 90, attempt: 1) == 90, "server Retry-After honored")
expect(rateLimitBackoff(retryAfter: 5, attempt: 1) == 10, "tiny Retry-After floored to 10s")
expect(rateLimitBackoff(retryAfter: nil, attempt: 1) == 60, "backoff step 1 = 60s")
expect(rateLimitBackoff(retryAfter: nil, attempt: 2) == 120, "backoff step 2 = 120s")
expect(rateLimitBackoff(retryAfter: nil, attempt: 3) == 240, "backoff step 3 = 240s")
expect(rateLimitBackoff(retryAfter: nil, attempt: 6) == 600, "backoff capped at 10m")

// Leaderboard scan gating (avoid wasteful multi-page scans).
expect(!shouldScanLeaderboard(isPrivateAccount: true, profileRank: 10, hasTodayUsage: true, period: "all"), "skip all-time scan for private profile")
expect(!shouldScanLeaderboard(isPrivateAccount: true, profileRank: 10, hasTodayUsage: true, period: "today"), "skip today scan for private profile")
expect(!shouldScanLeaderboard(isPrivateAccount: false, profileRank: 0, hasTodayUsage: true, period: "all"), "skip all-time scan when unranked")
expect(shouldScanLeaderboard(isPrivateAccount: false, profileRank: 87, hasTodayUsage: false, period: "all"), "scan all-time when ranked")
expect(!shouldScanLeaderboard(isPrivateAccount: false, profileRank: 87, hasTodayUsage: false, period: "today"), "skip today scan when no submission today")
expect(shouldScanLeaderboard(isPrivateAccount: false, profileRank: 87, hasTodayUsage: true, period: "today"), "scan today when submitted today")

// Read token prefix helper.
expect(looksLikeReadToken("tkr_abc123"), "valid tkr_ prefix")
expect(!looksLikeReadToken("tkr_"), "bare prefix rejected")
expect(!looksLikeReadToken("ghp_12345"), "other prefix flagged")

// Token composition bar proportions.
let comp = computeTokenComposition(input: 100, output: 100, cacheRead: 700, cacheWrite: 100, reasoning: 0)
expect(comp != nil && abs(comp!.input - 0.1) < 0.001 && abs(comp!.cache - 0.8) < 0.001, "normalised token mix")
expect(computeTokenComposition(input: 0, output: 0, cacheRead: 0, cacheWrite: 0, reasoning: 0) == nil, "empty token mix returns nil")

// Week-over-week 7-day trend delta.
let wowDaily: [String: Int] = [
    "2026-12-08": 200, "2026-12-07": 200, "2026-12-06": 200, // current 7d = 600
    "2026-12-01": 150, "2026-11-30": 150, "2026-11-29": 100, // prior 7d = 400
]
let wow = computeWeekOverWeekDelta(dailyTokens: wowDaily, todayKey: "2026-12-08")
expect(wow != nil && abs(wow! - 0.5) < 0.001, "week-over-week +50%")
expect(computeWeekOverWeekDelta(dailyTokens: ["2026-12-08": 200], todayKey: "2026-12-08") == nil, "no prior week returns nil")

// Daily budget notification threshold gating (at most once per severity per day).
expect(budgetAlertThreshold(severity: 0, lastNotifiedSeverity: 0, todayKey: "2026-12-08", lastNotifiedDay: "") == nil, "under budget never alerts")
expect(budgetAlertThreshold(severity: 1, lastNotifiedSeverity: 0, todayKey: "2026-12-08", lastNotifiedDay: "") == 1, "first 100% alert fires")
expect(budgetAlertThreshold(severity: 1, lastNotifiedSeverity: 1, todayKey: "2026-12-08", lastNotifiedDay: "2026-12-08") == nil, "duplicate 100% alert suppressed")
expect(budgetAlertThreshold(severity: 2, lastNotifiedSeverity: 1, todayKey: "2026-12-08", lastNotifiedDay: "2026-12-08") == 2, "escalation to 150% fires")
expect(budgetAlertThreshold(severity: 1, lastNotifiedSeverity: 2, todayKey: "2026-12-09", lastNotifiedDay: "2026-12-08") == 1, "new UTC day resets alert")

// Release notes summary & hot-replace bundle path gating.
let rawNotes = """
## TokensBar 1.13.1

### Highlights
- **Hot update banner**: One-click in-panel update with live progress.
- **Release notes**: Shows what changed before restarting.

## Build and verification
Universal binary.
"""
let summarized = summarizeReleaseNotes(rawNotes)
expect(summarized.contains("• Hot update banner:") && summarized.contains("• Release notes:"), "release notes cleaned into bullets")
expect(!summarized.contains("Universal binary"), "stops before Build/Install boilerplate")
expect(canHotReplaceBundle(atPath: "/Applications/TokensBar.app"), "allows hot replace in /Applications")
expect(canHotReplaceBundle(atPath: "/Users/me/tokens-menubar/TokensBar.app"), "allows hot replace in user folder")
expect(!canHotReplaceBundle(atPath: "/Volumes/TokensBar/TokensBar.app"), "blocks hot replace on mounted DMG volume")
expect(parseGitHubReleaseTag(from: URL(string: "https://github.com/lucaisgrowing/tokens-menubar/releases/tag/v1.13.1")!) == "v1.13.1", "extract tag from release redirect URL")
expect(parseGitHubReleaseTag(from: URL(string: "https://github.com/lucaisgrowing/tokens-menubar/releases")!) == nil, "reject non-tag URL")

// SHA256SUMS.txt parser.
let sampleHash = "a1b2c3d4e5f60718293a4b5c6d7e8f90a1b2c3d4e5f60718293a4b5c6d7e8f90"
let sums = "\(sampleHash)  TokensBar.app.zip\n"
expect(SHA256SumsParser.expectedHash(for: "TokensBar.app.zip", in: sums) == sampleHash, "parse sha256sums")
expect(SHA256SumsParser.expectedHash(for: "other.zip", in: sums) == nil, "ignore other file")
expect(SHA256SumsParser.expectedHash(for: "TokensBar.app.zip", in: "notahash  TokensBar.app.zip") == nil, "reject bad digest")

// Liquid Glass feathered dark gradient curve presets (Duoasa/Liquid-Glass-Design-Spec §2.4).
let featherClear = GlassFeatherCurve.forPreset("clear")
let featherBalanced = GlassFeatherCurve.forPreset("balanced")
let featherDeep = GlassFeatherCurve.forPreset("deep")
expect(abs(featherBalanced.opacity(at: 0.0) - featherBalanced.startOpacity) < 0.001, "feather starts at startOpacity at top")
expect(abs(featherBalanced.opacity(at: 0.15) - featherBalanced.startOpacity) < 0.001, "feather holds startOpacity within anchor band")
expect(abs(featherBalanced.opacity(at: 1.0) - featherBalanced.floorOpacity) < 0.001, "feather decays to floorOpacity at bottom")
expect(featherClear.opacity(at: 0.5) < featherBalanced.opacity(at: 0.5), "clear preset lighter than balanced")
expect(featherBalanced.opacity(at: 0.5) < featherDeep.opacity(at: 0.5), "deep preset darker than balanced")
let stops = featherBalanced.stops(samples: 10)
expect(stops.count == 11, "stops count = samples + 1")
expect(zip(stops, stops.dropFirst()).allSatisfy { $0.opacity >= $1.opacity - 1e-9 }, "feather curve is monotonically non-increasing")
let featherMin = GlassFeatherCurve.forIntensity(0.0)
let featherMid = GlassFeatherCurve.forIntensity(0.6)
let featherMax = GlassFeatherCurve.forIntensity(1.0)
expect(featherMin.floorOpacity < featherMid.floorOpacity && featherMid.floorOpacity < featherMax.floorOpacity, "continuous intensity increases floorOpacity")
expect(featherMin.startOpacity < featherMid.startOpacity && featherMid.startOpacity < featherMax.startOpacity, "continuous intensity increases startOpacity")

print("PASS: \(checks) pure-Swift regression checks")
