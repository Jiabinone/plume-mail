import AppKit
import PlumeAppCore
import PlumeComposeKit
import PlumeModels
import SwiftUI

/// Reusable live streaming output + collapsible Responses API reasoning trace + telemetry HUD panel
/// shared by Consistency Audit (Tab 2) and Grounded Bilingual Draft (Tab 3), plus Tab 3's
/// grounded draft controls, ready-to-insert result card, and Studio context header views.
package struct ComposeRagGroundingStreamPanelView: View {
    package let localeCode: String
    package let isStreaming: Bool
    package let isReasoningActive: Bool
    package let streamedText: String
    package let reasoningText: String
    package let ttftMs: Int?
    package let elapsedMs: Int
    package let charsPerSecond: Double
    package let glossaryInjectedCount: Int
    package let isDemoStream: Bool
    package let wasCanceled: Bool
    package let errorMessage: String?
    package let emptyTitle: String
    package let emptySubtitle: String
    package let emptySystemImage: String
    package let onStop: () -> Void
    package let onRetry: () -> Void

    @Environment(\.plumePalette) private var palette
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    @State private var isReasoningExpanded: Bool = true
    @State private var copiedReasoning: Bool = false

    package init(
        localeCode: String,
        isStreaming: Bool,
        isReasoningActive: Bool,
        streamedText: String,
        reasoningText: String,
        ttftMs: Int?,
        elapsedMs: Int,
        charsPerSecond: Double,
        glossaryInjectedCount: Int,
        isDemoStream: Bool,
        wasCanceled: Bool,
        errorMessage: String?,
        emptyTitle: String,
        emptySubtitle: String,
        emptySystemImage: String,
        onStop: @escaping () -> Void,
        onRetry: @escaping () -> Void
    ) {
        self.localeCode = localeCode
        self.isStreaming = isStreaming
        self.isReasoningActive = isReasoningActive
        self.streamedText = streamedText
        self.reasoningText = reasoningText
        self.ttftMs = ttftMs
        self.elapsedMs = elapsedMs
        self.charsPerSecond = charsPerSecond
        self.glossaryInjectedCount = glossaryInjectedCount
        self.isDemoStream = isDemoStream
        self.wasCanceled = wasCanceled
        self.errorMessage = errorMessage
        self.emptyTitle = emptyTitle
        self.emptySubtitle = emptySubtitle
        self.emptySystemImage = emptySystemImage
        self.onStop = onStop
        self.onRetry = onRetry
    }

    private func l(_ key: String) -> String { ComposeRagGroundingL10n.string(key, localeCode: localeCode) }
    private func lf(_ key: String, _ args: CVarArg...) -> String {
        ComposeRagGroundingL10n.formatArgs(key, localeCode: localeCode, arguments: args)
    }

    private var hasStreamText: Bool { !streamedText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty }
    private var hasReasoning: Bool { !reasoningText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty }
    private var showTelemetryBar: Bool { isStreaming || hasStreamText || hasReasoning || elapsedMs > 0 || wasCanceled }

    package var body: some View {
        VStack(alignment: .leading, spacing: PlumeMetrics.space2 + 2) {
            if showTelemetryBar { telemetryHudBar }
            if isReasoningActive || hasReasoning { reasoningTraceCard }
            if let err = errorMessage, !err.isEmpty { errorCard(err) }
            if isStreaming || hasStreamText {
                streamOutputCard
            } else if errorMessage == nil {
                emptyStateCard
            }
        }
    }

    private var telemetryHudBar: some View {
        HStack(spacing: 8) {
            HStack(spacing: 5) {
                Circle().fill(statusColor).frame(width: 7, height: 7)
                Text(statusLabel).plumeFont(PlumeTypography.timestamp).fontWeight(.semibold).foregroundStyle(statusColor)
            }
            .padding(.horizontal, 8).padding(.vertical, 3)
            .background(statusColor.opacity(0.14)).clipShape(Capsule())

            if let ttftMs { hudMetricPill(lf("rag.stream.hud_ttft_fmt", Int64(ttftMs)), icon: "bolt.fill") }
            if charsPerSecond > 0.5 { hudMetricPill(lf("rag.stream.hud_speed_fmt", charsPerSecond), icon: "speedometer") }
            if elapsedMs > 0 { hudMetricPill(lf("rag.stream.hud_elapsed_fmt", Double(elapsedMs) / 1000.0), icon: "clock") }
            if glossaryInjectedCount > 0 {
                hudMetricPill(lf("rag.stream.hud_glossary_fmt", Int64(glossaryInjectedCount)), icon: "lock.doc")
            }
            if isDemoStream {
                Text(l("rag.badge.demo")).plumeFont(PlumeTypography.keycap)
                    .foregroundStyle(palette.accentSuccess)
                    .padding(.horizontal, 7).padding(.vertical, 2.5)
                    .background(palette.accentSuccessSoft).clipShape(Capsule())
            }
            Spacer()
            if isStreaming {
                Button(action: onStop) {
                    HStack(spacing: 4) {
                        Image(systemName: "stop.fill").font(.system(size: 8.5, weight: .bold))
                        Text(l("rag.stream.stop")).plumeFont(PlumeTypography.timestamp).fontWeight(.semibold)
                    }
                    .foregroundStyle(palette.accentDanger)
                    .padding(.horizontal, 9).padding(.vertical, 4)
                    .background(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm).fill(palette.accentDangerSoft))
                    .overlay(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm).strokeBorder(palette.accentDanger.opacity(0.32), lineWidth: 1))
                }
                .buttonStyle(PlumePressButtonStyle())
            }
        }
        .padding(.horizontal, 10).padding(.vertical, 7)
        .background(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm).fill(palette.surfaceSubtle))
        .overlay(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm).strokeBorder(palette.borderSubtle, lineWidth: 1))
    }

    private var statusColor: Color {
        isStreaming ? palette.accentAi : (wasCanceled ? palette.accentWarning : palette.accentSuccess)
    }

    private var statusLabel: String {
        isStreaming ? l("rag.stream.status_live") : (wasCanceled ? l("rag.stream.status_canceled") : l("rag.stream.status_done"))
    }

    private func hudMetricPill(_ text: String, icon: String) -> some View {
        HStack(spacing: 3.5) {
            Image(systemName: icon).font(.system(size: 9, weight: .semibold)).foregroundStyle(palette.inkTertiary)
            Text(text).plumeFont(PlumeTypography.timestamp).foregroundStyle(palette.inkSecondary)
        }
        .padding(.horizontal, 6).padding(.vertical, 2.5)
        .background(palette.surfaceCard).clipShape(Capsule())
    }

    private var reasoningTraceCard: some View {
        PlumeGlassCard(
            cornerRadius: PlumeMetrics.radiusMd,
            padding: EdgeInsets(top: 10, leading: 12, bottom: 10, trailing: 12),
            elevation: .flat,
            accentBarColor: palette.accentAi,
            tint: palette.accentAi
        ) {
            VStack(alignment: .leading, spacing: 8) {
                HStack(spacing: 6) {
                    if isReasoningActive && !reduceMotion {
                        ProgressView().controlSize(.mini).scaleEffect(0.72).frame(width: 12, height: 12)
                    } else {
                        Image(systemName: "brain.head.profile").font(.system(size: 11.5, weight: .semibold)).foregroundStyle(palette.accentAi)
                    }
                    Text(isReasoningActive ? l("rag.stream.reasoning_live") : l("rag.stream.reasoning_title"))
                        .plumeFont(PlumeTypography.caption).fontWeight(.semibold).foregroundStyle(palette.accentAi)
                    if hasReasoning {
                        Text(lf("rag.stream.reasoning_chars_fmt", Int64(reasoningText.count)))
                            .plumeFont(PlumeTypography.timestamp).foregroundStyle(palette.inkTertiary)
                    }
                    Spacer()
                    if hasReasoning {
                        Button {
                            NSPasteboard.general.clearContents()
                            NSPasteboard.general.setString(reasoningText, forType: .string)
                            copiedReasoning = true
                            Task { @MainActor in
                                try? await Task.sleep(for: .milliseconds(1400))
                                copiedReasoning = false
                            }
                        } label: {
                            HStack(spacing: 3) {
                                Image(systemName: copiedReasoning ? "checkmark" : "doc.on.doc").font(.system(size: 9.5, weight: .semibold))
                                Text(copiedReasoning ? l("rag.stream.copied") : l("rag.stream.copy_trace")).plumeFont(PlumeTypography.timestamp)
                            }
                            .foregroundStyle(copiedReasoning ? palette.accentSuccess : palette.inkSecondary)
                        }
                        .buttonStyle(.plain)
                    }
                    Button {
                        PlumeMotion.perform(PlumeMotion.snappy, reduceMotion: reduceMotion) { isReasoningExpanded.toggle() }
                    } label: {
                        HStack(spacing: 3) {
                            Text(isReasoningExpanded ? l("rag.stream.collapse") : l("rag.stream.expand")).plumeFont(PlumeTypography.timestamp)
                            Image(systemName: isReasoningExpanded ? "chevron.up" : "chevron.down").font(.system(size: 9, weight: .semibold))
                        }
                        .foregroundStyle(palette.inkSecondary)
                    }
                    .buttonStyle(.plain)
                }

                if isReasoningExpanded && hasReasoning {
                    ScrollView {
                        Text(reasoningText)
                            .font(.system(size: 11.5, weight: .regular, design: .monospaced))
                            .foregroundStyle(palette.inkSecondary)
                            .textSelection(.enabled)
                            .frame(maxWidth: .infinity, alignment: .leading)
                    }
                    .frame(maxHeight: 120)
                }
            }
        }
    }

    private func errorCard(_ err: String) -> some View {
        PlumeGlassCard(
            cornerRadius: PlumeMetrics.radiusMd,
            padding: EdgeInsets(top: 10, leading: 12, bottom: 10, trailing: 12),
            elevation: .flat,
            accentBarColor: palette.accentDanger,
            tint: palette.accentDanger
        ) {
            HStack(spacing: 8) {
                Image(systemName: "exclamationmark.triangle.fill").font(.system(size: 12)).foregroundStyle(palette.accentDanger)
                Text(err).plumeFont(PlumeTypography.caption).foregroundStyle(palette.inkPrimary).fixedSize(horizontal: false, vertical: true)
                Spacer()
                PlumeSubtlePillButton(title: l("rag.stream.retry"), systemImage: "arrow.clockwise", action: onRetry)
            }
        }
    }

    private var streamOutputCard: some View {
        PlumeGlassCard(
            cornerRadius: PlumeMetrics.radiusMd,
            padding: EdgeInsets(top: 12, leading: 14, bottom: 12, trailing: 14),
            elevation: .card
        ) {
            if !hasStreamText && isStreaming {
                HStack(spacing: 8) {
                    ProgressView().controlSize(.small)
                    Text(l("rag.stream.streaming_placeholder")).plumeFont(PlumeTypography.callout).foregroundStyle(palette.inkSecondary)
                }
                .padding(.vertical, 6)
            } else {
                markdownOrPlainText(streamedText).frame(maxWidth: .infinity, alignment: .leading)
            }
        }
    }

    @ViewBuilder
    private func markdownOrPlainText(_ content: String) -> some View {
        if let attributed = try? AttributedString(
            markdown: content,
            options: AttributedString.MarkdownParsingOptions(interpretedSyntax: .inlineOnlyPreservingWhitespace)
        ) {
            Text(attributed).plumeFont(PlumeTypography.body).foregroundStyle(palette.inkPrimary)
                .textSelection(.enabled).fixedSize(horizontal: false, vertical: true)
        } else {
            Text(content).plumeFont(PlumeTypography.body).foregroundStyle(palette.inkPrimary)
                .textSelection(.enabled).fixedSize(horizontal: false, vertical: true)
        }
    }

    private var emptyStateCard: some View {
        PlumeGlassCard(
            cornerRadius: PlumeMetrics.radiusMd,
            padding: EdgeInsets(top: 24, leading: 18, bottom: 24, trailing: 18),
            elevation: .flat
        ) {
            VStack(spacing: 6) {
                Image(systemName: emptySystemImage).font(.system(size: 22, weight: .medium)).foregroundStyle(palette.accentAi.opacity(0.75))
                Text(emptyTitle).plumeFont(PlumeTypography.cardTitle).foregroundStyle(palette.inkPrimary)
                Text(emptySubtitle).plumeFont(PlumeTypography.caption).foregroundStyle(palette.inkSecondary)
                    .multilineTextAlignment(.center).frame(maxWidth: 480)
            }
            .frame(maxWidth: .infinity)
        }
    }
}

