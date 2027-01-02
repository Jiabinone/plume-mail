import Observation
import PlumeAppCore
import PlumeClient
import PlumeModels
import PlumeReaderKit
import PlumeReaderUI
import SwiftUI

/// Lightweight `@Observable` session coordinator for Reader Inline Glossary Highlights.
/// Keeps `MessageDetailView.swift` lean while synchronizing highlight visibility, clicked
/// DOM terms, focus scrolling, and live audit refreshes across the reading canvas.
@MainActor
@Observable
final class ReaderGlossaryHighlightSession {
    static let shared = ReaderGlossaryHighlightSession()

    private static let enabledDefaultsKey = "plume.reader.inlineGlossaryHighlights.enabled"

    private struct GlossaryAuditCacheKey: Equatable {
        let messageId: String
        let subject: String
        let detailTextLength: Int
        let detailHtmlLength: Int
        let hasTranslation: Bool
        let translationEngine: String?
        let translationTargetLanguage: String?
        let translatedSubject: String
        let translatedParagraphCount: Int
        let translatedParagraphsDigest: UInt64
        let translatedHtmlLength: Int
        let bilingualHtmlLength: Int
        let entriesCount: Int
        let entriesDigest: UInt64
        let auditRevision: Int
        let isDemoMode: Bool
    }

    var isEnabled: Bool
    var inspectedItem: InlineGlossaryTermAudit? = nil
    var clickedExcerpt: String? = nil
    var selectedGlossaryId: String? = nil
    var occurrenceCursorByGlossaryId: [String: Int] = [:]
    var focusTarget: InlineGlossaryFocusTarget? = nil
    var focusNonce: Int = 0
    var auditRevision: Int = 0

    @ObservationIgnored private var cachedAuditKey: GlossaryAuditCacheKey? = nil
    @ObservationIgnored private var cachedAuditValue: InlineGlossaryAuditReport? = nil

    private init() {
        if UserDefaults.standard.object(forKey: Self.enabledDefaultsKey) == nil {
            self.isEnabled = true
        } else {
            self.isEnabled = UserDefaults.standard.bool(forKey: Self.enabledDefaultsKey)
        }
    }

    func setEnabled(_ enabled: Bool, isDemo: Bool) {
        isEnabled = enabled
        if !isDemo {
            UserDefaults.standard.set(enabled, forKey: Self.enabledDefaultsKey)
        }
        if !enabled {
            focusTarget = nil
            inspectedItem = nil
        }
    }

    func triggerFocus(glossaryId: String, occurrenceIndex: Int) {
        focusNonce &+= 1
        occurrenceCursorByGlossaryId[glossaryId] = occurrenceIndex
        selectedGlossaryId = glossaryId
        focusTarget = InlineGlossaryFocusTarget(
            glossaryId: glossaryId,
            occurrenceIndex: max(0, occurrenceIndex),
            nonce: focusNonce
        )
    }

    func bumpAuditRevision() {
        auditRevision &+= 1
    }

    func resetForMessageChange() {
        inspectedItem = nil
        clickedExcerpt = nil
        selectedGlossaryId = nil
        occurrenceCursorByGlossaryId.removeAll()
        focusTarget = nil
        cachedAuditKey = nil
        cachedAuditValue = nil
    }

    func cachedAuditReport(
        for detail: MessageDetail,
        translation: EmailTranslationResult?,
        entries: [TranslationGlossaryEntry],
        isDemoMode: Bool
    ) -> InlineGlossaryAuditReport {
        let key = makeAuditCacheKey(
            detail: detail,
            translation: translation,
            entries: entries,
            isDemoMode: isDemoMode
        )
        if let cachedAuditKey, cachedAuditKey == key, let cachedAuditValue {
            return cachedAuditValue
        }
        let report = InlineGlossaryHighlightEngine.analyze(
            detail: detail,
            translation: translation,
            entries: entries,
            isDemoMode: isDemoMode
        )
        cachedAuditKey = key
        cachedAuditValue = report
        return report
    }

