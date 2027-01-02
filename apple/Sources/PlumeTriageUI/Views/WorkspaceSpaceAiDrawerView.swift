import PlumeAppCore
import PlumeModels
import PlumeTriageKit
import SwiftUI

/// Collapsible inline Cross-Space AI Hygiene Radar banner rendered inside `WorkspaceSpaceStudioSheetView`.
/// Surfaces Hygiene Score, unassigned/mix/policy gaps, and 1-click quick-fix actions.
package struct WorkspaceSpaceAiDrawerView: View {
    package let report: WorkspaceSpaceAuditReport
    package let localeCode: String
    package let onApplyFix: (WorkspaceSpaceAuditFinding) -> Void
    package let onOpenArchitect: () -> Void
    package let onCollapse: () -> Void

    @Environment(\.plumePalette) private var palette

    package init(
        report: WorkspaceSpaceAuditReport,
        localeCode: String,
        onApplyFix: @escaping (WorkspaceSpaceAuditFinding) -> Void,
        onOpenArchitect: @escaping () -> Void,
        onCollapse: @escaping () -> Void
    ) {
        self.report = report
        self.localeCode = localeCode
        self.onApplyFix = onApplyFix
        self.onOpenArchitect = onOpenArchitect
        self.onCollapse = onCollapse
    }

    private func l(_ key: String) -> String {
        WorkspaceSpaceAiL10n.string(key, localeCode: localeCode)
    }

    private var scoreTint: Color {
        if report.hygieneScore >= 85 { return palette.accentSuccess }
        if report.hygieneScore >= 60 { return palette.accentWarning }
        return palette.accentDanger
    }

    private var scoreSoft: Color {
        if report.hygieneScore >= 85 { return palette.accentSuccessSoft }
        if report.hygieneScore >= 60 { return palette.accentWarningSoft }
        return palette.accentDangerSoft
    }

    package var body: some View {
        VStack(alignment: .leading, spacing: PlumeMetrics.space2) {
            HStack(spacing: PlumeMetrics.space2) {
                Image(systemName: "sparkles")
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundStyle(palette.accentAi)
                Text(l("spaces_ai.drawer.eyebrow"))
                    .plumeFont(PlumeTypography.callout).fontWeight(.semibold).foregroundStyle(palette.inkPrimary)
                pill(WorkspaceSpaceAiL10n.format("spaces_ai.drawer.score_badge", localeCode: localeCode, Int64(report.hygieneScore)), fg: scoreTint, bg: scoreSoft)

                if report.unassignedCount > 0 {
                    pill(WorkspaceSpaceAiL10n.format("spaces_ai.drawer.unassigned_pill", localeCode: localeCode, Int64(report.unassignedCount)), fg: palette.accentDanger, bg: palette.accentDangerSoft)
                }
                if report.mixRiskCount > 0 {
                    pill(WorkspaceSpaceAiL10n.format("spaces_ai.drawer.mix_pill", localeCode: localeCode, Int64(report.mixRiskCount)), fg: palette.accentWarning, bg: palette.accentWarningSoft)
                }
                if report.missingPolicyCount > 0 {
                    pill(WorkspaceSpaceAiL10n.format("spaces_ai.drawer.policy_gap_pill", localeCode: localeCode, Int64(report.missingPolicyCount)), fg: palette.accentAi, bg: palette.accentAiSoft)
                }
                if report.findings.isEmpty {
                    pill(l("spaces_ai.drawer.healthy_pill"), fg: palette.accentSuccess, bg: palette.accentSuccessSoft)
                }

                Spacer(minLength: PlumeMetrics.space2)

                Button { onOpenArchitect() } label: {
                    Label(l("spaces_ai.drawer.open_studio"), systemImage: "wand.and.stars").plumeFont(PlumeTypography.caption)
                }
                .buttonStyle(SettingsActionButtonStyle(variant: .primary, compact: true))
                .focusEffectDisabled()

                PlumeIconButton(systemImage: "chevron.up", size: 22, iconSize: 10, helpText: l("spaces_ai.drawer.collapse"), action: onCollapse)
            }

            if report.findings.isEmpty {
                Text(l("spaces_ai.drawer.no_findings"))
                    .plumeFont(PlumeTypography.caption).foregroundStyle(palette.inkSecondary)
                    .fixedSize(horizontal: false, vertical: true)
            } else {
                VStack(spacing: 5) {
                    ForEach(Array(report.findings.prefix(3))) { findingRow($0) }
                }
            }
        }
        .padding(.horizontal, PlumeMetrics.space4)
        .padding(.vertical, PlumeMetrics.space2 + 2)
        .background(palette.accentAiSoft.opacity(palette.isDark ? 0.25 : 0.36))
        .overlay(alignment: .bottom) { Rectangle().fill(palette.borderSubtle).frame(height: 1) }
    }

    private func findingRow(_ finding: WorkspaceSpaceAuditFinding) -> some View {
        let tint: Color = switch finding.severity {
        case .high: palette.accentDanger
        case .medium: palette.accentWarning
        case .info: palette.accentAi
        }
        return HStack(spacing: PlumeMetrics.space2) {
            Image(systemName: finding.kind.systemImage)
                .font(.system(size: 11, weight: .semibold)).foregroundStyle(tint).frame(width: 16)
            VStack(alignment: .leading, spacing: 1) {
                Text(finding.title).plumeFont(PlumeTypography.caption).fontWeight(.semibold).foregroundStyle(palette.inkPrimary).lineLimit(1)
                Text(finding.detail).plumeFont(PlumeTypography.timestamp).foregroundStyle(palette.inkSecondary).lineLimit(1)
            }
            Spacer(minLength: PlumeMetrics.space2)
            Button(finding.recommendedActionLabel) { onApplyFix(finding) }
                .buttonStyle(SettingsActionButtonStyle(variant: .secondary, compact: true))
                .focusEffectDisabled()
                .fixedSize(horizontal: true, vertical: false)
        }
        .padding(.horizontal, 9).padding(.vertical, 5)
        .background(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm).fill(palette.surfaceCard))
        .overlay(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm).strokeBorder(palette.borderSubtle, lineWidth: 1))
    }

    private func pill(_ text: String, fg: Color, bg: Color) -> some View {
        Text(text).font(.system(size: 10, weight: .semibold)).foregroundStyle(fg)
            .padding(.horizontal, 6.5).padding(.vertical, 2)
            .background(Capsule().fill(bg)).fixedSize(horizontal: true, vertical: false)
    }
}

