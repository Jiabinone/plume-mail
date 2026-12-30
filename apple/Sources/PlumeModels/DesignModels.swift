import Foundation

public enum ListDensity: String, Codable, Sendable, CaseIterable, Identifiable {
    case comfortable = "comfortable"
    case compact = "compact"

    public var id: String { rawValue }

    public static func from(code: String) -> ListDensity {
        switch code.trimmingCharacters(in: .whitespacesAndNewlines).lowercased() {
        case "compact": .compact
        default: .comfortable
        }
    }

    public static func parseStrict(code: String) -> ListDensity? {
        switch code.trimmingCharacters(in: .whitespacesAndNewlines).lowercased() {
        case "comfortable": .comfortable
        case "compact": .compact
        default: nil
        }
    }

    public func localizedTitle(localeCode: String) -> String {
        L10n.string("density.\(rawValue)", localeCode: localeCode)
    }
}

public enum MessageDateGroup: String, Codable, Sendable, CaseIterable, Identifiable, Hashable {
    case pinned = "pinned"
    case today = "today"
    case yesterday = "yesterday"
    case thisWeek = "this_week"
    case earlier = "earlier"

    public var id: String { rawValue }

    public func localizedTitle(localeCode: String) -> String {
        L10n.string("date_group.\(rawValue)", localeCode: localeCode)
    }

    /// Classifies a message date into a deterministic calendar recency bucket:
    /// - `.today`: same calendar day as `now` (or slight future skew)
    /// - `.yesterday`: previous calendar day
    /// - `.thisWeek`: 2–6 calendar days prior to today (rolling 7-day window including today)
    /// - `.earlier`: 7+ calendar days prior to today
    public static func bucket(
        for date: Date,
        now: Date = Date(),
        calendar: Calendar = .current
    ) -> MessageDateGroup {
        let startOfToday = calendar.startOfDay(for: now)
        if date >= startOfToday {
            return .today
        }
        if let startOfYesterday = calendar.date(byAdding: .day, value: -1, to: startOfToday),
           date >= startOfYesterday {
            return .yesterday
        }
        if let startOfWeekWindow = calendar.date(byAdding: .day, value: -6, to: startOfToday),
           date >= startOfWeekWindow {
            return .thisWeek
        }
        return .earlier
    }

    /// Groups items into non-empty recency sections in canonical order (`.today` → `.yesterday` → `.thisWeek` → `.earlier`),
    /// preserving the input order of items within each bucket.
    public static func groupItems<Item: Sendable>(
        _ items: [Item],
        date: (Item) -> Date,
        now: Date = Date(),
        calendar: Calendar = .current
    ) -> [MessageDateSection<Item>] {
        guard !items.isEmpty else { return [] }
        var buckets: [MessageDateGroup: [Item]] = [:]
        for item in items {
            let group = bucket(for: date(item), now: now, calendar: calendar)
            buckets[group, default: []].append(item)
        }
        return MessageDateGroup.allCases.compactMap { group in
            guard let groupItems = buckets[group], !groupItems.isEmpty else { return nil }
            return MessageDateSection(group: group, items: groupItems)
        }
    }

    /// Convenience helper for grouping `[MessageSummary]` directly by pinned state first, then `.date`.
    public static func groupMessages(
        _ messages: [MessageSummary],
        now: Date = Date(),
        calendar: Calendar = .current
    ) -> [MessageDateSection<MessageSummary>] {
        guard !messages.isEmpty else { return [] }
        let pinned = messages.filter(\.isPinned)
        let regular = messages.filter { !$0.isPinned }
        var sections: [MessageDateSection<MessageSummary>] = []
        if !pinned.isEmpty {
            sections.append(MessageDateSection(group: .pinned, items: pinned))
        }
        sections.append(contentsOf: groupItems(regular, date: \.date, now: now, calendar: calendar))
        return sections
    }

    /// Filters search results by read state while preserving input ordering.
    public static func filterMessages(
        _ messages: [MessageSummary],
        unreadOnly: Bool
    ) -> [MessageSummary] {
        guard unreadOnly else { return messages }
        return messages.filter { !$0.isRead }
    }