    private func makeAuditCacheKey(
        detail: MessageDetail,
        translation: EmailTranslationResult?,
        entries: [TranslationGlossaryEntry],
        isDemoMode: Bool
    ) -> GlossaryAuditCacheKey {
        var paragraphsHash: UInt64 = 0xcbf29ce484222325
        if let translation {
            for p in translation.paragraphs {
                Self.fnv1aUpdate(&paragraphsHash, p.original)
                Self.fnv1aUpdate(&paragraphsHash, "\u{1F}")
                Self.fnv1aUpdate(&paragraphsHash, p.translated)
                Self.fnv1aUpdate(&paragraphsHash, "\u{1E}")
            }
        }

        var entriesHash: UInt64 = 0xcbf29ce484222325
        for entry in entries {
            Self.fnv1aUpdate(&entriesHash, entry.id.uuidString)
            Self.fnv1aUpdate(&entriesHash, "|")
            Self.fnv1aUpdate(&entriesHash, entry.source)
            Self.fnv1aUpdate(&entriesHash, "|")
            Self.fnv1aUpdate(&entriesHash, entry.target)
            Self.fnv1aUpdate(&entriesHash, entry.preserveOriginal ? "|1|" : "|0|")
            Self.fnv1aUpdate(&entriesHash, entry.note)
            Self.fnv1aUpdate(&entriesHash, entry.isEnabled ? "|1\n" : "|0\n")
        }

        return GlossaryAuditCacheKey(
            messageId: detail.summary.id,
            subject: detail.summary.subject,
            detailTextLength: detail.textBody.utf8.count,
            detailHtmlLength: (detail.sanitizedHtml ?? detail.htmlBody)?.utf8.count ?? -1,
            hasTranslation: translation != nil,
            translationEngine: translation?.engine.rawValue,
            translationTargetLanguage: translation?.targetLanguage.rawValue,
            translatedSubject: translation?.translatedSubject ?? "",
            translatedParagraphCount: translation?.paragraphs.count ?? 0,
            translatedParagraphsDigest: paragraphsHash,
            translatedHtmlLength: translation?.translatedHtml?.utf8.count ?? -1,
            bilingualHtmlLength: translation?.bilingualHtml?.utf8.count ?? -1,
            entriesCount: entries.count,
            entriesDigest: entriesHash,
            auditRevision: auditRevision,
            isDemoMode: isDemoMode
        )
    }

    private static func fnv1aUpdate(_ hash: inout UInt64, _ string: String) {
        for byte in string.utf8 {
            hash ^= UInt64(byte)
            hash = hash &* 0x00000100000001b3
        }
    }
}

extension MessageDetailView {
    var glossarySession: ReaderGlossaryHighlightSession {
        ReaderGlossaryHighlightSession.shared
    }

    var isDemoModeForGlossary: Bool {
        store.isDemoMode || store.launchDemoMode || CommandLine.arguments.contains("--demo")
    }

    var glossaryInspectorBinding: Binding<InlineGlossaryTermAudit?> {
        Binding(
            get: { glossarySession.inspectedItem },
            set: { newValue in
                glossarySession.inspectedItem = newValue
                if newValue == nil {
                    glossarySession.clickedExcerpt = nil
                }
            }
        )
    }

    func activeTranslationForGlossary(_ detail: MessageDetail) -> EmailTranslationResult? {
        guard store.activeTranslation?.messageId == detail.summary.id else { return nil }
        return store.activeTranslation
    }

    func computeGlossaryAuditReport(for detail: MessageDetail) -> InlineGlossaryAuditReport {
        _ = glossarySession.auditRevision
        let entries = TranslationGlossaryStore.shared.entries
        return glossarySession.cachedAuditReport(
            for: detail,
            translation: activeTranslationForGlossary(detail),
            entries: entries,
            isDemoMode: isDemoModeForGlossary
        )
    }

    func activeGlossaryDescriptors(for detail: MessageDetail) -> [InlineGlossaryDescriptor] {
        guard !isDraftDetail(detail), glossarySession.isEnabled else { return [] }
        guard store.showTranslationBar || isDemoModeForGlossary else { return [] }
        return computeGlossaryAuditReport(for: detail).descriptors
    }

    func shouldShowGlossaryHighlightsRibbon(_ detail: MessageDetail) -> Bool {
        guard !isDraftDetail(detail), glossarySession.isEnabled else { return false }
        guard store.showTranslationBar || isDemoModeForGlossary else { return false }
        return !computeGlossaryAuditReport(for: detail).isEmpty
    }

    // MARK: - Inline Translation Capsule Toggle Pill

    func glossaryHighlightsTogglePill(_ detail: MessageDetail) -> GlossaryHighlightsTogglePillView {
        GlossaryHighlightsTogglePillView(store: store, detail: detail)
    }

