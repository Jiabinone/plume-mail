import AppKit
import PlumeAppCore
import PlumeClient
import PlumeModels
import PlumeReaderKit
import SwiftUI

/// 680×560 Atelier sheet for drafting bilingual engineering incident replies
/// with live Technical Fact Preservation Guard, mother-tongue back-translation,
/// and one-click Compose handoff.
struct CodeInspectorAiReplySheetView: View {
    let store: AppStore?
    let messageDetail: MessageDetail?
    let block: ExtractedCodeBlock
    let subject: String
    let localeCode: String
    let diagnosis: CodeAiDiagnosisReport?
    let initialTargetLanguage: TranslationTargetLanguage
    let onOpenAiSettings: () -> Void

    @Environment(\.dismiss) private var dismiss
    @Environment(\.openWindow) private var openWindow
    @Environment(\.plumePalette) private var palette
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    @State private var intent: CodeAiReplyIntent = .acknowledgeEta
    @State private var tone: CodeAiReplyTone = .concise
    @State private var targetLanguage: TranslationTargetLanguage = .en
    @State private var editableSubject: String = ""
    @State private var editableBody: String = ""
    @State private var backTranslation: String = ""
    @State private var bilingualAppendix: String = ""
    @State private var includeBilingualAppendix: Bool = false
    @State private var isGenerating: Bool = false
    @State private var errorMessage: String? = nil
    @State private var didCopyDraft: Bool = false
    @State private var generationTask: Task<Void, Never>? = nil
    @State private var copyResetTask: Task<Void, Never>? = nil

    private var isAiLive: Bool { store?.settings.ai.enabled ?? false }
    private var isDemoActive: Bool {
        (store?.isDemoMode ?? false)
            || (store?.launchDemoMode ?? false)
            || CommandLine.arguments.contains("--demo")
    }
    private var nativeLanguage: TranslationTargetLanguage {
        TranslationTargetLanguage.from(code: localeCode)
    }

    private var liveFactCheck: CodeAiTechnicalFactCheck {
        CodeInspectorAiEngine.verifyTechnicalFactPreservation(
            block: block,
            draftText: "\(editableSubject)\n\(editableBody)"
        )
    }

    private func s(_ key: String) -> String {
        CodeInspectorAiL10n.string(key, localeCode: localeCode)
    }

    private func sf(_ key: String, _ args: CVarArg...) -> String {
        let isZh = localeCode.lowercased().hasPrefix("zh")
        let locale = Locale(identifier: isZh ? "zh_Hans" : "en")
        return String(
            format: CodeInspectorAiL10n.string(key, localeCode: localeCode),
            locale: locale,
            arguments: args
        )
    }

    var body: some View {
        VStack(spacing: 0) {
            headerBar
            Divider().overlay(palette.borderSubtle)

            HStack(spacing: 0) {
                leftControlsColumn
                    .frame(width: 224)
                Divider().overlay(palette.borderSubtle)
                rightEditorColumn
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
            }

            Divider().overlay(palette.borderSubtle)
            footerBar
        }
        .frame(width: 680, height: 560)
        .background(palette.canvasDetail)
        .onAppear {
            targetLanguage = initialTargetLanguage
            if editableBody.isEmpty {
                generateDraft()
            }
        }
        .onDisappear {
            generationTask?.cancel()
            generationTask = nil
            copyResetTask?.cancel()
            copyResetTask = nil
        }
    }

    // MARK: - Header & Footer

    private var headerBar: some View {
        HStack(spacing: PlumeMetrics.space3) {
            ZStack {
                PlumeMetrics.roundedShape(PlumeMetrics.radiusSm + 1)
                    .fill(palette.accentAiSoft)
                PlumeMetrics.roundedShape(PlumeMetrics.radiusSm + 1)
                    .strokeBorder(palette.accentAi.opacity(palette.isDark ? 0.36 : 0.22), lineWidth: 1)
                Image(systemName: "envelope.badge.shield.half.filled")
                    .font(.system(size: 13, weight: .semibold))
                    .foregroundStyle(palette.accentAi)
            }
            .frame(width: 30, height: 30)

            VStack(alignment: .leading, spacing: 1.5) {
                Text(s("code_ai.reply.title"))
                    .plumeFont(PlumeTypography.cardTitle)
                    .foregroundStyle(palette.inkPrimary)
                    .lineLimit(1)
                Text(s("code_ai.reply.subtitle"))
                    .plumeFont(PlumeTypography.caption)
                    .foregroundStyle(palette.inkSecondary)
                    .lineLimit(1)
            }

            Spacer(minLength: PlumeMetrics.space2)

            Button(s("code_ai.reply.close")) {
                dismiss()
            }
            .buttonStyle(SettingsActionButtonStyle(variant: .secondary, compact: true))
            .keyboardShortcut(.escape, modifiers: [])
        }
        .padding(.horizontal, PlumeMetrics.space4)
        .padding(.vertical, PlumeMetrics.space2 + 2)
    }