/// Top context summary strip + 3-segment tab bar for the RAG Grounding Studio sheet.
package struct ComposeRagGroundingContextTabsView: View {
    package let localeCode: String
    package let draft: ComposeRagDraftSnapshot
    package let evidenceCount: Int
    package let pinnedCount: Int
    package let isDemoActive: Bool
    @Binding package var selectedTab: ComposeRagStudioTab
    package let onLoadDemoDraft: (() -> Void)?

    @Environment(\.plumePalette) private var palette
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    package init(
        localeCode: String,
        draft: ComposeRagDraftSnapshot,
        evidenceCount: Int,
        pinnedCount: Int,
        isDemoActive: Bool,
        selectedTab: Binding<ComposeRagStudioTab>,
        onLoadDemoDraft: (() -> Void)?
    ) {
        self.localeCode = localeCode
        self.draft = draft
        self.evidenceCount = evidenceCount
        self.pinnedCount = pinnedCount
        self.isDemoActive = isDemoActive
        self._selectedTab = selectedTab
        self.onLoadDemoDraft = onLoadDemoDraft
    }

    private func l(_ key: String) -> String { ComposeRagGroundingL10n.string(key, localeCode: localeCode) }
    private func lf(_ key: String, _ args: CVarArg...) -> String {
        ComposeRagGroundingL10n.formatArgs(key, localeCode: localeCode, arguments: args)
    }

    package var body: some View {
        let toText = draft.to.trimmingCharacters(in: .whitespacesAndNewlines)
        let subjectText = draft.subject.trimmingCharacters(in: .whitespacesAndNewlines)

        VStack(alignment: .leading, spacing: PlumeMetrics.space3) {
            HStack(spacing: PlumeMetrics.space2) {
                HStack(spacing: 5) {
                    Image(systemName: "person.crop.circle").font(.system(size: 11)).foregroundStyle(palette.inkTertiary)
                    Text(toText.isEmpty ? l("rag.context.to_none") : lf("rag.context.to_fmt", toText))
                        .plumeFont(PlumeTypography.caption).foregroundStyle(palette.inkPrimary).lineLimit(1)
                }
                Text("·").foregroundStyle(palette.inkTertiary)
                Text(subjectText.isEmpty ? l("rag.context.subject_none") : lf("rag.context.subject_fmt", subjectText))
                    .plumeFont(PlumeTypography.caption).foregroundStyle(palette.inkSecondary).lineLimit(1)
                Spacer(minLength: 6)

                if isDemoActive, let onLoadDemoDraft {
                    Button(action: onLoadDemoDraft) {
                        HStack(spacing: 4) {
                            Image(systemName: "wand.and.stars").font(.system(size: 10, weight: .semibold))
                            Text(l("rag.context.load_demo_draft")).plumeFont(PlumeTypography.timestamp).fontWeight(.semibold)
                        }
                        .foregroundStyle(palette.accentPrimary)
                        .padding(.horizontal, 8).padding(.vertical, 3.5)
                        .background(palette.accentPrimarySoft).clipShape(Capsule())
                    }
                    .buttonStyle(PlumePressButtonStyle())
                }

                HStack(spacing: 4) {
                    Image(systemName: "pin.fill").font(.system(size: 10, weight: .semibold))
                    Text(lf("rag.context.pinned_fmt", Int64(pinnedCount), Int64(ComposeRagGroundingEngine.maxPinnedEvidenceCount)))
                        .plumeFont(PlumeTypography.timestamp).fontWeight(.semibold).lineLimit(1)
                }
                .foregroundStyle(pinnedCount == 0 ? palette.accentWarning : palette.accentAi)
                .padding(.horizontal, 8).padding(.vertical, 3.5)
                .background(pinnedCount == 0 ? palette.accentWarningSoft : palette.accentAiSoft)
                .clipShape(Capsule())
            }
            .padding(.horizontal, 10).padding(.vertical, 7)
            .background(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm).fill(palette.surfaceCard))
            .overlay(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm).strokeBorder(palette.borderSubtle, lineWidth: 1))

            HStack(spacing: 6) {
                ForEach(ComposeRagStudioTab.allCases) { tab in
                    let active = selectedTab == tab
                    Button {
                        PlumeMotion.perform(PlumeMotion.snappy, reduceMotion: reduceMotion) { selectedTab = tab }
                    } label: {
                        HStack(spacing: 6) {
                            Image(systemName: tab.systemImage).font(.system(size: 11.5, weight: .semibold))
                            Text(tab.localizedTitle(localeCode: localeCode))
                                .plumeFont(PlumeTypography.caption).fontWeight(active ? .semibold : .medium).lineLimit(1)
                            if tab == .evidence && evidenceCount > 0 {
                                Text("\(evidenceCount)")
                                    .plumeFont(PlumeTypography.keycap)
                                    .padding(.horizontal, 5).padding(.vertical, 1)
                                    .background(active ? palette.inkOnAccent.opacity(0.22) : palette.surfaceHover)
                                    .clipShape(Capsule())
                            }
                        }
                        .foregroundStyle(active ? palette.inkOnAccent : palette.inkSecondary)
                        .frame(maxWidth: .infinity).padding(.vertical, 7).padding(.horizontal, 10)
                        .background(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm).fill(active ? palette.accentAi : palette.surfaceSubtle))
                        .overlay(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm).strokeBorder(active ? Color.clear : palette.borderSubtle, lineWidth: 1))
                    }
                    .buttonStyle(PlumePressButtonStyle())
                }
            }
        }
    }
}