    /// Steps by `delta` (+1 down, -1 up) along the canonical date-grouped visual order.
    public static func steppedMessageId(
        in messages: [MessageSummary],
        currentId: String?,
        delta: Int,
        now: Date = Date(),
        calendar: Calendar = .current
    ) -> String? {
        let ordered = groupMessages(messages, now: now, calendar: calendar).flatMap(\.items)
        guard !ordered.isEmpty else { return nil }
        if let currentId, let idx = ordered.firstIndex(where: { $0.id == currentId }) {
            let next = max(0, min(ordered.count - 1, idx + delta))
            return ordered[next].id
        }
        return ordered.first?.id
    }
}

public struct MessageDateSection<Item: Sendable>: Identifiable, Sendable {
    public let group: MessageDateGroup
    public let items: [Item]

    public var id: MessageDateGroup { group }

    public init(group: MessageDateGroup, items: [Item]) {
        self.group = group
        self.items = items
    }
}

public enum TempAliasExpiryState: Equatable, Sendable {
    case expired
    case expiringSoon(remainingSeconds: Int64)
    case active(remainingSeconds: Int64)

    public static func evaluate(
        expiresAtTs: Int64,
        nowTs: Int64 = Int64(Date().timeIntervalSince1970)
    ) -> TempAliasExpiryState {
        let remaining = expiresAtTs - nowTs
        guard remaining > 0 else { return .expired }
        let clamped = max(60, remaining)
        if remaining < 600 {
            return .expiringSoon(remainingSeconds: clamped)
        }
        return .active(remainingSeconds: clamped)
    }
}

/// Pure, zero-JavaScript HTML color normalizer for Dark Adaptive email reading.
/// Lifts near-black neutral text and neutralizes near-white/light-gray boxes while
/// preserving saturated brand links, badges, CTA buttons, and images.
public enum EmailDarkModeAdapter {
    private struct RGB {
        let r: Double
        let g: Double
        let b: Double
        let a: Double

        var chroma: Double {
            max(r, max(g, b)) - min(r, min(g, b))
        }

        var luminance: Double {
            0.2126 * r + 0.7152 * g + 0.0722 * b
        }
    }

    private static let colorDeclRegex = try! NSRegularExpression(
        pattern: #"(?<![a-zA-Z0-9-])(color)\s*:\s*([^;}"'<>]+)"#,
        options: [.caseInsensitive]
    )

    private static let bgDeclRegex = try! NSRegularExpression(
        pattern: #"(?<![a-zA-Z0-9-])(background-color|background)\s*:\s*([^;}"'<>]+)"#,
        options: [.caseInsensitive]
    )

    private static let bgAttrRegex = try! NSRegularExpression(
        pattern: #"(?<![a-zA-Z0-9-])bgcolor\s*=\s*(?:"([^"]*)"|'([^']*)'|([^\s>]+))"#,
        options: [.caseInsensitive]
    )

    private static let colorAttrRegex = try! NSRegularExpression(
        pattern: #"(?<![a-zA-Z0-9-])color\s*=\s*(?:"([^"]*)"|'([^']*)')"#,
        options: [.caseInsensitive]
    )

    private static let colorTokenRegex = try! NSRegularExpression(
        pattern: #"(?:#[0-9a-fA-F]{3,8}\b|rgba?\s*\([^)]+\)|\b(?:white|black|whitesmoke|snow|ivory|ghostwhite|aliceblue|floralwhite|seashell|beige|linen|mintcream|azure|lavender|lavenderblush|oldlace|cornsilk|honeydew|lightyellow|lightcyan|gainsboro|lightgray|lightgrey|silver|gray|grey|darkgray|darkgrey|dimgray|dimgrey|darkslategray|darkslategrey|navy|midnightblue|darkblue|darkgreen|darkred|maroon|indigo)\b)"#,
        options: [.caseInsensitive]
    )

    private static let cssUrlBackgroundRegex = try! NSRegularExpression(
        pattern: #"(?<![a-zA-Z0-9-])background(?:-image)?\s*:[^;}"'<>]*url\s*\("#,
        options: [.caseInsensitive]
    )

