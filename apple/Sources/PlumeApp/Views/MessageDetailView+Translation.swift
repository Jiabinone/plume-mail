import PlumeModels
import PlumeAppCore
import PlumeReaderKit
import PlumeReaderUI
import SwiftUI

extension MessageDetailView {
    // MARK: - Inline Translation Controls & Views

    func inlineTranslationCapsule(_ detail: MessageDetail) -> InlineTranslationCapsuleView {
        InlineTranslationCapsuleView(
            store: store,
            detail: detail,
            expandedTopCapsule: $expandedTopCapsule
        )
    }

    func shouldShowTranslationTelemetryBanner(_ detail: MessageDetail) -> Bool {
        if shouldShowGlossaryHighlightsRibbon(detail) { return true }
        return shouldShowReasoningTelemetryBarOnly(detail)
    }

    private func shouldShowReasoningTelemetryBarOnly(_ detail: MessageDetail) -> Bool {
        guard store.showTranslationBar else { return false }
        if let telemetry = TranslationStreamReasoningHub.shared.state(for: detail.summary.id),
           telemetry.isReasoningActive || telemetry.hasReasoning {
            return true
        }
        let activeTranslation = (store.activeTranslation?.messageId == detail.summary.id)
            ? store.activeTranslation
            : nil
        return TranslationStreamFidelityEngine.audit(
            detail: detail,
            translation: activeTranslation,
            glossaryEntries: TranslationGlossaryStore.shared.entries
        ).matchedCount > 0
    }

    func translationReasoningTelemetryBanner(_ detail: MessageDetail) -> some View {
        let activeTranslation = (store.activeTranslation?.messageId == detail.summary.id)
            ? store.activeTranslation
            : nil
        return VStack(spacing: PlumeMetrics.space2) {
            if shouldShowReasoningTelemetryBarOnly(detail) {
                TranslationStreamReasoningBarView(
                    store: store,
                    detail: detail,
                    translation: activeTranslation,
                    onForceGlossaryRetranslate: {
                        Task {
                            await store.requestTranslation(
                                for: detail,
                                target: store.activeTranslationTarget,
                                engine: .ai,
                                forceRefresh: true
                            )
                        }
                    }
                )
            }
            if shouldShowGlossaryHighlightsRibbon(detail) {
                glossaryHighlightsRibbon(detail)
            }
        }
    }

    func translationErrorBanner(_ detail: MessageDetail, error err: String) -> some View {
        PlumeGlassCard(
            cornerRadius: PlumeMetrics.radiusMd,
            padding: EdgeInsets(top: 9, leading: 14, bottom: 9, trailing: 12),
            elevation: .flat,
            accentBarColor: palette.accentWarning,
            tint: palette.accentWarning
        ) {
            HStack(spacing: PlumeMetrics.space2 + 2) {
                Image(systemName: "exclamationmark.triangle.fill")
                    .font(.system(size: 12))
                    .foregroundStyle(palette.accentWarning)
                Text(err)
                    .plumeFont(PlumeTypography.caption)
                    .foregroundStyle(palette.inkSecondary)
                    .lineLimit(2)
                Spacer()
                PlumeSubtlePillButton(title: store.l("translation.retry")) {
                    Task {
                        await store.requestTranslation(
                            for: detail,
                            target: store.activeTranslationTarget,
                            engine: store.activeTranslationEngine
                        )
                    }
                }
                if store.activeTranslationEngine == .system {
                    PlumeSubtlePillButton(
                        title: store.l("translation.try_ai"),
                        prominentTint: palette.accentPrimary
                    ) {
                        Task {
                            await store.requestTranslation(
                                for: detail,
                                target: store.activeTranslationTarget,
                                engine: .ai
                            )
                        }
                    }
                }
            }
        }
    }

