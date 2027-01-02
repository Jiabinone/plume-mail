import Foundation
import PlumeModels

// MARK: - Studio Mode & Source Provenance

/// Active tab inside the Smart Folder Filing & Cross-Language Taxonomy Advisor Studio.
public enum SmartFolderFilingMode: String, Codable, Sendable, CaseIterable, Identifiable, Hashable {
    case currentMessage = "current_message"
    case inboxBatch = "inbox_batch"

    public var id: String { rawValue }

    public var systemImage: String {
        switch self {
        case .currentMessage: "folder.badge.gearshape"
        case .inboxBatch: "tray.2"
        }
    }

    public func localizedTitle(localeCode: String) -> String {
        SmartFolderFilingAiL10n.string("folder_ai.mode.\(rawValue)", localeCode: localeCode)
    }
}

/// Origin of the current filing analysis (live Responses API, deterministic local matcher, or demo mode).
public enum SmartFolderFilingSource: String, Codable, Sendable, Equatable, Hashable {
    case liveAi = "live_ai"
    case localFallback = "local_fallback"
    case demo = "demo"

    public func localizedBadge(localeCode: String) -> String {
        SmartFolderFilingAiL10n.string("folder_ai.source.\(rawValue)", localeCode: localeCode)
    }
}

// MARK: - Folder Candidates & Filing Recommendations

/// Normalized target folder candidate constructed from account folders (plus demo enterprise taxonomy when sparse).
public struct SmartFolderCandidate: Identifiable, Codable, Sendable, Equatable, Hashable {
    public var id: String { folderPath }
    public var folderPath: String
    public var displayName: String
    public var specialUse: SpecialUse
    public var messageCount: UInt64

    public init(
        folderPath: String,
        displayName: String,
        specialUse: SpecialUse = .custom,
        messageCount: UInt64 = 0
    ) {
        self.folderPath = folderPath
        self.displayName = displayName
        self.specialUse = specialUse
        self.messageCount = messageCount
    }
}

/// Single ranked folder recommendation with cross-language rationale and signal pills.
public struct SmartFolderRecommendation: Identifiable, Codable, Sendable, Equatable, Hashable {
    public var id: String
    public var folderPath: String
    public var folderDisplayName: String
    public var confidence: Int
    public var matchedLanguageCue: String
    public var rationaleEn: String
    public var rationaleZh: String
    public var matchedSignals: [String]

    public init(
        id: String = UUID().uuidString,
        folderPath: String,
        folderDisplayName: String,
        confidence: Int,
        matchedLanguageCue: String,
        rationaleEn: String,
        rationaleZh: String,
        matchedSignals: [String] = []
    ) {
        self.id = id
        self.folderPath = folderPath
        self.folderDisplayName = folderDisplayName
        self.confidence = min(100, max(0, confidence))
        self.matchedLanguageCue = matchedLanguageCue
        self.rationaleEn = rationaleEn
        self.rationaleZh = rationaleZh
        self.matchedSignals = matchedSignals
    }

    public func rationale(localeCode: String) -> String {
        let isZh = SmartFolderFilingAiL10n.resolvedLocaleCode(from: localeCode) == "zh-Hans"
        let primary = isZh ? rationaleZh : rationaleEn
        let fallback = isZh ? rationaleEn : rationaleZh
        return primary.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ? fallback : primary
    }
}

/// Suggested new folder when existing taxonomy lacks a dedicated bilingual home for this email topic.
public struct SmartFolderMissingGapProposal: Codable, Sendable, Equatable, Hashable {
    public var suggestedPath: String
    public var bilingualName: String
    public var rationaleEn: String
    public var rationaleZh: String
    public var parentPath: String

    public init(
        suggestedPath: String,
        bilingualName: String,
        rationaleEn: String,
        rationaleZh: String,
        parentPath: String = ""
    ) {
        self.suggestedPath = suggestedPath
        self.bilingualName = bilingualName
        self.rationaleEn = rationaleEn
        self.rationaleZh = rationaleZh
        self.parentPath = parentPath
    }