    // MARK: - Compact Glossary Highlights Ribbon

    func glossaryHighlightsRibbon(_ detail: MessageDetail) -> some View {
        let report = computeGlossaryAuditReport(for: detail)
        return ReaderGlossaryHighlightsRibbonView(
            report: report,
            selectedGlossaryId: glossarySession.selectedGlossaryId,
            localeCode: store.effectiveLocaleCode,
            isDemoMode: isDemoModeForGlossary,
            onSelectItem: { item in
                glossarySession.clickedExcerpt = nil
                glossarySession.triggerFocus(glossaryId: item.glossaryId, occurrenceIndex: 0)
                glossarySession.inspectedItem = item
            },
            onJumpPrevious: {
                jumpGlossaryOccurrence(delta: -1, in: report)
            },
            onJumpNext: {
                jumpGlossaryOccurrence(delta: 1, in: report)
            },
            onHideHighlights: {
                glossarySession.setEnabled(false, isDemo: isDemoModeForGlossary)
            }
        )
    }

    // MARK: - DOM Click Handling & Occurrence Navigation

    func handleGlossaryWebViewClick(_ event: InlineGlossaryClickEvent, for detail: MessageDetail) {
        guard glossarySession.isEnabled else { return }
        let report = computeGlossaryAuditReport(for: detail)
        let matched: InlineGlossaryTermAudit? = report.items.first(where: { $0.glossaryId == event.glossaryId })
            ?? report.items.first(where: {
                $0.highlightToken.caseInsensitiveCompare(event.matchedText) == .orderedSame
                    || $0.sourceTerm.caseInsensitiveCompare(event.matchedText) == .orderedSame
            })
        guard let matched else { return }
        glossarySession.selectedGlossaryId = matched.glossaryId
        glossarySession.clickedExcerpt = event.paragraphExcerpt.isEmpty ? nil : event.paragraphExcerpt
        glossarySession.inspectedItem = matched
    }

    private func jumpGlossaryOccurrence(delta: Int, in report: InlineGlossaryAuditReport) {
        guard !report.items.isEmpty else { return }
        let activeItem: InlineGlossaryTermAudit
        if let selectedId = glossarySession.selectedGlossaryId,
           let existing = report.items.first(where: { $0.glossaryId == selectedId }) {
            activeItem = existing
        } else {
            activeItem = report.items[0]
        }

        let currentIdx = glossarySession.occurrenceCursorByGlossaryId[activeItem.glossaryId] ?? 0
        let total = max(1, activeItem.occurrenceCount)
        if total > 1 {
            let nextOcc = (currentIdx + delta + total) % total
            glossarySession.triggerFocus(glossaryId: activeItem.glossaryId, occurrenceIndex: nextOcc)
        } else if let itemPos = report.items.firstIndex(where: { $0.glossaryId == activeItem.glossaryId }) {
            let nextPos = (itemPos + delta + report.items.count) % report.items.count
            let nextItem = report.items[nextPos]
            glossarySession.triggerFocus(glossaryId: nextItem.glossaryId, occurrenceIndex: 0)
        }
    }

    // MARK: - Inspector Sheet & Live Translation Writeback

    func glossaryInspectorSheetContent(
        _ detail: MessageDetail,
        item: InlineGlossaryTermAudit
    ) -> some View {
        let report = computeGlossaryAuditReport(for: detail)
        let liveItem = report.items.first(where: { $0.glossaryId == item.glossaryId })
            ?? report.items.first(where: {
                $0.sourceTerm.caseInsensitiveCompare(item.sourceTerm) == .orderedSame
            })
            ?? item

        return ReaderGlossaryTermInspectorPopoverView(
            store: store,
            detail: detail,
            item: liveItem,
            activeTranslation: activeTranslationForGlossary(detail),
            clickedExcerpt: glossarySession.clickedExcerpt,
            onApplyRevisedParagraph: { paragraphIndex, revisedText in
                applyGlossaryRevisedParagraph(
                    paragraphIndex: paragraphIndex,
                    revisedText: revisedText,
                    for: detail
                )
            },
            onJumpOccurrence: { occIdx in
                glossarySession.triggerFocus(glossaryId: liveItem.glossaryId, occurrenceIndex: occIdx)
            },
            onGlossaryRuleChanged: {
                glossarySession.bumpAuditRevision()
                refreshInspectedItemAfterMutation(for: detail, sourceTerm: liveItem.sourceTerm)
            }
        )
    }

