import Foundation
import Observation
import PlumeModels

/// Target cultural register for incremental bilingual mirror drafting.
public enum ComposeMirrorRegister: String, Codable, Sendable, CaseIterable, Identifiable {
    case businessNeutral = "business_neutral"
    case executiveConcise = "executive_concise"
    case warmCollaborative = "warm_collaborative"
    case formalDiplomatic = "formal_diplomatic"

    public var id: String { rawValue }

    public func localizedTitle(localeCode: String) -> String {
        ComposeLiveMirrorL10n.string("mirror.register.\(rawValue).title", localeCode: localeCode)
    }

    public func localizedSubtitle(localeCode: String) -> String {
        ComposeLiveMirrorL10n.string("mirror.register.\(rawValue).subtitle", localeCode: localeCode)
    }
}

/// Output formatting mode when committing mirror-draft paragraphs back to Compose.
public enum ComposeMirrorApplyMode: String, Codable, Sendable, CaseIterable, Identifiable {
    case targetOnly = "target_only"
    case bilingualStacked = "bilingual_stacked"
    case bilingualInterleaved = "bilingual_interleaved"

    public var id: String { rawValue }

    public func localizedTitle(localeCode: String) -> String {
        ComposeLiveMirrorL10n.string("mirror.apply_mode.\(rawValue).title", localeCode: localeCode)
    }

    public func localizedDescription(localeCode: String) -> String {
        ComposeLiveMirrorL10n.string("mirror.apply_mode.\(rawValue).desc", localeCode: localeCode)
    }
}

/// Sync and lock lifecycle state for a single aligned paragraph pair.
public enum ComposeMirrorParagraphState: String, Codable, Sendable, Equatable {
    case idle
    case synced
    case dirty
    case translating
    case locked
    case manualOverride = "manual_override"
    case error

    public func localizedLabel(localeCode: String) -> String {
        ComposeLiveMirrorL10n.string("mirror.state.\(rawValue)", localeCode: localeCode)
    }
}

/// Aligned native↔target paragraph pair with dirty-hash tracking, lock protection, and fidelity audit badges.
public struct ComposeMirrorParagraph: Identifiable, Codable, Sendable, Equatable {
    public let id: UUID
    public var index: Int
    public var sourceText: String
    public var targetText: String
    public var lastSyncedSourceHash: String?
    public var isLocked: Bool
    public var isManuallyEdited: Bool
    public var isTranslating: Bool
    public var errorMessage: String?
    public var factWarnings: [String]
    public var matchedGlossaryTerms: [String]
    public var missingGlossaryTerms: [String]

    public init(
        id: UUID = UUID(),
        index: Int,
        sourceText: String,
        targetText: String = "",
        lastSyncedSourceHash: String? = nil,
        isLocked: Bool = false,
        isManuallyEdited: Bool = false,
        isTranslating: Bool = false,
        errorMessage: String? = nil,
        factWarnings: [String] = [],
        matchedGlossaryTerms: [String] = [],
        missingGlossaryTerms: [String] = []
    ) {
        self.id = id
        self.index = index
        self.sourceText = sourceText
        self.targetText = targetText
        self.lastSyncedSourceHash = lastSyncedSourceHash
        self.isLocked = isLocked
        self.isManuallyEdited = isManuallyEdited
        self.isTranslating = isTranslating
        self.errorMessage = errorMessage
        self.factWarnings = factWarnings
        self.matchedGlossaryTerms = matchedGlossaryTerms
        self.missingGlossaryTerms = missingGlossaryTerms
    }

    /// True when the native source text has non-empty content that differs from the last synced hash.
    public var isSourceDirty: Bool {
        let trimmed = sourceText.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return false }
        return ComposeLiveMirrorEngine.contentHash(trimmed) != lastSyncedSourceHash
    }

    /// Eligible for incremental sync only when unlocked and dirty.
    public var syncEligible: Bool {
        !isLocked && isSourceDirty
    }

    public var hasFidelityWarnings: Bool {
        !factWarnings.isEmpty || !missingGlossaryTerms.isEmpty
    }

    public var state: ComposeMirrorParagraphState {
        if isTranslating { return .translating }
        if errorMessage != nil { return .error }
        if isLocked { return .locked }
        if isSourceDirty { return .dirty }
        if isManuallyEdited { return .manualOverride }
        if lastSyncedSourceHash != nil && !targetText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            return .synced
        }
        return .idle
    }
}

/// Lightweight Writing Voice DNA snapshot loaded safely without cross-module coupling.
public struct ComposeMirrorVoiceSummary: Codable, Sendable, Equatable {
    public let profileName: String
    public let summary: String
    public let directness: Int
    public let warmth: Int
    public let conciseness: Int
    public let formality: Int
    public let preferredGreeting: String?
    public let preferredClosing: String?
    public let culturalRule: String?

