import Foundation

extension ComposeCrossLangEngine {
    /// Matches small non-negative integer tokens (`0...99`, `100`, `1_000`, `10_000`) against
    /// spelled-out English words (with ASCII letter boundary guards) and Chinese numeral forms.
    internal static func matchesSpelledNumber(token: String, in normalizedTranslated: String) -> Bool {
        let cleaned = token
            .trimmingCharacters(in: .whitespacesAndNewlines)
            .replacingOccurrences(of: ",", with: "")
        guard !cleaned.isEmpty,
              !(cleaned.count > 1 && cleaned.hasPrefix("0")),
              cleaned.unicodeScalars.allSatisfy({ $0.value >= 48 && $0.value <= 57 }),
              let value = Int(cleaned) else {
            return false
        }
        guard (0...99).contains(value) || value == 100 || value == 1_000 || value == 10_000 else {
            return false
        }

        for form in englishSpelledForms(for: value) {
            let escaped = NSRegularExpression.escapedPattern(for: form)
            let pattern = "(?<![a-z])\(escaped)(?![a-z])"
            if normalizedTranslated.range(of: pattern, options: .regularExpression) != nil {
                return true
            }
        }

        for form in chineseNumeralForms(for: value) {
            if matchesChineseNumeralForm(form, in: normalizedTranslated) {
                return true
            }
        }

        return false
    }

    /// Parses a standalone English or Chinese spelled-out number (`0...99`, `100`, `1_000`, `10_000`)
    /// or a short quantifier phrase (e.g. `"three days"`, `"三天"`, `"within five hours"`) into its
    /// integer value for bidirectional fact preservation checks.
    internal static func parseSpelledNumber(token: String) -> Int? {
        let trimmed = token.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        guard !trimmed.isEmpty else { return nil }

        if let exact = exactSpelledNumberLookup[trimmed] {
            return exact
        }

        // Check embedded spelled number inside short quantifier/time phrases (guarding non-numeric idioms).
        if trimmed.count <= 32 {
            for (word, value) in englishSpelledWordPairs {
                let escaped = NSRegularExpression.escapedPattern(for: word)
                let pattern = "(?<![a-z])\(escaped)(?![a-z])"
                if trimmed.range(of: pattern, options: .regularExpression) != nil {
                    return value
                }
            }
            for (form, value) in chineseSpelledPairs {
                if matchesChineseNumeralForm(form, in: trimmed) {
                    return value
                }
            }
        }
        return nil
    }

    private static let nonNumericChineseIdioms: [String] = [
        "独一无二", "三番五次", "五花八门", "七上八下", "十全十美",
        "一起", "一定", "一般", "一直", "一样", "一切", "一致", "一下", "一些", "一边",
        "万一", "不一", "唯一", "统一", "不二", "百忙", "千万",
        "一共", "一贯", "一向", "一再", "一概", "一律", "一经", "一并", "一旦",
        "万分", "百般",
    ]

    private static let chineseNumericPrefixChars: Set<Character> = Set("0123456789零〇一二两三四五六七八九十百第")
    private static let chineseQuantifierSuffixChars: Set<Character> = Set("元块美欧日港币万亿%人个次份项条封件台天周月年日点分秒倍")

    private static func matchesChineseNumeralForm(_ form: String, in text: String) -> Bool {
        guard text.contains(form) else { return false }
        let idiomRanges = nonNumericIdiomRanges(in: text)

        var searchStart = text.startIndex
        while searchStart < text.endIndex,
              let range = text.range(of: form, range: searchStart..<text.endIndex) {
            let insideIdiom = idiomRanges.contains { $0.overlaps(range) }
            if !insideIdiom {
                return true
            }
            searchStart = range.upperBound
        }
        return false
    }

