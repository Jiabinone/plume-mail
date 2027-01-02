import AppKit
import PlumeAppCore
import PlumeClient
import PlumeModels
import PlumeReaderKit
import SwiftUI

/// Dedicated 640×480 Atelier sheet for turning AI semantic redlines into an editable
/// cross-language counter-proposal reply with mother-tongue back-translation and factual checks.
struct EmailRevisionAiCounterDraftSheetView: View {
    @Bindable var store: AppStore
    let report: EmailRevisionAiReport
    let baseInput: EmailDiffInput
    let targetInput: EmailDiffInput
    let targetDetail: MessageDetail?
    let isViewingDemoPair: Bool

    @Environment(\.dismiss) private var dismiss
    @Environment(\.openWindow) private var openWindow
    @Environment(\.openSettings) private var openSettings
    @Environment(\.plumePalette) private var palette
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    @State private var selectedChangeIds: Set<String> = []
    @State private var stance: EmailRevisionNegotiationStance = .balanced
    @State private var replyLanguageOverride: TranslationTargetLanguage? = nil
    @State private var userNote: String = ""
    @State private var draft: EmailRevisionCounterDraft? = nil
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
    private var canGenerate: Bool { isAiLive || isDemoActive || isViewingDemoPair }
    private var autoDetectedLanguage: TranslationTargetLanguage {
        TranslationTargetLanguage.from(code: report.detectedLanguage)
    }
    private var effectiveReplyLanguage: TranslationTargetLanguage {
        replyLanguageOverride ?? autoDetectedLanguage
    }
    private var nativeLanguage: TranslationTargetLanguage {
        TranslationTargetLanguage.from(code: localeCode)
    }
    private var selectedChanges: [EmailRevisionSemanticChange] {
        report.changes.filter { selectedChangeIds.contains($0.id) }
    }

    private func s(_ key: String) -> String { EmailRevisionAiL10n.string(key, localeCode: localeCode) }
    private func sf(_ key: String, _ args: CVarArg...) -> String {
        String(format: EmailRevisionAiL10n.string(key, localeCode: localeCode), locale: Locale(identifier: localeCode), arguments: args)
    }

    var body: some View {
        VStack(spacing: 0) {
            headerBar
            Rectangle().fill(palette.borderSubtle).frame(height: 1)
            HStack(spacing: 0) {
                leftControlsColumn
                    .frame(width: 244)
                Rectangle().fill(palette.borderSubtle).frame(width: 1)
                rightDraftColumn
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
            }
            Rectangle().fill(palette.borderSubtle).frame(height: 1)
            footerBar
        }
        .frame(width: 640, height: 480)
        .background(palette.canvasDetail)
        .onAppear { initializeSelectionAndAutoDemo() }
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
                Image(systemName: "text.bubble.fill")
                    .font(.system(size: 13, weight: .semibold))
                    .foregroundStyle(palette.accentAi)
            }
            .frame(width: 30, height: 30)

            VStack(alignment: .leading, spacing: 1.5) {
                Text(s("rev_ai.counter.title"))
                    .plumeFont(PlumeTypography.cardTitle)
                    .foregroundStyle(palette.inkPrimary)
                    .lineLimit(1)
                Text(s("rev_ai.counter.subtitle"))
                    .plumeFont(PlumeTypography.caption)
                    .foregroundStyle(palette.inkSecondary)
                    .lineLimit(1)
            }

            Spacer(minLength: PlumeMetrics.space2)

            Button { dismiss() } label: {
                Text(s("rev_ai.counter.close"))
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
                    Text(s("rev_ai.counter.ai_disabled_banner"))
                        .font(.system(size: 10.5))
                        .foregroundStyle(palette.inkSecondary)
                        .lineLimit(1)
                    Button(s("rev_ai.drawer.open_ai_settings")) {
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
                    s(didCopyDraft ? "rev_ai.counter.copied_draft" : "rev_ai.counter.copy_draft"),
                    systemImage: didCopyDraft ? "checkmark" : "doc.on.doc"
                )
                .plumeFont(PlumeTypography.caption).fontWeight(.medium)
            }
            .buttonStyle(SettingsActionButtonStyle(variant: .secondary, compact: true))
            .disabled(draft == nil)

