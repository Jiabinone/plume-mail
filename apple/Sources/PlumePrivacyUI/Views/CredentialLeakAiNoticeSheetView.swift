#if canImport(AppKit)
import AppKit
#endif
import PlumeAppCore
import PlumeClient
import PlumeModels
import PlumePrivacyKit
import SwiftUI

/// 760×580 Rotation Playbook & Cross-Language Zero-Secret Notice Studio.
struct CredentialLeakAiNoticeSheetView: View {
    @Bindable var store: AppStore
    let finding: CredentialLeakFinding
    let assessment: CredentialLeakAiFindingAssessment?
    let initialIsRotated: Bool
    let anchorMessageId: String?
    let onMarkRotated: () -> Void
    let onFeedback: (String, Bool) -> Void

    @Environment(\.dismiss) private var dismiss
    @Environment(\.openWindow) private var openWindow
    @Environment(\.openSettings) private var openSettings
    @Environment(\.plumePalette) private var palette
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    @State private var intent: CredentialLeakNoticeIntent
    @State private var tone: CredentialLeakNoticeTone = .urgentDirect
    @State private var targetLanguage: TranslationTargetLanguage
    @State private var recipientEmail: String
    @State private var customNote: String = ""
    @State private var draftSubject: String = ""
    @State private var draftBody: String = ""
    @State private var backTranslationText: String = ""
    @State private var showBackTranslation: Bool = true
    @State private var checkedSteps: Set<Int> = []
    @State private var isRotated: Bool
    @State private var isGenerating: Bool = false
    @State private var isTranslatingBack: Bool = false
    @State private var isDemoDraft: Bool = false
    @State private var errorMessage: String? = nil
    @State private var copiedDraft: Bool = false
    @State private var copyResetTask: Task<Void, Never>? = nil

    private var localeCode: String { store.effectiveLocaleCode }
    private var uiLanguage: TranslationTargetLanguage { TranslationTargetLanguage.from(code: localeCode) }
    private var isDemoActive: Bool {
        store.isDemoMode || store.launchDemoMode || CommandLine.arguments.contains("--demo")
    }
    private var isAiLive: Bool { store.settings.ai.enabled }

    private var resolvedAssessment: CredentialLeakAiFindingAssessment {
        if let assessment { return assessment }
        let report = CredentialLeakAiEngine.heuristicAuditReport(
            findings: [finding],
            targetLanguage: uiLanguage,
            localeCode: localeCode
        )
        return report.assessments.first ?? CredentialLeakAiFindingAssessment(
            fingerprint: finding.fingerprint,
            classification: .needsVerification,
            urgency: .urgent24h,
            confidence: 0.8,
            blastRadius: finding.providerLabel,
            rationale: "",
            rotationSteps: [],
            auditLogHint: ""
        )
    }

    private var echoCheck: CredentialLeakSecretEchoCheck {
        CredentialLeakAiEngine.verifyZeroSecretEcho(
            subject: draftSubject,
            body: draftBody,
            finding: finding
        )
    }

    private func l(_ key: String) -> String {
        CredentialLeakAiL10n.string(key, localeCode: localeCode)
    }

    private func lf(_ key: String, _ args: CVarArg...) -> String {
        CredentialLeakAiL10n.formatArgs(key, localeCode: localeCode, arguments: args)
    }

    init(
        store: AppStore,
        finding: CredentialLeakFinding,
        assessment: CredentialLeakAiFindingAssessment?,
        initialIsRotated: Bool,
        anchorMessageId: String?,
        onMarkRotated: @escaping () -> Void,
        onFeedback: @escaping (String, Bool) -> Void
    ) {
        self.store = store
        self.finding = finding
        self.assessment = assessment
        self.initialIsRotated = initialIsRotated
        self.anchorMessageId = anchorMessageId
        self.onMarkRotated = onMarkRotated
        self.onFeedback = onFeedback

        let initialIntent = CredentialLeakNoticeIntent.defaultIntent(for: finding)
        let initialLang = CredentialLeakAiEngine.detectTargetLanguage(
            for: finding,
            fallbackLocale: store.effectiveLocaleCode
        )
        let initialRecipient = CredentialLeakAiEngine.suggestedRecipientEmail(
            for: finding,
            intent: initialIntent
        )

        self._intent = State(initialValue: initialIntent)
        self._targetLanguage = State(initialValue: initialLang)
        self._recipientEmail = State(initialValue: initialRecipient)
        self._isRotated = State(initialValue: initialIsRotated)
    }

