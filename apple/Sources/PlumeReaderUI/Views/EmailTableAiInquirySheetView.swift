import AppKit
import PlumeAppCore
import PlumeClient
import PlumeModels
import PlumeReaderKit
import SwiftUI

/// 760×560 Atelier modal sheet for drafting fact-checked cross-language follow-up
/// inquiries grounded in selected email table rows and flagged anomalies.
struct EmailTableAiInquirySheetView: View {
    let store: AppStore?
    let table: ExtractedEmailTable
    let subject: String
    let messageId: String?
    let senderName: String?
    let senderEmail: String?
    let localeCode: String
    let anomalies: [EmailTableAiAnomaly]
    let initialSelectedAnomalyIds: Set<String>
    let initialSelectedRowIndices: Set<Int>

    @Environment(\.dismiss) private var dismiss
    @Environment(\.openWindow) private var openWindow
    @Environment(\.openSettings) private var openSettings
    @Environment(\.plumePalette) private var palette
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    @State private var selectedAnomalyIds: Set<String> = []
    @State private var selectedRowIndices: Set<Int> = []
    @State private var intent: EmailTableAiInquiryIntent = .clarifyPricing
    @State private var tone: EmailTableAiInquiryTone = .diplomatic
    @State private var recipientLanguageOverride: TranslationTargetLanguage? = nil
    @State private var userNote: String = ""

    @State private var draftSubject: String = ""
    @State private var draftBody: String = ""
    @State private var backTranslationSubject: String = ""
    @State private var backTranslationBody: String = ""
    @State private var hasGeneratedDraft: Bool = false
    @State private var isDemoDraft: Bool = false

    @State private var isGenerating: Bool = false
    @State private var errorMessage: String? = nil
    @State private var didCopy: Bool = false
    @State private var generationTask: Task<Void, Never>? = nil
    @State private var copyResetTask: Task<Void, Never>? = nil

    private var isAiLive: Bool { store?.settings.ai.enabled ?? false }
    private var isDemoActive: Bool {
        (store?.isDemoMode ?? false)
            || (store?.launchDemoMode ?? false)
            || CommandLine.arguments.contains("--demo")
    }
    private var canGenerate: Bool { isAiLive || isDemoActive }

    private var autoRecipientLanguage: TranslationTargetLanguage {
        EmailTableAiEngine.inferRecipientLanguage(table: table, subject: subject, fallbackLocaleCode: localeCode)
    }

    private var effectiveRecipientLanguage: TranslationTargetLanguage {
        recipientLanguageOverride ?? autoRecipientLanguage
    }

    private var nativeLanguage: TranslationTargetLanguage {
        TranslationTargetLanguage.from(code: localeCode)
    }

    private var selectedAnomalies: [EmailTableAiAnomaly] {
        anomalies.filter { selectedAnomalyIds.contains($0.id) }
    }

    private var sortedSelectedRows: [Int] {
        selectedRowIndices.sorted()
    }

    private var totalSelectedContextCount: Int {
        selectedAnomalyIds.count + selectedRowIndices.count
    }

    /// Dynamically re-verifies every key figure on every edit to Subject / Body.
    private var liveFactGuard: EmailTableAiFactGuardResult {
        guard hasGeneratedDraft else { return .empty }
        return EmailTableAiEngine.verifyCellFactGuard(
            draftText: draftSubject + "\n" + draftBody,
            selectedAnomalies: selectedAnomalies,
            selectedRowIndices: sortedSelectedRows,
            table: table
        )
    }

    private func s(_ key: String) -> String {
        EmailTableAiL10n.string(key, localeCode: localeCode)
    }

    private func fmt1(_ key: String, _ value: Int64) -> String {
        EmailTableAiL10n.format(key, localeCode: localeCode, value)
    }

    private func fmtStr(_ key: String, _ value: String) -> String {
        EmailTableAiL10n.format(key, localeCode: localeCode, value)
    }

