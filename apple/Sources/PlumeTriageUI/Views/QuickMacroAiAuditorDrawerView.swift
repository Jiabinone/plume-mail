import PlumeAppCore
import PlumeModels
import PlumeTriageKit
import SwiftUI

package struct QuickMacroAiAuditorDrawerView: View {
    package let localeCode: String
    package let isDemoActive: Bool
    package let isAiEnabled: Bool
    @Binding package var targetLanguage: TranslationTargetLanguage
    @Binding package var showSecondarySummary: Bool
    package let report: QuickMacroAuditReport?
    package let isLoading: Bool
    package let errorMessage: String?
    package let copiedPlaybook: Bool
    package let onRefresh: () -> Void
    package let onCollapse: () -> Void
    package let onApplyAutoFix: (QuickMacroAutoFixPatch) -> Void
    package let onApplySuggestedName: (String) -> Void
    package let onCopyPlaybook: () -> Void
    package let onOpenAiSettings: () -> Void

    @Environment(\.plumePalette) private var palette

    private func t(_ key: String) -> String {
        QuickMacroAiL10n.string(key, localeCode: localeCode)
    }

    private func tf(_ key: String, _ args: CVarArg...) -> String {
        String(format: t(key), locale: Locale(identifier: localeCode), arguments: args)
    }

    package var body: some View {
        VStack(alignment: .leading, spacing: PlumeMetrics.space2) {
            drawerHeaderBar

            if isLoading && report == nil {
                HStack(spacing: PlumeMetrics.space2) {
                    ProgressView().controlSize(.small)
                    Text(t("macro_ai.drawer.loading"))
                        .plumeFont(PlumeTypography.caption)
                        .foregroundStyle(palette.inkSecondary)
                }
                .padding(.vertical, 6)
            } else if let report {
                ScrollView {
                    VStack(alignment: .leading, spacing: PlumeMetrics.space2 + 2) {
                        if let errorMessage, !errorMessage.isEmpty {
                            errorBanner(errorMessage)
                        }
                        if report.sourceMode == .heuristic && !isDemoActive && !isAiEnabled {
                            aiDisabledBanner
                        }
                        bilingualSummaryCard(report)
                        findingsSection(report)
                    }
                    .padding(.vertical, 2)
                }
                .frame(maxHeight: 204)

                footerRow
            }
        }
        .padding(.horizontal, PlumeMetrics.space4)
        .padding(.vertical, PlumeMetrics.space3)
        .background(palette.canvasList.opacity(0.78))
    }

    private var drawerHeaderBar: some View {
        HStack(spacing: PlumeMetrics.space2) {
            Image(systemName: "sparkles")
                .font(.system(size: 12, weight: .semibold))
                .foregroundStyle(palette.accentAi)
            Text(t("macro_ai.drawer.title"))
                .plumeFont(PlumeTypography.callout)
                .fontWeight(.semibold)
                .foregroundStyle(palette.inkPrimary)
                .lineLimit(1)

            if let report {
                scoreBadge(report.safetyScore)
                sourceBadge(report)
            }

            Spacer(minLength: PlumeMetrics.space2)

            Picker("", selection: $targetLanguage) {
                ForEach(TranslationTargetLanguage.allCases) { lang in
                    Text(lang.nativeName).tag(lang)
                }
            }
            .labelsHidden()
            .pickerStyle(.menu)
            .controlSize(.small)
            .focusEffectDisabled()
            .frame(maxWidth: 128)
            .help(t("macro_ai.drawer.lang_label"))

            Button(action: onRefresh) {
                Image(systemName: "arrow.clockwise")
                    .font(.system(size: 11, weight: .semibold))
            }
            .buttonStyle(SettingsActionButtonStyle(variant: .secondary, compact: true))
            .focusEffectDisabled()
            .disabled(isLoading)
            .help(t("macro_ai.drawer.refresh"))

            Button(action: onCollapse) {
                HStack(spacing: 3) {
                    Text(t("macro_ai.drawer.collapse"))
                    Image(systemName: "chevron.up")
                        .font(.system(size: 9.5, weight: .semibold))
                }
                .plumeFont(PlumeTypography.timestamp)
                .foregroundStyle(palette.inkSecondary)
            }
            .buttonStyle(.plain)
            .focusEffectDisabled()
        }
    }

    private var footerRow: some View {
        HStack(spacing: PlumeMetrics.space2) {
            Spacer()
            Button(action: onCopyPlaybook) {
                Label(
                    t(copiedPlaybook ? "macro_ai.drawer.copied_playbook" : "macro_ai.drawer.copy_playbook"),
                    systemImage: copiedPlaybook ? "checkmark" : "doc.on.doc"
                )
            }
            .buttonStyle(SettingsActionButtonStyle(variant: .secondary, compact: true))
            .focusEffectDisabled()
        }
    }

    private var aiDisabledBanner: some View {
        let shape = PlumeMetrics.roundedShape(PlumeMetrics.radiusSm)
        return HStack(spacing: PlumeMetrics.space2) {
            Image(systemName: "sparkles")
                .font(.system(size: 11.5, weight: .semibold))
                .foregroundStyle(palette.accentAi)
            Text(t("macro_ai.drawer.ai_disabled_hint"))
                .plumeFont(PlumeTypography.timestamp)
                .foregroundStyle(palette.inkPrimary)
                .fixedSize(horizontal: false, vertical: true)
            Spacer(minLength: PlumeMetrics.space2)
            Button(t("macro_ai.drawer.ai_disabled_cta"), action: onOpenAiSettings)
                .buttonStyle(SettingsActionButtonStyle(variant: .secondary, compact: true))
                .focusEffectDisabled()
        }
        .padding(.horizontal, PlumeMetrics.space2 + 2)
        .padding(.vertical, 6)
        .background(shape.fill(palette.accentAiSoft))
        .overlay(shape.strokeBorder(palette.accentAi.opacity(0.22), lineWidth: 1))
    }

    private func errorBanner(_ message: String) -> some View {
        let shape = PlumeMetrics.roundedShape(PlumeMetrics.radiusSm)
        return HStack(spacing: PlumeMetrics.space2) {
            Image(systemName: "exclamationmark.triangle.fill")
                .font(.system(size: 11.5, weight: .semibold))
                .foregroundStyle(palette.accentWarning)
            Text(message)
                .plumeFont(PlumeTypography.timestamp)
                .foregroundStyle(palette.inkPrimary)
        }
        .padding(.horizontal, PlumeMetrics.space2 + 2)
        .padding(.vertical, 6)
        .background(shape.fill(palette.accentWarningSoft))
    }

    private func bilingualSummaryCard(_ report: QuickMacroAuditReport) -> some View {
        let shape = PlumeMetrics.roundedShape(PlumeMetrics.radiusSm)
        return VStack(alignment: .leading, spacing: 5) {
            HStack(spacing: PlumeMetrics.space2) {
                Text(t("macro_ai.drawer.bilingual_summary"))
                    .plumeFont(PlumeTypography.sectionHeader)
                    .foregroundStyle(palette.inkTertiary)
                Spacer()
                if let secondary = report.secondaryActiveSummary, !secondary.isEmpty {
                    Button {
                        showSecondarySummary.toggle()
                    } label: {
                        Text(t("macro_ai.drawer.toggle_secondary"))
                            .plumeFont(PlumeTypography.timestamp)
                    }
                    .buttonStyle(SettingsActionButtonStyle(variant: showSecondarySummary ? .primary : .secondary, compact: true))
                    .focusEffectDisabled()
                }
            }

            Text(report.summary)
                .plumeFont(PlumeTypography.caption)
                .foregroundStyle(palette.inkPrimary)
                .fixedSize(horizontal: false, vertical: true)

            Text(report.bilingualActiveSummary)
                .plumeFont(PlumeTypography.timestamp)
                .foregroundStyle(palette.inkSecondary)
                .fixedSize(horizontal: false, vertical: true)

            if showSecondarySummary, let secondary = report.secondaryActiveSummary, !secondary.isEmpty {
                Text(secondary)
                    .plumeFont(PlumeTypography.timestamp)
                    .foregroundStyle(palette.inkTertiary)
                    .fixedSize(horizontal: false, vertical: true)
            }

            if let suggestion = report.translatedNameSuggestion, !suggestion.isEmpty {
                HStack(spacing: PlumeMetrics.space2) {
                    Text("\(t("macro_ai.drawer.suggested_name")): \(suggestion)")
                        .plumeFont(PlumeTypography.timestamp)
                        .fontWeight(.medium)
                        .foregroundStyle(palette.accentAi)
                        .lineLimit(1)
                    Spacer()
                    Button(t("macro_ai.drawer.apply_name")) {
                        onApplySuggestedName(suggestion)
                    }
                    .buttonStyle(SettingsActionButtonStyle(variant: .secondary, compact: true))
                    .focusEffectDisabled()
                }
                .padding(.top, 2)
            }
        }
        .padding(PlumeMetrics.space2 + 2)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(shape.fill(palette.surfaceCard))
        .overlay(shape.strokeBorder(palette.borderSubtle, lineWidth: 1))
    }

    private func findingsSection(_ report: QuickMacroAuditReport) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(tf("macro_ai.drawer.findings_header", Int64(report.issues.count)))
                .plumeFont(PlumeTypography.sectionHeader)
                .foregroundStyle(palette.inkTertiary)

            if report.issues.isEmpty {
                HStack(spacing: 6) {
                    Image(systemName: "checkmark.seal.fill")
                        .font(.system(size: 11.5))
                        .foregroundStyle(palette.accentSuccess)
                    Text(t("macro_ai.drawer.findings_empty"))
                        .plumeFont(PlumeTypography.caption)
                        .foregroundStyle(palette.inkSecondary)
                }
            } else {
                ForEach(report.issues) { issue in
                    issueCard(issue)
                }
            }
        }
    }

    private func issueCard(_ issue: QuickMacroAuditIssue) -> some View {
        let shape = PlumeMetrics.roundedShape(PlumeMetrics.radiusSm)
        let style = severityStyle(issue.severity)
        return VStack(alignment: .leading, spacing: 4) {
            HStack(spacing: 6) {
                pillBadge(style.label, tint: style.fg, background: style.bg)
                pillBadge(t(issue.kind.l10nKey), tint: palette.inkSecondary, background: palette.surfaceSubtle)
                Text(issue.title)
                    .plumeFont(PlumeTypography.caption)
                    .fontWeight(.semibold)
                    .foregroundStyle(palette.inkPrimary)
                    .lineLimit(1)
                Spacer(minLength: 4)
                if let patch = issue.autoFixPatch {
                    Button {
                        onApplyAutoFix(patch)
                    } label: {
                        Label(patch.label.isEmpty ? t("macro_ai.drawer.apply_fix") : patch.label, systemImage: "wand.and.stars")
                    }
                    .buttonStyle(SettingsActionButtonStyle(variant: .primary, compact: true))
                    .focusEffectDisabled()
                }
            }

            Text(issue.explanation)
                .plumeFont(PlumeTypography.timestamp)
                .foregroundStyle(palette.inkSecondary)
                .fixedSize(horizontal: false, vertical: true)

            if !issue.recommendation.isEmpty {
                Text(issue.recommendation)
                    .plumeFont(PlumeTypography.timestamp)
                    .foregroundStyle(palette.accentPrimary)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        .padding(PlumeMetrics.space2)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(shape.fill(palette.surfaceCard))
        .overlay(shape.strokeBorder(style.fg.opacity(0.24), lineWidth: 1))
    }

    private func scoreBadge(_ score: Int) -> some View {
        let colors: (Color, Color) = if score >= 85 {
            (palette.accentSuccess, palette.accentSuccessSoft)
        } else if score >= 60 {
            (palette.accentWarning, palette.accentWarningSoft)
        } else {
            (palette.accentDanger, palette.accentDangerSoft)
        }
        return pillBadge(tf("macro_ai.drawer.safety_score", Int64(score)), tint: colors.0, background: colors.1)
    }

    private func sourceBadge(_ report: QuickMacroAuditReport) -> some View {
        if report.fromCache {
            return pillBadge(t("macro_ai.source.cached"), tint: palette.inkSecondary, background: palette.surfaceSubtle)
        }
        switch report.sourceMode {
        case .ai:
            return pillBadge(t("macro_ai.source.ai"), tint: palette.accentAi, background: palette.accentAiSoft)
        case .heuristic:
            return pillBadge(t("macro_ai.source.heuristic"), tint: palette.accentWarning, background: palette.accentWarningSoft)
        case .demo:
            return pillBadge(t("macro_ai.source.demo"), tint: palette.accentPrimary, background: palette.accentPrimarySoft)
        }
    }

    private func severityStyle(_ severity: QuickMacroAuditSeverity) -> (label: String, fg: Color, bg: Color) {
        switch severity {
        case .critical: (t("macro_ai.severity.critical"), palette.accentDanger, palette.accentDangerSoft)
        case .warning: (t("macro_ai.severity.warning"), palette.accentWarning, palette.accentWarningSoft)
        case .info: (t("macro_ai.severity.info"), palette.accentPrimary, palette.accentPrimarySoft)
        }
    }

    private func pillBadge(_ text: String, tint: Color, background: Color) -> some View {
        Text(text)
            .plumeFont(PlumeTypography.timestamp)
            .fontWeight(.semibold)
            .foregroundStyle(tint)
            .padding(.horizontal, 7)
            .padding(.vertical, 2)
            .background(Capsule().fill(background))
            .fixedSize(horizontal: true, vertical: false)
    }
}