    func bilingualBodyView(translation: EmailTranslationResult) -> some View {
        let glossaryDescriptors = store.selectedDetail.map { activeGlossaryDescriptors(for: $0) } ?? []
        return ScrollView {
            LazyVStack(alignment: .leading, spacing: PlumeMetrics.space4 + 2) {
                ForEach(translation.paragraphs) { paragraph in
                    VStack(alignment: .leading, spacing: 7) {
                        if !paragraph.original.isEmpty {
                            Text(glossaryDescriptors.isEmpty
                                ? AttributedString(paragraph.original)
                                : InlineGlossaryHighlightEngine.buildAttributedText(paragraph.original, descriptors: glossaryDescriptors, isDark: palette.isDark))
                                .font(.system(size: round(13 * store.readerZoom)))
                                .foregroundStyle(palette.inkSecondary)
                                .lineSpacing(4)
                                .textSelection(.enabled)
                        }
                        if !paragraph.translated.isEmpty {
                            Text(glossaryDescriptors.isEmpty
                                ? AttributedString(paragraph.translated)
                                : InlineGlossaryHighlightEngine.buildAttributedText(paragraph.translated, descriptors: glossaryDescriptors, isDark: palette.isDark))
                                .font(.system(size: round(14 * store.readerZoom)))
                                .foregroundStyle(palette.inkPrimary)
                                .lineSpacing(5)
                                .textSelection(.enabled)
                                .padding(.leading, 12.5)
                                .padding(.vertical, 2)
                                .overlay(alignment: .leading) {
                                    RoundedRectangle(cornerRadius: 1.5, style: .continuous)
                                        .fill(palette.accentPrimary.opacity(0.75))
                                        .frame(width: 2.5)
                                }
                        }
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                }
            }
            .frame(maxWidth: store.readerWidthMode.maxContentWidth ?? .infinity, alignment: .leading)
            .padding(.horizontal, PlumeMetrics.space6)
            .padding(.vertical, PlumeMetrics.space5)
            .frame(maxWidth: .infinity, alignment: .center)
        }
    }

    func translatedBodyView(translation: EmailTranslationResult) -> some View {
        let glossaryDescriptors = store.selectedDetail.map { activeGlossaryDescriptors(for: $0) } ?? []
        return ScrollView {
            VStack(alignment: .leading, spacing: PlumeMetrics.space4) {
                ForEach(translation.paragraphs) { paragraph in
                    if !paragraph.translated.isEmpty {
                        Text(glossaryDescriptors.isEmpty
                            ? AttributedString(paragraph.translated)
                            : InlineGlossaryHighlightEngine.buildAttributedText(paragraph.translated, descriptors: glossaryDescriptors, isDark: palette.isDark))
                            .font(.system(size: round(14 * store.readerZoom)))
                            .foregroundStyle(palette.inkPrimary)
                            .lineSpacing(6)
                            .textSelection(.enabled)
                            .frame(maxWidth: .infinity, alignment: .leading)
                    }
                }
            }
            .frame(maxWidth: store.readerWidthMode.maxContentWidth ?? .infinity, alignment: .leading)
            .padding(.horizontal, PlumeMetrics.space6)
            .padding(.vertical, PlumeMetrics.space5)
            .frame(maxWidth: .infinity, alignment: .center)
        }
    }
}

struct InlineTranslationCapsuleView: View {
    @Bindable var store: AppStore
    let detail: MessageDetail
    @Binding var expandedTopCapsule: MessageDetailView.TopBarCapsule?

    @Environment(\.openWindow) private var openWindow
    @Environment(\.plumePalette) private var palette
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        let capsuleShape = PlumeMetrics.roundedShape(PlumeMetrics.radiusSm + 2)
        let loadingHelp = store.activeTranslationEngine == .system
            ? store.l("translation.loading_system")
            : store.l("translation.loading_ai")
        let senderPref = store.senderPreference(for: detail.summary.from.address)
        let hasSenderPref = senderPref != nil
        let glossaryStore = TranslationGlossaryStore.shared
        let activeGlossaryCount = glossaryStore.enabledCount
        let hasGlossaryBadge = activeGlossaryCount > 0
        let toneTitle = store.activeTranslationTone.localizedTitle(localeCode: store.effectiveLocaleCode)
        let baseTooltip = "\(store.l("translation.target_label")): \(store.activeTranslationTarget.nativeName) · \(store.l("translation.engine_label")): \(store.activeTranslationEngine.localizedTitle(localeCode: store.effectiveLocaleCode)) · \(toneTitle)"
        let settingsTooltip = hasSenderPref
            ? "\(baseTooltip) · \(store.l("translation.sender_pref.active_hint"))"
            : baseTooltip

