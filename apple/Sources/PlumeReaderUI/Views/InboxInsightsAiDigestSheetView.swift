import AppKit
import PlumeAppCore
import PlumeClient
import PlumeModels
import PlumeReaderKit
import SwiftUI

/// Dedicated `820×600` dual-pane Bilingual Work-Habits Digest Studio sheet supporting
/// 3 stakeholder templates, 4 tone presets, all 7 `TranslationTargetLanguage` options,
/// Live Back-Translation Verification, deterministic Metric Fact Guard, Copy Bilingual Markdown,
/// and one-click Open in Compose.
struct InboxInsightsAiDigestSheetView: View {
    @Bindable var store: AppStore
    let report: InboxInsightsReport
    let scopeLabel: String
    let initialKind: InboxInsightsAiDigestKind
    let initialLanguage: TranslationTargetLanguage
    let onOpenInCompose: (_ subject: String, _ body: String, _ targetLanguage: TranslationTargetLanguage) -> Void

    @Environment(\.dismiss) private var dismiss
    @Environment(\.openSettings) private var openSettings
    @Environment(\.plumePalette) private var palette
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    @State private var selectedKind: InboxInsightsAiDigestKind
    @State private var selectedTone: InboxInsightsAiDigestTone = .executive
    @State private var targetLanguage: TranslationTargetLanguage
    @State private var customNote: String = ""
    @State private var draft: InboxInsightsAiDigestDraft? = nil
    @State private var subjectText: String = ""
    @State private var bodyText: String = ""
    @State private var backTranslationSubject: String = ""
    @State private var backTranslationBody: String = ""
    @State private var isGenerating: Bool = false
    @State private var isVerifyingBackTranslation: Bool = false
    @State private var errorMessage: String? = nil
    @State private var copiedFeedback: Bool = false
    @State private var generateTask: Task<Void, Never>? = nil
    @State private var backTranslateTask: Task<Void, Never>? = nil
    @State private var copyFeedbackTask: Task<Void, Never>? = nil

    init(
        store: AppStore, report: InboxInsightsReport, scopeLabel: String,
        initialKind: InboxInsightsAiDigestKind, initialLanguage: TranslationTargetLanguage,
        onOpenInCompose: @escaping (_ subject: String, _ body: String, _ targetLanguage: TranslationTargetLanguage) -> Void
    ) {
        self.store = store
        self.report = report
        self.scopeLabel = scopeLabel
        self.initialKind = initialKind
        self.initialLanguage = initialLanguage
        self.onOpenInCompose = onOpenInCompose
        self._selectedKind = State(initialValue: initialKind)
        self._targetLanguage = State(initialValue: initialLanguage)
    }

    private var localeCode: String { store.effectiveLocaleCode }
    private var uiLanguage: TranslationTargetLanguage { TranslationTargetLanguage.from(code: localeCode) }
    private var isDemoActive: Bool { store.isDemoMode || store.launchDemoMode || CommandLine.arguments.contains("--demo") }
    private var isAiEnabled: Bool { store.settings.ai.enabled }

    private var metricGuard: InboxInsightsAiMetricGuardReport {
        InboxInsightsAiEngine.verifyMetricPreservation(report: report, subject: subjectText, body: bodyText, localeCode: localeCode)
    }

    private func s(_ key: String) -> String { InboxInsightsAiL10n.string(key, localeCode: localeCode) }
    private func sf(_ key: String, _ args: CVarArg...) -> String {
        String(format: s(key), locale: Locale(identifier: localeCode), arguments: args)
    }

    var body: some View {
        VStack(spacing: 0) {
            headerBar
            Rectangle().fill(palette.borderSubtle).frame(height: 1)
            HStack(spacing: 0) {
                configColumn.frame(width: 282).background(palette.surfaceCard.opacity(0.65))
                Rectangle().fill(palette.borderSubtle).frame(width: 1)
                editorColumn.frame(maxWidth: .infinity, maxHeight: .infinity)
            }
            Rectangle().fill(palette.borderSubtle).frame(height: 1)
            footerBar
        }
        .frame(width: 820, height: 600)
        .background(palette.canvasDetail)
        .onAppear { if draft == nil { triggerGeneration(forceRefresh: false) } }
        .onDisappear {
            generateTask?.cancel(); generateTask = nil
            backTranslateTask?.cancel(); backTranslateTask = nil
            copyFeedbackTask?.cancel(); copyFeedbackTask = nil
        }
    }

