#if canImport(AppKit)
import AppKit
#endif
import PlumeAppCore
import PlumeClient
import PlumeModels
import PlumePrivacyKit
import SwiftUI

/// 720×560 Atelier sheet for drafting cross-language bounce recovery outreach and IT/Postmaster
/// DNS escalations with Mother-Tongue Back-Translation, SMTP Fact Guard, and Compose handoff.
package struct BounceAiOutreachSheetView: View {
    @Bindable package var store: AppStore
    package let item: BounceDiagnosticItem
    package let initialIntent: BounceAiOutreachIntent
    package let onOpenInCompose: ((_ to: String, _ subject: String, _ body: String, _ targetLanguage: TranslationTargetLanguage) -> Void)?

    @Environment(\.dismiss) private var dismiss
    @Environment(\.openWindow) private var openWindow
    @Environment(\.plumePalette) private var palette
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    @State private var selectedIntent: BounceAiOutreachIntent
    @State private var targetLanguage: TranslationTargetLanguage
    @State private var userNote: String = ""

    @State private var draftTo: String = ""
    @State private var draftSubject: String = ""
    @State private var draftBody: String = ""
    @State private var backTranslation: String = ""
    @State private var includeAppendix: Bool = true
    @State private var isDemoDraft: Bool = false

    @State private var isGenerating: Bool = false
    @State private var isBackTranslating: Bool = false
    @State private var errorMessage: String? = nil
    @State private var didCopy: Bool = false
    @State private var generationTask: Task<Void, Never>? = nil
    @State private var copyResetTask: Task<Void, Never>? = nil

    private var localeCode: String { store.effectiveLocaleCode }
    private var uiLanguage: TranslationTargetLanguage { TranslationTargetLanguage.from(code: localeCode) }
    private var isAiLive: Bool { store.settings.ai.enabled }
    private var isDemoActive: Bool {
        store.isDemoMode || store.launchDemoMode || CommandLine.arguments.contains("--demo")
    }

    private var composedFullBody: String {
        guard includeAppendix else { return draftBody }
        let appendix = BounceAiForensicsEngine.bilingualAppendix(
            for: item,
            targetLanguage: targetLanguage,
            uiLocaleCode: localeCode
        )
        let trimmed = draftBody.trimmingCharacters(in: .whitespacesAndNewlines)
        return trimmed.isEmpty ? appendix : "\(trimmed)\n\n\(appendix)"
    }

    private var factGuard: BounceAiFactGuardResult {
        BounceAiForensicsEngine.verifyBounceFactPreservation(
            item: item,
            draftText: "\(draftSubject)\n\(composedFullBody)",
            intent: selectedIntent
        )
    }

    package init(
        store: AppStore,
        item: BounceDiagnosticItem,
        initialIntent: BounceAiOutreachIntent? = nil,
        onOpenInCompose: ((_ to: String, _ subject: String, _ body: String, _ targetLanguage: TranslationTargetLanguage) -> Void)? = nil
    ) {
        self.store = store
        self.item = item
        let resolvedIntent = initialIntent ?? BounceAiOutreachIntent.defaultIntent(
            for: item.failureKind,
            diagnosticReason: item.diagnosticReason
        )
        self.initialIntent = resolvedIntent
        self.onOpenInCompose = onOpenInCompose

        let prefLang = store.settings.ai.targetLanguage.trimmingCharacters(in: .whitespacesAndNewlines)
        let initialLang = prefLang.isEmpty
            ? TranslationTargetLanguage.from(code: store.effectiveLocaleCode)
            : TranslationTargetLanguage.from(code: prefLang)
        self._selectedIntent = State(initialValue: resolvedIntent)
        self._targetLanguage = State(initialValue: initialLang)
    }

    package var body: some View {
        VStack(spacing: 0) {
            headerBar
            hairlineDivider
            contextStrip
            hairlineDivider
            controlsBar
            hairlineDivider
            workspaceContent.frame(maxWidth: .infinity, maxHeight: .infinity)
            hairlineDivider
            footerBar
        }
        .frame(width: 720, height: 560)
        .background(palette.canvasDetail)
        .onExitCommand { dismiss() }
        .task(id: item.id) {
            TranslationGlossaryStore.shared.configureForDemoIfNeeded(isDemo: isDemoActive, localeCode: localeCode)
            triggerGenerate()
        }
        .onDisappear {
            generationTask?.cancel()
            generationTask = nil
            copyResetTask?.cancel()
            copyResetTask = nil
        }
    }

    // MARK: - Header & Context

    private var headerBar: some View {
        HStack(spacing: PlumeMetrics.space3) {
            ZStack {
                PlumeMetrics.roundedShape(PlumeMetrics.radiusSm + 1)
                    .fill(palette.accentAiSoft)
                PlumeMetrics.roundedShape(PlumeMetrics.radiusSm + 1)
                    .strokeBorder(palette.accentAi.opacity(palette.isDark ? 0.36 : 0.22), lineWidth: 1)
                Image(systemName: "sparkles.rectangle.stack")
                    .font(.system(size: 13.5, weight: .semibold))
                    .foregroundStyle(palette.accentAi)
            }
            .frame(width: 30, height: 30)

            VStack(alignment: .leading, spacing: 2) {
                HStack(spacing: 6) {
                    Text(l("bounce_ai.studio.title"))
                        .plumeFont(PlumeTypography.cardTitle)
                        .foregroundStyle(palette.inkPrimary)
                        .lineLimit(1)

                    if isAiLive {
                        badgePill(l("bounce_ai.studio.live_badge"), fg: palette.accentSuccess, bg: palette.accentSuccessSoft)
                    } else if isDemoActive || isDemoDraft {
                        badgePill(l("bounce_ai.studio.demo_badge"), fg: palette.accentAi, bg: palette.accentAiSoft)
                    } else {
                        badgePill(l("bounce_ai.studio.heuristic_badge"), fg: palette.accentWarning, bg: palette.accentWarningSoft)
                    }
                }
                Text(l("bounce_ai.studio.subtitle"))
                    .plumeFont(PlumeTypography.caption)
                    .foregroundStyle(palette.inkSecondary)
                    .lineLimit(1)
            }

            Spacer(minLength: PlumeMetrics.space2)

            Button { dismiss() } label: {
                Text(l("bounce_ai.studio.close"))
                    .plumeFont(PlumeTypography.caption)
                    .fontWeight(.medium)
            }
            .buttonStyle(SettingsActionButtonStyle(variant: .secondary, compact: true))
            .keyboardShortcut(.escape, modifiers: [])
        }
        .padding(.horizontal, PlumeMetrics.space4)
        .padding(.vertical, PlumeMetrics.space2 + 2)
    }

    private var contextStrip: some View {
        HStack(spacing: PlumeMetrics.space2) {
            badgePill(
                item.failureKind.localizedTitle(localeCode: localeCode),
                fg: palette.accentDanger,
                bg: palette.accentDangerSoft
            )
            if let badge = item.formattedStatusBadge {
                Text(badge)
                    .font(.system(size: 11, weight: .semibold, design: .monospaced))
                    .foregroundStyle(palette.inkPrimary)
                    .padding(.horizontal, 6.5)
                    .padding(.vertical, 2)
                    .background(PlumeMetrics.roundedShape(PlumeMetrics.radiusXs).fill(palette.surfaceCard))
                    .overlay(PlumeMetrics.roundedShape(PlumeMetrics.radiusXs).strokeBorder(palette.borderSubtle, lineWidth: 1))
            }
            if !item.failedRecipient.isEmpty {
                Text(item.failedRecipient)
                    .font(.system(size: 11, weight: .semibold, design: .monospaced))
                    .foregroundStyle(palette.inkPrimary)
                    .lineLimit(1)
                    .truncationMode(.middle)
            }
            if let mta = item.remoteMta, !mta.isEmpty {
                Text("· \(mta)")
                    .font(.system(size: 10.5, design: .monospaced))
                    .foregroundStyle(palette.inkTertiary)
                    .lineLimit(1)
                    .truncationMode(.middle)
            }
            Spacer(minLength: 0)
        }
        .padding(.horizontal, PlumeMetrics.space4)
        .padding(.vertical, 6)
        .background(palette.surfaceSubtle.opacity(palette.isDark ? 0.45 : 0.7))
    }

    private var controlsBar: some View {
        VStack(alignment: .leading, spacing: PlumeMetrics.space2) {
            HStack(spacing: 6) {
                Text(l("bounce_ai.studio.intent_label"))
                    .plumeFont(PlumeTypography.caption)
                    .foregroundStyle(palette.inkSecondary)

                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 5) {
                        ForEach(BounceAiOutreachIntent.allCases) { intent in
                            let isSelected = selectedIntent == intent
                            Button {
                                guard selectedIntent != intent else { return }
                                selectedIntent = intent
                                triggerGenerate()
                            } label: {
                                HStack(spacing: 4) {
                                    Image(systemName: intent.systemImage)
                                        .font(.system(size: 10, weight: .semibold))
                                    Text(intent.localizedTitle(localeCode: localeCode))
                                        .font(.system(size: 11, weight: isSelected ? .semibold : .medium))
                                        .lineLimit(1)
                                }
                                .foregroundStyle(isSelected ? palette.accentPrimary : palette.inkSecondary)
                                .padding(.horizontal, 8)
                                .padding(.vertical, 4)
                                .background(Capsule().fill(isSelected ? palette.accentPrimarySoft : palette.surfaceCard))
                                .overlay(
                                    Capsule().strokeBorder(
                                        isSelected ? palette.accentPrimary.opacity(0.35) : palette.borderSubtle,
                                        lineWidth: 1
                                    )
                                )
                            }
                            .buttonStyle(PlumePressButtonStyle())
                            .focusEffectDisabled()
                            .fixedSize(horizontal: true, vertical: false)
                        }
                    }
                }
            }

            HStack(spacing: PlumeMetrics.space2) {
                Text(l("bounce_ai.studio.language_label"))
                    .plumeFont(PlumeTypography.caption)
                    .foregroundStyle(palette.inkSecondary)
                Picker("", selection: $targetLanguage) {
                    ForEach(TranslationTargetLanguage.allCases) { lang in
                        Text(lang.nativeName).tag(lang)
                    }
                }
                .labelsHidden()
                .controlSize(.small)
                .frame(width: 120)
                .onChange(of: targetLanguage) { _, _ in
                    triggerGenerate()
                }

                TextField(l("bounce_ai.studio.note_placeholder"), text: $userNote)
                    .textFieldStyle(.roundedBorder)
                    .controlSize(.small)
                    .plumeFont(PlumeTypography.caption)

                PlumeSubtlePillButton(
                    title: l("bounce_ai.studio.regenerate"),
                    systemImage: "arrow.clockwise",
                    prominentTint: palette.accentAi,
                    horizontalPadding: 9,
                    isLoading: isGenerating
                ) {
                    triggerGenerate()
                }
                .fixedSize(horizontal: true, vertical: false)
            }
        }
        .padding(.horizontal, PlumeMetrics.space4)
        .padding(.vertical, 8)
    }

    // MARK: - Workspace

    private var workspaceContent: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 10) {
                if let errorMessage, !errorMessage.isEmpty {
                    HStack(spacing: 6) {
                        Image(systemName: "exclamationmark.triangle.fill")
                            .font(.system(size: 11))
                            .foregroundStyle(palette.accentDanger)
                        Text(errorMessage)
                            .plumeFont(PlumeTypography.caption)
                            .foregroundStyle(palette.inkPrimary)
                    }
                    .padding(.horizontal, 9)
                    .padding(.vertical, 6)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .background(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm).fill(palette.accentDangerSoft))
                }

                if isGenerating {
                    HStack(spacing: 8) {
                        ProgressView().controlSize(.small)
                        Text(l("bounce_ai.studio.generating"))
                            .plumeFont(PlumeTypography.caption)
                            .foregroundStyle(palette.inkSecondary)
                    }
                    .padding(.vertical, 4)
                }

                factGuardBar

                HStack(spacing: PlumeMetrics.space2) {
                    Text(l("bounce_ai.studio.to_label"))
                        .plumeFont(PlumeTypography.caption)
                        .foregroundStyle(palette.inkSecondary)
                        .frame(width: 48, alignment: .leading)
                    TextField(l("bounce_ai.studio.to_placeholder"), text: $draftTo)
                        .textFieldStyle(.roundedBorder)
                        .controlSize(.small)
                        .font(.system(size: 12, design: .monospaced))
                }

                HStack(spacing: PlumeMetrics.space2) {
                    Text(l("bounce_ai.studio.subject_label"))
                        .plumeFont(PlumeTypography.caption)
                        .foregroundStyle(palette.inkSecondary)
                        .frame(width: 48, alignment: .leading)
                    TextField("", text: $draftSubject)
                        .textFieldStyle(.roundedBorder)
                        .controlSize(.small)
                        .plumeFont(PlumeTypography.callout)
                }

                HStack(alignment: .top, spacing: PlumeMetrics.space3) {
                    VStack(alignment: .leading, spacing: 4) {
                        Text(l("bounce_ai.studio.body_label"))
                            .plumeFont(PlumeTypography.sectionHeader)
                            .foregroundStyle(palette.inkSecondary)
                        TextEditor(text: $draftBody)
                            .font(.system(size: 12.5))
                            .scrollContentBackground(.hidden)
                            .padding(8)
                            .frame(minHeight: 170)
                            .background(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm).fill(palette.surfaceCard))
                            .overlay(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm).strokeBorder(palette.borderSubtle, lineWidth: 1))
                    }
                    .frame(maxWidth: .infinity)

                    VStack(alignment: .leading, spacing: 4) {
                        HStack {
                            Text(lf("bounce_ai.studio.back_translation_title", uiLanguage.nativeName))
                                .plumeFont(PlumeTypography.sectionHeader)
                                .foregroundStyle(palette.inkSecondary)
                            Spacer()
                            Button {
                                Task { await refreshBackTranslation() }
                            } label: {
                                Label(
                                    isBackTranslating ? l("bounce_ai.studio.back_translation_loading") : l("bounce_ai.studio.back_translation_verify"),
                                    systemImage: "checkmark.bubble"
                                )
                            }
                            .buttonStyle(SettingsActionButtonStyle(variant: .secondary, compact: true))
                            .disabled(isBackTranslating || draftBody.isEmpty)
                        }

                        ScrollView {
                            Text(
                                backTranslation.isEmpty
                                    ? l("bounce_ai.studio.back_translation_empty")
                                    : backTranslation
                            )
                            .plumeFont(PlumeTypography.caption)
                            .foregroundStyle(backTranslation.isEmpty ? palette.inkTertiary : palette.inkPrimary)
                            .textSelection(.enabled)
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .padding(8)
                        }
                        .frame(minHeight: 170, maxHeight: 170)
                        .background(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm).fill(palette.surfaceSubtle))
                        .overlay(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm).strokeBorder(palette.borderSubtle, lineWidth: 1))
                    }
                    .frame(maxWidth: .infinity)
                }

                Toggle(isOn: $includeAppendix) {
                    Text(l("bounce_ai.studio.include_appendix"))
                        .plumeFont(PlumeTypography.caption)
                        .foregroundStyle(palette.inkSecondary)
                }
                .toggleStyle(.checkbox)
            }
            .padding(PlumeMetrics.space4)
        }
    }

    private var factGuardBar: some View {
        let guardRes = factGuard
        let ok = guardRes.isAllPreserved
        let total = guardRes.expectedTokens.count
        let matched = guardRes.matchedTokens.count

        return HStack(spacing: 8) {
            Image(systemName: ok ? "checkmark.shield.fill" : "exclamationmark.triangle.fill")
                .font(.system(size: 12, weight: .semibold))
                .foregroundStyle(ok ? palette.accentSuccess : palette.accentWarning)

            if total == 0 {
                Text(l("bounce_ai.studio.fact_guard_none"))
                    .plumeFont(PlumeTypography.caption)
                    .foregroundStyle(palette.inkSecondary)
            } else if ok {
                Text(lf("bounce_ai.studio.fact_guard_all_ok", Int64(matched), Int64(total)))
                    .plumeFont(PlumeTypography.caption)
                    .fontWeight(.medium)
                    .foregroundStyle(palette.accentSuccess)
            } else {
                VStack(alignment: .leading, spacing: 1) {
                    Text(lf("bounce_ai.studio.fact_guard_missing", Int64(guardRes.missingTokens.count)))
                        .plumeFont(PlumeTypography.caption)
                        .fontWeight(.semibold)
                        .foregroundStyle(palette.accentWarning)
                    Text("\(l("bounce_ai.studio.missing_tokens_prefix")) \(guardRes.missingTokens.joined(separator: ", "))")
                        .font(.system(size: 10.5, design: .monospaced))
                        .foregroundStyle(palette.inkSecondary)
                        .lineLimit(1)
                        .truncationMode(.tail)
                }
            }

            Spacer(minLength: 8)

            if !ok {
                PlumeSubtlePillButton(
                    title: l("bounce_ai.studio.insert_missing"),
                    systemImage: "plus.circle.fill",
                    prominentTint: palette.accentWarning,
                    horizontalPadding: 8
                ) {
                    draftBody = BounceAiForensicsEngine.appendMissingForensicTokens(
                        to: draftBody,
                        missingTokens: guardRes.missingTokens,
                        targetLanguage: targetLanguage
                    )
                    store.showActionToast(l("bounce_ai.studio.toast_inserted_tokens"))
                }
                .fixedSize(horizontal: true, vertical: false)
            }
        }
        .padding(.horizontal, 10)
        .padding(.vertical, 6)
        .background(
            PlumeMetrics.roundedShape(PlumeMetrics.radiusSm)
                .fill(ok ? palette.accentSuccessSoft : palette.accentWarningSoft)
        )
    }

    // MARK: - Footer

    private var footerBar: some View {
        HStack(spacing: PlumeMetrics.space2) {
            Text(selectedIntent.localizedSubtitle(localeCode: localeCode))
                .plumeFont(PlumeTypography.timestamp)
                .foregroundStyle(palette.inkSecondary)
                .lineLimit(1)
                .truncationMode(.tail)

            Spacer(minLength: PlumeMetrics.space2)

            Button {
                copyDraftToPasteboard()
            } label: {
                Label(
                    l(didCopy ? "bounce_ai.studio.copied_draft" : "bounce_ai.studio.copy_draft"),
                    systemImage: didCopy ? "checkmark" : "doc.on.clipboard"
                )
                .lineLimit(1)
                .fixedSize(horizontal: true, vertical: false)
            }
            .buttonStyle(SettingsActionButtonStyle(variant: .secondary, compact: true))
            .disabled(draftBody.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)

            Button {
                openDraftInCompose()
            } label: {
                Label(l("bounce_ai.studio.open_compose"), systemImage: "paperplane.fill")
                    .lineLimit(1)
                    .fixedSize(horizontal: true, vertical: false)
            }
            .buttonStyle(SettingsActionButtonStyle(variant: .primary, compact: true))
            .disabled(draftBody.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
        }
        .padding(.horizontal, PlumeMetrics.space4)
        .padding(.vertical, PlumeMetrics.space3)
        .background(palette.surfaceCard)
    }

    // MARK: - Orchestration

    private func triggerGenerate() {
        generationTask?.cancel()
        generationTask = Task {
            await generateDraft()
        }
    }

    private func generateDraft() async {
        isGenerating = true
        errorMessage = nil
        defer { isGenerating = false }

        TranslationGlossaryStore.shared.configureForDemoIfNeeded(isDemo: isDemoActive, localeCode: localeCode)
        let ownEmails = store.accounts.map(\.email.address)

        if isDemoActive && !isAiLive {
            let demo = BounceAiForensicsEngine.demoOutreachDraft(
                for: item,
                intent: selectedIntent,
                targetLanguage: targetLanguage,
                uiLocaleCode: localeCode,
                userNote: userNote
            )
            applyDraft(demo, ownEmails: ownEmails)
            return
        }

        if isAiLive {
            do {
                let prompt = BounceAiForensicsEngine.buildOutreachPrompt(
                    item: item,
                    intent: selectedIntent,
                    targetLanguage: targetLanguage,
                    uiLocaleCode: localeCode,
                    userNote: userNote,
                    glossaryEntries: TranslationGlossaryStore.shared.enabledEntries
                )
                let rawText: String
                if let anchorId = resolveAnchorMessageId() {
                    let res = try await store.client.aiDraftReply(
                        messageId: anchorId,
                        instruction: prompt,
                        outputLanguage: targetLanguage.aiLanguageCode
                    )
                    rawText = res.body
                } else {
                    let res = try await store.client.aiCompleteText(
                        system: "Bounce Recovery Outreach Draft",
                        prompt: prompt,
                        scenario: "compose",
                        outputLanguage: targetLanguage.aiLanguageCode,
                        responseFormat: "json",
                        glossary: TranslationGlossaryStore.shared.rpcGlossaryParams
                    )
                    rawText = res.text
                }
                guard !Task.isCancelled else { return }
                let parsed = BounceAiForensicsEngine.parseOutreachResponse(
                    rawText,
                    item: item,
                    intent: selectedIntent,
                    targetLanguage: targetLanguage,
                    uiLocaleCode: localeCode,
                    userNote: userNote
                )
                applyDraft(parsed, ownEmails: ownEmails)
                return
            } catch {
                guard !Task.isCancelled else { return }
                if !isDemoActive {
                    errorMessage = error.localizedDescription
                }
            }
        }

        let fallback = BounceAiForensicsEngine.heuristicOutreachDraft(
            for: item,
            intent: selectedIntent,
            targetLanguage: targetLanguage,
            uiLocaleCode: localeCode,
            userNote: userNote,
            isDemoFallback: isDemoActive
        )
        applyDraft(fallback, ownEmails: ownEmails)
    }

    private func applyDraft(_ draft: BounceAiOutreachDraft, ownEmails: [String]) {
        let suggested = draft.suggestedTo.trimmingCharacters(in: .whitespacesAndNewlines)
        if !suggested.isEmpty {
            draftTo = suggested
        } else {
            draftTo = BounceAiForensicsEngine.suggestedOutreachRecipient(
                for: item,
                intent: selectedIntent,
                ownAddresses: ownEmails
            )
        }
        draftSubject = draft.subject
        draftBody = draft.body
        backTranslation = draft.backTranslation
        isDemoDraft = draft.isDemoFallback
    }

    private func refreshBackTranslation() async {
        guard !draftBody.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else { return }
        if !isAiLive {
            let local = BounceAiForensicsEngine.heuristicOutreachDraft(
                for: item,
                intent: selectedIntent,
                targetLanguage: targetLanguage,
                uiLocaleCode: localeCode,
                userNote: userNote,
                isDemoFallback: isDemoActive
            )
            backTranslation = local.backTranslation
            return
        }
        isBackTranslating = true
        defer { isBackTranslating = false }
        do {
            let res = try await store.client.aiTranslateText(
                subject: draftSubject,
                body: draftBody,
                targetLanguage: uiLanguage.aiLanguageCode
            )
            backTranslation = "\(res.translatedSubject)\n\n\(res.translatedBody)"
        } catch {
            errorMessage = error.localizedDescription
        }
    }

    private func resolveAnchorMessageId() -> String? {
        if !item.isDemoSample && store.messages.contains(where: { $0.id == item.messageId }) {
            return item.messageId
        }
        return store.selectedMessageId ?? store.messages.first?.id
    }

    private func copyDraftToPasteboard() {
        let combined = "Subject: \(draftSubject)\n\n\(composedFullBody)"
        NSPasteboard.general.clearContents()
        NSPasteboard.general.setString(combined, forType: .string)
        store.showActionToast(l("bounce_ai.studio.toast_copied_draft"))
        copyResetTask?.cancel()
        PlumeMotion.perform(PlumeMotion.snappy, reduceMotion: reduceMotion) {
            didCopy = true
        }
        copyResetTask = Task { @MainActor in
            try? await Task.sleep(for: .seconds(2))
            guard !Task.isCancelled else { return }
            PlumeMotion.perform(PlumeMotion.snappy, reduceMotion: reduceMotion) {
                didCopy = false
            }
        }
    }

    private func openDraftInCompose() {
        if let onOpenInCompose {
            onOpenInCompose(draftTo, draftSubject, composedFullBody, targetLanguage)
            return
        }
        store.cancelActiveDraftStream()
        let accountId = store.accounts.contains(where: { $0.id == item.accountId })
            ? item.accountId
            : store.preferredAccountId
        let bodyWithSignature = ComposeSignatureHelper.applyInitialSignature(
            body: composedFullBody,
            signature: store.signatureForAccount(id: accountId)
        )
        store.composeState = ComposeDraftState(
            accountId: accountId,
            to: draftTo,
            cc: "",
            bcc: "",
            subject: draftSubject,
            body: bodyWithSignature,
            inReplyTo: nil,
            references: [],
            suggestedTranslateLanguage: targetLanguage
        )
        store.lastComposeError = nil
        dismiss()
        openWindow(id: "compose")
        store.showActionToast(l("bounce_ai.studio.toast_compose_ready"))
    }

    // MARK: - Helpers

    private var hairlineDivider: some View {
        Rectangle().fill(palette.borderSubtle).frame(height: 1)
    }

    private func badgePill(_ text: String, fg: Color, bg: Color) -> some View {
        Text(text)
            .font(.system(size: 10, weight: .semibold))
            .foregroundStyle(fg)
            .padding(.horizontal, 7)
            .padding(.vertical, 2)
            .background(Capsule().fill(bg))
            .fixedSize(horizontal: true, vertical: false)
    }

    private func l(_ key: String) -> String {
        BounceAiForensicsL10n.string(key, localeCode: localeCode)
    }

    private func lf(_ key: String, _ args: CVarArg...) -> String {
        BounceAiForensicsL10n.formatArgs(key, localeCode: localeCode, arguments: args)
    }
}
