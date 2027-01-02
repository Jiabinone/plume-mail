import AppKit
import PlumeAppCore
import PlumeClient
import PlumeComposeKit
import PlumeModels
import SwiftUI

/// `880×620` Plume Atelier studio for targeted selection & paragraph-span bilingual AI rewriting,
/// featuring live `ai.complete_text_stream` streaming, Responses API reasoning trace,
/// word-level diff, blind back-translation, and surgical in-place replacement with Undo.
package struct ComposeSelectionRewriteStudioSheetView: View {
    @Bindable package var store: AppStore
    package let capturedSelectionRange: NSRange?
    package let hasUndoSnapshot: Bool
    package let onRecaptureSelection: () -> NSRange?
    package let onApplyReplacement: (ComposeDraftSpan, String) -> Bool
    package let onUndoLastReplace: () -> Void
    package let onLoadDemoScenario: ((ComposeSelectionDemoScenario) -> Void)?

    @Environment(\.dismiss) private var dismiss
    @Environment(\.openSettings) private var openSettings
    @Environment(\.plumePalette) private var palette
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    @State private var spans: [ComposeDraftSpan] = []
    @State private var selectedSpanId: String = ""
    @State private var activeAction: ComposeSelectionRewriteAction = .translate
    @State private var targetLanguage: TranslationTargetLanguage = .en
    @State private var customInstruction: String = ""

    @State private var snapshot = ComposeSelectionStreamSnapshot()
    @State private var ownedStreamId: String? = nil
    @State private var awaitingStreamOwnership: Bool = false
    @State private var isStreaming: Bool = false
    @State private var isReasoningActive: Bool = false
    @State private var demoStreamTask: Task<Void, Never>? = nil
    @State private var statusBanner: String? = nil
    @State private var copiedFlag: Bool = false

    private var hub: AiCompleteStreamHub { AiCompleteStreamHub.shared }
    private var localeCode: String { store.effectiveLocaleCode }
    private var isDemoActive: Bool { store.isDemoMode || store.launchDemoMode || CommandLine.arguments.contains("--demo") }
    private var isAiEnabled: Bool { store.settings.ai.enabled }
    private var isLocalEndpoint: Bool { store.settings.ai.isLocalEndpoint }
    private var endpointHost: String { store.settings.ai.endpointDisplayHost }
    private var isCloudBlockedByPrivacy: Bool { store.composeTranslateLocalOnly && isAiEnabled && !isLocalEndpoint }
    private var canRunAiStream: Bool { (isAiEnabled && !isCloudBlockedByPrivacy) || isDemoActive }

    private var selectedSpan: ComposeDraftSpan? {
        spans.first(where: { $0.id == selectedSpanId }) ?? spans.first
    }

    private var parsedResult: ComposeSelectionRewriteResult? {
        guard !isStreaming, snapshot.hasContent, let span = selectedSpan else { return nil }
        return ComposeSelectionRewriteEngine.buildResult(
            from: snapshot.text,
            span: span,
            action: activeAction,
            targetLanguage: targetLanguage,
            uiLocaleCode: localeCode,
            glossaryEntries: TranslationGlossaryStore.shared.enabledEntries,
            isDemo: snapshot.isDemo
        )
    }

    package init(
        store: AppStore,
        capturedSelectionRange: NSRange?,
        hasUndoSnapshot: Bool,
        onRecaptureSelection: @escaping () -> NSRange?,
        onApplyReplacement: @escaping (ComposeDraftSpan, String) -> Bool,
        onUndoLastReplace: @escaping () -> Void,
        onLoadDemoScenario: ((ComposeSelectionDemoScenario) -> Void)? = nil
    ) {
        self.store = store
        self.capturedSelectionRange = capturedSelectionRange
        self.hasUndoSnapshot = hasUndoSnapshot
        self.onRecaptureSelection = onRecaptureSelection
        self.onApplyReplacement = onApplyReplacement
        self.onUndoLastReplace = onUndoLastReplace
        self.onLoadDemoScenario = onLoadDemoScenario
    }

    private func l(_ key: String) -> String { ComposeSelectionRewriteL10n.string(key, localeCode: localeCode) }
    private func lf(_ key: String, _ args: CVarArg...) -> String {
        ComposeSelectionRewriteL10n.formatArgs(key, localeCode: localeCode, arguments: args)
    }

    package var body: some View {
        VStack(spacing: 0) {
            headerBar
            Divider().overlay(palette.borderSubtle)

            HStack(spacing: 0) {
                leftSpanRail
                    .frame(width: 272)
                    .background(palette.canvasList)

                Divider().overlay(palette.borderSubtle)

                rightWorkspace
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                    .background(palette.canvasDetail)
            }

            SettingsFooterBar { footerContent }
        }
        .frame(minWidth: 820, idealWidth: 880, minHeight: 580, idealHeight: 620)
        .background(palette.canvasDetail)
        .task {
            TranslationGlossaryStore.shared.configureForDemoIfNeeded(isDemo: isDemoActive, localeCode: localeCode)
            reloadSpans(selectionRange: capturedSelectionRange, adjustDefaults: true)
        }
        .onChange(of: hub.activeStreamId) { _, newId in handleHubActiveStreamChanged(newId) }
        .onChange(of: hub.streamedText) { _, _ in syncFromOwnedHubIfActive() }
        .onChange(of: hub.reasoningText) { _, _ in syncFromOwnedHubIfActive() }
        .onChange(of: hub.isStreaming) { _, _ in syncFromOwnedHubIfActive() }
        .onChange(of: hub.errorMessage) { _, _ in syncFromOwnedHubIfActive() }
        .onDisappear { cleanupOnDisappear() }
    }

    // MARK: - Header

    private var headerBar: some View {
        HStack(spacing: PlumeMetrics.space2 + 2) {
            ZStack {
                PlumeMetrics.roundedShape(PlumeMetrics.radiusSm + 1).fill(palette.accentAiSoft)
                PlumeMetrics.roundedShape(PlumeMetrics.radiusSm + 1)
                    .strokeBorder(palette.accentAi.opacity(palette.isDark ? 0.36 : 0.24), lineWidth: 1)
                Image(systemName: "text.cursor")
                    .font(.system(size: 13.5, weight: .semibold)).foregroundStyle(palette.accentAi)
            }
            .frame(width: 30, height: 30)

            VStack(alignment: .leading, spacing: 2) {
                Text(l("sel_rw.sheet.title")).plumeFont(PlumeTypography.cardTitle).foregroundStyle(palette.inkPrimary).lineLimit(1)
                Text(l("sel_rw.sheet.subtitle")).plumeFont(PlumeTypography.caption).foregroundStyle(palette.inkSecondary).lineLimit(1)
            }
            Spacer(minLength: PlumeMetrics.space2)

            let glossaryCount = TranslationGlossaryStore.shared.enabledCount
            pillBadge(
                glossaryCount > 0 ? lf("sel_rw.badge.glossary_fmt", Int64(glossaryCount)) : l("sel_rw.badge.glossary_none"),
                icon: glossaryCount > 0 ? "lock.doc" : "doc.text",
                fg: glossaryCount > 0 ? palette.accentPrimary : palette.inkSecondary,
                bg: glossaryCount > 0 ? palette.accentPrimarySoft : palette.surfaceSubtle
            )
            aiModeBadge

            Button(l("sel_rw.sheet.done")) { dismiss() }
                .buttonStyle(SettingsActionButtonStyle(variant: .secondary, compact: true))
                .focusEffectDisabled().keyboardShortcut(.escape, modifiers: [])
        }
        .padding(.horizontal, PlumeMetrics.space4).padding(.vertical, PlumeMetrics.space3)
        .background(palette.canvasList)
    }

    private var aiModeBadge: some View {
        let info: (String, String, Color, Color)
        if isAiEnabled && !isCloudBlockedByPrivacy {
            info = isLocalEndpoint
                ? (lf("sel_rw.badge.local_ai_fmt", endpointHost), "desktopcomputer", palette.accentSuccess, palette.accentSuccessSoft)
                : (lf("sel_rw.badge.cloud_ai_fmt", endpointHost), "sparkles", palette.accentAi, palette.accentAiSoft)
        } else if isDemoActive {
            info = (l("sel_rw.badge.demo"), "play.circle.fill", palette.accentSuccess, palette.accentSuccessSoft)
        } else {
            info = (l("sel_rw.badge.ai_off"), "bolt.slash", palette.inkSecondary, palette.surfaceSubtle)
        }
        return pillBadge(info.0, icon: info.1, fg: info.2, bg: info.3)
    }

    private func pillBadge(_ text: String, icon: String, fg: Color, bg: Color) -> some View {
        HStack(spacing: 4) {
            Image(systemName: icon).font(.system(size: 10, weight: .semibold))
            Text(text).plumeFont(PlumeTypography.timestamp).fontWeight(.semibold).lineLimit(1)
        }
        .foregroundStyle(fg).padding(.horizontal, 8).padding(.vertical, 3.5).background(bg).clipShape(Capsule())
    }

    // MARK: - Left Span Rail

    private var leftSpanRail: some View {
        VStack(alignment: .leading, spacing: PlumeMetrics.space2 + 2) {
            HStack(spacing: 6) {
                Text(l("sel_rw.rail.title"))
                    .plumeFont(PlumeTypography.sectionHeader).foregroundStyle(palette.inkSecondary)
                if !spans.isEmpty {
                    Text(lf("sel_rw.rail.count_fmt", Int64(spans.count)))
                        .plumeFont(PlumeTypography.keycap).foregroundStyle(palette.inkTertiary)
                        .padding(.horizontal, 6).padding(.vertical, 2)
                        .background(palette.surfaceSubtle).clipShape(Capsule())
                }
                Spacer()
                Button {
                    let freshRange = onRecaptureSelection()
                    reloadSpans(selectionRange: freshRange, adjustDefaults: false)
                    statusBanner = l("sel_rw.toast.recaptured")
                } label: {
                    HStack(spacing: 3) {
                        Image(systemName: "arrow.clockwise").font(.system(size: 9.5, weight: .semibold))
                        Text(l("sel_rw.rail.refresh")).plumeFont(PlumeTypography.timestamp)
                    }
                    .foregroundStyle(palette.accentPrimary)
                }
                .buttonStyle(.plain)
            }

            if isDemoActive, let onLoadDemoScenario {
                demoScenarioChips(onLoadDemoScenario)
            }

            if spans.isEmpty {
                Spacer()
                VStack(spacing: 8) {
                    Image(systemName: "text.alignleft")
                        .font(.system(size: 22, weight: .medium)).foregroundStyle(palette.inkTertiary)
                    Text(l("sel_rw.rail.empty_title"))
                        .plumeFont(PlumeTypography.callout).fontWeight(.semibold).foregroundStyle(palette.inkPrimary)
                    Text(l("sel_rw.rail.empty_subtitle"))
                        .plumeFont(PlumeTypography.caption).foregroundStyle(palette.inkSecondary)
                        .multilineTextAlignment(.center)
                    if isDemoActive, let firstDemo = ComposeSelectionRewriteEngine.demoScenarios(localeCode: localeCode).first,
                       let onLoadDemoScenario {
                        PlumeSubtlePillButton(
                            title: l("sel_rw.rail.load_demo"),
                            systemImage: "wand.and.stars",
                            prominentTint: palette.accentPrimary
                        ) {
                            onLoadDemoScenario(firstDemo)
                            reloadSpans(selectionRange: nil, adjustDefaults: true)
                        }
                    }
                }
                .frame(maxWidth: .infinity)
                .padding(.vertical, 18)
                Spacer()
            } else {
                ScrollView {
                    VStack(alignment: .leading, spacing: 7) {
                        ForEach(spans) { span in
                            spanRowCard(span)
                        }
                    }
                    .padding(.vertical, 2)
                }

                if let span = selectedSpan {
                    surroundingContextCard(span)
                }
            }
        }
        .padding(PlumeMetrics.space3)
    }

    private func demoScenarioChips(_ onLoadDemoScenario: @escaping (ComposeSelectionDemoScenario) -> Void) -> some View {
        let scenarios = ComposeSelectionRewriteEngine.demoScenarios(localeCode: localeCode)
        return VStack(alignment: .leading, spacing: 4) {
            ForEach(scenarios) { scenario in
                Button {
                    onLoadDemoScenario(scenario)
                    reloadSpans(selectionRange: nil, adjustDefaults: true)
                    statusBanner = l("sel_rw.toast.loaded_demo")
                } label: {
                    HStack(spacing: 5) {
                        Image(systemName: "wand.and.stars").font(.system(size: 9.5, weight: .semibold))
                        Text(scenario.title).plumeFont(PlumeTypography.timestamp).fontWeight(.medium).lineLimit(1)
                        Spacer()
                    }
                    .foregroundStyle(palette.accentPrimary)
                    .padding(.horizontal, 8).padding(.vertical, 5)
                    .background(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm).fill(palette.accentPrimarySoft))
                }
                .buttonStyle(PlumePressButtonStyle())
            }
        }
    }

    private func spanRowCard(_ span: ComposeDraftSpan) -> some View {
        let isSelected = selectedSpan?.id == span.id
        return Button {
            PlumeMotion.perform(PlumeMotion.snappy, reduceMotion: reduceMotion) {
                selectedSpanId = span.id
                let resolvedTarget = ComposeSelectionRewriteEngine.resolveDefaultTargetLanguage(
                    selectedSpan: span,
                    suggested: store.composeState.suggestedTranslateLanguage,
                    uiLocaleCode: localeCode
                )
                targetLanguage = resolvedTarget
                activeAction = ComposeSelectionRewriteEngine.resolveDefaultAction(for: span, targetLanguage: resolvedTarget)
                snapshot = ComposeSelectionStreamSnapshot()
            }
        } label: {
            VStack(alignment: .leading, spacing: 5) {
                HStack(spacing: 5) {
                    Text(span.badgeLabel(localeCode: localeCode))
                        .plumeFont(PlumeTypography.keycap)
                        .fontWeight(.semibold)
                        .foregroundStyle(span.isActiveSelection ? palette.inkOnAccent : palette.accentAi)
                        .padding(.horizontal, 6).padding(.vertical, 2)
                        .background(
                            Capsule().fill(span.isActiveSelection ? palette.accentAi : palette.accentAiSoft)
                        )

                    Text(span.languageDisplayBadge(localeCode: localeCode))
                        .plumeFont(PlumeTypography.keycap)
                        .foregroundStyle(palette.inkSecondary)
                        .padding(.horizontal, 5).padding(.vertical, 2)
                        .background(Capsule().fill(palette.surfaceSubtle))

                    Spacer()

                    Text(lf("sel_rw.span.range_fmt", Int64(span.utf16Location), Int64(span.utf16Length)))
                        .font(.system(size: 9.5, design: .monospaced))
                        .foregroundStyle(palette.inkTertiary)
                }

                Text(span.previewText)
                    .plumeFont(PlumeTypography.caption)
                    .foregroundStyle(isSelected ? palette.inkPrimary : palette.inkSecondary)
                    .lineLimit(3)
                    .multilineTextAlignment(.leading)
                    .frame(maxWidth: .infinity, alignment: .leading)
            }
            .padding(9)
            .background(
                PlumeMetrics.roundedShape(PlumeMetrics.radiusSm)
                    .fill(isSelected ? palette.surfaceSelection : palette.surfaceCard)
            )
            .overlay(
                PlumeMetrics.roundedShape(PlumeMetrics.radiusSm)
                    .strokeBorder(isSelected ? palette.surfaceSelectionBorder : palette.borderSubtle, lineWidth: isSelected ? 1.5 : 1)
            )
        }
        .buttonStyle(PlumePressButtonStyle(pressedScale: 0.99))
    }

    private func surroundingContextCard(_ span: ComposeDraftSpan) -> some View {
        VStack(alignment: .leading, spacing: 5) {
            Text(l("sel_rw.rail.context_title"))
                .plumeFont(PlumeTypography.sectionHeader).foregroundStyle(palette.inkTertiary)
            if span.precedingContext.isEmpty && span.followingContext.isEmpty {
                Text(l("sel_rw.rail.context_none"))
                    .plumeFont(PlumeTypography.timestamp).foregroundStyle(palette.inkTertiary)
            } else {
                if !span.precedingContext.isEmpty {
                    Text("\(l("sel_rw.rail.context_prev")): \(span.precedingContext)")
                        .plumeFont(PlumeTypography.timestamp).foregroundStyle(palette.inkSecondary).lineLimit(2)
                }
                if !span.followingContext.isEmpty {
                    Text("\(l("sel_rw.rail.context_next")): \(span.followingContext)")
                        .plumeFont(PlumeTypography.timestamp).foregroundStyle(palette.inkSecondary).lineLimit(2)
                }
            }
        }
        .padding(8)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm).fill(palette.surfaceSubtle))
        .overlay(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm).strokeBorder(palette.borderSubtle, lineWidth: 1))
    }

    // MARK: - Right Workspace

    private var rightWorkspace: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: PlumeMetrics.space3) {
                if !canRunAiStream { aiNoticeBanner }

                controlsCard

                ComposeSelectionRewriteDiffView(
                    localeCode: localeCode,
                    selectedSpan: selectedSpan,
                    snapshot: snapshot,
                    parsedResult: parsedResult,
                    isStreaming: isStreaming,
                    isReasoningActive: isReasoningActive,
                    onStop: { stopActiveStream() },
                    onRetry: { startRewriteStream() }
                )
            }
            .padding(PlumeMetrics.space4)
        }
    }

    private var aiNoticeBanner: some View {
        PlumeGlassCard(
            cornerRadius: PlumeMetrics.radiusMd,
            padding: EdgeInsets(top: 10, leading: 12, bottom: 10, trailing: 12),
            elevation: .flat,
            accentBarColor: palette.accentWarning,
            tint: palette.accentWarning
        ) {
            HStack(spacing: 10) {
                Image(systemName: isCloudBlockedByPrivacy ? "lock.shield.fill" : "sparkles")
                    .font(.system(size: 14, weight: .semibold)).foregroundStyle(palette.accentWarning)
                VStack(alignment: .leading, spacing: 2) {
                    Text(l(isCloudBlockedByPrivacy ? "sel_rw.notice.privacy_title" : "sel_rw.notice.ai_disabled_title"))
                        .plumeFont(PlumeTypography.caption).fontWeight(.semibold).foregroundStyle(palette.inkPrimary)
                    Text(l(isCloudBlockedByPrivacy ? "sel_rw.notice.privacy_subtitle" : "sel_rw.notice.ai_disabled_subtitle"))
                        .plumeFont(PlumeTypography.timestamp).foregroundStyle(palette.inkSecondary)
                }
                Spacer()
                PlumeSubtlePillButton(title: l("sel_rw.action.open_ai_settings"), systemImage: "gearshape") {
                    store.selectedSettingsTab = .ai
                    dismiss()
                    openSettings()
                }
            }
        }
    }

    private var controlsCard: some View {
        PlumeGlassCard(
            cornerRadius: PlumeMetrics.radiusMd,
            padding: EdgeInsets(top: 11, leading: 12, bottom: 11, trailing: 12),
            elevation: .flat
        ) {
            VStack(alignment: .leading, spacing: PlumeMetrics.space2 + 2) {
                VStack(alignment: .leading, spacing: 5) {
                    Text(l("sel_rw.controls.action_label"))
                        .plumeFont(PlumeTypography.sectionHeader).foregroundStyle(palette.inkSecondary)
                    PlumeFlowLayout(horizontalSpacing: 6, verticalSpacing: 6) {
                        ForEach(ComposeSelectionRewriteAction.allCases) { action in
                            let selected = activeAction == action
                            Button {
                                activeAction = action
                            } label: {
                                HStack(spacing: 4.5) {
                                    Image(systemName: action.systemImage).font(.system(size: 10, weight: .semibold))
                                    Text(action.localizedTitle(localeCode: localeCode))
                                        .plumeFont(PlumeTypography.caption).fontWeight(selected ? .semibold : .medium)
                                }
                                .foregroundStyle(selected ? palette.inkOnAccent : palette.inkSecondary)
                                .padding(.horizontal, 9).padding(.vertical, 5)
                                .background(
                                    PlumeMetrics.roundedShape(PlumeMetrics.radiusPill)
                                        .fill(selected ? palette.accentAi : palette.surfaceSubtle)
                                )
                                .overlay(
                                    PlumeMetrics.roundedShape(PlumeMetrics.radiusPill)
                                        .strokeBorder(selected ? Color.clear : palette.borderSubtle, lineWidth: 1)
                                )
                            }
                            .buttonStyle(PlumePressButtonStyle())
                            .help(action.localizedSubtitle(localeCode: localeCode))
                        }
                    }
                }

                HStack(alignment: .bottom, spacing: PlumeMetrics.space3) {
                    VStack(alignment: .leading, spacing: 4) {
                        Text(l("sel_rw.controls.target_lang"))
                            .plumeFont(PlumeTypography.sectionHeader).foregroundStyle(palette.inkSecondary)
                        Picker("", selection: $targetLanguage) {
                            ForEach(TranslationTargetLanguage.allCases) { lang in
                                Text(lang.nativeName).tag(lang)
                            }
                        }
                        .labelsHidden().pickerStyle(.menu).frame(width: 138, alignment: .leading)
                    }

                    VStack(alignment: .leading, spacing: 4) {
                        Text(l("sel_rw.controls.instruction_label"))
                            .plumeFont(PlumeTypography.sectionHeader).foregroundStyle(palette.inkSecondary)
                        TextField(l("sel_rw.controls.instruction_placeholder"), text: $customInstruction)
                            .textFieldStyle(.plain)
                            .plumeFont(PlumeTypography.callout).foregroundStyle(palette.inkPrimary)
                            .padding(.horizontal, 9).padding(.vertical, 5.5)
                            .background(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm).fill(palette.surfaceCard))
                            .overlay(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm).strokeBorder(palette.borderSubtle, lineWidth: 1))
                    }

                    PlumeSubtlePillButton(
                        title: snapshot.hasContent ? l("sel_rw.controls.restream") : l("sel_rw.controls.stream"),
                        systemImage: "sparkles",
                        prominentTint: palette.accentAi,
                        horizontalPadding: 13,
                        isLoading: isStreaming,
                        isDisabled: !canRunAiStream || selectedSpan == nil,
                        action: { startRewriteStream() }
                    )
                }
            }
        }
    }

    // MARK: - Footer

    private var footerContent: some View {
        HStack(spacing: PlumeMetrics.space2) {
            if let statusBanner {
                HStack(spacing: 5) {
                    Image(systemName: "checkmark.circle.fill").font(.system(size: 11.5)).foregroundStyle(palette.accentSuccess)
                    Text(statusBanner).plumeFont(PlumeTypography.caption).foregroundStyle(palette.inkSecondary)
                        .lineLimit(1)
                }
            }
            if hasUndoSnapshot {
                PlumeSubtlePillButton(title: l("sel_rw.footer.undo_replace"), systemImage: "arrow.uturn.backward") {
                    onUndoLastReplace()
                    reloadSpans(selectionRange: nil, adjustDefaults: false)
                    statusBanner = l("sel_rw.status.undone")
                }
            }
            Spacer()
            if let result = parsedResult {
                PlumeSubtlePillButton(
                    title: copiedFlag ? l("sel_rw.stream.copied") : l("sel_rw.footer.copy_rewrite"),
                    systemImage: copiedFlag ? "checkmark" : "doc.on.doc"
                ) {
                    NSPasteboard.general.clearContents()
                    NSPasteboard.general.setString(result.rewrittenText, forType: .string)
                    copiedFlag = true
                    Task { @MainActor in
                        try? await Task.sleep(for: .milliseconds(1400))
                        copiedFlag = false
                    }
                }
            }

            Button(l("sel_rw.footer.replace_span")) {
                guard let span = selectedSpan, let result = parsedResult else { return }
                if onApplyReplacement(span, result.rewrittenText) {
                    reloadSpans(selectionRange: nil, adjustDefaults: false)
                    statusBanner = l("sel_rw.status.replaced")
                } else {
                    statusBanner = l("sel_rw.status.replace_mismatch")
                }
            }
            .buttonStyle(SettingsActionButtonStyle(variant: .primary, compact: true))
            .disabled(isStreaming || parsedResult == nil || selectedSpan == nil)
            .focusEffectDisabled()

            Button(l("sel_rw.sheet.done")) { dismiss() }
                .buttonStyle(SettingsActionButtonStyle(variant: .secondary, compact: true))
                .focusEffectDisabled()
        }
    }

    // MARK: - Span Loading & Streaming Ownership

    private func reloadSpans(selectionRange: NSRange?, adjustDefaults: Bool) {
        let split = ComposeSignatureHelper.splitBodyAndSignature(
            store.composeState.body,
            signature: store.activeComposeSignature
        )
        let extracted = ComposeSelectionRewriteEngine.extractSpans(
            from: split.editableBody,
            activeSelectionRange: selectionRange
        )
        spans = extracted
        if let first = extracted.first {
            if !extracted.contains(where: { $0.id == selectedSpanId }) || selectionRange != nil {
                selectedSpanId = first.id
            }
        } else {
            selectedSpanId = ""
        }
        if adjustDefaults {
            let active = selectedSpan
            let resolvedLang = ComposeSelectionRewriteEngine.resolveDefaultTargetLanguage(
                selectedSpan: active,
                suggested: store.composeState.suggestedTranslateLanguage,
                uiLocaleCode: localeCode
            )
            targetLanguage = resolvedLang
            activeAction = ComposeSelectionRewriteEngine.resolveDefaultAction(for: active, targetLanguage: resolvedLang)
        }
    }

    private func startRewriteStream() {
        guard let span = selectedSpan else { return }
        stopActiveStream()
        snapshot = ComposeSelectionStreamSnapshot()
        isStreaming = true
        isReasoningActive = true
        statusBanner = nil

        if isDemoActive && (!isAiEnabled || isCloudBlockedByPrivacy) {
            runDemoStream(for: span)
            return
        }

        let glossaryEntries = TranslationGlossaryStore.shared.enabledEntries
        let prompts = ComposeSelectionRewriteEngine.buildStreamPrompts(
            span: span,
            action: activeAction,
            targetLanguage: targetLanguage,
            customInstruction: customInstruction,
            uiLocaleCode: localeCode,
            glossaryEntries: glossaryEntries
        )
        awaitingStreamOwnership = true
        ownedStreamId = nil
        let client = store.client
        let glossaryParams = TranslationGlossaryStore.shared.rpcGlossaryParams
        let outputLang = targetLanguage.aiLanguageCode

        Task { @MainActor in
            let started = await hub.start(
                client: client,
                prompt: prompts.prompt,
                system: prompts.system,
                scenario: .compose,
                outputLanguage: outputLang,
                glossary: glossaryParams.isEmpty ? nil : glossaryParams,
                injectStoredGlossary: true
            )
            if !started {
                awaitingStreamOwnership = false
                if ownedStreamId == nil {
                    isStreaming = false
                    isReasoningActive = false
                    snapshot.errorMessage = hub.errorMessage
                }
            }
        }
    }

    private func runDemoStream(for span: ComposeDraftSpan) {
        let reasoningSteps = ComposeSelectionRewriteEngine.demoReasoningSteps(
            span: span,
            action: activeAction,
            targetLanguage: targetLanguage,
            localeCode: localeCode
        )
        let fullOutput = ComposeSelectionRewriteEngine.demoStreamOutput(
            span: span,
            action: activeAction,
            targetLanguage: targetLanguage,
            customInstruction: customInstruction,
            uiLocaleCode: localeCode
        )
        let glossaryCount = TranslationGlossaryStore.shared.enabledCount
        snapshot.isDemo = true
        snapshot.glossaryInjectedCount = glossaryCount

        demoStreamTask = Task { @MainActor in
            let start = Date()
            for (idx, step) in reasoningSteps.enumerated() {
                try? await Task.sleep(for: .milliseconds(135))
                guard !Task.isCancelled else { return }
                let elapsed = max(1, Int(Date().timeIntervalSince(start) * 1000))
                if snapshot.ttftMs == nil { snapshot.ttftMs = max(44, elapsed) }
                snapshot.reasoningText += (idx == 0 ? "" : "\n") + step
                snapshot.elapsedMs = elapsed
                snapshot.charsPerSecond = Double(snapshot.reasoningText.count) / max(0.1, Double(elapsed) / 1000.0)
            }
            isReasoningActive = false
            for chunk in splitIntoChunks(fullOutput, chunkSize: 36) {
                try? await Task.sleep(for: .milliseconds(36))
                guard !Task.isCancelled else { return }
                let elapsed = max(1, Int(Date().timeIntervalSince(start) * 1000))
                snapshot.text.append(chunk)
                snapshot.elapsedMs = elapsed
                snapshot.charsPerSecond = Double(snapshot.text.count) / max(0.1, Double(elapsed) / 1000.0)
            }
            isStreaming = false
        }
    }

    private func stopActiveStream() {
        demoStreamTask?.cancel()
        demoStreamTask = nil
        if let sid = ownedStreamId, hub.activeStreamId == sid {
            let client = store.client
            Task { @MainActor in await hub.cancel(using: client) }
        }
        if isStreaming {
            snapshot.wasCanceled = true
            isStreaming = false
            isReasoningActive = false
        }
        ownedStreamId = nil
        awaitingStreamOwnership = false
    }

    private func handleHubActiveStreamChanged(_ newId: String?) {
        if awaitingStreamOwnership, let newId {
            ownedStreamId = newId
            awaitingStreamOwnership = false
            syncFromOwnedHubIfActive()
            return
        }
        if let owned = ownedStreamId, let newId, newId != owned {
            isStreaming = false
            isReasoningActive = false
            ownedStreamId = nil
            return
        }
        if ownedStreamId != nil && newId == nil {
            syncFromOwnedHubIfActive()
            ownedStreamId = nil
        }
    }

    private func syncFromOwnedHubIfActive() {
        guard let owned = ownedStreamId else { return }
        guard hub.activeStreamId == owned || hub.activeStreamId == nil else { return }
        snapshot.text = hub.streamedText
        snapshot.reasoningText = hub.reasoningText
        snapshot.ttftMs = hub.ttftMs
        snapshot.elapsedMs = hub.elapsedMs
        snapshot.charsPerSecond = hub.charsPerSecond
        snapshot.glossaryInjectedCount = hub.glossaryInjectedCount
        snapshot.isDemo = hub.isDemoStream
        snapshot.wasCanceled = hub.wasCanceled
        snapshot.errorMessage = hub.errorMessage
        isStreaming = hub.isStreaming
        isReasoningActive = hub.isReasoningActive
    }

    private func cleanupOnDisappear() {
        demoStreamTask?.cancel()
        demoStreamTask = nil
        if let sid = ownedStreamId, hub.activeStreamId == sid, hub.isStreaming {
            let client = store.client
            Task { @MainActor in await AiCompleteStreamHub.shared.cancel(using: client) }
        }
        ownedStreamId = nil
        awaitingStreamOwnership = false
    }

    private func splitIntoChunks(_ text: String, chunkSize: Int) -> [String] {
        guard !text.isEmpty, chunkSize > 0 else { return [] }
        var chunks: [String] = []
        var idx = text.startIndex
        while idx < text.endIndex {
            let next = text.index(idx, offsetBy: chunkSize, limitedBy: text.endIndex) ?? text.endIndex
            chunks.append(String(text[idx..<next]))
            idx = next
        }
        return chunks
    }
}