    var body: some View {
        VStack(spacing: 0) {
            headerBar
            hairlineDivider
            workspaceContent.frame(maxWidth: .infinity, maxHeight: .infinity)
            hairlineDivider
            footerBar
        }
        .frame(width: 760, height: 580)
        .background(palette.canvasDetail)
        .onExitCommand { dismiss() }
        .task(id: finding.fingerprint) {
            await generateNoticeDraft()
        }
        .onDisappear {
            copyResetTask?.cancel()
            copyResetTask = nil
        }
    }

    // MARK: - Header

    private var headerBar: some View {
        HStack(spacing: PlumeMetrics.space3) {
            ZStack {
                PlumeMetrics.roundedShape(PlumeMetrics.radiusSm + 1).fill(palette.accentAiSoft)
                PlumeMetrics.roundedShape(PlumeMetrics.radiusSm + 1)
                    .strokeBorder(palette.accentAi.opacity(palette.isDark ? 0.36 : 0.22), lineWidth: 1)
                Image(systemName: "key.radiowaves.forward.fill")
                    .font(.system(size: 14, weight: .semibold))
                    .foregroundStyle(palette.accentAi)
            }
            .frame(width: 32, height: 32)

            VStack(alignment: .leading, spacing: 2) {
                HStack(spacing: 6) {
                    Text(l("cred_ai.studio.title"))
                        .plumeFont(PlumeTypography.cardTitle)
                        .foregroundStyle(palette.inkPrimary)

                    if isAiLive {
                        badgePill(l("cred_ai.drawer.badge_live"), fg: palette.accentAi, bg: palette.accentAiSoft)
                    } else if isDemoActive || isDemoDraft {
                        badgePill(l("cred_ai.drawer.badge_demo"), fg: palette.accentPrimary, bg: palette.accentPrimarySoft)
                    } else {
                        badgePill(l("cred_ai.drawer.badge_ai_off"), fg: palette.inkSecondary, bg: palette.surfaceSubtle)
                    }
                }
                Text(lf("cred_ai.studio.subtitle", finding.providerLabel, finding.maskedPreview, String(finding.fingerprint.prefix(12))))
                    .font(.system(size: 11, weight: .medium, design: .monospaced))
                    .foregroundStyle(palette.inkSecondary)
                    .lineLimit(1)
            }

            Spacer(minLength: 8)

            Button { dismiss() } label: {
                Text(l("cred_ai.studio.close"))
                    .plumeFont(PlumeTypography.caption)
                    .fontWeight(.medium)
                    .foregroundStyle(palette.inkPrimary)
                    .padding(.horizontal, 12)
                    .padding(.vertical, 5)
                    .background(cardBox(radius: PlumeMetrics.radiusSm, fill: palette.surfaceCard))
            }
            .buttonStyle(PlumePressButtonStyle())
            .keyboardShortcut(.escape, modifiers: [])
        }
        .padding(.horizontal, PlumeMetrics.space4)
        .padding(.vertical, PlumeMetrics.space3)
    }

    // MARK: - Workspace