    public init(
        profileName: String,
        summary: String,
        directness: Int,
        warmth: Int,
        conciseness: Int,
        formality: Int,
        preferredGreeting: String? = nil,
        preferredClosing: String? = nil,
        culturalRule: String? = nil
    ) {
        self.profileName = profileName
        self.summary = summary
        self.directness = directness
        self.warmth = warmth
        self.conciseness = conciseness
        self.formality = formality
        self.preferredGreeting = preferredGreeting
        self.preferredClosing = preferredClosing
        self.culturalRule = culturalRule
    }
}

/// Persistent in-session mirror workspace snapshot keyed by compose `sessionId`.
public struct ComposeMirrorSessionSnapshot: Codable, Sendable, Equatable {
    public let sessionId: UUID
    public var targetLanguage: TranslationTargetLanguage
    public var register: ComposeMirrorRegister
    public var syncSubject: Bool
    public var autoSyncEnabled: Bool
    public var sourceSubject: String
    public var targetSubject: String
    public var lastSyncedSubjectHash: String?
    public var paragraphs: [ComposeMirrorParagraph]
    public var lastSyncedAt: Date?

    public init(
        sessionId: UUID,
        targetLanguage: TranslationTargetLanguage,
        register: ComposeMirrorRegister = .businessNeutral,
        syncSubject: Bool = true,
        autoSyncEnabled: Bool = false,
        sourceSubject: String = "",
        targetSubject: String = "",
        lastSyncedSubjectHash: String? = nil,
        paragraphs: [ComposeMirrorParagraph] = [],
        lastSyncedAt: Date? = nil
    ) {
        self.sessionId = sessionId
        self.targetLanguage = targetLanguage
        self.register = register
        self.syncSubject = syncSubject
        self.autoSyncEnabled = autoSyncEnabled
        self.sourceSubject = sourceSubject
        self.targetSubject = targetSubject
        self.lastSyncedSubjectHash = lastSyncedSubjectHash
        self.paragraphs = paragraphs
        self.lastSyncedAt = lastSyncedAt
    }

    public var isSubjectDirty: Bool {
        guard syncSubject else { return false }
        let trimmed = sourceSubject.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return false }
        return ComposeLiveMirrorEngine.contentHash(trimmed) != lastSyncedSubjectHash
    }

    public var dirtyUnlockedParagraphs: [ComposeMirrorParagraph] {
        paragraphs.filter(\.syncEligible)
    }

    public var dirtyCount: Int {
        dirtyUnlockedParagraphs.count + (isSubjectDirty ? 1 : 0)
    }

    public var lockedCount: Int {
        paragraphs.filter(\.isLocked).count
    }

    public var syncedCount: Int {
        paragraphs.filter { $0.state == .synced || $0.state == .manualOverride }.count
    }

    public var factWarningCount: Int {
        paragraphs.reduce(0) { $0 + $1.factWarnings.count }
    }

    public var matchedGlossaryCount: Int {
        var unique = Set<String>()
        for paragraph in paragraphs {
            for term in paragraph.matchedGlossaryTerms {
                unique.insert(term)
            }
        }
        return unique.count
    }

    public var missingGlossaryCount: Int {
        var unique = Set<String>()
        for paragraph in paragraphs {
            for term in paragraph.missingGlossaryTerms {
                unique.insert(term)
            }
        }
        return unique.count
    }
}

/// Bounded in-memory cache (up to 8 compose sessions) preserving locks and manual target edits
/// when closing and reopening the Studio within the same compose draft session.
@MainActor
@Observable
public final class ComposeLiveMirrorSessionCache {
    public static let shared = ComposeLiveMirrorSessionCache()

    private var snapshots: [UUID: ComposeMirrorSessionSnapshot] = [:]
    private var insertionOrder: [UUID] = []
    private let maxCachedSessions = 8

    public init() {}

    public func snapshot(for sessionId: UUID) -> ComposeMirrorSessionSnapshot? {
        snapshots[sessionId]
    }

    public func save(_ snapshot: ComposeMirrorSessionSnapshot) {
        var sanitized = snapshot
        for idx in sanitized.paragraphs.indices {
            sanitized.paragraphs[idx].isTranslating = false
            sanitized.paragraphs[idx].index = idx + 1
        }
        snapshots[sanitized.sessionId] = sanitized
        insertionOrder.removeAll { $0 == sanitized.sessionId }
        insertionOrder.append(sanitized.sessionId)
        while insertionOrder.count > maxCachedSessions {
            let evicted = insertionOrder.removeFirst()
            snapshots.removeValue(forKey: evicted)
        }
    }

    public func remove(sessionId: UUID) {
        snapshots.removeValue(forKey: sessionId)
        insertionOrder.removeAll { $0 == sessionId }
    }

    public func clearAll() {
        snapshots.removeAll()
        insertionOrder.removeAll()
    }

    public func badgeSummary(for sessionId: UUID) -> (lockedCount: Int, dirtyCount: Int, hasSession: Bool) {
        guard let snap = snapshots[sessionId] else {
            return (0, 0, false)
        }
        return (snap.lockedCount, snap.dirtyCount, true)
    }
}
