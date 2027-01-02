import Foundation
import PlumeModels

/// Currency-unit shift detection for `RelatedThreadsAiEngine` Fact Guard, separating
/// cross-currency conversions (e.g., source `$`/`USD` vs. generated `¥`/`RMB`/`CNY`/`EUR`/`GBP`)
/// from missing or altered numeric facts.
extension RelatedThreadsAiEngine {
    struct CurrencyShiftEvaluation: Sendable {
        let warnings: [String]
        let shiftedGeneratedTokensLower: Set<String>
    }

    private struct ExtractedCurrencyAmount {
        let rawToken: String
        let canonicalCode: String
    }

    private static let currencyAmountRegex = try! NSRegularExpression(
        pattern: #"(?:(?:US\$|HK\$|CA\$|AU\$|USD|EUR|GBP|JPY|RMB|CNY|HKD|CAD|AUD|[$€£¥￥])\s?\d[\d,]*(?:\.\d{1,2})?|\d[\d,]*(?:\.\d{1,2})?\s?(?:USD|EUR|GBP|JPY|RMB|CNY|HKD|CAD|AUD|美元|欧元|英镑|日元|人民币))"#,
        options: [.caseInsensitive]
    )

    /// Returns human-readable currency-unit shift warnings (e.g. `USD → ¥148,000`) when
    /// `generatedText` introduces monetary units not present in `sources`.
    public static func detectCurrencyUnitShifts(
        sources: [String],
        generatedText: String
    ) -> [String] {
        evaluateCurrencyUnitShifts(sources: sources, generatedText: generatedText).warnings
    }

    static func evaluateCurrencyUnitShifts(
        sources: [String],
        generatedText: String
    ) -> CurrencyShiftEvaluation {
        let sourceAmounts = extractCurrencyAmounts(from: sources.joined(separator: "\n"))
        guard !sourceAmounts.isEmpty else {
            return CurrencyShiftEvaluation(warnings: [], shiftedGeneratedTokensLower: [])
        }

        let sourceCodes = Set(sourceAmounts.map(\.canonicalCode))
        let sourceLabel = sourceAmounts.map { displayCode(for: $0.canonicalCode) }
            .reduce(into: [String]()) { acc, code in
                if !acc.contains(code) { acc.append(code) }
            }
            .prefix(2)
            .joined(separator: "/")

        let generatedAmounts = extractCurrencyAmounts(from: generatedText)
        var warnings: [String] = []
        var seenWarnings = Set<String>()
        var shiftedTokensLower = Set<String>()

        for item in generatedAmounts {
            guard !isCurrencyCompatible(item.canonicalCode, withSourceCodes: sourceCodes) else {
                continue
            }
            shiftedTokensLower.insert(item.rawToken.lowercased())
            let warning = "\(sourceLabel) → \(item.rawToken)"
            if seenWarnings.insert(warning.lowercased()).inserted {
                warnings.append(warning)
            }
        }

        return CurrencyShiftEvaluation(
            warnings: warnings,
            shiftedGeneratedTokensLower: shiftedTokensLower
        )
    }

    private static func extractCurrencyAmounts(from text: String) -> [ExtractedCurrencyAmount] {
        guard !text.isEmpty else { return [] }
        let ns = text as NSString
        var out: [ExtractedCurrencyAmount] = []
        var seen = Set<String>()
        for match in currencyAmountRegex.matches(in: text, range: NSRange(location: 0, length: ns.length)) {
            let raw = ns.substring(with: match.range).trimmingCharacters(in: .whitespacesAndNewlines)
            guard !raw.isEmpty, let code = canonicalCurrencyCode(for: raw) else { continue }
            if seen.insert(raw.lowercased()).inserted {
                out.append(ExtractedCurrencyAmount(rawToken: raw, canonicalCode: code))
            }
        }
        return out
    }

    private static func canonicalCurrencyCode(for token: String) -> String? {
        let lower = token.lowercased()
        if lower.contains("hk$") || lower.contains("hkd") { return "HKD" }
        if lower.contains("ca$") || lower.contains("cad") { return "CAD" }
        if lower.contains("au$") || lower.contains("aud") { return "AUD" }
        if lower.contains("us$") || lower.contains("usd") || lower.contains("$") || lower.contains("美元") { return "USD" }
        if lower.contains("eur") || lower.contains("€") || lower.contains("欧元") { return "EUR" }
        if lower.contains("gbp") || lower.contains("£") || lower.contains("英镑") { return "GBP" }
        if lower.contains("rmb") || lower.contains("cny") || lower.contains("人民币") { return "CNY" }
        if lower.contains("jpy") || lower.contains("日元") { return "JPY" }
        if lower.contains("¥") || lower.contains("￥") { return "YEN_YUAN" }
        return nil
    }

    private static func isCurrencyCompatible(_ generatedCode: String, withSourceCodes sourceCodes: Set<String>) -> Bool {
        if sourceCodes.contains(generatedCode) { return true }
        if generatedCode == "YEN_YUAN" && (sourceCodes.contains("CNY") || sourceCodes.contains("JPY")) {
            return true
        }
        if (generatedCode == "CNY" || generatedCode == "JPY") && sourceCodes.contains("YEN_YUAN") {
            return true
        }
        return false
    }

    private static func displayCode(for canonicalCode: String) -> String {
        canonicalCode == "YEN_YUAN" ? "¥" : canonicalCode
    }
}
