import AppKit
import PlumeAppCore
import PlumeClient
import PlumeModels
import PlumeReaderKit
import SwiftUI

/// Dedicated 820×580 Atelier studio sheet for drafting bilingual reimbursement cover emails
/// and finance/tax memos with native back-translation verification, multi-currency numeric guard,
/// and direct Compose handoff.
struct ReceiptLedgerAiReimbursementSheetView: View {
    @Bindable var store: AppStore
    let entries: [ReceiptLedgerEntry]
    let summary: ReceiptLedgerSummary
    let auditReport: ReceiptLedgerAiAuditReport?

    @Environment(\.dismiss) private var dismiss
    @Environment(\.openWindow) private var openWindow
    @Environment(\.openSettings) private var openSettings
    @Environment(\.plumePalette) private var palette
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    @State private var purpose: ReceiptReimbursementPurpose = .financeReimbursement
    @State private var tone: ReceiptReimbursementTone = .formal
    @State private var targetLanguage: TranslationTargetLanguage
    @State private var recipientEmail: String = ""
    @State private var recipientName: String = ""
    @State private var projectCode: String = ""

    @State private var draft: ReceiptReimbursementDraft? = nil
    @State private var isGenerating: Bool = false
    @State private var isBackTranslating: Bool = false
    @State private var errorMessage: String? = nil
    @State private var didCopyEmail: Bool = false
    @State private var didCopyMemo: Bool = false

    @State private var generationTask: Task<Void, Never>? = nil
    @State private var backTranslateTask: Task<Void, Never>? = nil
    @State private var copyResetTask: Task<Void, Never>? = nil

    init(
        store: AppStore,
        entries: [ReceiptLedgerEntry],
        summary: ReceiptLedgerSummary,
        auditReport: ReceiptLedgerAiAuditReport?
    ) {
        self.store = store
        self.entries = entries
        self.summary = summary
        self.auditReport = auditReport
        let initialLang = auditReport?.targetLanguage ?? TranslationTargetLanguage.from(code: store.effectiveLocaleCode)
        _targetLanguage = State(initialValue: initialLang)
    }

    private var localeCode: String { store.effectiveLocaleCode }
    private var isAiLive: Bool { store.settings.ai.enabled }
    private var isDemoActive: Bool {
        store.isDemoMode || store.launchDemoMode || CommandLine.arguments.contains("--demo")
    }
    private var nativeLanguage: TranslationTargetLanguage {
        TranslationTargetLanguage.from(code: localeCode)
    }

    private func s(_ key: String) -> String {
        ReceiptLedgerAiL10n.string(key, localeCode: localeCode)
    }

    private func sf(_ key: String, _ args: CVarArg...) -> String {
        String(format: ReceiptLedgerAiL10n.string(key, localeCode: localeCode), locale: Locale(identifier: localeCode), arguments: args)
    }

    var body: some View {
        VStack(spacing: 0) {
            headerBar
            Divider().overlay(palette.borderSubtle)
            contextStrip
            Divider().overlay(palette.borderSubtle)
            HStack(spacing: 0) {
                leftControlsColumn
                    .frame(width: 265)
                Divider().overlay(palette.borderSubtle)
                rightDraftColumn
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
            }
            Divider().overlay(palette.borderSubtle)
            footerBar
        }
        .frame(width: 820, height: 580)
        .background(palette.canvasDetail)
        .onAppear {
            if draft == nil {
                triggerGenerate()
            }
        }
        .onDisappear {
            generationTask?.cancel(); generationTask = nil
            backTranslateTask?.cancel(); backTranslateTask = nil
            copyResetTask?.cancel(); copyResetTask = nil
        }
    }

    // MARK: - Header & Context Strip