    private static let legacyBgAttrUrlRegex = try! NSRegularExpression(
        pattern: #"<(?:table|td|tr|body)\b[^>]*\bbackground\s*=\s*(?:"[^"]+"|'[^']+'|[^\s>]+)"#,
        options: [.caseInsensitive]
    )

    private static let imgTagRegex = try! NSRegularExpression(
        pattern: #"<img\b"#,
        options: [.caseInsensitive]
    )

    /// Returns `true` when an HTML email relies on baked white-canvas graphics
    /// (such as CSS `background-image: url(...)` / legacy `background="..."` containers
    /// or multi-image light-card templates) where Light Paper provides superior contrast
    /// and layout fidelity in Dark Mode unless the user explicitly prefers Dark Adaptive.
    public static func recommendsLightPaper(html: String?) -> Bool {
        guard let html, !html.isEmpty else { return false }
        let ns = html as NSString
        let fullRange = NSRange(location: 0, length: ns.length)

        // 1. Baked CSS or legacy table background images almost always carry fixed light artwork
        if cssUrlBackgroundRegex.firstMatch(in: html, range: fullRange) != nil {
            return true
        }
        if legacyBgAttrUrlRegex.firstMatch(in: html, range: fullRange) != nil {
            return true
        }

        // 2. Multi-image branded card templates with multiple explicit light backgrounds
        let imgCount = imgTagRegex.numberOfMatches(in: html, range: fullRange)
        if imgCount >= 2 {
            var lightSurfaceHits = 0
            for match in bgDeclRegex.matches(in: html, range: fullRange) {
                let rawVal = ns.substring(with: match.range(at: 2))
                for tokMatch in colorTokenRegex.matches(in: rawVal, range: NSRange(location: 0, length: (rawVal as NSString).length)) {
                    let tok = (rawVal as NSString).substring(with: tokMatch.range)
                    if adaptedDarkBackground(for: tok) != nil {
                        lightSurfaceHits += 1
                        break
                    }
                }
                if lightSurfaceHits >= 3 { return true }
            }
            for match in bgAttrRegex.matches(in: html, range: fullRange) {
                let rawVal = firstNonEmptyCapture(in: ns, match: match, groups: [1, 2, 3])
                if adaptedDarkBackground(for: rawVal) != nil {
                    lightSurfaceHits += 1
                    if lightSurfaceHits >= 3 { return true }
                }
            }
        }

        return false
    }