    public func rationale(localeCode: String) -> String {
        let isZh = SmartFolderFilingAiL10n.resolvedLocaleCode(from: localeCode) == "zh-Hans"
        let primary = isZh ? rationaleZh : rationaleEn
        let fallback = isZh ? rationaleEn : rationaleZh
        return primary.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ? fallback : primary
    }
}

/// Draft auto-filing rule ready for one-click persistence via `store.saveMailRule(_:)`.
public struct SmartFolderAutoRuleDraft: Codable, Sendable, Equatable, Hashable {
    public var ruleName: String
    public var matchMode: RuleMatchMode
    public var senderDomain: String
    public var subjectKeywords: [String]
    public var targetFolderPath: String
    public var summaryEn: String
    public var summaryZh: String

    public init(
        ruleName: String,
        matchMode: RuleMatchMode = .any,
        senderDomain: String,
        subjectKeywords: [String],
        targetFolderPath: String,
        summaryEn: String,
        summaryZh: String
    ) {
        self.ruleName = ruleName
        self.matchMode = matchMode
        self.senderDomain = senderDomain
        self.subjectKeywords = subjectKeywords
        self.targetFolderPath = targetFolderPath
        self.summaryEn = summaryEn
        self.summaryZh = summaryZh
    }

    public func summary(localeCode: String) -> String {
        let isZh = SmartFolderFilingAiL10n.resolvedLocaleCode(from: localeCode) == "zh-Hans"
        let primary = isZh ? summaryZh : summaryEn
        let fallback = isZh ? summaryEn : summaryZh
        return primary.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ? fallback : primary
    }

    /// Converts this AI draft into a validated `MailRule` compatible with `AppStore.saveMailRule(_:)`.
    public func toMailRule(accountId: String?) -> MailRule {
        let cleanFolder = Self.sanitizeFolderPath(targetFolderPath)
        let leafFolder = cleanFolder.split(separator: "/").last.map(String.init) ?? cleanFolder

        let trimmedName = ruleName.trimmingCharacters(in: .whitespacesAndNewlines)
        let safeName = String((trimmedName.isEmpty ? "Auto-File: \(leafFolder)" : trimmedName).prefix(120))

        var conditions: [RuleCondition] = []
        if let cleanDomain = Self.sanitizeDomain(senderDomain) {
            conditions.append(RuleCondition(field: .fromDomain, op: .equals, value: cleanDomain))
        }

        var seenKeywords: Set<String> = []
        for rawKeyword in subjectKeywords {
            let clean = rawKeyword.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !clean.isEmpty else { continue }
            let key = clean.lowercased()
            guard !seenKeywords.contains(key) else { continue }
            seenKeywords.insert(key)
            conditions.append(RuleCondition(field: .subject, op: .contains, value: String(clean.prefix(80))))
            if conditions.count >= 8 { break }
        }

        if conditions.isEmpty {
            conditions.append(RuleCondition(field: .subject, op: .contains, value: leafFolder))
        }

        let effectiveMatchMode: RuleMatchMode = conditions.count > 1 ? matchMode : .all
        let normalizedAccountId: String? = {
            let trimmed = accountId?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
            return trimmed.isEmpty ? nil : trimmed
        }()

        let draft = MailRule(
            id: "",
            name: safeName,
            enabled: true,
            accountId: normalizedAccountId,
            matchMode: effectiveMatchMode,
            conditions: conditions,
            actions: [
                RuleAction(kind: .moveToFolder, value: cleanFolder)
            ],
            stopProcessing: false,
            priority: 40
        )
        return MailRuleHelper.normalizedForEditor(draft)
    }

