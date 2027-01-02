import AppKit
import PlumeAppCore
import PlumeClient
import PlumeModels
import PlumeProductivityKit
import SwiftUI

package struct ActionItemAiFollowUpSheetView: View {
    @Bindable package var store: AppStore
    package let entry: ActionHubEntry
    package let initialIntent: ActionAiFollowUpIntent
    package let localeCode: String
    package let initialDraftsByIntent: [ActionAiFollowUpIntent: ActionAiFollowUpDraft]
    package let onDraftUpdated: ((ActionAiFollowUpIntent, ActionAiFollowUpDraft) -> Void)?
    package let onOpenSettings: () -> Void
    package let onOpenInCompose: (ActionAiFollowUpDraft) -> Void

    @Environment(\.dismiss) private var dismiss
    @Environment(\.plumePalette) private var palette
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    @State private var intent: ActionAiFollowUpIntent
    @State private var tone: ActionAiTone = .professional
    @State private var detectedLanguage: TranslationTargetLanguage = .en
    @State private var useAutoLanguage: Bool = true
    @State private var manualLanguage: TranslationTargetLanguage = .en
    @State private var recipientHint: String = ""
    @State private var autoResolvedRecipient: String = ""
    @State private var nativeNote: String = ""
    @State private var draft: ActionAiFollowUpDraft? = nil
    @State private var sessionDraftsByIntent: [ActionAiFollowUpIntent: ActionAiFollowUpDraft]
    @State private var isGenerating: Bool = false
    @State private var isVerifyingBackTranslation: Bool = false
    @State private var errorMessage: String? = nil

    private var isDemoActive: Bool { store.isDemoMode || store.launchDemoMode }
    private var isAiLive: Bool { store.settings.ai.enabled }
    private var effectiveTargetLanguage: TranslationTargetLanguage {
        useAutoLanguage ? detectedLanguage : manualLanguage
    }
    private var nativeLanguage: TranslationTargetLanguage {
        TranslationTargetLanguage.from(code: localeCode)
    }

    package init(
        store: AppStore,
        entry: ActionHubEntry,
        initialIntent: ActionAiFollowUpIntent = .statusUpdate,
        localeCode: String,
        initialDraftsByIntent: [ActionAiFollowUpIntent: ActionAiFollowUpDraft] = [:],
        onDraftUpdated: ((ActionAiFollowUpIntent, ActionAiFollowUpDraft) -> Void)? = nil,
        onOpenSettings: @escaping () -> Void,
        onOpenInCompose: @escaping (ActionAiFollowUpDraft) -> Void
    ) {
        self.store = store
        self.entry = entry
        self.initialIntent = initialIntent
        self.localeCode = localeCode
        self.initialDraftsByIntent = initialDraftsByIntent
        self.onDraftUpdated = onDraftUpdated
        self.onOpenSettings = onOpenSettings
        self.onOpenInCompose = onOpenInCompose
        self._intent = State(initialValue: initialIntent)
        self._sessionDraftsByIntent = State(initialValue: initialDraftsByIntent)
    }

    package var body: some View {
        VStack(spacing: 0) {
            headerBar
            Rectangle().fill(palette.borderSubtle).frame(height: 1)

            ScrollView {
                VStack(alignment: .leading, spacing: PlumeMetrics.space3) {
                    taskContextStrip
                    if !isAiLive && !isDemoActive {
                        aiDisabledBanner
                    }
                    controlsCard
                    if let errorMessage, !errorMessage.isEmpty {
                        errorBanner(errorMessage)
                    }
                    if isGenerating {
                        generatingState
                    } else if let draft {
                        bilingualWorkspace(draft)
                    }
                }
                .padding(PlumeMetrics.space4)
            }
            .background(palette.canvasDetail)

            Rectangle().fill(palette.borderSubtle).frame(height: 1)
            footerBar
        }
        .frame(width: 760, height: 560)
        .background(palette.canvasDetail)
        .onAppear { bootstrapAndGenerate() }
        .onChange(of: intent) { _, newIntent in
            let resolved = ActionItemsAiCopilotEngine.resolveRecipientHint(
                for: entry,
                intent: newIntent,
                messages: store.messages,
                detail: matchingDetail
            )
            if restoreDraftIfCached(for: newIntent, resolvedRecipient: resolved) {
                autoResolvedRecipient = resolved
                return
            }
            if recipientHint.isEmpty || recipientHint == autoResolvedRecipient {
                recipientHint = resolved
            }
            autoResolvedRecipient = resolved
            if draft?.intent != newIntent {
                draft = nil
            }
        }
    }

    // MARK: - Header

    private var headerBar: some View {
        HStack(spacing: PlumeMetrics.space3) {
            ZStack {
                PlumeMetrics.roundedShape(PlumeMetrics.radiusSm + 1)
                    .fill(palette.accentAiSoft)
                PlumeMetrics.roundedShape(PlumeMetrics.radiusSm + 1)
                    .strokeBorder(palette.accentAi.opacity(palette.isDark ? 0.36 : 0.22), lineWidth: 1)
                Image(systemName: "sparkles.rectangle.stack")
                    .font(.system(size: 13, weight: .semibold))
                    .foregroundStyle(palette.accentAi)
            }
            .frame(width: 30, height: 30)

            VStack(alignment: .leading, spacing: 2) {
                Text(l("action_ai.followup.title"))
                    .plumeFont(PlumeTypography.cardTitle)
                    .foregroundStyle(palette.inkPrimary)
                    .lineLimit(1)
                Text(l("action_ai.followup.subtitle"))
                    .plumeFont(PlumeTypography.caption)
                    .foregroundStyle(palette.inkSecondary)
                    .lineLimit(1)
            }

            Spacer(minLength: PlumeMetrics.space2)

            Button { dismiss() } label: {
                Text(l("action_ai.followup.close"))
                    .plumeFont(PlumeTypography.caption)
                    .fontWeight(.medium)
                    .foregroundStyle(palette.inkPrimary)
                    .padding(.horizontal, 12)
                    .padding(.vertical, 5)
                    .background(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm).fill(palette.surfaceCard))
                    .overlay(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm).strokeBorder(palette.borderSubtle, lineWidth: 1))
            }
            .buttonStyle(PlumePressButtonStyle())
            .focusEffectDisabled()
            .keyboardShortcut(.escape, modifiers: [])
        }
        .padding(.horizontal, PlumeMetrics.space4)
        .padding(.vertical, PlumeMetrics.space3)
        .background(palette.canvasDetail)
    }

    // MARK: - Context & Controls

    private var taskContextStrip: some View {
        HStack(spacing: PlumeMetrics.space2) {
            VStack(alignment: .leading, spacing: 2) {
                Text(l("action_ai.followup.task_context"))
                    .plumeFont(PlumeTypography.sectionHeader)
                    .foregroundStyle(palette.inkSecondary)
                Text(entry.task.title)
                    .plumeFont(PlumeTypography.callout)
                    .fontWeight(.medium)
                    .foregroundStyle(palette.inkPrimary)
                    .lineLimit(2)
            }

            Spacer(minLength: PlumeMetrics.space2)

            VStack(alignment: .trailing, spacing: 3) {
                if let due = entry.task.dueHint, !due.isEmpty {
                    Text(due)
                        .font(.system(size: 10.5, weight: .semibold))
                        .foregroundStyle(palette.accentWarning)
                        .padding(.horizontal, 7)
                        .padding(.vertical, 2)
                        .background(Capsule().fill(palette.accentWarningSoft))
                }
                Text("\(entry.senderDisplay) · \(entry.messageSubject)")
                    .plumeFont(PlumeTypography.caption)
                    .foregroundStyle(palette.inkSecondary)
                    .lineLimit(1)
            }
        }
        .padding(.horizontal, 11)
        .padding(.vertical, 8)
        .background(PlumeMetrics.roundedShape(PlumeMetrics.radiusMd).fill(palette.surfaceCard))
        .overlay(PlumeMetrics.roundedShape(PlumeMetrics.radiusMd).strokeBorder(palette.borderSubtle, lineWidth: 1))
    }

    private var aiDisabledBanner: some View {
        HStack(spacing: PlumeMetrics.space2) {
            Image(systemName: "info.circle.fill")
                .font(.system(size: 11.5))
                .foregroundStyle(palette.accentAi)
            Text(l("action_ai.followup.disabled_hint"))
                .plumeFont(PlumeTypography.caption)
                .foregroundStyle(palette.inkSecondary)
            Spacer(minLength: 6)
            Button(l("action_ai.drawer.open_settings")) {
                dismiss()
                onOpenSettings()
            }
            .buttonStyle(SettingsActionButtonStyle(variant: .primary, compact: true))
            .fixedSize(horizontal: true, vertical: false)
        }
        .padding(.horizontal, 10)
        .padding(.vertical, 7)
        .background(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm).fill(palette.accentAiSoft))
    }

    private var controlsCard: some View {
        VStack(alignment: .leading, spacing: PlumeMetrics.space2 + 2) {
            VStack(alignment: .leading, spacing: 5) {
                Text(l("action_ai.followup.intent_label"))
                    .plumeFont(PlumeTypography.sectionHeader)
                    .foregroundStyle(palette.inkSecondary)

                HStack(spacing: 6) {
                    ForEach(ActionAiFollowUpIntent.allCases) { item in
                        let selected = intent == item
                        Button {
                            PlumeMotion.perform(PlumeMotion.snappy, reduceMotion: reduceMotion) {
                                intent = item
                            }
                        } label: {
                            HStack(spacing: 5) {
                                Image(systemName: item.systemImage)
                                    .font(.system(size: 10.5, weight: .semibold))
                                Text(item.localizedTitle(localeCode: localeCode))
                                    .plumeFont(PlumeTypography.caption)
                                    .fontWeight(selected ? .semibold : .medium)
                                    .lineLimit(1)
                            }
                            .foregroundStyle(selected ? palette.accentAi : palette.inkPrimary)
                            .padding(.horizontal, 9)
                            .padding(.vertical, 5)
                            .background(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm).fill(selected ? palette.accentAiSoft : palette.surfaceSubtle))
                            .overlay(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm).strokeBorder(selected ? palette.accentAi.opacity(0.45) : palette.borderSubtle, lineWidth: 1))
                        }
                        .buttonStyle(PlumePressButtonStyle())
                        .focusEffectDisabled()
                        .fixedSize(horizontal: true, vertical: false)
                    }
                }
            }

            HStack(alignment: .top, spacing: PlumeMetrics.space3) {
                VStack(alignment: .leading, spacing: 5) {
                    Text(l("action_ai.followup.tone_label"))
                        .plumeFont(PlumeTypography.sectionHeader)
                        .foregroundStyle(palette.inkSecondary)
                    Picker("", selection: $tone) {
                        ForEach(ActionAiTone.allCases) { item in
                            Text(item.localizedTitle(localeCode: localeCode)).tag(item)
                        }
                    }
                    .labelsHidden()
                    .pickerStyle(.segmented)
                }
                .frame(maxWidth: .infinity, alignment: .leading)

                VStack(alignment: .leading, spacing: 5) {
                    Text(l("action_ai.followup.language_label"))
                        .plumeFont(PlumeTypography.sectionHeader)
                        .foregroundStyle(palette.inkSecondary)
                    HStack(spacing: 6) {
                        Toggle(
                            lf("action_ai.followup.auto_detected", detectedLanguage.nativeName),
                            isOn: $useAutoLanguage
                        )
                        .toggleStyle(.checkbox)
                        .plumeFont(PlumeTypography.caption)

                        if !useAutoLanguage {
                            Picker("", selection: $manualLanguage) {
                                ForEach(TranslationTargetLanguage.allCases) { lang in
                                    Text(lang.nativeName).tag(lang)
                                }
                            }
                            .labelsHidden()
                            .frame(width: 112)
                        }
                    }
                }
                .frame(width: 245, alignment: .leading)
            }

            HStack(spacing: PlumeMetrics.space2) {
                VStack(alignment: .leading, spacing: 4) {
                    Text(l("action_ai.followup.recipient_label"))
                        .plumeFont(PlumeTypography.sectionHeader)
                        .foregroundStyle(palette.inkSecondary)
                    TextField(l("action_ai.followup.recipient_placeholder"), text: $recipientHint)
                        .textFieldStyle(.roundedBorder)
                        .plumeFont(PlumeTypography.callout)
                        .onChange(of: recipientHint) { _, newVal in
                            if var current = draft, current.intent == intent, current.recipientHint != newVal {
                                current.recipientHint = newVal
                                persistDraft(current)
                            }
                        }
                }
                .frame(width: 220)

                VStack(alignment: .leading, spacing: 4) {
                    Text(l("action_ai.followup.note_label"))
                        .plumeFont(PlumeTypography.sectionHeader)
                        .foregroundStyle(palette.inkSecondary)
                    HStack(spacing: PlumeMetrics.space2) {
                        TextField(l("action_ai.followup.note_placeholder"), text: $nativeNote)
                            .textFieldStyle(.roundedBorder)
                            .plumeFont(PlumeTypography.callout)
                            .onSubmit { Task { await generateDraft() } }

                        Button {
                            Task { await generateDraft() }
                        } label: {
                            HStack(spacing: 5) {
                                Image(systemName: draft == nil ? "sparkles" : "arrow.clockwise")
                                    .font(.system(size: 11, weight: .semibold))
                                Text(l(draft == nil ? "action_ai.followup.generate" : "action_ai.followup.regenerate"))
                                    .plumeFont(PlumeTypography.caption)
                                    .fontWeight(.semibold)
                            }
                            .foregroundStyle(palette.inkOnAccent)
                            .padding(.horizontal, 11)
                            .padding(.vertical, 6)
                            .background(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm).fill(palette.accentAi))
                        }
                        .buttonStyle(PlumePressButtonStyle())
                        .disabled(isGenerating)
                        .fixedSize(horizontal: true, vertical: false)
                    }
                }
            }
        }
        .padding(PlumeMetrics.space3)
        .background(PlumeMetrics.roundedShape(PlumeMetrics.radiusMd).fill(palette.surfaceCard))
        .overlay(PlumeMetrics.roundedShape(PlumeMetrics.radiusMd).strokeBorder(palette.borderSubtle, lineWidth: 1))
    }

    // MARK: - Split Draft & Back-Translation Workspace

    private func bilingualWorkspace(_ currentDraft: ActionAiFollowUpDraft) -> some View {
        let subjectBinding = Binding<String>(
            get: { draft?.subject ?? currentDraft.subject },
            set: { newValue in
                updateDraftText(subject: newValue, body: draft?.body ?? currentDraft.body)
            }
        )
        let bodyBinding = Binding<String>(
            get: { draft?.body ?? currentDraft.body },
            set: { newValue in
                updateDraftText(subject: draft?.subject ?? currentDraft.subject, body: newValue)
            }
        )

        return HStack(alignment: .top, spacing: PlumeMetrics.space3) {
            VStack(alignment: .leading, spacing: 7) {
                HStack(spacing: 6) {
                    Text(l("action_ai.followup.target_pane_title"))
                        .plumeFont(PlumeTypography.sectionHeader)
                        .foregroundStyle(palette.inkSecondary)
                    Spacer()
                    if currentDraft.glossaryAppliedCount > 0 {
                        Text(lf("action_ai.followup.glossary_badge", Int64(currentDraft.glossaryAppliedCount)))
                            .font(.system(size: 10, weight: .semibold))
                            .foregroundStyle(palette.accentSuccess)
                            .padding(.horizontal, 6)
                            .padding(.vertical, 1.5)
                            .background(Capsule().fill(palette.accentSuccessSoft))
                    }
                    Text(currentDraft.targetLanguage.nativeName)
                        .font(.system(size: 10, weight: .semibold))
                        .foregroundStyle(palette.accentPrimary)
                        .padding(.horizontal, 6)
                        .padding(.vertical, 1.5)
                        .background(Capsule().fill(palette.accentPrimarySoft))
                }

                TextField(l("action_ai.followup.subject_label"), text: subjectBinding)
                    .textFieldStyle(.roundedBorder)
                    .plumeFont(PlumeTypography.callout)

                TextEditor(text: bodyBinding)
                    .font(PlumeTypography.body.font)
                    .scrollContentBackground(.hidden)
                    .padding(6)
                    .frame(minHeight: 145)
                    .background(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm).fill(palette.surfaceSubtle))
                    .overlay(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm).strokeBorder(palette.borderSubtle, lineWidth: 1))
            }
            .padding(PlumeMetrics.space3)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(PlumeMetrics.roundedShape(PlumeMetrics.radiusMd).fill(palette.surfaceCard))
            .overlay(PlumeMetrics.roundedShape(PlumeMetrics.radiusMd).strokeBorder(palette.borderSubtle, lineWidth: 1))

            VStack(alignment: .leading, spacing: 7) {
                HStack(spacing: 6) {
                    Text(l("action_ai.followup.back_pane_title"))
                        .plumeFont(PlumeTypography.sectionHeader)
                        .foregroundStyle(palette.inkSecondary)
                    Spacer()
                    PlumeSubtlePillButton(
                        title: l(isVerifyingBackTranslation ? "action_ai.followup.back_verifying" : "action_ai.followup.back_refresh"),
                        systemImage: "arrow.triangle.2.circlepath",
                        horizontalPadding: 7,
                        isLoading: isVerifyingBackTranslation,
                        isDisabled: isGenerating
                    ) {
                        Task { await reverifyBackTranslation() }
                    }
                    .fixedSize(horizontal: true, vertical: false)
                }

                Text(currentDraft.backTranslationSubject)
                    .plumeFont(PlumeTypography.callout)
                    .fontWeight(.medium)
                    .foregroundStyle(palette.inkPrimary)
                    .padding(.horizontal, 8)
                    .padding(.vertical, 6)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .background(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm).fill(palette.surfaceSubtle))

                ScrollView {
                    Text(currentDraft.backTranslationBody)
                        .plumeFont(PlumeTypography.body)
                        .foregroundStyle(palette.inkSecondary)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .textSelection(.enabled)
                        .padding(8)
                }
                .frame(minHeight: 145, maxHeight: 155)
                .background(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm).fill(palette.surfaceSubtle))
                .overlay(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm).strokeBorder(palette.borderSubtle, lineWidth: 1))
            }
            .padding(PlumeMetrics.space3)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(PlumeMetrics.roundedShape(PlumeMetrics.radiusMd).fill(palette.surfaceCard))
            .overlay(PlumeMetrics.roundedShape(PlumeMetrics.radiusMd).strokeBorder(palette.borderSubtle, lineWidth: 1))
        }
    }

    private var generatingState: some View {
        HStack(spacing: 8) {
            ProgressView().controlSize(.small)
            Text(l("action_ai.followup.generating"))
                .plumeFont(PlumeTypography.callout)
                .foregroundStyle(palette.inkSecondary)
        }
        .frame(maxWidth: .infinity, alignment: .center)
        .padding(.vertical, PlumeMetrics.space6)
    }

    private func errorBanner(_ message: String) -> some View {
        HStack(spacing: 6) {
            Image(systemName: "exclamationmark.triangle.fill")
                .font(.system(size: 11.5))
                .foregroundStyle(palette.accentDanger)
            Text(message)
                .plumeFont(PlumeTypography.caption)
                .foregroundStyle(palette.inkPrimary)
        }
        .padding(.horizontal, 10)
        .padding(.vertical, 6)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm).fill(palette.accentDangerSoft))
    }

    // MARK: - Footer

    private var footerBar: some View {
        HStack(spacing: PlumeMetrics.space2 + 2) {
            if let draft {
                factualVerificationPill(for: draft)
            }

            Spacer(minLength: PlumeMetrics.space2)

            PlumeSubtlePillButton(
                title: l("action_ai.followup.copy_email"),
                systemImage: "doc.on.doc",
                isDisabled: draft == nil || isGenerating
            ) {
                copyCurrentDraft()
            }
            .fixedSize(horizontal: true, vertical: false)

            PlumeSubtlePillButton(
                title: l("action_ai.followup.open_compose"),
                systemImage: "square.and.pencil",
                prominentTint: draft == nil ? nil : palette.accentPrimary,
                isDisabled: draft == nil || isGenerating
            ) {
                if let draft {
                    onOpenInCompose(draft)
                }
            }
            .fixedSize(horizontal: true, vertical: false)
        }
        .padding(.horizontal, PlumeMetrics.space4)
        .padding(.vertical, PlumeMetrics.space2 + 2)
        .background(palette.canvasDetail)
    }

    private func factualVerificationPill(for currentDraft: ActionAiFollowUpDraft) -> some View {
        let missing = currentDraft.missingFacts
        let ok = missing.isEmpty
        return HStack(spacing: 5) {
            Image(systemName: ok ? "checkmark.shield.fill" : "exclamationmark.triangle.fill")
                .font(.system(size: 11, weight: .semibold))
            Text(ok ? l("action_ai.followup.fact_ok") : lf("action_ai.followup.fact_missing", missing.joined(separator: ", ")))
                .plumeFont(PlumeTypography.caption)
                .fontWeight(.medium)
                .lineLimit(1)
        }
        .foregroundStyle(ok ? palette.accentSuccess : palette.accentWarning)
        .padding(.horizontal, 9)
        .padding(.vertical, 4)
        .background(Capsule().fill(ok ? palette.accentSuccessSoft : palette.accentWarningSoft))
    }

    // MARK: - Execution

    private var matchingDetail: MessageDetail? {
        guard let detail = store.selectedDetail, detail.summary.id == entry.messageId else {
            return nil
        }
        return detail
    }

    private func bootstrapAndGenerate() {
        let detected = ActionItemsAiCopilotEngine.detectSourceLanguage(for: entry, detail: matchingDetail)
        detectedLanguage = detected
        manualLanguage = detected
        let resolved = ActionItemsAiCopilotEngine.resolveRecipientHint(
            for: entry,
            intent: intent,
            messages: store.messages,
            detail: matchingDetail
        )
        autoResolvedRecipient = resolved
        if restoreDraftIfCached(for: intent, resolvedRecipient: resolved) {
            return
        }
        if recipientHint.isEmpty {
            recipientHint = resolved
        }
        Task { await generateDraft() }
    }

    private func restoreDraftIfCached(for targetIntent: ActionAiFollowUpIntent, resolvedRecipient: String) -> Bool {
        guard let cached = sessionDraftsByIntent[targetIntent] else { return false }
        draft = cached
        tone = cached.tone
        recipientHint = cached.recipientHint.isEmpty ? resolvedRecipient : cached.recipientHint
        if cached.targetLanguage == detectedLanguage {
            useAutoLanguage = true
            manualLanguage = detectedLanguage
        } else {
            useAutoLanguage = false
            manualLanguage = cached.targetLanguage
        }
        errorMessage = nil
        return true
    }

    private func persistDraft(_ updated: ActionAiFollowUpDraft) {
        draft = updated
        sessionDraftsByIntent[updated.intent] = updated
        onDraftUpdated?(updated.intent, updated)
    }

    private func generateDraft() async {
        errorMessage = nil
        TranslationGlossaryStore.shared.configureForDemoIfNeeded(isDemo: isDemoActive, localeCode: localeCode)
        let target = effectiveTargetLanguage
        let glossaryEntries = TranslationGlossaryStore.shared.enabledEntries
        let cleanRecipient = recipientHint.trimmingCharacters(in: .whitespacesAndNewlines)

        let anchorId: String?
        if store.messages.contains(where: { $0.id == entry.messageId }) {
            anchorId = entry.messageId
        } else {
            anchorId = store.selectedMessageId ?? store.messages.first?.id
        }

        if isAiLive, let anchorId {
            isGenerating = true
            defer { isGenerating = false }
            do {
                let prompt = ActionItemsAiCopilotEngine.buildFollowUpPrompt(
                    entry: entry,
                    intent: intent,
                    tone: tone,
                    targetLanguage: target,
                    nativeNote: nativeNote,
                    nativeLanguage: nativeLanguage,
                    glossaryEntries: glossaryEntries,
                    detail: matchingDetail
                )
                let reply = try await store.client.aiDraftReply(
                    messageId: anchorId,
                    instruction: prompt,
                    outputLanguage: target.aiLanguageCode
                )
                var parsed = ActionItemsAiCopilotEngine.parseFollowUpResponse(
                    reply.body,
                    entry: entry,
                    intent: intent,
                    tone: tone,
                    targetLanguage: target,
                    nativeNote: nativeNote,
                    nativeLanguage: nativeLanguage,
                    recipientHint: cleanRecipient,
                    glossaryCount: glossaryEntries.count,
                    localeCode: localeCode
                )
                if let verified = try? await store.client.aiTranslateText(
                    subject: parsed.subject,
                    body: parsed.body,
                    targetLanguage: nativeLanguage.aiLanguageCode
                ) {
                    if !verified.translatedSubject.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                        parsed.backTranslationSubject = verified.translatedSubject
                    }
                    if !verified.translatedBody.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                        parsed.backTranslationBody = verified.translatedBody
                    }
                }
                persistDraft(parsed)
                if recipientHint.isEmpty && !parsed.recipientHint.isEmpty {
                    recipientHint = parsed.recipientHint
                }
                return
            } catch {
                if !isDemoActive {
                    errorMessage = lf("action_ai.followup.error_prefix", error.localizedDescription)
                }
            }
        }

        let fallbackDraft = ActionItemsAiCopilotEngine.demoFollowUpDraft(
            entry: entry,
            intent: intent,
            tone: tone,
            targetLanguage: target,
            nativeNote: nativeNote,
            nativeLanguage: nativeLanguage,
            recipientHint: cleanRecipient,
            glossaryCount: glossaryEntries.count,
            localeCode: localeCode,
            markAsDemo: isDemoActive
        )
        persistDraft(fallbackDraft)
    }

    private func reverifyBackTranslation() async {
        guard var current = draft else { return }
        if isAiLive {
            isVerifyingBackTranslation = true
            defer { isVerifyingBackTranslation = false }
            if let verified = try? await store.client.aiTranslateText(
                subject: current.subject,
                body: current.body,
                targetLanguage: nativeLanguage.aiLanguageCode
            ) {
                if !verified.translatedSubject.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                    current.backTranslationSubject = verified.translatedSubject
                }
                if !verified.translatedBody.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                    current.backTranslationBody = verified.translatedBody
                }
            }
        } else {
            let regenerated = ActionItemsAiCopilotEngine.demoFollowUpDraft(
                entry: entry,
                intent: current.intent,
                tone: current.tone,
                targetLanguage: current.targetLanguage,
                nativeNote: nativeNote,
                nativeLanguage: nativeLanguage,
                recipientHint: current.recipientHint,
                glossaryCount: current.glossaryAppliedCount,
                localeCode: localeCode,
                markAsDemo: isDemoActive
            )
            current.backTranslationSubject = regenerated.backTranslationSubject
            current.backTranslationBody = regenerated.backTranslationBody
        }
        current.missingFacts = ActionItemsAiCopilotEngine.verifyPreservedFacts(
            sourceTexts: [entry.task.title, entry.task.dueHint ?? "", nativeNote],
            draftText: "\(current.subject)\n\(current.body)"
        )
        persistDraft(current)
    }

    private func updateDraftText(subject: String, body: String) {
        guard var current = draft else { return }
        current.subject = subject
        current.body = body
        current.missingFacts = ActionItemsAiCopilotEngine.verifyPreservedFacts(
            sourceTexts: [entry.task.title, entry.task.dueHint ?? "", nativeNote],
            draftText: "\(subject)\n\(body)"
        )
        persistDraft(current)
    }

    private func copyCurrentDraft() {
        guard let draft else { return }
        let combined = "\(draft.subject)\n\n\(draft.body)"
        store.copyWithToast(value: combined, label: l("action_ai.followup.toast_copied"))
    }

    private func l(_ key: String) -> String {
        ActionItemsAiCopilotL10n.string(key, localeCode: localeCode)
    }

    private func lf(_ key: String, _ args: CVarArg...) -> String {
        let isZh = localeCode.lowercased().hasPrefix("zh")
        return String(format: l(key), locale: Locale(identifier: isZh ? "zh_Hans" : "en"), arguments: args)
    }
}
