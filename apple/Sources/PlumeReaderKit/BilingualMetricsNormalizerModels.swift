import Foundation

/// Filter category for the Reader Bilingual Metrics, Currency, Date & Timezone Normalizer Studio.
package enum MetricNormalizerCategory: String, CaseIterable, Identifiable, Codable, Sendable {
    case all
    case dateTimezone = "date_timezone"
    case moneyFiscal = "money_fiscal"
    case unitQuantity = "unit_quantity"
    case translationDrift = "translation_drift"

    package var id: String { rawValue }

    package var systemImage: String {
        switch self {
        case .all: "square.grid.2x2"
        case .dateTimezone: "calendar.badge.clock"
        case .moneyFiscal: "banknote"
        case .unitQuantity: "ruler"
        case .translationDrift: "exclamationmark.triangle"
        }
    }

    package func localizedTitle(localeCode: String) -> String {
        BilingualMetricsNormalizerL10n.string("metrics.category.\(rawValue)", localeCode: localeCode)
    }

    package static func from(raw: String?) -> MetricNormalizerCategory {
        let normalized = raw?
            .trimmingCharacters(in: .whitespacesAndNewlines)
            .lowercased()
            .replacingOccurrences(of: "-", with: "_")
            ?? ""
        switch normalized {
        case "date_timezone", "datetz", "date", "timezone", "date_time":
            return .dateTimezone
        case "money_fiscal", "money", "currency", "fiscal":
            return .moneyFiscal
        case "unit_quantity", "unit", "units", "quantity":
            return .unitQuantity
        case "translation_drift", "drift":
            return .translationDrift
        default:
            return .dateTimezone
        }
    }
}

/// Severity / verification confidence for an extracted metric or translation drift finding.
package enum MetricDriftSeverity: String, Codable, Sendable, CaseIterable {
    case verified
    case warning
    case critical

    package var systemImage: String {
        switch self {
        case .verified: "checkmark.seal.fill"
        case .warning: "exclamationmark.triangle.fill"
        case .critical: "exclamationmark.octagon.fill"
        }
    }

    package func localizedTitle(localeCode: String) -> String {
        BilingualMetricsNormalizerL10n.string("metrics.severity.\(rawValue)", localeCode: localeCode)
    }

    package static func from(raw: String?) -> MetricDriftSeverity {
        switch raw?.trimmingCharacters(in: .whitespacesAndNewlines).lowercased() {
        case "critical", "high", "danger", "error":
            return .critical
        case "warning", "caution", "medium", "ambiguous":
            return .warning
        default:
            return .verified
        }
    }
}

/// Provenance of a normalized metric item.
package enum MetricSourceOrigin: String, Codable, Sendable {
    case local
    case ai
    case demo

    package func localizedTitle(localeCode: String) -> String {
        BilingualMetricsNormalizerL10n.string("metrics.origin.\(rawValue)", localeCode: localeCode)
    }
}

/// A single extracted & normalized regional date, timezone, currency, fiscal term, or unit fact.
package struct NormalizedMetricItem: Identifiable, Equatable, Codable, Sendable {
    package let id: String
    package let category: MetricNormalizerCategory
    package let originalExcerpt: String
    package let normalizedValue: String
    package let secondaryDisplay: String
    package let bilingualExplanation: String
    package let disambiguationNote: String
    package let severity: MetricDriftSeverity
    package let isAmbiguous: Bool
    package let sourceOrigin: MetricSourceOrigin

    package init(
        id: String = UUID().uuidString,
        category: MetricNormalizerCategory,
        originalExcerpt: String,
        normalizedValue: String,
        secondaryDisplay: String = "",
        bilingualExplanation: String = "",
        disambiguationNote: String = "",
        severity: MetricDriftSeverity = .verified,
        isAmbiguous: Bool = false,
        sourceOrigin: MetricSourceOrigin = .local
    ) {
        self.id = id
        self.category = category
        self.originalExcerpt = originalExcerpt
        self.normalizedValue = normalizedValue
        self.secondaryDisplay = secondaryDisplay
        self.bilingualExplanation = bilingualExplanation
        self.disambiguationNote = disambiguationNote
        self.severity = severity
        self.isAmbiguous = isAmbiguous
        self.sourceOrigin = sourceOrigin
    }
}

