#if canImport(AppKit)
import AppKit
#endif
import PlumeAppCore
import PlumeClient
import PlumeModels
import PlumeTriageKit
import SwiftUI

package enum WorkspaceSpaceAiSheetTab: String, CaseIterable, Identifiable, Sendable {
    case architect
    case brief

    package var id: String { rawValue }

    package func localizedTitle(localeCode: String) -> String {
        WorkspaceSpaceAiL10n.string("spaces_ai.sheet.tab.\(rawValue)", localeCode: localeCode)
    }
}

/// 780×590 Atelier Studio Sheet for Natural-Language Workspace Space Compilation,
/// Cross-Space Portfolio Audit, and Bilingual Markdown Handover Brief generation.
package struct WorkspaceSpaceAiArchitectSheetView: View {
    @Bindable package var store: AppStore
    package let spaces: [WorkspaceSpace]
    package let policiesBySpaceId: [String: WorkspaceSpaceLanguagePolicy]
    package let auditReport: WorkspaceSpaceAuditReport
    package let rollupItems: [AccountUnreadRollupItem]
    package let localeCode: String
    package let isDemoActive: Bool
    package let onApplyBlueprint: (WorkspaceSpaceAiBlueprint) -> Void
    package let onApplyAuditFix: (WorkspaceSpaceAuditFinding) -> Void
    package let onOpenAiSettings: () -> Void

    @Environment(\.dismiss) private var dismiss
    @Environment(\.plumePalette) private var palette
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    @State private var activeTab: WorkspaceSpaceAiSheetTab = .architect
    @State private var promptText: String = ""
    @State private var targetLanguage: TranslationTargetLanguage
    @State private var showBackTranslation: Bool = true
    @State private var showThinkingTrace: Bool = false

    @State private var blueprint: WorkspaceSpaceAiBlueprint? = nil
    @State private var isCompiling: Bool = false
    @State private var streamingPreviewText: String = ""
    @State private var compileError: String? = nil

    @State private var handoverBrief: WorkspaceSpaceHandoverBrief? = nil
    @State private var briefLanguage: TranslationTargetLanguage
    @State private var isGeneratingBrief: Bool = false
    @State private var briefStreamingPreview: String = ""
    @State private var showBriefThinking: Bool = false
    @State private var copiedBriefToast: Bool = false

    @State private var activeStreamId: String? = nil
    @State private var compileTask: Task<Void, Never>? = nil
    @State private var briefTask: Task<Void, Never>? = nil
    @State private var copyToastTask: Task<Void, Never>? = nil

    package init(
        store: AppStore,
        spaces: [WorkspaceSpace],
        policiesBySpaceId: [String: WorkspaceSpaceLanguagePolicy],
        auditReport: WorkspaceSpaceAuditReport,
        rollupItems: [AccountUnreadRollupItem],
        localeCode: String,
        isDemoActive: Bool,
        onApplyBlueprint: @escaping (WorkspaceSpaceAiBlueprint) -> Void,
        onApplyAuditFix: @escaping (WorkspaceSpaceAuditFinding) -> Void,
        onOpenAiSettings: @escaping () -> Void
    ) {
        self.store = store
        self.spaces = spaces
        self.policiesBySpaceId = policiesBySpaceId
        self.auditReport = auditReport
        self.rollupItems = rollupItems
        self.localeCode = localeCode
        self.isDemoActive = isDemoActive
        self.onApplyBlueprint = onApplyBlueprint
        self.onApplyAuditFix = onApplyAuditFix
        self.onOpenAiSettings = onOpenAiSettings

        let defaultLang: TranslationTargetLanguage = WorkspaceSpaceAiL10n.isChineseLocale(localeCode) ? .zhHans : .en
        _targetLanguage = State(initialValue: defaultLang)
        _briefLanguage = State(initialValue: defaultLang)
    }

    private func l(_ key: String) -> String { WorkspaceSpaceAiL10n.string(key, localeCode: localeCode) }
    private var accountsById: [String: AccountInfo] { Dictionary(uniqueKeysWithValues: store.accounts.map { ($0.id, $0) }) }

    package var body: some View {
        VStack(spacing: 0) {
            headerBar
            Rectangle().fill(palette.borderSubtle).frame(height: 1)
            modeToolbar
            Rectangle().fill(palette.borderSubtle).frame(height: 1)

            if activeTab == .architect {
                architectWorkbench
            } else {
                WorkspaceSpaceBriefWorkbenchView(
                    auditReport: auditReport,
                    handoverBrief: handoverBrief,
                    briefStreamingPreview: briefStreamingPreview,
                    isGeneratingBrief: isGeneratingBrief,
                    copiedBriefToast: copiedBriefToast,
                    localeCode: localeCode,
                    briefLanguage: $briefLanguage,
                    showBriefThinking: $showBriefThinking,
                    onApplyAuditFix: onApplyAuditFix,
                    onGenerateBrief: { triggerBriefGeneration(forceRefresh: true) },
                    onCopyBrief: { copyBriefMarkdown($0) }
                )
            }
        }
        .frame(width: 780, height: 590)
        .background(palette.canvasDetail)
        .onAppear {
            if promptText.isEmpty && isDemoActive {
                promptText = WorkspaceSpaceQuickTemplateKind.apacClientDesk.localizedPrompt(localeCode: localeCode)
                triggerCompile(forceRefresh: false)
            }
        }
        .onChange(of: briefLanguage) { _, _ in
            if activeTab == .brief { triggerBriefGeneration(forceRefresh: false) }
        }
        .onDisappear { cancelStreamingTasks(); copyToastTask?.cancel() }
    }

    // MARK: - Header & Mode Switcher

    private var headerBar: some View {
        HStack(spacing: PlumeMetrics.space3) {
            ZStack {
                PlumeMetrics.roundedShape(PlumeMetrics.radiusSm + 1).fill(palette.accentAiSoft)
                PlumeMetrics.roundedShape(PlumeMetrics.radiusSm + 1).strokeBorder(palette.accentAi.opacity(0.28), lineWidth: 1)
                Image(systemName: "wand.and.stars").font(.system(size: 13.5, weight: .semibold)).foregroundStyle(palette.accentAi)
            }
            .frame(width: 30, height: 30)

            VStack(alignment: .leading, spacing: 2) {
                HStack(spacing: 6) {
                    Text(l("spaces_ai.sheet.title")).plumeFont(PlumeTypography.cardTitle).foregroundStyle(palette.inkPrimary)
                    modeBadge
                }
                Text(l("spaces_ai.sheet.subtitle")).plumeFont(PlumeTypography.caption).foregroundStyle(palette.inkSecondary).lineLimit(1)
            }
            Spacer(minLength: PlumeMetrics.space2)

            Button(l("spaces_ai.sheet.close")) { dismiss() }
                .buttonStyle(SettingsActionButtonStyle(variant: .secondary, compact: true))
                .focusEffectDisabled().keyboardShortcut(.escape, modifiers: [])
        }
        .padding(.horizontal, PlumeMetrics.space4).padding(.vertical, PlumeMetrics.space3).background(palette.surfaceCard)
    }

    @ViewBuilder
    private var modeBadge: some View {
        if isDemoActive {
            pillBadge(l("spaces_ai.sheet.mode_demo"), fg: palette.accentWarning, bg: palette.accentWarningSoft)
        } else if store.settings.ai.enabled {
            pillBadge(l("spaces_ai.sheet.mode_live"), fg: palette.accentAi, bg: palette.accentAiSoft)
        } else {
            pillBadge(l("spaces_ai.sheet.mode_local"), fg: palette.inkSecondary, bg: palette.surfaceSubtle)
        }
    }

    private var modeToolbar: some View {
        HStack(spacing: PlumeMetrics.space2) {
            ForEach(WorkspaceSpaceAiSheetTab.allCases) { tab in
                let selected = activeTab == tab
                Button {
                    PlumeMotion.perform(PlumeMotion.snappy, reduceMotion: reduceMotion) { activeTab = tab }
                    if tab == .brief && handoverBrief == nil { triggerBriefGeneration(forceRefresh: false) }
                } label: {
                    Text(tab.localizedTitle(localeCode: localeCode))
                        .font(.system(size: 11.5, weight: selected ? .semibold : .medium))
                        .foregroundStyle(selected ? palette.accentAi : palette.inkSecondary)
                        .padding(.horizontal, 12).padding(.vertical, 5)
                        .background(Capsule().fill(selected ? palette.accentAiSoft : Color.clear))
                        .overlay(Capsule().strokeBorder(selected ? palette.accentAi.opacity(0.32) : Color.clear, lineWidth: 1))
                }
                .buttonStyle(PlumePressButtonStyle()).focusEffectDisabled()
            }
            Spacer()
            if (activeTab == .architect && blueprint?.fromCache == true) || (activeTab == .brief && handoverBrief?.fromCache == true) {
                pillBadge(l("spaces_ai.sheet.mode_cached"), fg: palette.accentPrimary, bg: palette.accentPrimarySoft)
            }
        }
        .padding(.horizontal, PlumeMetrics.space4).padding(.vertical, PlumeMetrics.space2).background(palette.canvasList)
    }

    // MARK: - Tab 1: NL Space Architect

    private var architectWorkbench: some View {
        HStack(spacing: 0) {
            architectLeftPane.frame(width: 292).background(palette.canvasList.opacity(0.6))
            Rectangle().fill(palette.borderSubtle).frame(width: 1)
            architectRightPane.frame(maxWidth: .infinity, maxHeight: .infinity)
        }
    }

    private var architectLeftPane: some View {
        let canCompile = !promptText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty && !isCompiling
        return ScrollView {
            VStack(alignment: .leading, spacing: PlumeMetrics.space3) {
                VStack(alignment: .leading, spacing: 6) {
                    Text(l("spaces_ai.arch.prompt_header")).plumeFont(PlumeTypography.sectionHeader).foregroundStyle(palette.inkSecondary)
                    ZStack(alignment: .topLeading) {
                        TextEditor(text: $promptText).plumeFont(PlumeTypography.callout).foregroundStyle(palette.inkPrimary)
                            .scrollContentBackground(.hidden).padding(PlumeMetrics.space2)
                        if promptText.isEmpty {
                            Text(l("spaces_ai.arch.prompt_placeholder")).plumeFont(PlumeTypography.caption).foregroundStyle(palette.inkTertiary)
                                .padding(.horizontal, PlumeMetrics.space2 + 4).padding(.vertical, PlumeMetrics.space2 + 2).allowsHitTesting(false)
                        }
                    }
                    .frame(height: 126)
                    .background(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm).fill(palette.surfaceCard))
                    .overlay(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm).strokeBorder(palette.borderSubtle, lineWidth: 1))
                }

                VStack(alignment: .leading, spacing: 6) {
                    Text(l("spaces_ai.arch.templates_header")).plumeFont(PlumeTypography.sectionHeader).foregroundStyle(palette.inkSecondary)
                    PlumeFlowLayout(horizontalSpacing: 6, verticalSpacing: 6) {
                        ForEach(WorkspaceSpaceQuickTemplateKind.allCases) { template in
                            Button { promptText = template.localizedPrompt(localeCode: localeCode) } label: {
                                Label(template.localizedTitle(localeCode: localeCode), systemImage: template.iconName).plumeFont(PlumeTypography.caption)
                            }
                            .buttonStyle(SettingsActionButtonStyle(variant: .secondary, compact: true)).focusEffectDisabled()
                        }
                    }
                }

                HStack(spacing: PlumeMetrics.space2) {
                    Text(l("spaces_ai.arch.target_lang")).plumeFont(PlumeTypography.caption).foregroundStyle(palette.inkSecondary)
                    Spacer()
                    Picker("", selection: $targetLanguage) {
                        ForEach(TranslationTargetLanguage.allCases) { Text($0.nativeName).tag($0) }
                    }.labelsHidden().pickerStyle(.menu).controlSize(.small)
                }

                Button { triggerCompile(forceRefresh: blueprint != nil) } label: {
                    HStack(spacing: 6) {
                        if isCompiling {
                            ProgressView().controlSize(.mini).scaleEffect(0.75)
                            Text(l("spaces_ai.arch.compiling"))
                        } else {
                            Image(systemName: "sparkles").font(.system(size: 11.5, weight: .semibold))
                            Text(l(blueprint == nil ? "spaces_ai.arch.compile_btn" : "spaces_ai.arch.refresh_btn"))
                        }
                    }
                    .frame(maxWidth: .infinity)
                }
                .buttonStyle(SettingsActionButtonStyle(variant: .primary)).focusEffectDisabled().disabled(!canCompile)

                if !isDemoActive && !store.settings.ai.enabled {
                    let shape = PlumeMetrics.roundedShape(PlumeMetrics.radiusSm)
                    VStack(alignment: .leading, spacing: 6) {
                        Text(l("spaces_ai.sheet.ai_disabled_note")).plumeFont(PlumeTypography.timestamp).foregroundStyle(palette.inkSecondary).fixedSize(horizontal: false, vertical: true)
                        Button(l("spaces_ai.sheet.open_ai_settings"), action: onOpenAiSettings)
                            .buttonStyle(SettingsActionButtonStyle(variant: .secondary, compact: true)).focusEffectDisabled()
                    }
                    .padding(PlumeMetrics.space2).background(shape.fill(palette.accentAiSoft)).overlay(shape.strokeBorder(palette.accentAi.opacity(0.24), lineWidth: 1))
                }

                if let compileError {
                    Text(compileError).plumeFont(PlumeTypography.timestamp).foregroundStyle(palette.accentDanger).fixedSize(horizontal: false, vertical: true)
                }
            }
            .padding(PlumeMetrics.space3)
        }
    }

    private var architectRightPane: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: PlumeMetrics.space3) {
                if isCompiling {
                    let shape = PlumeMetrics.roundedShape(PlumeMetrics.radiusSm)
                    VStack(alignment: .leading, spacing: 6) {
                        HStack(spacing: 6) {
                            ProgressView().controlSize(.mini)
                            Text(l("spaces_ai.arch.streaming_live")).plumeFont(PlumeTypography.caption).fontWeight(.semibold).foregroundStyle(palette.accentAi)
                        }
                        if !streamingPreviewText.isEmpty {
                            Text(streamingPreviewText).font(.system(size: 11, design: .monospaced)).foregroundStyle(palette.inkSecondary).lineLimit(5)
                        }
                    }
                    .padding(PlumeMetrics.space2 + 2).background(shape.fill(palette.accentAiSoft.opacity(0.5))).overlay(shape.strokeBorder(palette.accentAi.opacity(0.26), lineWidth: 1))
                }

                if let blueprint {
                    blueprintPreviewCard(blueprint)
                    rationaleCard(blueprint)
                    if let trace = blueprint.reasoningTrace, !trace.isEmpty {
                        DisclosureGroup(isExpanded: $showThinkingTrace) {
                            Text(trace).font(.system(size: 11, design: .monospaced)).foregroundStyle(palette.inkSecondary).textSelection(.enabled).frame(maxWidth: .infinity, alignment: .leading).padding(.top, 4)
                        } label: {
                            Label(l("spaces_ai.arch.thinking_toggle"), systemImage: "brain.head.profile").plumeFont(PlumeTypography.caption).foregroundStyle(palette.inkSecondary)
                        }
                        .padding(PlumeMetrics.space2 + 2).background(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm).fill(palette.surfaceSubtle))
                    }
                } else if !isCompiling {
                    VStack(spacing: PlumeMetrics.space2) {
                        Spacer(minLength: 80)
                        Image(systemName: "rectangle.3.group.bubble.left").font(.system(size: 28, weight: .medium)).foregroundStyle(palette.inkTertiary)
                        Text(l("spaces_ai.arch.empty_hint")).plumeFont(PlumeTypography.callout).foregroundStyle(palette.inkSecondary).multilineTextAlignment(.center).frame(maxWidth: 340)
                        Spacer()
                    }
                    .frame(maxWidth: .infinity)
                }
            }
            .padding(PlumeMetrics.space4)
        }
    }

    private func blueprintPreviewCard(_ bp: WorkspaceSpaceAiBlueprint) -> some View {
        let accent = workspaceSpaceAccentColor(bp.colorHex)
        let shape = PlumeMetrics.roundedShape(PlumeMetrics.radiusMd)
        return VStack(alignment: .leading, spacing: PlumeMetrics.space3) {
            HStack {
                Text(l("spaces_ai.arch.preview_header")).plumeFont(PlumeTypography.sectionHeader).foregroundStyle(palette.inkSecondary)
                Spacer()
                pillBadge(l(bp.focusQuietHint ? "spaces_ai.arch.quiet_on" : "spaces_ai.arch.quiet_off"),
                          fg: bp.focusQuietHint ? palette.accentSuccess : palette.inkSecondary,
                          bg: bp.focusQuietHint ? palette.accentSuccessSoft : palette.surfaceSubtle)
            }

            HStack(spacing: PlumeMetrics.space3) {
                ZStack {
                    PlumeMetrics.roundedShape(PlumeMetrics.radiusSm + 2).fill(accent.opacity(palette.isDark ? 0.24 : 0.14))
                    Image(systemName: bp.iconName).font(.system(size: 16, weight: .semibold)).foregroundStyle(accent)
                }
                .frame(width: 36, height: 36)

                VStack(alignment: .leading, spacing: 2) {
                    Text(bp.preferredSpaceName(for: localeCode)).plumeFont(PlumeTypography.cardTitle).foregroundStyle(palette.inkPrimary)
                    Text(WorkspaceSpaceAiL10n.format("spaces_ai.arch.bilingual_names", localeCode: localeCode, bp.nameEn, bp.nameZh))
                        .plumeFont(PlumeTypography.caption).foregroundStyle(palette.inkSecondary)
                }
                Spacer()
            }

            VStack(alignment: .leading, spacing: 6) {
                Text(WorkspaceSpaceAiL10n.format("spaces_ai.arch.matched_accounts", localeCode: localeCode, Int64(bp.matchedAccountIds.count)))
                    .plumeFont(PlumeTypography.caption).fontWeight(.semibold).foregroundStyle(palette.inkSecondary)
                if bp.matchedAccountIds.isEmpty {
                    Text(l("spaces_ai.arch.no_matched_accounts")).plumeFont(PlumeTypography.caption).foregroundStyle(palette.inkTertiary)
                } else {
                    PlumeFlowLayout(horizontalSpacing: 6, verticalSpacing: 6) {
                        ForEach(bp.matchedAccountIds, id: \.self) { id in
                            if let acc = accountsById[id] {
                                HStack(spacing: 4) {
                                    PlumeAccountIconBadge(account: acc, presets: store.presets, size: 16, quiet: true)
                                    Text(acc.email.address).plumeFont(PlumeTypography.caption).foregroundStyle(palette.inkPrimary)
                                }
                                .padding(.horizontal, 8).padding(.vertical, 4)
                                .background(Capsule().fill(palette.surfaceSubtle)).overlay(Capsule().strokeBorder(palette.borderSubtle, lineWidth: 1))
                            }
                        }
                    }
                }
                if !bp.unmatchedAccountHints.isEmpty {
                    Text(WorkspaceSpaceAiL10n.format("spaces_ai.arch.unmatched_hints", localeCode: localeCode, bp.unmatchedAccountHints.joined(separator: ", ")))
                        .plumeFont(PlumeTypography.timestamp).foregroundStyle(palette.accentWarning).fixedSize(horizontal: false, vertical: true)
                }
            }

            PlumeFlowLayout(horizontalSpacing: 6, verticalSpacing: 6) {
                pillBadge(
                    WorkspaceSpaceAiL10n.format("spaces_ai.arch.policy_summary", localeCode: localeCode,
                                               bp.policy.localizedTargetLanguageName(localeCode: localeCode),
                                               bp.policy.preferredReplyTone.localizedTitle(localeCode: localeCode),
                                               bp.policy.localizedGlossaryTag(localeCode: localeCode)),
                    fg: palette.accentAi, bg: palette.accentAiSoft
                )
                pillBadge(l(bp.policy.autoTranslateListPreviews ? "spaces_ai.arch.auto_preview_on" : "spaces_ai.arch.auto_preview_off"),
                          fg: palette.inkPrimary, bg: palette.surfaceSubtle)
            }

            if let sig = bp.defaultSignatureHint, !sig.isEmpty {
                Text(sig).plumeFont(PlumeTypography.caption).foregroundStyle(palette.inkSecondary).fixedSize(horizontal: false, vertical: true)
            }

            HStack {
                Spacer()
                Button { onApplyBlueprint(bp) } label: {
                    Label(l("spaces_ai.arch.apply_btn"), systemImage: "checkmark.circle.fill")
                }
                .buttonStyle(SettingsActionButtonStyle(variant: .primary)).focusEffectDisabled()
            }
        }
        .padding(PlumeMetrics.space3).background(shape.fill(palette.surfaceCard)).overlay(shape.strokeBorder(accent.opacity(0.35), lineWidth: 1))
    }

    private func rationaleCard(_ bp: WorkspaceSpaceAiBlueprint) -> some View {
        let shape = PlumeMetrics.roundedShape(PlumeMetrics.radiusMd)
        return VStack(alignment: .leading, spacing: PlumeMetrics.space2) {
            HStack {
                Text(l("spaces_ai.arch.rationale_header")).plumeFont(PlumeTypography.sectionHeader).foregroundStyle(palette.inkSecondary)
                Spacer()
                Toggle(l("spaces_ai.arch.show_back_translation"), isOn: $showBackTranslation).toggleStyle(.checkbox).plumeFont(PlumeTypography.timestamp)
            }
            Text(bp.rationaleTarget).plumeFont(PlumeTypography.callout).foregroundStyle(palette.inkPrimary).fixedSize(horizontal: false, vertical: true)
            if showBackTranslation {
                Rectangle().fill(palette.borderSubtle).frame(height: 1)
                Text(bp.rationaleBackTranslation).plumeFont(PlumeTypography.caption).foregroundStyle(palette.inkSecondary).fixedSize(horizontal: false, vertical: true)
            }
        }
        .padding(PlumeMetrics.space3).background(shape.fill(palette.surfaceCard)).overlay(shape.strokeBorder(palette.borderSubtle, lineWidth: 1))
    }

    private func pillBadge(_ text: String, fg: Color, bg: Color) -> some View {
        Text(text).font(.system(size: 10, weight: .semibold)).foregroundStyle(fg)
            .padding(.horizontal, 7).padding(.vertical, 2).background(Capsule().fill(bg)).fixedSize(horizontal: true, vertical: false)
    }

    // MARK: - Streaming, Caching & Fallback Execution

    private func triggerCompile(forceRefresh: Bool) {
        compileTask?.cancel()
        compileTask = Task { await runBlueprintCompilation(forceRefresh: forceRefresh) }
    }

    private func runBlueprintCompilation(forceRefresh: Bool) async {
        compileError = nil
        let prompt = promptText.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !prompt.isEmpty else { return }

        let cacheKey = WorkspaceSpaceAiEngine.blueprintCacheKey(prompt: prompt, accounts: store.accounts, outputLanguage: targetLanguage, localeCode: localeCode)
        if !forceRefresh,
           let cachedJson = try? await store.client.getTranslationCache(key: cacheKey),
           var cached = WorkspaceSpaceAiEngine.decodeCache(WorkspaceSpaceAiBlueprint.self, from: cachedJson) {
            cached.fromCache = true; blueprint = cached; return
        }
        guard !Task.isCancelled else { return }

        if isDemoActive || !store.settings.ai.enabled {
            let fallback = WorkspaceSpaceAiEngine.buildFallbackBlueprint(
                userPrompt: prompt, accounts: store.accounts, existingSpaces: spaces,
                outputLanguage: targetLanguage, localeCode: localeCode, isDemoFallback: isDemoActive
            )
            blueprint = fallback
            if let encoded = WorkspaceSpaceAiEngine.encodeCache(fallback) {
                try? await store.client.setTranslationCache(key: cacheKey, contentJson: encoded)
            }
            return
        }

        isCompiling = true; streamingPreviewText = ""
        defer { isCompiling = false }
        let instruction = WorkspaceSpaceAiEngine.buildBlueprintPrompt(
            userPrompt: prompt, accounts: store.accounts, existingSpaces: spaces, outputLanguage: targetLanguage, localeCode: localeCode
        )

        do {
            let raw = try await runAiPolishStream(subject: "Plume Workspace Space Blueprint", body: instruction) { streamingPreviewText = $0 }
            guard !Task.isCancelled else { return }
            if let parsed = WorkspaceSpaceAiEngine.parseBlueprintResponse(raw: raw, accounts: store.accounts, outputLanguage: targetLanguage, localeCode: localeCode) {
                blueprint = parsed
                if let encoded = WorkspaceSpaceAiEngine.encodeCache(parsed) {
                    try? await store.client.setTranslationCache(key: cacheKey, contentJson: encoded)
                }
                return
            }
        } catch {
            guard !Task.isCancelled else { return }
            compileError = error.localizedDescription
        }

        blueprint = WorkspaceSpaceAiEngine.buildFallbackBlueprint(
            userPrompt: prompt, accounts: store.accounts, existingSpaces: spaces,
            outputLanguage: targetLanguage, localeCode: localeCode, isDemoFallback: false
        )
    }

    private func triggerBriefGeneration(forceRefresh: Bool) {
        briefTask?.cancel()
        briefTask = Task { await runBriefGeneration(forceRefresh: forceRefresh) }
    }

    private func runBriefGeneration(forceRefresh: Bool) async {
        let cacheKey = WorkspaceSpaceAiEngine.briefCacheKey(spaces: spaces, accounts: store.accounts, policies: policiesBySpaceId, targetLanguage: briefLanguage, localeCode: localeCode)
        if !forceRefresh,
           let cachedJson = try? await store.client.getTranslationCache(key: cacheKey),
           var cached = WorkspaceSpaceAiEngine.decodeCache(WorkspaceSpaceHandoverBrief.self, from: cachedJson) {
            cached.fromCache = true; handoverBrief = cached; return
        }
        guard !Task.isCancelled else { return }

        if isDemoActive || !store.settings.ai.enabled {
            let fallback = WorkspaceSpaceAiEngine.buildFallbackHandoverBrief(
                spaces: spaces, accounts: store.accounts, rollups: rollupItems,
                policies: policiesBySpaceId, targetLanguage: briefLanguage, localeCode: localeCode, isDemoFallback: isDemoActive
            )
            handoverBrief = fallback
            if let encoded = WorkspaceSpaceAiEngine.encodeCache(fallback) {
                try? await store.client.setTranslationCache(key: cacheKey, contentJson: encoded)
            }
            return
        }

        isGeneratingBrief = true; briefStreamingPreview = ""
        defer { isGeneratingBrief = false }
        let prompt = WorkspaceSpaceAiEngine.buildHandoverBriefPrompt(
            spaces: spaces, accounts: store.accounts, rollups: rollupItems,
            policies: policiesBySpaceId, targetLanguage: briefLanguage, localeCode: localeCode
        )

        do {
            let raw = try await runAiPolishStream(subject: "Plume Workspace Bilingual Handover Brief", body: prompt) { briefStreamingPreview = $0 }
            guard !Task.isCancelled else { return }
            let parsed = WorkspaceSpaceAiEngine.parseHandoverBriefResponse(
                raw: raw, spaces: spaces, accounts: store.accounts, rollups: rollupItems,
                policies: policiesBySpaceId, targetLanguage: briefLanguage, localeCode: localeCode
            )
            handoverBrief = parsed
            if let encoded = WorkspaceSpaceAiEngine.encodeCache(parsed) {
                try? await store.client.setTranslationCache(key: cacheKey, contentJson: encoded)
            }
            return
        } catch {
            guard !Task.isCancelled else { return }
        }

        handoverBrief = WorkspaceSpaceAiEngine.buildFallbackHandoverBrief(
            spaces: spaces, accounts: store.accounts, rollups: rollupItems,
            policies: policiesBySpaceId, targetLanguage: briefLanguage, localeCode: localeCode, isDemoFallback: false
        )
    }

    private func runAiPolishStream(subject: String, body: String, onDelta: @escaping @MainActor (String) -> Void) async throws -> String {
        let streamId = UUID().uuidString
        activeStreamId = streamId
        let events = await store.client.subscribeEvents()

        let streamTask = Task { @MainActor () throws -> String in
            var rawBuffer = ""
            for await event in events {
                if Task.isCancelled { throw CancellationError() }
                switch event {
                case .aiStreamDelta(let sid, _, let kind, let delta) where sid == streamId && kind == "polish_text":
                    rawBuffer.append(delta); onDelta(rawBuffer)
                case .aiStreamCompleted(let sid, _, let kind, _, let draftResult) where sid == streamId && kind == "polish_text":
                    return !rawBuffer.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ? rawBuffer : (draftResult?.body ?? "")
                case .aiStreamError(let sid, _, let kind, let err, let canceled) where sid == streamId && kind == "polish_text":
                    if canceled { throw CancellationError() }
                    throw NSError(domain: "WorkspaceSpaceAi", code: 1, userInfo: [NSLocalizedDescriptionKey: err])
                default: break
                }
            }
            return rawBuffer
        }

        do {
            let res = try await store.client.aiPolishTextStream(subject: subject, body: body, style: .professional, includeSubject: false, streamId: streamId)
            if res.streamId != streamId { activeStreamId = res.streamId }
            let result = try await streamTask.value
            activeStreamId = nil
            return result
        } catch {
            streamTask.cancel(); activeStreamId = nil; throw error
        }
    }

    private func cancelStreamingTasks() {
        compileTask?.cancel(); compileTask = nil
        briefTask?.cancel(); briefTask = nil
        if let sid = activeStreamId {
            activeStreamId = nil
            Task { [client = store.client] in _ = try? await client.aiCancelStream(streamId: sid) }
        }
    }

    private func copyBriefMarkdown(_ brief: WorkspaceSpaceHandoverBrief) {
        let combined = "\(brief.briefTargetMarkdown)\n\n---\n\n\(brief.briefBackTranslationMarkdown)"
        #if canImport(AppKit)
        NSPasteboard.general.clearContents()
        NSPasteboard.general.setString(combined, forType: .string)
        #endif
        copiedBriefToast = true
        copyToastTask?.cancel()
        copyToastTask = Task {
            try? await Task.sleep(for: .seconds(2.5))
            guard !Task.isCancelled else { return }
            copiedBriefToast = false
        }
    }
}