/// Inline Cross-Language Policy & Bilingual Identity card rendered inside the selected space's
/// editor column in `WorkspaceSpaceStudioSheetView`.
package struct WorkspaceSpacePolicyInlineCardView: View {
    package let space: WorkspaceSpace
    package let accounts: [AccountInfo]
    package let policy: WorkspaceSpaceLanguagePolicy?
    package let localeCode: String
    package let onUpsertPolicy: (WorkspaceSpaceLanguagePolicy) -> Void

    @Environment(\.plumePalette) private var palette

    package init(
        space: WorkspaceSpace,
        accounts: [AccountInfo],
        policy: WorkspaceSpaceLanguagePolicy?,
        localeCode: String,
        onUpsertPolicy: @escaping (WorkspaceSpaceLanguagePolicy) -> Void
    ) {
        self.space = space
        self.accounts = accounts
        self.policy = policy
        self.localeCode = localeCode
        self.onUpsertPolicy = onUpsertPolicy
    }

    private func l(_ key: String) -> String { WorkspaceSpaceAiL10n.string(key, localeCode: localeCode) }

    private var activeDraft: WorkspaceSpaceLanguagePolicy {
        policy ?? WorkspaceSpaceAiEngine.recommendedDefaultPolicy(for: space, accounts: accounts, localeCode: localeCode)
    }

    package var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 6) {
                Text(l("spaces_ai.policy.section_title")).plumeFont(PlumeTypography.sectionHeader).foregroundStyle(palette.inkSecondary)
                Text(l(policy != nil ? "spaces_ai.policy.badge_configured" : "spaces_ai.policy.badge_missing"))
                    .font(.system(size: 9.5, weight: .semibold))
                    .foregroundStyle(policy != nil ? palette.accentSuccess : palette.accentWarning)
                    .padding(.horizontal, 6).padding(.vertical, 2)
                    .background(Capsule().fill(policy != nil ? palette.accentSuccessSoft : palette.accentWarningSoft))
                Spacer()
                if policy == nil {
                    Button { onUpsertPolicy(activeDraft) } label: {
                        Label(l("spaces_ai.policy.apply_recommended"), systemImage: "sparkles").plumeFont(PlumeTypography.caption)
                    }
                    .buttonStyle(SettingsActionButtonStyle(variant: .secondary, compact: true))
                    .focusEffectDisabled()
                }
            }

            PlumeGlassCard(
                cornerRadius: PlumeMetrics.radiusMd,
                padding: EdgeInsets(top: PlumeMetrics.space3, leading: PlumeMetrics.space4, bottom: PlumeMetrics.space3, trailing: PlumeMetrics.space4),
                elevation: .card
            ) {
                VStack(alignment: .leading, spacing: PlumeMetrics.space2 + 2) {
                    policyPickerRow(label: l("spaces_ai.policy.field_target_lang")) {
                        Picker("", selection: Binding(
                            get: { activeDraft.defaultTargetLanguage },
                            set: { var u = activeDraft; u.defaultTargetLanguage = $0; onUpsertPolicy(u) }
                        )) {
                            ForEach(WorkspaceSpaceLanguagePolicy.supportedTargetLanguageCodes, id: \.self) { code in
                                Text(WorkspaceSpaceAiL10n.languageDisplayName(code: code, localeCode: localeCode)).tag(code)
                            }
                        }
                    }
                    SettingsRowDivider()
                    policyPickerRow(label: l("spaces_ai.policy.field_reply_tone")) {
                        Picker("", selection: Binding(
                            get: { activeDraft.preferredReplyTone },
                            set: { var u = activeDraft; u.preferredReplyTone = $0; onUpsertPolicy(u) }
                        )) {
                            ForEach(WorkspaceSpaceReplyTone.allCases) { Text($0.localizedTitle(localeCode: localeCode)).tag($0) }
                        }
                    }
                    SettingsRowDivider()
                    policyPickerRow(label: l("spaces_ai.policy.field_glossary")) {
                        Picker("", selection: Binding(
                            get: { activeDraft.glossaryDomainTag },
                            set: { var u = activeDraft; u.glossaryDomainTag = $0; onUpsertPolicy(u) }
                        )) {
                            ForEach(WorkspaceSpaceLanguagePolicy.curatedGlossaryTags, id: \.self) { tag in
                                Text(WorkspaceSpaceAiL10n.glossaryTagDisplayName(tag, localeCode: localeCode)).tag(tag)
                            }
                        }
                    }
                    SettingsRowDivider()
                    Toggle(isOn: Binding(
                        get: { activeDraft.autoTranslateListPreviews },
                        set: { var u = activeDraft; u.autoTranslateListPreviews = $0; onUpsertPolicy(u) }
                    )) {
                        VStack(alignment: .leading, spacing: 2) {
                            Text(l("spaces_ai.policy.field_auto_preview")).plumeFont(PlumeTypography.callout).foregroundStyle(palette.inkPrimary)
                            Text(l("spaces_ai.policy.field_auto_preview_desc")).plumeFont(PlumeTypography.caption).foregroundStyle(palette.inkSecondary).fixedSize(horizontal: false, vertical: true)
                        }
                    }
                    .toggleStyle(.switch)
                    SettingsRowDivider()
                    HStack(spacing: PlumeMetrics.space2) {
                        bilingualField(
                            title: l("spaces_ai.policy.field_bilingual_en"),
                            placeholder: l("spaces_ai.policy.field_bilingual_placeholder_en"),
                            text: Binding(get: { activeDraft.bilingualNameEn }, set: { var u = activeDraft; u.bilingualNameEn = $0; onUpsertPolicy(u) })
                        )
                        bilingualField(
                            title: l("spaces_ai.policy.field_bilingual_zh"),
                            placeholder: l("spaces_ai.policy.field_bilingual_placeholder_zh"),
                            text: Binding(get: { activeDraft.bilingualNameZh }, set: { var u = activeDraft; u.bilingualNameZh = $0; onUpsertPolicy(u) })
                        )
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            }
        }
    }

    private func policyPickerRow<Content: View>(label: String, @ViewBuilder picker: () -> Content) -> some View {
        HStack(spacing: PlumeMetrics.space3) {
            Text(label).plumeFont(PlumeTypography.callout).foregroundStyle(palette.inkSecondary).frame(width: 148, alignment: .leading)
            picker().labelsHidden().pickerStyle(.menu).controlSize(.small).frame(maxWidth: .infinity, alignment: .leading)
        }
    }

    private func bilingualField(title: String, placeholder: String, text: Binding<String>) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(title).plumeFont(PlumeTypography.timestamp).foregroundStyle(palette.inkTertiary)
            TextField(placeholder, text: text)
                .textFieldStyle(.plain).plumeFont(PlumeTypography.callout)
                .padding(.horizontal, 8).padding(.vertical, 5)
                .background(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm).fill(palette.surfaceSubtle))
                .overlay(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm).strokeBorder(palette.borderSubtle, lineWidth: 1))
        }
    }
}