        HStack(spacing: 2) {
            if store.isStreamingTranslation {
                HStack(spacing: 4) {
                    ProgressView()
                        .controlSize(.mini)
                        .scaleEffect(0.75)
                        .frame(width: 14, height: 14)

                    if store.streamingTotalSegmentCount > 0 {
                        let progressText = TranslationGlossaryL10n.format(
                            "stream.progress",
                            localeCode: store.effectiveLocaleCode,
                            store.streamingTranslatedSegmentCount,
                            store.streamingTotalSegmentCount
                        )
                        let progressHelp = TranslationGlossaryL10n.format(
                            "stream.progress.help",
                            localeCode: store.effectiveLocaleCode,
                            store.streamingTranslatedSegmentCount,
                            store.streamingTotalSegmentCount
                        )
                        Text(progressText)
                            .plumeFont(PlumeTypography.timestamp)
                            .fontWeight(.semibold)
                            .monospacedDigit()
                            .foregroundStyle(palette.accentPrimary)
                            .help(progressHelp)
                    }

                    Button {
                        store.cancelActiveTranslateStream()
                    } label: {
                        HStack(spacing: 3) {
                            Image(systemName: "stop.fill")
                                .font(.system(size: 7.5, weight: .bold))
                            Text(TranslationGlossaryL10n.string("stream.stop", localeCode: store.effectiveLocaleCode))
                                .plumeFont(PlumeTypography.timestamp)
                                .fontWeight(.semibold)
                        }
                        .foregroundStyle(palette.accentDanger)
                        .padding(.horizontal, 6)
                        .padding(.vertical, 2.5)
                        .background(
                            Capsule().fill(palette.accentDangerSoft)
                        )
                    }
                    .buttonStyle(PlumePressButtonStyle(pressedScale: 0.94))
                    .help(TranslationGlossaryL10n.string("stream.stop.help", localeCode: store.effectiveLocaleCode))
                    .accessibilityLabel(TranslationGlossaryL10n.string("stream.stop.help", localeCode: store.effectiveLocaleCode))
                }
                .padding(.leading, 3)
                .padding(.trailing, 2)
            } else if store.translationLoading {
                ProgressView()
                    .controlSize(.mini)
                    .scaleEffect(0.8)
                    .frame(width: 18, height: 18)
                    .padding(.leading, 2)
                    .help(loadingHelp)
                    .accessibilityLabel(loadingHelp)
            }

            HStack(spacing: 2) {
                ForEach(TranslationDisplayMode.allCases) { mode in
                    let isSelected = store.translationDisplayMode == mode
                    Button {
                        PlumeMotion.perform(PlumeMotion.hover, reduceMotion: reduceMotion) {
                            store.translationDisplayMode = mode
                        }
                    } label: {
                        Text(mode.localizedTitle(localeCode: store.effectiveLocaleCode))
                            .plumeFont(PlumeTypography.caption)
                            .fontWeight(isSelected ? .semibold : .medium)
                            .foregroundStyle(isSelected ? palette.inkOnAccent : palette.inkSecondary)
                            .padding(.horizontal, 7.5)
                            .padding(.vertical, 3.5)
                            .background(
                                PlumeMetrics.roundedShape(PlumeMetrics.radiusSm)
                                    .fill(isSelected ? palette.accentPrimary : Color.clear)
                            )
                            .contentShape(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm))
                    }
                    .buttonStyle(PlumePressButtonStyle(pressedScale: 0.96))
                    .fixedSize()
                }
            }

            Rectangle()
                .fill(palette.borderSubtle)
                .frame(width: 1, height: 13)
                .padding(.horizontal, 3)

