import AppKit
import PlumeAppCore
import PlumeClient
import PlumeModels
import PlumeReaderKit
import SwiftUI

/// Dedicated 740×560 Atelier studio for drafting cross-language stakeholder cover emails
/// referencing the compiled Thread Case File, with back-translation verification and Open in Compose.
struct ThreadCaseFileAiHandoffSheetView: View {
    @Bindable var store: AppStore
    let document: ThreadCaseFileDocument
    let brief: ThreadCaseFileAiBrief?
    let isViewingDemoSample: Bool

    @Environment(\.dismiss) private var dismiss
    @Environment(\.openWindow) private var openWindow
    @Environment(\.openSettings) private var openSettings
    @Environment(\.plumePalette) private var palette
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    @State private var intent: ThreadCaseFileHandoffIntent = .executiveBriefing
    @State private var tone: ThreadCaseFileHandoffTone = .formal
    @State private var targetLanguage: TranslationTargetLanguage = .en
    @State private var userNote: String = ""
    @State private var draft: ThreadCaseFileHandoffDraft? = nil
    @State private var isGenerating: Bool = false
    @State private var errorMessage: String? = nil
    @State private var didCopyDraft: Bool = false
    @State private var generationTask: Task<Void, Never>? = nil
    @State private var copyResetTask: Task<Void, Never>? = nil

    private var localeCode: String { store.effectiveLocaleCode }
    private var isAiLive: Bool { store.settings.ai.enabled }
    private var isDemoActive: Bool {
        store.isDemoMode || store.launchDemoMode || CommandLine.arguments.contains("--demo")
    }
    private var canGenerate: Bool { isAiLive || isDemoActive || isViewingDemoSample }
    private var nativeLanguage: TranslationTargetLanguage {
        TranslationTargetLanguage.from(code: localeCode)
    }

    private func s(_ key: String) -> String {
        ThreadCaseFileAiL10n.string(key, localeCode: localeCode)
    }

    private func sf(_ key: String, _ args: CVarArg...) -> String {
        String(format: ThreadCaseFileAiL10n.string(key, localeCode: localeCode), locale: Locale(identifier: localeCode), arguments: args)
    }

    var body: some View {
        VStack(spacing: 0) {
            headerBar
            Rectangle().fill(palette.borderSubtle).frame(height: 1)
            HStack(spacing: 0) {
                leftControlsColumn.frame(width: 248)
                Rectangle().fill(palette.borderSubtle).frame(width: 1)
                rightDraftColumn.frame(maxWidth: .infinity, maxHeight: .infinity)
            }
            Rectangle().fill(palette.borderSubtle).frame(height: 1)
            footerBar
        }
        .frame(width: 740, height: 560)
        .background(palette.canvasDetail)
        .onAppear {
            targetLanguage = brief?.targetLanguage ?? TranslationTargetLanguage.from(code: localeCode)
            if (isViewingDemoSample || isDemoActive) && draft == nil {
                triggerGenerate()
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
                Image(systemName: "envelope.badge.shield.half.filled")
                    .font(.system(size: 13, weight: .semibold))
                    .foregroundStyle(palette.accentAi)
            }
            .frame(width: 30, height: 30)

            VStack(alignment: .leading, spacing: 1.5) {
                Text(s("cf_ai.handoff.title"))
                    .plumeFont(PlumeTypography.cardTitle)
                    .foregroundStyle(palette.inkPrimary)
                    .lineLimit(1)
                Text(s("cf_ai.handoff.subtitle"))
                    .plumeFont(PlumeTypography.caption)
                    .foregroundStyle(palette.inkSecondary)
                    .lineLimit(1)
            }

            Spacer(minLength: PlumeMetrics.space2)

            Button { dismiss() } label: {
                Text(s("cf_ai.handoff.close"))
                    .plumeFont(PlumeTypography.caption).fontWeight(.medium)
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
                    Text(s("cf_ai.handoff.ai_disabled"))
                        .font(.system(size: 10.5))
                        .foregroundStyle(palette.inkSecondary)
                        .lineLimit(1)
                    Button(s("cf_ai.drawer.open_ai_settings")) {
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
                    s(didCopyDraft ? "cf_ai.handoff.copied" : "cf_ai.handoff.copy"),
                    systemImage: didCopyDraft ? "checkmark" : "doc.on.doc"
                )
                .plumeFont(PlumeTypography.caption).fontWeight(.medium)
            }
            .buttonStyle(SettingsActionButtonStyle(variant: .secondary, compact: true))
            .disabled(draft == nil)

            Button { openInCompose() } label: {
                Label(s("cf_ai.handoff.open_compose"), systemImage: "paperplane.fill")
                    .plumeFont(PlumeTypography.caption).fontWeight(.semibold)
            }
            .buttonStyle(SettingsActionButtonStyle(variant: .primary, compact: true))
            .disabled(draft == nil)
        }
        .padding(.horizontal, PlumeMetrics.space4)
        .padding(.vertical, PlumeMetrics.space2 + 1)
        .background(palette.surfaceCard)
    }