    public static func adaptHTMLForDarkMode(_ html: String) -> String {
        guard !html.isEmpty else { return html }
        var out = html

        // 1. Lift dark CSS `color:` declarations (neutral darks AND dark tinted/navy brand text)
        out = replacingMatches(in: out, regex: colorDeclRegex) { full, match in
            let propRange = match.range(at: 1)
            let valRange = match.range(at: 2)
            let prop = full.substring(with: propRange)
            let rawVal = full.substring(with: valRange)
            let hasImportant = rawVal.lowercased().contains("!important")
            let cleaned = rawVal
                .replacingOccurrences(of: "!important", with: "", options: .caseInsensitive)
                .trimmingCharacters(in: .whitespacesAndNewlines)
            guard let replacement = adaptedDarkForeground(for: cleaned) else {
                return nil
            }
            return "\(prop): \(replacement)\(hasImportant ? " !important" : "")"
        }

        // 2. Neutralize light CSS `background:` and `background-color:` tokens (including light gradients)
        out = replacingMatches(in: out, regex: bgDeclRegex) { full, match in
            let prop = full.substring(with: match.range(at: 1))
            let rawVal = full.substring(with: match.range(at: 2))
            let lowerVal = rawVal.lowercased()
            let hasImportant = lowerVal.contains("!important")

            if lowerVal.contains("gradient(") {
                let rawNS = rawVal as NSString
                let matches = colorTokenRegex.matches(in: rawVal, range: NSRange(location: 0, length: rawNS.length))
                guard !matches.isEmpty else { return nil }
                var parsedAny = false
                for m in matches {
                    let tok = rawNS.substring(with: m.range)
                    guard let rgb = parseColor(tok), rgb.a > 0.25 else { continue }
                    parsedAny = true
                    if rgb.luminance <= 0.76 {
                        return nil
                    }
                }
                guard parsedAny else { return nil }
                return "\(prop): rgba(255, 255, 255, 0.055)\(hasImportant ? " !important" : "")"
            }

            var changed = false
            let updatedVal = replacingMatches(in: rawVal, regex: colorTokenRegex) { tokenStr, tokenMatch in
                let token = tokenStr.substring(with: tokenMatch.range)
                guard let replacement = adaptedDarkBackground(for: token) else { return nil }
                changed = true
                return replacement
            }
            guard changed else { return nil }
            return "\(prop): \(updatedVal)"
        }

        // 3. Neutralize legacy HTML `bgcolor="..."` light neutral/pastel fills
        out = replacingMatches(in: out, regex: bgAttrRegex) { full, match in
            let rawVal = firstNonEmptyCapture(in: full, match: match, groups: [1, 2, 3])
            guard adaptedDarkBackground(for: rawVal) != nil else { return nil }
            return ""
        }

        // 4. Lift legacy HTML `color="..."` dark text attributes
        out = replacingMatches(in: out, regex: colorAttrRegex) { full, match in
            let rawVal = firstNonEmptyCapture(in: full, match: match, groups: [1, 2])
            guard let replacement = adaptedDarkForeground(for: rawVal) else { return nil }
            return "color=\"\(replacement)\""
        }

        return out
    }

    private static func adaptedDarkForeground(for raw: String) -> String? {
        guard let rgb = parseColor(raw), rgb.a > 0.25 else { return nil }
        // Neutral/near-neutral dark text -> crisp light ink
        if rgb.chroma <= 0.16 && rgb.luminance < 0.48 {
            return rgb.luminance < 0.24 ? "#E8EAF0" : "#B8BDCB"
        }
        // Very dark tinted/brand text (e.g. #0B1F3A, #1E293B, navy, darkblue) -> hue-preserving high-contrast lift
        if rgb.luminance < 0.28 {
            let liftedR = Int(round(min(1.0, 0.62 + rgb.r * 0.36) * 255.0))
            let liftedG = Int(round(min(1.0, 0.64 + rgb.g * 0.34) * 255.0))
            let liftedB = Int(round(min(1.0, 0.68 + rgb.b * 0.32) * 255.0))
            return String(format: "#%02X%02X%02X", liftedR, liftedG, liftedB)
        }
        return nil
    }

    private static func adaptedDarkBackground(for raw: String) -> String? {
        guard let rgb = parseColor(raw), rgb.a > 0.25 else { return nil }
        guard rgb.chroma <= 0.22, rgb.luminance > 0.80 else { return nil }
        if rgb.luminance > 0.95 && rgb.chroma <= 0.08 {
            return "transparent"
        }
        return "rgba(255, 255, 255, 0.055)"
    }

