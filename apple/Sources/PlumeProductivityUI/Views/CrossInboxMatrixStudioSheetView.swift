import AppKit
import PlumeAppCore
import PlumeClient
import PlumeModels
import PlumeProductivityKit
import SwiftUI

/// 900×640 Atelier studio sheet for cross-inbox multilingual recall, real-time
/// `AiCompleteStreamHub` streaming synthesis with collapsible reasoning trace,
/// bilingual comparison matrix inspection, and Markdown / CSV / Compose export.
package struct CrossInboxMatrixStudioSheetView: View {
    @Bindable package var store: AppStore
    package let onOpenCompose: () -> Void
    package let onOpenEmail: (String) -> Void

    @Environment(\.dismiss) private var dismiss
    @Environment(\.openSettings) private var openSettings
    @Environment(\.plumePalette) private var palette
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    @State private var selectedPreset: CrossInboxMatrixPreset = .vendorQuotes
    @State private var queryText: String = ""
    @State private var targetLanguage: TranslationTargetLanguage
    @State private var displayMode: CrossInboxMatrixCellDisplayMode = .bilingual
    @State private var candidates: [CrossInboxMatrixCandidate] = []
    @State private var report: CrossInboxMatrixReport? = nil
    @State private var inspectedDemoCandidate: CrossInboxMatrixCandidate? = nil

    @State private var ownedStreamId: String? = nil
    @State private var isStartingLiveStream: Bool = false
    @State private var isDemoStreaming: Bool = false
    @State private var isDemoReasoningActive: Bool = false
    @State private var demoStreamTask: Task<Void, Never>? = nil
    @State private var demoStreamedText: String = ""
    @State private var demoReasoningText: String = ""
    @State private var demoTtftMs: Int? = nil

    @State private var settledStreamedText: String = ""
    @State private var settledReasoningText: String = ""
    @State private var settledTtftMs: Int? = nil
    @State private var settledElapsedMs: Int = 0
    @State private var settledCharsPerSec: Double = 0
    @State private var settledGlossaryCount: Int = 0
    @State private var settledWasCanceled: Bool = false
    @State private var settledIsDemo: Bool = false
    @State private var isReasoningExpanded: Bool = false
    @State private var errorMessage: String? = nil

    @State private var activeQuerySnapshot: String = ""
    @State private var activeCandidatesSnapshot: [CrossInboxMatrixCandidate] = []
    @State private var activeTargetLanguageSnapshot: TranslationTargetLanguage = .zhHans

    private var hub: AiCompleteStreamHub { AiCompleteStreamHub.shared }

    package init(
        store: AppStore,
        onOpenCompose: @escaping () -> Void,
        onOpenEmail: @escaping (String) -> Void
    ) {
        self.store = store
        self.onOpenCompose = onOpenCompose
        self.onOpenEmail = onOpenEmail
        let initial = TranslationTargetLanguage.from(code: store.effectiveLocaleCode)
        _targetLanguage = State(initialValue: CrossInboxMatrixEngine.supportedTargetLanguages.contains(initial) ? initial : .en)
    }

    private var localeCode: String { store.effectiveLocaleCode }
    private var isAiLive: Bool { store.settings.ai.enabled }
    private var isDemoMode: Bool { store.isDemoMode || store.launchDemoMode || CommandLine.arguments.contains("--demo") }

    private var isLiveStreamOwnedHere: Bool {
        if isStartingLiveStream && hub.isStreaming { return true }
        guard let ownedStreamId, let activeId = hub.activeStreamId else { return false }
        return ownedStreamId == activeId && hub.isStreaming
    }

    private var isStreamingNow: Bool { isDemoStreaming || isLiveStreamOwnedHere }
    private var currentStreamedText: String { isLiveStreamOwnedHere ? hub.streamedText : (isDemoStreaming ? demoStreamedText : settledStreamedText) }
    private var currentReasoningText: String { isLiveStreamOwnedHere ? hub.reasoningText : (isDemoStreaming ? demoReasoningText : settledReasoningText) }
    private var currentReasoningActive: Bool { isLiveStreamOwnedHere ? hub.isReasoningActive : (isDemoStreaming ? isDemoReasoningActive : false) }
    private var currentTtftMs: Int? { isLiveStreamOwnedHere ? hub.ttftMs : (isDemoStreaming ? demoTtftMs : settledTtftMs) }
    private var currentGlossaryCount: Int { isLiveStreamOwnedHere ? hub.glossaryInjectedCount : settledGlossaryCount }
    private var currentIsDemoBadge: Bool { isLiveStreamOwnedHere ? hub.isDemoStream : (isDemoStreaming ? true : (settledIsDemo || (report?.isDemo ?? false))) }
    private var selectedCandidates: [CrossInboxMatrixCandidate] { candidates.filter(\.isSelected) }

    private func t(_ key: String) -> String { CrossInboxMatrixL10n.string(key, localeCode: localeCode) }
    private func tf(_ key: String, _ args: CVarArg...) -> String {
        String(format: t(key), locale: Locale(identifier: CrossInboxMatrixL10n.resolvedLocale(from: localeCode)), arguments: args)
    }

    package var body: some View {
        VStack(spacing: 0) {
            headerBar
            Divider().overlay(palette.borderSubtle)
            controlsAndRecallPanel
            Divider().overlay(palette.borderSubtle)
            ScrollView {
                VStack(alignment: .leading, spacing: PlumeMetrics.space3) {
                    if !isAiLive && !isDemoMode { aiDisabledBanner }
                    if let errorMessage, !errorMessage.isEmpty { errorBanner(errorMessage) }
                    if isStreamingNow || !currentReasoningText.isEmpty { reasoningDisclosureBar }
                    if isStreamingNow {
                        liveStreamingPreviewCard
                    } else if let report {
                        if settledWasCanceled { stoppedNoticeBanner }
                        CrossInboxMatrixTableView(report: report, displayMode: $displayMode, localeCode: localeCode, onOpenCitation: handleOpenCitation)
                    } else {
                        emptyStateView
                    }
                }
                .padding(PlumeMetrics.space4)
            }
            Divider().overlay(palette.borderSubtle)
            footerBar
        }
        .frame(width: 900, height: 640)
        .background(palette.canvasDetail)
        .popover(item: $inspectedDemoCandidate) { demoCandidatePopover($0) }
        .onAppear {
            TranslationGlossaryStore.shared.configureForDemoIfNeeded(isDemo: isDemoMode, localeCode: localeCode)
            if queryText.isEmpty { queryText = selectedPreset.defaultQuery(localeCode: localeCode) }
            refreshRecall()
            if isDemoMode && !isAiLive && report == nil { seedInitialDemoMatrix() }
        }
        .onChange(of: hub.isStreaming) { _, nowStreaming in
            if !nowStreaming, ownedStreamId != nil {
                finalizeLiveStreamFromHub(); ownedStreamId = nil; isStartingLiveStream = false
            }
        }
        .onChange(of: hub.activeStreamId) { oldId, newId in
            if let ownedStreamId, oldId == ownedStreamId, newId != ownedStreamId {
                if !hub.isStreaming { finalizeLiveStreamFromHub() }
                self.ownedStreamId = nil; isStartingLiveStream = false
            }
        }
        .onDisappear { cancelAllStreams() }
    }

    // MARK: - Header

    private var headerBar: some View {
        HStack(spacing: PlumeMetrics.space3) {
            ZStack {
                PlumeMetrics.roundedShape(PlumeMetrics.radiusSm + 1).fill(palette.accentAiSoft)
                PlumeMetrics.roundedShape(PlumeMetrics.radiusSm + 1).strokeBorder(palette.accentAi.opacity(palette.isDark ? 0.36 : 0.22), lineWidth: 1)
                Image(systemName: "tablecells").font(.system(size: 14, weight: .semibold)).foregroundStyle(palette.accentAi)
            }.frame(width: 32, height: 32)

            VStack(alignment: .leading, spacing: 2) {
                HStack(spacing: 6) {
                    Text(t("cross_matrix.studio.title")).plumeFont(PlumeTypography.cardTitle).foregroundStyle(palette.inkPrimary).lineLimit(1)
                    if isStreamingNow {
                        badgePill(t("cross_matrix.studio.badge.streaming"), tint: palette.accentAi, soft: palette.accentAiSoft)
                    } else if report != nil || isDemoMode {
                        badgePill(t(currentIsDemoBadge ? "cross_matrix.studio.badge.demo" : "cross_matrix.studio.badge.live"),
                                  tint: currentIsDemoBadge ? palette.accentWarning : palette.accentAi,
                                  soft: currentIsDemoBadge ? palette.accentWarningSoft : palette.accentAiSoft)
                    }
                    if currentGlossaryCount > 0 {
                        badgePill(tf("cross_matrix.studio.badge.glossary", Int64(currentGlossaryCount)), tint: palette.accentPrimary, soft: palette.accentPrimarySoft)
                    }
                }
                Text(t("cross_matrix.studio.subtitle")).plumeFont(PlumeTypography.caption).foregroundStyle(palette.inkSecondary).lineLimit(1)
            }
            Spacer(minLength: PlumeMetrics.space2)
            Button(t("cross_matrix.studio.close")) { dismiss() }
                .buttonStyle(SettingsActionButtonStyle(variant: .secondary, compact: true))
                .keyboardShortcut(.escape, modifiers: [])
        }
        .padding(.horizontal, PlumeMetrics.space4).padding(.vertical, PlumeMetrics.space3)
        .background(palette.canvasDetail)
    }

    // MARK: - Controls & Recall Bar

    private var controlsAndRecallPanel: some View {
        VStack(alignment: .leading, spacing: PlumeMetrics.space2 + 2) {
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 6) { ForEach(CrossInboxMatrixPreset.allCases) { presetChip($0) } }
            }
            HStack(spacing: PlumeMetrics.space2) {
                HStack(spacing: 8) {
                    Image(systemName: "magnifyingglass").font(.system(size: 12, weight: .semibold)).foregroundStyle(palette.accentAi)
                    TextField("", text: $queryText, prompt: Text(t("cross_matrix.controls.query_placeholder")).foregroundStyle(palette.inkTertiary))
                        .textFieldStyle(.plain).focusEffectDisabled().plumeFont(PlumeTypography.callout).foregroundStyle(palette.inkPrimary)
                        .onSubmit { startMatrixSynthesis() }
                }
                .padding(.horizontal, 10).padding(.vertical, 6)
                .background(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm).fill(palette.surfaceCard))
                .overlay(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm).strokeBorder(palette.borderStrong, lineWidth: 1))

                HStack(spacing: 4) {
                    Text(t("cross_matrix.controls.output_language")).plumeFont(PlumeTypography.timestamp).foregroundStyle(palette.inkSecondary)
                    Picker("", selection: $targetLanguage) {
                        ForEach(CrossInboxMatrixEngine.supportedTargetLanguages) { Text($0.nativeName).tag($0) }
                    }.labelsHidden().pickerStyle(.menu).controlSize(.small).frame(width: 112)
                }

                if isStreamingNow {
                    Button { stopStreaming() } label: {
                        HStack(spacing: 5) {
                            Image(systemName: "stop.fill").font(.system(size: 9.5, weight: .bold)).foregroundStyle(palette.accentDanger)
                            Text(t("cross_matrix.controls.stop"))
                        }
                    }.buttonStyle(SettingsActionButtonStyle(variant: .destructive, compact: true))
                } else {
                    Button { startMatrixSynthesis() } label: {
                        HStack(spacing: 5) {
                            Image(systemName: "sparkles").font(.system(size: 10.5, weight: .semibold))
                            Text(t(report == nil ? "cross_matrix.controls.generate" : "cross_matrix.controls.regenerate"))
                        }
                    }
                    .buttonStyle(SettingsActionButtonStyle(variant: .primary, compact: true))
                    .disabled(selectedCandidates.isEmpty || (!isAiLive && !isDemoMode))
                }
            }
            recallSourcesBar
        }
        .padding(.horizontal, PlumeMetrics.space4).padding(.vertical, PlumeMetrics.space3)
        .background(palette.canvasList.opacity(0.65))
    }

    private func presetChip(_ preset: CrossInboxMatrixPreset) -> some View {
        let active = selectedPreset == preset
        return Button {
            PlumeMotion.perform(PlumeMotion.snappy, reduceMotion: reduceMotion) {
                selectedPreset = preset; queryText = preset.defaultQuery(localeCode: localeCode); refreshRecall()
            }
        } label: {
            HStack(spacing: 5) {
                Image(systemName: preset.systemImage).font(.system(size: 10.5, weight: .semibold))
                Text(preset.localizedTitle(localeCode: localeCode)).plumeFont(PlumeTypography.caption).fontWeight(active ? .semibold : .medium).lineLimit(1)
            }
            .foregroundStyle(active ? palette.accentAi : palette.inkSecondary)
            .padding(.horizontal, 10).padding(.vertical, 5)
            .background(Capsule().fill(active ? palette.accentAiSoft : palette.surfaceCard))
            .overlay(Capsule().strokeBorder(active ? palette.accentAi.opacity(0.45) : palette.borderSubtle, lineWidth: 1))
        }
        .buttonStyle(PlumePressButtonStyle()).focusEffectDisabled().disabled(isStreamingNow)
        .help(preset.localizedSubtitle(localeCode: localeCode))
    }

    private var recallSourcesBar: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack(spacing: 8) {
                Text(tf("cross_matrix.controls.recall_header", Int64(selectedCandidates.count), Int64(candidates.count)))
                    .plumeFont(PlumeTypography.timestamp).fontWeight(.semibold).foregroundStyle(palette.inkSecondary)
                Spacer(minLength: 4)
                Button(t("cross_matrix.controls.refresh_recall")) { refreshRecall() }
                    .buttonStyle(.plain).plumeFont(PlumeTypography.timestamp).foregroundStyle(palette.accentPrimary).disabled(isStreamingNow)
                Text("·").foregroundStyle(palette.inkTertiary)
                Button(t("cross_matrix.controls.select_all")) { setAllCandidatesSelected(true) }
                    .buttonStyle(.plain).plumeFont(PlumeTypography.timestamp).foregroundStyle(palette.inkSecondary).disabled(isStreamingNow || candidates.isEmpty)
                Text("·").foregroundStyle(palette.inkTertiary)
                Button(t("cross_matrix.controls.clear_selection")) { setAllCandidatesSelected(false) }
                    .buttonStyle(.plain).plumeFont(PlumeTypography.timestamp).foregroundStyle(palette.inkSecondary).disabled(isStreamingNow || selectedCandidates.isEmpty)
            }
            if candidates.isEmpty {
                Text(t("cross_matrix.controls.recall_empty")).plumeFont(PlumeTypography.timestamp).foregroundStyle(palette.inkTertiary)
            } else {
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 6) { ForEach(candidates) { candidateChip($0) } }
                }
            }
        }
    }

    private func candidateChip(_ item: CrossInboxMatrixCandidate) -> some View {
        let selected = item.isSelected
        return Button { toggleCandidate(id: item.id) } label: {
            HStack(spacing: 5) {
                Image(systemName: selected ? "checkmark.circle.fill" : "circle").font(.system(size: 10.5, weight: .semibold))
                    .foregroundStyle(selected ? palette.accentAi : palette.inkTertiary)
                Text("[#\(item.citationIndex)]").plumeFont(PlumeTypography.timestamp).fontWeight(.bold)
                    .foregroundStyle(selected ? palette.accentPrimary : palette.inkTertiary)
                Text(item.senderLabel).plumeFont(PlumeTypography.timestamp).fontWeight(.semibold).foregroundStyle(palette.inkPrimary).lineLimit(1)
                Text("· \(item.subject)").plumeFont(PlumeTypography.timestamp).foregroundStyle(palette.inkSecondary).lineLimit(1).frame(maxWidth: 150, alignment: .leading)
                Text(item.sourceLanguageCode).font(.system(size: 9.5, weight: .bold)).foregroundStyle(palette.accentAi)
                    .padding(.horizontal, 5).padding(.vertical, 1).background(Capsule().fill(palette.accentAiSoft))
                Text(item.dateLabel).plumeFont(PlumeTypography.timestamp).foregroundStyle(palette.inkTertiary)
            }
            .padding(.horizontal, 8).padding(.vertical, 4.5)
            .background(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm).fill(selected ? palette.surfaceCardElevated : palette.surfaceSubtle))
            .overlay(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm).strokeBorder(selected ? palette.accentAi.opacity(0.42) : palette.borderSubtle, lineWidth: 1))
        }
        .buttonStyle(PlumePressButtonStyle(pressedScale: 0.98)).focusEffectDisabled().disabled(isStreamingNow)
    }

    // MARK: - Banners, Reasoning & Live Stream Preview

    private var aiDisabledBanner: some View {
        PlumeGlassCard(cornerRadius: PlumeMetrics.radiusMd, padding: EdgeInsets(top: 10, leading: 14, bottom: 10, trailing: 14), elevation: .flat, accentBarColor: palette.accentAi) {
            HStack(spacing: PlumeMetrics.space3) {
                Image(systemName: "sparkles").font(.system(size: 14, weight: .semibold)).foregroundStyle(palette.accentAi)
                VStack(alignment: .leading, spacing: 2) {
                    Text(t("cross_matrix.studio.ai_disabled_title")).plumeFont(PlumeTypography.callout).fontWeight(.semibold).foregroundStyle(palette.inkPrimary)
                    Text(t("cross_matrix.studio.ai_disabled_desc")).plumeFont(PlumeTypography.caption).foregroundStyle(palette.inkSecondary)
                }
                Spacer(minLength: 8)
                Button(t("cross_matrix.studio.open_ai_settings")) { store.selectedSettingsTab = .ai; dismiss(); openSettings() }
                    .buttonStyle(SettingsActionButtonStyle(variant: .primary, compact: true))
            }
        }
    }

    private func errorBanner(_ message: String) -> some View {
        HStack(spacing: 8) {
            Image(systemName: "exclamationmark.triangle.fill").font(.system(size: 12, weight: .semibold))
            Text(message).plumeFont(PlumeTypography.caption).fixedSize(horizontal: false, vertical: true)
            Spacer(minLength: 0)
        }
        .foregroundStyle(palette.accentDanger).padding(.horizontal, 12).padding(.vertical, 8)
        .background(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm).fill(palette.accentDangerSoft))
    }

    private var stoppedNoticeBanner: some View {
        HStack(spacing: 6) {
            Image(systemName: "stop.circle").font(.system(size: 11.5, weight: .semibold)).foregroundStyle(palette.accentWarning)
            Text(t("cross_matrix.stream.stopped_note")).plumeFont(PlumeTypography.timestamp).foregroundStyle(palette.inkSecondary)
        }
        .padding(.horizontal, 10).padding(.vertical, 6).frame(maxWidth: .infinity, alignment: .leading)
        .background(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm).fill(palette.accentWarningSoft))
    }

    private var reasoningDisclosureBar: some View {
        let shape = PlumeMetrics.roundedShape(PlumeMetrics.radiusSm + 2)
        let trimmed = currentReasoningText.trimmingCharacters(in: .whitespacesAndNewlines)
        return VStack(alignment: .leading, spacing: 6) {
            Button { PlumeMotion.perform(PlumeMotion.snappy, reduceMotion: reduceMotion) { isReasoningExpanded.toggle() } } label: {
                HStack(spacing: 6) {
                    Image(systemName: isReasoningExpanded ? "chevron.down" : "chevron.right").font(.system(size: 9, weight: .bold)).foregroundStyle(palette.accentAi)
                    Text(t(currentReasoningActive ? "cross_matrix.stream.reasoning_live" : "cross_matrix.stream.reasoning_title"))
                        .plumeFont(PlumeTypography.timestamp).fontWeight(.semibold).foregroundStyle(palette.inkPrimary)
                    if !trimmed.isEmpty {
                        Text(tf("cross_matrix.stream.reasoning_chars", Int64(trimmed.count))).plumeFont(PlumeTypography.timestamp).foregroundStyle(palette.inkTertiary)
                    }
                    Spacer(minLength: 4)
                    if let ttft = currentTtftMs, ttft > 0 {
                        Text(tf("cross_matrix.stream.ttft", Int64(ttft))).plumeFont(PlumeTypography.timestamp).foregroundStyle(palette.inkSecondary)
                    }
                    let speed = isLiveStreamOwnedHere ? hub.charsPerSecond : settledCharsPerSec
                    if speed > 1 { Text(tf("cross_matrix.stream.speed", speed)).plumeFont(PlumeTypography.timestamp).foregroundStyle(palette.inkSecondary) }
                    let elapsed = isLiveStreamOwnedHere ? hub.elapsedMs : settledElapsedMs
                    if elapsed > 0 { Text(tf("cross_matrix.stream.elapsed", Double(elapsed) / 1000.0)).plumeFont(PlumeTypography.timestamp).foregroundStyle(palette.inkTertiary) }
                }
            }.buttonStyle(.plain).focusEffectDisabled()

            if isReasoningExpanded {
                ScrollView(.vertical, showsIndicators: true) {
                    Text(trimmed.isEmpty ? t("cross_matrix.stream.reasoning_waiting") : trimmed)
                        .font(.system(size: 11, weight: .regular, design: .monospaced)).foregroundStyle(palette.inkSecondary)
                        .textSelection(.enabled).frame(maxWidth: .infinity, alignment: .leading).fixedSize(horizontal: false, vertical: true)
                }
                .frame(maxHeight: 96).padding(8).background(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm).fill(palette.surfaceCard))
            }
        }
        .padding(.horizontal, 10).padding(.vertical, 7)
        .background(shape.fill(palette.accentAiSoft.opacity(palette.isDark ? 0.32 : 0.45)))
        .overlay(shape.strokeBorder(palette.accentAi.opacity(0.22), lineWidth: 1))
    }

    private var liveStreamingPreviewCard: some View {
        PlumeGlassCard(cornerRadius: PlumeMetrics.radiusMd, padding: EdgeInsets(top: 12, leading: 14, bottom: 12, trailing: 14), elevation: .card, accentBarColor: palette.accentAi) {
            VStack(alignment: .leading, spacing: 8) {
                HStack(spacing: 6) {
                    ProgressView().controlSize(.small).scaleEffect(0.75)
                    Text(t("cross_matrix.stream.preview_title")).plumeFont(PlumeTypography.callout).fontWeight(.semibold).foregroundStyle(palette.inkPrimary)
                }
                Text(currentStreamedText.isEmpty ? t("cross_matrix.stream.preview_waiting") : currentStreamedText)
                    .font(.system(size: 12, weight: .regular, design: .monospaced))
                    .foregroundStyle(currentStreamedText.isEmpty ? palette.inkTertiary : palette.inkPrimary)
                    .textSelection(.enabled).frame(maxWidth: .infinity, alignment: .leading).fixedSize(horizontal: false, vertical: true)
            }
        }
    }

    private var emptyStateView: some View {
        VStack(spacing: PlumeMetrics.space3) {
            ZStack {
                PlumeMetrics.roundedShape(PlumeMetrics.radiusMd).fill(palette.accentAiSoft)
                Image(systemName: "tablecells.badge.ellipsis").font(.system(size: 20, weight: .semibold)).foregroundStyle(palette.accentAi)
            }.frame(width: 48, height: 48)
            Text(t("cross_matrix.stream.empty_title")).plumeFont(PlumeTypography.callout).fontWeight(.semibold).foregroundStyle(palette.inkPrimary)
            Text(t("cross_matrix.stream.empty_subtitle")).plumeFont(PlumeTypography.caption).foregroundStyle(palette.inkSecondary)
                .multilineTextAlignment(.center).frame(maxWidth: 480)
        }.frame(maxWidth: .infinity).padding(.vertical, PlumeMetrics.space8)
    }

    // MARK: - Footer & Demo Popover

    private var footerBar: some View {
        SettingsFooterBar {
            Button {
                guard let report else { return }
                store.copyWithToast(value: CrossInboxMatrixEngine.exportMarkdown(report: report, displayMode: displayMode, localeCode: localeCode), label: t("cross_matrix.toast.markdown_copied"))
            } label: { Label(t("cross_matrix.export.copy_markdown"), systemImage: "doc.on.doc") }
                .buttonStyle(SettingsActionButtonStyle(variant: .secondary)).disabled(report == nil || isStreamingNow)

            Button {
                guard let report else { return }
                store.copyWithToast(value: CrossInboxMatrixEngine.exportCsv(report: report), label: t("cross_matrix.toast.csv_copied"))
            } label: { Label(t("cross_matrix.export.copy_csv"), systemImage: "tablecells") }
                .buttonStyle(SettingsActionButtonStyle(variant: .secondary)).disabled(report == nil || isStreamingNow)

            Spacer(minLength: 8)

            Button { handoffToCompose() } label: {
                HStack(spacing: 5) {
                    Image(systemName: "square.and.pencil").font(.system(size: 11.5, weight: .semibold))
                    Text(t("cross_matrix.export.draft_brief"))
                }
            }.buttonStyle(SettingsActionButtonStyle(variant: .primary)).disabled(report == nil || isStreamingNow)
        }
    }

    private func demoCandidatePopover(_ candidate: CrossInboxMatrixCandidate) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 6) {
                Text(tf("cross_matrix.table.demo_preview_title", Int64(candidate.citationIndex)))
                    .plumeFont(PlumeTypography.sectionHeader).foregroundStyle(palette.accentAi)
                Spacer(minLength: 4)
                Text(candidate.sourceLanguageCode).plumeFont(PlumeTypography.timestamp).fontWeight(.bold)
                    .foregroundStyle(palette.accentAi).padding(.horizontal, 6).padding(.vertical, 2).background(Capsule().fill(palette.accentAiSoft))
            }
            Text(candidate.subject).plumeFont(PlumeTypography.callout).fontWeight(.semibold).foregroundStyle(palette.inkPrimary)
            Text("\(candidate.senderLabel) <\(candidate.senderAddress)> · \(candidate.dateLabel)").plumeFont(PlumeTypography.timestamp).foregroundStyle(palette.inkSecondary)
            Divider().overlay(palette.borderSubtle)
            Text(candidate.snippet).plumeFont(PlumeTypography.caption).foregroundStyle(palette.inkPrimary)
                .textSelection(.enabled).fixedSize(horizontal: false, vertical: true)
        }.padding(14).frame(width: 380, alignment: .leading).background(palette.canvasDetail)
    }

    // MARK: - Actions & Streaming

    private func refreshRecall() {
        candidates = CrossInboxMatrixEngine.selectCandidates(
            from: store.messages, query: queryText, preset: selectedPreset, limit: 6, isDemoMode: isDemoMode, localeCode: localeCode
        )
    }

    private func toggleCandidate(id: String) {
        guard let idx = candidates.firstIndex(where: { $0.id == id }) else { return }
        candidates[idx].isSelected.toggle()
    }

    private func setAllCandidatesSelected(_ selected: Bool) {
        for idx in candidates.indices { candidates[idx].isSelected = selected }
    }

    private func seedInitialDemoMatrix() {
        let demoReport = CrossInboxMatrixEngine.demoReport(preset: selectedPreset, query: queryText, candidates: candidates, targetLanguage: targetLanguage, localeCode: localeCode)
        report = demoReport
        settledReasoningText = demoReport.reasoningTrace
        settledTtftMs = 88; settledElapsedMs = 640; settledCharsPerSec = 148
        settledGlossaryCount = TranslationGlossaryStore.shared.enabledCount
        settledIsDemo = true; settledWasCanceled = false
    }

    private func startMatrixSynthesis() {
        let chosen = selectedCandidates
        guard !chosen.isEmpty else { errorMessage = t("cross_matrix.controls.min_selection_hint"); return }
        cancelAllStreams(); errorMessage = nil; settledWasCanceled = false
        settledStreamedText = ""; settledReasoningText = ""; settledTtftMs = nil; settledElapsedMs = 0; settledCharsPerSec = 0

        let trimmed = queryText.trimmingCharacters(in: .whitespacesAndNewlines)
        activeQuerySnapshot = trimmed.isEmpty ? selectedPreset.defaultQuery(localeCode: localeCode) : trimmed
        activeCandidatesSnapshot = chosen; activeTargetLanguageSnapshot = targetLanguage

        if isAiLive {
            let built = CrossInboxMatrixEngine.buildStreamingMatrixPrompt(query: activeQuerySnapshot, preset: selectedPreset, candidates: chosen, targetLanguage: targetLanguage, localeCode: localeCode)
            TranslationGlossaryStore.shared.configureForDemoIfNeeded(isDemo: isDemoMode, localeCode: localeCode)
            let glossaryParams = TranslationGlossaryStore.shared.rpcGlossaryParams
            isStartingLiveStream = true; isReasoningExpanded = true
            Task { @MainActor in
                let started = await hub.start(client: store.client, prompt: built.prompt, system: built.system, scenario: .analysis, outputLanguage: targetLanguage.aiLanguageCode, responseFormat: nil, glossary: glossaryParams, injectStoredGlossary: true)
                isStartingLiveStream = false
                if started {
                    if let activeId = hub.activeStreamId, hub.isStreaming { ownedStreamId = activeId }
                    else { finalizeLiveStreamFromHub(); ownedStreamId = nil }
                } else {
                    ownedStreamId = nil
                    if let err = hub.errorMessage, !err.isEmpty { errorMessage = err }
                }
            }
            return
        }

        if isDemoMode { runDemoStream(query: activeQuerySnapshot, chosen: chosen, lang: targetLanguage) }
        else { errorMessage = t("cross_matrix.studio.ai_disabled_desc") }
    }

    private func runDemoStream(query: String, chosen: [CrossInboxMatrixCandidate], lang: TranslationTargetLanguage) {
        let generated = CrossInboxMatrixEngine.demoStreamingChunks(preset: selectedPreset, query: query, candidates: chosen, targetLanguage: lang, localeCode: localeCode)
        TranslationGlossaryStore.shared.configureForDemoIfNeeded(isDemo: true, localeCode: localeCode)
        let glossaryCount = TranslationGlossaryStore.shared.enabledCount
        isDemoStreaming = true; isDemoReasoningActive = true; isReasoningExpanded = true
        demoStreamedText = ""; demoReasoningText = ""; demoTtftMs = 92; settledIsDemo = true; settledGlossaryCount = glossaryCount

        demoStreamTask = Task { @MainActor in
            let startedAt = Date()
            for step in generated.reasoningSteps {
                guard !Task.isCancelled else { return }
                demoReasoningText.append(step)
                if !reduceMotion { try? await Task.sleep(for: .milliseconds(80)) }
            }
            guard !Task.isCancelled else { return }
            isDemoReasoningActive = false
            for chunk in generated.summaryChunks {
                guard !Task.isCancelled else { return }
                demoStreamedText.append(chunk)
                if !reduceMotion { try? await Task.sleep(for: .milliseconds(22)) }
            }
            guard !Task.isCancelled else { return }
            let elapsed = max(120, Int(Date().timeIntervalSince(startedAt) * 1000.0))
            settledStreamedText = demoStreamedText; settledReasoningText = demoReasoningText; settledTtftMs = demoTtftMs
            settledElapsedMs = elapsed; settledCharsPerSec = Double(max(1, demoStreamedText.count)) / (Double(elapsed) / 1000.0)
            settledGlossaryCount = glossaryCount; settledIsDemo = true; isDemoStreaming = false; isDemoReasoningActive = false
            report = generated.report
        }
    }

    private func stopStreaming() {
        if isDemoStreaming {
            demoStreamTask?.cancel(); demoStreamTask = nil; isDemoStreaming = false; isDemoReasoningActive = false
            settledStreamedText = demoStreamedText; settledReasoningText = demoReasoningText; settledTtftMs = demoTtftMs; settledWasCanceled = true
            report = CrossInboxMatrixEngine.parseMatrixReport(rawText: demoStreamedText, reasoningTrace: demoReasoningText, candidates: activeCandidatesSnapshot, query: activeQuerySnapshot, targetLanguage: activeTargetLanguageSnapshot, localeCode: localeCode, isDemo: true)
            return
        }
        if isLiveStreamOwnedHere {
            let txt = hub.streamedText, trace = hub.reasoningText, ttft = hub.ttftMs, elapsed = hub.elapsedMs, speed = hub.charsPerSecond, gloss = hub.glossaryInjectedCount, demo = hub.isDemoStream
            ownedStreamId = nil; isStartingLiveStream = false
            Task { @MainActor in await AiCompleteStreamHub.shared.cancel(using: store.client) }
            settledStreamedText = txt; settledReasoningText = trace; settledTtftMs = ttft; settledElapsedMs = elapsed; settledCharsPerSec = speed; settledGlossaryCount = gloss; settledIsDemo = demo; settledWasCanceled = true
            if !txt.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                report = CrossInboxMatrixEngine.parseMatrixReport(rawText: txt, reasoningTrace: trace, candidates: activeCandidatesSnapshot, query: activeQuerySnapshot, targetLanguage: activeTargetLanguageSnapshot, localeCode: localeCode, isDemo: demo)
            }
        }
    }

    private func finalizeLiveStreamFromHub() {
        settledStreamedText = hub.streamedText; settledReasoningText = hub.reasoningText
        settledTtftMs = hub.ttftMs; settledElapsedMs = hub.elapsedMs; settledCharsPerSec = hub.charsPerSecond
        settledGlossaryCount = hub.glossaryInjectedCount; settledWasCanceled = hub.wasCanceled; settledIsDemo = hub.isDemoStream
        if let err = hub.errorMessage, !err.isEmpty { errorMessage = err }
        let trimmed = hub.streamedText.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return }
        report = CrossInboxMatrixEngine.parseMatrixReport(rawText: trimmed, reasoningTrace: hub.reasoningText, candidates: activeCandidatesSnapshot, query: activeQuerySnapshot, targetLanguage: activeTargetLanguageSnapshot, localeCode: localeCode, isDemo: hub.isDemoStream)
    }

    private func cancelAllStreams() {
        demoStreamTask?.cancel(); demoStreamTask = nil; isDemoStreaming = false; isDemoReasoningActive = false
        if isLiveStreamOwnedHere { Task { @MainActor in await AiCompleteStreamHub.shared.cancel(using: store.client) } }
        ownedStreamId = nil; isStartingLiveStream = false
    }

    private func handleOpenCitation(_ column: CrossInboxMatrixColumn) {
        if store.messages.contains(where: { $0.id == column.messageId }) {
            dismiss(); onOpenEmail(column.messageId); return
        }
        if let candidate = candidates.first(where: { $0.messageId == column.messageId || $0.citationIndex == column.citationIndex }) {
            inspectedDemoCandidate = candidate; return
        }
        if let firstReal = store.messages.first {
            dismiss(); onOpenEmail(firstReal.id); store.showActionToast(t("cross_matrix.toast.demo_citation_fallback"))
        }
    }

    private func handoffToCompose() {
        guard let report else { return }
        let draft = CrossInboxMatrixEngine.composeBriefDraft(report: report, displayMode: displayMode, localeCode: localeCode)
        store.prepareNewCompose(); store.composeState.subject = draft.subject; store.composeState.body = draft.body
        dismiss(); onOpenCompose(); store.showActionToast(t("cross_matrix.toast.compose_ready"))
    }

    private func badgePill(_ text: String, tint: Color, soft: Color) -> some View {
        Text(text).font(.system(size: 10, weight: .semibold)).foregroundStyle(tint)
            .padding(.horizontal, 7).padding(.vertical, 2).background(Capsule().fill(soft)).fixedSize()
    }
}