    private static func sanitizeDomain(_ raw: String) -> String? {
        let trimmed = raw
            .trimmingCharacters(in: .whitespacesAndNewlines)
            .drop(while: { $0 == "@" || $0 == "." })
        var cleaned = String(trimmed).lowercased()
        while cleaned.hasSuffix(".") {
            cleaned.removeLast()
        }
        guard !cleaned.isEmpty,
              !cleaned.contains("@"),
              !cleaned.contains(where: { $0.isWhitespace || $0.isNewline }),
              !cleaned.unicodeScalars.contains(where: { CharacterSet.controlCharacters.contains($0) }) else {
            return nil
        }
        return cleaned
    }

    private static func sanitizeFolderPath(_ raw: String) -> String {
        let cleaned = raw
            .trimmingCharacters(in: .whitespacesAndNewlines)
            .replacingOccurrences(of: "\\", with: "/")
        let segments = cleaned
            .split(separator: "/")
            .map(String.init)
            .filter { !$0.isEmpty && $0 != ".." && $0 != "." }
        let joined = segments.joined(separator: "/")
        let bounded = String(joined.prefix(255))
        return bounded.isEmpty ? "Archive" : bounded
    }
}

/// Complete single-message AI smart folder filing report.
public struct SmartFolderFilingReport: Codable, Sendable, Equatable {
    public var messageId: String
    public var detectedSourceLanguage: String
    public var recommendations: [SmartFolderRecommendation]
    public var missingFolderProposal: SmartFolderMissingGapProposal?
    public var autoRuleDraft: SmartFolderAutoRuleDraft?
    public var source: SmartFolderFilingSource
    public var latencyMs: Int
    public var generatedAt: Date

    public init(
        messageId: String,
        detectedSourceLanguage: String,
        recommendations: [SmartFolderRecommendation],
        missingFolderProposal: SmartFolderMissingGapProposal? = nil,
        autoRuleDraft: SmartFolderAutoRuleDraft? = nil,
        source: SmartFolderFilingSource,
        latencyMs: Int = 0,
        generatedAt: Date = Date()
    ) {
        self.messageId = messageId
        self.detectedSourceLanguage = detectedSourceLanguage
        self.recommendations = Array(recommendations.prefix(3))
        self.missingFolderProposal = missingFolderProposal
        self.autoRuleDraft = autoRuleDraft
        self.source = source
        self.latencyMs = max(0, latencyMs)
        self.generatedAt = generatedAt
    }
}

/// Single row inside the Inbox Batch Pre-Filing tab.
public struct SmartFolderBatchFilingItem: Identifiable, Codable, Sendable, Equatable, Hashable {
    public var id: String { messageId }
    public var messageId: String
    public var subject: String
    public var senderLabel: String
    public var detectedLanguage: String
    public var recommendedFolderPath: String
    public var recommendedFolderDisplayName: String
    public var confidence: Int
    public var rationaleEn: String
    public var rationaleZh: String
    public var isSelected: Bool
    public var isApplied: Bool

    public init(
        messageId: String,
        subject: String,
        senderLabel: String,
        detectedLanguage: String,
        recommendedFolderPath: String,
        recommendedFolderDisplayName: String,
        confidence: Int,
        rationaleEn: String,
        rationaleZh: String,
        isSelected: Bool = true,
        isApplied: Bool = false
    ) {
        self.messageId = messageId
        self.subject = subject
        self.senderLabel = senderLabel
        self.detectedLanguage = detectedLanguage
        self.recommendedFolderPath = recommendedFolderPath
        self.recommendedFolderDisplayName = recommendedFolderDisplayName
        self.confidence = min(100, max(0, confidence))
        self.rationaleEn = rationaleEn
        self.rationaleZh = rationaleZh
        self.isSelected = isSelected
        self.isApplied = isApplied
    }

    public func rationale(localeCode: String) -> String {
        let isZh = SmartFolderFilingAiL10n.resolvedLocaleCode(from: localeCode) == "zh-Hans"
        let primary = isZh ? rationaleZh : rationaleEn
        let fallback = isZh ? rationaleEn : rationaleZh
        return primary.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ? fallback : primary
    }
}