    private static func parseColor(_ raw: String) -> RGB? {
        let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        switch trimmed {
        case "black": return RGB(r: 0, g: 0, b: 0, a: 1)
        case "white", "snow", "ivory", "floralwhite", "mintcream", "azure", "honeydew":
            return RGB(r: 1, g: 1, b: 1, a: 1)
        case "whitesmoke", "ghostwhite", "aliceblue", "seashell", "beige", "linen",
             "lavender", "lavenderblush", "oldlace", "cornsilk", "lightyellow", "lightcyan":
            return RGB(r: 0.95, g: 0.96, b: 0.98, a: 1)
        case "gainsboro", "lightgray", "lightgrey":
            return RGB(r: 0.85, g: 0.85, b: 0.86, a: 1)
        case "silver": return RGB(r: 0.75, g: 0.75, b: 0.75, a: 1)
        case "gray", "grey": return RGB(r: 0.50, g: 0.50, b: 0.50, a: 1)
        case "darkgray", "darkgrey": return RGB(r: 0.66, g: 0.66, b: 0.66, a: 1)
        case "dimgray", "dimgrey": return RGB(r: 0.41, g: 0.41, b: 0.41, a: 1)
        case "darkslategray", "darkslategrey": return RGB(r: 0.18, g: 0.31, b: 0.31, a: 1)
        case "navy": return RGB(r: 0.0, g: 0.0, b: 0.50, a: 1)
        case "midnightblue": return RGB(r: 0.10, g: 0.10, b: 0.44, a: 1)
        case "darkblue": return RGB(r: 0.0, g: 0.0, b: 0.55, a: 1)
        case "darkgreen": return RGB(r: 0.0, g: 0.39, b: 0.0, a: 1)
        case "darkred", "maroon": return RGB(r: 0.50, g: 0.0, b: 0.0, a: 1)
        case "indigo": return RGB(r: 0.29, g: 0.0, b: 0.51, a: 1)
        default: break
        }

        if trimmed.hasPrefix("#") {
            let hex = String(trimmed.dropFirst())
            if hex.count == 3, let v = UInt32(hex, radix: 16) {
                let r = Double((v >> 8) & 0xF) / 15.0
                let g = Double((v >> 4) & 0xF) / 15.0
                let b = Double(v & 0xF) / 15.0
                return RGB(r: r, g: g, b: b, a: 1)
            }
            if hex.count == 6, let v = UInt32(hex, radix: 16) {
                let r = Double((v >> 16) & 0xFF) / 255.0
                let g = Double((v >> 8) & 0xFF) / 255.0
                let b = Double(v & 0xFF) / 255.0
                return RGB(r: r, g: g, b: b, a: 1)
            }
            if hex.count == 8, let v = UInt32(hex, radix: 16) {
                let r = Double((v >> 24) & 0xFF) / 255.0
                let g = Double((v >> 16) & 0xFF) / 255.0
                let b = Double((v >> 8) & 0xFF) / 255.0
                let a = Double(v & 0xFF) / 255.0
                return RGB(r: r, g: g, b: b, a: a)
            }
            return nil
        }

        if (trimmed.hasPrefix("rgb(") || trimmed.hasPrefix("rgba(")), trimmed.hasSuffix(")"),
           let openParen = trimmed.firstIndex(of: "(") {
            let inner = trimmed[trimmed.index(after: openParen)..<trimmed.index(before: trimmed.endIndex)]
            let parts = inner
                .replacingOccurrences(of: "/", with: " ")
                .split { $0 == "," || $0 == " " }
                .compactMap { Double($0) }
            guard parts.count >= 3 else { return nil }
            let r = min(max(parts[0] / 255.0, 0), 1)
            let g = min(max(parts[1] / 255.0, 0), 1)
            let b = min(max(parts[2] / 255.0, 0), 1)
            let a = parts.count >= 4 ? min(max(parts[3], 0), 1) : 1.0
            return RGB(r: r, g: g, b: b, a: a)
        }

        return nil
    }

    private static func firstNonEmptyCapture(
        in string: NSString,
        match: NSTextCheckingResult,
        groups: [Int]
    ) -> String {
        for g in groups {
            let range = match.range(at: g)
            if range.location != NSNotFound {
                return string.substring(with: range)
            }
        }
        return ""
    }

    private static func replacingMatches(
        in source: String,
        regex: NSRegularExpression,
        transform: (NSString, NSTextCheckingResult) -> String?
    ) -> String {
        let ns = source as NSString
        let matches = regex.matches(in: source, range: NSRange(location: 0, length: ns.length))
        guard !matches.isEmpty else { return source }
        let mutable = NSMutableString(string: source)
        for match in matches.reversed() {
            if let replacement = transform(ns, match) {
                mutable.replaceCharacters(in: match.range, with: replacement)
            }
        }
        return mutable as String
    }
}

