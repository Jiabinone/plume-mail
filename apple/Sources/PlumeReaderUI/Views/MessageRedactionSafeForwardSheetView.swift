import AppKit
import PlumeAppCore
import PlumeClient
import PlumeModels
import PlumeReaderKit
import SwiftUI

/// Dedicated 780×580 Atelier studio sheet that converts redacted message facts into a
/// zero-leak executive forward in any target language with live back-translation check.
struct MessageRedactionSafeForwardSheetView: View {
    @Bindable var store: AppStore
    let detail: MessageDetail
    let regexReport: MessageRedactionReport
    let semanticFindings: [SemanticRedactionFinding]
    let disabledCategories: Set<RedactionCategory>
    let excludedRegexIds: Set<String>
    let enabledSemanticIds: Set<String>
    let selectedStyle: RedactionStyle
    let onOpenCompose: () -> Void

    @Environment(\.dismiss) private var dismiss
    @Environment(\.openSettings) private var openSettings
    @Environment(\.plumePalette) private var palette
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    @State private var targetLanguage: TranslationTargetLanguage
    @State private var audience: SafeForwardAudience = .externalClient
    @State private var userInstruction: String = ""
    @State private var draft: SafeBilingualForwardDraft? = nil
    @State private var isGenerating: Bool = false
    @State private var isBackTranslating: Bool = false
    @State private var errorMessage: String? = nil
    @State private var didCopyMarkdown: Bool = false
    @State private var scrubNotice: String? = nil
    @State private var generationTask: Task<Void, Never>? = nil
    @State private var copyResetTask: Task<Void, Never>? = nil

    init(
        store: AppStore,
        detail: MessageDetail,
        regexReport: MessageRedactionReport,
        semanticFindings: [SemanticRedactionFinding],
        disabledCategories: Set<RedactionCategory>,
        excludedRegexIds: Set<String>,
        enabledSemanticIds: Set<String>,
        selectedStyle: RedactionStyle,
        onOpenCompose: @escaping () -> Void
    ) {
        self.store = store
        self.detail = detail
        self.regexReport = regexReport
        self.semanticFindings = semanticFindings
        self.disabledCategories = disabledCategories
        self.excludedRegexIds = excludedRegexIds
        self.enabledSemanticIds = enabledSemanticIds
        self.selectedStyle = selectedStyle
        self.onOpenCompose = onOpenCompose
        self._targetLanguage = State(
            initialValue: MessageRedactionAiEngine.recommendedForwardLanguage(
                subject: regexReport.subject,
                body: regexReport.body,
                uiLocaleCode: store.effectiveLocaleCode
            )
        )
    }

    private var localeCode: String { store.effectiveLocaleCode }
    private var isAiLive: Bool { store.settings.ai.enabled }
    private var isDemoActive: Bool {
        store.isDemoMode || store.launchDemoMode || CommandLine.arguments.contains("--demo")
    }
    private var canGenerate: Bool { isAiLive || isDemoActive }
    private var nativeLanguage: TranslationTargetLanguage {
        TranslationTargetLanguage.from(code: localeCode)
    }
    private var sensitiveLiterals: [String] {
        MessageRedactionAiEngine.activeSensitiveLiterals(
            report: regexReport,
            semanticFindings: semanticFindings,
            disabledCategories: disabledCategories,
            excludedRegexIds: excludedRegexIds,
            enabledSemanticIds: enabledSemanticIds
        )
    }
    private var liveLeakedTokens: [String] {
        guard let draft else { return [] }
        return MessageRedactionAiEngine.verifyZeroLeakage(
            subject: draft.subject,
            body: draft.body,
            sensitiveLiterals: sensitiveLiterals
        )
    }

    private func s(_ key: String) -> String {
        MessageRedactionAiL10n.string(key, localeCode: localeCode)
    }

    private func sf(_ key: String, _ args: CVarArg...) -> String {
        String(format: MessageRedactionAiL10n.string(key, localeCode: localeCode), locale: Locale(identifier: localeCode), arguments: args)
    }