    private var workspaceContent: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 12) {
                rotationPlaybookSection
                noticeComposerSection
            }
            .padding(.horizontal, PlumeMetrics.space4)
            .padding(.vertical, 12)
        }
    }

    private var rotationPlaybookSection: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 8) {
                Text(l("cred_ai.studio.playbook_heading"))
                    .plumeFont(PlumeTypography.sectionHeader)
                    .foregroundStyle(palette.inkSecondary)
                badgePill(
                    resolvedAssessment.urgency.localizedTitle(localeCode: localeCode),
                    fg: resolvedAssessment.urgency == .immediateP0 ? palette.accentDanger : palette.accentWarning,
                    bg: resolvedAssessment.urgency == .immediateP0 ? palette.accentDangerSoft : palette.accentWarningSoft
                )
                Spacer()
                Button {
                    guard !isRotated else { return }
                    isRotated = true
                    onMarkRotated()
                } label: {
                    Label(
                        l(isRotated ? "cred_ai.studio.already_rotated" : "cred_ai.studio.mark_rotated"),
                        systemImage: isRotated ? "checkmark.seal.fill" : "checkmark.circle"
                    )
                }
                .buttonStyle(SettingsActionButtonStyle(variant: isRotated ? .secondary : .primary, compact: true))
                .disabled(isRotated)
            }

            Text(resolvedAssessment.blastRadius)
                .plumeFont(PlumeTypography.caption)
                .foregroundStyle(palette.inkPrimary)
                .fixedSize(horizontal: false, vertical: true)

            VStack(alignment: .leading, spacing: 5) {
                ForEach(Array(resolvedAssessment.rotationSteps.enumerated()), id: \.offset) { idx, step in
                    let done = checkedSteps.contains(idx)
                    Button {
                        PlumeMotion.perform(PlumeMotion.snappy, reduceMotion: reduceMotion) {
                            if done { checkedSteps.remove(idx) } else { checkedSteps.insert(idx) }
                        }
                    } label: {
                        HStack(alignment: .top, spacing: 7) {
                            Image(systemName: done ? "checkmark.square.fill" : "square")
                                .font(.system(size: 12.5, weight: .semibold))
                                .foregroundStyle(done ? palette.accentSuccess : palette.inkTertiary)
                            Text("\(idx + 1). \(step)")
                                .plumeFont(PlumeTypography.caption)
                                .foregroundStyle(done ? palette.inkTertiary : palette.inkPrimary)
                                .strikethrough(done)
                                .multilineTextAlignment(.leading)
                                .frame(maxWidth: .infinity, alignment: .leading)
                        }
                    }
                    .buttonStyle(.plain)
                }
            }

            if !resolvedAssessment.auditLogHint.isEmpty {
                HStack(spacing: 5) {
                    Image(systemName: "doc.text.magnifyingglass")
                        .font(.system(size: 10.5, weight: .semibold))
                        .foregroundStyle(palette.accentAi)
                    Text(lf("cred_ai.studio.audit_log_hint", resolvedAssessment.auditLogHint))
                        .plumeFont(PlumeTypography.timestamp)
                        .foregroundStyle(palette.inkSecondary)
                }
            }
        }
        .padding(11)
        .background(cardBox(radius: PlumeMetrics.radiusMd, fill: palette.surfaceCard))
    }

    private var noticeComposerSection: some View {
        VStack(alignment: .leading, spacing: 9) {
            HStack(spacing: 8) {
                Text(l("cred_ai.studio.notice_heading"))
                    .plumeFont(PlumeTypography.sectionHeader)
                    .foregroundStyle(palette.inkSecondary)
                Spacer()
                echoGuardPill
            }

            if !isAiLive && !isDemoActive {
                HStack(spacing: 8) {
                    Image(systemName: "info.circle.fill").font(.system(size: 11.5)).foregroundStyle(palette.accentAi)
                    Text(l("cred_ai.studio.ai_off_banner")).plumeFont(PlumeTypography.timestamp).foregroundStyle(palette.inkSecondary).lineLimit(1)
                    Spacer()
                    Button(l("cred_ai.drawer.open_settings")) {
                        store.selectedSettingsTab = .ai
                        dismiss()
                        openSettings()
                    }
                    .buttonStyle(SettingsActionButtonStyle(variant: .secondary, compact: true))
                }
                .padding(7)
                .background(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm).fill(palette.accentAiSoft.opacity(0.65)))
            } else if let errorMessage {
                HStack(spacing: 8) {
                    Image(systemName: "exclamationmark.triangle.fill").font(.system(size: 11.5)).foregroundStyle(palette.accentDanger)
                    Text(errorMessage).plumeFont(PlumeTypography.timestamp).foregroundStyle(palette.accentDanger).lineLimit(1)
                    Spacer()
                    Button(l("cred_ai.drawer.retry")) { Task { await generateNoticeDraft() } }
                        .buttonStyle(SettingsActionButtonStyle(variant: .secondary, compact: true))
                }
                .padding(7)
                .background(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm).fill(palette.accentDangerSoft))
            }

            // Intent pills
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 6) {
                    ForEach(CredentialLeakNoticeIntent.allCases) { item in
                        let selected = intent == item
                        Button {
                            PlumeMotion.perform(PlumeMotion.snappy, reduceMotion: reduceMotion) {
                                intent = item
                                recipientEmail = CredentialLeakAiEngine.suggestedRecipientEmail(for: finding, intent: item)
                            }
                            Task { await generateNoticeDraft() }
                        } label: {
                            HStack(spacing: 4) {
                                Image(systemName: item.systemImage).font(.system(size: 10, weight: .semibold))
                                Text(item.localizedTitle(localeCode: localeCode))
                                    .plumeFont(PlumeTypography.caption)
                                    .fontWeight(selected ? .semibold : .medium)
                            }
                            .foregroundStyle(selected ? palette.accentAi : palette.inkSecondary)
                            .padding(.horizontal, 8)
                            .padding(.vertical, 4)
                            .background(Capsule().fill(selected ? palette.accentAiSoft : palette.surfaceCard))
                            .overlay(Capsule().strokeBorder(selected ? palette.accentAi.opacity(0.36) : palette.borderSubtle, lineWidth: 1))
                        }
                        .buttonStyle(.plain)
                        .help(item.localizedSubtitle(localeCode: localeCode))
                    }
                }
            }

            // Tone + Language + Recipient + Generate
            HStack(spacing: 8) {
                Picker("", selection: $tone) {
                    ForEach(CredentialLeakNoticeTone.allCases) { t in
                        Text(t.localizedTitle(localeCode: localeCode)).tag(t)
                    }
                }
                .labelsHidden()
                .pickerStyle(.menu)
                .controlSize(.small)
                .onChange(of: tone) { _, _ in Task { await generateNoticeDraft() } }

                Picker("", selection: $targetLanguage) {
                    ForEach(TranslationTargetLanguage.allCases) { lang in
                        Text(lang.nativeName).tag(lang)
                    }
                }
                .labelsHidden()
                .pickerStyle(.menu)
                .controlSize(.small)
                .onChange(of: targetLanguage) { _, _ in Task { await generateNoticeDraft() } }

                TextField(l("cred_ai.studio.recipient_placeholder"), text: $recipientEmail)
                    .textFieldStyle(.plain)
                    .plumeFont(PlumeTypography.caption)
                    .foregroundStyle(palette.inkPrimary)
                    .padding(.horizontal, 8)
                    .padding(.vertical, 4.5)
                    .background(cardBox(radius: PlumeMetrics.radiusSm, fill: palette.surfaceCard))

                Button {
                    Task { await generateNoticeDraft() }
                } label: {
                    Label(
                        l(draftBody.isEmpty ? "cred_ai.studio.generate" : "cred_ai.studio.regenerate"),
                        systemImage: "sparkles"
                    )
                }
                .buttonStyle(SettingsActionButtonStyle(variant: .primary, compact: true))
                .disabled(isGenerating)
                .fixedSize(horizontal: true, vertical: false)
            }

            TextField(l("cred_ai.studio.note_placeholder"), text: $customNote)
                .textFieldStyle(.plain)
                .plumeFont(PlumeTypography.caption)
                .foregroundStyle(palette.inkPrimary)
                .padding(.horizontal, 8)
                .padding(.vertical, 4.5)
                .background(cardBox(radius: PlumeMetrics.radiusSm, fill: palette.surfaceCard))

            if isGenerating {
                HStack(spacing: 8) {
                    ProgressView().controlSize(.small)
                    Text(l("cred_ai.studio.generating"))
                        .plumeFont(PlumeTypography.caption)
                        .foregroundStyle(palette.inkSecondary)
                }
                .padding(.vertical, 20)
                .frame(maxWidth: .infinity)
            } else {
                HStack(alignment: .top, spacing: 10) {
                    VStack(alignment: .leading, spacing: 6) {
                        Text(l("cred_ai.studio.subject_label")).plumeFont(PlumeTypography.timestamp).foregroundStyle(palette.inkTertiary)
                        TextField("", text: $draftSubject)
                            .textFieldStyle(.plain)
                            .plumeFont(PlumeTypography.caption)
                            .fontWeight(.medium)
                            .foregroundStyle(palette.inkPrimary)
                            .padding(6.5)
                            .background(cardBox(radius: PlumeMetrics.radiusSm, fill: palette.surfaceCard))

                        Text(l("cred_ai.studio.body_label")).plumeFont(PlumeTypography.timestamp).foregroundStyle(palette.inkTertiary)
                        TextEditor(text: $draftBody)
                            .font(PlumeTypography.callout.font)
                            .foregroundStyle(palette.inkPrimary)
                            .scrollContentBackground(.hidden)
                            .padding(6)
                            .frame(minHeight: 140)
                            .background(cardBox(radius: PlumeMetrics.radiusSm, fill: palette.surfaceCard))
                    }
                    .frame(maxWidth: .infinity)

                    if showBackTranslation {
                        VStack(alignment: .leading, spacing: 6) {
                            HStack(spacing: 6) {
                                Text(lf("cred_ai.studio.back_translation_title", uiLanguage.nativeName))
                                    .plumeFont(PlumeTypography.timestamp)
                                    .foregroundStyle(palette.inkSecondary)
                                Spacer()
                                Button {
                                    Task { await verifyBackTranslation() }
                                } label: {
                                    Label(
                                        l(isTranslatingBack ? "cred_ai.studio.verifying" : "cred_ai.studio.verify_back_translation"),
                                        systemImage: "arrow.triangle.2.circlepath"
                                    )
                                }
                                .buttonStyle(SettingsActionButtonStyle(variant: .secondary, compact: true))
                                .disabled(isTranslatingBack || draftBody.isEmpty)
                            }

                            ScrollView {
                                Text(backTranslationText.isEmpty ? l("cred_ai.studio.back_translation_empty") : backTranslationText)
                                    .plumeFont(PlumeTypography.caption)
                                    .foregroundStyle(backTranslationText.isEmpty ? palette.inkTertiary : palette.inkPrimary)
                                    .textSelection(.enabled)
                                    .frame(maxWidth: .infinity, alignment: .leading)
                                    .padding(8)
                            }
                            .frame(minHeight: 184)
                            .background(cardBox(radius: PlumeMetrics.radiusSm, fill: palette.surfaceSubtle))
                        }
                        .frame(width: 260)
                    }
                }
            }
        }
    }

    @ViewBuilder
    private var echoGuardPill: some View {
        let check = echoCheck
        if check.isClean {
            HStack(spacing: 4) {
                Image(systemName: "checkmark.shield.fill").font(.system(size: 10, weight: .semibold))
                Text(l("cred_ai.studio.echo_clean")).lineLimit(1)
            }
            .font(.system(size: 10, weight: .semibold))
            .foregroundStyle(palette.accentSuccess)
            .padding(.horizontal, 8)
            .padding(.vertical, 3)
            .background(Capsule().fill(palette.accentSuccessSoft))
        } else {
            HStack(spacing: 6) {
                Image(systemName: "exclamationmark.shield.fill").font(.system(size: 10, weight: .semibold))
                Text(lf("cred_ai.studio.echo_flagged", Int64(check.flaggedSnippets.count))).lineLimit(1)
                Button(l("cred_ai.studio.scrub_tokens")) {
                    scrubDraftTokens()
                }
                .buttonStyle(.plain)
                .underline()
            }
            .font(.system(size: 10, weight: .semibold))
            .foregroundStyle(palette.accentDanger)
            .padding(.horizontal, 8)
            .padding(.vertical, 3)
            .background(Capsule().fill(palette.accentDangerSoft))
            .help(l("cred_ai.studio.echo_blocked_help"))
        }
    }

    // MARK: - Footer

    private var footerBar: some View {
        HStack(spacing: 8) {
            Image(systemName: "lock.shield.fill")
                .font(.system(size: 11.5, weight: .semibold))
                .foregroundStyle(palette.accentSuccess)
            Text(l("cred_ai.studio.footer_shield"))
                .plumeFont(PlumeTypography.timestamp)
                .foregroundStyle(palette.inkSecondary)
                .lineLimit(1)

            Spacer(minLength: 6)

            Button { copyPlaybookMarkdown() } label: {
                Label(l("cred_ai.studio.copy_playbook_md"), systemImage: "list.bullet.rectangle")
            }
            .buttonStyle(SettingsActionButtonStyle(variant: .secondary, compact: true))

            Button { copyNoticeDraft() } label: {
                Label(
                    l(copiedDraft ? "cred_ai.studio.copied_draft" : "cred_ai.studio.copy_draft"),
                    systemImage: copiedDraft ? "checkmark" : "doc.on.doc"
                )
            }
            .buttonStyle(SettingsActionButtonStyle(variant: .secondary, compact: true))
            .disabled(!echoCheck.isClean || draftBody.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)

            Button { openInCompose() } label: {
                Label(l("cred_ai.studio.open_compose"), systemImage: "square.and.pencil")
            }
            .buttonStyle(SettingsActionButtonStyle(variant: .primary, compact: true))
            .disabled(!echoCheck.isClean || draftBody.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
        }
        .padding(.horizontal, PlumeMetrics.space4)
        .padding(.vertical, 10)
        .background(palette.canvasList)
    }

    // MARK: - Actions

    private func generateNoticeDraft() async {
        guard !isGenerating else { return }
        isGenerating = true
        errorMessage = nil
        defer { isGenerating = false }

        TranslationGlossaryStore.shared.configureForDemoIfNeeded(isDemo: isDemoActive, localeCode: localeCode)
        let glossaryEntries = TranslationGlossaryStore.shared.enabledEntries

        if isAiLive {
            let prompt = CredentialLeakAiEngine.buildNoticePrompt(
                finding: finding,
                assessment: resolvedAssessment,
                intent: intent,
                tone: tone,
                targetLanguage: targetLanguage,
                recipientEmail: recipientEmail,
                customNote: customNote,
                glossaryEntries: glossaryEntries
            )
            do {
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
                        system: "Credential Leak Rotation Notice",
                        prompt: prompt,
                        scenario: "compose",
                        outputLanguage: targetLanguage.aiLanguageCode,
                        responseFormat: "json",
                        glossary: TranslationGlossaryStore.shared.rpcGlossaryParams
                    )
                    rawText = res.text
                }
                let parsed = CredentialLeakAiEngine.parseNoticeDraft(
                    rawText: rawText,
                    finding: finding,
                    intent: intent,
                    tone: tone,
                    targetLanguage: targetLanguage,
                    recipientEmail: recipientEmail,
                    localeCode: localeCode
                )
                draftSubject = parsed.subject
                draftBody = parsed.body
                if !parsed.recipientEmail.isEmpty { recipientEmail = parsed.recipientEmail }
                isDemoDraft = false
                await verifyBackTranslation()
                return
            } catch {
                if !isDemoActive { errorMessage = error.localizedDescription }
            }
        }

        let fallback = CredentialLeakAiEngine.demoNoticeDraft(
            finding: finding,
            assessment: resolvedAssessment,
            intent: intent,
            tone: tone,
            targetLanguage: targetLanguage,
            recipientEmail: recipientEmail,
            uiLocaleCode: localeCode,
            isDemo: isDemoActive
        )
        draftSubject = fallback.subject
        draftBody = fallback.body
        backTranslationText = fallback.backTranslation
        isDemoDraft = fallback.isDemoFallback
    }

    private func verifyBackTranslation() async {
        let subj = draftSubject.trimmingCharacters(in: .whitespacesAndNewlines)
        let body = draftBody.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !body.isEmpty else { return }

        if targetLanguage == uiLanguage {
            backTranslationText = "\(subj)\n\n\(body)"
            return
        }

        if isAiLive {
            isTranslatingBack = true
            defer { isTranslatingBack = false }
            do {
                let res = try await store.client.aiTranslateText(
                    subject: subj,
                    body: body,
                    targetLanguage: uiLanguage.aiLanguageCode
                )
                backTranslationText = "\(res.translatedSubject)\n\n\(res.translatedBody)"
                return
            } catch {
                if !isDemoActive {
                    errorMessage = error.localizedDescription
                    return
                }
            }
        }

        let demo = CredentialLeakAiEngine.demoNoticeDraft(
            finding: finding,
            assessment: resolvedAssessment,
            intent: intent,
            tone: tone,
            targetLanguage: targetLanguage,
            recipientEmail: recipientEmail,
            uiLocaleCode: localeCode,
            isDemo: isDemoActive
        )
        backTranslationText = demo.backTranslation
    }

    private func scrubDraftTokens() {
        draftSubject = CredentialLeakAiEngine.scrubEchoedTokens(in: draftSubject)
        draftBody = CredentialLeakAiEngine.scrubEchoedTokens(in: draftBody)
        onFeedback(l("cred_ai.feedback.scrubbed_tokens"), false)
    }

    private func copyPlaybookMarkdown() {
        let md = CredentialLeakAiEngine.exportPlaybookMarkdown(
            finding: finding,
            assessment: resolvedAssessment,
            localeCode: localeCode
        )
        #if canImport(AppKit)
        NSPasteboard.general.clearContents()
        NSPasteboard.general.setString(md, forType: .string)
        #endif
        onFeedback(lf("cred_ai.feedback.playbook_copied", finding.providerLabel), false)
    }

    private func copyNoticeDraft() {
        guard echoCheck.isClean else {
            onFeedback(l("cred_ai.feedback.echo_blocked"), true)
            return
        }
        let combined = "To: \(recipientEmail)\nSubject: \(draftSubject)\n\n\(draftBody)"
        #if canImport(AppKit)
        NSPasteboard.general.clearContents()
        NSPasteboard.general.setString(combined, forType: .string)
        #endif
        copiedDraft = true
        onFeedback(l("cred_ai.feedback.draft_copied"), false)
        copyResetTask?.cancel()
        copyResetTask = Task { @MainActor in
            try? await Task.sleep(for: .seconds(2.2))
            guard !Task.isCancelled else { return }
            copiedDraft = false
        }
    }

    private func openInCompose() {
        guard echoCheck.isClean else {
            onFeedback(l("cred_ai.feedback.echo_blocked"), true)
            return
        }
        store.prepareNewCompose()
        if !finding.accountId.isEmpty && store.accounts.contains(where: { $0.id == finding.accountId }) {
            store.composeState.accountId = finding.accountId
        }
        store.composeState.to = recipientEmail.trimmingCharacters(in: .whitespacesAndNewlines)
        store.composeState.subject = draftSubject
        store.composeState.body = draftBody + (store.composeState.body.isEmpty ? "" : "\n\n" + store.composeState.body)
        store.composeState.suggestedTranslateLanguage = targetLanguage
        dismiss()
        openWindow(id: "compose")
    }

    private func resolveAnchorMessageId() -> String? {
        if let anchorMessageId, store.messages.contains(where: { $0.id == anchorMessageId }) {
            return anchorMessageId
        }
        if !finding.messageId.isEmpty, store.messages.contains(where: { $0.id == finding.messageId }) {
            return finding.messageId
        }
        return store.messages.first?.id
    }

    private var hairlineDivider: some View { Rectangle().fill(palette.borderSubtle).frame(height: 1) }

    private func cardBox(radius: CGFloat, fill: Color) -> some View {
        PlumeMetrics.roundedShape(radius).fill(fill)
            .overlay(PlumeMetrics.roundedShape(radius).strokeBorder(palette.borderSubtle, lineWidth: 1))
    }

    private func badgePill(_ text: String, fg: Color, bg: Color) -> some View {
        Text(text)
            .font(.system(size: 10, weight: .semibold))
            .lineLimit(1)
            .foregroundStyle(fg)
            .padding(.horizontal, 6.5)
            .padding(.vertical, 2)
            .background(Capsule().fill(bg))
            .fixedSize(horizontal: true, vertical: false)
    }
}