/// Parses natural-language Chinese/English due hints from AI extracted todos into a deterministic snooze date.
public enum AiTodoSnoozeHelper {
    private static let relativeHoursRegex = try! NSRegularExpression(
        pattern: #"(?:in\s+(\d{1,2})\s*(?:hours?|hrs?|h)\b|(\d{1,2})\s*小时后)"#,
        options: [.caseInsensitive]
    )
    private static let isoDateRegex = try! NSRegularExpression(
        pattern: #"(\d{4})[-/](\d{1,2})[-/](\d{1,2})"#
    )
    private static let monthDayRegex = try! NSRegularExpression(
        pattern: #"(?:(\d{1,2})\s*月\s*(\d{1,2})\s*[日号]?|(?<![\d:-])(\d{1,2})/(\d{1,2})(?![\d/]))"#
    )
    private static let clockTimeRegex = try! NSRegularExpression(
        pattern: #"(?<!\d)(\d{1,2})(?::(\d{2}))?\s*(am|pm)\b|(?<!\d)(\d{1,2}):(\d{2})(?!\d)|(\d{1,2})\s*点(?:\s*(\d{1,2})\s*分?|半)?"#,
        options: [.caseInsensitive]
    )

    public static func suggestedSnoozeDate(
        forDueHint hint: String?,
        now: Date = Date(),
        calendar: Calendar = .current
    ) -> Date {
        let trimmed = hint?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        guard !trimmed.isEmpty else {
            return fallbackDate(now: now, calendar: calendar)
        }
        let lower = trimmed.lowercased()
        let ns = trimmed as NSString
        let fullRange = NSRange(location: 0, length: ns.length)

        // 1. Relative hours: "in 3 hours", "2小时后"
        if let m = relativeHoursRegex.firstMatch(in: trimmed, range: fullRange) {
            let hoursStr = capture(ns, m, 1) ?? capture(ns, m, 2)
            if let hours = hoursStr.flatMap(Int.init), hours > 0,
               let target = calendar.date(byAdding: .hour, value: hours, to: now) {
                return target
            }
        }

        let parsedClock = parseClockTime(in: trimmed)
        let defaultHour = parsedClock?.hour ?? 9
        let defaultMinute = parsedClock?.minute ?? 0

        // 2. Explicit YYYY-MM-DD / YYYY/MM/DD
        if let m = isoDateRegex.firstMatch(in: trimmed, range: fullRange),
           let y = capture(ns, m, 1).flatMap(Int.init),
           let mo = capture(ns, m, 2).flatMap(Int.init),
           let d = capture(ns, m, 3).flatMap(Int.init),
           let date = calendar.date(from: DateComponents(year: y, month: mo, day: d, hour: defaultHour, minute: defaultMinute)) {
            return date
        }

        // 3. Relative day keywords: 今天/today, 明天/tomorrow, 后天
        let startOfToday = calendar.startOfDay(for: now)
        if lower.contains("后天") || lower.contains("day after tomorrow") {
            return dayWithClock(base: startOfToday, dayOffset: 2, hour: defaultHour, minute: defaultMinute, calendar: calendar)
                ?? fallbackDate(now: now, calendar: calendar)
        }
        if lower.contains("明天") || lower.contains("tomorrow") {
            return dayWithClock(base: startOfToday, dayOffset: 1, hour: defaultHour, minute: defaultMinute, calendar: calendar)
                ?? fallbackDate(now: now, calendar: calendar)
        }
        if lower.contains("今天") || lower.contains("今日") || lower.contains("today") {
            let h = parsedClock?.hour ?? 18
            let min = parsedClock?.minute ?? 0
            if let candidate = dayWithClock(base: startOfToday, dayOffset: 0, hour: h, minute: min, calendar: calendar) {
                if candidate > now {
                    return candidate
                }
                if let nextDay = calendar.date(byAdding: .day, value: 1, to: candidate) {
                    return nextDay
                }
            }
        }

        // 4. Weekday mentions (Sun=1 ... Sat=7)
        if let targetWeekday = parseWeekday(in: lower) {
            let currentWeekday = calendar.component(.weekday, from: now)
            var delta = (targetWeekday - currentWeekday + 7) % 7
            let forcesNextWeek = lower.contains("下周") || lower.contains("下星期") || lower.contains("next week")
            if forcesNextWeek {
                delta += (delta == 0 ? 7 : 0)
                if delta < 7 { delta += 7 }
            } else if delta == 0 {
                if let sameDay = dayWithClock(base: startOfToday, dayOffset: 0, hour: defaultHour, minute: defaultMinute, calendar: calendar),
                   sameDay > now {
                    return sameDay
                }
                delta = 7
            }
            if let date = dayWithClock(base: startOfToday, dayOffset: delta, hour: defaultHour, minute: defaultMinute, calendar: calendar) {
                return date
            }
        }

        // 5. Month/Day mentions: "6月20日", "6/20"
        if let m = monthDayRegex.firstMatch(in: trimmed, range: fullRange) {
            let moStr = capture(ns, m, 1) ?? capture(ns, m, 3)
            let dStr = capture(ns, m, 2) ?? capture(ns, m, 4)
            if let mo = moStr.flatMap(Int.init), let d = dStr.flatMap(Int.init),
               (1...12).contains(mo), (1...31).contains(d) {
                let curYear = calendar.component(.year, from: now)
                if let candidate = calendar.date(from: DateComponents(year: curYear, month: mo, day: d, hour: defaultHour, minute: defaultMinute)) {
                    if candidate > now {
                        return candidate
                    }
                    if let nextYear = calendar.date(from: DateComponents(year: curYear + 1, month: mo, day: d, hour: defaultHour, minute: defaultMinute)) {
                        return nextYear
                    }
                }
            }
        }

        // 6. Bare clock time only (e.g. "18:00", "3:30 PM")
        if let clock = parsedClock,
           let candidate = dayWithClock(base: startOfToday, dayOffset: 0, hour: clock.hour, minute: clock.minute, calendar: calendar) {
            if candidate > now {
                return candidate
            }
            if let tomorrow = calendar.date(byAdding: .day, value: 1, to: candidate) {
                return tomorrow
            }
        }

        return fallbackDate(now: now, calendar: calendar)
    }