    private static func nonNumericIdiomRanges(in text: String) -> [Range<String.Index>] {
        var ranges: [Range<String.Index>] = []
        for idiom in nonNumericChineseIdioms {
            var searchStart = text.startIndex
            while searchStart < text.endIndex,
                  let range = text.range(of: idiom, range: searchStart..<text.endIndex) {
                if idiom == "千万", hasNumericContextAround(range, in: text) {
                    searchStart = range.upperBound
                    continue
                }
                ranges.append(range)
                searchStart = range.upperBound
            }
        }
        return ranges
    }

    private static func hasNumericContextAround(_ range: Range<String.Index>, in text: String) -> Bool {
        if range.lowerBound > text.startIndex {
            let prev = text[text.index(before: range.lowerBound)]
            if chineseNumericPrefixChars.contains(prev) {
                return true
            }
        }
        if range.upperBound < text.endIndex {
            let next = text[range.upperBound]
            if chineseQuantifierSuffixChars.contains(next) {
                return true
            }
        }
        return false
    }

    private static let supportedSpelledValues: [Int] = Array(0...99) + [100, 1_000, 10_000]

    private static let exactSpelledNumberLookup: [String: Int] = {
        var map: [String: Int] = [:]
        for value in supportedSpelledValues {
            for form in englishSpelledForms(for: value) {
                map[form] = value
            }
            for form in chineseNumeralForms(for: value) {
                map[form] = value
            }
        }
        return map
    }()

    private static let englishSpelledWordPairs: [(String, Int)] = {
        var pairs: [(String, Int)] = []
        for value in supportedSpelledValues {
            for form in englishSpelledForms(for: value) {
                pairs.append((form, value))
            }
        }
        return pairs.sorted { $0.0.count > $1.0.count }
    }()

    private static let chineseSpelledPairs: [(String, Int)] = {
        var pairs: [(String, Int)] = []
        for value in supportedSpelledValues {
            for form in chineseNumeralForms(for: value) {
                pairs.append((form, value))
            }
        }
        return pairs.sorted { $0.0.count > $1.0.count }
    }()

    private static func englishSpelledForms(for value: Int) -> [String] {
        let underTwenty = [
            "zero", "one", "two", "three", "four", "five", "six", "seven", "eight", "nine",
            "ten", "eleven", "twelve", "thirteen", "fourteen", "fifteen", "sixteen",
            "seventeen", "eighteen", "nineteen",
        ]
        let tensWords = [
            "", "", "twenty", "thirty", "forty", "fifty", "sixty", "seventy", "eighty", "ninety",
        ]

        if value < 20 {
            return [underTwenty[value]]
        }
        if value < 100 {
            let tens = value / 10
            let ones = value % 10
            if ones == 0 {
                return [tensWords[tens]]
            }
            return [
                "\(tensWords[tens])-\(underTwenty[ones])",
                "\(tensWords[tens]) \(underTwenty[ones])",
            ]
        }
        switch value {
        case 100:
            return ["one hundred", "a hundred", "hundred"]
        case 1_000:
            return ["one thousand", "a thousand", "thousand"]
        case 10_000:
            return ["ten thousand"]
        default:
            return []
        }
    }

    private static func chineseNumeralForms(for value: Int) -> [String] {
        let digits = ["零", "一", "二", "三", "四", "五", "六", "七", "八", "九"]
        switch value {
        case 0:
            return ["零", "〇"]
        case 2:
            return ["二", "两"]
        case 1...9:
            return [digits[value]]
        case 10:
            return ["十", "一十"]
        case 11...19:
            let ones = digits[value % 10]
            return ["十\(ones)", "一十\(ones)"]
        case 20...99:
            let tens = digits[value / 10]
            let ones = value % 10
            if ones == 0 {
                return ["\(tens)十"]
            }
            return ["\(tens)十\(digits[ones])"]
        case 100:
            return ["一百", "百"]
        case 1_000:
            return ["一千", "千"]
        case 10_000:
            return ["一万", "万"]
        default:
            return []
        }
    }
}