/// Tab 3 controls card: target language, cultural tone, writing intent chips, custom note, and trigger.
package struct ComposeRagGroundingDraftControlsView: View {
    package let localeCode: String
    @Binding package var targetLanguage: TranslationTargetLanguage
    @Binding package var draftTone: ComposeRagDraftTone
    @Binding package var draftIntent: ComposeRagDraftIntent
    @Binding package var customNote: String
    @Binding package var includeBackTranslation: Bool
    package let hasPinnedEvidence: Bool
    package let hasExistingDraft: Bool
    package let isStreaming: Bool
    package let canRunAiStream: Bool
    package let onSelectEvidence: () -> Void
    package let onGenerate: () -> Void

    @Environment(\.plumePalette) private var palette

    package init(
        localeCode: String,
        targetLanguage: Binding<TranslationTargetLanguage>,
        draftTone: Binding<ComposeRagDraftTone>,
        draftIntent: Binding<ComposeRagDraftIntent>,
        customNote: Binding<String>,
        includeBackTranslation: Binding<Bool>,
        hasPinnedEvidence: Bool,
        hasExistingDraft: Bool,
        isStreaming: Bool,
        canRunAiStream: Bool,
        onSelectEvidence: @escaping () -> Void,
        onGenerate: @escaping () -> Void
    ) {
        self.localeCode = localeCode
        self._targetLanguage = targetLanguage
        self._draftTone = draftTone
        self._draftIntent = draftIntent
        self._customNote = customNote
        self._includeBackTranslation = includeBackTranslation
        self.hasPinnedEvidence = hasPinnedEvidence
        self.hasExistingDraft = hasExistingDraft
        self.isStreaming = isStreaming
        self.canRunAiStream = canRunAiStream
        self.onSelectEvidence = onSelectEvidence
        self.onGenerate = onGenerate
    }

    private func l(_ key: String) -> String { ComposeRagGroundingL10n.string(key, localeCode: localeCode) }

    package var body: some View {
        PlumeGlassCard(
            cornerRadius: PlumeMetrics.radiusMd,
            padding: EdgeInsets(top: 12, leading: 12, bottom: 12, trailing: 12),
            elevation: .flat
        ) {
            VStack(alignment: .leading, spacing: PlumeMetrics.space2 + 2) {
                HStack(spacing: PlumeMetrics.space3) {
                    VStack(alignment: .leading, spacing: 4) {
                        Text(l("rag.draft.target_lang")).plumeFont(PlumeTypography.sectionHeader).foregroundStyle(palette.inkSecondary)
                        Picker("", selection: $targetLanguage) {
                            ForEach(TranslationTargetLanguage.allCases) { lang in
                                Text(lang.nativeName).tag(lang)
                            }
                        }
                        .labelsHidden().pickerStyle(.menu).frame(width: 150, alignment: .leading)
                    }

                    VStack(alignment: .leading, spacing: 4) {
                        Text(l("rag.draft.tone")).plumeFont(PlumeTypography.sectionHeader).foregroundStyle(palette.inkSecondary)
                        HStack(spacing: 5) {
                            ForEach(ComposeRagDraftTone.allCases) { tone in
                                let selected = draftTone == tone
                                Button { draftTone = tone } label: {
                                    Text(tone.localizedTitle(localeCode: localeCode))
                                        .plumeFont(PlumeTypography.timestamp).fontWeight(selected ? .semibold : .medium)
                                        .foregroundStyle(selected ? palette.inkOnAccent : palette.inkSecondary)
                                        .padding(.horizontal, 8).padding(.vertical, 4)
                                        .background(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm).fill(selected ? palette.accentPrimary : palette.surfaceSubtle))
                                }
                                .buttonStyle(PlumePressButtonStyle())
                            }
                        }
                    }
                    Spacer()
                }

                VStack(alignment: .leading, spacing: 4) {
                    Text(l("rag.draft.intent")).plumeFont(PlumeTypography.sectionHeader).foregroundStyle(palette.inkSecondary)
                    PlumeFlowLayout(horizontalSpacing: 6, verticalSpacing: 6) {
                        ForEach(ComposeRagDraftIntent.allCases) { intent in
                            let selected = draftIntent == intent
                            Button { draftIntent = intent } label: {
                                HStack(spacing: 4) {
                                    Image(systemName: intent.systemImage).font(.system(size: 10, weight: .semibold))
                                    Text(intent.localizedTitle(localeCode: localeCode))
                                        .plumeFont(PlumeTypography.caption).fontWeight(selected ? .semibold : .medium)
                                }
                                .foregroundStyle(selected ? palette.accentAi : palette.inkSecondary)
                                .padding(.horizontal, 9).padding(.vertical, 4.5)
                                .background(PlumeMetrics.roundedShape(PlumeMetrics.radiusPill).fill(selected ? palette.accentAiSoft : palette.surfaceSubtle))
                                .overlay(PlumeMetrics.roundedShape(PlumeMetrics.radiusPill).strokeBorder(selected ? palette.accentAi.opacity(0.40) : palette.borderSubtle, lineWidth: 1))
                            }
                            .buttonStyle(PlumePressButtonStyle())
                        }
                    }
                }

                VStack(alignment: .leading, spacing: 4) {
                    Text(l("rag.draft.custom_note_label")).plumeFont(PlumeTypography.sectionHeader).foregroundStyle(palette.inkSecondary)
                    TextField(l("rag.draft.custom_note_placeholder"), text: $customNote)
                        .textFieldStyle(.plain).plumeFont(PlumeTypography.callout).foregroundStyle(palette.inkPrimary)
                        .padding(.horizontal, 9).padding(.vertical, 6)
                        .background(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm).fill(palette.surfaceCard))
                        .overlay(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm).strokeBorder(palette.borderSubtle, lineWidth: 1))
                }

                HStack(spacing: PlumeMetrics.space2) {
                    Toggle(l("rag.draft.back_translation_toggle"), isOn: $includeBackTranslation)
                        .toggleStyle(.checkbox).plumeFont(PlumeTypography.caption).foregroundStyle(palette.inkPrimary)
                    Spacer()
                    if !hasPinnedEvidence {
                        PlumeSubtlePillButton(
                            title: l("rag.audit.go_evidence"), systemImage: "pin",
                            prominentTint: palette.accentPrimary, action: onSelectEvidence
                        )
                    } else {
                        PlumeSubtlePillButton(
                            title: hasExistingDraft ? l("rag.draft.regenerate") : l("rag.draft.generate"),
                            systemImage: "sparkles", prominentTint: palette.accentAi,
                            horizontalPadding: 12, isLoading: isStreaming, isDisabled: !canRunAiStream,
                            action: onGenerate
                        )
                    }
                }
            }
        }
    }
}