    private var footerBar: some View {
        HStack(spacing: PlumeMetrics.space2) {
            if !isAiLive && !isDemoActive {
                HStack(spacing: 6) {
                    Image(systemName: "sparkles")
                        .font(.system(size: 11))
                        .foregroundStyle(palette.accentAi)
                    Text(s("code_ai.reply.ai_disabled_banner"))
                        .font(.system(size: 10.5))
                        .foregroundStyle(palette.inkSecondary)
                        .lineLimit(1)
                    Button(s("code_ai.drawer.open_ai_settings")) {
                        dismiss()
                        onOpenAiSettings()
                    }
                    .buttonStyle(SettingsActionButtonStyle(variant: .secondary, compact: true))
                }
            }

            Spacer(minLength: PlumeMetrics.space2)

            Button {
                copyDraft()
            } label: {
                Label(
                    s(didCopyDraft ? "code_ai.reply.copied_draft" : "code_ai.reply.copy_draft"),
                    systemImage: didCopyDraft ? "checkmark" : "doc.on.doc"
                )
                .plumeFont(PlumeTypography.caption)
                .fontWeight(.medium)
            }
            .buttonStyle(SettingsActionButtonStyle(variant: .secondary, compact: true))
            .disabled(editableBody.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)

            Button {
                openInCompose()
            } label: {
                Label(s("code_ai.reply.open_compose"), systemImage: "paperplane.fill")
                    .plumeFont(PlumeTypography.caption)
                    .fontWeight(.semibold)
            }
            .buttonStyle(SettingsActionButtonStyle(variant: .primary, compact: true))
            .disabled(store == nil || editableBody.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
        }
        .padding(.horizontal, PlumeMetrics.space4)
        .padding(.vertical, PlumeMetrics.space2 + 2)
        .background(palette.surfaceCard)
    }

    // MARK: - Left Controls

    private var leftControlsColumn: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: PlumeMetrics.space3) {
                VStack(alignment: .leading, spacing: 5) {
                    Text(s("code_ai.reply.intent_label"))
                        .font(.system(size: 10.5, weight: .semibold))
                        .foregroundStyle(palette.inkTertiary)

                    ForEach(CodeAiReplyIntent.allCases) { item in
                        let isActive = intent == item
                        Button {
                            PlumeMotion.perform(PlumeMotion.snappy, reduceMotion: reduceMotion) {
                                intent = item
                            }
                            generateDraft()
                        } label: {
                            HStack(spacing: 6) {
                                Image(systemName: item.systemImage)
                                    .font(.system(size: 10.5, weight: .semibold))
                                    .foregroundStyle(isActive ? palette.accentPrimary : palette.inkSecondary)
                                Text(item.localizedTitle(localeCode: localeCode))
                                    .font(.system(size: 11, weight: isActive ? .semibold : .medium))
                                    .foregroundStyle(palette.inkPrimary)
                                    .lineLimit(1)
                                Spacer(minLength: 0)
                            }
                            .padding(.horizontal, 8)
                            .padding(.vertical, 6)
                            .background(
                                PlumeMetrics.roundedShape(PlumeMetrics.radiusSm)
                                    .fill(isActive ? palette.surfaceSelection : palette.surfaceCard)
                            )
                            .overlay(
                                PlumeMetrics.roundedShape(PlumeMetrics.radiusSm)
                                    .strokeBorder(
                                        isActive ? palette.surfaceSelectionBorder : palette.borderSubtle,
                                        lineWidth: 1
                                    )
                            )
                        }
                        .buttonStyle(PlumePressButtonStyle(pressedScale: 0.985))
                        .focusEffectDisabled()
                    }
                }

                VStack(alignment: .leading, spacing: 5) {
                    Text(s("code_ai.reply.tone_label"))
                        .font(.system(size: 10.5, weight: .semibold))
                        .foregroundStyle(palette.inkTertiary)
                    HStack(spacing: 4) {
                        ForEach(CodeAiReplyTone.allCases) { item in
                            let isActive = tone == item
                            Button {
                                tone = item
                                generateDraft()
                            } label: {
                                Text(item.localizedTitle(localeCode: localeCode))
                                    .font(.system(size: 10.5, weight: isActive ? .semibold : .medium))
                                    .foregroundStyle(isActive ? palette.accentPrimary : palette.inkSecondary)
                                    .padding(.horizontal, 7)
                                    .padding(.vertical, 4)
                                    .frame(maxWidth: .infinity)
                                    .background(
                                        PlumeMetrics.roundedShape(PlumeMetrics.radiusXs)
                                            .fill(isActive ? palette.accentPrimarySoft : palette.surfaceCard)
                                    )
                            }
                            .buttonStyle(.plain)
                            .focusEffectDisabled()
                        }
                    }
                }

                VStack(alignment: .leading, spacing: 5) {
                    Text(s("code_ai.reply.language_label"))
                        .font(.system(size: 10.5, weight: .semibold))
                        .foregroundStyle(palette.inkTertiary)
                    Menu {
                        ForEach(TranslationTargetLanguage.allCases) { lang in
                            Button {
                                targetLanguage = lang
                                generateDraft()
                            } label: {
                                HStack {
                                    Text(lang.nativeName)
                                    if lang == targetLanguage { Image(systemName: "checkmark") }
                                }
                            }
                        }
                    } label: {
                        HStack {
                            Image(systemName: "globe")
                                .font(.system(size: 10.5))
                                .foregroundStyle(palette.accentPrimary)
                            Text(targetLanguage.nativeName)
                                .font(.system(size: 11.5, weight: .medium))
                                .foregroundStyle(palette.inkPrimary)
                            Spacer()
                            Image(systemName: "chevron.down")
                                .font(.system(size: 8.5, weight: .semibold))
                                .foregroundStyle(palette.inkTertiary)
                        }
                        .padding(.horizontal, 8)
                        .padding(.vertical, 6)
                        .background(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm).fill(palette.surfaceCard))
                        .overlay(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm).strokeBorder(palette.borderSubtle, lineWidth: 1))
                    }
                    .menuStyle(.borderlessButton)
                }

                Toggle(isOn: $includeBilingualAppendix) {
                    Text(s("code_ai.reply.include_appendix"))
                        .font(.system(size: 10.5))
                        .foregroundStyle(palette.inkSecondary)
                }
                .toggleStyle(.checkbox)

                Button {
                    generateDraft()
                } label: {
                    Label(s("code_ai.reply.regenerate"), systemImage: "arrow.clockwise")
                        .font(.system(size: 11, weight: .medium))
                        .frame(maxWidth: .infinity)
                }
                .buttonStyle(SettingsActionButtonStyle(variant: .secondary, compact: true))
                .disabled(isGenerating)
            }
            .padding(PlumeMetrics.space3)
        }
        .background(palette.canvasList.opacity(0.6))
    }

    // MARK: - Right Editor & Fact Guard

    private var rightEditorColumn: some View {
        VStack(alignment: .leading, spacing: PlumeMetrics.space2 + 2) {
            if isGenerating {
                HStack(spacing: 8) {
                    ProgressView().controlSize(.small)
                    Text(s("code_ai.reply.generating"))
                        .font(.system(size: 11.5))
                        .foregroundStyle(palette.inkSecondary)
                }
                .padding(.vertical, 4)
            }

            if let errorMessage, !errorMessage.isEmpty {
                Text(errorMessage)
                    .font(.system(size: 10.5))
                    .foregroundStyle(palette.accentDanger)
                    .lineLimit(2)
            }

            VStack(alignment: .leading, spacing: 4) {
                Text(s("code_ai.reply.subject_label"))
                    .font(.system(size: 10.5, weight: .semibold))
                    .foregroundStyle(palette.inkTertiary)
                TextField("", text: $editableSubject)
                    .textFieldStyle(.plain)
                    .font(.system(size: 12, weight: .medium))
                    .foregroundStyle(palette.inkPrimary)
                    .padding(.horizontal, 8)
                    .padding(.vertical, 6)
                    .background(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm).fill(palette.surfaceCard))
                    .overlay(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm).strokeBorder(palette.borderSubtle, lineWidth: 1))
            }

            VStack(alignment: .leading, spacing: 4) {
                Text(s("code_ai.reply.body_label"))
                    .font(.system(size: 10.5, weight: .semibold))
                    .foregroundStyle(palette.inkTertiary)
                TextEditor(text: $editableBody)
                    .font(.system(size: 12))
                    .foregroundStyle(palette.inkPrimary)
                    .scrollContentBackground(.hidden)
                    .padding(6)
                    .frame(maxHeight: .infinity)
                    .background(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm).fill(palette.surfaceCard))
                    .overlay(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm).strokeBorder(palette.borderSubtle, lineWidth: 1))
            }

            factGuardStrip(liveFactCheck)

            backTranslationBox
        }
        .padding(PlumeMetrics.space3)
    }

    private func factGuardStrip(_ check: CodeAiTechnicalFactCheck) -> some View {
        VStack(alignment: .leading, spacing: 5) {
            HStack(spacing: 6) {
                Image(systemName: check.isAllPreserved ? "checkmark.shield.fill" : "exclamationmark.triangle.fill")
                    .font(.system(size: 11, weight: .semibold))
                    .foregroundStyle(check.isAllPreserved ? palette.accentSuccess : palette.accentWarning)

                if check.expectedTokens.isEmpty {
                    Text(s("code_ai.reply.fact_guard_empty"))
                        .font(.system(size: 10.5, weight: .medium))
                        .foregroundStyle(palette.inkSecondary)
                } else if check.isAllPreserved {
                    Text(sf("code_ai.reply.fact_guard_ok", Int64(check.expectedTokens.count)))
                        .font(.system(size: 10.5, weight: .medium))
                        .foregroundStyle(palette.accentSuccess)
                } else {
                    Text(sf("code_ai.reply.fact_guard_missing", Int64(check.missingTokens.count)))
                        .font(.system(size: 10.5, weight: .medium))
                        .foregroundStyle(palette.accentWarning)
                }
                Spacer(minLength: 0)
            }

            if !check.missingTokens.isEmpty {
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 5) {
                        ForEach(check.missingTokens, id: \.self) { token in
                            Button {
                                insertMissingToken(token)
                            } label: {
                                Text(sf("code_ai.reply.fact_guard_insert", token))
                                    .font(.system(size: 10, weight: .semibold, design: .monospaced))
                                    .foregroundStyle(palette.accentPrimary)
                                    .padding(.horizontal, 7)
                                    .padding(.vertical, 3)
                                    .background(Capsule().fill(palette.accentPrimarySoft))
                            }
                            .buttonStyle(.plain)
                            .focusEffectDisabled()
                        }
                    }
                }
            }
        }
        .padding(8)
        .background(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm).fill(palette.surfaceSubtle.opacity(0.8)))
        .overlay(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm).strokeBorder(palette.borderSubtle, lineWidth: 0.75))
    }

    private var backTranslationBox: some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(s("code_ai.reply.back_translation_label"))
                .font(.system(size: 10.5, weight: .semibold))
                .foregroundStyle(palette.inkTertiary)

            if targetLanguage == nativeLanguage && backTranslation.isEmpty {
                Text(s("code_ai.reply.back_translation_same_lang"))
                    .font(.system(size: 11))
                    .foregroundStyle(palette.inkTertiary)
            } else {
                ScrollView(.vertical, showsIndicators: true) {
                    Text(backTranslation.isEmpty ? "—" : backTranslation)
                        .font(.system(size: 11))
                        .foregroundStyle(palette.inkSecondary)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .textSelection(.enabled)
                }
                .frame(height: 62)
            }
        }
        .padding(8)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm).fill(palette.surfaceCard))
        .overlay(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm).strokeBorder(palette.borderSubtle, lineWidth: 1))
    }

    // MARK: - Actions

    private func generateDraft() {
        generationTask?.cancel()
        errorMessage = nil

        let chosenIntent = intent
        let chosenTone = tone
        let chosenLang = targetLanguage

        if !isAiLive || isDemoActive {
            let template = CodeInspectorAiEngine.demoReplyDraft(
                for: block,
                diagnosis: diagnosis,
                subject: subject,
                intent: chosenIntent,
                tone: chosenTone,
                targetLanguage: chosenLang,
                nativeLanguage: nativeLanguage,
                localeCode: localeCode
            )
            applyDraft(template)
            return
        }

        guard let store else { return }
        let glossary = CodeInspectorAiEngine.activeGlossaryEntries(
            matching: block,
            subject: subject,
            isDemo: isDemoActive,
            localeCode: localeCode
        )
        let prompt = CodeInspectorAiEngine.buildReplyPrompt(
            block: block,
            diagnosis: diagnosis,
            subject: subject,
            intent: chosenIntent,
            tone: chosenTone,
            targetLanguage: chosenLang,
            uiLocaleCode: localeCode,
            glossaryTerms: glossary.entries
        )
        let anchorId = messageDetail?.summary.id
            ?? store.selectedDetail?.summary.id
            ?? store.messages.first?.id

        isGenerating = true
        generationTask = Task { @MainActor in
            defer { isGenerating = false }
            do {
                let rawBody: String
                let rawSubject: String?
                if let anchorId, !anchorId.isEmpty {
                    let res = try await store.client.aiDraftReply(
                        messageId: anchorId,
                        instruction: prompt,
                        outputLanguage: chosenLang.aiLanguageCode
                    )
                    rawBody = res.body
                    rawSubject = res.subject
                } else {
                    let res = try await store.client.aiCompleteText(
                        system: "Incident Reply Draft",
                        prompt: prompt,
                        scenario: "compose",
                        outputLanguage: chosenLang.aiLanguageCode,
                        responseFormat: "json",
                        glossary: nil
                    )
                    rawBody = res.text
                    rawSubject = nil
                }
                guard !Task.isCancelled else { return }

                var parsed = CodeInspectorAiEngine.parseReplyResponse(
                    rawBody,
                    rawSubject: rawSubject,
                    block: block,
                    diagnosis: diagnosis,
                    subject: subject,
                    intent: chosenIntent,
                    tone: chosenTone,
                    targetLanguage: chosenLang,
                    uiLocaleCode: localeCode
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
                applyDraft(parsed)
            } catch {
                guard !Task.isCancelled else { return }
                errorMessage = error.localizedDescription
            }
        }
    }

    private func applyDraft(_ draft: CodeAiReplyDraft) {
        editableSubject = draft.subject
        editableBody = draft.body
        backTranslation = draft.backTranslation
        bilingualAppendix = draft.bilingualAppendix
    }

    private func insertMissingToken(_ token: String) {
        let trimmed = editableBody.trimmingCharacters(in: .whitespacesAndNewlines)
        if trimmed.isEmpty {
            editableBody = token
        } else {
            editableBody = "\(trimmed)\nRef: \(token)"
        }
    }

    private func composedBodyText() -> String {
        let cleanBody = editableBody.trimmingCharacters(in: .whitespacesAndNewlines)
        guard includeBilingualAppendix, !bilingualAppendix.isEmpty else {
            return cleanBody
        }
        return "\(cleanBody)\n\n\(bilingualAppendix)"
    }

    private func copyDraft() {
        let text = "\(editableSubject)\n\n\(composedBodyText())"
        NSPasteboard.general.clearContents()
        NSPasteboard.general.setString(text, forType: .string)
        didCopyDraft = true
        copyResetTask?.cancel()
        copyResetTask = Task { @MainActor in
            try? await Task.sleep(for: .seconds(1.6))
            guard !Task.isCancelled else { return }
            didCopyDraft = false
        }
    }

    private func openInCompose() {
        guard let store else { return }
        let finalBody = composedBodyText()
        if let detail = messageDetail ?? store.selectedDetail {
            store.prepareReply(detail: detail, replyAll: false)
            let sig = store.signatureForAccount(id: detail.summary.accountId, context: .reply)
            store.composeState.subject = editableSubject
            store.composeState.body = ComposeSignatureHelper.applyInitialSignature(body: finalBody, signature: sig)
        } else {
            store.prepareNewCompose()
            let acctId = store.composeState.accountId.isEmpty
                ? (store.accounts.first?.id ?? "")
                : store.composeState.accountId
            store.composeState.accountId = acctId
            store.composeState.subject = editableSubject
            let sig = store.signatureForAccount(id: acctId, context: .newMessage)
            store.composeState.body = ComposeSignatureHelper.applyInitialSignature(body: finalBody, signature: sig)
        }
        store.composeState.suggestedTranslateLanguage = targetLanguage
        openWindow(id: "compose")
        dismiss()
    }
}