    // MARK: - Left Controls

    private var leftControlsColumn: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: PlumeMetrics.space3) {
                VStack(alignment: .leading, spacing: 5) {
                    Text(s("cf_ai.handoff.intent_label"))
                        .font(.system(size: 10.5, weight: .semibold))
                        .foregroundStyle(palette.inkTertiary)
                    ForEach(ThreadCaseFileHandoffIntent.allCases) { item in
                        let isActive = intent == item
                        Button {
                            PlumeMotion.perform(PlumeMotion.snappy, reduceMotion: reduceMotion) { intent = item }
                        } label: {
                            HStack(spacing: 6) {
                                Image(systemName: item.systemImage)
                                    .font(.system(size: 10.5, weight: .semibold))
                                    .foregroundStyle(isActive ? palette.accentPrimary : palette.inkSecondary)
                                Text(item.localizedTitle(localeCode: localeCode))
                                    .font(.system(size: 11, weight: isActive ? .semibold : .medium))
                                    .foregroundStyle(palette.inkPrimary)
                                Spacer(minLength: 0)
                            }
                            .padding(.horizontal, 8)
                            .padding(.vertical, 6)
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

                VStack(alignment: .leading, spacing: 5) {
                    Text(s("cf_ai.handoff.tone_label"))
                        .font(.system(size: 10.5, weight: .semibold))
                        .foregroundStyle(palette.inkTertiary)
                    HStack(spacing: 5) {
                        ForEach(ThreadCaseFileHandoffTone.allCases) { item in
                            let isActive = tone == item
                            Button {
                                tone = item
                            } label: {
                                Text(item.localizedTitle(localeCode: localeCode))
                                    .font(.system(size: 10.5, weight: isActive ? .semibold : .medium))
                                    .foregroundStyle(isActive ? palette.inkOnAccent : palette.inkSecondary)
                                    .padding(.horizontal, 8)
                                    .padding(.vertical, 4)
                                    .background(Capsule().fill(isActive ? palette.accentPrimary : palette.surfaceSubtle))
                            }
                            .buttonStyle(.plain)
                            .focusEffectDisabled()
                        }
                    }
                }

                VStack(alignment: .leading, spacing: 4) {
                    Text(s("cf_ai.handoff.lang_label"))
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

                VStack(alignment: .leading, spacing: 4) {
                    Text(s("cf_ai.handoff.note_label"))
                        .font(.system(size: 10.5, weight: .semibold))
                        .foregroundStyle(palette.inkTertiary)
                    TextField(s("cf_ai.handoff.note_placeholder"), text: $userNote, axis: .vertical)
                        .textFieldStyle(.plain)
                        .font(.system(size: 11))
                        .lineLimit(2...4)
                        .padding(6)
                        .background(PlumeMetrics.roundedShape(PlumeMetrics.radiusXs).fill(palette.surfaceSubtle))
                        .overlay(PlumeMetrics.roundedShape(PlumeMetrics.radiusXs).strokeBorder(palette.borderSubtle, lineWidth: 0.75))
                }

                Button { triggerGenerate() } label: {
                    HStack(spacing: 5) {
                        Image(systemName: "sparkles").font(.system(size: 11, weight: .semibold))
                        Text(s(draft == nil ? "cf_ai.handoff.generate" : "cf_ai.handoff.regenerate"))
                            .plumeFont(PlumeTypography.caption).fontWeight(.semibold)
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

    // MARK: - Right Draft Column

    @ViewBuilder
    private var rightDraftColumn: some View {
        if isGenerating {
            VStack(spacing: PlumeMetrics.space2) {
                ProgressView().controlSize(.regular)
                Text(s("cf_ai.handoff.generating"))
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
                Button(s("cf_ai.drawer.error_retry")) { triggerGenerate() }
                    .buttonStyle(SettingsActionButtonStyle(variant: .secondary, compact: true))
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        } else if let activeDraft = draft {
            let liveCheck = ThreadCaseFileAiEngine.verifyHandoffFacts(
                subject: activeDraft.subject,
                body: activeDraft.body,
                entries: document.entries
            )
            ScrollView {
                VStack(alignment: .leading, spacing: PlumeMetrics.space2 + 2) {
                    VStack(alignment: .leading, spacing: 3) {
                        Text(s("cf_ai.handoff.subject_label"))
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
                        Text(sf("cf_ai.handoff.body_label", activeDraft.targetLanguage.nativeName))
                            .font(.system(size: 10, weight: .semibold))
                            .foregroundStyle(palette.inkTertiary)
                        TextEditor(text: Binding(
                            get: { draft?.body ?? "" },
                            set: { draft?.body = $0 }
                        ))
                        .font(.system(size: 11.5))
                        .scrollContentBackground(.hidden)
                        .padding(6)
                        .frame(minHeight: 190, maxHeight: 240)
                        .background(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm).fill(palette.surfaceCard))
                        .overlay(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm).strokeBorder(palette.borderSubtle, lineWidth: 1))
                    }

                    if !activeDraft.backTranslation.isEmpty {
                        VStack(alignment: .leading, spacing: 4) {
                            HStack(spacing: 4) {
                                Image(systemName: "character.bubble").font(.system(size: 10, weight: .semibold)).foregroundStyle(palette.accentAi)
                                Text(sf("cf_ai.handoff.back_translation_title", nativeLanguage.nativeName))
                                    .font(.system(size: 10.5, weight: .semibold))
                                    .foregroundStyle(palette.inkPrimary)
                            }
                            Text(activeDraft.backTranslation)
                                .font(.system(size: 11))
                                .foregroundStyle(palette.inkSecondary)
                                .fixedSize(horizontal: false, vertical: true)
                                .textSelection(.enabled)
                        }
                        .padding(PlumeMetrics.space2)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .background(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm).fill(palette.accentAiSoft.opacity(0.45)))
                        .overlay(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm).strokeBorder(palette.accentAi.opacity(0.22), lineWidth: 0.75))
                    }

                    factGuardBox(liveCheck)
                }
                .padding(PlumeMetrics.space3)
            }
        } else {
            VStack(spacing: PlumeMetrics.space2) {
                Image(systemName: "envelope.open.fill")
                    .font(.system(size: 22, weight: .medium))
                    .foregroundStyle(palette.accentAi)
                Button(s("cf_ai.handoff.generate")) { triggerGenerate() }
                    .buttonStyle(SettingsActionButtonStyle(variant: .primary, compact: true))
                    .disabled(!canGenerate)
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
    }

    private func factGuardBox(_ check: ThreadCaseFileAiFactCheck) -> some View {
        HStack(spacing: 6) {
            Image(systemName: check.isHealthy ? "checkmark.shield.fill" : "exclamationmark.triangle.fill")
                .font(.system(size: 10.5, weight: .semibold))
                .foregroundStyle(check.isHealthy ? palette.accentSuccess : palette.accentWarning)
            Text(s(check.isHealthy ? "cf_ai.handoff.fact_ok" : "cf_ai.handoff.fact_check"))
                .font(.system(size: 10.5, weight: .medium))
                .foregroundStyle(check.isHealthy ? palette.accentSuccess : palette.accentWarning)
            Spacer()
            if !check.validCitations.isEmpty {
                Text(sf("cf_ai.section.fact_citations_ok", Int64(check.validCitations.count)))
                    .font(.system(size: 10))
                    .foregroundStyle(palette.inkSecondary)
            }
        }
        .padding(PlumeMetrics.space2)
        .background(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm).fill(palette.surfaceSubtle.opacity(0.75)))
        .overlay(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm).strokeBorder(palette.borderSubtle, lineWidth: 0.75))
    }

    // MARK: - Actions

    private func triggerGenerate() {
        generationTask?.cancel()
        errorMessage = nil

        let chosenLang = targetLanguage
        let chosenIntent = intent
        let chosenTone = tone

        if isViewingDemoSample || (!isAiLive && isDemoActive) {
            draft = ThreadCaseFileAiEngine.demoHandoffDraft(
                document: document,
                brief: brief,
                intent: chosenIntent,
                tone: chosenTone,
                targetLanguage: chosenLang,
                nativeLanguage: nativeLanguage
            )
            return
        }

        guard isAiLive else { return }
        let glossary = ThreadCaseFileAiEngine.activeGlossaryEntries(
            matching: document.entries,
            isDemo: isDemoActive,
            localeCode: localeCode
        )
        let prompt = ThreadCaseFileAiEngine.buildHandoffPrompt(
            document: document,
            brief: brief,
            intent: chosenIntent,
            tone: chosenTone,
            targetLanguage: chosenLang,
            nativeLanguage: nativeLanguage,
            userNote: userNote,
            glossaryEntries: glossary.entries
        )
        guard let anchorId = document.entries.last?.id else { return }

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
                var parsed = ThreadCaseFileAiEngine.parseHandoffResponse(
                    rawBody: res.body,
                    rawSubject: res.subject,
                    document: document,
                    intent: chosenIntent,
                    tone: chosenTone,
                    targetLanguage: chosenLang
                )
                if parsed.backTranslation.isEmpty && chosenLang != nativeLanguage {
                    if let back = try? await store.client.aiTranslateText(
                        subject: parsed.subject,
                        body: parsed.body,
                        targetLanguage: nativeLanguage.aiLanguageCode
                    ), !Task.isCancelled {
                        parsed.backTranslation = back.translatedBody.trimmingCharacters(in: .whitespacesAndNewlines)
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
        store.prepareNewCompose()
        let acctId = store.composeState.accountId.isEmpty ? (store.accounts.first?.id ?? "") : store.composeState.accountId
        store.composeState.accountId = acctId
        store.composeState.subject = activeDraft.subject
        store.composeState.body = ComposeSignatureHelper.applyInitialSignature(
            body: activeDraft.body,
            signature: store.signatureForAccount(id: acctId, context: .newMessage)
        )
        store.composeState.suggestedTranslateLanguage = activeDraft.targetLanguage
        openWindow(id: "compose")
        dismiss()
    }
}