    private var headerBar: some View {
        HStack(spacing: PlumeMetrics.space3) {
            ZStack {
                PlumeMetrics.roundedShape(PlumeMetrics.radiusSm + 1).fill(palette.accentAiSoft)
                PlumeMetrics.roundedShape(PlumeMetrics.radiusSm + 1)
                    .strokeBorder(palette.accentAi.opacity(palette.isDark ? 0.36 : 0.22), lineWidth: 1)
                Image(systemName: "doc.text.fill.viewfinder")
                    .font(.system(size: 13, weight: .semibold))
                    .foregroundStyle(palette.accentAi)
            }
            .frame(width: 30, height: 30)

            VStack(alignment: .leading, spacing: 1.5) {
                Text(s("receipt_ai.studio.title"))
                    .plumeFont(PlumeTypography.cardTitle)
                    .foregroundStyle(palette.inkPrimary)
                    .lineLimit(1)
                Text(s("receipt_ai.studio.subtitle"))
                    .plumeFont(PlumeTypography.caption)
                    .foregroundStyle(palette.inkSecondary)
                    .lineLimit(1)
            }

            Spacer(minLength: PlumeMetrics.space2)

            Button { dismiss() } label: {
                Text(s("receipt_ai.studio.close"))
                    .plumeFont(PlumeTypography.caption).fontWeight(.medium)
            }
            .buttonStyle(SettingsActionButtonStyle(variant: .secondary, compact: true))
            .keyboardShortcut(.escape, modifiers: [])
        }
        .padding(.horizontal, PlumeMetrics.space4)
        .padding(.vertical, PlumeMetrics.space2 + 2)
        .background(palette.canvasDetail)
    }

    private var contextStrip: some View {
        HStack(spacing: 8) {
            Text(sf("receipt_ai.studio.context_count", Int64(summary.includedCount)))
                .plumeFont(PlumeTypography.caption)
                .fontWeight(.semibold)
                .monospacedDigit()
                .foregroundStyle(palette.inkPrimary)

            if let report = auditReport {
                pill(
                    sf("receipt_ai.drawer.readiness_label", Int64(report.readinessScore)),
                    fg: report.readinessScore >= 85 ? palette.accentSuccess : palette.accentWarning,
                    bg: report.readinessScore >= 85 ? palette.accentSuccessSoft : palette.accentWarningSoft
                )
            }

            Spacer(minLength: 8)

            if summary.currencyTotals.isEmpty {
                Text(ReceiptExpenseLedgerL10n.string("ledger.summary.no_amounts", localeCode: localeCode))
                    .plumeFont(PlumeTypography.caption)
                    .foregroundStyle(palette.inkTertiary)
            } else {
                ForEach(summary.currencyTotals) { total in
                    Text(total.formatted)
                        .font(.system(size: 11, weight: .semibold))
                        .monospacedDigit()
                        .foregroundStyle(palette.accentPrimary)
                        .padding(.horizontal, 7)
                        .padding(.vertical, 2.5)
                        .background(Capsule().fill(palette.accentPrimarySoft))
                }
            }
        }
        .padding(.horizontal, PlumeMetrics.space4)
        .padding(.vertical, 8)
        .background(palette.canvasList.opacity(0.65))
    }

    // MARK: - Left Controls Column

