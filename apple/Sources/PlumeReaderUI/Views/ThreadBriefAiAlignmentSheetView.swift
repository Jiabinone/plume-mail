import AppKit
import PlumeAppCore
import PlumeClient
import PlumeModels
import PlumeReaderKit
import SwiftUI

/// 820×580 Cross-Language Alignment & Follow-Up Reply Studio sheet allowing users
/// to pick decisions and blocking open loops, choose intent/tone/language, verify
/// back-translation and Fact Guard preservation, and hand off into Compose.
struct ThreadBriefAiAlignmentSheetView: View {
    @Bindable var store: AppStore
    let brief: ThreadExecutiveBrief
    let report: ThreadAiSynthesisReport?
    let isLoadingReport: Bool
    let initialTargetLanguage: TranslationTargetLanguage
    let isDemoActive: Bool
    let onEnsureReport: () -> Void
    let onDraftAppliedToCompose: () -> Void

    @Environment(\.dismiss) private var dismiss
    @Environment(\.openWindow) private var openWindow
    @Environment(\.openSettings) private var openSettings
    @Environment(\.plumePalette) private var palette
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    @State private var intent: ThreadAiAlignmentIntent = .alignmentRecap
    @State private var tone: ThreadAiAlignmentTone = .executiveConcise
    @State private var targetLanguage: TranslationTargetLanguage = .en
    @State private var replyAll: Bool = true
    @State private var selectedDecisionIds: Set<String> = []
    @State private var selectedOpenLoopIds: Set<String> = []
    @State private var didSeedSelection: Bool = false
    @State private var draft: ThreadAiAlignmentDraft? = nil
    @State private var isGenerating: Bool = false
    @State private var errorMessage: String? = nil
    @State private var isBackTranslationExpanded: Bool = true
    @State private var didCopyDraft: Bool = false
    @State private var generationTask: Task<Void, Never>? = nil
    @State private var copyResetTask: Task<Void, Never>? = nil

    private var localeCode: String { store.effectiveLocaleCode }
    private var uiLanguage: TranslationTargetLanguage { TranslationTargetLanguage.from(code: localeCode) }
    private var canGenerate: Bool { store.settings.ai.enabled || isDemoActive }

    private var activeReport: ThreadAiSynthesisReport {
        if let report { return report }
        let ordered = ThreadTimelineHelper.orderedChronologically(store.threadMessages)
        if isDemoActive {
            return ThreadBriefAiEngine.demoSynthesisReport(
                brief: brief,
                messages: ordered,
                targetLanguage: targetLanguage,
                localeCode: localeCode
            )
        }
        return ThreadBriefAiEngine.heuristicSynthesis(
            from: brief,
            messages: ordered,
            targetLanguage: targetLanguage,
            localeCode: localeCode
        )
    }

    private func s(_ key: String) -> String {
        ThreadBriefAiL10n.string(key, localeCode: localeCode)
    }

    private func sf(_ key: String, _ args: CVarArg...) -> String {
        String(
            format: ThreadBriefAiL10n.string(key, localeCode: localeCode),
            locale: Locale(identifier: localeCode),
            arguments: args
        )
    }

    var body: some View {
        VStack(spacing: 0) {
            headerBar
            Rectangle().fill(palette.borderSubtle).frame(height: 1)
            HStack(spacing: 0) {
                leftControlsColumn.frame(width: 312)
                Rectangle().fill(palette.borderSubtle).frame(width: 1)
                rightDraftColumn.frame(maxWidth: .infinity, maxHeight: .infinity)
            }
            Rectangle().fill(palette.borderSubtle).frame(height: 1)
            footerBar
        }
        .frame(width: 820, height: 580)
        .background(palette.canvasDetail)
        .onAppear {
            targetLanguage = initialTargetLanguage
            if report == nil && !isLoadingReport {
                onEnsureReport()
            }
            seedSelectionIfNeeded(from: activeReport)
            if isDemoActive && draft == nil {
                triggerGenerate()
            }
        }
        .onChange(of: report) { _, newReport in
            if let newReport {
                didSeedSelection = false
                seedSelectionIfNeeded(from: newReport)
            }
        }
        .onDisappear {
            generationTask?.cancel(); generationTask = nil
            copyResetTask?.cancel(); copyResetTask = nil
        }
    }