/// Tab 3 ready-to-insert extracted target paragraph + native back-translation verification card.
package struct ComposeRagGroundingExtractedDraftCardView: View {
    package let localeCode: String
    package let extracted: ComposeRagExtractedDraft
    package let copiedFlag: Bool
    package let onInsertAtEnd: () -> Void
    package let onReplaceBody: () -> Void
    package let onCopy: () -> Void

    @Environment(\.plumePalette) private var palette

    package init(
        localeCode: String,
        extracted: ComposeRagExtractedDraft,
        copiedFlag: Bool,
        onInsertAtEnd: @escaping () -> Void,
        onReplaceBody: @escaping () -> Void,
        onCopy: @escaping () -> Void
    ) {
        self.localeCode = localeCode
        self.extracted = extracted
        self.copiedFlag = copiedFlag
        self.onInsertAtEnd = onInsertAtEnd
        self.onReplaceBody = onReplaceBody
        self.onCopy = onCopy
    }

    private func l(_ key: String) -> String { ComposeRagGroundingL10n.string(key, localeCode: localeCode) }
    private func lf(_ key: String, _ args: CVarArg...) -> String {
        ComposeRagGroundingL10n.formatArgs(key, localeCode: localeCode, arguments: args)
    }

    package var body: some View {
        PlumeGlassCard(
            cornerRadius: PlumeMetrics.radiusMd,
            padding: EdgeInsets(top: 12, leading: 13, bottom: 12, trailing: 13),
            elevation: .card,
            accentBarColor: palette.accentSuccess
        ) {
            VStack(alignment: .leading, spacing: PlumeMetrics.space2 + 2) {
                HStack(spacing: 6) {
                    Image(systemName: "checkmark.seal.fill").font(.system(size: 12)).foregroundStyle(palette.accentSuccess)
                    Text(l("rag.draft.target_section")).plumeFont(PlumeTypography.sectionHeader).foregroundStyle(palette.accentSuccess)
                    Spacer()
                    if !extracted.citedMessageIds.isEmpty {
                        Text(lf("rag.draft.cited_sources_fmt", extracted.citedMessageIds.joined(separator: ", ")))
                            .plumeFont(PlumeTypography.timestamp).foregroundStyle(palette.inkTertiary).lineLimit(1)
                    }
                }

                Text(extracted.targetParagraph)
                    .plumeFont(PlumeTypography.body).foregroundStyle(palette.inkPrimary)
                    .textSelection(.enabled).fixedSize(horizontal: false, vertical: true)

                if extracted.hasBackTranslation {
                    VStack(alignment: .leading, spacing: 3) {
                        Text(l("rag.draft.back_translation_section")).plumeFont(PlumeTypography.sectionHeader).foregroundStyle(palette.inkSecondary)
                        Text(extracted.backTranslation)
                            .plumeFont(PlumeTypography.callout).foregroundStyle(palette.inkSecondary)
                            .textSelection(.enabled).fixedSize(horizontal: false, vertical: true)
                    }
                    .padding(9).frame(maxWidth: .infinity, alignment: .leading)
                    .background(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm).fill(palette.surfaceSubtle))
                }

                HStack(spacing: PlumeMetrics.space2) {
                    PlumeSubtlePillButton(
                        title: l("rag.draft.insert_end"), systemImage: "text.append",
                        prominentTint: palette.accentPrimary, action: onInsertAtEnd
                    )
                    PlumeSubtlePillButton(
                        title: l("rag.draft.replace_body"), systemImage: "arrow.triangle.2.circlepath",
                        action: onReplaceBody
                    )
                    PlumeSubtlePillButton(
                        title: copiedFlag ? l("rag.stream.copied") : l("rag.draft.copy_draft"),
                        systemImage: copiedFlag ? "checkmark" : "doc.on.doc",
                        action: onCopy
                    )
                    Spacer()
                }
            }
        }
    }
}
