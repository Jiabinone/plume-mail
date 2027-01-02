import AppKit
import PlumeAppCore
import PlumeClient
import PlumeModels
import PlumeReaderKit
import SwiftUI

/// Interactive Plume Atelier Glossary Term Inspector & Live Streaming Paragraph Refiner.
/// Supports compliance inspection, occurrence navigation, live Responses API streaming
/// via `AiCompleteStreamHub`, 1-click translation cache writeback, and SQLite rule editing.
package struct ReaderGlossaryTermInspectorPopoverView: View {
    @Bindable package var store: AppStore
    package let detail: MessageDetail
    package let item: InlineGlossaryTermAudit
    package let activeTranslation: EmailTranslationResult?
    package let clickedExcerpt: String?
    package let onApplyRevisedParagraph: (Int, String) -> Void
    package let onJumpOccurrence: (Int) -> Void
    package let onGlossaryRuleChanged: () -> Void

    @Environment(\.dismiss) private var dismiss
    @Environment(\.openSettings) private var openSettings
    @Environment(\.plumePalette) private var palette
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    @State private var occurrenceIndex: Int = 0
    @State private var ownedStreamId: String? = nil
    @State private var isStartingLiveStream: Bool = false

    @State private var isDemoStreaming: Bool = false
    @State private var isDemoReasoningActive: Bool = false
    @State private var demoStreamTask: Task<Void, Never>? = nil
    @State private var demoStreamedText: String = ""
    @State private var demoReasoningText: String = ""
    @State private var demoTtftMs: Int? = nil
    @State private var demoCps: Double = 0

    @State private var settledText: String = ""
    @State private var settledReasoning: String = ""
    @State private var settledTtftMs: Int? = nil
    @State private var settledCps: Double = 0
    @State private var settledGlossaryCount: Int = 0
    @State private var settledWasCanceled: Bool = false
    @State private var settledIsDemo: Bool = false
    @State private var localError: String? = nil

    @State private var isReasoningExpanded: Bool = false
    @State private var copiedRevised: Bool = false
    @State private var copyResetTask: Task<Void, Never>? = nil
    @State private var appliedFeedback: String? = nil

    @State private var isEditorExpanded: Bool = false
    @State private var editTargetTerm: String = ""
    @State private var editPreserveOriginal: Bool = false
    @State private var editNote: String = ""
    @State private var editorValidationError: String? = nil
    @State private var isSavingRule: Bool = false

    private var hub: AiCompleteStreamHub { AiCompleteStreamHub.shared }
    private var localeCode: String { store.effectiveLocaleCode }
    private var isDemoMode: Bool { store.isDemoMode || store.launchDemoMode || CommandLine.arguments.contains("--demo") }
    private var targetLanguage: TranslationTargetLanguage { activeTranslation?.targetLanguage ?? store.activeTranslationTarget }

    private var isLiveStreamOwnedHere: Bool {
        if isStartingLiveStream && hub.isStreaming { return true }
        guard let ownedStreamId, let activeId = hub.activeStreamId else { return false }
        return ownedStreamId == activeId && hub.isStreaming
    }

    private var isStreamingNow: Bool { isDemoStreaming || isLiveStreamOwnedHere }
    private var currentStreamText: String { isLiveStreamOwnedHere ? hub.streamedText : (isDemoStreaming ? demoStreamedText : settledText) }
    private var currentReasoningText: String { isLiveStreamOwnedHere ? hub.reasoningText : (isDemoStreaming ? demoReasoningText : settledReasoning) }
    private var currentReasoningActive: Bool { isLiveStreamOwnedHere ? hub.isReasoningActive : (isDemoStreaming ? isDemoReasoningActive : false) }
    private var currentTtftMs: Int? { isLiveStreamOwnedHere ? hub.ttftMs : (isDemoStreaming ? demoTtftMs : settledTtftMs) }
    private var currentCharsPerSecond: Double { isLiveStreamOwnedHere ? hub.charsPerSecond : (isDemoStreaming ? demoCps : settledCps) }
    private var currentGlossaryInjectedCount: Int { isLiveStreamOwnedHere ? hub.glossaryInjectedCount : settledGlossaryCount }
    private var currentIsDemoStream: Bool { isLiveStreamOwnedHere ? hub.isDemoStream : (isDemoStreaming ? true : settledIsDemo) }
    private var parsedUsageNote: String? { InlineGlossaryHighlightEngine.extractUsageNote(from: currentStreamText) }

    private var parsedRevisedParagraph: String? {
        if let extracted = InlineGlossaryHighlightEngine.extractRevisedParagraph(from: currentStreamText) { return extracted }
        if !isStreamingNow && currentIsDemoStream && !currentStreamText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            return InlineGlossaryHighlightEngine.demoRevisedParagraph(for: item, targetLanguage: targetLanguage)
        }
        return nil
    }

    private var matchingStoreEntry: TranslationGlossaryEntry? {
        if let uuid = UUID(uuidString: item.glossaryId),
           let byId = TranslationGlossaryStore.shared.entries.first(where: { $0.id == uuid }) {
            return byId
        }
        return TranslationGlossaryStore.shared.entries.first {
            $0.source.trimmingCharacters(in: .whitespacesAndNewlines).caseInsensitiveCompare(item.sourceTerm) == .orderedSame
        }
    }

    package init(
        store: AppStore,
        detail: MessageDetail,
        item: InlineGlossaryTermAudit,
        activeTranslation: EmailTranslationResult?,
        clickedExcerpt: String? = nil,
        onApplyRevisedParagraph: @escaping (Int, String) -> Void,
        onJumpOccurrence: @escaping (Int) -> Void,
        onGlossaryRuleChanged: @escaping () -> Void
    ) {
        self.store = store
        self.detail = detail
        self.item = item
        self.activeTranslation = activeTranslation
        self.clickedExcerpt = clickedExcerpt
        self.onApplyRevisedParagraph = onApplyRevisedParagraph
        self.onJumpOccurrence = onJumpOccurrence
        self.onGlossaryRuleChanged = onGlossaryRuleChanged
    }

    private func s(_ key: String) -> String { InlineGlossaryHighlightL10n.string(key, localeCode: localeCode) }
    private func sf(_ key: String, _ args: CVarArg...) -> String {
        InlineGlossaryHighlightL10n.format(key, localeCode: localeCode, arguments: args)
    }

    package var body: some View {
        VStack(spacing: 0) {
            headerBar
            Divider().overlay(palette.borderSubtle)
            ScrollView {
                VStack(alignment: .leading, spacing: PlumeMetrics.space3) {
                    termRuleAndExcerptCard
                    streamingRefinerCard
                    inlineRuleEditorCard
                }
                .padding(PlumeMetrics.space4)
            }
            if let appliedFeedback {
                Divider().overlay(palette.borderSubtle)
                HStack(spacing: 7) {
                    Image(systemName: "checkmark.circle.fill").font(.system(size: 12)).foregroundStyle(palette.accentSuccess)
                    Text(appliedFeedback).plumeFont(PlumeTypography.caption).foregroundStyle(palette.inkPrimary)
                    Spacer()
                }
                .padding(.horizontal, PlumeMetrics.space4).padding(.vertical, 8).background(palette.surfaceCard)
            }
        }
        .frame(width: 580, height: 610)
        .background(palette.canvasDetail)
        .onAppear {
            TranslationGlossaryStore.shared.configureForDemoIfNeeded(isDemo: isDemoMode, localeCode: localeCode)
            syncEditorFromItem()
        }
        .onChange(of: item.glossaryId) { _, _ in
            cleanupStreams()
            occurrenceIndex = 0
            appliedFeedback = nil
            syncEditorFromItem()
        }
        .onChange(of: hub.isStreaming) { _, nowStreaming in
            if !nowStreaming, ownedStreamId != nil {
                snapshotFromHub()
                ownedStreamId = nil
                isStartingLiveStream = false
            }
        }
        .onChange(of: hub.activeStreamId) { oldId, newId in
            if let ownedStreamId, oldId == ownedStreamId, newId != ownedStreamId {
                if !hub.isStreaming { snapshotFromHub() }
                self.ownedStreamId = nil
                isStartingLiveStream = false
            }
        }
        .onDisappear {
            cancelOwnedStream()
            demoStreamTask?.cancel(); demoStreamTask = nil
            copyResetTask?.cancel(); copyResetTask = nil
        }
    }

    // MARK: - Header

    private var headerBar: some View {
        let fg = statusAccentColor(item.status)
        let bg = statusSoftBackground(item.status)
        return HStack(spacing: PlumeMetrics.space3) {
            ZStack {
                PlumeMetrics.roundedShape(PlumeMetrics.radiusSm + 1).fill(bg)
                PlumeMetrics.roundedShape(PlumeMetrics.radiusSm + 1).strokeBorder(fg.opacity(0.35), lineWidth: 1)
                Image(systemName: item.status.systemImage).font(.system(size: 13.5, weight: .semibold)).foregroundStyle(fg)
            }.frame(width: 32, height: 32)

            VStack(alignment: .leading, spacing: 2) {
                HStack(spacing: 6) {
                    Text(item.sourceTerm).plumeFont(PlumeTypography.cardTitle).foregroundStyle(palette.inkPrimary).lineLimit(1)
                    statusBadge(s("status.\(item.status.rawValue)"), fg: fg, bg: bg)
                    if item.isDemoSynthetic {
                        statusBadge(s("inspector.demo_badge"), fg: palette.accentAi, bg: palette.accentAiSoft)
                    }
                }
                Text(s("inspector.subtitle")).plumeFont(PlumeTypography.caption).foregroundStyle(palette.inkSecondary).lineLimit(1)
            }
            Spacer(minLength: 8)
            HStack(spacing: 3) {
                PlumeIconButton(systemImage: "chevron.up", size: 24, iconSize: 10, helpText: s("inspector.jump_prev"), accessibilityLabelText: s("inspector.jump_prev")) {
                    jumpOccurrence(delta: -1)
                }
                PlumeIconButton(systemImage: "chevron.down", size: 24, iconSize: 10, helpText: s("inspector.jump_next"), accessibilityLabelText: s("inspector.jump_next")) {
                    jumpOccurrence(delta: 1)
                }
            }
            PlumeIconButton(systemImage: "xmark", size: 26, iconSize: 11, helpText: s("inspector.close"), accessibilityLabelText: s("inspector.close")) {
                dismiss()
            }
        }
        .padding(.horizontal, PlumeMetrics.space4).padding(.vertical, PlumeMetrics.space3)
        .background(palette.surfaceCard)
    }

    // MARK: - Rule Summary & Context Excerpt

    private var termRuleAndExcerptCard: some View {
        let fg = statusAccentColor(item.status)
        let displayedTranslated = item.translatedParagraph.trimmingCharacters(in: .whitespacesAndNewlines)
        let srcTrimmed = item.sourceParagraph.trimmingCharacters(in: .whitespacesAndNewlines)
        let displayedSource = srcTrimmed.isEmpty ? (clickedExcerpt?.trimmingCharacters(in: .whitespacesAndNewlines) ?? "") : srcTrimmed

        return PlumeGlassCard(
            cornerRadius: PlumeMetrics.radiusMd,
            padding: EdgeInsets(top: 11, leading: 12, bottom: 11, trailing: 12),
            elevation: .card,
            accentBarColor: fg
        ) {
            VStack(alignment: .leading, spacing: 8) {
                HStack(spacing: 8) {
                    VStack(alignment: .leading, spacing: 2) {
                        Text(s("inspector.expected_label")).plumeFont(PlumeTypography.timestamp).foregroundStyle(palette.inkTertiary)
                        HStack(spacing: 6) {
                            Text(item.expectedDisplay).plumeFont(PlumeTypography.callout).fontWeight(.semibold).foregroundStyle(palette.inkPrimary)
                            statusBadge(
                                s(item.preserveOriginal ? "inspector.preserve_badge" : "inspector.locked_target_badge"),
                                fg: item.preserveOriginal ? palette.accentPrimary : palette.accentSuccess,
                                bg: item.preserveOriginal ? palette.accentPrimarySoft : palette.accentSuccessSoft
                            )
                        }
                    }
                    Spacer()
                    VStack(alignment: .trailing, spacing: 2) {
                        statusBadge(sf("inspector.occurrences", Int64(item.occurrenceCount)), fg: palette.inkSecondary, bg: palette.surfaceSubtle)
                        Text(sf("inspector.paragraph_badge", Int64(item.paragraphIndex + 1))).plumeFont(PlumeTypography.timestamp).foregroundStyle(palette.inkTertiary)
                    }
                }
                if !item.note.isEmpty {
                    HStack(alignment: .top, spacing: 5) {
                        Image(systemName: "tag.fill").font(.system(size: 9.5)).foregroundStyle(palette.inkTertiary).padding(.top, 2)
                        Text("\(s("inspector.note_label")): \(item.note)").plumeFont(PlumeTypography.caption).foregroundStyle(palette.inkSecondary).fixedSize(horizontal: false, vertical: true)
                    }
                }
                Text(s("status.\(item.status.rawValue).desc")).plumeFont(PlumeTypography.timestamp).foregroundStyle(fg)
                Divider().overlay(palette.borderSubtle)
                if !displayedSource.isEmpty {
                    VStack(alignment: .leading, spacing: 3) {
                        Text(s("inspector.source_excerpt")).plumeFont(PlumeTypography.timestamp).fontWeight(.semibold).foregroundStyle(palette.inkTertiary)
                        Text(displayedSource).plumeFont(PlumeTypography.caption).foregroundStyle(palette.inkSecondary).textSelection(.enabled).fixedSize(horizontal: false, vertical: true)
                    }
                }
                VStack(alignment: .leading, spacing: 3) {
                    Text(s("inspector.translated_excerpt")).plumeFont(PlumeTypography.timestamp).fontWeight(.semibold).foregroundStyle(palette.accentPrimary)
                    Text(displayedTranslated.isEmpty ? s("inspector.no_translation_excerpt") : displayedTranslated)
                        .plumeFont(PlumeTypography.caption)
                        .foregroundStyle(displayedTranslated.isEmpty ? palette.inkTertiary : palette.inkPrimary)
                        .textSelection(.enabled).fixedSize(horizontal: false, vertical: true)
                }
            }
        }
    }

    // MARK: - Live Streaming AI Context & Paragraph Refiner

    private var streamingRefinerCard: some View {
        let trimmedStream = currentStreamText.trimmingCharacters(in: .whitespacesAndNewlines)
        let trimmedReasoning = currentReasoningText.trimmingCharacters(in: .whitespacesAndNewlines)
        let shape = PlumeMetrics.roundedShape(PlumeMetrics.radiusSm)

        return PlumeGlassCard(
            cornerRadius: PlumeMetrics.radiusMd,
            padding: EdgeInsets(top: 11, leading: 12, bottom: 11, trailing: 12),
            elevation: .card,
            accentBarColor: palette.accentAi
        ) {
            VStack(alignment: .leading, spacing: 9) {
                HStack(spacing: 6) {
                    Image(systemName: "sparkles").font(.system(size: 11.5, weight: .semibold)).foregroundStyle(palette.accentAi)
                    Text(s("refiner.title")).plumeFont(PlumeTypography.sectionHeader).foregroundStyle(palette.inkPrimary)
                    if isStreamingNow || !trimmedStream.isEmpty {
                        statusBadge(
                            s(currentIsDemoStream ? "refiner.demo_stream_badge" : "refiner.live_stream_badge"),
                            fg: currentIsDemoStream ? palette.accentWarning : palette.accentAi,
                            bg: currentIsDemoStream ? palette.accentWarningSoft : palette.accentAiSoft
                        )
                    }
                    Spacer()
                    if isStreamingNow {
                        PlumeSubtlePillButton(title: s("refiner.stop_btn"), systemImage: "stop.fill", prominentTint: palette.accentDanger, horizontalPadding: 9) {
                            stopStreaming()
                        }
                    } else {
                        PlumeSubtlePillButton(title: trimmedStream.isEmpty ? s("refiner.start_btn") : s("refiner.retry_btn"), systemImage: "sparkles", prominentTint: palette.accentAi, horizontalPadding: 10) {
                            startStreamingRefiner()
                        }
                    }
                }

                if !store.settings.ai.enabled && !isDemoMode {
                    HStack(spacing: 8) {
                        Text(s("refiner.ai_disabled_hint")).plumeFont(PlumeTypography.caption).foregroundStyle(palette.inkSecondary)
                        Spacer()
                        PlumeSubtlePillButton(title: s("refiner.open_settings"), prominentTint: palette.accentPrimary, horizontalPadding: 8) {
                            store.selectedSettingsTab = .ai; dismiss(); openSettings()
                        }
                    }
                    .padding(8).background(shape.fill(palette.accentAiSoft.opacity(0.45)))
                }

                if let localError, !localError.isEmpty {
                    HStack(spacing: 6) {
                        Image(systemName: "exclamationmark.triangle.fill").font(.system(size: 11)).foregroundStyle(palette.accentDanger)
                        Text(localError).plumeFont(PlumeTypography.caption).foregroundStyle(palette.accentDanger).fixedSize(horizontal: false, vertical: true)
                    }
                }

                if currentReasoningActive || !trimmedReasoning.isEmpty || currentTtftMs != nil {
                    reasoningTelemetryDisclosure(trimmedReasoning: trimmedReasoning)
                }

                if isStreamingNow && trimmedStream.isEmpty {
                    HStack(spacing: 7) {
                        ProgressView().controlSize(.mini)
                        Text(s("refiner.streaming_hint")).plumeFont(PlumeTypography.caption).foregroundStyle(palette.inkTertiary)
                    }.padding(.vertical, 4)
                } else if trimmedStream.isEmpty {
                    Text(s("refiner.empty_hint")).plumeFont(PlumeTypography.caption).foregroundStyle(palette.inkTertiary).fixedSize(horizontal: false, vertical: true)
                } else {
                    streamOutputBlocks(rawStream: currentStreamText)
                }

                if !isStreamingNow && settledWasCanceled {
                    Text(s("refiner.canceled_hint")).plumeFont(PlumeTypography.timestamp).foregroundStyle(palette.accentWarning)
                }

                if !isStreamingNow, let revised = parsedRevisedParagraph, !revised.isEmpty {
                    HStack(spacing: 8) {
                        PlumeSubtlePillButton(title: s("refiner.apply_btn"), systemImage: "checkmark.circle.fill", prominentTint: palette.accentPrimary, horizontalPadding: 11) {
                            onApplyRevisedParagraph(item.paragraphIndex, revised)
                            appliedFeedback = sf("refiner.applied_toast", Int64(item.paragraphIndex + 1))
                        }
                        PlumeSubtlePillButton(title: s(copiedRevised ? "refiner.copied" : "refiner.copy_revised"), systemImage: copiedRevised ? "checkmark" : "doc.on.doc", horizontalPadding: 9) {
                            copyRevisedParagraph(revised)
                        }
                        Spacer()
                    }
                }
            }
        }
    }

    private func reasoningTelemetryDisclosure(trimmedReasoning: String) -> some View {
        let shape = PlumeMetrics.roundedShape(PlumeMetrics.radiusSm)
        return VStack(alignment: .leading, spacing: 4) {
            Button {
                PlumeMotion.perform(PlumeMotion.snappy, reduceMotion: reduceMotion) { isReasoningExpanded.toggle() }
            } label: {
                HStack(spacing: 5) {
                    Image(systemName: isReasoningExpanded ? "chevron.down" : "chevron.right").font(.system(size: 8.5, weight: .semibold)).foregroundStyle(palette.inkTertiary)
                    Image(systemName: "brain.head.profile").font(.system(size: 10, weight: .semibold)).foregroundStyle(palette.accentAi)
                    Text(s(currentReasoningActive ? "refiner.reasoning.live" : "refiner.reasoning.title"))
                        .plumeFont(PlumeTypography.timestamp).fontWeight(.semibold).foregroundStyle(palette.accentAi)
                    if !trimmedReasoning.isEmpty {
                        Text(sf("refiner.reasoning.chars", Int64(trimmedReasoning.count))).plumeFont(PlumeTypography.timestamp).foregroundStyle(palette.inkTertiary)
                    }
                    Spacer(minLength: 4)
                    if let ttft = currentTtftMs, ttft > 0 {
                        Text(sf("refiner.telemetry.ttft", Int64(ttft))).plumeFont(PlumeTypography.timestamp).monospacedDigit().foregroundStyle(palette.inkSecondary)
                    }
                    if currentCharsPerSecond >= 1 {
                        Text(sf("refiner.telemetry.cps", currentCharsPerSecond)).plumeFont(PlumeTypography.timestamp).monospacedDigit().foregroundStyle(palette.inkSecondary)
                    }
                    if currentGlossaryInjectedCount > 0 {
                        Text(sf("refiner.telemetry.glossary", Int64(currentGlossaryInjectedCount))).plumeFont(PlumeTypography.timestamp).foregroundStyle(palette.accentSuccess)
                    }
                }
            }
            .buttonStyle(.plain).focusEffectDisabled()

            if isReasoningExpanded && !trimmedReasoning.isEmpty {
                ScrollView(.vertical, showsIndicators: true) {
                    Text(trimmedReasoning)
                        .font(.system(size: 11, weight: .regular, design: .monospaced))
                        .foregroundStyle(palette.inkSecondary).textSelection(.enabled)
                        .frame(maxWidth: .infinity, alignment: .leading).fixedSize(horizontal: false, vertical: true)
                }
                .frame(maxHeight: 92).padding(6).background(shape.fill(palette.surfaceCard.opacity(0.8)))
            }
        }
        .padding(.horizontal, 8).padding(.vertical, 5)
        .background(shape.fill(palette.accentAiSoft.opacity(palette.isDark ? 0.30 : 0.42)))
        .overlay(shape.strokeBorder(palette.accentAi.opacity(0.22), lineWidth: 1))
    }

    @ViewBuilder
    private func streamOutputBlocks(rawStream: String) -> some View {
        let shape = PlumeMetrics.roundedShape(PlumeMetrics.radiusSm)
        if let usage = parsedUsageNote, let revised = parsedRevisedParagraph, !isStreamingNow {
            VStack(alignment: .leading, spacing: 7) {
                VStack(alignment: .leading, spacing: 3) {
                    Text(s("refiner.usage_label")).plumeFont(PlumeTypography.timestamp).fontWeight(.semibold).foregroundStyle(palette.inkSecondary)
                    Text(usage).plumeFont(PlumeTypography.caption).foregroundStyle(palette.inkPrimary).textSelection(.enabled).fixedSize(horizontal: false, vertical: true)
                }
                .padding(8).frame(maxWidth: .infinity, alignment: .leading).background(shape.fill(palette.surfaceSubtle))

                VStack(alignment: .leading, spacing: 3) {
                    Text(s("refiner.revised_label")).plumeFont(PlumeTypography.timestamp).fontWeight(.semibold).foregroundStyle(palette.accentSuccess)
                    Text(revised).plumeFont(PlumeTypography.callout).foregroundStyle(palette.inkPrimary).textSelection(.enabled).fixedSize(horizontal: false, vertical: true)
                }
                .padding(9).frame(maxWidth: .infinity, alignment: .leading)
                .background(shape.fill(palette.accentSuccessSoft.opacity(palette.isDark ? 0.38 : 0.52)))
                .overlay(shape.strokeBorder(palette.accentSuccess.opacity(0.32), lineWidth: 1))
            }
        } else {
            ScrollView(.vertical, showsIndicators: true) {
                Text(rawStream + (isStreamingNow && !currentReasoningActive ? " ▍" : ""))
                    .plumeFont(PlumeTypography.caption).foregroundStyle(palette.inkPrimary).textSelection(.enabled)
                    .frame(maxWidth: .infinity, alignment: .leading).fixedSize(horizontal: false, vertical: true)
            }
            .frame(maxHeight: 170).padding(8)
            .background(shape.fill(palette.surfaceSubtle))
            .overlay(shape.strokeBorder(palette.borderSubtle, lineWidth: 1))
        }
    }

    // MARK: - Collapsible Live Glossary Rule Editor

    private var inlineRuleEditorCard: some View {
        let shape = PlumeMetrics.roundedShape(PlumeMetrics.radiusSm)
        return PlumeGlassCard(cornerRadius: PlumeMetrics.radiusMd, padding: EdgeInsets(top: 10, leading: 12, bottom: 10, trailing: 12), elevation: .flat) {
            VStack(alignment: .leading, spacing: 8) {
                Button {
                    PlumeMotion.perform(PlumeMotion.snappy, reduceMotion: reduceMotion) { isEditorExpanded.toggle() }
                } label: {
                    HStack(spacing: 6) {
                        Image(systemName: isEditorExpanded ? "chevron.down" : "chevron.right").font(.system(size: 9, weight: .semibold)).foregroundStyle(palette.inkTertiary)
                        Image(systemName: "slider.horizontal.3").font(.system(size: 11, weight: .semibold)).foregroundStyle(palette.accentPrimary)
                        Text(s("editor.toggle_title")).plumeFont(PlumeTypography.caption).fontWeight(.semibold).foregroundStyle(palette.inkPrimary)
                        Spacer()
                    }.contentShape(Rectangle())
                }
                .buttonStyle(.plain).focusEffectDisabled()

                if isEditorExpanded {
                    VStack(alignment: .leading, spacing: 8) {
                        Toggle(s("editor.preserve_toggle"), isOn: $editPreserveOriginal)
                            .toggleStyle(.switch).controlSize(.small).plumeFont(PlumeTypography.caption).foregroundStyle(palette.inkSecondary)

                        if !editPreserveOriginal {
                            VStack(alignment: .leading, spacing: 3) {
                                Text(s("editor.target_label")).plumeFont(PlumeTypography.timestamp).foregroundStyle(palette.inkTertiary)
                                TextField(s("editor.target_placeholder"), text: $editTargetTerm)
                                    .textFieldStyle(.plain).plumeFont(PlumeTypography.caption).foregroundStyle(palette.inkPrimary)
                                    .padding(7).background(shape.fill(palette.canvasDetail)).overlay(shape.strokeBorder(palette.borderSubtle, lineWidth: 1))
                            }
                        }

                        VStack(alignment: .leading, spacing: 3) {
                            Text(s("editor.note_label")).plumeFont(PlumeTypography.timestamp).foregroundStyle(palette.inkTertiary)
                            TextField(s("editor.note_placeholder"), text: $editNote)
                                .textFieldStyle(.plain).plumeFont(PlumeTypography.caption).foregroundStyle(palette.inkPrimary)
                                .padding(7).background(shape.fill(palette.canvasDetail)).overlay(shape.strokeBorder(palette.borderSubtle, lineWidth: 1))
                        }

                        if let editorValidationError {
                            Text(editorValidationError).plumeFont(PlumeTypography.timestamp).foregroundStyle(palette.accentDanger)
                        }

                        HStack(spacing: 8) {
                            PlumeSubtlePillButton(title: s("editor.save_btn"), systemImage: "checkmark", prominentTint: palette.accentPrimary, horizontalPadding: 10, isLoading: isSavingRule) {
                                saveRuleEdits()
                            }
                            if matchingStoreEntry != nil {
                                PlumeSubtlePillButton(title: s("editor.disable_btn"), systemImage: "pause.circle", horizontalPadding: 9) {
                                    disableRule()
                                }
                            }
                            Spacer()
                        }
                    }.padding(.top, 2)
                }
            }
        }
    }

    // MARK: - Actions & Streaming Lifecycle

    private func startStreamingRefiner() {
        demoStreamTask?.cancel(); demoStreamTask = nil
        localError = nil; copiedRevised = false
        settledText = ""; settledReasoning = ""; settledTtftMs = nil; settledCps = 0
        settledGlossaryCount = 0; settledWasCanceled = false; settledIsDemo = false

        let built = InlineGlossaryHighlightEngine.buildRefinerPrompt(item: item, targetLanguage: targetLanguage, uiLocaleCode: localeCode)

        if store.settings.ai.enabled && store.isConnected {
            store.configureTranslationGlossaryForCurrentMode()
            let glossaryParams = TranslationGlossaryStore.shared.rpcGlossaryParams
            isStartingLiveStream = true
            isReasoningExpanded = true
            Task { @MainActor in
                let started = await hub.start(
                    client: store.client, prompt: built.prompt, system: built.system,
                    scenario: .translation, outputLanguage: targetLanguage.aiLanguageCode,
                    responseFormat: nil, glossary: glossaryParams, injectStoredGlossary: true
                )
                isStartingLiveStream = false
                if started {
                    if let activeId = hub.activeStreamId, hub.isStreaming {
                        ownedStreamId = activeId
                    } else {
                        snapshotFromHub(); ownedStreamId = nil
                    }
                } else {
                    ownedStreamId = nil
                    if isDemoMode { runDemoRefinerStream() }
                    else if let err = hub.errorMessage, !err.isEmpty { localError = err }
                }
            }
            return
        }

        if isDemoMode { runDemoRefinerStream() } else { localError = s("refiner.ai_disabled_hint") }
    }

    private func runDemoRefinerStream() {
        let output = InlineGlossaryHighlightEngine.demoStreamingRefinerOutput(item: item, targetLanguage: targetLanguage, uiLocaleCode: localeCode)
        store.configureTranslationGlossaryForCurrentMode()
        let glossaryCount = max(1, TranslationGlossaryStore.shared.enabledCount)

        isDemoStreaming = true; isDemoReasoningActive = true; isReasoningExpanded = true
        demoStreamedText = ""; demoReasoningText = ""; demoTtftMs = 88; demoCps = 0
        settledIsDemo = true; settledGlossaryCount = glossaryCount
        let startTime = Date()

        demoStreamTask = Task { @MainActor in
            for step in output.reasoningSteps {
                guard !Task.isCancelled else { return }
                demoReasoningText.append(step)
                if !reduceMotion { try? await Task.sleep(for: .milliseconds(85)) }
            }
            guard !Task.isCancelled else { return }
            isDemoReasoningActive = false
            for chunk in output.answerChunks {
                guard !Task.isCancelled else { return }
                demoStreamedText.append(chunk)
                demoCps = Double(demoStreamedText.count) / max(0.05, Date().timeIntervalSince(startTime))
                if !reduceMotion { try? await Task.sleep(for: .milliseconds(22)) }
            }
            guard !Task.isCancelled else { return }
            settledText = demoStreamedText; settledReasoning = demoReasoningText
            settledTtftMs = demoTtftMs; settledCps = demoCps
            settledGlossaryCount = glossaryCount; settledIsDemo = true
            isDemoStreaming = false; isDemoReasoningActive = false
        }
    }

    private func stopStreaming() {
        if isDemoStreaming {
            demoStreamTask?.cancel(); demoStreamTask = nil
            isDemoStreaming = false; isDemoReasoningActive = false
            settledText = demoStreamedText; settledReasoning = demoReasoningText
            settledTtftMs = demoTtftMs; settledCps = demoCps; settledWasCanceled = true
            return
        }
        cancelOwnedStream()
    }

    private func cancelOwnedStream() {
        if isLiveStreamOwnedHere {
            Task { @MainActor in await AiCompleteStreamHub.shared.cancel(using: store.client) }
        }
        ownedStreamId = nil; isStartingLiveStream = false
    }

    private func snapshotFromHub() {
        settledText = hub.streamedText; settledReasoning = hub.reasoningText
        settledTtftMs = hub.ttftMs; settledCps = hub.charsPerSecond
        settledGlossaryCount = hub.glossaryInjectedCount; settledWasCanceled = hub.wasCanceled
        settledIsDemo = hub.isDemoStream
        if let err = hub.errorMessage, !err.isEmpty { localError = err }
    }

    private func cleanupStreams() {
        cancelOwnedStream()
        demoStreamTask?.cancel(); demoStreamTask = nil
        isDemoStreaming = false; isDemoReasoningActive = false
        settledText = ""; settledReasoning = ""; settledTtftMs = nil; settledCps = 0
        settledWasCanceled = false; localError = nil
    }

    private func jumpOccurrence(delta: Int) {
        let total = max(1, item.occurrenceCount)
        occurrenceIndex = (occurrenceIndex + delta + total) % total
        onJumpOccurrence(occurrenceIndex)
    }

    private func syncEditorFromItem() {
        editTargetTerm = item.preserveOriginal ? "" : item.targetTerm
        editPreserveOriginal = item.preserveOriginal
        editNote = item.note
        editorValidationError = nil
    }

    private func saveRuleEdits() {
        let trimmedTarget = editTargetTerm.trimmingCharacters(in: .whitespacesAndNewlines)
        let trimmedNote = editNote.trimmingCharacters(in: .whitespacesAndNewlines)
        if !editPreserveOriginal && trimmedTarget.isEmpty {
            editorValidationError = s("editor.empty_target_hint"); return
        }
        editorValidationError = nil
        isSavingRule = true

        let glossaryStore = TranslationGlossaryStore.shared
        glossaryStore.configureForDemoIfNeeded(isDemo: isDemoMode, localeCode: localeCode)
        let savedEntry: TranslationGlossaryEntry
        if let existing = matchingStoreEntry {
            glossaryStore.updateEntry(
                id: existing.id, source: existing.source,
                target: editPreserveOriginal ? "" : trimmedTarget,
                preserveOriginal: editPreserveOriginal, note: trimmedNote
            )
            savedEntry = glossaryStore.entries.first(where: { $0.id == existing.id }) ?? TranslationGlossaryEntry(
                id: existing.id, source: existing.source,
                target: editPreserveOriginal ? "" : trimmedTarget,
                preserveOriginal: editPreserveOriginal, note: trimmedNote, isEnabled: true
            )
        } else {
            glossaryStore.addEntry(
                source: item.sourceTerm, target: editPreserveOriginal ? "" : trimmedTarget,
                preserveOriginal: editPreserveOriginal, note: trimmedNote
            )
            savedEntry = glossaryStore.entries.first(where: { $0.source.caseInsensitiveCompare(item.sourceTerm) == .orderedSame })
                ?? TranslationGlossaryEntry(
                    source: item.sourceTerm, target: editPreserveOriginal ? "" : trimmedTarget,
                    preserveOriginal: editPreserveOriginal, note: trimmedNote, isEnabled: true
                )
        }

        if isDemoMode {
            isSavingRule = false
        } else {
            let client = store.client
            let upsertItem = DaemonTranslationGlossaryUpsertItem(entry: savedEntry)
            Task { @MainActor in
                _ = try? await client.upsertTranslationGlossary(entries: [upsertItem])
                isSavingRule = false
            }
        }

        let toast = sf("editor.saved_toast", item.sourceTerm)
        appliedFeedback = toast
        store.showActionToast(toast)
        onGlossaryRuleChanged()
    }

    private func disableRule() {
        guard let existing = matchingStoreEntry else { return }
        let glossaryStore = TranslationGlossaryStore.shared
        glossaryStore.configureForDemoIfNeeded(isDemo: isDemoMode, localeCode: localeCode)
        if existing.isEnabled { glossaryStore.toggleEntry(id: existing.id) }
        let disabledEntry = TranslationGlossaryEntry(
            id: existing.id, source: existing.source, target: existing.target,
            preserveOriginal: existing.preserveOriginal, note: existing.note, isEnabled: false
        )
        if !isDemoMode {
            let client = store.client
            Task { _ = try? await client.upsertTranslationGlossary(entries: [DaemonTranslationGlossaryUpsertItem(entry: disabledEntry)]) }
        }
        store.showActionToast(sf("editor.disabled_toast", item.sourceTerm))
        onGlossaryRuleChanged()
        dismiss()
    }

    private func copyRevisedParagraph(_ text: String) {
        let pb = NSPasteboard.general
        pb.clearContents(); pb.setString(text, forType: .string)
        copyResetTask?.cancel()
        PlumeMotion.perform(PlumeMotion.snappy, reduceMotion: reduceMotion) { copiedRevised = true }
        copyResetTask = Task { @MainActor in
            try? await Task.sleep(for: .milliseconds(1500))
            guard !Task.isCancelled else { return }
            PlumeMotion.perform(PlumeMotion.snappy, reduceMotion: reduceMotion) { copiedRevised = false }
        }
    }

    private func statusBadge(_ text: String, fg: Color, bg: Color) -> some View {
        Text(text).plumeFont(PlumeTypography.timestamp).fontWeight(.semibold).monospacedDigit()
            .foregroundStyle(fg).padding(.horizontal, 6.5).padding(.vertical, 2)
            .background(Capsule().fill(bg)).fixedSize()
    }

    private func statusAccentColor(_ status: InlineGlossaryMatchStatus) -> Color {
        switch status {
        case .matchedTarget: palette.accentSuccess
        case .preservedOriginal: palette.accentPrimary
        case .drift: palette.accentWarning
        }
    }

    private func statusSoftBackground(_ status: InlineGlossaryMatchStatus) -> Color {
        switch status {
        case .matchedTarget: palette.accentSuccessSoft
        case .preservedOriginal: palette.accentPrimarySoft
        case .drift: palette.accentWarningSoft
        }
    }
}