    var body: some View {
        VStack(spacing: 0) {
            headerBar
            Divider().overlay(palette.borderSubtle)

            HStack(spacing: 0) {
                leftConfigColumn
                    .frame(width: 260)
                Divider().overlay(palette.borderSubtle)
                rightDraftColumn
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
            }

            Divider().overlay(palette.borderSubtle)
            footerBar
        }
        .frame(width: 760, height: 560)
        .background(palette.canvasDetail)
        .onAppear { initializeSelection() }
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
                Text(s("table_ai.inquiry.title"))
                    .plumeFont(PlumeTypography.cardTitle)
                    .foregroundStyle(palette.inkPrimary)
                    .lineLimit(1)
                Text(s("table_ai.inquiry.subtitle"))
                    .plumeFont(PlumeTypography.caption)
                    .foregroundStyle(palette.inkSecondary)
                    .lineLimit(1)
            }

            Spacer(minLength: PlumeMetrics.space2)

            Button(s("table_ai.inquiry.close")) {
                dismiss()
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
                    Image(systemName: "sparkles")
                        .font(.system(size: 11))
                        .foregroundStyle(palette.accentAi)
                    Text(s("table_ai.inquiry.ai_disabled_banner"))
                        .font(.system(size: 10.5))
                        .foregroundStyle(palette.inkSecondary)
                        .lineLimit(1)
                    if let store {
                        Button(s("table_ai.disabled.open_settings")) {
                            dismiss()
                            store.selectedSettingsTab = .ai
                            openSettings()
                        }
                        .buttonStyle(SettingsActionButtonStyle(variant: .secondary, compact: true))
                    }
                }
            }

            Spacer(minLength: PlumeMetrics.space2)

            Button { copyBilingualDraft() } label: {
                Label(
                    s(didCopy ? "table_ai.inquiry.copied" : "table_ai.inquiry.copy_bilingual"),
                    systemImage: didCopy ? "checkmark" : "doc.on.doc"
                )
            }
            .buttonStyle(SettingsActionButtonStyle(variant: .secondary, compact: true))
            .disabled(!hasGeneratedDraft)

            Button { openInCompose() } label: {
                Label(s("table_ai.inquiry.open_compose"), systemImage: "paperplane.fill")
            }
            .buttonStyle(SettingsActionButtonStyle(variant: .primary, compact: true))
            .disabled(!hasGeneratedDraft || store == nil)
        }
        .padding(.horizontal, PlumeMetrics.space4)
        .padding(.vertical, PlumeMetrics.space2 + 2)
        .background(palette.surfaceCard)
    }

    // MARK: - Left Configuration Column

    private var leftConfigColumn: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: PlumeMetrics.space3) {
                contextSelectionSection
                intentSection
                toneSection
                recipientLanguageSection
                userNoteSection

                Button {
                    triggerGenerate()
                } label: {
                    HStack(spacing: 5) {
                        if isGenerating {
                            ProgressView().controlSize(.mini).scaleEffect(0.72)
                        } else {
                            Image(systemName: "sparkles").font(.system(size: 11, weight: .semibold))
                        }
                        Text(s(hasGeneratedDraft ? "table_ai.inquiry.regenerate" : "table_ai.inquiry.generate"))
                            .plumeFont(PlumeTypography.caption)
                            .fontWeight(.semibold)
                    }
                    .frame(maxWidth: .infinity)
                }
                .buttonStyle(SettingsActionButtonStyle(variant: .primary, compact: true))
                .disabled(totalSelectedContextCount == 0 || isGenerating || !canGenerate)
            }
            .padding(PlumeMetrics.space3)
        }
        .background(palette.surfaceCard.opacity(0.65))
    }

    private var contextSelectionSection: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack {
                Text(fmt1("table_ai.inquiry.context_section", Int64(totalSelectedContextCount)))
                    .font(.system(size: 10.5, weight: .semibold))
                    .foregroundStyle(palette.inkTertiary)
                Spacer()
                if !anomalies.isEmpty {
                    Button(s("table_ai.inquiry.select_all_anomalies")) {
                        selectedAnomalyIds = Set(anomalies.map(\.id))
                    }
                    .buttonStyle(.plain)
                    .font(.system(size: 10, weight: .medium))
                    .foregroundStyle(palette.accentPrimary)
                    Text("·").foregroundStyle(palette.inkTertiary)
                }
                Button(s("table_ai.inquiry.clear_items")) {
                    selectedAnomalyIds.removeAll()
                    selectedRowIndices.removeAll()
                }
                .buttonStyle(.plain)
                .font(.system(size: 10, weight: .medium))
                .foregroundStyle(palette.inkTertiary)
            }

            if !anomalies.isEmpty {
                VStack(alignment: .leading, spacing: 4) {
                    ForEach(anomalies) { anomaly in
                        let isOn = selectedAnomalyIds.contains(anomaly.id)
                        Button {
                            if isOn { selectedAnomalyIds.remove(anomaly.id) }
                            else { selectedAnomalyIds.insert(anomaly.id) }
                        } label: {
                            HStack(spacing: 6) {
                                Image(systemName: isOn ? "checkmark.square.fill" : "square")
                                    .font(.system(size: 11.5))
                                    .foregroundStyle(isOn ? palette.accentAi : palette.inkTertiary)
                                Circle()
                                    .fill(severityColor(anomaly.severity))
                                    .frame(width: 6, height: 6)
                                Text(anomaly.title)
                                    .font(.system(size: 10.5, weight: isOn ? .semibold : .regular))
                                    .foregroundStyle(palette.inkPrimary)
                                    .lineLimit(1)
                                Spacer(minLength: 0)
                            }
                            .padding(.horizontal, 6)
                            .padding(.vertical, 4)
                            .background(
                                PlumeMetrics.roundedShape(PlumeMetrics.radiusXs)
                                    .fill(isOn ? palette.accentAiSoft.opacity(0.7) : palette.surfaceSubtle.opacity(0.55))
                            )
                        }
                        .buttonStyle(.plain)
                        .focusEffectDisabled()
                    }
                }
            }

            VStack(alignment: .leading, spacing: 4) {
                Text(s("table_ai.inquiry.rows_section"))
                    .font(.system(size: 10, weight: .medium))
                    .foregroundStyle(palette.inkTertiary)
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 4) {
                        ForEach(0..<min(table.rowCount, 24), id: \.self) { rowIdx in
                            let isOn = selectedRowIndices.contains(rowIdx)
                            let firstCell = table.rows[rowIdx].first(where: { !$0.isEmpty }) ?? ""
                            Button {
                                if isOn { selectedRowIndices.remove(rowIdx) }
                                else { selectedRowIndices.insert(rowIdx) }
                            } label: {
                                Text("R\(rowIdx + 1)\(firstCell.isEmpty ? "" : " · \(String(firstCell.prefix(12)))")")
                                    .font(.system(size: 10, weight: isOn ? .semibold : .medium))
                                    .foregroundStyle(isOn ? palette.inkOnAccent : palette.inkSecondary)
                                    .padding(.horizontal, 7)
                                    .padding(.vertical, 3.5)
                                    .background(Capsule().fill(isOn ? palette.accentPrimary : palette.surfaceSubtle))
                            }
                            .buttonStyle(.plain)
                            .focusEffectDisabled()
                        }
                    }
                }
            }

            if totalSelectedContextCount == 0 {
                Text(s("table_ai.inquiry.no_context_hint"))
                    .font(.system(size: 10))
                    .foregroundStyle(palette.accentWarning)
            }
        }
    }

    private var intentSection: some View {
        VStack(alignment: .leading, spacing: 5) {
            Text(s("table_ai.inquiry.intent_section"))
                .font(.system(size: 10.5, weight: .semibold))
                .foregroundStyle(palette.inkTertiary)
            ForEach(EmailTableAiInquiryIntent.allCases) { option in
                let isSelected = intent == option
                Button {
                    intent = option
                } label: {
                    HStack(spacing: 6) {
                        Image(systemName: option.systemImage)
                            .font(.system(size: 11, weight: .semibold))
                            .foregroundStyle(isSelected ? palette.accentAi : palette.inkTertiary)
                        Text(option.localizedTitle(localeCode: localeCode))
                            .font(.system(size: 11, weight: isSelected ? .semibold : .regular))
                            .foregroundStyle(palette.inkPrimary)
                            .lineLimit(1)
                        Spacer(minLength: 0)
                        if isSelected {
                            Image(systemName: "checkmark")
                                .font(.system(size: 9.5, weight: .bold))
                                .foregroundStyle(palette.accentAi)
                        }
                    }
                    .padding(.horizontal, 8)
                    .padding(.vertical, 5.5)
                    .background(
                        PlumeMetrics.roundedShape(PlumeMetrics.radiusXs)
                            .fill(isSelected ? palette.accentAiSoft : palette.surfaceSubtle.opacity(0.6))
                    )
                    .overlay(
                        PlumeMetrics.roundedShape(PlumeMetrics.radiusXs)
                            .strokeBorder(isSelected ? palette.accentAi.opacity(0.4) : palette.borderSubtle, lineWidth: 0.75)
                    )
                }
                .buttonStyle(.plain)
                .focusEffectDisabled()
            }
        }
    }

    private var toneSection: some View {
        VStack(alignment: .leading, spacing: 5) {
            Text(s("table_ai.inquiry.tone_section"))
                .font(.system(size: 10.5, weight: .semibold))
                .foregroundStyle(palette.inkTertiary)
            HStack(spacing: 4) {
                ForEach(EmailTableAiInquiryTone.allCases) { option in
                    let isSelected = tone == option
                    Button {
                        tone = option
                    } label: {
                        Text(option.localizedTitle(localeCode: localeCode))
                            .font(.system(size: 10.5, weight: isSelected ? .semibold : .medium))
                            .foregroundStyle(isSelected ? palette.inkOnAccent : palette.inkSecondary)
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 5)
                            .background(
                                PlumeMetrics.roundedShape(PlumeMetrics.radiusXs)
                                    .fill(isSelected ? palette.accentPrimary : palette.surfaceSubtle)
                            )
                    }
                    .buttonStyle(.plain)
                    .focusEffectDisabled()
                }
            }
        }
    }

    private var recipientLanguageSection: some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(s("table_ai.inquiry.lang_section"))
                .font(.system(size: 10.5, weight: .semibold))
                .foregroundStyle(palette.inkTertiary)
            Picker("", selection: $recipientLanguageOverride) {
                Text(fmtStr("table_ai.inquiry.lang_auto", autoRecipientLanguage.nativeName))
                    .tag(Optional<TranslationTargetLanguage>.none)
                ForEach(TranslationTargetLanguage.allCases) { lang in
                    Text(lang.nativeName).tag(Optional(lang))
                }
            }
            .labelsHidden()
            .controlSize(.small)
        }
    }

    private var userNoteSection: some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(s("table_ai.inquiry.note_label"))
                .font(.system(size: 10.5, weight: .semibold))
                .foregroundStyle(palette.inkTertiary)
            TextField(s("table_ai.inquiry.note_placeholder"), text: $userNote, axis: .vertical)
                .textFieldStyle(.plain)
                .font(.system(size: 11))
                .lineLimit(2...4)
                .padding(6)
                .background(PlumeMetrics.roundedShape(PlumeMetrics.radiusXs).fill(palette.surfaceSubtle))
                .overlay(PlumeMetrics.roundedShape(PlumeMetrics.radiusXs).strokeBorder(palette.borderSubtle, lineWidth: 0.75))
        }
    }

    // MARK: - Right Draft, Back-Translation & Fact Guard Column

    private var rightDraftColumn: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: PlumeMetrics.space3) {
                if let errorMessage, !errorMessage.isEmpty {
                    HStack(spacing: 6) {
                        Image(systemName: "exclamationmark.triangle.fill")
                            .foregroundStyle(palette.accentDanger)
                        Text(errorMessage)
                            .plumeFont(PlumeTypography.caption)
                            .foregroundStyle(palette.accentDanger)
                    }
                    .padding(8)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .background(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm).fill(palette.accentDangerSoft))
                }

                if isGenerating {
                    VStack(spacing: PlumeMetrics.space2) {
                        ProgressView().controlSize(.regular)
                        Text(s("table_ai.inquiry.generating"))
                            .plumeFont(PlumeTypography.caption)
                            .foregroundStyle(palette.inkSecondary)
                    }
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 80)
                } else if hasGeneratedDraft {
                    factGuardStrip

                    VStack(alignment: .leading, spacing: 5) {
                        Text(s("table_ai.inquiry.subject_label"))
                            .font(.system(size: 10.5, weight: .semibold))
                            .foregroundStyle(palette.inkTertiary)
                        TextField("", text: $draftSubject)
                            .textFieldStyle(.plain)
                            .font(.system(size: 12, weight: .semibold))
                            .foregroundStyle(palette.inkPrimary)
                            .padding(.horizontal, 9)
                            .padding(.vertical, 7)
                            .background(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm).fill(palette.surfaceCard))
                            .overlay(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm).strokeBorder(palette.borderSubtle, lineWidth: 0.75))
                    }

                    VStack(alignment: .leading, spacing: 5) {
                        HStack {
                            Text(fmtStr("table_ai.inquiry.body_label", effectiveRecipientLanguage.nativeName))
                                .font(.system(size: 10.5, weight: .semibold))
                                .foregroundStyle(palette.inkTertiary)
                            Spacer()
                            if isDemoDraft {
                                Text(s("table_ai.drawer.badge_demo"))
                                    .font(.system(size: 9.5, weight: .semibold))
                                    .foregroundStyle(palette.accentWarning)
                                    .padding(.horizontal, 6)
                                    .padding(.vertical, 1.5)
                                    .background(Capsule().fill(palette.accentWarningSoft))
                            }
                        }

                        TextEditor(text: $draftBody)
                            .font(.system(size: 12))
                            .foregroundStyle(palette.inkPrimary)
                            .scrollContentBackground(.hidden)
                            .frame(minHeight: 165)
                            .padding(8)
                            .background(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm).fill(palette.surfaceCard))
                            .overlay(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm).strokeBorder(palette.borderSubtle, lineWidth: 0.75))
                    }

                    // Side-by-side / Stacked Back-Translation Verification Card
                    VStack(alignment: .leading, spacing: 6) {
                        HStack(spacing: 5) {
                            Image(systemName: "arrow.left.arrow.right.circle.fill")
                                .font(.system(size: 11))
                                .foregroundStyle(palette.accentPrimary)
                            Text(fmtStr("table_ai.inquiry.back_trans_title", nativeLanguage.nativeName))
                                .font(.system(size: 10.5, weight: .semibold))
                                .foregroundStyle(palette.accentPrimary)
                        }

                        if !backTranslationSubject.isEmpty {
                            Text(backTranslationSubject)
                                .font(.system(size: 11.5, weight: .semibold))
                                .foregroundStyle(palette.inkPrimary)
                                .textSelection(.enabled)
                        }

                        Text(backTranslationBody)
                            .font(.system(size: 11.5))
                            .foregroundStyle(palette.inkSecondary)
                            .textSelection(.enabled)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                    .padding(10)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .background(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm).fill(palette.surfaceSubtle.opacity(0.72)))
                    .overlay(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm).strokeBorder(palette.borderSubtle, lineWidth: 0.75))
                } else {
                    VStack(spacing: PlumeMetrics.space2) {
                        Image(systemName: "envelope.badge.shield.half.filled")
                            .font(.system(size: 28, weight: .medium))
                            .foregroundStyle(palette.accentAi)
                        Text(s("table_ai.inquiry.empty_title"))
                            .plumeFont(PlumeTypography.cardTitle)
                            .foregroundStyle(palette.inkPrimary)
                        Text(s("table_ai.inquiry.empty_subtitle"))
                            .plumeFont(PlumeTypography.caption)
                            .foregroundStyle(palette.inkSecondary)
                            .multilineTextAlignment(.center)
                            .frame(maxWidth: 340)
                    }
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 90)
                }
            }
            .padding(PlumeMetrics.space4)
        }
    }

    private var factGuardStrip: some View {
        let guardRes = liveFactGuard
        let statusColor: Color = guardRes.items.isEmpty
            ? palette.inkSecondary
            : (guardRes.isAllVerified ? palette.accentSuccess : palette.accentWarning)
        let statusText: String = {
            if guardRes.items.isEmpty { return s("table_ai.inquiry.fact_guard_none") }
            if guardRes.isAllVerified { return fmt1("table_ai.inquiry.fact_guard_all_ok", Int64(guardRes.verifiedTokens.count)) }
            return fmt1("table_ai.inquiry.fact_guard_missing", Int64(guardRes.missingTokens.count))
        }()

        return VStack(alignment: .leading, spacing: 6) {
            HStack(spacing: 6) {
                Image(systemName: guardRes.isAllVerified ? "checkmark.shield.fill" : "exclamationmark.shield.fill")
                    .font(.system(size: 11.5))
                    .foregroundStyle(statusColor)
                Text(s("table_ai.inquiry.fact_guard_title"))
                    .font(.system(size: 10.5, weight: .semibold))
                    .foregroundStyle(palette.inkPrimary)
                Spacer()
                Text(statusText)
                    .font(.system(size: 10, weight: .semibold))
                    .foregroundStyle(statusColor)
            }

            if !guardRes.items.isEmpty {
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 5) {
                        ForEach(guardRes.items) { item in
                            HStack(spacing: 3) {
                                Image(systemName: item.isVerified ? "checkmark.circle.fill" : "exclamationmark.circle.fill")
                                    .font(.system(size: 9.5))
                                Text(item.token)
                                    .font(.system(size: 10, weight: .medium))
                                    .monospacedDigit()
                            }
                            .foregroundStyle(item.isVerified ? palette.accentSuccess : palette.accentWarning)
                            .padding(.horizontal, 6.5)
                            .padding(.vertical, 2.5)
                            .background(Capsule().fill(item.isVerified ? palette.accentSuccessSoft : palette.accentWarningSoft))
                        }
                    }
                }
            }
        }
        .padding(9)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm).fill(palette.surfaceSubtle.opacity(0.75)))
        .overlay(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm).strokeBorder(palette.borderSubtle, lineWidth: 0.75))
    }

    // MARK: - Actions

    private func initializeSelection() {
        selectedAnomalyIds = initialSelectedAnomalyIds
        selectedRowIndices = initialSelectedRowIndices

        if selectedAnomalyIds.isEmpty && selectedRowIndices.isEmpty {
            if !anomalies.isEmpty {
                selectedAnomalyIds = Set(anomalies.prefix(2).map(\.id))
            } else if table.rowCount > 0 {
                selectedRowIndices = [0]
            }
        }

        if isDemoActive && !hasGeneratedDraft && totalSelectedContextCount > 0 {
            triggerGenerate()
        }
    }

    private func makeDemoDraft(
        chosenAnomalies: [EmailTableAiAnomaly], chosenRows: [Int], replyLang: TranslationTargetLanguage,
        nativeLang: TranslationTargetLanguage, recipientAddr: String
    ) -> EmailTableAiInquiryDraft {
        EmailTableAiEngine.demoInquiryDraft(
            table: table, subject: subject, senderName: senderName, recipientEmail: recipientAddr,
            selectedAnomalies: chosenAnomalies, selectedRowIndices: chosenRows,
            intent: intent, tone: tone, targetLanguage: replyLang, nativeLanguage: nativeLang, userNote: userNote
        )
    }

    private func triggerGenerate() {
        guard totalSelectedContextCount > 0 else { return }
        generationTask?.cancel()
        errorMessage = nil

        let chosenAnomalies = selectedAnomalies, chosenRows = sortedSelectedRows
        let replyLang = effectiveRecipientLanguage, nativeLang = nativeLanguage
        let recipientAddr = senderEmail ?? ""

        if !isAiLive && isDemoActive {
            applyDraft(makeDemoDraft(chosenAnomalies: chosenAnomalies, chosenRows: chosenRows, replyLang: replyLang, nativeLang: nativeLang, recipientAddr: recipientAddr))
            return
        }

        guard let store, isAiLive else { return }
        TranslationGlossaryStore.shared.configureForDemoIfNeeded(isDemo: isDemoActive, localeCode: localeCode)
        let prompt = EmailTableAiEngine.buildInquiryPrompt(
            table: table, subject: subject, senderName: senderName,
            selectedAnomalies: chosenAnomalies, selectedRowIndices: chosenRows,
            intent: intent, tone: tone, recipientLanguage: replyLang, nativeLanguage: nativeLang,
            userNote: userNote, glossaryEntries: TranslationGlossaryStore.shared.enabledEntries
        )

        isGenerating = true
        generationTask = Task { @MainActor in
            defer { isGenerating = false }
            do {
                if let anchorId = messageId ?? store.messages.first?.id {
                    let reply = try await store.client.aiDraftReply(
                        messageId: anchorId, instruction: prompt, outputLanguage: replyLang.aiLanguageCode
                    )
                    guard !Task.isCancelled else { return }
                    applyDraft(EmailTableAiEngine.parseInquiryResponse(
                        rawBody: reply.body, rawSubject: reply.subject, recipientEmail: recipientAddr,
                        fallbackSubject: subject, targetLanguage: replyLang,
                        selectedAnomalies: chosenAnomalies, selectedRowIndices: chosenRows, table: table
                    ))
                } else {
                    applyDraft(makeDemoDraft(chosenAnomalies: chosenAnomalies, chosenRows: chosenRows, replyLang: replyLang, nativeLang: nativeLang, recipientAddr: recipientAddr))
                }
            } catch {
                guard !Task.isCancelled else { return }
                if isDemoActive {
                    applyDraft(makeDemoDraft(chosenAnomalies: chosenAnomalies, chosenRows: chosenRows, replyLang: replyLang, nativeLang: nativeLang, recipientAddr: recipientAddr))
                } else {
                    errorMessage = error.localizedDescription
                }
            }
        }
    }

    private func applyDraft(_ draft: EmailTableAiInquiryDraft) {
        draftSubject = draft.subject
        draftBody = draft.body
        backTranslationSubject = draft.backTranslationSubject
        backTranslationBody = draft.backTranslationBody
        isDemoDraft = draft.isDemoFallback
        hasGeneratedDraft = true
    }

    private func copyBilingualDraft() {
        guard hasGeneratedDraft else { return }
        let combined = """
        [\(effectiveRecipientLanguage.nativeName)]
        \(draftSubject)

        \(draftBody)

        ---
        [\(nativeLanguage.nativeName)]
        \(backTranslationSubject)

        \(backTranslationBody)
        """
        NSPasteboard.general.clearContents()
        NSPasteboard.general.setString(combined, forType: .string)
        PlumeMotion.perform(PlumeMotion.snappy, reduceMotion: reduceMotion) { didCopy = true }
        copyResetTask?.cancel()
        copyResetTask = Task { @MainActor in
            try? await Task.sleep(for: .seconds(1.6))
            guard !Task.isCancelled else { return }
            PlumeMotion.perform(PlumeMotion.hover, reduceMotion: reduceMotion) { didCopy = false }
        }
    }

    private func openInCompose() {
        guard let store, hasGeneratedDraft else { return }
        store.prepareNewCompose()
        let acctId = store.composeState.accountId.isEmpty ? (store.accounts.first?.id ?? "") : store.composeState.accountId
        if let senderEmail, !senderEmail.isEmpty {
            store.composeState.to = senderEmail
        }
        store.composeState.subject = draftSubject
        store.composeState.body = ComposeSignatureHelper.applyInitialSignature(
            body: draftBody,
            signature: store.signatureForAccount(id: acctId, context: .reply)
        )
        store.composeState.suggestedTranslateLanguage = effectiveRecipientLanguage
        openWindow(id: "compose")
        dismiss()
    }

    private func severityColor(_ severity: EmailTableAiSeverity) -> Color {
        switch severity {
        case .high: palette.accentDanger
        case .medium: palette.accentWarning
        case .low: palette.accentPrimary
        }
    }
}
