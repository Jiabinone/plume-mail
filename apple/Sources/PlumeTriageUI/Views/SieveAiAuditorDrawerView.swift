import PlumeAppCore
import PlumeModels
import PlumeTriageKit
import SwiftUI

package struct SieveAiAuditorDrawerView: View {
    package let localeCode: String
    package let scriptSource: SieveAiScriptSource
    package let hasScript: Bool
    package let isDemoActive: Bool
    package let isAiEnabled: Bool
    @Binding package var selectedServer: SieveTargetServer
    @Binding package var showSecondaryLanguage: Bool
    package let report: SieveAiAuditReport?
    package let isLoading: Bool
    package let errorMessage: String?
    package let onRefresh: () -> Void
    package let onCollapse: () -> Void
    package let onLoadRewrittenScript: (String) -> Void
    package let onOpenAiSettings: () -> Void

    @Environment(\.plumePalette) private var palette

    private func t(_ key: String) -> String {
        SieveAiArchitectL10n.string(key, localeCode: localeCode)
    }

    private func tf(_ key: String, _ args: CVarArg...) -> String {
        String(format: t(key), locale: Locale(identifier: localeCode), arguments: args)
    }

    package var body: some View {
        VStack(alignment: .leading, spacing: PlumeMetrics.space2) {
            drawerHeaderBar

            if !hasScript {
                Text(t("sieve.ai.drawer.empty_script"))
                    .plumeFont(PlumeTypography.caption)
                    .foregroundStyle(palette.inkSecondary)
                    .padding(.vertical, 4)
            } else if isLoading && report == nil {
                HStack(spacing: PlumeMetrics.space2) {
                    ProgressView().controlSize(.small)
                    Text(t("sieve.ai.drawer.loading"))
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
                        if report.isHeuristicFallback && !isDemoActive && !isAiEnabled {
                            aiDisabledBanner
                        }
                        summaryCard(report)
                        findingsSection(report)
                        if !report.explanations.isEmpty {
                            rulesBreakdownSection(report)
                        }
                        if let rewritten = report.rewrittenScript, !rewritten.isEmpty {
                            HStack {
                                Spacer()
                                Button {
                                    onLoadRewrittenScript(rewritten)
                                } label: {
                                    Label(t("sieve.ai.drawer.load_rewritten"), systemImage: "arrow.uturn.down.circle.fill")
                                }
                                .buttonStyle(SettingsActionButtonStyle(variant: .primary, compact: true))
                                .focusEffectDisabled()
                            }
                        }
                    }
                    .padding(.vertical, 2)
                }
                .frame(maxHeight: 224)
            }
        }
        .padding(.horizontal, PlumeMetrics.space4)
        .padding(.vertical, PlumeMetrics.space3)
        .background(palette.canvasList.opacity(0.75))
    }

    private var drawerHeaderBar: some View {
        HStack(spacing: PlumeMetrics.space2) {
            Image(systemName: "sparkles")
                .font(.system(size: 12, weight: .semibold))
                .foregroundStyle(palette.accentAi)
            Text(t("sieve.ai.drawer.title"))
                .plumeFont(PlumeTypography.callout)
                .fontWeight(.semibold)
                .foregroundStyle(palette.inkPrimary)
                .lineLimit(1)

            pillBadge(
                t(scriptSource == .export ? "sieve.ai.drawer.source.export" : "sieve.ai.drawer.source.import"),
                tint: palette.inkSecondary,
                background: palette.surfaceSubtle
            )

            if let report {
                gradePill(report.grade)
                sourceBadge(report)
            }

            Spacer(minLength: PlumeMetrics.space2)

            Picker("", selection: $selectedServer) {
                ForEach(SieveTargetServer.allCases) { server in
                    Text(t(server.l10nKey)).tag(server)
                }
            }
            .labelsHidden()
            .pickerStyle(.menu)
            .controlSize(.small)
            .focusEffectDisabled()
            .frame(maxWidth: 148)

            Button {
                showSecondaryLanguage.toggle()
            } label: {
                Text(t("sieve.ai.drawer.bilingual_toggle"))
                    .plumeFont(PlumeTypography.timestamp)
                    .fontWeight(.medium)
            }
            .buttonStyle(SettingsActionButtonStyle(variant: showSecondaryLanguage ? .primary : .secondary, compact: true))
            .focusEffectDisabled()
            .fixedSize(horizontal: true, vertical: false)

            Button(action: onRefresh) {
                Image(systemName: "arrow.clockwise")
                    .font(.system(size: 11, weight: .semibold))
            }
            .buttonStyle(SettingsActionButtonStyle(variant: .secondary, compact: true))
            .focusEffectDisabled()
            .disabled(isLoading || !hasScript)
            .help(t("sieve.ai.drawer.refresh"))

            Button(action: onCollapse) {
                HStack(spacing: 3) {
                    Text(t("sieve.ai.drawer.collapse"))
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

    private var aiDisabledBanner: some View {
        let shape = PlumeMetrics.roundedShape(PlumeMetrics.radiusSm)
        return HStack(spacing: PlumeMetrics.space2) {
            Image(systemName: "sparkles")
                .font(.system(size: 11.5, weight: .semibold))
                .foregroundStyle(palette.accentAi)
            Text(t("sieve.ai.drawer.ai_disabled_hint"))
                .plumeFont(PlumeTypography.timestamp)
                .foregroundStyle(palette.inkPrimary)
                .fixedSize(horizontal: false, vertical: true)
            Spacer(minLength: PlumeMetrics.space2)
            Button(t("sieve.ai.drawer.ai_disabled_cta"), action: onOpenAiSettings)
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

    private func summaryCard(_ report: SieveAiAuditReport) -> some View {
        let shape = PlumeMetrics.roundedShape(PlumeMetrics.radiusSm)
        return VStack(alignment: .leading, spacing: 4) {
            Text(t("sieve.ai.drawer.summary_header"))
                .plumeFont(PlumeTypography.sectionHeader)
                .foregroundStyle(palette.inkTertiary)
            Text(report.summary)
                .plumeFont(PlumeTypography.caption)
                .foregroundStyle(palette.inkPrimary)
                .fixedSize(horizontal: false, vertical: true)
            if showSecondaryLanguage, let secondary = report.secondarySummary, !secondary.isEmpty {
                Text(secondary)
                    .plumeFont(PlumeTypography.timestamp)
                    .foregroundStyle(palette.inkSecondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        .padding(PlumeMetrics.space2 + 2)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(shape.fill(palette.surfaceCard))
        .overlay(shape.strokeBorder(palette.borderSubtle, lineWidth: 1))
    }

    private func findingsSection(_ report: SieveAiAuditReport) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(tf("sieve.ai.drawer.findings_header", Int64(report.findings.count)))
                .plumeFont(PlumeTypography.sectionHeader)
                .foregroundStyle(palette.inkTertiary)

            if report.findings.isEmpty {
                HStack(spacing: 6) {
                    Image(systemName: "checkmark.seal.fill")
                        .font(.system(size: 11.5))
                        .foregroundStyle(palette.accentSuccess)
                    Text(tf("sieve.ai.drawer.findings_clean", t(report.server.l10nKey)))
                        .plumeFont(PlumeTypography.caption)
                        .foregroundStyle(palette.inkSecondary)
                }
            } else {
                ForEach(report.findings) { finding in
                    findingCard(finding)
                }
            }
        }
    }

    private func findingCard(_ finding: SieveAiAuditFinding) -> some View {
        let shape = PlumeMetrics.roundedShape(PlumeMetrics.radiusSm)
        let style = severityStyle(finding.severity)
        return VStack(alignment: .leading, spacing: 3) {
            HStack(spacing: 6) {
                pillBadge(style.label, tint: style.fg, background: style.bg)
                pillBadge(t(finding.category.l10nKey), tint: palette.inkSecondary, background: palette.surfaceSubtle)
                Text(finding.title)
                    .plumeFont(PlumeTypography.caption)
                    .fontWeight(.semibold)
                    .foregroundStyle(palette.inkPrimary)
                    .lineLimit(1)
            }
            Text(finding.detail)
                .plumeFont(PlumeTypography.timestamp)
                .foregroundStyle(palette.inkSecondary)
                .fixedSize(horizontal: false, vertical: true)
            if !finding.remediationHint.isEmpty {
                Text(finding.remediationHint)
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

    private func rulesBreakdownSection(_ report: SieveAiAuditReport) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(tf("sieve.ai.drawer.rules_header", Int64(report.explanations.count)))
                .plumeFont(PlumeTypography.sectionHeader)
                .foregroundStyle(palette.inkTertiary)

            ForEach(report.explanations) { item in
                let shape = PlumeMetrics.roundedShape(PlumeMetrics.radiusSm)
                VStack(alignment: .leading, spacing: 2) {
                    Text(item.blockTitle)
                        .plumeFont(PlumeTypography.caption)
                        .fontWeight(.semibold)
                        .foregroundStyle(palette.inkPrimary)
                    Text("\(item.conditionSummary) → \(item.actionSummary)")
                        .plumeFont(PlumeTypography.timestamp)
                        .foregroundStyle(palette.inkSecondary)
                        .fixedSize(horizontal: false, vertical: true)
                    if showSecondaryLanguage, let secondary = item.secondarySummary, !secondary.isEmpty {
                        Text(secondary)
                            .plumeFont(PlumeTypography.timestamp)
                            .foregroundStyle(palette.inkTertiary)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                }
                .padding(PlumeMetrics.space2)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(shape.fill(palette.surfaceCard))
                .overlay(shape.strokeBorder(palette.borderSubtle, lineWidth: 1))
            }
        }
    }

    private func gradePill(_ grade: SieveAiHealthGrade) -> some View {
        let colors: (Color, Color)
        switch grade {
        case .a, .b: colors = (palette.accentSuccess, palette.accentSuccessSoft)
        case .c: colors = (palette.accentWarning, palette.accentWarningSoft)
        case .d, .f: colors = (palette.accentDanger, palette.accentDangerSoft)
        }
        return pillBadge(tf("sieve.ai.drawer.grade_prefix", grade.rawValue), tint: colors.0, background: colors.1)
    }

    private func sourceBadge(_ report: SieveAiAuditReport) -> some View {
        if report.fromCache {
            return pillBadge(t("sieve.ai.drawer.badge.cached"), tint: palette.inkSecondary, background: palette.surfaceSubtle)
        } else if report.isHeuristicFallback && !isDemoActive {
            return pillBadge(t("sieve.ai.drawer.badge.heuristic"), tint: palette.accentWarning, background: palette.accentWarningSoft)
        } else {
            return pillBadge(t("sieve.ai.drawer.badge.live"), tint: palette.accentAi, background: palette.accentAiSoft)
        }
    }

    private func severityStyle(_ severity: SieveAiRiskSeverity) -> (label: String, fg: Color, bg: Color) {
        switch severity {
        case .critical: return (t("sieve.ai.severity.critical"), palette.accentDanger, palette.accentDangerSoft)
        case .warning: return (t("sieve.ai.severity.warning"), palette.accentWarning, palette.accentWarningSoft)
        case .tip: return (t("sieve.ai.severity.tip"), palette.accentPrimary, palette.accentPrimarySoft)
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