    var body: some View {
        VStack(spacing: 0) {
            headerBar
            hairlineDivider
            controlsBar
            hairlineDivider
            workspaceContent
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            hairlineDivider
            footerBar
        }
        .frame(width: 780, height: 580)
        .background(palette.canvasDetail)
        .onAppear {
            if isDemoActive && draft == nil {
                triggerGenerate()
            }
        }
        .onDisappear {
            generationTask?.cancel()
            generationTask = nil
            copyResetTask?.cancel()
            copyResetTask = nil
        }
    }

    // MARK: - Header & Controls

    private var headerBar: some View {
        HStack(spacing: PlumeMetrics.space3) {
            ZStack {
                PlumeMetrics.roundedShape(PlumeMetrics.radiusSm + 1)
                    .fill(palette.accentAiSoft)
                PlumeMetrics.roundedShape(PlumeMetrics.radiusSm + 1)
                    .strokeBorder(palette.accentAi.opacity(palette.isDark ? 0.36 : 0.22), lineWidth: 1)
                Image(systemName: "shield.lefthalf.filled.badge.checkmark")
                    .font(.system(size: 13.5, weight: .semibold))
                    .foregroundStyle(palette.accentAi)
            }
            .frame(width: 30, height: 30)

            VStack(alignment: .leading, spacing: 1.5) {
                Text(s("redact_ai.forward.title"))
                    .plumeFont(PlumeTypography.cardTitle)
                    .foregroundStyle(palette.inkPrimary)
                    .lineLimit(1)
                Text(s("redact_ai.forward.subtitle"))
                    .plumeFont(PlumeTypography.caption)
                    .foregroundStyle(palette.inkSecondary)
                    .lineLimit(1)
            }

            Spacer(minLength: PlumeMetrics.space2)

            if draft != nil {
                zeroLeakHeaderBadge
            }

            Button { dismiss() } label: {
                Text(s("redact_ai.forward.close"))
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

    private var zeroLeakHeaderBadge: some View {
        let leaks = liveLeakedTokens
        let clean = leaks.isEmpty
        let fg = clean ? palette.accentSuccess : palette.accentDanger
        let bg = clean ? palette.accentSuccessSoft : palette.accentDangerSoft
        let label = clean
            ? s("redact_ai.forward.guard_clean_title")
            : sf("redact_ai.forward.guard_leak_title", Int64(leaks.count))

        return HStack(spacing: 4) {
            Image(systemName: clean ? "checkmark.shield.fill" : "exclamationmark.triangle.fill")
                .font(.system(size: 10, weight: .semibold))
            Text(label)
                .plumeFont(PlumeTypography.badgeCount)
                .lineLimit(1)
        }
        .foregroundStyle(fg)
        .padding(.horizontal, 8)
        .padding(.vertical, 3.5)
        .background(Capsule().fill(bg))
        .overlay(Capsule().strokeBorder(fg.opacity(0.28), lineWidth: 1))
        .fixedSize()
    }

    private var controlsBar: some View {
        VStack(alignment: .leading, spacing: PlumeMetrics.space2) {
            HStack(spacing: PlumeMetrics.space3) {
                HStack(spacing: 6) {
                    Text(s("redact_ai.forward.target_lang"))
                        .plumeFont(PlumeTypography.caption)
                        .foregroundStyle(palette.inkSecondary)
                    Picker("", selection: $targetLanguage) {
                        ForEach(TranslationTargetLanguage.allCases) { lang in
                            Text(lang.nativeName).tag(lang)
                        }
                    }
                    .labelsHidden()
                    .controlSize(.small)
                    .frame(width: 132)
                }

                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 6) {
                        ForEach(SafeForwardAudience.allCases) { item in
                            audienceChip(item)
                        }
                    }
                }
            }

            HStack(spacing: PlumeMetrics.space2) {
                TextField(s("redact_ai.forward.instruction_placeholder"), text: $userInstruction)
                    .textFieldStyle(.plain)
                    .font(.system(size: 11.5))
                    .padding(.horizontal, 8)
                    .padding(.vertical, 5)
                    .background(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm).fill(palette.surfaceCard))
                    .overlay(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm).strokeBorder(palette.borderSubtle, lineWidth: 1))

                Button(action: triggerGenerate) {
                    HStack(spacing: 5) {
                        if isGenerating {
                            ProgressView().controlSize(.mini).scaleEffect(0.72).frame(width: 11, height: 11)
                        } else {
                            Image(systemName: "sparkles").font(.system(size: 11, weight: .semibold))
                        }
                        Text(s(draft == nil ? "redact_ai.forward.generate" : "redact_ai.forward.regenerate"))
                            .plumeFont(PlumeTypography.caption)
                            .fontWeight(.semibold)
                            .lineLimit(1)
                    }
                }
                .buttonStyle(SettingsActionButtonStyle(variant: .primary, compact: true))
                .disabled(isGenerating || !canGenerate)
                .fixedSize()
            }
        }
        .padding(.horizontal, PlumeMetrics.space4)
        .padding(.vertical, PlumeMetrics.space2 + 2)
        .background(palette.surfaceSubtle.opacity(palette.isDark ? 0.45 : 0.65))
    }

    private func audienceChip(_ option: SafeForwardAudience) -> some View {
        let isActive = audience == option
        return Button {
            PlumeMotion.perform(PlumeMotion.snappy, reduceMotion: reduceMotion) {
                audience = option
            }
        } label: {
            HStack(spacing: 4.5) {
                Image(systemName: option.systemImage)
                    .font(.system(size: 10, weight: .semibold))
                Text(option.localizedTitle(localeCode: localeCode))
                    .plumeFont(PlumeTypography.caption)
                    .fontWeight(isActive ? .semibold : .medium)
                    .lineLimit(1)
            }
            .foregroundStyle(isActive ? palette.accentAi : palette.inkSecondary)
            .padding(.horizontal, 9)
            .padding(.vertical, 4)
            .background(Capsule().fill(isActive ? palette.accentAiSoft : palette.surfaceCard))
            .overlay(
                Capsule().strokeBorder(
                    isActive ? palette.accentAi.opacity(0.42) : palette.borderSubtle,
                    lineWidth: 1
                )
            )
        }
        .buttonStyle(PlumePressButtonStyle())
        .help(option.localizedSubtitle(localeCode: localeCode))
    }

    // MARK: - Workspace Content

    @ViewBuilder
    private var workspaceContent: some View {
        if isGenerating && draft == nil {
            VStack(spacing: PlumeMetrics.space2) {
                ProgressView().controlSize(.regular)
                Text(s("redact_ai.forward.generating"))
                    .plumeFont(PlumeTypography.caption)
                    .foregroundStyle(palette.inkSecondary)
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        } else if let errorMessage, draft == nil {
            VStack(spacing: PlumeMetrics.space2) {
                Image(systemName: "exclamationmark.triangle.fill")
                    .font(.system(size: 20, weight: .semibold))
                    .foregroundStyle(palette.accentDanger)
                Text(errorMessage)
                    .plumeFont(PlumeTypography.caption)
                    .foregroundStyle(palette.accentDanger)
                    .multilineTextAlignment(.center)
                    .padding(.horizontal, PlumeMetrics.space6)
                Button(s("redact_ai.advisor.error_retry"), action: triggerGenerate)
                    .buttonStyle(SettingsActionButtonStyle(variant: .secondary, compact: true))
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        } else if let activeDraft = draft {
            VStack(spacing: 0) {
                HStack(spacing: 0) {
                    targetForwardPane(activeDraft)
                        .frame(maxWidth: .infinity, maxHeight: .infinity)
                    Rectangle().fill(palette.borderSubtle).frame(width: 1)
                    backTranslationPane(activeDraft)
                        .frame(maxWidth: .infinity, maxHeight: .infinity)
                }
                hairlineDivider
                zeroLeakGuardBanner(activeDraft)
            }
        } else {
            VStack(spacing: PlumeMetrics.space2) {
                Image(systemName: "sparkles.rectangle.stack")
                    .font(.system(size: 24, weight: .medium))
                    .foregroundStyle(palette.accentAi)
                Text(s("redact_ai.forward.empty_title"))
                    .plumeFont(PlumeTypography.cardTitle)
                    .foregroundStyle(palette.inkPrimary)
                Text(s("redact_ai.forward.empty_subtitle"))
                    .plumeFont(PlumeTypography.caption)
                    .foregroundStyle(palette.inkSecondary)
                    .multilineTextAlignment(.center)
                    .frame(maxWidth: 340)
                if canGenerate {
                    Button(s("redact_ai.forward.generate"), action: triggerGenerate)
                        .buttonStyle(SettingsActionButtonStyle(variant: .primary, compact: true))
                        .padding(.top, 4)
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
    }

    private func targetForwardPane(_ activeDraft: SafeBilingualForwardDraft) -> some View {
        VStack(alignment: .leading, spacing: PlumeMetrics.space2) {
            HStack {
                Text(sf("redact_ai.forward.target_pane_title", activeDraft.targetLanguage.nativeName))
                    .plumeFont(PlumeTypography.sectionHeader)
                    .foregroundStyle(palette.inkTertiary)
                Spacer()
                if activeDraft.glossaryAppliedCount > 0 {
                    Text(sf("redact_ai.forward.glossary_badge", Int64(activeDraft.glossaryAppliedCount)))
                        .font(.system(size: 10, weight: .semibold))
                        .foregroundStyle(palette.accentAi)
                        .padding(.horizontal, 6)
                        .padding(.vertical, 2)
                        .background(Capsule().fill(palette.accentAiSoft))
                }
            }

            VStack(alignment: .leading, spacing: 3) {
                Text(s("redact_ai.forward.subject_label"))
                    .font(.system(size: 10, weight: .semibold))
                    .foregroundStyle(palette.inkTertiary)
                TextField("", text: Binding(
                    get: { draft?.subject ?? "" },
                    set: { draft?.subject = $0 }
                ))
                .textFieldStyle(.plain)
                .font(.system(size: 12, weight: .semibold))
                .padding(.horizontal, 8)
                .padding(.vertical, 5)
                .background(PlumeMetrics.roundedShape(PlumeMetrics.radiusXs).fill(palette.surfaceCard))
                .overlay(PlumeMetrics.roundedShape(PlumeMetrics.radiusXs).strokeBorder(palette.borderSubtle, lineWidth: 1))
            }

            VStack(alignment: .leading, spacing: 3) {
                Text(s("redact_ai.forward.body_label"))
                    .font(.system(size: 10, weight: .semibold))
                    .foregroundStyle(palette.inkTertiary)
                TextEditor(text: Binding(
                    get: { draft?.body ?? "" },
                    set: { draft?.body = $0 }
                ))
                .font(.system(size: 12))
                .scrollContentBackground(.hidden)
                .padding(6)
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .background(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm).fill(palette.surfaceCard))
                .overlay(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm).strokeBorder(palette.borderSubtle, lineWidth: 1))
            }
        }
        .padding(PlumeMetrics.space3)
    }

    private func backTranslationPane(_ activeDraft: SafeBilingualForwardDraft) -> some View {
        VStack(alignment: .leading, spacing: PlumeMetrics.space2) {
            HStack(spacing: 6) {
                Image(systemName: "character.bubble")
                    .font(.system(size: 11, weight: .semibold))
                    .foregroundStyle(palette.accentAi)
                Text(sf("redact_ai.forward.back_pane_title", nativeLanguage.nativeName))
                    .plumeFont(PlumeTypography.sectionHeader)
                    .foregroundStyle(palette.inkTertiary)
                Spacer()
                if isBackTranslating {
                    ProgressView().controlSize(.mini)
                }
            }

            if isBackTranslating && activeDraft.backTranslationBody.isEmpty {
                VStack(spacing: PlumeMetrics.space2) {
                    ProgressView().controlSize(.small)
                    Text(s("redact_ai.forward.back_loading"))
                        .plumeFont(PlumeTypography.caption)
                        .foregroundStyle(palette.inkSecondary)
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            } else if activeDraft.backTranslationBody.isEmpty {
                Text(s("redact_ai.forward.back_empty"))
                    .plumeFont(PlumeTypography.caption)
                    .foregroundStyle(palette.inkTertiary)
                    .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .center)
            } else {
                ScrollView {
                    VStack(alignment: .leading, spacing: PlumeMetrics.space2) {
                        if !activeDraft.backTranslationSubject.isEmpty {
                            Text(activeDraft.backTranslationSubject)
                                .font(.system(size: 12, weight: .semibold))
                                .foregroundStyle(palette.inkPrimary)
                                .textSelection(.enabled)
                            hairlineDivider
                        }
                        Text(activeDraft.backTranslationBody)
                            .font(.system(size: 12))
                            .lineSpacing(3)
                            .foregroundStyle(palette.inkSecondary)
                            .textSelection(.enabled)
                            .frame(maxWidth: .infinity, alignment: .leading)
                    }
                    .padding(PlumeMetrics.space3)
                }
                .background(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm).fill(palette.accentAiSoft.opacity(palette.isDark ? 0.22 : 0.36)))
                .overlay(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm).strokeBorder(palette.accentAi.opacity(0.22), lineWidth: 0.75))
            }
        }
        .padding(PlumeMetrics.space3)
    }

    private func zeroLeakGuardBanner(_ activeDraft: SafeBilingualForwardDraft) -> some View {
        let leaks = liveLeakedTokens
        let clean = leaks.isEmpty
        let fg = clean ? palette.accentSuccess : palette.accentDanger
        let bg = clean ? palette.accentSuccessSoft.opacity(0.65) : palette.accentDangerSoft.opacity(0.85)

        return HStack(spacing: PlumeMetrics.space2) {
            Image(systemName: clean ? "checkmark.shield.fill" : "exclamationmark.triangle.fill")
                .font(.system(size: 13, weight: .semibold))
                .foregroundStyle(fg)

            VStack(alignment: .leading, spacing: 2) {
                Text(clean ? s("redact_ai.forward.guard_clean_title") : sf("redact_ai.forward.guard_leak_title", Int64(leaks.count)))
                    .font(.system(size: 11.5, weight: .semibold))
                    .foregroundStyle(fg)

                if clean {
                    Text(scrubNotice ?? s("redact_ai.forward.guard_clean_desc"))
                        .font(.system(size: 10.5))
                        .foregroundStyle(palette.inkSecondary)
                        .lineLimit(1)
                } else {
                    HStack(spacing: 5) {
                        Text(s("redact_ai.forward.guard_leak_desc"))
                            .font(.system(size: 10.5))
                            .foregroundStyle(palette.inkSecondary)
                        ForEach(leaks.prefix(4), id: \.self) { token in
                            Text(token)
                                .font(.system(size: 10, design: .monospaced))
                                .foregroundStyle(palette.accentDanger)
                                .padding(.horizontal, 5)
                                .padding(.vertical, 1)
                                .background(Capsule().fill(palette.surfaceCard))
                        }
                    }
                }
            }

            Spacer(minLength: PlumeMetrics.space2)

            if !clean {
                Button(s("redact_ai.forward.auto_scrub")) {
                    scrubLeaksInDraft(leaks)
                }
                .buttonStyle(SettingsActionButtonStyle(variant: .destructive, compact: true))
                .fixedSize()
            }
        }
        .padding(.horizontal, PlumeMetrics.space4)
        .padding(.vertical, 8)
        .background(bg)
    }

    // MARK: - Footer

    private var footerBar: some View {
        HStack(spacing: PlumeMetrics.space2) {
            if !canGenerate {
                HStack(spacing: 6) {
                    Image(systemName: "sparkles").font(.system(size: 11)).foregroundStyle(palette.accentAi)
                    Text(s("redact_ai.forward.ai_disabled_banner"))
                        .font(.system(size: 10.5))
                        .foregroundStyle(palette.inkSecondary)
                        .lineLimit(1)
                    Button(s("redact_ai.advisor.open_settings")) {
                        dismiss()
                        store.selectedSettingsTab = .ai
                        openSettings()
                    }
                    .buttonStyle(SettingsActionButtonStyle(variant: .secondary, compact: true))
                }
            }

            Spacer(minLength: PlumeMetrics.space2)

            Button { copyMarkdown() } label: {
                Label(
                    s(didCopyMarkdown ? "redact_ai.forward.copied_markdown" : "redact_ai.forward.copy_markdown"),
                    systemImage: didCopyMarkdown ? "checkmark" : "doc.on.doc"
                )
                .plumeFont(PlumeTypography.caption)
                .fontWeight(.medium)
            }
            .buttonStyle(SettingsActionButtonStyle(variant: .secondary, compact: true))
            .disabled(draft == nil)

            Button { openInCompose() } label: {
                Label(s("redact_ai.forward.open_compose"), systemImage: "paperplane.fill")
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

    private var hairlineDivider: some View {
        Rectangle().fill(palette.borderSubtle).frame(height: 1)
    }

    // MARK: - Actions & Orchestration

    private func triggerGenerate() {
        generationTask?.cancel()
        errorMessage = nil
        scrubNotice = nil

        let chosenLang = targetLanguage
        let chosenAudience = audience
        let note = userInstruction
        let activeSemantic = semanticFindings.filter { enabledSemanticIds.contains($0.id) }
        let redactedSubject = MessageRedactionAiEngine.applyCombinedRedaction(
            to: regexReport.subject,
            regexFindings: regexReport.subjectFindings,
            semanticFindings: activeSemantic.filter { $0.target == .subject },
            disabledCategories: disabledCategories,
            excludedRegexIds: excludedRegexIds,
            enabledSemanticIds: enabledSemanticIds,
            style: selectedStyle
        )
        let redactedBody = MessageRedactionAiEngine.applyCombinedRedaction(
            to: regexReport.body,
            regexFindings: regexReport.bodyFindings,
            semanticFindings: activeSemantic.filter { $0.target == .body },
            disabledCategories: disabledCategories,
            excludedRegexIds: excludedRegexIds,
            enabledSemanticIds: enabledSemanticIds,
            style: selectedStyle
        )
        let glossary = MessageRedactionAiEngine.activeGlossaryEntries(
            matchingSubject: regexReport.subject,
            body: regexReport.body,
            isDemo: isDemoActive,
            localeCode: localeCode
        )
        let senderLabel = detail.summary.from.displayLabel
        let literals = sensitiveLiterals

        if !isAiLive && isDemoActive {
            draft = MessageRedactionAiEngine.demoSafeBilingualForward(
                redactedSubject: redactedSubject,
                redactedBody: redactedBody,
                senderLabel: senderLabel,
                targetLanguage: chosenLang,
                nativeLanguage: nativeLanguage,
                audience: chosenAudience,
                userInstruction: note,
                sensitiveLiterals: literals,
                glossaryAppliedCount: glossary.entries.count
            )
            return
        }

        guard isAiLive else { return }
        let prompt = MessageRedactionAiEngine.buildSafeForwardPrompt(
            redactedSubject: redactedSubject,
            redactedBody: redactedBody,
            senderLabel: senderLabel,
            targetLanguage: chosenLang,
            audience: chosenAudience,
            userInstruction: note,
            glossaryEntries: glossary.entries
        )

        isGenerating = true
        generationTask = Task { @MainActor in
            defer { isGenerating = false }
            do {
                let res = try await store.client.aiDraftReply(
                    messageId: detail.summary.id,
                    instruction: prompt,
                    outputLanguage: chosenLang.aiLanguageCode
                )
                guard !Task.isCancelled else { return }
                var parsed = MessageRedactionAiEngine.parseSafeForwardResponse(
                    rawBody: res.body,
                    rawSubject: res.subject,
                    targetLanguage: chosenLang,
                    audience: chosenAudience,
                    fallbackSubject: redactedSubject,
                    sensitiveLiterals: literals,
                    glossaryAppliedCount: glossary.entries.count
                )
                draft = parsed

                if chosenLang == nativeLanguage {
                    parsed.backTranslationSubject = parsed.subject
                    parsed.backTranslationBody = parsed.body
                    draft = parsed
                } else {
                    isBackTranslating = true
                    defer { isBackTranslating = false }
                    if let back = try? await store.client.aiTranslateText(
                        subject: parsed.subject,
                        body: parsed.body,
                        targetLanguage: nativeLanguage.aiLanguageCode
                    ), !Task.isCancelled {
                        parsed.backTranslationSubject = back.translatedSubject
                        parsed.backTranslationBody = back.translatedBody
                        draft = parsed
                    }
                }
            } catch {
                guard !Task.isCancelled else { return }
                if isDemoActive {
                    draft = MessageRedactionAiEngine.demoSafeBilingualForward(
                        redactedSubject: redactedSubject,
                        redactedBody: redactedBody,
                        senderLabel: senderLabel,
                        targetLanguage: chosenLang,
                        nativeLanguage: nativeLanguage,
                        audience: chosenAudience,
                        userInstruction: note,
                        sensitiveLiterals: literals,
                        glossaryAppliedCount: glossary.entries.count
                    )
                } else {
                    errorMessage = error.localizedDescription
                }
            }
        }
    }

    private func scrubLeaksInDraft(_ leaks: [String]) {
        guard var current = draft else { return }
        let scrubbed = MessageRedactionAiEngine.autoScrubLeaks(
            subject: current.subject,
            body: current.body,
            leakedTokens: leaks
        )
        current.subject = scrubbed.subject
        current.body = scrubbed.body
        current.leakedTokens = scrubbed.remainingLeaks
        draft = current
        scrubNotice = s("redact_ai.forward.scrubbed_toast")
        store.showActionToast(s("redact_ai.forward.scrubbed_toast"))
    }

    private func copyMarkdown() {
        guard let activeDraft = draft else { return }
        let md = "# \(activeDraft.subject)\n\n\(activeDraft.body)\n\n_\(s("redact_ai.markdown.ai_note"))_"
        NSPasteboard.general.clearContents()
        NSPasteboard.general.setString(md, forType: .string)
        PlumeMotion.perform(PlumeMotion.snappy, reduceMotion: reduceMotion) { didCopyMarkdown = true }
        copyResetTask?.cancel()
        copyResetTask = Task { @MainActor in
            try? await Task.sleep(for: .seconds(1.6))
            guard !Task.isCancelled else { return }
            PlumeMotion.perform(PlumeMotion.hover, reduceMotion: reduceMotion) { didCopyMarkdown = false }
        }
    }

    private func openInCompose() {
        guard let activeDraft = draft else { return }
        store.prepareForward(detail: detail)
        store.composeState.subject = activeDraft.subject
        store.composeState.body = ComposeSignatureHelper.applyInitialSignature(
            body: activeDraft.body,
            signature: store.signatureForAccount(id: detail.summary.accountId)
        )
        store.composeState.suggestedTranslateLanguage = activeDraft.targetLanguage
        dismiss()
        onOpenCompose()
        store.showActionToast(s("redact_ai.forward.toast_ready"))
    }
}