    // MARK: - Header & Footer

    private var headerBar: some View {
        HStack(spacing: PlumeMetrics.space3) {
            ZStack {
                PlumeMetrics.roundedShape(PlumeMetrics.radiusSm + 1).fill(palette.accentAiSoft)
                PlumeMetrics.roundedShape(PlumeMetrics.radiusSm + 1)
                    .strokeBorder(palette.accentAi.opacity(palette.isDark ? 0.36 : 0.22), lineWidth: 1)
                Image(systemName: "paperplane.circle.fill")
                    .font(.system(size: 13.5, weight: .semibold))
                    .foregroundStyle(palette.accentAi)
            }
            .frame(width: 30, height: 30)

            VStack(alignment: .leading, spacing: 1.5) {
                Text(s("tb_ai.studio.title"))
                    .plumeFont(PlumeTypography.cardTitle)
                    .foregroundStyle(palette.inkPrimary)
                    .lineLimit(1)
                Text(s("tb_ai.studio.subtitle"))
                    .plumeFont(PlumeTypography.caption)
                    .foregroundStyle(palette.inkSecondary)
                    .lineLimit(1)
            }

            Spacer(minLength: PlumeMetrics.space2)

            Button { dismiss() } label: {
                Text(s("tb_ai.studio.close"))
                    .plumeFont(PlumeTypography.caption)
                    .fontWeight(.medium)
            }
            .buttonStyle(SettingsActionButtonStyle(variant: .secondary, compact: true))
            .keyboardShortcut(.escape, modifiers: [])
        }
        .padding(.horizontal, PlumeMetrics.space4)
        .padding(.vertical, PlumeMetrics.space2 + 2)
        .background(palette.canvasDetail)
    }

    private var footerBar: some View {
        HStack(spacing: PlumeMetrics.space2) {
            if !canGenerate {
                HStack(spacing: 6) {
                    Image(systemName: "sparkles").font(.system(size: 11)).foregroundStyle(palette.accentAi)
                    Text(s("tb_ai.studio.ai_disabled"))
                        .font(.system(size: 10.5))
                        .foregroundStyle(palette.inkSecondary)
                        .lineLimit(1)
                    Button(s("tb_ai.drawer.open_ai_settings")) {
                        dismiss()
                        store.selectedSettingsTab = .ai
                        openSettings()
                    }
                    .buttonStyle(SettingsActionButtonStyle(variant: .secondary, compact: true))
                }
            }
            Spacer(minLength: PlumeMetrics.space2)

            Button { copyDraft() } label: {
                Label(
                    s(didCopyDraft ? "tb_ai.studio.copied_draft" : "tb_ai.studio.copy_draft"),
                    systemImage: didCopyDraft ? "checkmark" : "doc.on.doc"
                )
                .plumeFont(PlumeTypography.caption)
                .fontWeight(.medium)
            }
            .buttonStyle(SettingsActionButtonStyle(variant: .secondary, compact: true))
            .disabled(draft == nil)

            Button { openInCompose() } label: {
                Label(s("tb_ai.studio.open_compose"), systemImage: "paperplane.fill")
                    .plumeFont(PlumeTypography.caption)
                    .fontWeight(.semibold)
            }
            .buttonStyle(SettingsActionButtonStyle(variant: .primary, compact: true))
            .disabled(draft == nil)
        }
        .padding(.horizontal, PlumeMetrics.space4)
        .padding(.vertical, PlumeMetrics.space2 + 2)
        .background(palette.surfaceCard)
    }

    // MARK: - Left Controls