    // MARK: - Header & Footer

    private var headerBar: some View {
        HStack(spacing: PlumeMetrics.space3) {
            ZStack {
                PlumeMetrics.roundedShape(PlumeMetrics.radiusSm + 1).fill(palette.accentAiSoft)
                PlumeMetrics.roundedShape(PlumeMetrics.radiusSm + 1)
                    .strokeBorder(palette.accentAi.opacity(palette.isDark ? 0.36 : 0.22), lineWidth: 1)
                Image(systemName: "doc.text.magnifyingglass").font(.system(size: 13, weight: .semibold)).foregroundStyle(palette.accentAi)
            }
            .frame(width: 30, height: 30)

            VStack(alignment: .leading, spacing: 1.5) {
                Text(s("insights_ai.studio.title")).plumeFont(PlumeTypography.cardTitle).foregroundStyle(palette.inkPrimary).lineLimit(1)
                Text(s("insights_ai.studio.subtitle")).plumeFont(PlumeTypography.caption).foregroundStyle(palette.inkSecondary).lineLimit(1)
            }
            Spacer(minLength: 8)
            Button { dismiss() } label: {
                Text(s("insights_ai.studio.close")).plumeFont(PlumeTypography.caption).fontWeight(.medium)
            }
            .buttonStyle(SettingsActionButtonStyle(variant: .secondary, compact: true))
            .keyboardShortcut(.escape, modifiers: [])
        }
        .padding(.horizontal, PlumeMetrics.space4)
        .padding(.vertical, PlumeMetrics.space2 + 2)
    }

    private var footerBar: some View {
        let canAct = !subjectText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
            && !bodyText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
        return HStack(spacing: PlumeMetrics.space2) {
            metricGuardSummaryPill
            Spacer(minLength: 8)
            Button { copyBilingualMarkdown() } label: {
                HStack(spacing: 5) {
                    Image(systemName: copiedFeedback ? "checkmark" : "doc.on.doc").font(.system(size: 11, weight: .semibold))
                    Text(s(copiedFeedback ? "insights_ai.studio.copied" : "insights_ai.studio.copy_bilingual_md"))
                        .plumeFont(PlumeTypography.caption).fontWeight(.medium)
                }
            }
            .buttonStyle(SettingsActionButtonStyle(variant: .secondary, compact: true))
            .disabled(!canAct)

            Button { onOpenInCompose(subjectText, bodyText, targetLanguage) } label: {
                HStack(spacing: 5) {
                    Image(systemName: "square.and.pencil").font(.system(size: 11, weight: .semibold))
                    Text(s("insights_ai.studio.open_compose")).plumeFont(PlumeTypography.caption).fontWeight(.semibold)
                }
            }
            .buttonStyle(SettingsActionButtonStyle(variant: .primary, compact: true))
            .disabled(!canAct)
        }
        .padding(.horizontal, PlumeMetrics.space4)
        .padding(.vertical, PlumeMetrics.space2 + 2)
        .background(palette.surfaceCard.opacity(0.65))
    }

    // MARK: - Left Configuration Column