    func applyGlossaryRevisedParagraph(
        paragraphIndex: Int,
        revisedText: String,
        for detail: MessageDetail
    ) {
        let trimmedRevised = revisedText.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmedRevised.isEmpty else { return }

        let base = activeTranslationForGlossary(detail)
        let effectiveEngine: TranslationEngine = base?.engine ?? (store.settings.ai.enabled ? .ai : store.activeTranslationEngine)
        let targetLang: TranslationTargetLanguage = base?.targetLanguage ?? store.activeTranslationTarget
        let subject = base?.translatedSubject.isEmpty == false ? (base?.translatedSubject ?? detail.summary.subject) : detail.summary.subject

        var updatedParagraphs: [TranslatedParagraph]
        let oldTranslatedText: String
        if let base, !base.paragraphs.isEmpty {
            updatedParagraphs = base.paragraphs
            if paragraphIndex >= 0 && paragraphIndex < updatedParagraphs.count {
                let existing = updatedParagraphs[paragraphIndex]
                oldTranslatedText = existing.translated
                updatedParagraphs[paragraphIndex] = TranslatedParagraph(
                    id: existing.id,
                    original: existing.original,
                    translated: trimmedRevised
                )
            } else {
                oldTranslatedText = ""
                updatedParagraphs.append(
                    TranslatedParagraph(id: updatedParagraphs.count, original: "", translated: trimmedRevised)
                )
            }
        } else {
            let originals = EmailTranslationHelper.extractParagraphs(
                textBody: detail.textBody,
                fallbackHTML: detail.sanitizedHtml ?? detail.htmlBody
            )
            let existingHtmlParagraphs: [String] = {
                if let html = base?.translatedHtml, !html.isEmpty {
                    return EmailTranslationHelper.extractParagraphs(textBody: "", fallbackHTML: html)
                }
                return []
            }()
            var built: [TranslatedParagraph] = []
            let count = max(originals.count, max(existingHtmlParagraphs.count, paragraphIndex + 1))
            var capturedOld = ""
            for idx in 0..<count {
                let orig = idx < originals.count ? originals[idx] : ""
                let prevTr = idx < existingHtmlParagraphs.count ? existingHtmlParagraphs[idx] : orig
                if idx == paragraphIndex {
                    capturedOld = prevTr
                    built.append(TranslatedParagraph(id: idx, original: orig, translated: trimmedRevised))
                } else {
                    built.append(TranslatedParagraph(id: idx, original: orig, translated: prevTr))
                }
            }
            oldTranslatedText = capturedOld
            updatedParagraphs = built
        }

        let updatedTranslatedHtml: String?
        let updatedBilingualHtml: String?
        if let existingTrHtml = base?.translatedHtml,
           !oldTranslatedText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty,
           existingTrHtml.contains(EmailHtmlTranslator.escapeHTML(oldTranslatedText)) {
            let escapedOld = EmailHtmlTranslator.escapeHTML(oldTranslatedText)
            let escapedNew = EmailHtmlTranslator.escapeHTML(trimmedRevised)
            updatedTranslatedHtml = existingTrHtml.replacingOccurrences(of: escapedOld, with: escapedNew)
            updatedBilingualHtml = base?.bilingualHtml?.replacingOccurrences(of: escapedOld, with: escapedNew)
        } else {
            // Clear stale HTML so the reader renders the freshly refined `updatedParagraphs` directly.
            updatedTranslatedHtml = nil
            updatedBilingualHtml = nil
        }

        let updatedResult = EmailTranslationResult(
            messageId: detail.summary.id,
            engine: effectiveEngine,
            sourceLanguageCode: base?.sourceLanguageCode,
            targetLanguage: targetLang,
            translatedSubject: subject,
            paragraphs: updatedParagraphs,
            translatedHtml: updatedTranslatedHtml,
            bilingualHtml: updatedBilingualHtml
        )

        let cacheKey = store.translationCacheKey(
            messageId: detail.summary.id,
            engine: effectiveEngine,
            target: targetLang,
            tone: store.activeTranslationTone
        )
        store.activeTranslationEngine = effectiveEngine
        store.activeTranslationTarget = targetLang
        store.activeTranslation = updatedResult
        store.translationCache[cacheKey] = updatedResult
        store.showTranslationBar = true
        store.translationLoading = false
        store.translationError = nil
        if store.translationDisplayMode == .original {
            store.translationDisplayMode = .bilingual
        }

        if !isDemoModeForGlossary,
           let data = try? JSONEncoder().encode(updatedResult),
           let json = String(data: data, encoding: .utf8) {
            let client = store.client
            Task {
                try? await client.setTranslationCache(key: cacheKey, contentJson: json)
            }
        }

        let currentSourceTerm = glossarySession.inspectedItem?.sourceTerm ?? ""
        glossarySession.bumpAuditRevision()
        refreshInspectedItemAfterMutation(for: detail, sourceTerm: currentSourceTerm)

        let toast = InlineGlossaryHighlightL10n.format(
            "refiner.applied_toast",
            localeCode: store.effectiveLocaleCode,
            Int64(paragraphIndex + 1)
        )
        store.showActionToast(toast)
    }

