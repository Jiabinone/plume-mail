import Observation
import PlumeAppCore
import PlumeClient
import PlumeModels
import PlumeReaderKit
import PlumeReaderUI
import SwiftUI

/// Lightweight `@MainActor @Observable` presentation coordinator for the
/// Side-by-Side Bilingual Split Reader Studio, keeping `MessageDetailView.swift` untouched.
@MainActor
@Observable
final class ParallelSplitReaderCoordinator {
    static let shared = ParallelSplitReaderCoordinator()

    var presentedDetail: MessageDetail? = nil

    func open(detail: MessageDetail) {
        presentedDetail = detail
    }

    func dismiss() {
        presentedDetail = nil
    }
}

struct ParallelSplitReaderSheetHostModifier: ViewModifier {
    @Bindable var store: AppStore
    @State private var coordinator = ParallelSplitReaderCoordinator.shared

    func body(content: Content) -> some View {
        content
            .sheet(item: $coordinator.presentedDetail) { detail in
                ParallelSplitReaderStudioSheetView(
                    store: store,
                    detail: detail,
                    onApplyParagraphRevision: { paragraphIndex, revisedText in
                        Self.applyParallelSplitParagraphRevision(
                            store: store,
                            detail: detail,
                            paragraphIndex: paragraphIndex,
                            revisedText: revisedText
                        )
                    }
                )
                .plumeThemeScope()
            }
            .onChange(of: store.selectedDetail?.summary.id) { _, newId in
                if let presentedId = coordinator.presentedDetail?.summary.id,
                   presentedId != newId {
                    coordinator.dismiss()
                }
            }
            .onDisappear {
                coordinator.dismiss()
            }
    }

    static func applyParallelSplitParagraphRevision(
        store: AppStore,
        detail: MessageDetail,
        paragraphIndex: Int,
        revisedText: String
    ) {
        let trimmedRevised = revisedText.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmedRevised.isEmpty else { return }

        let base: EmailTranslationResult? = (store.activeTranslation?.messageId == detail.summary.id)
            ? store.activeTranslation
            : nil
        let effectiveEngine: TranslationEngine = base?.engine
            ?? (store.settings.ai.enabled ? .ai : store.activeTranslationEngine)
        let targetLang: TranslationTargetLanguage = base?.targetLanguage ?? store.activeTranslationTarget
        let subject: String = {
            if let subj = base?.translatedSubject, !subj.isEmpty {
                return subj
            }
            return detail.summary.subject
        }()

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
            let isDemo = store.isDemoMode || store.launchDemoMode || CommandLine.arguments.contains("--demo")
            let demoBaseline: [ParallelSplitParagraphPair] = {
                guard isDemo else { return [] }
                store.configureTranslationGlossaryForCurrentMode()
                return ParallelSplitReaderEngine.buildDeck(
                    detail: detail,
                    translation: nil,
                    targetLanguage: targetLang,
                    glossaryEntries: TranslationGlossaryStore.shared.entries,
                    isDemoMode: true,
                    localeCode: store.effectiveLocaleCode
                ).pairs
            }()
            let existingHtmlParagraphs: [String] = {
                if let html = base?.translatedHtml, !html.isEmpty {
                    return EmailTranslationHelper.extractParagraphs(textBody: "", fallbackHTML: html)
                }
                return []
            }()
            var built: [TranslatedParagraph] = []
            let count = max(originals.count, max(existingHtmlParagraphs.count, max(demoBaseline.count, paragraphIndex + 1)))
            var capturedOld = ""
            for idx in 0..<count {
                let orig: String = {
                    if idx < demoBaseline.count { return demoBaseline[idx].original }
                    return idx < originals.count ? originals[idx] : ""
                }()
                let prevTr: String = {
                    if idx < existingHtmlParagraphs.count { return existingHtmlParagraphs[idx] }
                    if idx < demoBaseline.count { return demoBaseline[idx].translated }
                    return ""
                }()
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

        if let data = try? JSONEncoder().encode(updatedResult),
           let json = String(data: data, encoding: .utf8) {
            let client = store.client
            Task {
                try? await client.setTranslationCache(key: cacheKey, contentJson: json)
            }
        }

        ReaderGlossaryHighlightSession.shared.bumpAuditRevision()
        let toast = ParallelSplitReaderL10n.format(
            "split.toast.applied",
            localeCode: store.effectiveLocaleCode,
            Int64(paragraphIndex + 1)
        )
        store.showActionToast(toast)
    }
}

extension View {
    func parallelSplitReaderSheetHost(store: AppStore) -> some View {
        modifier(ParallelSplitReaderSheetHostModifier(store: store))
    }
}

extension MessageDetailView {
    func openParallelSplitReaderStudio(for detail: MessageDetail) {
        ParallelSplitReaderCoordinator.shared.open(detail: detail)
    }
}
