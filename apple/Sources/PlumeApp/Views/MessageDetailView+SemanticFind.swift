import PlumeAppCore
import PlumeModels
import PlumeReaderKit
import PlumeReaderUI
import SwiftUI

extension MessageDetailView {
    // MARK: - Cross-Language AI Semantic Find & Bilingual Passage Decoder

    func readerSemanticFindCapsule(
        _ detail: MessageDetail,
        showingHtmlBody: Bool,
        effectiveHtml: String?
    ) -> some View {
        ReaderSemanticFindTriggerCapsule(
            store: store,
            detail: detail,
            showingHtmlBody: showingHtmlBody,
            effectiveHtml: effectiveHtml,
            onJumpToQuote: { quote in
                let nextNonce = (semanticFindScrollTarget?.nonce ?? 0) + 1
                semanticFindScrollTarget = (quote, nextNonce)
            },
            onQuoteReply: { hit, detectedEmailLanguage in
                openSemanticFindQuoteReply(
                    detail: detail,
                    hit: hit,
                    detectedEmailLanguage: detectedEmailLanguage
                )
            }
        )
        .id("semantic-find-\(detail.summary.id)")
    }

    private func openSemanticFindQuoteReply(
        detail: MessageDetail,
        hit: ReaderSemanticFindHit,
        detectedEmailLanguage: String?
    ) {
        store.prepareReply(detail: detail, replyAll: false)
        let draft = ReaderSemanticFindEngine.buildQuoteReplyDraft(
            hit: hit,
            detail: detail,
            detectedEmailLanguage: detectedEmailLanguage,
            localeCode: store.effectiveLocaleCode
        )
        let sig = store.signatureForAccount(id: detail.summary.accountId, context: .reply)
        store.composeState.subject = draft.subject
        store.composeState.body = ComposeSignatureHelper.applyInitialSignature(body: draft.body, signature: sig)
        store.composeState.suggestedTranslateLanguage = draft.suggestedLanguage
        openWindow(id: "compose")
    }
}

/// Self-contained trigger capsule owning popover, studio sheet, query, and per-message search history
/// so `MessageDetailView.swift` stays lean and state resets automatically per message ID.
private struct ReaderSemanticFindTriggerCapsule: View {
    @Bindable var store: AppStore
    let detail: MessageDetail
    let showingHtmlBody: Bool
    let effectiveHtml: String?
    let onJumpToQuote: (String) -> Void
    let onQuoteReply: (ReaderSemanticFindHit, String?) -> Void

    @Environment(\.plumePalette) private var palette
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    @State private var showPopover: Bool = false
    @State private var showStudioSheet: Bool = false
    @State private var studioInitialHitId: String? = nil
    @State private var query: String = ""
    @State private var targetLanguage: TranslationTargetLanguage
    @State private var report: ReaderSemanticFindReport? = nil
    @State private var history: [ReaderSemanticSearchHistoryItem] = []

    init(
        store: AppStore,
        detail: MessageDetail,
        showingHtmlBody: Bool,
        effectiveHtml: String?,
        onJumpToQuote: @escaping (String) -> Void,
        onQuoteReply: @escaping (ReaderSemanticFindHit, String?) -> Void
    ) {
        self.store = store
        self.detail = detail
        self.showingHtmlBody = showingHtmlBody
        self.effectiveHtml = effectiveHtml
        self.onJumpToQuote = onJumpToQuote
        self.onQuoteReply = onQuoteReply
        _targetLanguage = State(initialValue: store.activeTranslationTarget)
    }

    private var localeCode: String { store.effectiveLocaleCode }

    private var pillLabel: String {
        if let count = report?.hits.count, count > 0 {
            return ReaderSemanticFindL10n.format("pill.label_hits", localeCode: localeCode, Int64(count))
        }
        return ReaderSemanticFindL10n.string("pill.label", localeCode: localeCode)
    }

    var body: some View {
        let isActive = showPopover || showStudioSheet || (report?.hits.isEmpty == false)
        let helpText = ReaderSemanticFindL10n.string("pill.help", localeCode: localeCode)
        let a11yLabel = ReaderSemanticFindL10n.string("pill.accessibility", localeCode: localeCode)

        Button {
            PlumeMotion.perform(PlumeMotion.snappy, reduceMotion: reduceMotion) {
                showPopover.toggle()
            }
        } label: {
            HStack(spacing: 6) {
                Image(systemName: "text.magnifyingglass")
                    .font(.system(size: 11, weight: .semibold))
                    .foregroundStyle(isActive ? palette.accentAi : palette.inkSecondary)

                Text(pillLabel)
                    .plumeFont(PlumeTypography.caption)
                    .fontWeight(.medium)
                    .monospacedDigit()
                    .foregroundStyle(isActive ? palette.accentAi : palette.inkSecondary)
                    .lineLimit(1)

                Image(systemName: "chevron.down")
                    .font(.system(size: 9, weight: .semibold))
                    .foregroundStyle(isActive ? palette.accentAi : palette.inkTertiary)
            }
            .padding(.horizontal, 10)
            .padding(.vertical, 4.5)
            .background(
                Capsule()
                    .fill(isActive ? palette.accentAiSoft : palette.surfaceSubtle)
            )
            .overlay(
                Capsule()
                    .strokeBorder(
                        isActive
                            ? palette.accentAi.opacity(palette.isDark ? 0.38 : 0.28)
                            : palette.borderSubtle,
                        lineWidth: 1
                    )
            )
        }
        .buttonStyle(PlumePressButtonStyle(pressedScale: 0.97))
        .focusEffectDisabled()
        .help(helpText)
        .accessibilityLabel("\(a11yLabel): \(pillLabel)")
        .popover(isPresented: $showPopover, arrowEdge: .bottom) {
            ReaderSemanticFindPopoverView(
                store: store,
                detail: detail,
                effectiveHtml: effectiveHtml,
                showingHtmlBody: showingHtmlBody,
                query: $query,
                targetLanguage: $targetLanguage,
                report: $report,
                history: $history,
                onJumpToQuote: { quote in
                    onJumpToQuote(quote)
                },
                onOpenStudio: { focusedHit in
                    studioInitialHitId = focusedHit?.id
                    showPopover = false
                    showStudioSheet = true
                },
                onClose: {
                    showPopover = false
                }
            )
        }
        .sheet(isPresented: $showStudioSheet) {
            ReaderSemanticFindStudioSheetView(
                store: store,
                detail: detail,
                effectiveHtml: effectiveHtml,
                showingHtmlBody: showingHtmlBody,
                query: $query,
                targetLanguage: $targetLanguage,
                report: $report,
                history: $history,
                initialHitId: studioInitialHitId,
                onJumpToQuote: { quote in
                    onJumpToQuote(quote)
                },
                onQuoteReply: { hit, detectedLang in
                    onQuoteReply(hit, detectedLang)
                }
            )
        }
    }
}