    private var leftControlsColumn: some View {
        let curReport = activeReport
        return ScrollView(.vertical, showsIndicators: true) {
            VStack(alignment: .leading, spacing: PlumeMetrics.space3) {
                intentPickerSection
                toneAndLanguageSection
                decisionsChecklistSection(report: curReport)
                openLoopsChecklistSection(report: curReport)

                Button { triggerGenerate() } label: {
                    HStack(spacing: 5) {
                        if isGenerating {
                            ProgressView().controlSize(.mini).scaleEffect(0.75)
                        } else {
                            Image(systemName: "sparkles").font(.system(size: 11, weight: .semibold))
                        }
                        Text(s(draft == nil ? "tb_ai.studio.generate" : "tb_ai.studio.regenerate"))
                            .plumeFont(PlumeTypography.caption)
                            .fontWeight(.semibold)
                    }
                    .frame(maxWidth: .infinity)
                }
                .buttonStyle(SettingsActionButtonStyle(variant: .primary, compact: true))
                .disabled(isGenerating || !canGenerate)
            }
            .padding(PlumeMetrics.space3)
        }
        .background(palette.surfaceCard.opacity(0.65))
    }

    private var intentPickerSection: some View {
        VStack(alignment: .leading, spacing: 5) {
            Text(s("tb_ai.studio.intent_label"))
                .font(.system(size: 10.5, weight: .semibold))
                .foregroundStyle(palette.inkTertiary)
            ForEach(ThreadAiAlignmentIntent.allCases) { item in
                let isActive = intent == item
                Button {
                    PlumeMotion.perform(PlumeMotion.snappy, reduceMotion: reduceMotion) { intent = item }
                } label: {
                    HStack(spacing: 7) {
                        Image(systemName: item.systemImage)
                            .font(.system(size: 11, weight: .semibold))
                            .foregroundStyle(isActive ? palette.accentPrimary : palette.inkSecondary)
                        VStack(alignment: .leading, spacing: 1) {
                            Text(item.localizedTitle(localeCode: localeCode))
                                .font(.system(size: 11, weight: isActive ? .semibold : .medium))
                                .foregroundStyle(palette.inkPrimary)
                            Text(item.localizedDescription(localeCode: localeCode))
                                .font(.system(size: 9.5))
                                .foregroundStyle(palette.inkSecondary)
                                .lineLimit(1)
                        }
                        Spacer(minLength: 0)
                    }
                    .padding(.horizontal, 8)
                    .padding(.vertical, 5.5)
                    .background(
                        PlumeMetrics.roundedShape(PlumeMetrics.radiusXs)
                            .fill(isActive ? palette.accentPrimarySoft : palette.surfaceSubtle.opacity(0.6))
                    )
                    .overlay(
                        PlumeMetrics.roundedShape(PlumeMetrics.radiusXs)
                            .strokeBorder(isActive ? palette.accentPrimary.opacity(0.42) : palette.borderSubtle, lineWidth: 0.75)
                    )
                }
                .buttonStyle(.plain)
                .focusEffectDisabled()
            }
        }
    }

    private var toneAndLanguageSection: some View {
        VStack(alignment: .leading, spacing: 8) {
            VStack(alignment: .leading, spacing: 4) {
                Text(s("tb_ai.studio.tone_label"))
                    .font(.system(size: 10.5, weight: .semibold))
                    .foregroundStyle(palette.inkTertiary)
                HStack(spacing: 4) {
                    ForEach(ThreadAiAlignmentTone.allCases) { item in
                        let isActive = tone == item
                        Button { tone = item } label: {
                            Text(item.localizedTitle(localeCode: localeCode))
                                .font(.system(size: 10, weight: isActive ? .semibold : .medium))
                                .foregroundStyle(isActive ? palette.inkOnAccent : palette.inkSecondary)
                                .padding(.horizontal, 7)
                                .padding(.vertical, 3.5)
                                .background(Capsule().fill(isActive ? palette.accentPrimary : palette.surfaceSubtle))
                        }
                        .buttonStyle(.plain)
                        .focusEffectDisabled()
                    }
                }
            }

            HStack(spacing: 10) {
                VStack(alignment: .leading, spacing: 3) {
                    Text(s("tb_ai.studio.lang_label"))
                        .font(.system(size: 10.5, weight: .semibold))
                        .foregroundStyle(palette.inkTertiary)
                    Picker("", selection: $targetLanguage) {
                        ForEach(TranslationTargetLanguage.allCases) { lang in
                            Text(lang.nativeName).tag(lang)
                        }
                    }
                    .labelsHidden()
                    .controlSize(.small)
                }

                Spacer(minLength: 4)

                Toggle(s("tb_ai.studio.reply_all"), isOn: $replyAll)
                    .toggleStyle(.checkbox)
                    .controlSize(.mini)
                    .font(.system(size: 10.5))
                    .padding(.top, 14)
            }
        }
    }