/// Discrepancy detected between the original message metrics and an active translated result.
package struct TranslationDriftFinding: Identifiable, Equatable, Codable, Sendable {
    package let id: String
    package let originalToken: String
    package let translatedToken: String
    package let issueSummary: String
    package let suggestedFix: String
    package let severity: MetricDriftSeverity

    package init(
        id: String = UUID().uuidString,
        originalToken: String,
        translatedToken: String,
        issueSummary: String,
        suggestedFix: String,
        severity: MetricDriftSeverity = .warning
    ) {
        self.id = id
        self.originalToken = originalToken
        self.translatedToken = translatedToken
        self.issueSummary = issueSummary
        self.suggestedFix = suggestedFix
        self.severity = severity
    }
}

/// Ready-to-send confirmation snippet restating exact normalized dates, times, and amounts.
package struct BilingualConfirmationDraft: Equatable, Codable, Sendable {
    package let targetLanguageCode: String
    package let targetLanguageText: String
    package let nativeLanguageText: String
    package let combinedBilingualText: String

    package init(
        targetLanguageCode: String,
        targetLanguageText: String,
        nativeLanguageText: String,
        combinedBilingualText: String? = nil
    ) {
        self.targetLanguageCode = targetLanguageCode
        self.targetLanguageText = targetLanguageText
        self.nativeLanguageText = nativeLanguageText
        if let combinedBilingualText, !combinedBilingualText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            self.combinedBilingualText = combinedBilingualText
        } else {
            let trimmedTarget = targetLanguageText.trimmingCharacters(in: .whitespacesAndNewlines)
            let trimmedNative = nativeLanguageText.trimmingCharacters(in: .whitespacesAndNewlines)
            if trimmedTarget.isEmpty {
                self.combinedBilingualText = trimmedNative
            } else if trimmedNative.isEmpty || trimmedTarget == trimmedNative {
                self.combinedBilingualText = trimmedTarget
            } else {
                self.combinedBilingualText = "\(trimmedTarget)\n\n---\n\(trimmedNative)"
            }
        }
    }
}

/// Compact KPI summary derived from a `BilingualMetricsNormalizerReport`.
package struct MetricsNormalizerScanSummary: Equatable, Codable, Sendable {
    package let totalFacts: Int
    package let ambiguityAlerts: Int
    package let driftCount: Int
    package let criticalDriftCount: Int

    package var hasIssues: Bool {
        ambiguityAlerts > 0 || driftCount > 0
    }

    package init(
        totalFacts: Int,
        ambiguityAlerts: Int,
        driftCount: Int,
        criticalDriftCount: Int
    ) {
        self.totalFacts = totalFacts
        self.ambiguityAlerts = ambiguityAlerts
        self.driftCount = driftCount
        self.criticalDriftCount = criticalDriftCount
    }
}

/// Full output report for the Reader AI Bilingual Metrics, Currency, Date & Timezone Normalizer Studio.
package struct BilingualMetricsNormalizerReport: Equatable, Codable, Sendable {
    package let summaryBanner: String
    package let senderLocaleInference: String
    package let localTimezoneIdentifier: String
    package let items: [NormalizedMetricItem]
    package let driftFindings: [TranslationDriftFinding]
    package let confirmationDraft: BilingualConfirmationDraft
    package let isAiEnriched: Bool
    package let isDemoData: Bool
    package let generatedAt: Date

    package init(
        summaryBanner: String,
        senderLocaleInference: String,
        localTimezoneIdentifier: String,
        items: [NormalizedMetricItem],
        driftFindings: [TranslationDriftFinding],
        confirmationDraft: BilingualConfirmationDraft,
        isAiEnriched: Bool = false,
        isDemoData: Bool = false,
        generatedAt: Date = Date()
    ) {
        self.summaryBanner = summaryBanner
        self.senderLocaleInference = senderLocaleInference
        self.localTimezoneIdentifier = localTimezoneIdentifier
        self.items = items
        self.driftFindings = driftFindings
        self.confirmationDraft = confirmationDraft
        self.isAiEnriched = isAiEnriched
        self.isDemoData = isDemoData
        self.generatedAt = generatedAt
    }

    package var scanSummary: MetricsNormalizerScanSummary {
        let ambiguityCount = items.filter(\.isAmbiguous).count
        let criticalCount = driftFindings.filter { $0.severity == .critical }.count
            + items.filter { $0.severity == .critical }.count
        return MetricsNormalizerScanSummary(
            totalFacts: items.count,
            ambiguityAlerts: ambiguityCount,
            driftCount: driftFindings.count,
            criticalDriftCount: criticalCount
        )
    }

    package func items(matching category: MetricNormalizerCategory) -> [NormalizedMetricItem] {
        switch category {
        case .all:
            return items
        case .translationDrift:
            return items.filter { $0.category == .translationDrift }
        default:
            return items.filter { $0.category == category }
        }
    }
}