/// Pure presentation view for Tab 2 ("Audit & Handover Brief") inside `WorkspaceSpaceAiArchitectSheetView`.
package struct WorkspaceSpaceBriefWorkbenchView: View {
    package let auditReport: WorkspaceSpaceAuditReport
    package let handoverBrief: WorkspaceSpaceHandoverBrief?
    package let briefStreamingPreview: String
    package let isGeneratingBrief: Bool
    package let copiedBriefToast: Bool
    package let localeCode: String
    @Binding package var briefLanguage: TranslationTargetLanguage
    @Binding package var showBriefThinking: Bool
    package let onApplyAuditFix: (WorkspaceSpaceAuditFinding) -> Void
    package let onGenerateBrief: () -> Void
    package let onCopyBrief: (WorkspaceSpaceHandoverBrief) -> Void

    @Environment(\.plumePalette) private var palette

    package init(
        auditReport: WorkspaceSpaceAuditReport,
        handoverBrief: WorkspaceSpaceHandoverBrief?,
        briefStreamingPreview: String,
        isGeneratingBrief: Bool,
        copiedBriefToast: Bool,
        localeCode: String,
        briefLanguage: Binding<TranslationTargetLanguage>,
        showBriefThinking: Binding<Bool>,
        onApplyAuditFix: @escaping (WorkspaceSpaceAuditFinding) -> Void,
        onGenerateBrief: @escaping () -> Void,
        onCopyBrief: @escaping (WorkspaceSpaceHandoverBrief) -> Void
    ) {
        self.auditReport = auditReport
        self.handoverBrief = handoverBrief
        self.briefStreamingPreview = briefStreamingPreview
        self.isGeneratingBrief = isGeneratingBrief
        self.copiedBriefToast = copiedBriefToast
        self.localeCode = localeCode
        self._briefLanguage = briefLanguage
        self._showBriefThinking = showBriefThinking
        self.onApplyAuditFix = onApplyAuditFix
        self.onGenerateBrief = onGenerateBrief
        self.onCopyBrief = onCopyBrief
    }

    private func l(_ key: String) -> String { WorkspaceSpaceAiL10n.string(key, localeCode: localeCode) }

    package var body: some View {
        let shape = PlumeMetrics.roundedShape(PlumeMetrics.radiusMd)
        ScrollView {
            VStack(alignment: .leading, spacing: PlumeMetrics.space4) {
                VStack(alignment: .leading, spacing: PlumeMetrics.space2) {
                    HStack(spacing: PlumeMetrics.space2) {
                        Text(l("spaces_ai.brief.audit_header")).plumeFont(PlumeTypography.sectionHeader).foregroundStyle(palette.inkSecondary)
                        pillBadge(
                            WorkspaceSpaceAiL10n.format("spaces_ai.drawer.score_badge", localeCode: localeCode, Int64(auditReport.hygieneScore)),
                            fg: auditReport.hygieneScore >= 85 ? palette.accentSuccess : palette.accentWarning,
                            bg: auditReport.hygieneScore >= 85 ? palette.accentSuccessSoft : palette.accentWarningSoft
                        )
                        Spacer()
                    }
                    Text(auditReport.summaryText).plumeFont(PlumeTypography.caption).foregroundStyle(palette.inkSecondary)
                    if auditReport.findings.isEmpty {
                        Text(l("spaces_ai.brief.checklist_empty"))
                            .plumeFont(PlumeTypography.callout).foregroundStyle(palette.accentSuccess)
                            .padding(PlumeMetrics.space3).frame(maxWidth: .infinity, alignment: .leading)
                            .background(shape.fill(palette.accentSuccessSoft.opacity(0.6)))
                    } else {
                        VStack(spacing: 6) {
                            ForEach(auditReport.findings) { finding in
                                HStack(spacing: PlumeMetrics.space2) {
                                    Image(systemName: finding.kind.systemImage)
                                        .font(.system(size: 12, weight: .semibold))
                                        .foregroundStyle(finding.severity == .high ? palette.accentDanger : palette.accentWarning)
                                    VStack(alignment: .leading, spacing: 2) {
                                        Text(finding.title).plumeFont(PlumeTypography.callout).fontWeight(.semibold).foregroundStyle(palette.inkPrimary)
                                        Text(finding.detail).plumeFont(PlumeTypography.caption).foregroundStyle(palette.inkSecondary)
                                    }
                                    Spacer()
                                    Button(finding.recommendedActionLabel) { onApplyAuditFix(finding) }
                                        .buttonStyle(SettingsActionButtonStyle(variant: .secondary, compact: true)).focusEffectDisabled()
                                }
                                .padding(10)
                                .background(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm).fill(palette.surfaceCard))
                                .overlay(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm).strokeBorder(palette.borderSubtle, lineWidth: 1))
                            }
                        }
                    }
                }

                VStack(alignment: .leading, spacing: PlumeMetrics.space2) {
                    HStack(spacing: PlumeMetrics.space2) {
                        Text(l("spaces_ai.brief.handbook_header")).plumeFont(PlumeTypography.sectionHeader).foregroundStyle(palette.inkSecondary)
                        if let brief = handoverBrief {
                            pillBadge(
                                WorkspaceSpaceAiL10n.format("spaces_ai.brief.verified_badge", localeCode: localeCode, Int64(brief.verifiedSpaceCount), Int64(brief.verifiedAccountCount)),
                                fg: palette.accentSuccess, bg: palette.accentSuccessSoft
                            )
                        }
                        Spacer()
                        Picker("", selection: $briefLanguage) {
                            ForEach(TranslationTargetLanguage.allCases) { Text($0.nativeName).tag($0) }
                        }
                        .labelsHidden().pickerStyle(.menu).controlSize(.small)

                        Button(action: onGenerateBrief) {
                            Label(l(isGeneratingBrief ? "spaces_ai.brief.generating" : "spaces_ai.brief.generate_btn"), systemImage: "arrow.clockwise")
                                .plumeFont(PlumeTypography.caption)
                        }
                        .buttonStyle(SettingsActionButtonStyle(variant: .secondary, compact: true))
                        .disabled(isGeneratingBrief).focusEffectDisabled()

                        if let brief = handoverBrief {
                            Button { onCopyBrief(brief) } label: {
                                Label(copiedBriefToast ? l("spaces_ai.brief.copied_toast") : l("spaces_ai.brief.copy_md"),
                                      systemImage: copiedBriefToast ? "checkmark.circle.fill" : "doc.on.doc")
                                    .plumeFont(PlumeTypography.caption)
                            }
                            .buttonStyle(SettingsActionButtonStyle(variant: .primary, compact: true)).focusEffectDisabled()
                        }
                    }

                    if isGeneratingBrief {
                        VStack(alignment: .leading, spacing: 6) {
                            HStack(spacing: 6) {
                                ProgressView().controlSize(.mini)
                                Text(l("spaces_ai.brief.generating")).plumeFont(PlumeTypography.caption).fontWeight(.semibold).foregroundStyle(palette.accentAi)
                            }
                            if !briefStreamingPreview.isEmpty {
                                Text(briefStreamingPreview).font(.system(size: 11, design: .monospaced)).foregroundStyle(palette.inkSecondary).lineLimit(5)
                            }
                        }
                        .padding(PlumeMetrics.space2 + 2)
                        .background(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm).fill(palette.accentAiSoft.opacity(0.5)))
                    }

                    if let brief = handoverBrief {
                        HStack(alignment: .top, spacing: PlumeMetrics.space3) {
                            briefColumn(title: l("spaces_ai.brief.primary_col"), markdown: brief.briefTargetMarkdown)
                            briefColumn(title: l("spaces_ai.brief.back_col"), markdown: brief.briefBackTranslationMarkdown)
                        }
                        .padding(PlumeMetrics.space3)
                        .background(shape.fill(palette.surfaceCard))
                        .overlay(shape.strokeBorder(palette.borderSubtle, lineWidth: 1))

                        if let trace = brief.reasoningTrace, !trace.isEmpty {
                            DisclosureGroup(isExpanded: $showBriefThinking) {
                                Text(trace).font(.system(size: 11, design: .monospaced)).foregroundStyle(palette.inkSecondary).textSelection(.enabled).frame(maxWidth: .infinity, alignment: .leading).padding(.top, 4)
                            } label: {
                                Label(l("spaces_ai.arch.thinking_toggle"), systemImage: "brain.head.profile").plumeFont(PlumeTypography.caption).foregroundStyle(palette.inkSecondary)
                            }
                            .padding(PlumeMetrics.space2 + 2)
                            .background(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm).fill(palette.surfaceSubtle))
                        }
                    }
                }
            }
            .padding(PlumeMetrics.space4)
        }
    }

    private func briefColumn(title: String, markdown: String) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(title).plumeFont(PlumeTypography.timestamp).fontWeight(.semibold).foregroundStyle(palette.inkTertiary)
            Text(markdown).font(.system(size: 11.5, design: .monospaced)).foregroundStyle(palette.inkPrimary)
                .textSelection(.enabled).frame(maxWidth: .infinity, alignment: .leading).fixedSize(horizontal: false, vertical: true)
        }
        .padding(PlumeMetrics.space2 + 2)
        .background(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm).fill(palette.surfaceSubtle))
    }

    private func pillBadge(_ text: String, fg: Color, bg: Color) -> some View {
        Text(text).font(.system(size: 10, weight: .semibold)).foregroundStyle(fg)
            .padding(.horizontal, 7).padding(.vertical, 2).background(Capsule().fill(bg)).fixedSize(horizontal: true, vertical: false)
    }
}