    private var configColumn: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: PlumeMetrics.space3) {
                Text(s("insights_ai.studio.config_header")).plumeFont(PlumeTypography.sectionHeader).foregroundStyle(palette.inkTertiary)
                templatePickerSection
                tonePickerSection
                languagePickerSection

                VStack(alignment: .leading, spacing: 5) {
                    Text(s("insights_ai.studio.custom_note_label")).plumeFont(PlumeTypography.caption).fontWeight(.semibold).foregroundStyle(palette.inkPrimary)
                    TextField(s("insights_ai.studio.custom_note_placeholder"), text: $customNote, axis: .vertical)
                        .textFieldStyle(.plain).plumeFont(PlumeTypography.caption).lineLimit(2...3).padding(7)
                        .background(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm).fill(palette.surfaceCard))
                        .overlay(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm).strokeBorder(palette.borderSubtle, lineWidth: 1))
                }

                groundedMetricsCard

                Button { triggerGeneration(forceRefresh: true) } label: {
                    HStack(spacing: 6) {
                        if isGenerating { ProgressView().controlSize(.mini).scaleEffect(0.75) }
                        else { Image(systemName: "sparkles").font(.system(size: 11, weight: .semibold)) }
                        Text(s(draft == nil ? "insights_ai.studio.generate" : "insights_ai.studio.regenerate"))
                            .plumeFont(PlumeTypography.caption).fontWeight(.semibold)
                    }
                    .frame(maxWidth: .infinity)
                }
                .buttonStyle(SettingsActionButtonStyle(variant: .primary, compact: false))
                .disabled(isGenerating)
            }
            .padding(PlumeMetrics.space3)
        }
    }

    private var templatePickerSection: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(s("insights_ai.studio.template_label")).plumeFont(PlumeTypography.caption).fontWeight(.semibold).foregroundStyle(palette.inkPrimary)
            ForEach(InboxInsightsAiDigestKind.allCases) { kind in
                let isActive = selectedKind == kind
                Button { selectedKind = kind; triggerGeneration(forceRefresh: false) } label: {
                    HStack(alignment: .top, spacing: 8) {
                        Image(systemName: kind.systemImage).font(.system(size: 11, weight: .semibold))
                            .foregroundStyle(isActive ? palette.accentPrimary : palette.inkSecondary).frame(width: 18, height: 18)
                        VStack(alignment: .leading, spacing: 1.5) {
                            Text(kind.localizedTitle(localeCode: localeCode)).plumeFont(PlumeTypography.caption)
                                .fontWeight(isActive ? .semibold : .medium).foregroundStyle(palette.inkPrimary)
                            Text(kind.localizedSubtitle(localeCode: localeCode)).font(.system(size: 10))
                                .foregroundStyle(palette.inkTertiary).fixedSize(horizontal: false, vertical: true)
                        }
                        Spacer(minLength: 0)
                    }
                    .padding(8)
                    .background(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm).fill(isActive ? palette.accentPrimarySoft : palette.surfaceSubtle))
                    .overlay(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm).strokeBorder(isActive ? palette.accentPrimary.opacity(0.42) : palette.borderSubtle, lineWidth: 1))
                }
                .buttonStyle(.plain).focusEffectDisabled()
            }
        }
    }

    private var tonePickerSection: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(s("insights_ai.studio.tone_label")).plumeFont(PlumeTypography.caption).fontWeight(.semibold).foregroundStyle(palette.inkPrimary)
            PlumeFlowLayout(horizontalSpacing: 6, verticalSpacing: 6) {
                ForEach(InboxInsightsAiDigestTone.allCases) { tone in
                    let isActive = selectedTone == tone
                    Button { selectedTone = tone; triggerGeneration(forceRefresh: false) } label: {
                        Text(tone.localizedTitle(localeCode: localeCode)).font(.system(size: 11, weight: isActive ? .semibold : .medium))
                            .foregroundStyle(isActive ? palette.inkOnAccent : palette.inkSecondary)
                            .padding(.horizontal, 9).padding(.vertical, 4)
                            .background(Capsule().fill(isActive ? palette.accentPrimary : palette.surfaceSubtle))
                            .overlay(Capsule().strokeBorder(isActive ? Color.clear : palette.borderSubtle, lineWidth: 0.75))
                    }
                    .buttonStyle(.plain).focusEffectDisabled()
                }
            }
        }
    }

    private var languagePickerSection: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(s("insights_ai.studio.target_lang_label")).plumeFont(PlumeTypography.caption).fontWeight(.semibold).foregroundStyle(palette.inkPrimary)
            Menu {
                ForEach(TranslationTargetLanguage.allCases) { lang in
                    Button { targetLanguage = lang; triggerGeneration(forceRefresh: false) } label: {
                        HStack { Text(lang.nativeName); if lang == targetLanguage { Image(systemName: "checkmark") } }
                    }
                }
            } label: {
                HStack {
                    Image(systemName: "globe").font(.system(size: 11, weight: .semibold)).foregroundStyle(palette.accentPrimary)
                    Text(targetLanguage.nativeName).plumeFont(PlumeTypography.caption).fontWeight(.medium).foregroundStyle(palette.inkPrimary)
                    Spacer()
                    Image(systemName: "chevron.up.chevron.down").font(.system(size: 9.5)).foregroundStyle(palette.inkTertiary)
                }
                .padding(.horizontal, 9).padding(.vertical, 6)
                .background(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm).fill(palette.surfaceCard))
                .overlay(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm).strokeBorder(palette.borderSubtle, lineWidth: 1))
            }
            .menuStyle(.borderlessButton)
        }
    }

    private var groundedMetricsCard: some View {
        let ov = report.overview
        return VStack(alignment: .leading, spacing: 6) {
            Text(s("insights_ai.studio.metrics_card_title")).plumeFont(PlumeTypography.sectionHeader).foregroundStyle(palette.inkTertiary)
            PlumeFlowLayout(horizontalSpacing: 5, verticalSpacing: 5) {
                metricTag(sf("insights_ai.studio.metrics_window", Int64(ov.windowDays)))
                metricTag(sf("insights_ai.studio.metrics_received", Int64(ov.totalReceived)))
                metricTag(sf("insights_ai.studio.metrics_unread", Int64(ov.unreadCount)))
                metricTag(sf("insights_ai.studio.metrics_needs_reply", Int64(ov.needsReplyCount)))
                metricTag(sf("insights_ai.studio.metrics_read_rate", ov.formattedReadRate))
                metricTag(sf("insights_ai.studio.metrics_avg_day", ov.formattedAvgPerDay))
            }
        }
        .padding(9)
        .background(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm).fill(palette.surfaceSubtle))
        .overlay(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm).strokeBorder(palette.borderSubtle, lineWidth: 0.8))
    }

    private func metricTag(_ text: String) -> some View {
        Text(text).font(.system(size: 10, weight: .medium)).monospacedDigit().foregroundStyle(palette.inkSecondary)
            .padding(.horizontal, 6.5).padding(.vertical, 2.5)
            .background(Capsule().fill(palette.surfaceCard))
            .overlay(Capsule().strokeBorder(palette.borderSubtle, lineWidth: 0.75))
    }

    // MARK: - Right Editor & Verification Column

    private var editorColumn: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: PlumeMetrics.space3) {
                if !isAiEnabled && !isDemoActive {
                    HStack(spacing: 8) {
                        Image(systemName: "sparkles").font(.system(size: 11)).foregroundStyle(palette.accentAi)
                        Text(s("insights_ai.studio.ai_disabled_banner")).plumeFont(PlumeTypography.caption).foregroundStyle(palette.inkSecondary)
                        Spacer()
                        PlumeSubtlePillButton(title: s("insights_ai.drawer.open_settings"), prominentTint: palette.accentPrimary, horizontalPadding: 8) {
                            store.selectedSettingsTab = .ai; dismiss(); openSettings()
                        }
                    }
                    .padding(8).background(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm).fill(palette.surfaceSubtle))
                }
                if let errorMessage {
                    HStack(spacing: 8) {
                        Image(systemName: "exclamationmark.triangle.fill").font(.system(size: 11)).foregroundStyle(palette.accentDanger)
                        Text(errorMessage).plumeFont(PlumeTypography.caption).foregroundStyle(palette.accentDanger)
                    }
                    .padding(8).background(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm).fill(palette.accentDangerSoft))
                }
                if isGenerating && draft == nil {
                    HStack(spacing: 8) {
                        ProgressView().controlSize(.small)
                        Text(s("insights_ai.studio.generating")).plumeFont(PlumeTypography.callout).foregroundStyle(palette.inkSecondary)
                    }
                    .frame(maxWidth: .infinity, minHeight: 160)
                } else {
                    VStack(alignment: .leading, spacing: 5) {
                        Text(s("insights_ai.studio.subject_label")).plumeFont(PlumeTypography.caption).fontWeight(.semibold).foregroundStyle(palette.inkSecondary)
                        TextField("", text: $subjectText).textFieldStyle(.plain).plumeFont(PlumeTypography.callout).fontWeight(.medium)
                            .padding(8).background(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm).fill(palette.surfaceCard))
                            .overlay(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm).strokeBorder(palette.borderSubtle, lineWidth: 1))
                    }
                    VStack(alignment: .leading, spacing: 5) {
                        Text(s("insights_ai.studio.body_label")).plumeFont(PlumeTypography.caption).fontWeight(.semibold).foregroundStyle(palette.inkSecondary)
                        TextEditor(text: $bodyText).font(.system(size: 12.5)).scrollContentBackground(.hidden).padding(6).frame(minHeight: 180)
                            .background(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm).fill(palette.surfaceCard))
                            .overlay(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm).strokeBorder(palette.borderSubtle, lineWidth: 1))
                    }
                    metricGuardDetailStrip
                    backTranslationCard
                }
            }
            .padding(PlumeMetrics.space4)
        }
    }

    private var metricGuardSummaryPill: some View {
        let guardReport = metricGuard
        let ok = guardReport.allPreserved
        return HStack(spacing: 5) {
            Image(systemName: ok ? "checkmark.shield.fill" : "exclamationmark.shield.fill")
                .font(.system(size: 11, weight: .semibold))
                .foregroundStyle(ok ? palette.accentSuccess : palette.accentWarning)
            Text(sf(ok ? "insights_ai.guard.all_ok" : "insights_ai.guard.partial", Int64(guardReport.preservedCount), Int64(guardReport.totalCount)))
                .plumeFont(PlumeTypography.timestamp)
                .foregroundStyle(ok ? palette.accentSuccess : palette.accentWarning)
        }
    }

    private var metricGuardDetailStrip: some View {
        let guardReport = metricGuard
        return VStack(alignment: .leading, spacing: 6) {
            Text(s("insights_ai.guard.title")).plumeFont(PlumeTypography.sectionHeader).foregroundStyle(palette.inkTertiary)
            PlumeFlowLayout(horizontalSpacing: 6, verticalSpacing: 6) {
                ForEach(guardReport.items) { item in
                    HStack(spacing: 4) {
                        Image(systemName: item.isPreserved ? "checkmark.circle.fill" : "exclamationmark.circle.fill")
                            .font(.system(size: 10)).foregroundStyle(item.isPreserved ? palette.accentSuccess : palette.accentWarning)
                        Text("\(item.label): \(item.expectedToken)").font(.system(size: 10.5, weight: .medium)).monospacedDigit()
                            .foregroundStyle(item.isPreserved ? palette.inkPrimary : palette.accentWarning)
                    }
                    .padding(.horizontal, 7.5).padding(.vertical, 3)
                    .background(Capsule().fill(item.isPreserved ? palette.accentSuccessSoft : palette.accentWarningSoft))
                }
            }
        }
        .padding(9)
        .background(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm).fill(palette.surfaceSubtle))
        .overlay(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm).strokeBorder(palette.borderSubtle, lineWidth: 0.8))
    }

    private var backTranslationCard: some View {
        let sameLanguage = targetLanguage == uiLanguage
        return VStack(alignment: .leading, spacing: 7) {
            HStack {
                HStack(spacing: 6) {
                    Image(systemName: "arrow.left.arrow.right.circle.fill").font(.system(size: 11, weight: .semibold)).foregroundStyle(palette.accentOtp)
                    Text(s("insights_ai.studio.back_tr_title")).plumeFont(PlumeTypography.caption).fontWeight(.semibold).foregroundStyle(palette.inkPrimary)
                }
                Spacer()
                Button { triggerBackTranslation() } label: {
                    HStack(spacing: 4) {
                        if isVerifyingBackTranslation { ProgressView().controlSize(.mini).scaleEffect(0.7) }
                        else { Image(systemName: "arrow.clockwise").font(.system(size: 9.5, weight: .semibold)) }
                        Text(s("insights_ai.studio.back_tr_refresh")).font(.system(size: 10.5, weight: .medium))
                    }
                }
                .buttonStyle(SettingsActionButtonStyle(variant: .secondary, compact: true))
                .disabled(isVerifyingBackTranslation || bodyText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
            }
            if isVerifyingBackTranslation && backTranslationBody.isEmpty {
                Text(s("insights_ai.studio.back_tr_loading")).plumeFont(PlumeTypography.caption).foregroundStyle(palette.inkSecondary)
            } else if !backTranslationBody.isEmpty {
                if !backTranslationSubject.isEmpty {
                    Text(backTranslationSubject).plumeFont(PlumeTypography.caption).fontWeight(.semibold).foregroundStyle(palette.inkPrimary)
                }
                Text(backTranslationBody).plumeFont(PlumeTypography.caption).foregroundStyle(palette.inkSecondary)
                    .fixedSize(horizontal: false, vertical: true)
            } else {
                Text(s(sameLanguage ? "insights_ai.studio.back_tr_same_lang" : "insights_ai.studio.back_tr_empty"))
                    .plumeFont(PlumeTypography.caption).foregroundStyle(palette.inkTertiary)
            }
        }
        .padding(10)
        .background(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm).fill(palette.surfaceCard))
        .overlay(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm).strokeBorder(palette.borderSubtle, lineWidth: 1))
    }

    // MARK: - Async Generation, Cache & Back-Translation

    private func triggerGeneration(forceRefresh: Bool) {
        generateTask?.cancel()
        generateTask = Task { @MainActor in await runDigestGeneration(forceRefresh: forceRefresh) }
    }

    @MainActor
    private func runDigestGeneration(forceRefresh: Bool) async {
        errorMessage = nil
        isGenerating = true
        defer { isGenerating = false }

        let kind = selectedKind, tone = selectedTone, lang = targetLanguage, note = customNote

        if isDemoActive {
            applyDraft(InboxInsightsAiEngine.demoDigestDraft(
                report: report, scopeLabel: scopeLabel, kind: kind, tone: tone,
                targetLanguage: lang, customNote: note, localeCode: localeCode
            ))
            return
        }
        guard isAiEnabled else {
            applyDraft(InboxInsightsAiEngine.heuristicDigestDraft(
                report: report, scopeLabel: scopeLabel, kind: kind, tone: tone,
                targetLanguage: lang, customNote: note, localeCode: localeCode
            ))
            return
        }

        let cacheKey = InboxInsightsAiEngine.digestCacheKey(
            report: report, scopeLabel: scopeLabel, targetLanguage: lang, kind: kind, tone: tone, customNote: note
        )
        if !forceRefresh,
           let cachedJson = try? await store.client.getTranslationCache(key: cacheKey),
           var cached = InboxInsightsAiEngine.decodeCache(cachedJson, as: InboxInsightsAiDigestDraft.self) {
            guard !Task.isCancelled else { return }
            cached.fromCache = true
            applyDraft(cached)
            return
        }

        let glossary = InboxInsightsAiEngine.activeGlossaryEntries(report: report, isDemo: false, localeCode: localeCode)
        let instruction = InboxInsightsAiEngine.buildDigestInstruction(
            report: report, scopeLabel: scopeLabel, kind: kind, tone: tone, targetLanguage: lang,
            backTranslationLanguage: uiLanguage, customNote: note, glossaryEntries: glossary, localeCode: localeCode
        )

        do {
            let rawSubject: String, rawBody: String
            if let anchorId = store.selectedDetail?.summary.id ?? store.messages.first?.id {
                let res = try await store.client.aiDraftReply(messageId: anchorId, instruction: instruction, outputLanguage: lang.aiLanguageCode)
                rawSubject = res.subject; rawBody = res.body
            } else {
                let res = try await store.client.aiCompleteText(
                    system: kind.localizedTitle(localeCode: localeCode),
                    prompt: instruction,
                    scenario: "compose",
                    outputLanguage: lang.aiLanguageCode,
                    responseFormat: "json",
                    glossary: nil
                )
                rawSubject = ""; rawBody = res.text
            }
            guard !Task.isCancelled else { return }

            var parsed = InboxInsightsAiEngine.parseDigestResponse(
                rawBody: rawBody, rawSubject: rawSubject, report: report, scopeLabel: scopeLabel,
                kind: kind, tone: tone, targetLanguage: lang, customNote: note, localeCode: localeCode
            )
            if lang != uiLanguage && (parsed.backTranslationBody ?? "").isEmpty,
               let bt = try? await store.client.aiTranslateText(
                   subject: parsed.subject, body: parsed.body, targetLanguage: uiLanguage.aiLanguageCode
               ), !Task.isCancelled {
                parsed.backTranslationSubject = bt.translatedSubject
                parsed.backTranslationBody = bt.translatedBody
            }
            guard !Task.isCancelled else { return }
            applyDraft(parsed)

            if !parsed.isHeuristicFallback, let encoded = InboxInsightsAiEngine.encodeCache(parsed) {
                try? await store.client.setTranslationCache(key: cacheKey, contentJson: encoded)
            }
        } catch {
            guard !Task.isCancelled else { return }
            errorMessage = error.localizedDescription
        }
    }

    private func triggerBackTranslation() {
        backTranslateTask?.cancel()
        backTranslateTask = Task { @MainActor in await runBackTranslation() }
    }

    @MainActor
    private func runBackTranslation() async {
        isVerifyingBackTranslation = true
        defer { isVerifyingBackTranslation = false }

        if isDemoActive || !isAiEnabled {
            let fallback = InboxInsightsAiEngine.heuristicDigestDraft(
                report: report, scopeLabel: scopeLabel, kind: selectedKind, tone: selectedTone,
                targetLanguage: uiLanguage, customNote: customNote, localeCode: localeCode
            )
            backTranslationSubject = fallback.subject
            backTranslationBody = fallback.body
            return
        }
        do {
            let tr = try await store.client.aiTranslateText(subject: subjectText, body: bodyText, targetLanguage: uiLanguage.aiLanguageCode)
            guard !Task.isCancelled else { return }
            backTranslationSubject = tr.translatedSubject
            backTranslationBody = tr.translatedBody
        } catch {
            guard !Task.isCancelled else { return }
            errorMessage = error.localizedDescription
        }
    }

    private func applyDraft(_ newDraft: InboxInsightsAiDigestDraft) {
        draft = newDraft
        subjectText = newDraft.subject
        bodyText = newDraft.body
        backTranslationSubject = newDraft.backTranslationSubject ?? ""
        backTranslationBody = newDraft.backTranslationBody ?? ""
    }

    private func copyBilingualMarkdown() {
        let currentDraft = InboxInsightsAiDigestDraft(
            kind: selectedKind, tone: selectedTone, targetLanguage: targetLanguage,
            subject: subjectText, body: bodyText,
            backTranslationSubject: backTranslationSubject.isEmpty ? nil : backTranslationSubject,
            backTranslationBody: backTranslationBody.isEmpty ? nil : backTranslationBody,
            isHeuristicFallback: draft?.isHeuristicFallback ?? false,
            isDemoFallback: draft?.isDemoFallback ?? isDemoActive
        )
        let markdown = InboxInsightsAiEngine.formatBilingualMarkdown(
            draft: currentDraft, report: report, scopeLabel: scopeLabel, localeCode: localeCode
        )
        NSPasteboard.general.clearContents()
        NSPasteboard.general.setString(markdown, forType: .string)

        copyFeedbackTask?.cancel()
        withAnimation(PlumeMotion.adaptive(PlumeMotion.snappy, reduceMotion: reduceMotion)) { copiedFeedback = true }
        copyFeedbackTask = Task {
            try? await Task.sleep(for: .seconds(2))
            guard !Task.isCancelled else { return }
            withAnimation(PlumeMotion.adaptive(PlumeMotion.snappy, reduceMotion: reduceMotion)) { copiedFeedback = false }
        }
    }
}