            Button { openInCompose() } label: {
                Label(s("rev_ai.counter.open_compose"), systemImage: "paperplane.fill")
                    .plumeFont(PlumeTypography.caption).fontWeight(.semibold)
            }
            .buttonStyle(SettingsActionButtonStyle(variant: .primary, compact: true))
            .disabled(draft == nil)
        }
        .padding(.horizontal, PlumeMetrics.space4)
        .padding(.vertical, PlumeMetrics.space2 + 1)
        .background(palette.surfaceCard)
    }

    // MARK: - Left Controls Column

    private var leftControlsColumn: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: PlumeMetrics.space3) {
                VStack(alignment: .leading, spacing: 6) {
                    HStack {
                        Text(sf("rev_ai.counter.clauses_section", Int64(selectedChangeIds.count), Int64(report.changes.count)))
                            .font(.system(size: 10.5, weight: .semibold))
                            .foregroundStyle(palette.inkTertiary)
                        Spacer()
                    }
                    HStack(spacing: 6) {
                        Button(s("rev_ai.counter.select_critical_watch")) { selectCriticalAndWatch() }
                            .buttonStyle(.plain)
                            .font(.system(size: 10, weight: .medium))
                            .foregroundStyle(palette.accentPrimary)
                        Text("·").foregroundStyle(palette.inkTertiary)
                        Button(s("rev_ai.counter.select_all")) {
                            selectedChangeIds = Set(report.changes.map(\.id))
                        }
                        .buttonStyle(.plain)
                        .font(.system(size: 10, weight: .medium))
                        .foregroundStyle(palette.accentPrimary)
                    }

                    VStack(alignment: .leading, spacing: 4) {
                        ForEach(report.changes) { ch in
                            clauseToggleRow(ch)
                        }
                    }
                }

                VStack(alignment: .leading, spacing: 5) {
                    Text(s("rev_ai.counter.stance_section"))
                        .font(.system(size: 10.5, weight: .semibold))
                        .foregroundStyle(palette.inkTertiary)
                    ForEach(EmailRevisionNegotiationStance.allCases) { option in
                        stanceOptionRow(option)
                    }
                }

                VStack(alignment: .leading, spacing: 4) {
                    Text(s("rev_ai.counter.reply_lang"))
                        .font(.system(size: 10.5, weight: .semibold))
                        .foregroundStyle(palette.inkTertiary)
                    Picker("", selection: $replyLanguageOverride) {
                        Text(sf("rev_ai.counter.auto_lang", autoDetectedLanguage.nativeName))
                            .tag(Optional<TranslationTargetLanguage>.none)
                        ForEach(TranslationTargetLanguage.allCases) { lang in
                            Text(lang.nativeName).tag(Optional(lang))
                        }
                    }
                    .labelsHidden()
                    .controlSize(.small)
                }

                VStack(alignment: .leading, spacing: 4) {
                    Text(s("rev_ai.counter.note_label"))
                        .font(.system(size: 10.5, weight: .semibold))
                        .foregroundStyle(palette.inkTertiary)
                    TextField(s("rev_ai.counter.note_placeholder"), text: $userNote, axis: .vertical)
                        .textFieldStyle(.plain)
                        .font(.system(size: 11))
                        .lineLimit(2...4)
                        .padding(6)
                        .background(PlumeMetrics.roundedShape(PlumeMetrics.radiusXs).fill(palette.surfaceSubtle))
                        .overlay(PlumeMetrics.roundedShape(PlumeMetrics.radiusXs).strokeBorder(palette.borderSubtle, lineWidth: 0.75))
                }

                Button {
                    triggerGenerate()
                } label: {
                    HStack(spacing: 5) {
                        Image(systemName: "sparkles").font(.system(size: 11, weight: .semibold))
                        Text(s(draft == nil ? "rev_ai.counter.generate" : "rev_ai.counter.regenerate"))
                            .plumeFont(PlumeTypography.caption).fontWeight(.semibold)
                    }
                    .frame(maxWidth: .infinity)
                }
                .buttonStyle(SettingsActionButtonStyle(variant: .primary, compact: true))
                .disabled(selectedChangeIds.isEmpty || isGenerating || !canGenerate)
            }
            .padding(PlumeMetrics.space3)
        }
        .background(palette.surfaceCard.opacity(0.65))
    }

    private func clauseToggleRow(_ change: EmailRevisionSemanticChange) -> some View {
        let isSelected = selectedChangeIds.contains(change.id)
        let dotColor: Color = switch change.severity {
        case .critical: palette.accentDanger
        case .watch: palette.accentWarning
        case .favorable: palette.accentSuccess
        case .neutral: palette.inkTertiary
        }

        return Button {
            if isSelected { selectedChangeIds.remove(change.id) }
            else { selectedChangeIds.insert(change.id) }
        } label: {
            HStack(alignment: .top, spacing: 6) {
                Image(systemName: isSelected ? "checkmark.square.fill" : "square")
                    .font(.system(size: 12))
                    .foregroundStyle(isSelected ? palette.accentPrimary : palette.inkTertiary)
                    .padding(.top, 1)
                Circle().fill(dotColor).frame(width: 6, height: 6).padding(.top, 4)
                Text(change.title)
                    .font(.system(size: 11, weight: isSelected ? .medium : .regular))
                    .foregroundStyle(palette.inkPrimary)
                    .multilineTextAlignment(.leading)
                    .lineLimit(2)
                    .frame(maxWidth: .infinity, alignment: .leading)
            }
            .padding(.horizontal, 6)
            .padding(.vertical, 4)
            .background(
                PlumeMetrics.roundedShape(PlumeMetrics.radiusXs)
                    .fill(isSelected ? palette.accentPrimarySoft.opacity(0.45) : palette.surfaceSubtle.opacity(0.6))
            )
        }
        .buttonStyle(.plain)
        .focusEffectDisabled()
    }

    private func stanceOptionRow(_ option: EmailRevisionNegotiationStance) -> some View {
        let isActive = stance == option
        return Button {
            PlumeMotion.perform(PlumeMotion.snappy, reduceMotion: reduceMotion) { stance = option }
        } label: {
            HStack(spacing: 6) {
                Image(systemName: option.systemImage)
                    .font(.system(size: 10.5, weight: .semibold))
                    .foregroundStyle(isActive ? palette.accentPrimary : palette.inkSecondary)
                VStack(alignment: .leading, spacing: 1) {
                    Text(option.localizedTitle(localeCode: localeCode))
                        .font(.system(size: 11, weight: isActive ? .semibold : .medium))
                        .foregroundStyle(palette.inkPrimary)
                    Text(option.localizedSubtitle(localeCode: localeCode))
                        .font(.system(size: 9.5))
                        .foregroundStyle(palette.inkTertiary)
                        .lineLimit(1)
                }
                Spacer(minLength: 0)
            }
            .padding(.horizontal, 7)
            .padding(.vertical, 5)
            .background(
                PlumeMetrics.roundedShape(PlumeMetrics.radiusXs)
                    .fill(isActive ? palette.accentPrimarySoft : palette.surfaceSubtle.opacity(0.6))
            )
            .overlay(
                PlumeMetrics.roundedShape(PlumeMetrics.radiusXs)
                    .strokeBorder(isActive ? palette.accentPrimary.opacity(0.45) : palette.borderSubtle, lineWidth: 0.75)
            )
        }
        .buttonStyle(.plain)
        .focusEffectDisabled()
    }

    // MARK: - Right Draft Column

    @ViewBuilder
    private var rightDraftColumn: some View {
        if isGenerating {
            VStack(spacing: PlumeMetrics.space2) {
                ProgressView().controlSize(.regular)
                Text(s("rev_ai.counter.generating"))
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
                Button(s("rev_ai.drawer.error_retry")) { triggerGenerate() }
                    .buttonStyle(SettingsActionButtonStyle(variant: .secondary, compact: true))
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        } else if let activeDraft = draft {
            draftEditorView(activeDraft)
        } else {
            VStack(spacing: PlumeMetrics.space2) {
                Image(systemName: "text.badge.checkmark")
                    .font(.system(size: 22, weight: .medium))
                    .foregroundStyle(palette.accentAi)
                Text(s("rev_ai.counter.need_clause_hint"))
                    .plumeFont(PlumeTypography.caption)
                    .foregroundStyle(palette.inkSecondary)
                    .multilineTextAlignment(.center)
                    .frame(maxWidth: 270)
                Button(s("rev_ai.counter.generate")) { triggerGenerate() }
                    .buttonStyle(SettingsActionButtonStyle(variant: .primary, compact: true))
                    .disabled(selectedChangeIds.isEmpty || !canGenerate)
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
    }

    private func draftEditorView(_ activeDraft: EmailRevisionCounterDraft) -> some View {
        let factualTokens = EmailRevisionAiEngine.verifyFactualPreservation(changes: selectedChanges, draft: activeDraft)
        let missingCount = factualTokens.filter { !$0.preserved }.count

        return ScrollView {
            VStack(alignment: .leading, spacing: PlumeMetrics.space2 + 2) {
                VStack(alignment: .leading, spacing: 3) {
                    Text(s("rev_ai.counter.subject_label"))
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
                    Text(sf("rev_ai.counter.body_label", activeDraft.targetLanguage.nativeName))
                        .font(.system(size: 10, weight: .semibold))
                        .foregroundStyle(palette.inkTertiary)
                    TextEditor(text: Binding(
                        get: { draft?.body ?? "" },
                        set: { draft?.body = $0 }
                    ))
                    .font(.system(size: 11.5))
                    .scrollContentBackground(.hidden)
                    .padding(6)
                    .frame(minHeight: 148, maxHeight: 190)
                    .background(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm).fill(palette.surfaceCard))
                    .overlay(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm).strokeBorder(palette.borderSubtle, lineWidth: 1))
                }

                if !activeDraft.backTranslation.isEmpty {
                    VStack(alignment: .leading, spacing: 4) {
                        HStack(spacing: 4) {
                            Image(systemName: "character.bubble")
                                .font(.system(size: 10, weight: .semibold))
                                .foregroundStyle(palette.accentAi)
                            Text(sf("rev_ai.counter.back_translation_title", nativeLanguage.nativeName))
                                .font(.system(size: 10.5, weight: .semibold))
                                .foregroundStyle(palette.inkPrimary)
                        }
                        Text(activeDraft.backTranslation)
                            .font(.system(size: 11))
                            .foregroundStyle(palette.inkSecondary)
                            .fixedSize(horizontal: false, vertical: true)
                            .textSelection(.enabled)
                        if !activeDraft.negotiationNote.isEmpty {
                            Text("\(s("rev_ai.counter.strategy_note")): \(activeDraft.negotiationNote)")
                                .font(.system(size: 10))
                                .foregroundStyle(palette.inkTertiary)
                                .fixedSize(horizontal: false, vertical: true)
                        }
                    }
                    .padding(PlumeMetrics.space2)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .background(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm).fill(palette.accentAiSoft.opacity(0.45)))
                    .overlay(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm).strokeBorder(palette.accentAi.opacity(0.22), lineWidth: 0.75))
                }

                factualPreservationCard(tokens: factualTokens, missingCount: missingCount)
            }
            .padding(PlumeMetrics.space3)
        }
    }

    private func factualPreservationCard(tokens: [EmailRevisionFactualToken], missingCount: Int) -> some View {
        let summaryText: String = {
            if tokens.isEmpty { return s("rev_ai.counter.factual_none") }
            if missingCount == 0 { return sf("rev_ai.counter.factual_all_ok", Int64(tokens.count)) }
            return sf("rev_ai.counter.factual_missing", Int64(missingCount), Int64(tokens.count))
        }()
        let statusColor: Color = tokens.isEmpty ? palette.inkTertiary : (missingCount == 0 ? palette.accentSuccess : palette.accentWarning)

        return VStack(alignment: .leading, spacing: 5) {
            HStack(spacing: 5) {
                Image(systemName: missingCount == 0 ? "checkmark.shield.fill" : "exclamationmark.triangle.fill")
                    .font(.system(size: 10.5, weight: .semibold))
                    .foregroundStyle(statusColor)
                Text(s("rev_ai.counter.factual_title"))
                    .font(.system(size: 10.5, weight: .semibold))
                    .foregroundStyle(palette.inkPrimary)
                Spacer()
                Text(summaryText)
                    .font(.system(size: 10, weight: .medium))
                    .foregroundStyle(statusColor)
            }

            if !tokens.isEmpty {
                PlumeFlowLayout(horizontalSpacing: 5, verticalSpacing: 4) {
                    ForEach(tokens) { item in
                        HStack(spacing: 3) {
                            Image(systemName: item.preserved ? "checkmark" : "exclamationmark")
                                .font(.system(size: 8.5, weight: .bold))
                            Text(item.token)
                                .font(.system(size: 10, design: .monospaced))
                        }
                        .foregroundStyle(item.preserved ? palette.accentSuccess : palette.accentWarning)
                        .padding(.horizontal, 6)
                        .padding(.vertical, 2)
                        .background(Capsule().fill(item.preserved ? palette.accentSuccessSoft : palette.accentWarningSoft))
                    }
                }
            }
        }
        .padding(PlumeMetrics.space2)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm).fill(palette.surfaceSubtle.opacity(0.75)))
        .overlay(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm).strokeBorder(palette.borderSubtle, lineWidth: 0.75))
    }

    // MARK: - Actions

    private func initializeSelectionAndAutoDemo() {
        if selectedChangeIds.isEmpty { selectCriticalAndWatch() }
        if (isViewingDemoPair || isDemoActive) && draft == nil && !selectedChangeIds.isEmpty {
            triggerGenerate()
        }
    }

    private func selectCriticalAndWatch() {
        let high = Set(report.changes.filter { $0.severity == .critical || $0.severity == .watch }.map(\.id))
        selectedChangeIds = high.isEmpty ? Set(report.changes.map(\.id)) : high
    }

    private func triggerGenerate() {
        let chosen = selectedChanges
        guard !chosen.isEmpty else { return }
        generationTask?.cancel()
        errorMessage = nil

        let replyLang = effectiveReplyLanguage
        let nativeLang = nativeLanguage

        if isViewingDemoPair || (!isAiLive && isDemoActive) {
            draft = EmailRevisionAiEngine.demoCounterProposal(
                selectedChanges: chosen,
                stance: stance,
                targetLanguage: replyLang,
                nativeLanguage: nativeLang,
                userNote: userNote,
                base: baseInput,
                target: targetInput
            )
            return
        }

        guard isAiLive else { return }
        let glossary = EmailRevisionAiEngine.activeGlossaryEntries(
            matching: baseInput, target: targetInput, isDemo: isDemoActive, localeCode: localeCode
        )
        let prompt = EmailRevisionAiEngine.buildCounterProposalPrompt(
            report: report,
            selectedChanges: chosen,
            stance: stance,
            targetLanguage: replyLang,
            nativeLanguage: nativeLang,
            userNote: userNote,
            glossaryEntries: glossary.entries
        )
        let anchorId = targetDetail?.id ?? targetInput.id

        isGenerating = true
        generationTask = Task { @MainActor in
            defer { isGenerating = false }
            do {
                let res = try await store.client.aiDraftReply(
                    messageId: anchorId,
                    instruction: prompt,
                    outputLanguage: replyLang.aiLanguageCode
                )
                guard !Task.isCancelled else { return }
                draft = EmailRevisionAiEngine.parseCounterProposalResponse(
                    rawBody: res.body,
                    rawSubject: res.subject,
                    targetLanguage: replyLang,
                    fallbackSubject: targetInput.subject,
                    localeCode: localeCode
                )
            } catch {
                guard !Task.isCancelled else { return }
                errorMessage = error.localizedDescription
            }
        }
    }

    private func copyDraft() {
        guard let activeDraft = draft else { return }
        let text = "\(activeDraft.subject)\n\n\(activeDraft.body)"
        NSPasteboard.general.clearContents()
        NSPasteboard.general.setString(text, forType: .string)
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
        if let detail = targetDetail {
            store.prepareReply(detail: detail, replyAll: false)
            let existing = store.composeState.body
            store.composeState.subject = activeDraft.subject
            store.composeState.body = existing.hasPrefix("\n\n") ? activeDraft.body + existing : activeDraft.body + "\n\n" + existing
            store.composeState.suggestedTranslateLanguage = activeDraft.targetLanguage
        } else {
            store.prepareNewCompose()
            let acctId = store.composeState.accountId.isEmpty ? (store.accounts.first?.id ?? "") : store.composeState.accountId
            store.composeState.to = targetInput.senderAddress
            store.composeState.subject = activeDraft.subject
            store.composeState.body = ComposeSignatureHelper.applyInitialSignature(
                body: activeDraft.body,
                signature: store.signatureForAccount(id: acctId, context: .reply)
            )
            store.composeState.suggestedTranslateLanguage = activeDraft.targetLanguage
        }
        openWindow(id: "compose")
        dismiss()
    }
}