            Menu {
                Section(store.l("translation.target_label")) {
                    ForEach(TranslationTargetLanguage.allCases) { lang in
                        Button {
                            Task {
                                await store.requestTranslation(
                                    for: detail,
                                    target: lang,
                                    engine: store.activeTranslationEngine
                                )
                            }
                        } label: {
                            HStack {
                                Text(lang.nativeName)
                                if lang == store.activeTranslationTarget {
                                    Image(systemName: "checkmark")
                                }
                            }
                        }
                    }
                }

                Section(store.l("translation.engine_label")) {
                    ForEach(TranslationEngine.allCases) { engine in
                        Button {
                            Task {
                                await store.requestTranslation(
                                    for: detail,
                                    target: store.activeTranslationTarget,
                                    engine: engine
                                )
                            }
                        } label: {
                            HStack {
                                Text(engine.localizedTitle(localeCode: store.effectiveLocaleCode))
                                if engine == store.activeTranslationEngine {
                                    Image(systemName: "checkmark")
                                }
                            }
                        }
                    }
                }

                Section(TranslationGlossaryL10n.string("tone.section", localeCode: store.effectiveLocaleCode)) {
                    ForEach(TranslationTone.allCases) { tone in
                        Button {
                            Task {
                                await store.setTranslationTone(tone, for: detail)
                            }
                        } label: {
                            HStack {
                                Text(tone.localizedTitle(localeCode: store.effectiveLocaleCode))
                                if tone == store.activeTranslationTone {
                                    Image(systemName: "checkmark")
                                }
                            }
                        }
                    }
                }

                Section(TranslationGlossaryL10n.string("menu.glossary.section", localeCode: store.effectiveLocaleCode)) {
                    Button {
                        store.configureTranslationGlossaryForCurrentMode()
                        store.showTranslationGlossarySheet = true
                    } label: {
                        let title = activeGlossaryCount > 0
                            ? TranslationGlossaryL10n.format(
                                "menu.glossary.open_count",
                                localeCode: store.effectiveLocaleCode,
                                activeGlossaryCount
                            )
                            : TranslationGlossaryL10n.string(
                                "menu.glossary.open",
                                localeCode: store.effectiveLocaleCode
                            )
                        Label(title, systemImage: "character.book.closed")
                    }

                    Button {
                        Task {
                            await store.requestTranslation(
                                for: detail,
                                target: store.activeTranslationTarget,
                                engine: .ai,
                                forceRefresh: true
                            )
                        }
                    } label: {
                        Label(
                            TranslationGlossaryL10n.string(
                                "menu.glossary.retranslate",
                                localeCode: store.effectiveLocaleCode
                            ),
                            systemImage: "arrow.triangle.2.circlepath"
                        )
                    }

                    Button {
                        NotificationCenter.default.post(
                            name: .openThreadBilingualTranscriptStudio,
                            object: detail.summary.id
                        )
                    } label: {
                        Label(
                            ThreadBilingualTranscriptL10n.string(
                                "transcript.menu.open",
                                localeCode: store.effectiveLocaleCode
                            ),
                            systemImage: "captions.bubble"
                        )
                    }

                    Button {
                        ParallelSplitReaderCoordinator.shared.open(detail: detail)
                    } label: {
                        Label(
                            ParallelSplitReaderL10n.string(
                                "split.menu.open",
                                localeCode: store.effectiveLocaleCode
                            ),
                            systemImage: "rectangle.split.2x1"
                        )
                    }
                }

                Section(store.l("translation.sender_pref.section")) {
                    let preferredMode: TranslationDisplayMode = store.translationDisplayMode == .bilingual ? .bilingual : .translated
                    let isRememberedAuto = senderPref?.autoTranslate == true
                        && senderPref?.parsedDisplayMode == preferredMode
                        && senderPref?.parsedEngine == store.activeTranslationEngine
                    Button {
                        Task {
                            await store.rememberSenderTranslationPreference(
                                for: detail.summary.from.address,
                                autoTranslate: true,
                                displayMode: preferredMode,
                                engine: store.activeTranslationEngine
                            )
                        }
                    } label: {
                        HStack {
                            Text(store.l("translation.sender_pref.remember_current"))
                            if isRememberedAuto {
                                Image(systemName: "checkmark")
                            }
                        }
                    }

                    Button {
                        Task {
                            await store.rememberSenderTranslationPreference(
                                for: detail.summary.from.address,
                                autoTranslate: false,
                                displayMode: nil,
                                engine: nil
                            )
                        }
                    } label: {
                        HStack {
                            Text(store.l("translation.sender_pref.never_auto"))
                            if senderPref?.autoTranslate == false {
                                Image(systemName: "checkmark")
                            }
                        }
                    }

                    if hasSenderPref {
                        Button(role: .destructive) {
                            Task {
                                await store.resetSenderPreference(for: detail.summary.from.address)
                            }
                        } label: {
                            Label(store.l("translation.sender_pref.reset"), systemImage: "arrow.counterclockwise")
                        }
                    }
                }
            } label: {
                ZStack(alignment: .topTrailing) {
                    Image(systemName: "globe")
                        .font(.system(size: 12, weight: .medium))
                        .foregroundStyle(
                            (hasSenderPref || hasGlossaryBadge) ? palette.accentPrimary : palette.inkSecondary
                        )
                        .frame(width: 22, height: 22)
                    if hasSenderPref || hasGlossaryBadge {
                        Circle()
                            .fill(hasGlossaryBadge ? palette.accentAi : palette.accentPrimary)
                            .frame(width: 5.5, height: 5.5)
                            .offset(x: -1.5, y: 2)
                    }
                }
            }
            .menuStyle(.borderlessButton)
            .menuIndicator(.hidden)
            .fixedSize()
            .help(settingsTooltip)
            .accessibilityLabel(settingsTooltip)