    private func refreshInspectedItemAfterMutation(for detail: MessageDetail, sourceTerm: String) {
        guard !sourceTerm.isEmpty, glossarySession.inspectedItem != nil else { return }
        let refreshed = computeGlossaryAuditReport(for: detail)
        if let updated = refreshed.items.first(where: {
            $0.sourceTerm.caseInsensitiveCompare(sourceTerm) == .orderedSame
        }) {
            glossarySession.selectedGlossaryId = updated.glossaryId
            glossarySession.inspectedItem = updated
        }
    }
}

struct GlossaryHighlightsTogglePillView: View {
    @Bindable var store: AppStore
    let detail: MessageDetail

    @Environment(\.plumePalette) private var palette
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private var glossarySession: ReaderGlossaryHighlightSession {
        ReaderGlossaryHighlightSession.shared
    }

    private var isDemoMode: Bool {
        store.isDemoMode || store.launchDemoMode || CommandLine.arguments.contains("--demo")
    }

    private var report: InlineGlossaryAuditReport {
        _ = glossarySession.auditRevision
        let activeTranslation = store.activeTranslation?.messageId == detail.summary.id
            ? store.activeTranslation
            : nil
        return glossarySession.cachedAuditReport(
            for: detail,
            translation: activeTranslation,
            entries: TranslationGlossaryStore.shared.entries,
            isDemoMode: isDemoMode
        )
    }

    var body: some View {
        let currentReport = report
        let isOn = glossarySession.isEnabled
        let hasDrift = currentReport.driftCount > 0
        let helpKey = isOn ? "toggle.help.on" : "toggle.help.off"
        let helpText = InlineGlossaryHighlightL10n.string(helpKey, localeCode: store.effectiveLocaleCode)
        let shape = PlumeMetrics.roundedShape(PlumeMetrics.radiusSm)

        Button {
            PlumeMotion.perform(PlumeMotion.snappy, reduceMotion: reduceMotion) {
                glossarySession.setEnabled(!isOn, isDemo: isDemoMode)
            }
        } label: {
            ZStack(alignment: .topTrailing) {
                HStack(spacing: 3) {
                    Image(systemName: isOn ? "highlighter" : "character.book.closed")
                        .font(.system(size: 11, weight: .semibold))
                    if isOn && hasDrift {
                        Text("\(currentReport.driftCount)")
                            .plumeFont(PlumeTypography.timestamp)
                            .fontWeight(.bold)
                            .monospacedDigit()
                    }
                }
                .foregroundStyle(
                    isOn
                        ? (hasDrift ? palette.accentWarning : palette.accentPrimary)
                        : palette.inkSecondary
                )
                .padding(.horizontal, isOn && hasDrift ? 5.5 : 4.5)
                .frame(height: 22)
                .background(
                    shape.fill(
                        isOn
                            ? (hasDrift ? palette.accentWarningSoft : palette.accentPrimarySoft)
                            : Color.clear
                    )
                )

                if !isOn && hasDrift {
                    Circle()
                        .fill(palette.accentWarning)
                        .frame(width: 5, height: 5)
                        .offset(x: -1, y: 1.5)
                }
            }
        }
        .buttonStyle(PlumePressButtonStyle(pressedScale: 0.95))
        .focusEffectDisabled()
        .help(helpText)
        .accessibilityLabel(helpText)
    }
}
