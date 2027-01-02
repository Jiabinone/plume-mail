import AppKit
import PlumeAppCore
import PlumeModels
import PlumeTriageKit
import SwiftUI

package struct TempMailAiDecoderDrawerView: View {
    package let message: TempMessage
    package let alias: TempAlias?
    @Bindable package var store: AppStore
    @Bindable package var aiState: TempMailAiViewState

    @Environment(\.plumePalette) private var palette
    @Environment(\.openSettings) private var openSettings
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    @State private var showGlossaryPopover: Bool = false
    @State private var copiedActionId: String? = nil
    @State private var copyFeedbackTask: Task<Void, Never>? = nil

    private var localeCode: String { store.effectiveLocaleCode }
    private var isDemo: Bool { store.isDemoMode || store.launchDemoMode }
    private var isExpanded: Bool { aiState.expandedMessageIds.contains(message.id) }
    private var isDecoding: Bool { aiState.decodingMessageIds.contains(message.id) }
    private var result: TempMailAiDecodeResult? { aiState.decodeResults[message.id] }
    private var errorText: String? { aiState.decodeErrors[message.id] }
    private var displayMode: TempMailDisplayMode { aiState.displayMode(for: message.id) }
    private var targetLanguage: TranslationTargetLanguage {
        aiState.targetLanguage(for: message.id, localeCode: localeCode)
    }

    private func l(_ key: String) -> String {
        TempMailAiDecoderL10n.string(key, localeCode: localeCode)
    }

    private func lf(_ key: String, _ args: CVarArg...) -> String {
        String(format: l(key), locale: Locale(identifier: localeCode), arguments: args)
    }

    private var preScanResult: TempMailAiDecodeResult {
        TempMailAiDecoderEngine.analyzeHeuristically(
            message: message,
            alias: alias,
            targetLanguage: targetLanguage
        )
    }

    package var body: some View {
        VStack(alignment: .leading, spacing: PlumeMetrics.space2) {
            triggerHeaderBar

            if isExpanded {
                expandedContent
                    .transition(PlumeMotion.revealTransition(edge: .top, reduceMotion: reduceMotion))
            }
        }
        .onDisappear {
            copyFeedbackTask?.cancel()
        }
    }

    // MARK: - Trigger Bar

    private var triggerHeaderBar: some View {
        let previewSignals = result?.riskSignals ?? preScanResult.riskSignals
        let highOrMedCount = previewSignals.filter { $0.severity >= .medium }.count

        return HStack(spacing: PlumeMetrics.space2) {
            Button {
                toggleDrawer()
            } label: {
                HStack(spacing: 5) {
                    if isDecoding {
                        ProgressView()
                            .controlSize(.mini)
                            .scaleEffect(0.75)
                            .frame(width: 11, height: 11)
                    } else {
                        Image(systemName: isExpanded ? "chevron.up" : "sparkles")
                            .font(.system(size: 10.5, weight: .semibold))
                    }
                    Text(isDecoding ? l("tempmail_ai.drawer.decoding") : l(isExpanded ? "tempmail_ai.drawer.collapse" : "tempmail_ai.drawer.trigger"))
                        .plumeFont(PlumeTypography.caption)
                        .fontWeight(.semibold)
                }
                .foregroundStyle(palette.accentAi)
                .padding(.horizontal, 9)
                .padding(.vertical, 4.5)
                .background(Capsule().fill(palette.accentAiSoft))
                .overlay(
                    Capsule().strokeBorder(
                        palette.accentAi.opacity(palette.isDark ? 0.34 : 0.22),
                        lineWidth: 1
                    )
                )
            }
            .buttonStyle(PlumePressButtonStyle())
            .focusEffectDisabled()

            if highOrMedCount > 0 {
                let hasHigh = previewSignals.contains { $0.severity == .high }
                let tint = hasHigh ? palette.accentDanger : palette.accentWarning
                let bg = hasHigh ? palette.accentDangerSoft : palette.accentWarningSoft
                HStack(spacing: 4) {
                    Image(systemName: hasHigh ? "exclamationmark.triangle.fill" : "exclamationmark.circle.fill")
                        .font(.system(size: 9.5, weight: .semibold))
                    Text(lf(highOrMedCount == 1 ? "tempmail_ai.drawer.risk_flag_badge" : "tempmail_ai.drawer.risk_flags_badge", Int64(highOrMedCount)))
                        .plumeFont(PlumeTypography.badgeCount)
                }
                .foregroundStyle(tint)
                .padding(.horizontal, 7)
                .padding(.vertical, 3)
                .background(Capsule().fill(bg))
            }

            if let result {
                classificationBadge(result.classification)
                verdictBadge(result.verdict)
            }

            Spacer(minLength: 4)

            if isExpanded {
                controlsCluster
            }
        }
    }

    private var controlsCluster: some View {
        let glossaryCount = TranslationGlossaryStore.shared.enabledCount
        return HStack(spacing: 6) {
            Menu {
                ForEach(TranslationTargetLanguage.allCases) { lang in
                    Button {
                        aiState.setTargetLanguage(lang, for: message.id)
                        Task {
                            await aiState.decodeMessage(
                                message,
                                alias: alias,
                                store: store,
                                isDemo: isDemo,
                                forceRefresh: false
                            )
                        }
                    } label: {
                        HStack {
                            Text(lang.nativeName)
                            if lang == targetLanguage {
                                Image(systemName: "checkmark")
                            }
                        }
                    }
                }
            } label: {
                HStack(spacing: 4) {
                    Image(systemName: "globe")
                        .font(.system(size: 10, weight: .semibold))
                    Text(targetLanguage.nativeName)
                        .plumeFont(PlumeTypography.badgeCount)
                }
                .foregroundStyle(palette.inkSecondary)
                .padding(.horizontal, 8)
                .padding(.vertical, 3.5)
                .background(Capsule().fill(palette.surfaceSubtle))
                .overlay(Capsule().strokeBorder(palette.borderSubtle, lineWidth: 1))
            }
            .menuStyle(.borderlessButton)
            .fixedSize()
            .help(l("tempmail_ai.drawer.target_lang"))

            Button {
                showGlossaryPopover.toggle()
            } label: {
                HStack(spacing: 4) {
                    Image(systemName: "book.closed")
                        .font(.system(size: 10, weight: .semibold))
                    Text(lf("tempmail_ai.drawer.glossary_pill", Int64(glossaryCount)))
                        .plumeFont(PlumeTypography.badgeCount)
                }
                .foregroundStyle(glossaryCount > 0 ? palette.accentPrimary : palette.inkSecondary)
                .padding(.horizontal, 7)
                .padding(.vertical, 3.5)
                .background(Capsule().fill(glossaryCount > 0 ? palette.accentPrimarySoft : palette.surfaceSubtle))
            }
            .buttonStyle(PlumePressButtonStyle())
            .focusEffectDisabled()
            .popover(isPresented: $showGlossaryPopover, arrowEdge: .bottom) {
                glossaryPopoverContent
            }

            PlumeIconButton(
                systemImage: "arrow.clockwise",
                isDisabled: isDecoding,
                size: 24,
                iconSize: 10.5,
                helpText: l("tempmail_ai.drawer.refresh")
            ) {
                Task {
                    await aiState.decodeMessage(
                        message,
                        alias: alias,
                        store: store,
                        isDemo: isDemo,
                        forceRefresh: true
                    )
                }
            }
        }
    }

    // MARK: - Expanded Content

    @ViewBuilder
    private var expandedContent: some View {
        VStack(alignment: .leading, spacing: PlumeMetrics.space2 + 2) {
            if let errorText, !errorText.isEmpty {
                HStack(spacing: 6) {
                    Image(systemName: "exclamationmark.triangle.fill")
                        .font(.system(size: 11))
                        .foregroundStyle(palette.accentDanger)
                    Text(errorText)
                        .plumeFont(PlumeTypography.caption)
                        .foregroundStyle(palette.accentDanger)
                }
                .padding(8)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm).fill(palette.accentDangerSoft))
            }

            if let result {
                if result.usedFallback && !store.settings.ai.enabled && !isDemo {
                    HStack(spacing: 6) {
                        Image(systemName: "info.circle.fill")
                            .font(.system(size: 10.5))
                            .foregroundStyle(palette.accentAi)
                        Text(l("tempmail_ai.drawer.ai_disabled_hint"))
                            .plumeFont(PlumeTypography.caption)
                            .foregroundStyle(palette.inkPrimary)
                        Spacer()
                        Button(l("tempmail_ai.drawer.open_settings")) {
                            store.selectedSettingsTab = .ai
                            openSettings()
                        }
                        .buttonStyle(.plain)
                        .plumeFont(PlumeTypography.badgeCount)
                        .foregroundStyle(palette.accentPrimary)
                    }
                    .padding(.horizontal, 9)
                    .padding(.vertical, 6)
                    .background(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm).fill(palette.accentAiSoft))
                }

                // Meta header row: Source -> Target, Trust Score, Provenance
                HStack(spacing: 6) {
                    Text("\(result.detectedSourceLanguage.nativeName) → \(result.targetLanguage.nativeName)")
                        .plumeFont(PlumeTypography.badgeCount)
                        .foregroundStyle(palette.inkSecondary)
                        .padding(.horizontal, 7)
                        .padding(.vertical, 2.5)
                        .background(Capsule().fill(palette.surfaceSubtle))

                    Text(lf("tempmail_ai.drawer.trust_score", Int64(result.trustScore)))
                        .plumeFont(PlumeTypography.badgeCount)
                        .foregroundStyle(scoreTint(result.trustScore))
                        .padding(.horizontal, 7)
                        .padding(.vertical, 2.5)
                        .background(Capsule().fill(scoreBg(result.trustScore)))

                    Spacer()

                    provenancePill(for: result)
                }

                // Translated subject & bilingual summary
                VStack(alignment: .leading, spacing: 5) {
                    if !result.translatedSubject.isEmpty &&
                        result.translatedSubject.caseInsensitiveCompare(message.subject) != .orderedSame {
                        Text(l("tempmail_ai.drawer.translated_subject"))
                            .plumeFont(PlumeTypography.sectionHeader)
                            .foregroundStyle(palette.inkTertiary)
                        Text(result.translatedSubject)
                            .plumeFont(PlumeTypography.cardTitle)
                            .foregroundStyle(palette.inkPrimary)
                            .textSelection(.enabled)
                    }

                    Text(l("tempmail_ai.drawer.summary_title"))
                        .plumeFont(PlumeTypography.sectionHeader)
                        .foregroundStyle(palette.inkTertiary)
                        .padding(.top, 2)
                    Text(result.bilingualSummary)
                        .plumeFont(PlumeTypography.callout)
                        .foregroundStyle(palette.inkPrimary)
                        .textSelection(.enabled)

                    HStack(spacing: 6) {
                        Text(l("tempmail_ai.drawer.verdict_reason") + ":")
                            .plumeFont(PlumeTypography.caption)
                            .fontWeight(.semibold)
                            .foregroundStyle(palette.inkSecondary)
                        Text(result.verdictReason)
                            .plumeFont(PlumeTypography.caption)
                            .foregroundStyle(palette.inkSecondary)
                    }
                    .padding(.top, 2)
                }
                .padding(PlumeMetrics.space2 + 2)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm).fill(palette.surfaceSubtle))

                // Risk signals
                if !result.riskSignals.isEmpty {
                    VStack(alignment: .leading, spacing: 5) {
                        Text(l("tempmail_ai.drawer.risks_title"))
                            .plumeFont(PlumeTypography.sectionHeader)
                            .foregroundStyle(palette.inkTertiary)
                        ForEach(result.riskSignals) { sig in
                            riskSignalRow(sig)
                        }
                    }
                }

                // Extracted actions
                if !result.extractedActions.isEmpty {
                    VStack(alignment: .leading, spacing: 5) {
                        Text(l("tempmail_ai.drawer.actions_title"))
                            .plumeFont(PlumeTypography.sectionHeader)
                            .foregroundStyle(palette.inkTertiary)
                        PlumeFlowLayout(horizontalSpacing: 6, verticalSpacing: 6) {
                            ForEach(result.extractedActions) { action in
                                extractedActionChip(action)
                            }
                        }
                    }
                }

                // Display mode toggle + Paragraph reader
                VStack(alignment: .leading, spacing: PlumeMetrics.space2) {
                    HStack {
                        Text(l("tempmail_ai.drawer.reader_title"))
                            .plumeFont(PlumeTypography.sectionHeader)
                            .foregroundStyle(palette.inkTertiary)
                        Spacer()
                        displayModeToggle
                    }

                    paragraphReader(result.paragraphs)
                }
            } else if isDecoding {
                HStack(spacing: 8) {
                    ProgressView().controlSize(.small)
                    Text(l("tempmail_ai.drawer.decoding"))
                        .plumeFont(PlumeTypography.callout)
                        .foregroundStyle(palette.inkSecondary)
                }
                .padding(PlumeMetrics.space3)
            }
        }
        .padding(PlumeMetrics.space3)
        .background(
            PlumeMetrics.roundedShape(PlumeMetrics.radiusSm + 2)
                .fill(palette.surfaceCard)
        )
        .overlay(
            PlumeMetrics.roundedShape(PlumeMetrics.radiusSm + 2)
                .strokeBorder(palette.borderSubtle, lineWidth: 1)
        )
    }

    // MARK: - Reader & Subviews

    private var displayModeToggle: some View {
        HStack(spacing: 2) {
            ForEach(TempMailDisplayMode.allCases) { mode in
                let selected = displayMode == mode
                Button {
                    PlumeMotion.perform(PlumeMotion.snappy, reduceMotion: reduceMotion) {
                        aiState.setDisplayMode(mode, for: message.id)
                    }
                } label: {
                    Text(mode.localizedTitle(localeCode: localeCode))
                        .plumeFont(PlumeTypography.badgeCount)
                        .foregroundStyle(selected ? palette.accentAi : palette.inkSecondary)
                        .padding(.horizontal, 8)
                        .padding(.vertical, 3.5)
                        .background(
                            PlumeMetrics.roundedShape(PlumeMetrics.radiusXs)
                                .fill(selected ? palette.accentAiSoft : Color.clear)
                        )
                }
                .buttonStyle(.plain)
                .focusEffectDisabled()
            }
        }
        .padding(2)
        .background(
            PlumeMetrics.roundedShape(PlumeMetrics.radiusSm)
                .fill(palette.surfaceSubtle)
        )
        .overlay(
            PlumeMetrics.roundedShape(PlumeMetrics.radiusSm)
                .strokeBorder(palette.borderSubtle, lineWidth: 1)
        )
    }

    @ViewBuilder
    private func paragraphReader(_ paragraphs: [TempMailBilingualParagraph]) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            ForEach(paragraphs) { para in
                VStack(alignment: .leading, spacing: 4) {
                    if displayMode == .original || displayMode == .bilingual {
                        Text(para.original)
                            .plumeFont(PlumeTypography.body)
                            .foregroundStyle(displayMode == .bilingual ? palette.inkSecondary : palette.inkPrimary)
                            .textSelection(.enabled)
                            .frame(maxWidth: .infinity, alignment: .leading)
                    }
                    if displayMode == .translated || displayMode == .bilingual {
                        Text(para.translated)
                            .plumeFont(PlumeTypography.body)
                            .foregroundStyle(palette.inkPrimary)
                            .textSelection(.enabled)
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .padding(.leading, displayMode == .bilingual ? 8 : 0)
                            .overlay(alignment: .leading) {
                                if displayMode == .bilingual {
                                    RoundedRectangle(cornerRadius: 1)
                                        .fill(palette.accentAi)
                                        .frame(width: 2)
                                }
                            }
                    }
                }
                if para.id != paragraphs.last?.id {
                    Rectangle().fill(palette.borderSubtle).frame(height: 1)
                }
            }
        }
        .padding(PlumeMetrics.space2 + 2)
        .background(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm).fill(palette.canvasDetail))
    }

    private func riskSignalRow(_ sig: TempMailRiskSignal) -> some View {
        let tint: Color = switch sig.severity {
        case .high: palette.accentDanger
        case .medium: palette.accentWarning
        case .low: palette.accentPrimary
        }
        let bg: Color = switch sig.severity {
        case .high: palette.accentDangerSoft
        case .medium: palette.accentWarningSoft
        case .low: palette.accentPrimarySoft
        }
        return VStack(alignment: .leading, spacing: 3) {
            HStack(spacing: 6) {
                Text(sig.severity.localizedTitle(localeCode: localeCode).uppercased())
                    .plumeFont(PlumeTypography.keycap)
                    .foregroundStyle(tint)
                    .padding(.horizontal, 5)
                    .padding(.vertical, 1.5)
                    .background(Capsule().fill(bg))
                Text(sig.title)
                    .plumeFont(PlumeTypography.caption)
                    .fontWeight(.semibold)
                    .foregroundStyle(palette.inkPrimary)
            }
            Text(sig.explanation)
                .plumeFont(PlumeTypography.caption)
                .foregroundStyle(palette.inkSecondary)
            if !sig.evidenceSnippet.isEmpty {
                Text(sig.evidenceSnippet)
                    .font(.system(size: 10.5, weight: .regular, design: .monospaced))
                    .foregroundStyle(palette.inkTertiary)
                    .lineLimit(1)
                    .truncationMode(.middle)
            }
        }
        .padding(8)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm).fill(bg.opacity(0.45)))
    }

    @ViewBuilder
    private func extractedActionChip(_ action: TempMailExtractedAction) -> some View {
        let isCopied = copiedActionId == action.id
        switch action.kind {
        case .copyCode:
            Button {
                store.copyOtp(action.value)
                triggerActionCopied(action.id)
            } label: {
                HStack(spacing: 4) {
                    Image(systemName: isCopied ? "checkmark" : action.kind.systemImage)
                        .font(.system(size: 10, weight: .semibold))
                    Text(isCopied ? l("tempmail_ai.drawer.copied_value") : action.label)
                        .plumeFont(PlumeTypography.badgeCount)
                }
                .foregroundStyle(isCopied ? palette.accentSuccess : palette.accentOtp)
                .padding(.horizontal, 8)
                .padding(.vertical, 4)
                .background(Capsule().fill(isCopied ? palette.accentSuccessSoft : palette.accentOtpSoft))
            }
            .buttonStyle(PlumePressButtonStyle())
            .focusEffectDisabled()

        case .verifyLink, .cancelTrial, .optOut:
            HStack(spacing: 4) {
                Button {
                    if let url = URL(string: action.value),
                       let scheme = url.scheme?.lowercased(),
                       scheme == "https" || scheme == "http" {
                        NSWorkspace.shared.open(url)
                    }
                } label: {
                    HStack(spacing: 4) {
                        Image(systemName: action.kind.systemImage)
                            .font(.system(size: 10, weight: .semibold))
                        Text(action.label)
                            .plumeFont(PlumeTypography.badgeCount)
                    }
                }
                .buttonStyle(.plain)
                .help("\(l("tempmail_ai.drawer.open_link")): \(action.value)")

                Button {
                    NSPasteboard.general.clearContents()
                    NSPasteboard.general.setString(action.value, forType: .string)
                    triggerActionCopied(action.id)
                } label: {
                    Image(systemName: isCopied ? "checkmark" : "doc.on.doc")
                        .font(.system(size: 9.5, weight: .semibold))
                }
                .buttonStyle(.plain)
                .help(l("tempmail_ai.drawer.copy_link"))
            }
            .foregroundStyle(action.kind == .cancelTrial ? palette.accentWarning : palette.accentPrimary)
            .padding(.horizontal, 8)
            .padding(.vertical, 4)
            .background(
                Capsule().fill(action.kind == .cancelTrial ? palette.accentWarningSoft : palette.accentPrimarySoft)
            )

        case .deadline:
            HStack(spacing: 4) {
                Image(systemName: action.kind.systemImage)
                    .font(.system(size: 10, weight: .semibold))
                Text(action.label)
                    .plumeFont(PlumeTypography.badgeCount)
            }
            .foregroundStyle(palette.inkSecondary)
            .padding(.horizontal, 8)
            .padding(.vertical, 4)
            .background(Capsule().fill(palette.surfaceSubtle))
        }
    }

    private var glossaryPopoverContent: some View {
        let entries = TranslationGlossaryStore.shared.enabledEntries
        let matched = Set((result?.matchedGlossaryTerms ?? []).map { $0.lowercased() })
        return VStack(alignment: .leading, spacing: 8) {
            Text(l("tempmail_ai.drawer.glossary_title"))
                .plumeFont(PlumeTypography.cardTitle)
                .foregroundStyle(palette.inkPrimary)

            if entries.isEmpty {
                Text(l("tempmail_ai.drawer.glossary_empty"))
                    .plumeFont(PlumeTypography.caption)
                    .foregroundStyle(palette.inkSecondary)
            } else {
                ForEach(entries.prefix(8)) { entry in
                    HStack(spacing: 6) {
                        Text(entry.source)
                            .plumeFont(PlumeTypography.caption)
                            .fontWeight(.semibold)
                            .foregroundStyle(palette.inkPrimary)
                        Text("→")
                            .foregroundStyle(palette.inkTertiary)
                        Text(entry.effectivePreserveOriginal ? l("tempmail_ai.drawer.glossary_keep") : entry.target)
                            .plumeFont(PlumeTypography.caption)
                            .foregroundStyle(palette.inkSecondary)
                        Spacer()
                        if matched.contains(entry.source.lowercased()) {
                            Text(l("tempmail_ai.drawer.glossary_matched"))
                                .plumeFont(PlumeTypography.keycap)
                                .foregroundStyle(palette.accentSuccess)
                                .padding(.horizontal, 5)
                                .padding(.vertical, 1)
                                .background(Capsule().fill(palette.accentSuccessSoft))
                        }
                    }
                }
            }
        }
        .padding(PlumeMetrics.space3)
        .frame(width: 320)
    }

    private func classificationBadge(_ kind: TempMailMessageClassification) -> some View {
        HStack(spacing: 4) {
            Image(systemName: kind.systemImage)
                .font(.system(size: 9.5, weight: .semibold))
            Text(kind.localizedTitle(localeCode: localeCode))
                .plumeFont(PlumeTypography.badgeCount)
        }
        .foregroundStyle(palette.inkSecondary)
        .padding(.horizontal, 7)
        .padding(.vertical, 3)
        .background(Capsule().fill(palette.surfaceSubtle))
    }

    private func verdictBadge(_ verdict: TempMailKeepOrBurnVerdict) -> some View {
        let tint: Color = switch verdict {
        case .keepForTrial: palette.accentPrimary
        case .keepForReceipt: palette.accentWarning
        case .safeToBurn: palette.accentSuccess
        case .burnImmediately: palette.accentDanger
        }
        let bg: Color = switch verdict {
        case .keepForTrial: palette.accentPrimarySoft
        case .keepForReceipt: palette.accentWarningSoft
        case .safeToBurn: palette.accentSuccessSoft
        case .burnImmediately: palette.accentDangerSoft
        }
        return HStack(spacing: 4) {
            Image(systemName: verdict.systemImage)
                .font(.system(size: 9.5, weight: .semibold))
            Text(verdict.localizedTitle(localeCode: localeCode))
                .plumeFont(PlumeTypography.badgeCount)
        }
        .foregroundStyle(tint)
        .padding(.horizontal, 7)
        .padding(.vertical, 3)
        .background(Capsule().fill(bg))
    }

    private func provenancePill(for res: TempMailAiDecodeResult) -> some View {
        let key: String = if res.fromCache {
            "tempmail_ai.drawer.source_cache"
        } else if !res.usedFallback {
            "tempmail_ai.drawer.source_live"
        } else if isDemo {
            "tempmail_ai.drawer.source_demo"
        } else {
            "tempmail_ai.drawer.source_heuristic"
        }
        return Text(l(key))
            .plumeFont(PlumeTypography.keycap)
            .foregroundStyle(palette.inkTertiary)
            .padding(.horizontal, 6)
            .padding(.vertical, 2)
            .background(Capsule().fill(palette.surfaceSubtle))
    }

    private func scoreTint(_ score: Int) -> Color {
        if score >= 75 { return palette.accentSuccess }
        if score >= 50 { return palette.accentWarning }
        return palette.accentDanger
    }

    private func scoreBg(_ score: Int) -> Color {
        if score >= 75 { return palette.accentSuccessSoft }
        if score >= 50 { return palette.accentWarningSoft }
        return palette.accentDangerSoft
    }

    private func toggleDrawer() {
        PlumeMotion.perform(PlumeMotion.standard, reduceMotion: reduceMotion) {
            aiState.toggleExpanded(messageId: message.id)
        }
        if aiState.expandedMessageIds.contains(message.id) && aiState.decodeResults[message.id] == nil {
            Task {
                await aiState.decodeMessage(
                    message,
                    alias: alias,
                    store: store,
                    isDemo: isDemo,
                    forceRefresh: false
                )
            }
        }
    }

    private func triggerActionCopied(_ id: String) {
        copyFeedbackTask?.cancel()
        PlumeMotion.perform(PlumeMotion.snappy, reduceMotion: reduceMotion) {
            copiedActionId = id
        }
        copyFeedbackTask = Task {
            try? await Task.sleep(for: .milliseconds(1600))
            guard !Task.isCancelled else { return }
            PlumeMotion.perform(PlumeMotion.snappy, reduceMotion: reduceMotion) {
                copiedActionId = nil
            }
        }
    }
}
