import PlumeAppCore
import PlumeClient
import PlumeModels
import PlumeReaderKit
import SwiftUI

package enum ParallelSplitDrawerMode: String, CaseIterable, Identifiable, Sendable {
    case alignment
    case rewrite

    package var id: String { rawValue }

    package var systemImage: String {
        switch self {
        case .alignment: "text.alignleft"
        case .rewrite: "sparkles"
        }
    }

    package func localizedTitle(localeCode: String) -> String {
        switch self {
        case .alignment: ParallelSplitReaderL10n.string("split.drawer.mode.align", localeCode: localeCode)
        case .rewrite: ParallelSplitReaderL10n.string("split.drawer.mode.rewrite", localeCode: localeCode)
        }
    }
}

package struct ParallelSplitActionRequest: Equatable, Sendable {
    package let paragraphIndex: Int
    package let mode: ParallelSplitDrawerMode
    package let nonce: Int

    package init(paragraphIndex: Int, mode: ParallelSplitDrawerMode, nonce: Int) {
        self.paragraphIndex = paragraphIndex
        self.mode = mode
        self.nonce = nonce
    }
}

/// Right-side Plume Atelier streaming inspector drawer for the Side-by-Side Split Studio.
/// Coordinates `ai.complete_text_stream` sentence-level alignment/omission audits and
/// single-paragraph register re-translation with direct Reader & SQLite cache write-back.
@MainActor
package struct ParallelSplitAlignmentDrawerView: View {
    @Bindable package var store: AppStore
    package let detail: MessageDetail
    package let selectedPair: ParallelSplitParagraphPair?
    package let allPairs: [ParallelSplitParagraphPair]
    package let sourceLanguageCode: String?
    package let targetLanguage: TranslationTargetLanguage
    package let isDemoMode: Bool
    @Binding package var mode: ParallelSplitDrawerMode
    package let actionRequest: ParallelSplitActionRequest?
    package let onApplyRevision: (Int, String) -> Void
    package let onRevertRevision: (Int) -> Void

    @Environment(\.dismiss) private var dismiss
    @Environment(\.openSettings) private var openSettings
    @Environment(\.plumePalette) private var palette
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    @State private var selectedPreset: ParallelSplitRegisterPreset = .executive
    @State private var customInstruction: String = ""
    @State private var isReasoningExpanded: Bool = false

    @State private var ownedStreamId: String? = nil
    @State private var isStartingLiveStream: Bool = false
    @State private var activeStreamKind: ParallelSplitDrawerMode = .alignment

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

    @State private var alignmentReportsByIndex: [Int: ParallelParagraphAlignmentReport] = [:]
    @State private var rewriteDraftsByIndex: [Int: String] = [:]

    private var hub: AiCompleteStreamHub { AiCompleteStreamHub.shared }
    private var localeCode: String { store.effectiveLocaleCode }
    private var isAiEnabled: Bool { store.settings.ai.enabled }

    private var isLiveStreamOwnedHere: Bool {
        if isStartingLiveStream && hub.isStreaming { return true }
        guard let ownedStreamId, let activeId = hub.activeStreamId else { return false }
        return ownedStreamId == activeId && hub.isStreaming
    }

    private var isStreamingNow: Bool { isDemoStreaming || isLiveStreamOwnedHere }
    private var currentStreamText: String {
        isLiveStreamOwnedHere ? hub.streamedText : (isDemoStreaming ? demoStreamedText : settledText)
    }
    private var currentReasoningText: String {
        isLiveStreamOwnedHere ? hub.reasoningText : (isDemoStreaming ? demoReasoningText : settledReasoning)
    }
    private var currentReasoningActive: Bool {
        isLiveStreamOwnedHere ? hub.isReasoningActive : (isDemoStreaming ? isDemoReasoningActive : false)
    }
    private var currentTtftMs: Int? {
        isLiveStreamOwnedHere ? hub.ttftMs : (isDemoStreaming ? demoTtftMs : settledTtftMs)
    }
    private var currentCps: Double {
        isLiveStreamOwnedHere ? hub.charsPerSecond : (isDemoStreaming ? demoCps : settledCps)
    }
    private var currentGlossaryCount: Int {
        isLiveStreamOwnedHere ? hub.glossaryInjectedCount : settledGlossaryCount
    }
    private var currentIsDemoStream: Bool {
        isLiveStreamOwnedHere ? hub.isDemoStream : (isDemoStreaming ? true : settledIsDemo)
    }

    package init(
        store: AppStore,
        detail: MessageDetail,
        selectedPair: ParallelSplitParagraphPair?,
        allPairs: [ParallelSplitParagraphPair],
        sourceLanguageCode: String?,
        targetLanguage: TranslationTargetLanguage,
        isDemoMode: Bool,
        mode: Binding<ParallelSplitDrawerMode>,
        actionRequest: ParallelSplitActionRequest?,
        onApplyRevision: @escaping (Int, String) -> Void,
        onRevertRevision: @escaping (Int) -> Void
    ) {
        self.store = store
        self.detail = detail
        self.selectedPair = selectedPair
        self.allPairs = allPairs
        self.sourceLanguageCode = sourceLanguageCode
        self.targetLanguage = targetLanguage
        self.isDemoMode = isDemoMode
        self._mode = mode
        self.actionRequest = actionRequest
        self.onApplyRevision = onApplyRevision
        self.onRevertRevision = onRevertRevision
    }

    private func l(_ key: String) -> String {
        ParallelSplitReaderL10n.string(key, localeCode: localeCode)
    }

    private func lf(_ key: String, _ args: CVarArg...) -> String {
        String(format: l(key), locale: Locale(identifier: localeCode), arguments: args)
    }

    package var body: some View {
        VStack(spacing: 0) {
            drawerHeader
            Divider().overlay(palette.borderSubtle)
            if let pair = selectedPair {
                ScrollView {
                    VStack(alignment: .leading, spacing: PlumeMetrics.space3) {
                        if !isAiEnabled && !isDemoMode { aiDisabledCard }
                        if let localError, !localError.isEmpty { errorBanner(localError) }
                        if currentReasoningActive || !currentReasoningText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty || currentTtftMs != nil {
                            reasoningTelemetryCard
                        }
                        switch mode {
                        case .alignment: alignmentContent(for: pair)
                        case .rewrite: rewriteContent(for: pair)
                        }
                    }
                    .padding(PlumeMetrics.space3 + 2)
                }
            } else {
                PlumeGlassCard(cornerRadius: PlumeMetrics.radiusMd, elevation: .flat) {
                    Text(l("split.drawer.select_hint"))
                        .plumeFont(PlumeTypography.caption).foregroundStyle(palette.inkSecondary)
                        .frame(maxWidth: .infinity, alignment: .leading)
                }
                .padding(PlumeMetrics.space4)
                Spacer()
            }
        }
        .background(palette.surfaceCard.opacity(0.50))
        .onChange(of: selectedPair?.index) { _, _ in
            stopAllStreams()
            localError = nil
        }
        .onChange(of: actionRequest) { _, req in
            guard let req, let pair = selectedPair, pair.index == req.paragraphIndex else { return }
            mode = req.mode
            startStream(for: pair, kind: req.mode)
        }
        .onChange(of: hub.isStreaming) { _, nowStreaming in
            if !nowStreaming, ownedStreamId != nil { finalizeHubStream() }
        }
        .onChange(of: hub.activeStreamId) { oldId, newId in
            if let ownedStreamId, oldId == ownedStreamId, newId != ownedStreamId {
                if !hub.isStreaming { finalizeHubStream() }
                self.ownedStreamId = nil
                isStartingLiveStream = false
            }
        }
        .onDisappear { stopAllStreams() }
    }

    // MARK: - Header & Mode Picker

    private var drawerHeader: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 6) {
                Image(systemName: mode.systemImage).font(.system(size: 12, weight: .semibold))
                    .foregroundStyle(mode == .alignment ? palette.accentAi : palette.accentPrimary)
                Text(selectedPair.map { lf("split.drawer.paragraph_heading", Int64($0.displayIndex)) } ?? l("split.drawer.toggle"))
                    .plumeFont(PlumeTypography.cardTitle).foregroundStyle(palette.inkPrimary)
                Spacer()
                if isStreamingNow || !currentStreamText.isEmpty {
                    pillBadge(
                        l(currentIsDemoStream ? "split.telemetry.demo_stream" : "split.telemetry.live_stream"),
                        fg: currentIsDemoStream ? palette.accentWarning : palette.accentAi,
                        bg: currentIsDemoStream ? palette.accentWarningSoft : palette.accentAiSoft
                    )
                }
            }
            HStack(spacing: 4) {
                ForEach(ParallelSplitDrawerMode.allCases) { item in
                    let isChosen = mode == item
                    Button {
                        PlumeMotion.perform(PlumeMotion.hover, reduceMotion: reduceMotion) { mode = item }
                    } label: {
                        HStack(spacing: 5) {
                            Image(systemName: item.systemImage).font(.system(size: 10.5, weight: .semibold))
                            Text(item.localizedTitle(localeCode: localeCode))
                                .plumeFont(PlumeTypography.caption).fontWeight(isChosen ? .semibold : .medium)
                        }
                        .frame(maxWidth: .infinity).padding(.vertical, 5)
                        .foregroundStyle(isChosen ? palette.inkOnAccent : palette.inkSecondary)
                        .background(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm)
                            .fill(isChosen ? (item == .alignment ? palette.accentAi : palette.accentPrimary) : palette.surfaceSubtle))
                    }
                    .buttonStyle(PlumePressButtonStyle())
                }
            }
        }
        .padding(.horizontal, PlumeMetrics.space3 + 2).padding(.vertical, PlumeMetrics.space3)
        .background(palette.surfaceCard)
    }

    // MARK: - Sentence Alignment Mode

    @ViewBuilder
    private func alignmentContent(for pair: ParallelSplitParagraphPair) -> some View {
        let report = alignmentReportsByIndex[pair.index]
        let isRunningThisMode = isStreamingNow && activeStreamKind == .alignment

        HStack(spacing: 8) {
            if isRunningThisMode {
                PlumeSubtlePillButton(title: l("split.align.stop_btn"), systemImage: "stop.fill", prominentTint: palette.accentDanger, horizontalPadding: 10) {
                    stopAllStreams()
                }
            } else {
                PlumeSubtlePillButton(
                    title: report == nil ? l("split.align.start_btn") : l("split.align.rerun_btn"),
                    systemImage: "sparkles", prominentTint: palette.accentAi, horizontalPadding: 11, isDisabled: isStreamingNow
                ) { startStream(for: pair, kind: .alignment) }
            }
            Spacer()
            if let report { riskBadge(report.overallRisk) }
        }

        if isRunningThisMode {
            let trimmed = currentStreamText.trimmingCharacters(in: .whitespacesAndNewlines)
            PlumeGlassCard(cornerRadius: PlumeMetrics.radiusMd, elevation: .flat, accentBarColor: palette.accentAi) {
                VStack(alignment: .leading, spacing: 6) {
                    HStack(spacing: 6) {
                        ProgressView().controlSize(.mini)
                        Text(l("split.align.streaming_hint")).plumeFont(PlumeTypography.caption).foregroundStyle(palette.inkSecondary)
                    }
                    if !trimmed.isEmpty {
                        Text(trimmed + " ▍").font(.system(size: 11, design: .monospaced))
                            .foregroundStyle(palette.inkTertiary).lineLimit(8).frame(maxWidth: .infinity, alignment: .leading)
                    }
                }
            }
        } else if let report {
            PlumeGlassCard(cornerRadius: PlumeMetrics.radiusMd, elevation: .flat, accentBarColor: riskColor(report.overallRisk)) {
                VStack(alignment: .leading, spacing: 4) {
                    Text(l("split.align.summary_label")).plumeFont(PlumeTypography.timestamp).fontWeight(.semibold).foregroundStyle(palette.inkTertiary)
                    Text(report.summaryNote).plumeFont(PlumeTypography.caption).foregroundStyle(palette.inkPrimary).fixedSize(horizontal: false, vertical: true)
                }
            }
            ForEach(report.items) { sentenceAlignmentCard($0) }
        } else {
            if settledWasCanceled && activeStreamKind == .alignment {
                Text(l("split.align.canceled_hint")).plumeFont(PlumeTypography.timestamp).foregroundStyle(palette.accentWarning)
            }
            PlumeGlassCard(cornerRadius: PlumeMetrics.radiusMd, elevation: .flat) {
                Text(l("split.align.empty_hint")).plumeFont(PlumeTypography.caption).foregroundStyle(palette.inkSecondary).fixedSize(horizontal: false, vertical: true)
            }
        }
    }

    private func sentenceAlignmentCard(_ item: ParallelSentenceAlignmentItem) -> some View {
        let fg = riskColor(item.omissionRisk)
        return PlumeGlassCard(
            cornerRadius: PlumeMetrics.radiusMd,
            padding: EdgeInsets(top: 9, leading: 10, bottom: 9, trailing: 10),
            elevation: .card,
            accentBarColor: fg
        ) {
            VStack(alignment: .leading, spacing: 6) {
                HStack(spacing: 6) {
                    pillBadge(lf("split.align.sentence_badge", Int64(item.sentenceIndex)), fg: palette.inkSecondary, bg: palette.surfaceSubtle)
                    Spacer()
                    riskBadge(item.omissionRisk)
                }
                VStack(alignment: .leading, spacing: 2) {
                    Text(l("split.align.source_label")).plumeFont(PlumeTypography.timestamp).foregroundStyle(palette.inkTertiary)
                    Text(item.sourceSentence).plumeFont(PlumeTypography.caption).foregroundStyle(palette.inkSecondary)
                        .textSelection(.enabled).fixedSize(horizontal: false, vertical: true)
                }
                VStack(alignment: .leading, spacing: 2) {
                    Text(l("split.align.target_label")).plumeFont(PlumeTypography.timestamp).foregroundStyle(palette.accentPrimary)
                    Text(item.translatedSentence).plumeFont(PlumeTypography.caption).foregroundStyle(palette.inkPrimary)
                        .textSelection(.enabled).fixedSize(horizontal: false, vertical: true)
                }
                if !item.nuanceNote.isEmpty {
                    VStack(alignment: .leading, spacing: 2) {
                        Text(l("split.align.nuance_label")).plumeFont(PlumeTypography.timestamp).foregroundStyle(fg)
                        Text(item.nuanceNote).plumeFont(PlumeTypography.timestamp).foregroundStyle(palette.inkSecondary).fixedSize(horizontal: false, vertical: true)
                    }
                    .padding(6).frame(maxWidth: .infinity, alignment: .leading)
                    .background(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm).fill(fg.opacity(palette.isDark ? 0.14 : 0.08)))
                }
            }
        }
    }

    // MARK: - Single-Paragraph Register Rewrite Mode

    @ViewBuilder
    private func rewriteContent(for pair: ParallelSplitParagraphPair) -> some View {
        let isRunningThisMode = isStreamingNow && activeStreamKind == .rewrite
        let livePreview = isRunningThisMode
            ? ParallelSplitReaderEngine.cleanStreamedRetranslation(currentStreamText)
            : (rewriteDraftsByIndex[pair.index] ?? "")
        let draftBinding = Binding<String>(
            get: { isRunningThisMode ? livePreview : (rewriteDraftsByIndex[pair.index] ?? "") },
            set: { rewriteDraftsByIndex[pair.index] = $0 }
        )

        PlumeGlassCard(cornerRadius: PlumeMetrics.radiusMd, elevation: .card) {
            VStack(alignment: .leading, spacing: 9) {
                Text(l("split.rewrite.presets_label")).plumeFont(PlumeTypography.sectionHeader).foregroundStyle(palette.inkSecondary)
                PlumeFlowLayout(horizontalSpacing: 6, verticalSpacing: 6) {
                    ForEach(ParallelSplitRegisterPreset.allCases) { preset in
                        let isChosen = selectedPreset == preset
                        Button { selectedPreset = preset } label: {
                            HStack(spacing: 4) {
                                Image(systemName: preset.systemImage).font(.system(size: 10, weight: .semibold))
                                Text(preset.localizedTitle(localeCode: localeCode))
                                    .plumeFont(PlumeTypography.caption).fontWeight(isChosen ? .semibold : .medium)
                            }
                            .foregroundStyle(isChosen ? palette.inkOnAccent : palette.inkPrimary)
                            .padding(.horizontal, 8).padding(.vertical, 4.5)
                            .background(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm).fill(isChosen ? palette.accentPrimary : palette.surfaceSubtle))
                        }
                        .buttonStyle(PlumePressButtonStyle())
                    }
                }
                Text(selectedPreset.localizedDescription(localeCode: localeCode))
                    .plumeFont(PlumeTypography.timestamp).foregroundStyle(palette.inkTertiary)

                VStack(alignment: .leading, spacing: 4) {
                    Text(l("split.rewrite.instruction_label")).plumeFont(PlumeTypography.timestamp).foregroundStyle(palette.inkSecondary)
                    TextField(l("split.rewrite.instruction_placeholder"), text: $customInstruction, axis: .vertical)
                        .lineLimit(2...3).textFieldStyle(.plain).plumeFont(PlumeTypography.caption).foregroundStyle(palette.inkPrimary)
                        .padding(7).background(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm).fill(palette.canvasDetail))
                        .overlay(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm).strokeBorder(palette.borderSubtle, lineWidth: 1))
                }

                HStack(spacing: 8) {
                    if isRunningThisMode {
                        PlumeSubtlePillButton(title: l("split.rewrite.stop_btn"), systemImage: "stop.fill", prominentTint: palette.accentDanger, horizontalPadding: 10) {
                            stopAllStreams()
                        }
                    } else {
                        PlumeSubtlePillButton(
                            title: livePreview.isEmpty ? l("split.rewrite.start_btn") : l("split.rewrite.rerun_btn"),
                            systemImage: "sparkles", prominentTint: palette.accentPrimary, horizontalPadding: 11, isDisabled: isStreamingNow
                        ) { startStream(for: pair, kind: .rewrite) }
                    }
                    if pair.canRevert {
                        PlumeSubtlePillButton(title: l("split.rewrite.revert_btn"), systemImage: "arrow.uturn.backward", horizontalPadding: 9) {
                            onRevertRevision(pair.index)
                        }
                    }
                }
            }
        }

        if livePreview.isEmpty && !isRunningThisMode {
            PlumeGlassCard(cornerRadius: PlumeMetrics.radiusMd, elevation: .flat) {
                Text(lf("split.rewrite.empty_hint", Int64(pair.displayIndex)))
                    .plumeFont(PlumeTypography.caption).foregroundStyle(palette.inkSecondary).fixedSize(horizontal: false, vertical: true)
            }
        } else {
            PlumeGlassCard(cornerRadius: PlumeMetrics.radiusMd, elevation: .card, accentBarColor: palette.accentSuccess) {
                VStack(alignment: .leading, spacing: 8) {
                    HStack {
                        Text(l("split.rewrite.preview_label")).plumeFont(PlumeTypography.timestamp).fontWeight(.semibold).foregroundStyle(palette.accentSuccess)
                        Spacer()
                        if isRunningThisMode { ProgressView().controlSize(.mini) }
                    }
                    if isRunningThisMode {
                        Text(livePreview + " ▍").plumeFont(PlumeTypography.callout).foregroundStyle(palette.inkPrimary)
                            .textSelection(.enabled).frame(maxWidth: .infinity, alignment: .leading)
                    } else {
                        TextField("", text: draftBinding, axis: .vertical)
                            .lineLimit(3...10).textFieldStyle(.plain).plumeFont(PlumeTypography.callout).foregroundStyle(palette.inkPrimary)
                            .padding(8).background(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm).fill(palette.canvasDetail))
                            .overlay(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm).strokeBorder(palette.borderSubtle, lineWidth: 1))
                        PlumeSubtlePillButton(
                            title: l("split.rewrite.apply_btn"), systemImage: "checkmark.circle.fill",
                            prominentTint: palette.accentSuccess, horizontalPadding: 11,
                            isDisabled: livePreview.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
                        ) { onApplyRevision(pair.index, livePreview) }
                    }
                }
            }
        }
    }

    // MARK: - Telemetry & Helper Cards

    private var reasoningTelemetryCard: some View {
        let trimmed = currentReasoningText.trimmingCharacters(in: .whitespacesAndNewlines)
        let shape = PlumeMetrics.roundedShape(PlumeMetrics.radiusSm)
        return VStack(alignment: .leading, spacing: 4) {
            Button {
                PlumeMotion.perform(PlumeMotion.snappy, reduceMotion: reduceMotion) { isReasoningExpanded.toggle() }
            } label: {
                HStack(spacing: 5) {
                    Image(systemName: isReasoningExpanded ? "chevron.down" : "chevron.right").font(.system(size: 8.5, weight: .semibold)).foregroundStyle(palette.inkTertiary)
                    Image(systemName: "brain.head.profile").font(.system(size: 10, weight: .semibold)).foregroundStyle(palette.accentAi)
                    Text(l(currentReasoningActive ? "split.telemetry.reasoning_live" : "split.telemetry.reasoning_title"))
                        .plumeFont(PlumeTypography.timestamp).fontWeight(.semibold).foregroundStyle(palette.accentAi)
                    Spacer(minLength: 4)
                    if let ttft = currentTtftMs, ttft > 0 {
                        Text(lf("split.telemetry.ttft", Int64(ttft))).plumeFont(PlumeTypography.timestamp).monospacedDigit().foregroundStyle(palette.inkSecondary)
                    }
                    if currentCps >= 1 {
                        Text(lf("split.telemetry.cps", currentCps)).plumeFont(PlumeTypography.timestamp).monospacedDigit().foregroundStyle(palette.inkSecondary)
                    }
                    if currentGlossaryCount > 0 {
                        Text(lf("split.telemetry.glossary", Int64(currentGlossaryCount))).plumeFont(PlumeTypography.timestamp).foregroundStyle(palette.accentSuccess)
                    }
                }
            }
            .buttonStyle(.plain).focusEffectDisabled()

            if isReasoningExpanded && !trimmed.isEmpty {
                ScrollView(.vertical, showsIndicators: true) {
                    Text(trimmed).font(.system(size: 10.5, design: .monospaced)).foregroundStyle(palette.inkSecondary)
                        .textSelection(.enabled).frame(maxWidth: .infinity, alignment: .leading)
                }
                .frame(maxHeight: 88).padding(6).background(shape.fill(palette.surfaceCard.opacity(0.85)))
            }
        }
        .padding(.horizontal, 8).padding(.vertical, 6)
        .background(shape.fill(palette.accentAiSoft.opacity(palette.isDark ? 0.28 : 0.40)))
        .overlay(shape.strokeBorder(palette.accentAi.opacity(0.24), lineWidth: 1))
    }

    private var aiDisabledCard: some View {
        PlumeGlassCard(cornerRadius: PlumeMetrics.radiusMd, elevation: .flat, tint: palette.accentAi) {
            HStack(spacing: 8) {
                Text(l("split.ai_disabled.hint")).plumeFont(PlumeTypography.caption).foregroundStyle(palette.inkSecondary)
                Spacer()
                PlumeSubtlePillButton(title: l("split.ai_disabled.open_settings"), prominentTint: palette.accentPrimary, horizontalPadding: 8) {
                    store.selectedSettingsTab = .ai; dismiss(); openSettings()
                }
            }
        }
    }

    private func errorBanner(_ text: String) -> some View {
        PlumeGlassCard(cornerRadius: PlumeMetrics.radiusMd, elevation: .flat, accentBarColor: palette.accentDanger) {
            HStack(spacing: 6) {
                Image(systemName: "exclamationmark.triangle.fill").font(.system(size: 11)).foregroundStyle(palette.accentDanger)
                Text(text).plumeFont(PlumeTypography.caption).foregroundStyle(palette.inkPrimary).fixedSize(horizontal: false, vertical: true)
            }
        }
    }

    private func riskBadge(_ risk: ParallelAlignmentOmissionRisk) -> some View {
        let fg = riskColor(risk)
        return HStack(spacing: 3.5) {
            Image(systemName: risk.systemImage).font(.system(size: 9.5, weight: .semibold))
            Text(risk.localizedTitle(localeCode: localeCode)).plumeFont(PlumeTypography.timestamp).fontWeight(.semibold)
        }
        .foregroundStyle(fg).padding(.horizontal, 7).padding(.vertical, 2.5)
        .background(Capsule().fill(fg.opacity(palette.isDark ? 0.20 : 0.12)))
    }

    private func riskColor(_ risk: ParallelAlignmentOmissionRisk) -> Color {
        switch risk {
        case .none: palette.accentSuccess
        case .minor: palette.accentPrimary
        case .attention: palette.accentWarning
        }
    }

    private func pillBadge(_ text: String, fg: Color, bg: Color) -> some View {
        Text(text).plumeFont(PlumeTypography.timestamp).fontWeight(.semibold).monospacedDigit()
            .foregroundStyle(fg).padding(.horizontal, 7).padding(.vertical, 2).background(Capsule().fill(bg))
    }

    // MARK: - Streaming Lifecycle

    private func startStream(for pair: ParallelSplitParagraphPair, kind: ParallelSplitDrawerMode) {
        stopAllStreams()
        localError = nil; activeStreamKind = kind
        settledText = ""; settledReasoning = ""; settledTtftMs = nil; settledCps = 0
        settledGlossaryCount = 0; settledWasCanceled = false; settledIsDemo = false

        store.configureTranslationGlossaryForCurrentMode()
        let glossaryParams = TranslationGlossaryStore.shared.rpcGlossaryParams

        if isAiEnabled && store.isConnected {
            let built: (system: String, prompt: String) = switch kind {
            case .alignment:
                ParallelSplitReaderEngine.buildAlignmentPrompts(
                    pair: pair, allPairs: allPairs, detail: detail,
                    sourceLanguageCode: sourceLanguageCode, targetLanguage: targetLanguage,
                    glossary: glossaryParams, uiLocaleCode: localeCode
                )
            case .rewrite:
                ParallelSplitReaderEngine.buildRegisterRetranslatePrompts(
                    pair: pair, allPairs: allPairs, detail: detail, preset: selectedPreset,
                    customInstruction: customInstruction, targetLanguage: targetLanguage,
                    glossary: glossaryParams, uiLocaleCode: localeCode
                )
            }
            let scenario: AiStreamingScenarioOption = (kind == .alignment) ? .analysis : .translation
            let responseFormat: String? = (kind == .alignment) ? "json" : nil

            isStartingLiveStream = true; isReasoningExpanded = true
            Task { @MainActor in
                let started = await hub.start(
                    client: store.client, prompt: built.prompt, system: built.system,
                    scenario: scenario, outputLanguage: targetLanguage.aiLanguageCode,
                    responseFormat: responseFormat, glossary: glossaryParams, injectStoredGlossary: true
                )
                isStartingLiveStream = false
                if started {
                    if let activeId = hub.activeStreamId, hub.isStreaming { ownedStreamId = activeId }
                    else { finalizeHubStream() }
                } else {
                    ownedStreamId = nil
                    if isDemoMode { runDemoStream(for: pair, kind: kind) }
                    else if let err = hub.errorMessage, !err.isEmpty { localError = err }
                }
            }
            return
        }

        if isDemoMode { runDemoStream(for: pair, kind: kind) }
        else { localError = l("split.ai_disabled.hint") }
    }

    private func runDemoStream(for pair: ParallelSplitParagraphPair, kind: ParallelSplitDrawerMode) {
        let glossaryCount = max(1, TranslationGlossaryStore.shared.enabledCount)
        isDemoStreaming = true; isDemoReasoningActive = true; isReasoningExpanded = true
        demoStreamedText = ""; demoReasoningText = ""; demoTtftMs = 76; demoCps = 0
        settledIsDemo = true; settledGlossaryCount = glossaryCount

        let (reasoningSteps, chunks): ([String], [String]) = switch kind {
        case .alignment:
            ParallelSplitReaderEngine.demoStreamingAlignmentPayload(for: pair, targetLanguage: targetLanguage, uiLocaleCode: localeCode)
        case .rewrite:
            ParallelSplitReaderEngine.demoStreamingRetranslation(
                for: pair, preset: selectedPreset, customInstruction: customInstruction,
                targetLanguage: targetLanguage, uiLocaleCode: localeCode
            )
        }

        let start = Date()
        demoStreamTask = Task { @MainActor in
            for step in reasoningSteps {
                guard !Task.isCancelled else { return }
                demoReasoningText.append(step)
                if !reduceMotion { try? await Task.sleep(for: .milliseconds(75)) }
            }
            guard !Task.isCancelled else { return }
            isDemoReasoningActive = false
            for chunk in chunks {
                guard !Task.isCancelled else { return }
                demoStreamedText.append(chunk)
                demoCps = Double(demoStreamedText.count) / max(0.05, Date().timeIntervalSince(start))
                if !reduceMotion { try? await Task.sleep(for: .milliseconds(20)) }
            }
            guard !Task.isCancelled else { return }
            settledText = demoStreamedText; settledReasoning = demoReasoningText
            settledTtftMs = demoTtftMs; settledCps = demoCps
            settledGlossaryCount = glossaryCount; settledIsDemo = true
            isDemoStreaming = false; isDemoReasoningActive = false
            commitSettledResult(for: pair, kind: kind, rawText: settledText, isDemo: true)
        }
    }

    private func finalizeHubStream() {
        settledText = hub.streamedText; settledReasoning = hub.reasoningText
        settledTtftMs = hub.ttftMs; settledCps = hub.charsPerSecond
        settledGlossaryCount = hub.glossaryInjectedCount; settledWasCanceled = hub.wasCanceled
        settledIsDemo = hub.isDemoStream
        if let err = hub.errorMessage, !err.isEmpty { localError = err }
        ownedStreamId = nil; isStartingLiveStream = false
        if let pair = selectedPair, !settledText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            commitSettledResult(for: pair, kind: activeStreamKind, rawText: settledText, isDemo: settledIsDemo)
        }
    }

    private func commitSettledResult(for pair: ParallelSplitParagraphPair, kind: ParallelSplitDrawerMode, rawText: String, isDemo: Bool) {
        switch kind {
        case .alignment:
            var parsed = ParallelSplitReaderEngine.parseAlignmentReport(
                rawText, paragraphIndex: pair.index, fallbackPair: pair, uiLocaleCode: localeCode
            )
            if isDemo {
                parsed = ParallelParagraphAlignmentReport(
                    paragraphIndex: parsed.paragraphIndex, summaryNote: parsed.summaryNote,
                    items: parsed.items, overallRisk: parsed.overallRisk, isDemo: true
                )
            }
            alignmentReportsByIndex[pair.index] = parsed
        case .rewrite:
            let cleaned = ParallelSplitReaderEngine.cleanStreamedRetranslation(rawText)
            if !cleaned.isEmpty { rewriteDraftsByIndex[pair.index] = cleaned }
        }
    }

    private func stopAllStreams() {
        if isDemoStreaming {
            demoStreamTask?.cancel(); demoStreamTask = nil
            isDemoStreaming = false; isDemoReasoningActive = false
            settledText = demoStreamedText; settledReasoning = demoReasoningText
            settledTtftMs = demoTtftMs; settledCps = demoCps; settledWasCanceled = true
            if let pair = selectedPair, !settledText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                commitSettledResult(for: pair, kind: activeStreamKind, rawText: settledText, isDemo: true)
            }
        }
        if isLiveStreamOwnedHere {
            Task { @MainActor in await AiCompleteStreamHub.shared.cancel(using: store.client) }
        }
        ownedStreamId = nil; isStartingLiveStream = false
    }
}