            TranslationCompareTriggerButton(store: store, detail: detail)
            TranslationSegmentRefinerButtonView(store: store, detail: detail)
            BilingualMetricsNormalizerButtonView(
                store: store,
                detail: detail,
                onOpenReplyWithSnippet: { snippet in
                    store.prepareReply(detail: detail, replyAll: false)
                    let trimmed = snippet.trimmingCharacters(in: .whitespacesAndNewlines)
                    if !trimmed.isEmpty {
                        let existing = store.composeState.body.trimmingCharacters(in: .whitespacesAndNewlines)
                        store.composeState.body = existing.isEmpty ? trimmed : "\(trimmed)\n\n\(existing)"
                    }
                    openWindow(id: "compose")
                }
            )
            TranslationFidelityQaTriggerView(store: store, detail: detail)
            ReaderPlainLanguageButtonView(
                store: store,
                detail: detail,
                onOpenComposeWithBrief: { brief in
                    store.prepareForward(detail: detail)
                    let trimmed = brief.trimmingCharacters(in: .whitespacesAndNewlines)
                    if !trimmed.isEmpty {
                        let existing = store.composeState.body.trimmingCharacters(in: .whitespacesAndNewlines)
                        store.composeState.body = existing.isEmpty ? trimmed : "\(trimmed)\n\n\(existing)"
                    }
                    openWindow(id: "compose")
                }
            )
            ThreadBilingualTranscriptButtonView(
                store: store,
                detail: detail,
                onOpenReplyWithSummary: { summaryDraft in
                    store.prepareReply(detail: detail, replyAll: false)
                    let trimmed = summaryDraft.trimmingCharacters(in: .whitespacesAndNewlines)
                    if !trimmed.isEmpty {
                        let existing = store.composeState.body.trimmingCharacters(in: .whitespacesAndNewlines)
                        store.composeState.body = existing.isEmpty ? trimmed : "\(trimmed)\n\n\(existing)"
                    }
                    openWindow(id: "compose")
                }
            )

            GlossaryHighlightsTogglePillView(store: store, detail: detail)

            PlumeIconButton(
                systemImage: "xmark",
                size: 22,
                iconSize: 10,
                helpText: store.l("translation.close"),
                accessibilityLabelText: store.l("translation.close")
            ) {
                PlumeMotion.perform(PlumeMotion.snappy, reduceMotion: reduceMotion) {
                    expandedTopCapsule = nil
                    store.dismissTranslation()
                }
            }
        }
        .padding(.horizontal, 4)
        .frame(height: PlumeMetrics.iconButtonSize)
        .background(
            capsuleShape.fill(palette.isDark ? palette.surfaceCard : palette.surfaceSubtle)
        )
        .overlay(
            capsuleShape.strokeBorder(
                palette.accentPrimary.opacity(palette.isDark ? 0.34 : 0.24),
                lineWidth: 1
            )
        )
        .sheet(isPresented: $store.showTranslationGlossarySheet) {
            let plainExcerpt: String = {
                let raw = detail.textBody.trimmingCharacters(in: .whitespacesAndNewlines)
                if !raw.isEmpty {
                    return String(raw.prefix(2400))
                }
                return String(
                    EmailTranslationHelper.extractParagraphs(
                        textBody: detail.textBody,
                        fallbackHTML: detail.sanitizedHtml ?? detail.htmlBody
                    ).joined(separator: "\n").prefix(2400)
                )
            }()
            let msgCtx = GlossaryMessageContext(
                messageId: detail.id,
                subject: detail.summary.subject,
                sender: detail.summary.from.displayLabel,
                bodyExcerpt: plainExcerpt,
                detectedLanguageHint: store.activeTranslation?.sourceLanguageCode
            )
            TranslationGlossarySheetView(
                localeCode: store.effectiveLocaleCode,
                isDemoMode: store.isDemoMode || store.launchDemoMode,
                canRetranslate: true,
                store: store,
                activeMessageContext: msgCtx,
                onApplyAndRetranslate: {
                    Task {
                        await store.applyGlossaryAndRetranslate(for: detail)
                    }
                }
            )
        }
        .parallelSplitReaderSheetHost(store: store)
    }
}
