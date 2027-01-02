#if canImport(AppKit)
import AppKit
#endif
import PlumeAppCore
import PlumeClient
import PlumeModels
import PlumeTriageKit
import SwiftUI

package struct OutboxRecoveryAiStudioSheetView: View {
    private enum StudioTab: String, CaseIterable, Identifiable {
        case diagnosis
        case apology
        case ticket

        var id: String { rawValue }
    }

    @Bindable package var store: AppStore
    package let item: OutboxItem
    package let initialDiagnosis: OutboxRecoveryAiDiagnosis
    package let isDemoActive: Bool
    package let onRetryNow: () -> Void
    package let onRestoreDraft: () -> Void

    @Environment(\.dismiss) private var dismiss
    @Environment(\.openSettings) private var openSettings
    @Environment(\.plumePalette) private var palette
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    @State private var activeTab: StudioTab = .diagnosis
    @State private var diagnosis: OutboxRecoveryAiDiagnosis
    @State private var courtesyLanguage: OutboxAiExportLanguage
    @State private var courtesyTone: OutboxAiTone
    @State private var courtesyNote: String = ""
    @State private var draftSubject: String
    @State private var draftBody: String
    @State private var backTranslation: String
    @State private var fidelitySummary: String
    @State private var isDraftingCourtesy: Bool = false
    @State private var courtesyError: String? = nil

    @State private var ticketLanguage: OutboxAiExportLanguage
    @State private var ticketMarkdown: String = ""
    @State private var isTranslatingTicket: Bool = false

    @State private var copiedTag: String? = nil
    @State private var copyResetTask: Task<Void, Never>? = nil
    @State private var courtesyTask: Task<Void, Never>? = nil

    private var localeCode: String { store.effectiveLocaleCode }

    package init(
        store: AppStore,
        item: OutboxItem,
        initialDiagnosis: OutboxRecoveryAiDiagnosis,
        isDemoActive: Bool,
        onRetryNow: @escaping () -> Void,
        onRestoreDraft: @escaping () -> Void
    ) {
        self.store = store
        self.item = item
        self.initialDiagnosis = initialDiagnosis
        self.isDemoActive = isDemoActive
        self.onRetryNow = onRetryNow
        self.onRestoreDraft = onRestoreDraft
        self._diagnosis = State(initialValue: initialDiagnosis)
        let defaultDraft = initialDiagnosis.defaultCourtesyDraft
        self._courtesyLanguage = State(initialValue: defaultDraft.targetLanguage)
        self._courtesyTone = State(initialValue: defaultDraft.tone)
        self._draftSubject = State(initialValue: defaultDraft.subject)
        self._draftBody = State(initialValue: defaultDraft.body)
        self._backTranslation = State(initialValue: defaultDraft.backTranslation)
        self._fidelitySummary = State(initialValue: defaultDraft.fidelitySummary)
        self._ticketLanguage = State(initialValue: OutboxAiExportLanguage.from(code: store.effectiveLocaleCode))
    }

    private func t(_ key: String) -> String {
        OutboxRecoveryAiL10n.string(key, localeCode: localeCode)
    }

    private func tf(_ key: String, _ args: CVarArg...) -> String {
        let template = t(key)
        return String(format: template, locale: Locale(identifier: localeCode), arguments: args)
    }

    package var body: some View {
        VStack(spacing: 0) {
            headerBar
            hairlineDivider
            tabBar
            hairlineDivider

            Group {
                switch activeTab {
                case .diagnosis:
                    diagnosisTabContent
                case .apology:
                    apologyTabContent
                case .ticket:
                    ticketTabContent
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)

            hairlineDivider
            footerBar
        }
        .frame(width: 780, height: 580)
        .background(palette.canvasDetail)
        .onExitCommand { dismiss() }
        .onAppear {
            if ticketMarkdown.isEmpty {
                regenerateLocalTicket()
            }
        }
        .onChange(of: courtesyLanguage) { _, _ in
            applyLocalCourtesyDraft()
        }
        .onChange(of: courtesyTone) { _, _ in
            applyLocalCourtesyDraft()
        }
        .onChange(of: ticketLanguage) { _, _ in
            regenerateLocalTicket()
        }
        .onDisappear {
            copyResetTask?.cancel()
            courtesyTask?.cancel()
        }
    }

    private var hairlineDivider: some View {
        Rectangle().fill(palette.borderSubtle).frame(height: 1)
    }

    // MARK: - Header & Tabs

    private var headerBar: some View {
        HStack(spacing: PlumeMetrics.space3) {
            ZStack {
                PlumeMetrics.roundedShape(PlumeMetrics.radiusSm)
                    .fill(palette.accentAiSoft)
                    .frame(width: 34, height: 34)
                Image(systemName: "stethoscope")
                    .font(.system(size: 15, weight: .semibold))
                    .foregroundStyle(palette.accentAi)
            }

            VStack(alignment: .leading, spacing: 2) {
                Text(t("outbox_ai.studio.title"))
                    .plumeFont(PlumeTypography.windowTitle)
                    .foregroundStyle(palette.inkPrimary)
                    .lineLimit(1)
                Text(t("outbox_ai.studio.subtitle"))
                    .plumeFont(PlumeTypography.caption)
                    .foregroundStyle(palette.inkSecondary)
                    .lineLimit(1)
            }

            Spacer(minLength: PlumeMetrics.space2)

            let fgText = diagnosis.factCheck.passed
                ? tf(
                    "outbox_ai.drawer.fact_guard.passed",
                    Int64(diagnosis.factCheck.verifiedAttempts),
                    Int64(diagnosis.factCheck.verifiedRecipientCount)
                )
                : tf(
                    "outbox_ai.drawer.fact_guard.clamped",
                    Int64(max(1, diagnosis.factCheck.notes.count))
                )
            pillBadge(
                fgText,
                tint: diagnosis.factCheck.passed ? palette.accentSuccess : palette.accentWarning,
                background: diagnosis.factCheck.passed ? palette.accentSuccessSoft : palette.accentWarningSoft
            )
        }
        .padding(.horizontal, PlumeMetrics.space4)
        .padding(.vertical, PlumeMetrics.space3)
        .background(palette.canvasList.opacity(0.6))
    }

    private var tabBar: some View {
        HStack(spacing: PlumeMetrics.space2) {
            ForEach(StudioTab.allCases) { tab in
                let active = activeTab == tab
                let key: String = switch tab {
                case .diagnosis: "outbox_ai.studio.tab.diagnosis"
                case .apology: "outbox_ai.studio.tab.apology"
                case .ticket: "outbox_ai.studio.tab.ticket"
                }
                Button {
                    withAnimation(PlumeMotion.adaptive(PlumeMotion.snappy, reduceMotion: reduceMotion)) {
                        activeTab = tab
                    }
                } label: {
                    Text(t(key))
                        .plumeFont(PlumeTypography.caption)
                        .fontWeight(active ? .semibold : .medium)
                        .foregroundStyle(active ? palette.inkOnAccent : palette.inkSecondary)
                        .padding(.horizontal, 12)
                        .padding(.vertical, 5.5)
                        .background(Capsule().fill(active ? palette.accentPrimary : palette.surfaceSubtle))
                }
                .buttonStyle(.plain)
                .focusEffectDisabled()
            }
            Spacer(minLength: 0)
        }
        .padding(.horizontal, PlumeMetrics.space4)
        .padding(.vertical, PlumeMetrics.space2 + 2)
        .background(palette.canvasList.opacity(0.35))
    }

    // MARK: - Tab 1: Root-Cause & Fix Plan

    private var diagnosisTabContent: some View {
        let style = verdictStyle(diagnosis.verdict)
        return ScrollView {
            VStack(alignment: .leading, spacing: PlumeMetrics.space3) {
                VStack(alignment: .leading, spacing: 8) {
                    HStack(spacing: 8) {
                        Label(
                            diagnosis.verdict.localizedTitle(localeCode: localeCode),
                            systemImage: diagnosis.verdict.iconName
                        )
                        .plumeFont(PlumeTypography.cardTitle)
                        .foregroundStyle(style.fg)

                        Spacer(minLength: 4)

                        let redactText = diagnosis.redactedCredentialCount > 0
                            ? tf("outbox_ai.drawer.redacted_badge", Int64(diagnosis.redactedCredentialCount))
                            : t("outbox_ai.drawer.clean_log_badge")
                        pillBadge(redactText, tint: palette.accentAi, background: palette.accentAiSoft)
                    }

                    Text(diagnosis.verdict.localizedGuidance(localeCode: localeCode))
                        .plumeFont(PlumeTypography.caption)
                        .foregroundStyle(palette.inkPrimary)
                        .fixedSize(horizontal: false, vertical: true)
                }
                .padding(PlumeMetrics.space3)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(PlumeMetrics.roundedShape(PlumeMetrics.radiusMd).fill(style.bg.opacity(0.55)))
                .overlay(PlumeMetrics.roundedShape(PlumeMetrics.radiusMd).strokeBorder(style.fg.opacity(0.28), lineWidth: 1))

                studioSectionCard(title: t("outbox_ai.studio.diagnosis.protocol_section")) {
                    Text(diagnosis.headline)
                        .plumeFont(PlumeTypography.callout)
                        .fontWeight(.semibold)
                        .foregroundStyle(palette.inkPrimary)
                    Text(diagnosis.plainExplanation)
                        .plumeFont(PlumeTypography.caption)
                        .foregroundStyle(palette.inkSecondary)
                        .fixedSize(horizontal: false, vertical: true)
                    if !diagnosis.bilingualProtocolGloss.isEmpty {
                        Text(diagnosis.bilingualProtocolGloss)
                            .plumeFont(PlumeTypography.caption)
                            .foregroundStyle(palette.accentAi)
                            .padding(8)
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .background(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm).fill(palette.accentAiSoft.opacity(0.6)))
                    }
                }

                studioSectionCard(title: t("outbox_ai.studio.diagnosis.sanitized_log")) {
                    Text(diagnosis.sanitizedErrorExcerpt)
                        .font(.system(size: 11.5, design: .monospaced))
                        .foregroundStyle(palette.inkPrimary)
                        .textSelection(.enabled)
                        .frame(maxWidth: .infinity, alignment: .leading)
                }

                studioSectionCard(title: t("outbox_ai.studio.diagnosis.checklist_section")) {
                    ForEach(diagnosis.checklist) { step in
                        HStack(alignment: .top, spacing: 8) {
                            Text("\(step.order)")
                                .font(.system(size: 11, weight: .bold))
                                .foregroundStyle(palette.accentPrimary)
                                .frame(width: 20, height: 20)
                                .background(Circle().fill(palette.accentPrimarySoft))
                            VStack(alignment: .leading, spacing: 2) {
                                Text(step.title)
                                    .plumeFont(PlumeTypography.callout)
                                    .fontWeight(.semibold)
                                    .foregroundStyle(palette.inkPrimary)
                                Text(step.detail)
                                    .plumeFont(PlumeTypography.caption)
                                    .foregroundStyle(palette.inkSecondary)
                                    .fixedSize(horizontal: false, vertical: true)
                            }
                            Spacer(minLength: 4)
                            stepActionButton(for: step.actionHint)
                        }
                        if step.id != diagnosis.checklist.last?.id {
                            hairlineDivider
                        }
                    }
                }

                if !diagnosis.factCheck.notes.isEmpty {
                    studioSectionCard(title: t("outbox_ai.studio.diagnosis.fact_notes")) {
                        ForEach(diagnosis.factCheck.notes, id: \.self) { note in
                            Label(note, systemImage: "exclamationmark.shield")
                                .plumeFont(PlumeTypography.caption)
                                .foregroundStyle(palette.accentWarning)
                        }
                    }
                }
            }
            .padding(PlumeMetrics.space4)
        }
    }

    @ViewBuilder
    private func stepActionButton(for hint: OutboxAiStepActionHint) -> some View {
        switch hint {
        case .openAccountsSettings:
            Button(t("outbox_ai.drawer.step_action.accounts")) {
                store.selectedSettingsTab = .accounts
                dismiss()
                openSettings()
            }
            .buttonStyle(SettingsActionButtonStyle(variant: .secondary, compact: true))
        case .restoreDraft:
            Button(t("outbox_ai.drawer.step_action.draft")) {
                dismiss()
                onRestoreDraft()
            }
            .buttonStyle(SettingsActionButtonStyle(variant: .secondary, compact: true))
        case .retryNow:
            Button(t("outbox_ai.drawer.step_action.retry")) {
                dismiss()
                onRetryNow()
            }
            .buttonStyle(SettingsActionButtonStyle(variant: .primary, compact: true))
            .disabled(!diagnosis.verdict.isSafeToRetryNow)
        case .none, .openStudio:
            EmptyView()
        }
    }

    // MARK: - Tab 2: 7-Language Courtesy Note + Back-Translation

    private var apologyTabContent: some View {
        VStack(alignment: .leading, spacing: PlumeMetrics.space3) {
            HStack(spacing: PlumeMetrics.space3) {
                HStack(spacing: 6) {
                    Text(t("outbox_ai.studio.apology.language_label"))
                        .plumeFont(PlumeTypography.caption)
                        .foregroundStyle(palette.inkSecondary)
                    Picker("", selection: $courtesyLanguage) {
                        ForEach(OutboxAiExportLanguage.allCases) { lang in
                            Text(lang.nativeName).tag(lang)
                        }
                    }
                    .labelsHidden()
                    .pickerStyle(.menu)
                    .frame(maxWidth: 145)
                    .focusEffectDisabled()
                }

                HStack(spacing: 6) {
                    Text(t("outbox_ai.studio.apology.tone_label"))
                        .plumeFont(PlumeTypography.caption)
                        .foregroundStyle(palette.inkSecondary)
                    Picker("", selection: $courtesyTone) {
                        ForEach(OutboxAiTone.allCases) { tone in
                            Text(tone.localizedTitle(localeCode: localeCode)).tag(tone)
                        }
                    }
                    .labelsHidden()
                    .pickerStyle(.menu)
                    .frame(maxWidth: 165)
                    .focusEffectDisabled()
                }

                Spacer(minLength: 4)

                Button {
                    triggerCourtesyGeneration()
                } label: {
                    HStack(spacing: 5) {
                        if isDraftingCourtesy {
                            ProgressView().controlSize(.mini).scaleEffect(0.75)
                        } else {
                            Image(systemName: "sparkles")
                        }
                        Text(t(isDraftingCourtesy ? "outbox_ai.studio.apology.regenerating" : "outbox_ai.studio.apology.regenerate"))
                    }
                }
                .buttonStyle(SettingsActionButtonStyle(variant: .secondary, compact: true))
                .disabled(isDraftingCourtesy)
                .focusEffectDisabled()
            }

            HStack(spacing: 8) {
                Text(t("outbox_ai.studio.apology.note_label"))
                    .plumeFont(PlumeTypography.timestamp)
                    .foregroundStyle(palette.inkSecondary)
                TextField(t("outbox_ai.studio.apology.note_placeholder"), text: $courtesyNote)
                    .textFieldStyle(.roundedBorder)
                    .font(.system(size: 12))
            }

            if let courtesyError, !courtesyError.isEmpty {
                Text(courtesyError)
                    .plumeFont(PlumeTypography.timestamp)
                    .foregroundStyle(palette.accentWarning)
            }

            ScrollView {
                VStack(alignment: .leading, spacing: PlumeMetrics.space3) {
                    VStack(alignment: .leading, spacing: 5) {
                        Text(t("outbox_ai.studio.apology.subject_label"))
                            .plumeFont(PlumeTypography.timestamp)
                            .fontWeight(.semibold)
                            .foregroundStyle(palette.inkSecondary)
                        TextField("", text: $draftSubject)
                            .textFieldStyle(.roundedBorder)
                            .font(.system(size: 12.5, weight: .medium))
                    }

                    VStack(alignment: .leading, spacing: 5) {
                        Text(t("outbox_ai.studio.apology.body_label"))
                            .plumeFont(PlumeTypography.timestamp)
                            .fontWeight(.semibold)
                            .foregroundStyle(palette.inkSecondary)
                        TextEditor(text: $draftBody)
                            .font(.system(size: 12.5))
                            .frame(minHeight: 135)
                            .padding(6)
                            .background(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm).fill(palette.surfaceCard))
                            .overlay(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm).strokeBorder(palette.borderSubtle, lineWidth: 1))
                    }

                    VStack(alignment: .leading, spacing: 6) {
                        HStack(spacing: 6) {
                            Image(systemName: "arrow.left.arrow.right.circle.fill")
                                .font(.system(size: 12, weight: .semibold))
                                .foregroundStyle(palette.accentAi)
                            Text(t("outbox_ai.studio.apology.back_translation_label"))
                                .plumeFont(PlumeTypography.timestamp)
                                .fontWeight(.semibold)
                                .foregroundStyle(palette.accentAi)
                        }
                        Text(backTranslation)
                            .plumeFont(PlumeTypography.caption)
                            .foregroundStyle(palette.inkPrimary)
                            .textSelection(.enabled)
                            .fixedSize(horizontal: false, vertical: true)
                        Text(fidelitySummary)
                            .plumeFont(PlumeTypography.timestamp)
                            .foregroundStyle(palette.accentSuccess)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                    .padding(PlumeMetrics.space3)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .background(PlumeMetrics.roundedShape(PlumeMetrics.radiusMd).fill(palette.accentAiSoft.opacity(0.5)))
                    .overlay(PlumeMetrics.roundedShape(PlumeMetrics.radiusMd).strokeBorder(palette.accentAi.opacity(0.22), lineWidth: 1))
                }
            }

            HStack(spacing: PlumeMetrics.space2) {
                Spacer()
                Button {
                    copyToClipboard(draftBody, tag: "body", toast: t("outbox_ai.studio.apology.copied_toast"))
                } label: {
                    Label(
                        t(copiedTag == "body" ? "outbox_ai.studio.apology.copied" : "outbox_ai.studio.apology.copy_body"),
                        systemImage: copiedTag == "body" ? "checkmark" : "doc.on.doc"
                    )
                }
                .buttonStyle(SettingsActionButtonStyle(variant: .secondary, compact: true))

                Button {
                    let combined = "\(draftSubject)\n\n\(draftBody)"
                    copyToClipboard(combined, tag: "all", toast: t("outbox_ai.studio.apology.copied_toast"))
                } label: {
                    Label(
                        t(copiedTag == "all" ? "outbox_ai.studio.apology.copied" : "outbox_ai.studio.apology.copy_all"),
                        systemImage: copiedTag == "all" ? "checkmark" : "doc.on.doc.fill"
                    )
                }
                .buttonStyle(SettingsActionButtonStyle(variant: .primary, compact: true))
            }
        }
        .padding(PlumeMetrics.space4)
    }

    // MARK: - Tab 3: Sanitized IT Escalation Ticket

    private var ticketTabContent: some View {
        VStack(alignment: .leading, spacing: PlumeMetrics.space3) {
            HStack(spacing: PlumeMetrics.space2) {
                Text(t("outbox_ai.studio.ticket.language_label"))
                    .plumeFont(PlumeTypography.caption)
                    .foregroundStyle(palette.inkSecondary)

                Picker("", selection: $ticketLanguage) {
                    ForEach(OutboxAiExportLanguage.allCases) { lang in
                        Text(lang.nativeName).tag(lang)
                    }
                }
                .labelsHidden()
                .pickerStyle(.menu)
                .frame(maxWidth: 160)
                .focusEffectDisabled()

                Spacer(minLength: PlumeMetrics.space2)

                if store.settings.ai.enabled && !isDemoActive {
                    Button {
                        Task { await translateTicketWithAi() }
                    } label: {
                        HStack(spacing: 5) {
                            if isTranslatingTicket {
                                ProgressView().controlSize(.mini).scaleEffect(0.75)
                            } else {
                                Image(systemName: "sparkles")
                            }
                            Text(t(isTranslatingTicket ? "outbox_ai.studio.ticket.translating" : "outbox_ai.studio.ticket.translate_live"))
                        }
                    }
                    .buttonStyle(SettingsActionButtonStyle(variant: .secondary, compact: true))
                    .disabled(isTranslatingTicket)
                    .focusEffectDisabled()
                }

                Button {
                    copyToClipboard(ticketMarkdown, tag: "ticket", toast: t("outbox_ai.studio.ticket.copied_toast"))
                } label: {
                    Label(
                        t(copiedTag == "ticket" ? "outbox_ai.studio.ticket.copied" : "outbox_ai.studio.ticket.copy"),
                        systemImage: copiedTag == "ticket" ? "checkmark" : "doc.on.doc"
                    )
                }
                .buttonStyle(SettingsActionButtonStyle(variant: .primary, compact: true))
                .focusEffectDisabled()
            }

            HStack(spacing: 6) {
                Image(systemName: "lock.shield.fill")
                    .font(.system(size: 11.5))
                    .foregroundStyle(palette.accentSuccess)
                Text(t("outbox_ai.studio.ticket.redaction_notice"))
                    .plumeFont(PlumeTypography.timestamp)
                    .foregroundStyle(palette.inkSecondary)
            }
            .padding(.horizontal, 10)
            .padding(.vertical, 6)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm).fill(palette.accentSuccessSoft.opacity(0.55)))

            let shape = PlumeMetrics.roundedShape(PlumeMetrics.radiusMd)
            ScrollView {
                Text(ticketMarkdown)
                    .font(.system(size: 12, weight: .regular, design: .monospaced))
                    .foregroundStyle(palette.inkPrimary)
                    .textSelection(.enabled)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(PlumeMetrics.space3)
            }
            .background(shape.fill(palette.surfaceCard))
            .overlay(shape.strokeBorder(palette.borderSubtle, lineWidth: 1))
        }
        .padding(PlumeMetrics.space4)
    }

    // MARK: - Footer

    private var footerBar: some View {
        HStack(spacing: PlumeMetrics.space2) {
            Button {
                dismiss()
                onRetryNow()
            } label: {
                Label(t("outbox_ai.studio.footer.safe_retry"), systemImage: "arrow.clockwise")
            }
            .buttonStyle(SettingsActionButtonStyle(variant: diagnosis.verdict.isSafeToRetryNow ? .primary : .secondary, compact: false))
            .disabled(!diagnosis.verdict.isSafeToRetryNow)
            .help(diagnosis.verdict.isSafeToRetryNow ? "" : t("outbox_ai.studio.footer.blocked_retry_hint"))
            .focusEffectDisabled()

            Button {
                dismiss()
                onRestoreDraft()
            } label: {
                Label(t("outbox_ai.studio.footer.restore_draft"), systemImage: "square.and.pencil")
            }
            .buttonStyle(SettingsActionButtonStyle(variant: .secondary, compact: false))
            .focusEffectDisabled()

            if diagnosis.verdict == .fixCredentialsFirst {
                Button(t("outbox_ai.studio.footer.open_accounts")) {
                    store.selectedSettingsTab = .accounts
                    dismiss()
                    openSettings()
                }
                .buttonStyle(SettingsActionButtonStyle(variant: .secondary, compact: false))
                .focusEffectDisabled()
            } else if !store.settings.ai.enabled && !isDemoActive {
                Button(t("outbox_ai.studio.footer.open_ai_settings")) {
                    store.selectedSettingsTab = .ai
                    dismiss()
                    openSettings()
                }
                .buttonStyle(SettingsActionButtonStyle(variant: .secondary, compact: false))
                .focusEffectDisabled()
            }

            Spacer()

            Button(t("outbox_ai.studio.close")) {
                dismiss()
            }
            .buttonStyle(SettingsActionButtonStyle(variant: .secondary, compact: false))
            .focusEffectDisabled()
        }
        .padding(.horizontal, PlumeMetrics.space4)
        .padding(.vertical, PlumeMetrics.space2 + 2)
        .background(palette.canvasList.opacity(0.6))
    }

    // MARK: - Actions & Helpers

    private func applyLocalCourtesyDraft() {
        let local = OutboxRecoveryAiEngine.buildCourtesyDraftLocally(
            item: item,
            verdict: diagnosis.verdict,
            category: diagnosis.failureCategory,
            language: courtesyLanguage,
            tone: courtesyTone,
            uiLocaleCode: localeCode
        )
        draftSubject = local.subject
        draftBody = local.body
        backTranslation = local.backTranslation
        fidelitySummary = local.fidelitySummary
    }

    private func triggerCourtesyGeneration() {
        courtesyTask?.cancel()
        courtesyError = nil
        applyLocalCourtesyDraft()

        guard store.settings.ai.enabled, !isDemoActive else { return }

        courtesyTask = Task {
            await runLiveCourtesyGeneration()
        }
    }

    @MainActor
    private func runLiveCourtesyGeneration() async {
        isDraftingCourtesy = true
        defer { isDraftingCourtesy = false }

        let fallback = OutboxRecoveryAiEngine.buildCourtesyDraftLocally(
            item: item,
            verdict: diagnosis.verdict,
            category: diagnosis.failureCategory,
            language: courtesyLanguage,
            tone: courtesyTone,
            uiLocaleCode: localeCode
        )
        TranslationGlossaryStore.shared.configureForDemoIfNeeded(isDemo: isDemoActive, localeCode: localeCode)
        let prompt = OutboxRecoveryAiEngine.buildCourtesyPrompt(
            item: item,
            diagnosis: diagnosis,
            language: courtesyLanguage,
            tone: courtesyTone,
            uiLocaleCode: localeCode,
            userNote: courtesyNote
        )

        do {
            let res = try await store.client.aiCompleteText(
                system: "Outbox Delay Courtesy Note",
                prompt: prompt,
                scenario: "compose",
                outputLanguage: courtesyLanguage.aiLanguageCode,
                responseFormat: "json",
                glossary: TranslationGlossaryStore.shared.rpcGlossaryParams
            )
            guard !Task.isCancelled else { return }
            let parsed = OutboxRecoveryAiEngine.parseCourtesyResponse(
                res.text,
                fallback: fallback,
                uiLocaleCode: localeCode
            )
            draftSubject = parsed.subject
            draftBody = parsed.body
            backTranslation = parsed.backTranslation
            fidelitySummary = parsed.fidelitySummary
        } catch {
            guard !Task.isCancelled else { return }
            courtesyError = tf("outbox_ai.error.courtesy_failed", error.localizedDescription)
        }
    }

    private func regenerateLocalTicket() {
        ticketMarkdown = OutboxRecoveryAiEngine.buildItEscalationTicket(
            item: item,
            diagnosis: diagnosis,
            language: ticketLanguage,
            uiLocaleCode: localeCode
        )
    }

    @MainActor
    private func translateTicketWithAi() async {
        isTranslatingTicket = true
        defer { isTranslatingTicket = false }
        let base = OutboxRecoveryAiEngine.buildItEscalationTicket(
            item: item,
            diagnosis: diagnosis,
            language: ticketLanguage,
            uiLocaleCode: localeCode
        )
        TranslationGlossaryStore.shared.configureForDemoIfNeeded(isDemo: isDemoActive, localeCode: localeCode)
        do {
            let res = try await store.client.aiTranslateText(
                subject: "Plume Mail Sanitized Outbox IT Ticket",
                body: base,
                targetLanguage: ticketLanguage.aiLanguageCode,
                tone: TranslationTone.formal.rawValue,
                glossary: TranslationGlossaryStore.shared.rpcGlossaryParams
            )
            let cleaned = OutboxRecoveryAiEngine.sanitizeDiagnosticText(res.translatedBody).sanitized
            if !cleaned.isEmpty {
                ticketMarkdown = cleaned
            }
        } catch {
            ticketMarkdown = base
        }
    }

    private func copyToClipboard(_ text: String, tag: String, toast: String) {
        #if canImport(AppKit)
        NSPasteboard.general.clearContents()
        NSPasteboard.general.setString(text, forType: .string)
        #endif
        copiedTag = tag
        store.showActionToast(toast)
        copyResetTask?.cancel()
        copyResetTask = Task { @MainActor in
            try? await Task.sleep(for: .milliseconds(1_600))
            if !Task.isCancelled {
                copiedTag = nil
            }
        }
    }

    private func studioSectionCard<Content: View>(
        title: String,
        @ViewBuilder content: () -> Content
    ) -> some View {
        let shape = PlumeMetrics.roundedShape(PlumeMetrics.radiusMd)
        return VStack(alignment: .leading, spacing: 8) {
            Text(title)
                .plumeFont(PlumeTypography.sectionHeader)
                .foregroundStyle(palette.inkSecondary)
            content()
        }
        .padding(PlumeMetrics.space3)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(shape.fill(palette.surfaceCard))
        .overlay(shape.strokeBorder(palette.borderSubtle, lineWidth: 1))
    }

    private func verdictStyle(_ verdict: OutboxAiRecoveryVerdict) -> (fg: Color, bg: Color) {
        switch verdict {
        case .safeImmediateRetry:
            return (palette.accentSuccess, palette.accentSuccessSoft)
        case .fixCredentialsFirst, .verifyRecipientOrDns:
            return (palette.accentDanger, palette.accentDangerSoft)
        case .shrinkOrRewriteFirst:
            return (palette.accentWarning, palette.accentWarningSoft)
        }
    }

    private func pillBadge(_ text: String, tint: Color, background: Color) -> some View {
        Text(text)
            .plumeFont(PlumeTypography.timestamp)
            .fontWeight(.semibold)
            .foregroundStyle(tint)
            .padding(.horizontal, 8)
            .padding(.vertical, 3)
            .background(Capsule().fill(background))
            .fixedSize(horizontal: true, vertical: false)
    }
}
