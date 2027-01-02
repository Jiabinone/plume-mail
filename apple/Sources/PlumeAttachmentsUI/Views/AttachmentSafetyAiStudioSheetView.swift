import AppKit
import PlumeAppCore
import PlumeAttachmentsKit
import PlumeClient
import PlumeModels
import SwiftUI

/// Dedicated 720×580 Bilingual Forensics & Cross-Language Sender Verification Studio modal sheet.
package struct AttachmentSafetyAiStudioSheetView: View {
    @Bindable package var store: AppStore
    package let item: IndexedAttachmentItem
    package let safetyReport: AttachmentSafetyReport
    package let initialTab: AttachmentSafetyAiStudioTab
    package let initialReport: AttachmentSafetyAiReport?
    package let onReportGenerated: (AttachmentSafetyAiReport) -> Void
    package let onOpenCompose: (String, String, String, TranslationTargetLanguage?) -> Void

    @Environment(\.dismiss) private var dismiss
    @Environment(\.plumePalette) private var palette
    @Environment(\.openSettings) private var openSettings

    @State private var activeTab: AttachmentSafetyAiStudioTab
    @State private var targetLanguage: TranslationTargetLanguage
    @State private var tone: AttachmentVerificationTone = .politePartner
    @State private var report: AttachmentSafetyAiReport?
    @State private var isGenerating = false
    @State private var checkedStepIds: Set<String> = []
    @State private var editableVerifySubject: String = ""
    @State private var editableVerifyBody: String = ""
    @State private var editableEscalationSubject: String = ""
    @State private var editableEscalationBody: String = ""
    @State private var feedbackText: String?
    @State private var generationTask: Task<Void, Never>?

    private var localeCode: String { store.effectiveLocaleCode }
    private var nativeLanguage: TranslationTargetLanguage { TranslationTargetLanguage.from(code: localeCode) }
    private var isDemoActive: Bool { store.isDemoMode || store.launchDemoMode }
    private var isAiLive: Bool { store.settings.ai.enabled }

    @MainActor
    package init(
        store: AppStore,
        item: IndexedAttachmentItem,
        safetyReport: AttachmentSafetyReport,
        initialTab: AttachmentSafetyAiStudioTab,
        initialReport: AttachmentSafetyAiReport?,
        onReportGenerated: @escaping (AttachmentSafetyAiReport) -> Void,
        onOpenCompose: @escaping (String, String, String, TranslationTargetLanguage?) -> Void
    ) {
        self.store = store
        self.item = item
        self.safetyReport = safetyReport
        self.initialTab = initialTab
        self.initialReport = initialReport
        self.onReportGenerated = onReportGenerated
        self.onOpenCompose = onOpenCompose

        let detected = initialReport?.senderVerificationDraft.targetLanguage
            ?? AttachmentSafetyAiEngine.detectPreferredSenderLanguage(
                for: item,
                fallbackLocaleCode: store.effectiveLocaleCode
            )
        self._activeTab = State(initialValue: initialTab)
        self._targetLanguage = State(initialValue: detected)
        self._report = State(initialValue: initialReport)
        self._editableVerifySubject = State(initialValue: initialReport?.senderVerificationDraft.subject ?? "")
        self._editableVerifyBody = State(initialValue: initialReport?.senderVerificationDraft.targetBody ?? "")
        self._editableEscalationSubject = State(initialValue: initialReport?.itEscalationSubject ?? "")
        self._editableEscalationBody = State(initialValue: initialReport?.itEscalationBody ?? "")
    }

    package var body: some View {
        VStack(spacing: 0) {
            headerBar
            Divider().overlay(palette.borderSubtle)
            tabBar
            Divider().overlay(palette.borderSubtle)

            if !isDemoActive && !isAiLive {
                aiDisabledBanner
                Divider().overlay(palette.borderSubtle)
            }

            contentArea
                .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
        .frame(width: 720, height: 580)
        .background(palette.canvasDetail)
        .onAppear {
            if report == nil { regenerateReport() }
        }
        .onDisappear {
            generationTask?.cancel()
            generationTask = nil
        }
        .onExitCommand { dismiss() }
    }

    // MARK: - Header & Tab Strip

    private var headerBar: some View {
        HStack(spacing: PlumeMetrics.space3) {
            ZStack {
                PlumeMetrics.roundedShape(PlumeMetrics.radiusSm + 1).fill(palette.accentAiSoft)
                PlumeMetrics.roundedShape(PlumeMetrics.radiusSm + 1)
                    .strokeBorder(palette.accentAi.opacity(palette.isDark ? 0.36 : 0.22), lineWidth: 1)
                Image(systemName: "shield.lefthalf.filled")
                    .font(.system(size: 13.5, weight: .semibold))
                    .foregroundStyle(palette.accentAi)
            }
            .frame(width: 32, height: 32)

            VStack(alignment: .leading, spacing: 2) {
                Text(l("safety_ai.studio.title"))
                    .plumeFont(PlumeTypography.cardTitle)
                    .foregroundStyle(palette.inkPrimary)
                Text("\(safetyReport.sanitizedDisplayName) · \(item.displaySender) · \(l("safety_ai.studio.subtitle"))")
                    .plumeFont(PlumeTypography.timestamp)
                    .foregroundStyle(palette.inkSecondary)
                    .lineLimit(1)
            }

            Spacer(minLength: PlumeMetrics.space2)

            if let feedbackText {
                Text(feedbackText)
                    .plumeFont(PlumeTypography.timestamp)
                    .foregroundStyle(palette.accentSuccess)
                    .lineLimit(1)
            }

            PlumeIconButton(
                systemImage: "xmark",
                size: 24,
                iconSize: 10.5,
                helpText: l("safety_ai.studio.close"),
                accessibilityLabelText: l("safety_ai.studio.close")
            ) { dismiss() }
        }
        .padding(.horizontal, PlumeMetrics.space4)
        .padding(.vertical, PlumeMetrics.space3)
    }

    private var tabBar: some View {
        HStack(spacing: PlumeMetrics.space2) {
            ForEach(AttachmentSafetyAiStudioTab.allCases) { tab in
                let isSelected = activeTab == tab
                Button { activeTab = tab } label: {
                    HStack(spacing: 5) {
                        Image(systemName: tab.sfSymbolName).font(.system(size: 11, weight: .semibold))
                        Text(l(tab.l10nKey)).plumeFont(PlumeTypography.caption).fontWeight(isSelected ? .semibold : .medium)
                    }
                    .foregroundStyle(isSelected ? palette.inkPrimary : palette.inkSecondary)
                    .padding(.horizontal, 11)
                    .padding(.vertical, 6)
                    .background(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm).fill(isSelected ? palette.surfaceCardElevated : Color.clear))
                    .overlay(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm).strokeBorder(isSelected ? palette.borderSubtle : Color.clear, lineWidth: 1))
                }
                .buttonStyle(.plain)
            }
            Spacer()
            if let report {
                let (fg, bg) = verdictColors(report.verdict)
                Text(l(report.verdict.l10nKey))
                    .plumeFont(PlumeTypography.timestamp)
                    .fontWeight(.semibold)
                    .foregroundStyle(fg)
                    .padding(.horizontal, 8)
                    .padding(.vertical, 3)
                    .background(Capsule().fill(bg))
            }
        }
        .padding(.horizontal, PlumeMetrics.space4)
        .padding(.vertical, 8)
        .background(palette.canvasList)
    }

    private var aiDisabledBanner: some View {
        HStack(spacing: 8) {
            Image(systemName: "cpu").font(.system(size: 11.5)).foregroundStyle(palette.accentWarning)
            Text(l("safety_ai.studio.ai_off_banner"))
                .plumeFont(PlumeTypography.timestamp)
                .foregroundStyle(palette.inkPrimary)
            Spacer(minLength: 8)
            Button(l("safety_ai.studio.open_ai_settings")) {
                store.selectedSettingsTab = .ai
                dismiss()
                openSettings()
            }
            .plumeFont(PlumeTypography.timestamp)
            .fontWeight(.semibold)
            .foregroundStyle(palette.accentPrimary)
            .buttonStyle(.plain)
        }
        .padding(.horizontal, PlumeMetrics.space4)
        .padding(.vertical, 7)
        .background(palette.accentWarningSoft)
    }

    @ViewBuilder
    private var contentArea: some View {
        if isGenerating && report == nil {
            VStack(spacing: PlumeMetrics.space3) {
                ProgressView().controlSize(.regular)
                Text(l("safety_ai.studio.loading"))
                    .plumeFont(PlumeTypography.callout)
                    .foregroundStyle(palette.inkSecondary)
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        } else if let report {
            switch activeTab {
            case .forensics: forensicsTab(report)
            case .verification: verificationTab(report)
            case .escalation: escalationTab(report)
            }
        }
    }

    // MARK: - Tab 1: Threat Forensics & macOS Checklist

    private func forensicsTab(_ report: AttachmentSafetyAiReport) -> some View {
        let (fg, bg) = verdictColors(report.verdict)
        let doneCount = report.safeHandlingChecklist.filter { checkedStepIds.contains($0.id) }.count

        return ScrollView {
            VStack(alignment: .leading, spacing: PlumeMetrics.space3) {
                VStack(alignment: .leading, spacing: 8) {
                    HStack(spacing: 8) {
                        HStack(spacing: 5) {
                            Image(systemName: report.verdict.sfSymbolName).font(.system(size: 12, weight: .semibold))
                            Text(l(report.verdict.l10nKey)).plumeFont(PlumeTypography.callout).fontWeight(.semibold)
                        }
                        .foregroundStyle(fg)
                        .padding(.horizontal, 10)
                        .padding(.vertical, 4)
                        .background(Capsule().fill(bg))

                        Text(lf("safety_ai.drawer.confidence", Int64(report.confidenceScore)))
                            .plumeFont(PlumeTypography.caption)
                            .fontWeight(.semibold)
                            .foregroundStyle(palette.inkSecondary)
                            .monospacedDigit()

                        Spacer()

                        Button(action: regenerateReport) {
                            HStack(spacing: 4) {
                                if isGenerating { ProgressView().controlSize(.small).scaleEffect(0.75) }
                                else { Image(systemName: "arrow.clockwise").font(.system(size: 10.5, weight: .semibold)) }
                                Text(l("safety_ai.drawer.rerun")).plumeFont(PlumeTypography.caption).fontWeight(.medium)
                            }
                        }
                        .buttonStyle(SettingsActionButtonStyle(variant: .secondary, compact: true))
                        .disabled(isGenerating)
                    }

                    Text(l("safety_ai.forensics.summary_heading"))
                        .plumeFont(PlumeTypography.sectionHeader)
                        .foregroundStyle(palette.inkTertiary)
                    Text(report.plainLanguageSummary)
                        .plumeFont(PlumeTypography.body)
                        .foregroundStyle(palette.inkPrimary)
                        .fixedSize(horizontal: false, vertical: true)
                }
                .padding(PlumeMetrics.space3)
                .background(PlumeMetrics.roundedShape(PlumeMetrics.radiusMd).fill(palette.surfaceCard))
                .overlay(PlumeMetrics.roundedShape(PlumeMetrics.radiusMd).strokeBorder(palette.borderSubtle, lineWidth: 1))

                VStack(alignment: .leading, spacing: 8) {
                    Text(l("safety_ai.forensics.offline_signals"))
                        .plumeFont(PlumeTypography.sectionHeader)
                        .foregroundStyle(palette.inkTertiary)

                    if safetyReport.findings.isEmpty {
                        Text(l("safety_ai.forensics.offline_clean"))
                            .plumeFont(PlumeTypography.caption)
                            .foregroundStyle(palette.accentSuccess)
                    } else {
                        AttachmentFlowLayout(horizontalSpacing: 6, verticalSpacing: 6) {
                            ForEach(safetyReport.findings) { finding in
                                HStack(spacing: 4) {
                                    Image(systemName: finding.level.systemImage).font(.system(size: 10, weight: .semibold))
                                    Text(finding.reason.localizedTitle(localeCode: localeCode))
                                        .plumeFont(PlumeTypography.timestamp).fontWeight(.semibold)
                                    if let detail = finding.detail {
                                        Text("(\(detail))").font(.system(size: 10.5, design: .monospaced))
                                    }
                                }
                                .foregroundStyle(finding.level == .highRisk ? palette.accentDanger : palette.accentWarning)
                                .padding(.horizontal, 8)
                                .padding(.vertical, 3.5)
                                .background(Capsule().fill(finding.level == .highRisk ? palette.accentDangerSoft : palette.accentWarningSoft))
                            }
                        }
                    }

                    Divider().overlay(palette.borderSubtle)

                    Text(l("safety_ai.forensics.vectors_heading"))
                        .plumeFont(PlumeTypography.sectionHeader)
                        .foregroundStyle(palette.inkTertiary)

                    if report.attackVectorBreakdown.isEmpty {
                        Text(l("safety_ai.forensics.vectors_empty")).plumeFont(PlumeTypography.caption).foregroundStyle(palette.inkSecondary)
                    } else {
                        ForEach(Array(report.attackVectorBreakdown.enumerated()), id: \.offset) { _, vector in
                            HStack(alignment: .top, spacing: 7) {
                                Image(systemName: "arrow.turn.down.right")
                                    .font(.system(size: 10.5, weight: .semibold))
                                    .foregroundStyle(fg)
                                    .padding(.top, 3)
                                Text(vector)
                                    .plumeFont(PlumeTypography.callout)
                                    .foregroundStyle(palette.inkPrimary)
                                    .fixedSize(horizontal: false, vertical: true)
                            }
                        }
                    }
                }
                .padding(PlumeMetrics.space3)
                .background(PlumeMetrics.roundedShape(PlumeMetrics.radiusMd).fill(palette.surfaceCard))
                .overlay(PlumeMetrics.roundedShape(PlumeMetrics.radiusMd).strokeBorder(palette.borderSubtle, lineWidth: 1))

                VStack(alignment: .leading, spacing: 8) {
                    HStack {
                        Text(l("safety_ai.forensics.checklist_heading"))
                            .plumeFont(PlumeTypography.sectionHeader)
                            .foregroundStyle(palette.inkTertiary)
                        Spacer()
                        Text(lf("safety_ai.forensics.checklist_progress", Int64(doneCount), Int64(report.safeHandlingChecklist.count)))
                            .plumeFont(PlumeTypography.timestamp)
                            .foregroundStyle(palette.inkSecondary)
                            .monospacedDigit()
                        if !checkedStepIds.isEmpty {
                            Button(l("safety_ai.forensics.reset_checks")) { checkedStepIds.removeAll() }
                                .plumeFont(PlumeTypography.timestamp)
                                .foregroundStyle(palette.accentPrimary)
                                .buttonStyle(.plain)
                        }
                    }

                    ForEach(report.safeHandlingChecklist) { step in
                        let checked = checkedStepIds.contains(step.id)
                        Toggle(isOn: Binding(
                            get: { checked },
                            set: { on in
                                if on { checkedStepIds.insert(step.id) } else { checkedStepIds.remove(step.id) }
                            }
                        )) {
                            VStack(alignment: .leading, spacing: 2) {
                                HStack(spacing: 6) {
                                    Text(step.title)
                                        .plumeFont(PlumeTypography.callout)
                                        .fontWeight(.semibold)
                                        .foregroundStyle(checked ? palette.inkTertiary : palette.inkPrimary)
                                        .strikethrough(checked)
                                    if step.isRecommended {
                                        Text(l("safety_ai.forensics.recommended_badge"))
                                            .font(.system(size: 10, weight: .semibold))
                                            .foregroundStyle(palette.accentAi)
                                            .padding(.horizontal, 6)
                                            .padding(.vertical, 1.5)
                                            .background(Capsule().fill(palette.accentAiSoft))
                                    }
                                }
                                Text(step.detail)
                                    .plumeFont(PlumeTypography.caption)
                                    .foregroundStyle(palette.inkSecondary)
                            }
                        }
                        .toggleStyle(.checkbox)
                        .padding(.vertical, 2)
                    }
                }
                .padding(PlumeMetrics.space3)
                .background(PlumeMetrics.roundedShape(PlumeMetrics.radiusMd).fill(palette.surfaceCard))
                .overlay(PlumeMetrics.roundedShape(PlumeMetrics.radiusMd).strokeBorder(palette.borderSubtle, lineWidth: 1))
            }
            .padding(PlumeMetrics.space4)
        }
    }

    // MARK: - Tab 2: Cross-Language Sender Verification

    private func verificationTab(_ report: AttachmentSafetyAiReport) -> some View {
        VStack(spacing: 0) {
            HStack(spacing: PlumeMetrics.space3) {
                HStack(spacing: 6) {
                    Text(l("safety_ai.verify.target_language"))
                        .plumeFont(PlumeTypography.caption)
                        .foregroundStyle(palette.inkSecondary)
                    Picker("", selection: $targetLanguage) {
                        ForEach(TranslationTargetLanguage.allCases) { lang in
                            Text(lang.nativeName).tag(lang)
                        }
                    }
                    .labelsHidden()
                    .controlSize(.small)
                    .frame(width: 112)
                }

                HStack(spacing: 2) {
                    ForEach(AttachmentVerificationTone.allCases) { option in
                        let selected = tone == option
                        Button { tone = option } label: {
                            Text(l(option.l10nKey))
                                .plumeFont(PlumeTypography.timestamp)
                                .fontWeight(selected ? .semibold : .medium)
                                .foregroundStyle(selected ? palette.inkPrimary : palette.inkSecondary)
                                .padding(.horizontal, 9)
                                .padding(.vertical, 4.5)
                                .background(PlumeMetrics.roundedShape(PlumeMetrics.radiusXs + 1).fill(selected ? palette.surfaceCardElevated : Color.clear))
                        }
                        .buttonStyle(.plain)
                        .help(l(option.descriptionL10nKey))
                    }
                }
                .padding(2)
                .background(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm).fill(palette.surfaceSubtle))
                .overlay(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm).strokeBorder(palette.borderSubtle, lineWidth: 1))

                Spacer()

                Button(action: regenerateReport) {
                    HStack(spacing: 5) {
                        if isGenerating { ProgressView().controlSize(.small).scaleEffect(0.75) }
                        else { Image(systemName: "sparkles").font(.system(size: 11, weight: .semibold)) }
                        Text(l(isGenerating ? "safety_ai.verify.regenerating" : "safety_ai.verify.regenerate"))
                    }
                }
                .buttonStyle(SettingsActionButtonStyle(variant: .secondary, compact: true))
                .disabled(isGenerating)
            }
            .padding(.horizontal, PlumeMetrics.space4)
            .padding(.vertical, 10)
            .background(palette.canvasList)

            Divider().overlay(palette.borderSubtle)

            HStack(alignment: .top, spacing: PlumeMetrics.space3) {
                VStack(alignment: .leading, spacing: 8) {
                    Text(lf("safety_ai.verify.target_draft_heading", targetLanguage.nativeName))
                        .plumeFont(PlumeTypography.callout)
                        .fontWeight(.semibold)
                        .foregroundStyle(palette.inkPrimary)

                    Text("\(l("safety_ai.verify.recipient_label")): \(item.senderAddr)")
                        .font(.system(size: 11, design: .monospaced))
                        .foregroundStyle(palette.inkSecondary)
                        .lineLimit(1)

                    TextField(l("safety_ai.verify.subject_label"), text: $editableVerifySubject)
                        .textFieldStyle(.plain)
                        .plumeFont(PlumeTypography.caption)
                        .fontWeight(.medium)
                        .padding(.horizontal, 8)
                        .padding(.vertical, 6)
                        .background(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm).fill(palette.canvasDetail))
                        .overlay(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm).strokeBorder(palette.borderSubtle, lineWidth: 1))

                    TextEditor(text: $editableVerifyBody)
                        .font(.system(size: 12.5))
                        .scrollContentBackground(.hidden)
                        .padding(6)
                        .frame(maxWidth: .infinity, maxHeight: .infinity)
                        .background(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm).fill(palette.canvasDetail))
                        .overlay(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm).strokeBorder(palette.borderSubtle, lineWidth: 1))
                }
                .padding(PlumeMetrics.space3)
                .background(PlumeMetrics.roundedShape(PlumeMetrics.radiusMd).fill(palette.surfaceCard))
                .overlay(PlumeMetrics.roundedShape(PlumeMetrics.radiusMd).strokeBorder(palette.borderSubtle, lineWidth: 1))

                VStack(alignment: .leading, spacing: 8) {
                    HStack(spacing: 5) {
                        Image(systemName: "character.book.closed").font(.system(size: 11.5, weight: .semibold)).foregroundStyle(palette.accentPrimary)
                        Text(lf("safety_ai.verify.back_translation_heading", nativeLanguage.nativeName))
                            .plumeFont(PlumeTypography.callout)
                            .fontWeight(.semibold)
                            .foregroundStyle(palette.inkPrimary)
                    }
                    Text(l("safety_ai.verify.back_translation_hint"))
                        .plumeFont(PlumeTypography.timestamp)
                        .foregroundStyle(palette.inkTertiary)

                    ScrollView {
                        Text(report.senderVerificationDraft.backTranslation)
                            .plumeFont(PlumeTypography.body)
                            .foregroundStyle(palette.inkSecondary)
                            .textSelection(.enabled)
                            .frame(maxWidth: .infinity, alignment: .leading)
                    }
                    .padding(8)
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                    .background(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm).fill(palette.surfaceSubtle))
                    .overlay(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm).strokeBorder(palette.borderSubtle, lineWidth: 1))
                }
                .padding(PlumeMetrics.space3)
                .background(PlumeMetrics.roundedShape(PlumeMetrics.radiusMd).fill(palette.surfaceCard))
                .overlay(PlumeMetrics.roundedShape(PlumeMetrics.radiusMd).strokeBorder(palette.borderSubtle, lineWidth: 1))
            }
            .padding(PlumeMetrics.space4)
            .onChange(of: targetLanguage) { _, _ in regenerateReport() }
            .onChange(of: tone) { _, _ in regenerateReport() }

            Divider().overlay(palette.borderSubtle)

            HStack {
                Button(l("safety_ai.verify.copy_reply")) {
                    copyToPasteboard("\(editableVerifySubject)\n\n\(editableVerifyBody)", feedbackKey: "safety_ai.verify.copied_feedback")
                }
                .buttonStyle(SettingsActionButtonStyle(variant: .secondary, compact: true))

                Spacer()

                Button {
                    onOpenCompose(item.senderAddr, editableVerifySubject, editableVerifyBody, targetLanguage)
                    dismiss()
                    store.showActionToast(l("safety_ai.verify.compose_toast"))
                } label: {
                    HStack(spacing: 5) {
                        Image(systemName: "square.and.pencil").font(.system(size: 11, weight: .semibold))
                        Text(l("safety_ai.verify.open_compose"))
                    }
                }
                .buttonStyle(SettingsActionButtonStyle(variant: .primary, compact: true))
            }
            .padding(.horizontal, PlumeMetrics.space4)
            .padding(.vertical, 10)
            .background(palette.canvasList)
        }
    }

    // MARK: - Tab 3: IT Security Escalation

    private func escalationTab(_ report: AttachmentSafetyAiReport) -> some View {
        let markdown = AttachmentSafetyAiEngine.formatMarkdownReport(
            item: item,
            safetyReport: safetyReport,
            aiReport: report,
            localeCode: localeCode
        )
        return VStack(spacing: 0) {
            ScrollView {
                VStack(alignment: .leading, spacing: PlumeMetrics.space3) {
                    VStack(alignment: .leading, spacing: 6) {
                        Text(l("safety_ai.escalation.heading"))
                            .plumeFont(PlumeTypography.callout)
                            .fontWeight(.semibold)
                            .foregroundStyle(palette.inkPrimary)
                        Text(l("safety_ai.escalation.hint"))
                            .plumeFont(PlumeTypography.timestamp)
                            .foregroundStyle(palette.inkSecondary)

                        Text(l("safety_ai.escalation.subject_label"))
                            .plumeFont(PlumeTypography.timestamp)
                            .foregroundStyle(palette.inkTertiary)
                        TextField("", text: $editableEscalationSubject)
                            .textFieldStyle(.plain)
                            .plumeFont(PlumeTypography.caption)
                            .fontWeight(.medium)
                            .padding(.horizontal, 8)
                            .padding(.vertical, 6)
                            .background(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm).fill(palette.canvasDetail))
                            .overlay(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm).strokeBorder(palette.borderSubtle, lineWidth: 1))

                        Text(l("safety_ai.escalation.body_label"))
                            .plumeFont(PlumeTypography.timestamp)
                            .foregroundStyle(palette.inkTertiary)
                        TextEditor(text: $editableEscalationBody)
                            .font(.system(size: 12))
                            .scrollContentBackground(.hidden)
                            .padding(6)
                            .frame(minHeight: 150)
                            .background(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm).fill(palette.canvasDetail))
                            .overlay(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm).strokeBorder(palette.borderSubtle, lineWidth: 1))
                    }
                    .padding(PlumeMetrics.space3)
                    .background(PlumeMetrics.roundedShape(PlumeMetrics.radiusMd).fill(palette.surfaceCard))
                    .overlay(PlumeMetrics.roundedShape(PlumeMetrics.radiusMd).strokeBorder(palette.borderSubtle, lineWidth: 1))

                    VStack(alignment: .leading, spacing: 6) {
                        Text(l("safety_ai.escalation.markdown_preview"))
                            .plumeFont(PlumeTypography.sectionHeader)
                            .foregroundStyle(palette.inkTertiary)
                        Text(markdown)
                            .font(.system(size: 11, design: .monospaced))
                            .foregroundStyle(palette.inkSecondary)
                            .textSelection(.enabled)
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .padding(8)
                            .background(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm).fill(palette.surfaceSubtle))
                    }
                    .padding(PlumeMetrics.space3)
                    .background(PlumeMetrics.roundedShape(PlumeMetrics.radiusMd).fill(palette.surfaceCard))
                    .overlay(PlumeMetrics.roundedShape(PlumeMetrics.radiusMd).strokeBorder(palette.borderSubtle, lineWidth: 1))
                }
                .padding(PlumeMetrics.space4)
            }

            Divider().overlay(palette.borderSubtle)

            HStack {
                Button(l("safety_ai.escalation.copy_markdown")) {
                    copyToPasteboard(markdown, feedbackKey: "safety_ai.escalation.copied_markdown")
                }
                .buttonStyle(SettingsActionButtonStyle(variant: .secondary, compact: true))

                Spacer()

                Button {
                    onOpenCompose("", editableEscalationSubject, editableEscalationBody, nativeLanguage)
                    dismiss()
                    store.showActionToast(l("safety_ai.escalation.compose_toast"))
                } label: {
                    HStack(spacing: 5) {
                        Image(systemName: "envelope.badge.shield.half.filled").font(.system(size: 11, weight: .semibold))
                        Text(l("safety_ai.escalation.open_compose"))
                    }
                }
                .buttonStyle(SettingsActionButtonStyle(variant: .primary, compact: true))
            }
            .padding(.horizontal, PlumeMetrics.space4)
            .padding(.vertical, 10)
            .background(palette.canvasList)
        }
    }

    // MARK: - Orchestration & Helpers

    private func regenerateReport() {
        generationTask?.cancel()
        isGenerating = true
        feedbackText = nil

        let capturedClient = store.client
        let capturedLocale = localeCode
        let capturedDemo = isDemoActive
        let capturedAi = isAiLive
        let extractedPreview = store.attachmentContentRecord(for: item.id)?.extractedText
        let input = AttachmentSafetyAiInput(
            item: item,
            safetyReport: safetyReport,
            extractedTextPreview: extractedPreview,
            targetLanguage: targetLanguage,
            verificationTone: tone
        )

        generationTask = Task { @MainActor in
            let generated = await AttachmentSafetyAiEngine.analyzeSafety(
                input: input,
                localeCode: capturedLocale,
                completeText: { system, prompt, scenario, outputLanguage, responseFormat in
                    try await capturedClient.aiCompleteText(
                        system: system,
                        prompt: prompt,
                        scenario: scenario,
                        outputLanguage: outputLanguage,
                        responseFormat: responseFormat
                    )
                },
                isDemo: capturedDemo,
                aiEnabled: capturedAi
            )
            guard !Task.isCancelled else { return }
            isGenerating = false
            report = generated
            editableVerifySubject = generated.senderVerificationDraft.subject
            editableVerifyBody = generated.senderVerificationDraft.targetBody
            editableEscalationSubject = generated.itEscalationSubject
            editableEscalationBody = generated.itEscalationBody
            onReportGenerated(generated)
        }
    }

    private func copyToPasteboard(_ text: String, feedbackKey: String) {
        NSPasteboard.general.clearContents()
        NSPasteboard.general.setString(text, forType: .string)
        feedbackText = l(feedbackKey)
    }

    private func verdictColors(_ verdict: AttachmentForensicVerdict) -> (Color, Color) {
        switch verdict.semanticTone {
        case .success: (palette.accentSuccess, palette.accentSuccessSoft)
        case .primary: (palette.accentPrimary, palette.accentPrimarySoft)
        case .warning: (palette.accentWarning, palette.accentWarningSoft)
        case .danger: (palette.accentDanger, palette.accentDangerSoft)
        }
    }

    private func l(_ key: String) -> String { AttachmentSafetyAiL10n.string(key, localeCode: localeCode) }
    private func lf(_ key: String, _ args: CVarArg...) -> String {
        String(format: AttachmentSafetyAiL10n.string(key, localeCode: localeCode), locale: Locale(identifier: localeCode), arguments: args)
    }
}
