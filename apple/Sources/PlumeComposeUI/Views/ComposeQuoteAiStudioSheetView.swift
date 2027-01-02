import AppKit
import PlumeAppCore
import PlumeClient
import PlumeComposeKit
import PlumeModels
import SwiftUI

/// Plume Atelier 820x620 modal studio for AI bilingual quoted-thread condensation,
/// Fact Guard verification, Back-Translation audit, and boundary-safe replacement.
package struct ComposeQuoteAiStudioSheetView: View {
    @Bindable package var store: AppStore
    @Binding package var selectedMode: ComposeQuoteAiMode
    package let isDemoActive: Bool
    package let canUndo: Bool
    package let onApplyReplacement: (String) -> Void
    package let onUndo: () -> Void
    package let onLoadDemoMultilingual: () -> Void

    @Environment(\.dismiss) private var dismiss
    @Environment(\.openSettings) private var openSettings
    @Environment(\.plumePalette) private var palette
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    @State private var targetLanguage: TranslationTargetLanguage
    @State private var result: ComposeQuoteAiResult? = nil
    @State private var editedHeadline: String = ""
    @State private var editedCondensedBlock: String = ""
    @State private var editedParallelBlock: String = ""
    @State private var editedLegalNote: String = ""
    @State private var includeParallelOnApply: Bool = true
    @State private var includeLegalOnApply: Bool = true
    @State private var backTranslationText: String? = nil
    @State private var showOriginalTail: Bool = false
    @State private var isLoading: Bool = false
    @State private var isBackTranslating: Bool = false
    @State private var errorMessage: String? = nil
    @State private var copiedFeedback: Bool = false
    @State private var generationTask: Task<Void, Never>? = nil
    @State private var copyTask: Task<Void, Never>? = nil

    package init(
        store: AppStore,
        selectedMode: Binding<ComposeQuoteAiMode>,
        isDemoActive: Bool,
        canUndo: Bool,
        onApplyReplacement: @escaping (String) -> Void,
        onUndo: @escaping () -> Void,
        onLoadDemoMultilingual: @escaping () -> Void
    ) {
        self.store = store
        self._selectedMode = selectedMode
        self.isDemoActive = isDemoActive
        self.canUndo = canUndo
        self.onApplyReplacement = onApplyReplacement
        self.onUndo = onUndo
        self.onLoadDemoMultilingual = onLoadDemoMultilingual

        let suggested = store.composeState.suggestedTranslateLanguage
            ?? TranslationTargetLanguage.from(code: store.effectiveLocaleCode)
        _targetLanguage = State(initialValue: suggested)
    }

    private var localeCode: String { store.effectiveLocaleCode }
    private var isAiEnabled: Bool { store.settings.ai.enabled }
    private var isLocalEndpoint: Bool { store.settings.ai.isLocalEndpoint }
    private var endpointHost: String { store.settings.ai.endpointDisplayHost }
    private var isCloudBlockedByPrivacy: Bool { store.composeTranslateLocalOnly && isAiEnabled && !isLocalEndpoint }
    private var profile: ComposeQuoteChainProfile { ComposeQuoteAiEngine.analyzeProfile(in: store.composeState.body) }
    private var extractedTail: (freshPrefix: String, quotedTail: String, boundaryLineIndex: Int)? {
        ComposeQuoteAiEngine.extractQuotedTail(from: store.composeState.body)
    }

    private var liveFactGuard: ComposeQuoteAiFactGuard {
        let corpus = [
            editedHeadline, editedCondensedBlock,
            includeParallelOnApply ? editedParallelBlock : "",
            includeLegalOnApply ? editedLegalNote : "",
        ].joined(separator: "\n")
        return ComposeQuoteAiEngine.verifyFactGuard(expectedFacts: profile.extractedFacts, condensedText: corpus)
    }

    private var liveReductionPercent: Int {
        guard profile.quotedCharCount > 0 else { return 0 }
        let saved = max(0, profile.quotedCharCount - editedCondensedBlock.count)
        return min(99, max(0, Int(((Double(saved) / Double(profile.quotedCharCount)) * 100.0).rounded())))
    }

    private func l(_ key: String) -> String { ComposeQuoteAiL10n.string(key, localeCode: localeCode) }
    private func lf(_ key: String, _ args: CVarArg...) -> String {
        ComposeQuoteAiL10n.formatArgs(key, localeCode: localeCode, arguments: args)
    }

    package var body: some View {
        VStack(spacing: 0) {
            headerBar
            Divider().overlay(palette.borderSubtle)
            controlsBar
            Divider().overlay(palette.borderSubtle)

            ScrollView(.vertical, showsIndicators: true) {
                VStack(alignment: .leading, spacing: PlumeMetrics.space3) {
                    statusBanners
                    if !profile.hasQuoteBoundary {
                        emptyQuoteCard
                    } else if isLoading && result == nil {
                        loadingCard
                    } else if result != nil {
                        telemetryAndFactGuardCard
                        insightsAndLegalCard
                        editorsCard
                        backTranslationCard
                        originalTailDisclosureCard
                    }
                }
                .padding(PlumeMetrics.space4)
            }
            .background(palette.canvasDetail)

            SettingsFooterBar { footerContent }
        }
        .frame(width: 820, height: 620)
        .background(palette.canvasDetail)
        .task {
            TranslationGlossaryStore.shared.configureForDemoIfNeeded(isDemo: isDemoActive, localeCode: localeCode)
            triggerCondense(forceRefresh: false)
        }
        .onChange(of: selectedMode) { _, _ in triggerCondense(forceRefresh: false) }
        .onChange(of: targetLanguage) { _, _ in triggerCondense(forceRefresh: false) }
        .onChange(of: store.composeState.body) { _, _ in
            if result == nil && profile.hasQuoteBoundary { triggerCondense(forceRefresh: false) }
        }
        .onDisappear {
            generationTask?.cancel(); generationTask = nil
            copyTask?.cancel(); copyTask = nil
        }
    }

    // MARK: - Header & Controls

    private var headerBar: some View {
        HStack(spacing: PlumeMetrics.space2 + 2) {
            ZStack {
                PlumeMetrics.roundedShape(PlumeMetrics.radiusSm + 1).fill(palette.accentAiSoft)
                PlumeMetrics.roundedShape(PlumeMetrics.radiusSm + 1)
                    .strokeBorder(palette.accentAi.opacity(palette.isDark ? 0.36 : 0.24), lineWidth: 1)
                Image(systemName: "sparkles").font(.system(size: 13.5, weight: .semibold)).foregroundStyle(palette.accentAi)
            }
            .frame(width: 30, height: 30)

            VStack(alignment: .leading, spacing: 2) {
                Text(l("quote_ai.sheet.title")).plumeFont(PlumeTypography.cardTitle).foregroundStyle(palette.inkPrimary).lineLimit(1)
                Text(l("quote_ai.sheet.subtitle")).plumeFont(PlumeTypography.caption).foregroundStyle(palette.inkSecondary).lineLimit(1)
            }

            Spacer(minLength: PlumeMetrics.space2)
            glossaryPill
            sourceModeBadges

            Button(l("quote_ai.sheet.done")) { dismiss() }
                .buttonStyle(SettingsActionButtonStyle(variant: .secondary, compact: true))
                .focusEffectDisabled()
        }
        .padding(.horizontal, PlumeMetrics.space4)
        .padding(.vertical, PlumeMetrics.space3)
        .background(palette.canvasList)
    }

    private var glossaryPill: some View {
        let count = TranslationGlossaryStore.shared.enabledCount
        let label = count > 0 ? lf("quote_ai.badge.glossary_locked_fmt", Int64(count)) : l("quote_ai.badge.glossary_none")
        return HStack(spacing: 4) {
            Image(systemName: count > 0 ? "lock.doc" : "doc.text").font(.system(size: 10, weight: .semibold))
            Text(label)
        }
        .plumeFont(PlumeTypography.timestamp).fontWeight(.semibold)
        .foregroundStyle(count > 0 ? palette.accentPrimary : palette.inkSecondary)
        .padding(.horizontal, 8).padding(.vertical, 3)
        .background(Capsule().fill(count > 0 ? palette.accentPrimarySoft : palette.surfaceSubtle))
    }

    @ViewBuilder
    private var sourceModeBadges: some View {
        HStack(spacing: 4) {
            if result?.cached == true {
                pillBadge(l("quote_ai.badge.cached"), fg: palette.accentPrimary, bg: palette.accentPrimarySoft)
            }
            if isAiEnabled && !isCloudBlockedByPrivacy && (result?.usedLiveAi == true || !isDemoActive) {
                let text = isLocalEndpoint
                    ? lf("quote_ai.badge.live_local_fmt", endpointHost)
                    : lf("quote_ai.badge.live_cloud_fmt", endpointHost)
                pillBadge(text, fg: isLocalEndpoint ? palette.accentSuccess : palette.accentPrimary,
                          bg: isLocalEndpoint ? palette.accentSuccessSoft : palette.accentPrimarySoft)
            } else if isDemoActive {
                pillBadge(l("quote_ai.badge.demo"), fg: palette.accentAi, bg: palette.accentAiSoft)
            } else {
                pillBadge(l("quote_ai.badge.local_fallback"), fg: palette.inkSecondary, bg: palette.surfaceSubtle)
            }
        }
    }

    private var controlsBar: some View {
        HStack(spacing: PlumeMetrics.space2) {
            HStack(spacing: 6) { ForEach(ComposeQuoteAiMode.allCases) { modeChip($0) } }
            Spacer(minLength: PlumeMetrics.space2)

            Picker("", selection: $targetLanguage) {
                ForEach(TranslationTargetLanguage.allCases) { lang in Text(lang.nativeName).tag(lang) }
            }
            .labelsHidden().frame(width: 118).help(l("quote_ai.sheet.target_lang"))

            Button { triggerCondense(forceRefresh: true) } label: {
                HStack(spacing: 4) {
                    if isLoading { ProgressView().controlSize(.mini) }
                    else { Image(systemName: "arrow.clockwise").font(.system(size: 10.5, weight: .semibold)) }
                    Text(isLoading ? l("quote_ai.sheet.condensing") : l("quote_ai.sheet.regenerate"))
                }
            }
            .buttonStyle(SettingsActionButtonStyle(variant: .primary, compact: true))
            .disabled(isLoading || !profile.hasQuoteBoundary)
        }
        .padding(.horizontal, PlumeMetrics.space4)
        .padding(.vertical, PlumeMetrics.space2 + 2)
        .background(palette.canvasDetail)
    }

    private func modeChip(_ mode: ComposeQuoteAiMode) -> some View {
        let isSelected = selectedMode == mode
        let shape = PlumeMetrics.roundedShape(PlumeMetrics.radiusSm + 1)
        return Button {
            guard selectedMode != mode else { return }
            PlumeMotion.perform(PlumeMotion.snappy, reduceMotion: reduceMotion) { selectedMode = mode }
        } label: {
            HStack(spacing: 5) {
                Image(systemName: mode.systemImage).font(.system(size: 10.5, weight: .semibold))
                Text(mode.localizedShortTitle(localeCode: localeCode))
                    .plumeFont(PlumeTypography.caption).fontWeight(isSelected ? .semibold : .medium).lineLimit(1)
            }
            .foregroundStyle(isSelected ? palette.accentAi : palette.inkSecondary)
            .padding(.horizontal, 9).padding(.vertical, 5)
            .background(shape.fill(isSelected ? palette.accentAiSoft : palette.surfaceSubtle))
            .overlay(shape.strokeBorder(isSelected ? palette.accentAi.opacity(0.36) : palette.borderSubtle, lineWidth: 1))
            .contentShape(shape)
        }
        .buttonStyle(PlumePressButtonStyle(pressedScale: 0.97))
        .focusEffectDisabled()
        .help(mode.localizedSubtitle(localeCode: localeCode))
    }

    // MARK: - Telemetry & Fact Guard

    private var telemetryAndFactGuardCard: some View {
        let guardInfo = liveFactGuard
        let langsText = profile.detectedLanguages.joined(separator: " · ")

        return VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: PlumeMetrics.space2) {
                Image(systemName: "scissors").font(.system(size: 11.5, weight: .semibold)).foregroundStyle(palette.accentPrimary)
                Text(l("quote_ai.telemetry.title")).plumeFont(PlumeTypography.caption).fontWeight(.semibold).foregroundStyle(palette.inkPrimary)
                pillBadge(lf("quote_ai.telemetry.chars_fmt", Int64(profile.quotedCharCount), Int64(editedCondensedBlock.count)),
                          fg: palette.accentPrimary, bg: palette.accentPrimarySoft)
                pillBadge(lf("quote_ai.telemetry.reduction_fmt", Int64(liveReductionPercent)),
                          fg: palette.accentSuccess, bg: palette.accentSuccessSoft)
                Spacer(minLength: 4)
                factGuardBadge(guardInfo)
            }

            HStack(spacing: PlumeMetrics.space3) {
                Label(lf("quote_ai.telemetry.langs_fmt", langsText), systemImage: "globe")
                    .plumeFont(PlumeTypography.timestamp).foregroundStyle(palette.inkSecondary)
                Label(lf("quote_ai.telemetry.depth_fmt", Int64(profile.maxQuoteDepth)), systemImage: "text.alignright")
                    .plumeFont(PlumeTypography.timestamp).foregroundStyle(palette.inkSecondary)
                Label(lf("quote_ai.telemetry.fresh_locked_fmt", Int64(profile.freshReplyLineCount)), systemImage: "lock.shield")
                    .plumeFont(PlumeTypography.timestamp).foregroundStyle(palette.accentSuccess)
                Spacer(minLength: 0)
            }

            if !guardInfo.passed {
                HStack(spacing: 6) {
                    Image(systemName: "exclamationmark.triangle.fill").font(.system(size: 11, weight: .semibold)).foregroundStyle(palette.accentWarning)
                    Text(lf("quote_ai.fact_guard.missing_list_prefix", guardInfo.missingFacts.joined(separator: ", ")))
                        .plumeFont(PlumeTypography.caption).foregroundStyle(palette.accentWarning).fixedSize(horizontal: false, vertical: true)
                }
            }
        }
        .padding(PlumeMetrics.space3)
        .background(PlumeMetrics.roundedShape(PlumeMetrics.radiusMd).fill(palette.surfaceCard))
        .overlay(PlumeMetrics.roundedShape(PlumeMetrics.radiusMd).strokeBorder(palette.borderSubtle, lineWidth: 1))
    }

    private func factGuardBadge(_ info: ComposeQuoteAiFactGuard) -> some View {
        let label: String = if info.totalFacts == 0 { l("quote_ai.fact_guard.none") }
        else if info.passed { lf("quote_ai.fact_guard.passed_fmt", Int64(info.preservedFacts), Int64(info.totalFacts)) }
        else { lf("quote_ai.fact_guard.missing_fmt", Int64(info.missingFacts.count)) }
        return HStack(spacing: 4) {
            Image(systemName: info.passed ? "checkmark.shield.fill" : "exclamationmark.shield.fill").font(.system(size: 10, weight: .semibold))
            Text(label)
        }
        .plumeFont(PlumeTypography.timestamp).fontWeight(.semibold)
        .foregroundStyle(info.passed ? palette.accentSuccess : palette.accentWarning)
        .padding(.horizontal, 8).padding(.vertical, 3)
        .background(Capsule().fill(info.passed ? palette.accentSuccessSoft : palette.accentWarningSoft))
    }

    // MARK: - Decisions, Open Questions & Bilingual Legal Footnote

    @ViewBuilder
    private var insightsAndLegalCard: some View {
        if let res = result,
           (!res.preservedDecisions.isEmpty || !res.openQuestions.isEmpty || !editedLegalNote.isEmpty) {
            VStack(alignment: .leading, spacing: 8) {
                if !res.preservedDecisions.isEmpty {
                    insightList(title: l("quote_ai.insights.decisions_title"), items: res.preservedDecisions,
                                icon: "checkmark.circle.fill", tint: palette.accentSuccess)
                }
                if !res.openQuestions.isEmpty {
                    insightList(title: l("quote_ai.insights.questions_title"), items: res.openQuestions,
                                icon: "questionmark.circle.fill", tint: palette.accentWarning)
                }
                if !editedLegalNote.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                    VStack(alignment: .leading, spacing: 5) {
                        HStack {
                            Label(l("quote_ai.insights.legal_title"), systemImage: "lock.shield")
                                .plumeFont(PlumeTypography.timestamp).fontWeight(.semibold).foregroundStyle(palette.accentAi)
                            Spacer()
                            Toggle(l("quote_ai.insights.include_legal"), isOn: $includeLegalOnApply)
                                .toggleStyle(.checkbox).plumeFont(PlumeTypography.timestamp).foregroundStyle(palette.inkSecondary)
                        }
                        TextField("", text: $editedLegalNote)
                            .textFieldStyle(.plain).plumeFont(PlumeTypography.timestamp).foregroundStyle(palette.inkPrimary)
                            .padding(.horizontal, 8).padding(.vertical, 6)
                            .background(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm).fill(palette.surfaceSubtle))
                            .overlay(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm).strokeBorder(palette.borderSubtle, lineWidth: 1))
                    }
                    .padding(8)
                    .background(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm).fill(palette.accentAiSoft.opacity(0.45)))
                }
            }
            .padding(PlumeMetrics.space3)
            .background(PlumeMetrics.roundedShape(PlumeMetrics.radiusMd).fill(palette.surfaceCard))
            .overlay(PlumeMetrics.roundedShape(PlumeMetrics.radiusMd).strokeBorder(palette.borderSubtle, lineWidth: 1))
        }
    }

    private func insightList(title: String, items: [String], icon: String, tint: Color) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(title).plumeFont(PlumeTypography.caption).fontWeight(.semibold).foregroundStyle(palette.inkPrimary)
            ForEach(items, id: \.self) { item in
                HStack(alignment: .top, spacing: 6) {
                    Image(systemName: icon).font(.system(size: 10.5)).foregroundStyle(tint).padding(.top, 2)
                    Text(item).plumeFont(PlumeTypography.caption).foregroundStyle(palette.inkSecondary).fixedSize(horizontal: false, vertical: true)
                }
            }
        }
    }

    // MARK: - Editable Condensed & Bilingual Mirror Editors

    private var editorsCard: some View {
        let hasParallel = !editedParallelBlock.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
        return VStack(alignment: .leading, spacing: PlumeMetrics.space2) {
            VStack(alignment: .leading, spacing: 4) {
                Text(l("quote_ai.insights.headline_title")).plumeFont(PlumeTypography.caption).fontWeight(.semibold).foregroundStyle(palette.inkSecondary)
                TextField("", text: $editedHeadline)
                    .textFieldStyle(.plain).plumeFont(PlumeTypography.rowSubjectUnread).foregroundStyle(palette.inkPrimary)
                    .padding(.horizontal, 10).padding(.vertical, 6.5)
                    .background(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm).fill(palette.surfaceSubtle))
                    .overlay(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm).strokeBorder(palette.borderSubtle, lineWidth: 1))
            }

            VStack(alignment: .leading, spacing: 4) {
                HStack {
                    Text(l("quote_ai.editor.condensed_title")).plumeFont(PlumeTypography.caption).fontWeight(.semibold).foregroundStyle(palette.inkSecondary)
                    Spacer()
                    Text(lf("quote_ai.editor.char_count_fmt", Int64(editedCondensedBlock.count)))
                        .plumeFont(PlumeTypography.timestamp).foregroundStyle(palette.inkTertiary)
                }
                TextEditor(text: $editedCondensedBlock)
                    .font(PlumeTypography.body.font).foregroundStyle(palette.inkPrimary).scrollContentBackground(.hidden)
                    .padding(6).frame(minHeight: 112, maxHeight: 156)
                    .background(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm).fill(palette.surfaceSubtle))
                    .overlay(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm).strokeBorder(palette.borderSubtle, lineWidth: 1))
            }

            if hasParallel {
                VStack(alignment: .leading, spacing: 4) {
                    HStack {
                        Text(l("quote_ai.editor.parallel_title")).plumeFont(PlumeTypography.caption).fontWeight(.semibold).foregroundStyle(palette.inkSecondary)
                        Spacer()
                        Toggle(l("quote_ai.editor.include_parallel"), isOn: $includeParallelOnApply)
                            .toggleStyle(.checkbox).plumeFont(PlumeTypography.timestamp).foregroundStyle(palette.inkSecondary)
                    }
                    TextEditor(text: $editedParallelBlock)
                        .font(PlumeTypography.callout.font).foregroundStyle(palette.inkPrimary).scrollContentBackground(.hidden)
                        .padding(6).frame(minHeight: 84, maxHeight: 120)
                        .background(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm).fill(palette.surfaceSubtle))
                        .overlay(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm).strokeBorder(palette.borderSubtle, lineWidth: 1))
                }
            }
        }
        .padding(PlumeMetrics.space3)
        .background(PlumeMetrics.roundedShape(PlumeMetrics.radiusMd).fill(palette.surfaceCard))
        .overlay(PlumeMetrics.roundedShape(PlumeMetrics.radiusMd).strokeBorder(palette.borderSubtle, lineWidth: 1))
    }

    // MARK: - Back-Translation & Original Tail Reference

    private var backTranslationCard: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack(spacing: 6) {
                Image(systemName: "arrow.triangle.2.circlepath").font(.system(size: 11, weight: .semibold)).foregroundStyle(palette.accentPrimary)
                Text(l("quote_ai.back.title")).plumeFont(PlumeTypography.caption).fontWeight(.semibold).foregroundStyle(palette.inkPrimary)
                Spacer()
                Button { Task { await refreshBackTranslation() } } label: {
                    HStack(spacing: 4) {
                        if isBackTranslating { ProgressView().controlSize(.mini) }
                        else { Image(systemName: "arrow.triangle.2.circlepath").font(.system(size: 10, weight: .semibold)) }
                        Text(l("quote_ai.back.refresh"))
                    }
                }
                .buttonStyle(SettingsActionButtonStyle(variant: .secondary, compact: true))
                .disabled(isBackTranslating || editedCondensedBlock.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
            }

            if isBackTranslating {
                HStack(spacing: 6) {
                    ProgressView().controlSize(.mini)
                    Text(l("quote_ai.back.loading")).plumeFont(PlumeTypography.caption).foregroundStyle(palette.inkSecondary)
                }
            } else if let backText = backTranslationText, !backText.isEmpty {
                Text(backText).plumeFont(PlumeTypography.caption).foregroundStyle(palette.inkPrimary)
                    .textSelection(.enabled).fixedSize(horizontal: false, vertical: true)
            } else {
                Text(l("quote_ai.back.empty_hint")).plumeFont(PlumeTypography.caption).foregroundStyle(palette.inkTertiary)
            }
        }
        .padding(PlumeMetrics.space3)
        .background(PlumeMetrics.roundedShape(PlumeMetrics.radiusMd).fill(palette.surfaceCard))
        .overlay(PlumeMetrics.roundedShape(PlumeMetrics.radiusMd).strokeBorder(palette.borderSubtle, lineWidth: 1))
    }

    @ViewBuilder
    private var originalTailDisclosureCard: some View {
        if let tail = extractedTail {
            VStack(alignment: .leading, spacing: 6) {
                Button {
                    PlumeMotion.perform(PlumeMotion.snappy, reduceMotion: reduceMotion) { showOriginalTail.toggle() }
                } label: {
                    HStack(spacing: 6) {
                        Image(systemName: showOriginalTail ? "chevron.down" : "chevron.right").font(.system(size: 10, weight: .semibold)).foregroundStyle(palette.inkTertiary)
                        Text(lf("quote_ai.original.toggle_title_fmt", Int64(profile.quotedLineCount), Int64(profile.quotedCharCount)))
                            .plumeFont(PlumeTypography.caption).fontWeight(.semibold).foregroundStyle(palette.inkSecondary)
                        Spacer()
                    }
                }
                .buttonStyle(.plain)

                if showOriginalTail {
                    Text(tail.quotedTail).font(.system(size: 11.5, design: .monospaced)).foregroundStyle(palette.inkSecondary)
                        .textSelection(.enabled).frame(maxWidth: .infinity, alignment: .leading).padding(8)
                        .background(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm).fill(palette.surfaceSubtle))
                }
            }
            .padding(PlumeMetrics.space3)
            .background(PlumeMetrics.roundedShape(PlumeMetrics.radiusMd).fill(palette.surfaceCard))
            .overlay(PlumeMetrics.roundedShape(PlumeMetrics.radiusMd).strokeBorder(palette.borderSubtle, lineWidth: 1))
        }
    }

    // MARK: - Banners, Empty & Footer

    @ViewBuilder
    private var statusBanners: some View {
        if isCloudBlockedByPrivacy {
            alertBanner(icon: "lock.shield", tint: palette.accentWarning, bg: palette.accentWarningSoft,
                        title: l("quote_ai.banner.privacy_title"), subtitle: l("quote_ai.banner.privacy_subtitle"))
        } else if !isAiEnabled && !isDemoActive {
            alertBanner(icon: "sparkles.rectangle.stack", tint: palette.accentWarning, bg: palette.accentWarningSoft,
                        title: l("quote_ai.banner.disabled_title"), subtitle: l("quote_ai.banner.disabled_subtitle"))
        }
        if let errorMessage, !errorMessage.isEmpty {
            HStack(spacing: 8) {
                Image(systemName: "exclamationmark.triangle.fill").font(.system(size: 11.5)).foregroundStyle(palette.accentDanger)
                Text(errorMessage).plumeFont(PlumeTypography.caption).foregroundStyle(palette.accentDanger).lineLimit(2)
                Spacer()
            }
            .padding(.horizontal, 10).padding(.vertical, 7)
            .background(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm).fill(palette.accentDangerSoft))
        }
    }

    private func alertBanner(icon: String, tint: Color, bg: Color, title: String, subtitle: String) -> some View {
        let shape = PlumeMetrics.roundedShape(PlumeMetrics.radiusMd)
        return HStack(spacing: PlumeMetrics.space3) {
            Image(systemName: icon).font(.system(size: 16, weight: .semibold)).foregroundStyle(tint)
            VStack(alignment: .leading, spacing: 2) {
                Text(title).plumeFont(PlumeTypography.callout).fontWeight(.semibold).foregroundStyle(palette.inkPrimary)
                Text(subtitle).plumeFont(PlumeTypography.caption).foregroundStyle(palette.inkSecondary).fixedSize(horizontal: false, vertical: true)
            }
            Spacer(minLength: PlumeMetrics.space2)
            Button(l("quote_ai.banner.open_settings")) {
                store.selectedSettingsTab = .ai; dismiss(); openSettings()
            }
            .buttonStyle(SettingsActionButtonStyle(variant: .primary, compact: true))
        }
        .padding(PlumeMetrics.space3).background(shape.fill(bg.opacity(0.65))).overlay(shape.strokeBorder(tint.opacity(0.32), lineWidth: 1))
    }

    private var emptyQuoteCard: some View {
        let shape = PlumeMetrics.roundedShape(PlumeMetrics.radiusMd)
        return VStack(spacing: PlumeMetrics.space2) {
            Image(systemName: "text.quote").font(.system(size: 24, weight: .medium)).foregroundStyle(palette.inkTertiary)
            Text(l("quote_ai.empty.title")).plumeFont(PlumeTypography.cardTitle).foregroundStyle(palette.inkPrimary)
            Text(l("quote_ai.empty.subtitle")).plumeFont(PlumeTypography.caption).foregroundStyle(palette.inkSecondary).multilineTextAlignment(.center)
            if isDemoActive {
                Button(l("quote_ai.empty.load_demo")) {
                    onLoadDemoMultilingual(); triggerCondense(forceRefresh: true)
                }
                .buttonStyle(SettingsActionButtonStyle(variant: .primary, compact: true)).padding(.top, 4)
            }
        }
        .frame(maxWidth: .infinity).padding(PlumeMetrics.space6)
        .background(shape.fill(palette.surfaceCard)).overlay(shape.strokeBorder(palette.borderSubtle, lineWidth: 1))
    }

    private var loadingCard: some View {
        HStack(spacing: 8) {
            ProgressView().controlSize(.small)
            Text(l("quote_ai.loading")).plumeFont(PlumeTypography.callout).foregroundStyle(palette.inkSecondary)
        }
        .frame(maxWidth: .infinity).padding(PlumeMetrics.space5)
        .background(PlumeMetrics.roundedShape(PlumeMetrics.radiusMd).fill(palette.surfaceCard))
    }

    private var footerContent: some View {
        let canApply = profile.hasQuoteBoundary
            && !editedCondensedBlock.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty

        return HStack(spacing: PlumeMetrics.space2) {
            Image(systemName: "lock.shield").font(.system(size: 11, weight: .semibold)).foregroundStyle(palette.accentSuccess)
            Text(lf("quote_ai.footer.boundary_note_fmt", Int64(profile.freshReplyLineCount)))
                .plumeFont(PlumeTypography.caption).foregroundStyle(palette.inkTertiary).lineLimit(1)
            Spacer(minLength: PlumeMetrics.space2)

            if canUndo {
                Button { onUndo(); dismiss() } label: {
                    HStack(spacing: 4) {
                        Image(systemName: "arrow.uturn.backward").font(.system(size: 10.5, weight: .semibold))
                        Text(l("quote_ai.footer.undo"))
                    }
                }
                .buttonStyle(SettingsActionButtonStyle(variant: .secondary, compact: false))
            }
            if copiedFeedback {
                Label(l("quote_ai.footer.copied"), systemImage: "checkmark.circle.fill")
                    .plumeFont(PlumeTypography.caption).foregroundStyle(palette.accentSuccess)
            }
            Button(l("quote_ai.footer.copy")) { copyFormattedTailToPasteboard() }
                .buttonStyle(SettingsActionButtonStyle(variant: .secondary, compact: false)).disabled(!canApply)

            Button { applyCondensedReplacement() } label: {
                HStack(spacing: 5) {
                    Image(systemName: "checkmark.circle.fill").font(.system(size: 11.5, weight: .semibold))
                    Text(l("quote_ai.footer.apply"))
                }
            }
            .buttonStyle(SettingsActionButtonStyle(variant: .primary, compact: false)).disabled(!canApply)
        }
    }

    // MARK: - Actions & Live AI Orchestration

    private func triggerCondense(forceRefresh: Bool) {
        generationTask?.cancel()
        generationTask = Task { await runCondense(forceRefresh: forceRefresh) }
    }

    @MainActor
    private func runCondense(forceRefresh: Bool) async {
        guard let tailInfo = extractedTail else { result = nil; errorMessage = nil; return }

        TranslationGlossaryStore.shared.configureForDemoIfNeeded(isDemo: isDemoActive, localeCode: localeCode)
        let glossaryEntries = TranslationGlossaryStore.shared.enabledEntries
        let glossaryFp = TranslationGlossaryStore.shared.glossaryFingerprint
        let glossaryParams = TranslationGlossaryStore.shared.rpcGlossaryParams
        let currentProfile = profile

        errorMessage = nil; isLoading = true; defer { isLoading = false }

        if !isAiEnabled || isCloudBlockedByPrivacy {
            applyResult(ComposeQuoteAiEngine.demoOrLocalCondense(
                quotedTail: tailInfo.quotedTail, profile: currentProfile, mode: selectedMode,
                targetLanguage: targetLanguage, uiLocale: localeCode,
                glossaryCount: glossaryEntries.count, isDemo: isDemoActive
            ))
            return
        }

        let cacheKey = ComposeQuoteAiEngine.cacheKey(
            quotedTail: tailInfo.quotedTail, mode: selectedMode,
            targetLanguage: targetLanguage, glossaryFingerprint: glossaryFp, uiLocale: localeCode
        )

        if !forceRefresh, !isDemoActive,
           let cachedJson = try? await store.client.getTranslationCache(key: cacheKey),
           let cachedResult = ComposeQuoteAiEngine.decodeCacheEnvelope(from: cachedJson) {
            guard !Task.isCancelled else { return }
            applyResult(cachedResult)
            return
        }

        do {
            let prompt = ComposeQuoteAiEngine.buildCondensePrompt(
                profile: currentProfile, quotedTail: tailInfo.quotedTail, mode: selectedMode,
                targetLanguage: targetLanguage, uiLocale: localeCode, glossaryEntries: glossaryEntries
            )
            let res = try await store.client.aiCompleteText(
                system: "Compose Quote Condense Studio", prompt: prompt, scenario: "compose",
                outputLanguage: targetLanguage.aiLanguageCode, responseFormat: "json",
                glossary: glossaryParams.isEmpty ? nil : glossaryParams
            )
            guard !Task.isCancelled else { return }

            let parsed = ComposeQuoteAiEngine.parseCondenseResponse(
                rawText: res.text, quotedTail: tailInfo.quotedTail, profile: currentProfile,
                mode: selectedMode, targetLanguage: targetLanguage,
                glossaryCount: glossaryEntries.count, usedLiveAi: true
            )
            applyResult(parsed)

            if !isDemoActive, let encoded = ComposeQuoteAiEngine.encodeCacheEnvelope(parsed) {
                try? await store.client.setTranslationCache(key: cacheKey, contentJson: encoded)
            }
        } catch {
            guard !Task.isCancelled else { return }
            if isDemoActive && AiBriefingHelper.isNotConfiguredError(error.localizedDescription) {
                applyResult(ComposeQuoteAiEngine.demoOrLocalCondense(
                    quotedTail: tailInfo.quotedTail, profile: currentProfile, mode: selectedMode,
                    targetLanguage: targetLanguage, uiLocale: localeCode,
                    glossaryCount: glossaryEntries.count, isDemo: true
                ))
            } else {
                errorMessage = lf("quote_ai.error.prefix_fmt", error.localizedDescription)
            }
        }
    }

    @MainActor
    private func refreshBackTranslation() async {
        guard !isBackTranslating else { return }
        let sourceText = [editedHeadline, editedCondensedBlock]
            .map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }.filter { !$0.isEmpty }.joined(separator: "\n\n")
        guard !sourceText.isEmpty else { return }

        let uiLang = TranslationTargetLanguage.from(code: localeCode)
        isBackTranslating = true; defer { isBackTranslating = false }

        if !isAiEnabled || isCloudBlockedByPrivacy {
            let demo = ComposeQuoteAiEngine.demoOrLocalCondense(
                quotedTail: extractedTail?.quotedTail ?? sourceText, profile: profile,
                mode: selectedMode, targetLanguage: targetLanguage, uiLocale: localeCode,
                glossaryCount: TranslationGlossaryStore.shared.enabledCount, isDemo: isDemoActive
            )
            backTranslationText = demo.backTranslation ?? sourceText
            return
        }

        do {
            let res = try await store.client.aiTranslateText(
                subject: editedHeadline, body: sourceText, targetLanguage: uiLang.aiLanguageCode,
                tone: "literal", glossary: TranslationGlossaryStore.shared.rpcGlossaryParams
            )
            let translated = res.translatedBody.trimmingCharacters(in: .whitespacesAndNewlines)
            backTranslationText = translated.isEmpty ? sourceText : translated
        } catch {
            if isDemoActive && AiBriefingHelper.isNotConfiguredError(error.localizedDescription) {
                backTranslationText = sourceText
            } else {
                errorMessage = lf("quote_ai.error.prefix_fmt", error.localizedDescription)
            }
        }
    }

    private func applyResult(_ newResult: ComposeQuoteAiResult) {
        result = newResult
        editedHeadline = newResult.summaryHeadline
        editedCondensedBlock = newResult.condensedBlock
        editedParallelBlock = newResult.parallelBilingualBlock ?? ""
        editedLegalNote = newResult.bilingualLegalNote ?? ""
        backTranslationText = newResult.backTranslation
        includeParallelOnApply = !editedParallelBlock.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
        includeLegalOnApply = !editedLegalNote.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
    }

    private func formattedTailBlock() -> String {
        ComposeQuoteAiEngine.buildReplacementTailBlock(
            summaryHeadline: editedHeadline, condensedBlock: editedCondensedBlock,
            parallelBilingualBlock: editedParallelBlock, bilingualLegalNote: editedLegalNote,
            includeParallel: includeParallelOnApply, includeLegalNote: includeLegalOnApply,
            targetLanguage: targetLanguage, localeCode: localeCode
        )
    }

    private func applyCondensedReplacement() {
        guard let updatedBody = ComposeQuoteAiEngine.applyingCondensedTail(
            to: store.composeState.body, condensedBlock: formattedTailBlock()
        ) else { return }
        onApplyReplacement(updatedBody)
        dismiss()
    }

    private func copyFormattedTailToPasteboard() {
        let payload = formattedTailBlock().trimmingCharacters(in: .whitespacesAndNewlines)
        guard !payload.isEmpty else { return }
        let pb = NSPasteboard.general; pb.clearContents(); pb.setString(payload, forType: .string)
        copiedFeedback = true; copyTask?.cancel()
        copyTask = Task {
            try? await Task.sleep(for: .seconds(2))
            if !Task.isCancelled { copiedFeedback = false }
        }
    }

    private func pillBadge(_ text: String, fg: Color, bg: Color) -> some View {
        Text(text).plumeFont(PlumeTypography.timestamp).fontWeight(.semibold).foregroundStyle(fg)
            .padding(.horizontal, 7.5).padding(.vertical, 2.5).background(Capsule(style: .continuous).fill(bg)).lineLimit(1)
    }
}