    private func decisionsChecklistSection(report: ThreadAiSynthesisReport) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            HStack {
                Text(sf("tb_ai.studio.select_decisions", Int64(selectedDecisionIds.count), Int64(report.decisions.count)))
                    .font(.system(size: 10.5, weight: .semibold))
                    .foregroundStyle(palette.inkTertiary)
                Spacer()
                if !report.decisions.isEmpty {
                    Button(s("tb_ai.studio.select_all")) {
                        selectedDecisionIds = Set(report.decisions.map(\.id))
                    }
                    .buttonStyle(.plain)
                    .font(.system(size: 10, weight: .semibold))
                    .foregroundStyle(palette.accentPrimary)
                    Button(s("tb_ai.studio.select_none")) {
                        selectedDecisionIds.removeAll()
                    }
                    .buttonStyle(.plain)
                    .font(.system(size: 10))
                    .foregroundStyle(palette.inkSecondary)
                }
            }
            ForEach(report.decisions) { dec in
                let isOn = selectedDecisionIds.contains(dec.id)
                Toggle(isOn: Binding(
                    get: { isOn },
                    set: { checked in
                        if checked { selectedDecisionIds.insert(dec.id) } else { selectedDecisionIds.remove(dec.id) }
                    }
                )) {
                    Text(dec.summary)
                        .font(.system(size: 10.5))
                        .foregroundStyle(palette.inkPrimary)
                        .lineLimit(2)
                }
                .toggleStyle(.checkbox)
                .controlSize(.mini)
            }
        }
    }

    private func openLoopsChecklistSection(report: ThreadAiSynthesisReport) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            HStack {
                Text(sf("tb_ai.studio.select_loops", Int64(selectedOpenLoopIds.count), Int64(report.openLoops.count)))
                    .font(.system(size: 10.5, weight: .semibold))
                    .foregroundStyle(palette.inkTertiary)
                Spacer()
                if !report.openLoops.isEmpty {
                    Button(s("tb_ai.studio.select_all")) {
                        selectedOpenLoopIds = Set(report.openLoops.map(\.id))
                    }
                    .buttonStyle(.plain)
                    .font(.system(size: 10, weight: .semibold))
                    .foregroundStyle(palette.accentPrimary)
                    Button(s("tb_ai.studio.select_none")) {
                        selectedOpenLoopIds.removeAll()
                    }
                    .buttonStyle(.plain)
                    .font(.system(size: 10))
                    .foregroundStyle(palette.inkSecondary)
                }
            }
            ForEach(report.openLoops) { loop in
                let isOn = selectedOpenLoopIds.contains(loop.id)
                Toggle(isOn: Binding(
                    get: { isOn },
                    set: { checked in
                        if checked { selectedOpenLoopIds.insert(loop.id) } else { selectedOpenLoopIds.remove(loop.id) }
                    }
                )) {
                    HStack(spacing: 4) {
                        Text(loop.question)
                            .font(.system(size: 10.5))
                            .foregroundStyle(palette.inkPrimary)
                            .lineLimit(2)
                        if loop.status == .resolvedCrossLingually {
                            Text("✓")
                                .font(.system(size: 9.5, weight: .bold))
                                .foregroundStyle(palette.accentSuccess)
                        }
                    }
                }
                .toggleStyle(.checkbox)
                .controlSize(.mini)
            }
        }
    }

    // MARK: - Right Draft Column

    @ViewBuilder
    private var rightDraftColumn: some View {
        if isGenerating {
            VStack(spacing: PlumeMetrics.space2) {
                ProgressView().controlSize(.regular)
                Text(s("tb_ai.studio.generating"))
                    .plumeFont(PlumeTypography.caption)
                    .foregroundStyle(palette.inkSecondary)
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        } else if let errorMessage {
            VStack(spacing: PlumeMetrics.space2) {
                Image(systemName: "exclamationmark.triangle.fill")
                    .font(.system(size: 20, weight: .semibold))
                    .foregroundStyle(palette.accentDanger)
                Text(errorMessage)
                    .plumeFont(PlumeTypography.caption)
                    .foregroundStyle(palette.accentDanger)
                    .multilineTextAlignment(.center)
                    .padding(.horizontal, PlumeMetrics.space4)
                Button(s("tb_ai.drawer.retry")) { triggerGenerate() }
                    .buttonStyle(SettingsActionButtonStyle(variant: .secondary, compact: true))
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        } else if let activeDraft = draft {
            let curReport = activeReport
            let pickedDecisions = curReport.decisions.filter { selectedDecisionIds.contains($0.id) }
            let pickedLoops = curReport.openLoops.filter { selectedOpenLoopIds.contains($0.id) }
            let liveGuard = ThreadBriefAiEngine.verifyFactPreservation(
                decisions: pickedDecisions,
                openLoops: pickedLoops,
                commitments: curReport.commitments,
                draftBody: "\(activeDraft.subject)\n\(activeDraft.body)"
            )

            ScrollView(.vertical, showsIndicators: true) {
                VStack(alignment: .leading, spacing: PlumeMetrics.space2 + 2) {
                    VStack(alignment: .leading, spacing: 3) {
                        Text(s("tb_ai.studio.subject_label"))
                            .font(.system(size: 10, weight: .semibold))
                            .foregroundStyle(palette.inkTertiary)
                        TextField("", text: Binding(
                            get: { draft?.subject ?? "" },
                            set: { draft?.subject = $0 }
                        ))
                        .textFieldStyle(.plain)
                        .font(.system(size: 12, weight: .medium))
                        .padding(.horizontal, 8)
                        .padding(.vertical, 5)
                        .background(PlumeMetrics.roundedShape(PlumeMetrics.radiusXs).fill(palette.surfaceCard))
                        .overlay(PlumeMetrics.roundedShape(PlumeMetrics.radiusXs).strokeBorder(palette.borderSubtle, lineWidth: 1))
                    }

                    VStack(alignment: .leading, spacing: 3) {
                        Text(sf("tb_ai.studio.body_label", activeDraft.targetLanguage.nativeName))
                            .font(.system(size: 10, weight: .semibold))
                            .foregroundStyle(palette.inkTertiary)
                        TextEditor(text: Binding(
                            get: { draft?.body ?? "" },
                            set: { draft?.body = $0 }
                        ))
                        .font(.system(size: 11.5))
                        .scrollContentBackground(.hidden)
                        .padding(6)
                        .frame(minHeight: 205, maxHeight: 260)
                        .background(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm).fill(palette.surfaceCard))
                        .overlay(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm).strokeBorder(palette.borderSubtle, lineWidth: 1))
                    }

                    if let backBody = activeDraft.backTranslationBody, !backBody.isEmpty {
                        DisclosureGroup(isExpanded: $isBackTranslationExpanded) {
                            VStack(alignment: .leading, spacing: 3) {
                                if let backSubj = activeDraft.backTranslationSubject, !backSubj.isEmpty {
                                    Text(sf("tb_ai.studio.back_translation_subject", backSubj))
                                        .font(.system(size: 10.5, weight: .semibold))
                                        .foregroundStyle(palette.inkPrimary)
                                }
                                Text(backBody)
                                    .font(.system(size: 11))
                                    .foregroundStyle(palette.inkSecondary)
                                    .fixedSize(horizontal: false, vertical: true)
                                    .textSelection(.enabled)
                            }
                            .padding(.top, 4)
                        } label: {
                            HStack(spacing: 5) {
                                Image(systemName: "character.bubble").font(.system(size: 10, weight: .semibold)).foregroundStyle(palette.accentAi)
                                Text(sf("tb_ai.studio.back_translation_toggle", uiLanguage.nativeName))
                                    .font(.system(size: 10.5, weight: .semibold))
                                    .foregroundStyle(palette.inkPrimary)
                            }
                        }
                        .padding(8)
                        .background(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm).fill(palette.accentAiSoft.opacity(0.45)))
                        .overlay(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm).strokeBorder(palette.accentAi.opacity(0.22), lineWidth: 0.75))
                    }

                    factGuardBanner(liveGuard)
                }
                .padding(PlumeMetrics.space3)
            }
        } else {
            VStack(spacing: PlumeMetrics.space2) {
                Image(systemName: "envelope.open.fill")
                    .font(.system(size: 22, weight: .medium))
                    .foregroundStyle(palette.accentAi)
                Text(s("tb_ai.studio.empty_hint"))
                    .plumeFont(PlumeTypography.caption)
                    .foregroundStyle(palette.inkSecondary)
                    .multilineTextAlignment(.center)
                    .padding(.horizontal, PlumeMetrics.space4)
                Button(s("tb_ai.studio.generate")) { triggerGenerate() }
                    .buttonStyle(SettingsActionButtonStyle(variant: .primary, compact: true))
                    .disabled(!canGenerate)
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
    }

    private func factGuardBanner(_ check: ThreadAiFactGuardResult) -> some View {
        let label: String = {
            if check.checkedFacts.isEmpty {
                return s("tb_ai.studio.fact_guard.none")
            }
            if check.isClean {
                return sf("tb_ai.studio.fact_guard.clean", Int64(check.preservedFacts.count), Int64(check.checkedFacts.count))
            }
            return sf("tb_ai.studio.fact_guard.missing", check.missingFacts.joined(separator: ", "))
        }()
        let tint = check.isClean ? palette.accentSuccess : palette.accentWarning

        return HStack(spacing: 6) {
            Image(systemName: check.isClean ? "checkmark.shield.fill" : "exclamationmark.triangle.fill")
                .font(.system(size: 10.5, weight: .semibold))
                .foregroundStyle(tint)
            Text(label)
                .font(.system(size: 10.5, weight: .medium))
                .foregroundStyle(tint)
                .fixedSize(horizontal: false, vertical: true)
            Spacer(minLength: 0)
        }
        .padding(8)
        .background(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm).fill(palette.surfaceSubtle.opacity(0.75)))
        .overlay(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm).strokeBorder(palette.borderSubtle, lineWidth: 0.75))
    }

    // MARK: - Actions

    private func seedSelectionIfNeeded(from report: ThreadAiSynthesisReport) {
        guard !didSeedSelection else { return }
        didSeedSelection = true
        selectedDecisionIds = Set(report.decisions.filter { $0.status != .contested }.map(\.id))
        selectedOpenLoopIds = Set(report.openLoops.filter { $0.status != .resolvedCrossLingually }.map(\.id))
    }

    private func triggerGenerate() {
        generationTask?.cancel()
        errorMessage = nil

        let curReport = activeReport
        let chosenIntent = intent
        let chosenTone = tone
        let chosenLang = targetLanguage
        let chosenReplyAll = replyAll
        let pickedDecs = selectedDecisionIds
        let pickedLoops = selectedOpenLoopIds

        if isDemoActive {
            draft = ThreadBriefAiEngine.demoAlignmentDraft(
                report: curReport,
                selectedDecisionIds: pickedDecs,
                selectedOpenLoopIds: pickedLoops,
                intent: chosenIntent,
                tone: chosenTone,
                targetLanguage: chosenLang,
                replyAll: chosenReplyAll,
                localeCode: localeCode
            )
            return
        }

        guard store.settings.ai.enabled else { return }

        let corpus = [
            curReport.headline,
            curReport.executiveTldr,
            curReport.decisions.map(\.summary).joined(separator: "\n"),
            curReport.openLoops.map(\.question).joined(separator: "\n"),
        ].joined(separator: "\n")
        let glossary = ThreadBriefAiEngine.activeGlossaryEntries(
            matching: corpus,
            isDemo: isDemoActive,
            localeCode: localeCode
        )

        let prompt = ThreadBriefAiEngine.buildAlignmentDraftPrompt(
            report: curReport,
            selectedDecisionIds: pickedDecs,
            selectedOpenLoopIds: pickedLoops,
            intent: chosenIntent,
            tone: chosenTone,
            targetLanguage: chosenLang,
            uiLocale: localeCode,
            glossaryEntries: glossary.entries,
            replyAll: chosenReplyAll
        )

        let ordered = ThreadTimelineHelper.orderedChronologically(store.threadMessages)
        guard let anchorId = ordered.last?.id
            ?? store.selectedDetail?.summary.id
            ?? curReport.decisions.first?.sourceMessageId
            ?? curReport.openLoops.first?.sourceMessageId
        else { return }

        isGenerating = true
        generationTask = Task { @MainActor in
            defer { isGenerating = false }
            do {
                let res = try await store.client.aiDraftReply(
                    messageId: anchorId,
                    instruction: prompt,
                    outputLanguage: chosenLang.aiLanguageCode
                )
                guard !Task.isCancelled else { return }
                var parsed = ThreadBriefAiEngine.parseAlignmentDraftResponse(
                    rawBody: res.body,
                    rawSubject: res.subject,
                    report: curReport,
                    selectedDecisionIds: pickedDecs,
                    selectedOpenLoopIds: pickedLoops,
                    intent: chosenIntent,
                    tone: chosenTone,
                    targetLanguage: chosenLang,
                    replyAll: chosenReplyAll
                )
                if (parsed.backTranslationBody ?? "").isEmpty && chosenLang != uiLanguage {
                    if let back = try? await store.client.aiTranslateText(
                        subject: parsed.subject,
                        body: parsed.body,
                        targetLanguage: uiLanguage.aiLanguageCode
                    ), !Task.isCancelled {
                        let backBody = back.translatedBody.trimmingCharacters(in: .whitespacesAndNewlines)
                        let backSubj = back.translatedSubject.trimmingCharacters(in: .whitespacesAndNewlines)
                        parsed = ThreadAiAlignmentDraft(
                            intent: parsed.intent,
                            tone: parsed.tone,
                            targetLanguage: parsed.targetLanguage,
                            replyAll: parsed.replyAll,
                            subject: parsed.subject,
                            body: parsed.body,
                            backTranslationSubject: backSubj.isEmpty ? nil : backSubj,
                            backTranslationBody: backBody.isEmpty ? nil : backBody,
                            factGuard: parsed.factGuard,
                            isDemo: parsed.isDemo,
                            generatedAtTs: parsed.generatedAtTs
                        )
                    }
                }
                guard !Task.isCancelled else { return }
                draft = parsed
            } catch {
                guard !Task.isCancelled else { return }
                errorMessage = error.localizedDescription
            }
        }
    }

    private func copyDraft() {
        guard let activeDraft = draft else { return }
        NSPasteboard.general.clearContents()
        NSPasteboard.general.setString("\(activeDraft.subject)\n\n\(activeDraft.body)", forType: .string)
        PlumeMotion.perform(PlumeMotion.snappy, reduceMotion: reduceMotion) { didCopyDraft = true }
        copyResetTask?.cancel()
        copyResetTask = Task { @MainActor in
            try? await Task.sleep(for: .seconds(1.6))
            guard !Task.isCancelled else { return }
            PlumeMotion.perform(PlumeMotion.hover, reduceMotion: reduceMotion) { didCopyDraft = false }
        }
    }

    private func openInCompose() {
        guard let activeDraft = draft else { return }
        if let detail = store.selectedDetail {
            store.prepareReply(detail: detail, replyAll: activeDraft.replyAll)
            let acctId = store.composeState.accountId.isEmpty ? (store.accounts.first?.id ?? "") : store.composeState.accountId
            store.composeState.accountId = acctId
            store.composeState.subject = activeDraft.subject
            store.composeState.body = ComposeSignatureHelper.applyInitialSignature(
                body: activeDraft.body,
                signature: store.signatureForAccount(id: acctId, context: .reply)
            )
            store.composeState.suggestedTranslateLanguage = activeDraft.targetLanguage
        } else {
            store.prepareNewCompose()
            let acctId = store.composeState.accountId.isEmpty ? (store.accounts.first?.id ?? "") : store.composeState.accountId
            store.composeState.accountId = acctId
            store.composeState.subject = activeDraft.subject
            store.composeState.body = ComposeSignatureHelper.applyInitialSignature(
                body: activeDraft.body,
                signature: store.signatureForAccount(id: acctId, context: .newMessage)
            )
            store.composeState.suggestedTranslateLanguage = activeDraft.targetLanguage
        }
        openWindow(id: "compose")
        onDraftAppliedToCompose()
    }
}