    private static func fallbackDate(now: Date, calendar: Calendar) -> Date {
        let hour = calendar.component(.hour, from: now)
        if hour < 17, let twoHours = calendar.date(byAdding: .hour, value: 2, to: now) {
            return twoHours
        }
        let startOfToday = calendar.startOfDay(for: now)
        return dayWithClock(base: startOfToday, dayOffset: 1, hour: 9, minute: 0, calendar: calendar)
            ?? now.addingTimeInterval(3600 * 12)
    }

    private static func dayWithClock(
        base startOfToday: Date,
        dayOffset: Int,
        hour: Int,
        minute: Int,
        calendar: Calendar
    ) -> Date? {
        guard let day = calendar.date(byAdding: .day, value: dayOffset, to: startOfToday) else {
            return nil
        }
        return calendar.date(bySettingHour: hour, minute: minute, second: 0, of: day)
    }

    private static func parseClockTime(in text: String) -> (hour: Int, minute: Int)? {
        let ns = text as NSString
        let range = NSRange(location: 0, length: ns.length)
        guard let m = clockTimeRegex.firstMatch(in: text, range: range) else { return nil }

        // Group 1-3: 12-hour AM/PM
        if let hStr = capture(ns, m, 1), let rawH = Int(hStr), let ampm = capture(ns, m, 3)?.lowercased() {
            let min = capture(ns, m, 2).flatMap(Int.init) ?? 0
            guard (1...12).contains(rawH), (0...59).contains(min) else { return nil }
            var h = rawH % 12
            if ampm == "pm" { h += 12 }
            return (h, min)
        }
        // Group 4-5: 24-hour HH:MM
        if let hStr = capture(ns, m, 4), let h = Int(hStr), let minStr = capture(ns, m, 5), let min = Int(minStr) {
            guard (0...23).contains(h), (0...59).contains(min) else { return nil }
            return (h, min)
        }
        // Group 6-7: Chinese "15点", "下午3点半"
        if let hStr = capture(ns, m, 6), var h = Int(hStr) {
            let fullMatch = ns.substring(with: m.range)
            let min = fullMatch.contains("半") ? 30 : (capture(ns, m, 7).flatMap(Int.init) ?? 0)
            if (text.contains("下午") || text.contains("晚上") || text.contains("傍晚")) && h >= 1 && h <= 11 {
                h += 12
            }
            guard (0...23).contains(h), (0...59).contains(min) else { return nil }
            return (h, min)
        }
        return nil
    }