    private var leftControlsColumn: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: PlumeMetrics.space3) {
                VStack(alignment: .leading, spacing: 5) {
                    Text(s("receipt_ai.studio.purpose_section"))
                        .font(.system(size: 10.5, weight: .semibold))
                        .foregroundStyle(palette.inkTertiary)
                    ForEach(ReceiptReimbursementPurpose.allCases) { option in
                        purposeRow(option)
                    }
                }

                VStack(alignment: .leading, spacing: 4) {
                    Text(s("receipt_ai.studio.lang_section"))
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

                VStack(alignment: .leading, spacing: 5) {
                    Text(s("receipt_ai.studio.tone_section"))
                        .font(.system(size: 10.5, weight: .semibold))
                        .foregroundStyle(palette.inkTertiary)
                    HStack(spacing: 5) {
                        ForEach(ReceiptReimbursementTone.allCases) { t in
                            toneChip(t)
                        }
                    }
                }

                formField(labelKey: "receipt_ai.studio.recipient_email", placeholderKey: "receipt_ai.studio.recipient_email_placeholder", text: $recipientEmail)
                formField(labelKey: "receipt_ai.studio.recipient_name", placeholderKey: "receipt_ai.studio.recipient_name_placeholder", text: $recipientName)
                formField(labelKey: "receipt_ai.studio.project_code", placeholderKey: "receipt_ai.studio.project_code_placeholder", text: $projectCode)

                if !summary.currencyTotals.isEmpty {
                    VStack(alignment: .leading, spacing: 4) {
                        Text(s("receipt_ai.studio.totals_recap"))
                            .font(.system(size: 10.5, weight: .semibold))
                            .foregroundStyle(palette.inkTertiary)
                        PlumeFlowLayout(horizontalSpacing: 4, verticalSpacing: 4) {
                            ForEach(summary.currencyTotals) { total in
                                Text("\(total.formatted) (\(total.count))")
                                    .font(.system(size: 10, weight: .medium))
                                    .monospacedDigit()
                                    .foregroundStyle(palette.inkPrimary)
                                    .padding(.horizontal, 6)
                                    .padding(.vertical, 2.5)
                                    .background(Capsule().fill(palette.surfaceSubtle))
                            }
                        }
                    }
                }

                Button { triggerGenerate() } label: {
                    HStack(spacing: 5) {
                        Image(systemName: "sparkles").font(.system(size: 11, weight: .semibold))
                        Text(s(draft == nil ? "receipt_ai.studio.generate" : "receipt_ai.studio.regenerate"))
                            .plumeFont(PlumeTypography.caption).fontWeight(.semibold)
                    }
                    .frame(maxWidth: .infinity)
                }
                .buttonStyle(SettingsActionButtonStyle(variant: .primary, compact: true))
                .disabled(isGenerating || entries.isEmpty)
            }
            .padding(PlumeMetrics.space3)
        }
        .background(palette.surfaceCard.opacity(0.65))
    }

    private func formField(labelKey: String, placeholderKey: String, text: Binding<String>) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(s(labelKey))
                .font(.system(size: 10.5, weight: .semibold))
                .foregroundStyle(palette.inkTertiary)
            TextField(s(placeholderKey), text: text)
                .textFieldStyle(.plain)
                .font(.system(size: 11))
                .padding(7)
                .background(PlumeMetrics.roundedShape(PlumeMetrics.radiusXs).fill(palette.surfaceSubtle))
                .overlay(PlumeMetrics.roundedShape(PlumeMetrics.radiusXs).strokeBorder(palette.borderSubtle, lineWidth: 0.75))
        }
    }

    private func purposeRow(_ option: ReceiptReimbursementPurpose) -> some View {
        let active = purpose == option
        return Button {
            PlumeMotion.perform(PlumeMotion.snappy, reduceMotion: reduceMotion) { purpose = option }
        } label: {
            HStack(spacing: 6) {
                Image(systemName: option.systemImage)
                    .font(.system(size: 11, weight: .semibold))
                    .foregroundStyle(active ? palette.accentPrimary : palette.inkSecondary)
                VStack(alignment: .leading, spacing: 1) {
                    Text(option.localizedTitle(localeCode: localeCode))
                        .font(.system(size: 11, weight: active ? .semibold : .medium))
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
            .background(PlumeMetrics.roundedShape(PlumeMetrics.radiusXs).fill(active ? palette.accentPrimarySoft : palette.surfaceSubtle.opacity(0.65)))
            .overlay(PlumeMetrics.roundedShape(PlumeMetrics.radiusXs).strokeBorder(active ? palette.accentPrimary.opacity(0.45) : palette.borderSubtle, lineWidth: 0.75))
        }
        .buttonStyle(.plain)
        .focusEffectDisabled()
    }

    private func toneChip(_ option: ReceiptReimbursementTone) -> some View {
        let active = tone == option
        return Button {
            PlumeMotion.perform(PlumeMotion.snappy, reduceMotion: reduceMotion) { tone = option }
        } label: {
            HStack(spacing: 3) {
                Image(systemName: option.systemImage).font(.system(size: 9.5, weight: .medium))
                Text(option.localizedTitle(localeCode: localeCode))
                    .font(.system(size: 10.5, weight: active ? .semibold : .medium))
                    .lineLimit(1)
            }
            .foregroundStyle(active ? palette.accentPrimary : palette.inkSecondary)
            .frame(maxWidth: .infinity)
            .padding(.vertical, 5)
            .background(PlumeMetrics.roundedShape(PlumeMetrics.radiusXs).fill(active ? palette.accentPrimarySoft : palette.surfaceSubtle.opacity(0.65)))
            .overlay(PlumeMetrics.roundedShape(PlumeMetrics.radiusXs).strokeBorder(active ? palette.accentPrimary.opacity(0.45) : palette.borderSubtle, lineWidth: 0.75))
        }
        .buttonStyle(.plain)
        .focusEffectDisabled()
    }

    // MARK: - Right Draft & Verification Column

    @ViewBuilder
    private var rightDraftColumn: some View {
        if isGenerating {
            VStack(spacing: PlumeMetrics.space2) {
                ProgressView().controlSize(.regular)
                Text(s("receipt_ai.studio.generating"))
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
                Button(s("receipt_ai.studio.retry")) { triggerGenerate() }
                    .buttonStyle(SettingsActionButtonStyle(variant: .secondary, compact: true))
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        } else if let activeDraft = draft {
            draftEditorView(activeDraft)
        } else {
            VStack(spacing: PlumeMetrics.space2) {
                Image(systemName: "text.badge.checkmark")
                    .font(.system(size: 24, weight: .medium))
                    .foregroundStyle(palette.accentAi)
                Text(s("receipt_ai.studio.empty_hint"))
                    .plumeFont(PlumeTypography.caption)
                    .foregroundStyle(palette.inkSecondary)
                    .multilineTextAlignment(.center)
                    .frame(maxWidth: 340)
                Button(s("receipt_ai.studio.generate")) { triggerGenerate() }
                    .buttonStyle(SettingsActionButtonStyle(variant: .primary, compact: true))
                    .disabled(entries.isEmpty)
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
    }

    private func draftEditorView(_ activeDraft: ReceiptReimbursementDraft) -> some View {
        let checks = ReceiptLedgerAiEngine.verifyNumericFidelity(
            summary: summary,
            entries: entries,
            draftText: activeDraft.subject + "\n" + activeDraft.body
        )
        let missingCount = checks.filter { !$0.isPreserved }.count

        return ScrollView {
            VStack(alignment: .leading, spacing: PlumeMetrics.space2 + 2) {
                HStack(spacing: 6) {
                    Text(s("receipt_ai.studio.subject_label"))
                        .font(.system(size: 10.5, weight: .semibold))
                        .foregroundStyle(palette.inkTertiary)
                    Spacer()
                    if activeDraft.isDemoFallback && !isAiLive {
                        pill(
                            s(isDemoActive ? "receipt_ai.drawer.badge_demo" : "receipt_ai.drawer.badge_heuristic"),
                            fg: palette.accentWarning,
                            bg: palette.accentWarningSoft
                        )
                    }
                }

                TextField("", text: Binding(
                    get: { draft?.subject ?? "" },
                    set: { draft?.subject = $0 }
                ))
                .textFieldStyle(.plain)
                .font(.system(size: 12, weight: .medium))
                .padding(.horizontal, 8)
                .padding(.vertical, 6)
                .background(PlumeMetrics.roundedShape(PlumeMetrics.radiusXs).fill(palette.surfaceCard))
                .overlay(PlumeMetrics.roundedShape(PlumeMetrics.radiusXs).strokeBorder(palette.borderSubtle, lineWidth: 1))

                Text(sf("receipt_ai.studio.body_label", activeDraft.targetLanguage.nativeName))
                    .font(.system(size: 10.5, weight: .semibold))
                    .foregroundStyle(palette.inkTertiary)

                TextEditor(text: Binding(
                    get: { draft?.body ?? "" },
                    set: { draft?.body = $0 }
                ))
                .font(.system(size: 11.5))
                .scrollContentBackground(.hidden)
                .padding(7)
                .frame(minHeight: 155, maxHeight: 195)
                .background(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm).fill(palette.surfaceCard))
                .overlay(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm).strokeBorder(palette.borderSubtle, lineWidth: 1))

                backTranslationCard(activeDraft)
                numericGuardCard(checks: checks, missingCount: missingCount)
            }
            .padding(PlumeMetrics.space3)
        }
    }

    private func backTranslationCard(_ activeDraft: ReceiptReimbursementDraft) -> some View {
        VStack(alignment: .leading, spacing: 5) {
            HStack(spacing: 6) {
                Image(systemName: "character.bubble")
                    .font(.system(size: 10.5, weight: .semibold))
                    .foregroundStyle(palette.accentAi)
                Text(sf("receipt_ai.studio.back_title", nativeLanguage.nativeName))
                    .font(.system(size: 10.5, weight: .semibold))
                    .foregroundStyle(palette.inkPrimary)
                Spacer()
                if isBackTranslating {
                    ProgressView().controlSize(.mini)
                } else if isAiLive {
                    Button {
                        refreshBackTranslation(for: activeDraft)
                    } label: {
                        Label(s("receipt_ai.studio.back_refresh"), systemImage: "arrow.clockwise")
                            .font(.system(size: 10, weight: .medium))
                    }
                    .buttonStyle(.plain)
                    .foregroundStyle(palette.accentPrimary)
                }
            }

            if isBackTranslating && activeDraft.backTranslationBody.isEmpty {
                Text(s("receipt_ai.studio.back_loading"))
                    .font(.system(size: 11))
                    .foregroundStyle(palette.inkTertiary)
            } else if activeDraft.backTranslationBody.isEmpty {
                Text(s("receipt_ai.studio.back_empty"))
                    .font(.system(size: 11))
                    .foregroundStyle(palette.inkTertiary)
            } else {
                if !activeDraft.backTranslationSubject.isEmpty {
                    Text(activeDraft.backTranslationSubject)
                        .font(.system(size: 11, weight: .semibold))
                        .foregroundStyle(palette.inkPrimary)
                        .textSelection(.enabled)
                }
                Text(activeDraft.backTranslationBody)
                    .font(.system(size: 11))
                    .foregroundStyle(palette.inkSecondary)
                    .fixedSize(horizontal: false, vertical: true)
                    .textSelection(.enabled)
            }
        }
        .padding(PlumeMetrics.space2 + 2)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm).fill(palette.accentAiSoft.opacity(0.45)))
        .overlay(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm).strokeBorder(palette.accentAi.opacity(0.22), lineWidth: 0.75))
    }

    private func numericGuardCard(checks: [ReceiptNumericGuardItem], missingCount: Int) -> some View {
        let statusColor = missingCount == 0 ? palette.accentSuccess : palette.accentWarning
        let summaryText = missingCount == 0
            ? sf("receipt_ai.studio.guard_ok", Int64(checks.count))
            : sf("receipt_ai.studio.guard_missing", Int64(missingCount), Int64(checks.count))

        return VStack(alignment: .leading, spacing: 5) {
            HStack(spacing: 5) {
                Image(systemName: missingCount == 0 ? "checkmark.shield.fill" : "exclamationmark.triangle.fill")
                    .font(.system(size: 10.5, weight: .semibold))
                    .foregroundStyle(statusColor)
                Text(s("receipt_ai.studio.guard_title"))
                    .font(.system(size: 10.5, weight: .semibold))
                    .foregroundStyle(palette.inkPrimary)
                Spacer()
                Text(summaryText)
                    .font(.system(size: 10, weight: .medium))
                    .foregroundStyle(statusColor)
            }

            PlumeFlowLayout(horizontalSpacing: 5, verticalSpacing: 4) {
                ForEach(checks) { check in
                    let labelText = check.id == "guard-count"
                        ? s("receipt_ai.studio.guard_count_label")
                        : sf("receipt_ai.studio.guard_total_label", check.label)
                    HStack(spacing: 3) {
                        Image(systemName: check.isPreserved ? "checkmark" : "exclamationmark")
                            .font(.system(size: 8.5, weight: .bold))
                        Text("\(labelText): \(check.expectedValue)")
                            .font(.system(size: 10, design: .monospaced))
                    }
                    .foregroundStyle(check.isPreserved ? palette.accentSuccess : palette.accentWarning)
                    .padding(.horizontal, 6)
                    .padding(.vertical, 2)
                    .background(Capsule().fill(check.isPreserved ? palette.accentSuccessSoft : palette.accentWarningSoft))
                }
            }
        }
        .padding(PlumeMetrics.space2)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm).fill(palette.surfaceSubtle.opacity(0.75)))
        .overlay(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm).strokeBorder(palette.borderSubtle, lineWidth: 0.75))
    }

    // MARK: - Footer Bar

    private var footerBar: some View {
        HStack(spacing: PlumeMetrics.space2) {
            if !isAiLive && !isDemoActive {
                HStack(spacing: 6) {
                    Image(systemName: "sparkles").font(.system(size: 11)).foregroundStyle(palette.accentAi)
                    Text(s("receipt_ai.studio.ai_disabled_notice"))
                        .font(.system(size: 10.5))
                        .foregroundStyle(palette.inkSecondary)
                        .lineLimit(1)
                    Button(s("receipt_ai.drawer.open_ai_settings")) {
                        dismiss()
                        store.selectedSettingsTab = .ai
                        openSettings()
                    }
                    .buttonStyle(SettingsActionButtonStyle(variant: .secondary, compact: true))
                }
            }
            Spacer(minLength: PlumeMetrics.space2)

            Button { copyMemo() } label: {
                Label(
                    s(didCopyMemo ? "receipt_ai.studio.copied_memo" : "receipt_ai.studio.copy_memo"),
                    systemImage: didCopyMemo ? "checkmark" : "doc.plaintext"
                )
                .plumeFont(PlumeTypography.caption).fontWeight(.medium)
            }
            .buttonStyle(SettingsActionButtonStyle(variant: .secondary, compact: true))
            .disabled(entries.isEmpty)

            Button { copyEmail() } label: {
                Label(
                    s(didCopyEmail ? "receipt_ai.studio.copied_email" : "receipt_ai.studio.copy_email"),
                    systemImage: didCopyEmail ? "checkmark" : "doc.on.doc"
                )
                .plumeFont(PlumeTypography.caption).fontWeight(.medium)
            }
            .buttonStyle(SettingsActionButtonStyle(variant: .secondary, compact: true))
            .disabled(draft == nil)

            Button { openInCompose() } label: {
                Label(s("receipt_ai.studio.open_compose"), systemImage: "paperplane.fill")
                    .plumeFont(PlumeTypography.caption).fontWeight(.semibold)
            }
            .buttonStyle(SettingsActionButtonStyle(variant: .primary, compact: true))
            .disabled(draft == nil)
        }
        .padding(.horizontal, PlumeMetrics.space4)
        .padding(.vertical, PlumeMetrics.space2 + 2)
        .background(palette.surfaceCard)
    }

    // MARK: - Actions & Live AI Execution

    private func triggerGenerate() {
        generationTask?.cancel()
        backTranslateTask?.cancel()
        errorMessage = nil

        let chosenLang = targetLanguage
        let nativeLang = nativeLanguage
        let chosenPurpose = purpose
        let chosenTone = tone
        let email = recipientEmail.trimmingCharacters(in: .whitespacesAndNewlines)
        let name = recipientName.trimmingCharacters(in: .whitespacesAndNewlines)
        let proj = projectCode.trimmingCharacters(in: .whitespacesAndNewlines)

        let seedDraft = ReceiptLedgerAiEngine.demoReimbursementDraft(
            entries: entries, summary: summary, auditReport: auditReport,
            purpose: chosenPurpose, tone: chosenTone,
            targetLanguage: chosenLang, nativeLanguage: nativeLang,
            recipientEmail: email, recipientName: name, projectCode: proj
        )

        if !isAiLive {
            draft = seedDraft
            return
        }

        let prompt = ReceiptLedgerAiEngine.buildReimbursementPrompt(
            entries: entries, summary: summary, auditReport: auditReport,
            purpose: chosenPurpose, tone: chosenTone,
            targetLanguage: chosenLang, nativeLanguage: nativeLang,
            recipientName: name, projectCode: proj
        )

        isGenerating = true
        generationTask = Task { @MainActor in
            defer { isGenerating = false }
            do {
                let anchorId = resolveAnchorMessageId()
                let generated: ReceiptReimbursementDraft
                if let anchorId {
                    let res = try await store.client.aiDraftReply(messageId: anchorId, instruction: prompt, outputLanguage: langCodeOrRaw(chosenLang))
                    guard !Task.isCancelled else { return }
                    generated = ReceiptLedgerAiEngine.parseReimbursementResponse(
                        res.body, rawSubject: res.subject, entries: entries, summary: summary,
                        purpose: chosenPurpose, tone: chosenTone, targetLanguage: chosenLang,
                        recipientEmail: email, projectCode: proj
                    ) ?? seedDraft
                } else if isDemoActive && !store.isConnected {
                    generated = seedDraft
                } else {
                    let tr = try await store.client.aiTranslateText(subject: seedDraft.subject, body: seedDraft.body, targetLanguage: chosenLang.aiLanguageCode)
                    guard !Task.isCancelled else { return }
                    let subj = tr.translatedSubject.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ? seedDraft.subject : tr.translatedSubject
                    let body = tr.translatedBody.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ? seedDraft.body : tr.translatedBody
                    let checks = ReceiptLedgerAiEngine.verifyNumericFidelity(summary: summary, entries: entries, draftText: subj + "\n" + body)
                    generated = ReceiptReimbursementDraft(
                        purpose: chosenPurpose, tone: chosenTone, targetLanguage: chosenLang,
                        recipientEmail: email, projectCode: proj, subject: subj, body: body,
                        backTranslationSubject: seedDraft.backTranslationSubject, backTranslationBody: seedDraft.backTranslationBody,
                        numericChecks: checks, isDemoFallback: false
                    )
                }

                draft = generated
                if generated.backTranslationBody.isEmpty { refreshBackTranslation(for: generated) }
            } catch {
                guard !Task.isCancelled else { return }
                if isDemoActive { draft = seedDraft } else { errorMessage = error.localizedDescription }
            }
        }
    }

    private func langCodeOrRaw(_ lang: TranslationTargetLanguage) -> String { lang.rawValue }

    private func refreshBackTranslation(for currentDraft: ReceiptReimbursementDraft) {
        backTranslateTask?.cancel()
        if currentDraft.targetLanguage == nativeLanguage {
            draft?.backTranslationSubject = currentDraft.subject
            draft?.backTranslationBody = currentDraft.body
            return
        }
        guard isAiLive else { return }
        isBackTranslating = true
        backTranslateTask = Task { @MainActor in
            defer { isBackTranslating = false }
            if let tr = try? await store.client.aiTranslateText(
                subject: currentDraft.subject,
                body: currentDraft.body,
                targetLanguage: nativeLanguage.aiLanguageCode
            ) {
                guard !Task.isCancelled else { return }
                draft?.backTranslationSubject = tr.translatedSubject
                draft?.backTranslationBody = tr.translatedBody
            }
        }
    }

    private func resolveAnchorMessageId() -> String? {
        let mailboxIds = Set(store.messages.map(\.id))
        if let matched = entries.first(where: { mailboxIds.contains($0.messageId) }) {
            return matched.messageId
        }
        return store.messages.first?.id
    }

    private func copyEmail() {
        guard let activeDraft = draft else { return }
        let text = "\(activeDraft.subject)\n\n\(activeDraft.body)"
        NSPasteboard.general.clearContents()
        NSPasteboard.general.setString(text, forType: .string)
        PlumeMotion.perform(PlumeMotion.snappy, reduceMotion: reduceMotion) {
            didCopyEmail = true
            didCopyMemo = false
        }
        scheduleCopyReset()
    }

    private func copyMemo() {
        let md = ReceiptLedgerAiEngine.exportBilingualExpenseMemoMarkdown(
            entries: entries,
            summary: summary,
            auditReport: auditReport,
            localeCode: localeCode
        )
        NSPasteboard.general.clearContents()
        NSPasteboard.general.setString(md, forType: .string)
        PlumeMotion.perform(PlumeMotion.snappy, reduceMotion: reduceMotion) {
            didCopyMemo = true
            didCopyEmail = false
        }
        scheduleCopyReset()
    }

    private func scheduleCopyReset() {
        copyResetTask?.cancel()
        copyResetTask = Task { @MainActor in
            try? await Task.sleep(for: .seconds(1.6))
            guard !Task.isCancelled else { return }
            PlumeMotion.perform(PlumeMotion.hover, reduceMotion: reduceMotion) {
                didCopyEmail = false
                didCopyMemo = false
            }
        }
    }

    private func openInCompose() {
        guard let activeDraft = draft else { return }
        store.prepareNewCompose()
        let acctId = store.composeState.accountId.isEmpty ? (store.accounts.first?.id ?? "") : store.composeState.accountId
        let trimmedRecipient = recipientEmail.trimmingCharacters(in: .whitespacesAndNewlines)
        if !trimmedRecipient.isEmpty {
            store.composeState.to = trimmedRecipient
        }
        store.composeState.subject = activeDraft.subject
        store.composeState.body = ComposeSignatureHelper.applyInitialSignature(
            body: activeDraft.body,
            signature: store.signatureForAccount(id: acctId, context: .newMessage)
        )
        store.composeState.suggestedTranslateLanguage = activeDraft.targetLanguage
        openWindow(id: "compose")
        dismiss()
    }

    private func pill(_ text: String, fg: Color, bg: Color) -> some View {
        Text(text)
            .font(.system(size: 10.5, weight: .medium))
            .foregroundStyle(fg)
            .padding(.horizontal, 7)
            .padding(.vertical, 2.5)
            .background(Capsule().fill(bg))
            .lineLimit(1)
            .fixedSize(horizontal: true, vertical: false)
    }
}