    private static func parseWeekday(in lower: String) -> Int? {
        let pairs: [(tokens: [String], weekday: Int)] = [
            (["周日", "周天", "星期日", "星期天", "sunday", "sun"], 1),
            (["周一", "星期一", "monday", "mon"], 2),
            (["周二", "星期二", "tuesday", "tue"], 3),
            (["周三", "星期三", "wednesday", "wed"], 4),
            (["周四", "星期四", "thursday", "thu"], 5),
            (["周五", "星期五", "friday", "fri"], 6),
            (["周六", "星期六", "saturday", "sat"], 7),
        ]
        for (tokens, weekday) in pairs {
            for token in tokens {
                if token.allSatisfy(\.isASCII) {
                    if lower.range(of: "\\b\(token)\\b", options: .regularExpression) != nil {
                        return weekday
                    }
                } else if lower.contains(token) {
                    return weekday
                }
            }
        }
        return nil
    }

    private static func capture(_ ns: NSString, _ match: NSTextCheckingResult, _ group: Int) -> String? {
        let r = match.range(at: group)
        guard r.location != NSNotFound else { return nil }
        return ns.substring(with: r)
    }
}

/// 1-click intent presets for AI Draft Reply quick-intent popover.
public enum AiDraftIntentPreset: String, CaseIterable, Identifiable, Sendable {
    case confirm = "confirm"
    case reschedule = "reschedule"
    case decline = "decline"
    case auto = "auto"

    public var id: String { rawValue }

    public var iconName: String {
        switch self {
        case .confirm: "checkmark.circle"
        case .reschedule: "calendar.badge.clock"
        case .decline: "hand.raised"
        case .auto: "sparkles"
        }
    }

    public func localizedTitle(localeCode: String) -> String {
        L10n.string("ai.draft_intent.\(rawValue)", localeCode: localeCode)
    }

    public var instructionPrompt: String? {
        switch self {
        case .confirm:
            "Politely confirm receipt and agree to the proposed plan or request concisely."
        case .reschedule:
            "Politely ask to reschedule to another time and propose checking availability."
        case .decline:
            "Politely decline the request with appreciation while keeping the tone warm and professional."
        case .auto:
            nil
        }
    }
}

/// Compact, locale-aware formatter for snooze wake times and follow-up due dates.
public enum ReminderTimeFormatter {
    private static let englishMonths = [
        "Jan", "Feb", "Mar", "Apr", "May", "Jun",
        "Jul", "Aug", "Sep", "Oct", "Nov", "Dec",
    ]

    public static func compactLabel(
        until date: Date,
        now: Date = Date(),
        localeCode: String = "en",
        calendar: Calendar = .current
    ) -> String {
        let isZh = localeCode.lowercased().hasPrefix("zh")
        let comps = calendar.dateComponents([.year, .month, .day, .hour, .minute], from: date)
        let hour = comps.hour ?? 9
        let minute = comps.minute ?? 0
        let clock = String(format: "%02d:%02d", hour, minute)

        let startOfToday = calendar.startOfDay(for: now)
        let startOfTarget = calendar.startOfDay(for: date)
        let dayDiff = calendar.dateComponents([.day], from: startOfToday, to: startOfTarget).day ?? 0

        if dayDiff == 0 {
            return isZh ? "今天 \(clock)" : "Today \(clock)"
        }
        if dayDiff == 1 {
            return isZh ? "明天 \(clock)" : "Tomorrow \(clock)"
        }
        let month = comps.month ?? 1
        let day = comps.day ?? 1
        if isZh {
            return "\(month)月\(day)日 \(clock)"
        }
        let monthName = (1...12).contains(month) ? englishMonths[month - 1] : "\(month)"
        return "\(monthName) \(day) \(clock)"
    }
}
