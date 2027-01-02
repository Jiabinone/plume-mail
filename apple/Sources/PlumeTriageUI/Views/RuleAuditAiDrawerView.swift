import PlumeAppCore
import PlumeModels
import PlumeTriageKit
import SwiftUI

package struct RuleAuditAiDrawerView: View {
    package let localeCode: String
    package let isDemoActive: Bool
    package let isAiEnabled: Bool
    package let hasEntries: Bool
    package let report: RuleAuditAiReport?
    package let isLoading: Bool
    package let errorMessage: String?
    package let applyingPatchIds: Set<String>
    package let appliedPatchIds: Set<String>
    package let onRefresh: () -> Void
    package let onOpenStudio: () -> Void
    package let onCollapse: () -> Void
    package let onFocusRule: (String) -> Void
    package let onApplyProposal: (RuleAuditAiPatchProposal) -> Void

    @Environment(\.plumePalette) private var palette

    private func t(_ key: String) -> String {
        RuleAuditAiL10n.string(key, localeCode: localeCode)
    }

    private func tf(_ key: String, _ args: CVarArg...) -> String {
        let template = t(key)
        return String(format: template, locale: Locale(identifier: localeCode), arguments: args)
    }

    package var body: some View {
        let shape = PlumeMetrics.roundedShape(PlumeMetrics.radiusMd)
        VStack(alignment: .leading, spacing: PlumeMetrics.space2 + 2) {
            drawerHeader

            if let errorMessage, !errorMessage.isEmpty {
                bannerStrip(
                    text: errorMessage,
                    icon: "exclamationmark.triangle.fill",
                    tint: palette.accentWarning,
                    background: palette.accentWarningSoft
                )
            }

            if isLoading && report == nil {
                HStack(spacing: PlumeMetrics.space2) {
                    ProgressView().controlSize(.small)
                    Text(t("rule_audit_ai.drawer.loading"))
                        .plumeFont(PlumeTypography.caption)
                        .foregroundStyle(palette.inkSecondary)
                }
                .padding(.vertical, 6)
            } else if let report {
                if report.isHeuristicFallback && !isDemoActive && !isAiEnabled {
                    bannerStrip(
                        text: t("rule_audit_ai.drawer.ai_off_hint"),
                        icon: "sparkles",
                        tint: palette.accentAi,
                        background: palette.accentAiSoft
                    )
                }

                kpiAndFactGuardRow(report)

                Text(report.executiveSummary)
                    .plumeFont(PlumeTypography.caption)
                    .foregroundStyle(palette.inkPrimary)
                    .fixedSize(horizontal: false, vertical: true)

                if report.findings.isEmpty {
                    HStack(spacing: 6) {
                        Image(systemName: "checkmark.shield.fill")
                            .font(.system(size: 12))
                            .foregroundStyle(palette.accentSuccess)
                        Text(t("rule_audit_ai.drawer.healthy_note"))
                            .plumeFont(PlumeTypography.caption)
                            .foregroundStyle(palette.inkSecondary)
                    }
                    .padding(.top, 2)
                } else {
                    VStack(spacing: PlumeMetrics.space2) {
                        ForEach(Array(report.findings.prefix(3))) { finding in
                            findingRow(finding, report: report)
                        }
                    }
                }
            } else if !hasEntries {
                Text(t("rule_audit_ai.drawer.empty_logs"))
                    .plumeFont(PlumeTypography.caption)
                    .foregroundStyle(palette.inkSecondary)
            }
        }
        .padding(PlumeMetrics.space3)
        .background(shape.fill(palette.canvasList.opacity(0.65)))
        .overlay(shape.strokeBorder(palette.accentAi.opacity(0.22), lineWidth: 1))
    }

    private var drawerHeader: some View {
        HStack(spacing: PlumeMetrics.space2) {
            Image(systemName: "sparkles")
                .font(.system(size: 12, weight: .semibold))
                .foregroundStyle(palette.accentAi)

            Text(t("rule_audit_ai.drawer.title"))
                .plumeFont(PlumeTypography.callout)
                .fontWeight(.semibold)
                .foregroundStyle(palette.inkPrimary)
                .lineLimit(1)

            if let report {
                sourceBadge(report)
            }

            Spacer(minLength: PlumeMetrics.space2)

            Button(action: onRefresh) {
                Label(t("rule_audit_ai.drawer.refresh"), systemImage: "arrow.clockwise")
            }
            .buttonStyle(SettingsActionButtonStyle(variant: .secondary, compact: true))
            .help(t("rule_audit_ai.drawer.refresh_help"))
            .focusEffectDisabled()
            .disabled(isLoading)

            Button(action: onOpenStudio) {
                Label(t("rule_audit_ai.drawer.open_studio"), systemImage: "wand.and.stars")
            }
            .buttonStyle(SettingsActionButtonStyle(variant: .primary, compact: true))
            .focusEffectDisabled()
            .disabled(report == nil)

            Button(action: onCollapse) {
                HStack(spacing: 3) {
                    Text(t("rule_audit_ai.drawer.collapse"))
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

    private func kpiAndFactGuardRow(_ report: RuleAuditAiReport) -> some View {
        PlumeFlowLayout(horizontalSpacing: 6, verticalSpacing: 6) {
            if report.criticalCount > 0 {
                pillBadge(
                    tf("rule_audit_ai.drawer.kpi.critical", Int64(report.criticalCount)),
                    tint: palette.accentDanger,
                    background: palette.accentDangerSoft
                )
            }
            if report.overmatchCount > 0 {
                pillBadge(
                    tf("rule_audit_ai.drawer.kpi.overmatch", Int64(report.overmatchCount)),
                    tint: palette.accentWarning,
                    background: palette.accentWarningSoft
                )
            }
            if report.multilingualCount > 0 {
                pillBadge(
                    tf("rule_audit_ai.drawer.kpi.multilingual", Int64(report.multilingualCount)),
                    tint: palette.accentAi,
                    background: palette.accentAiSoft
                )
            }
            if !report.proposals.isEmpty {
                pillBadge(
                    tf("rule_audit_ai.drawer.kpi.patches", Int64(report.proposals.count)),
                    tint: palette.accentPrimary,
                    background: palette.accentPrimarySoft
                )
            }
            factGuardBadge(report.factCheck)
        }
    }

    private func findingRow(_ finding: RuleAuditAiFinding, report: RuleAuditAiReport) -> some View {
        let shape = PlumeMetrics.roundedShape(PlumeMetrics.radiusSm)
        let style = severityStyle(finding.severity)
        let proposal = report.proposals.first(where: { $0.ruleId == finding.ruleId })

        return VStack(alignment: .leading, spacing: 5) {
            HStack(spacing: 6) {
                pillBadge(finding.severity.localizedLabel(localeCode: localeCode), tint: style.fg, background: style.bg)

                Text(finding.ruleName)
                    .plumeFont(PlumeTypography.caption)
                    .fontWeight(.semibold)
                    .foregroundStyle(palette.inkPrimary)
                    .lineLimit(1)

                Spacer(minLength: PlumeMetrics.space2)

                Text(tf("rule_audit_ai.drawer.finding.hits", Int64(finding.hitCount)))
                    .plumeFont(PlumeTypography.timestamp)
                    .foregroundStyle(palette.inkTertiary)
            }

            if !finding.sampleSubject.isEmpty {
                Text(finding.sampleSubject)
                    .plumeFont(PlumeTypography.caption)
                    .fontWeight(.medium)
                    .foregroundStyle(palette.inkPrimary)
                    .lineLimit(1)
            }

            if !finding.translatedSubject.isEmpty && finding.translatedSubject != finding.sampleSubject {
                HStack(spacing: 4) {
                    Text(t("rule_audit_ai.drawer.finding.translated_prefix"))
                        .plumeFont(PlumeTypography.timestamp)
                        .fontWeight(.semibold)
                        .foregroundStyle(palette.accentAi)
                    Text(finding.translatedSubject)
                        .plumeFont(PlumeTypography.timestamp)
                        .foregroundStyle(palette.inkSecondary)
                        .lineLimit(1)
                }
            }

            Text(finding.explanation)
                .plumeFont(PlumeTypography.timestamp)
                .foregroundStyle(palette.inkSecondary)
                .fixedSize(horizontal: false, vertical: true)

            HStack(spacing: PlumeMetrics.space2) {
                Button {
                    onFocusRule(finding.ruleId)
                } label: {
                    Label(t("rule_audit_ai.drawer.finding.filter_rule"), systemImage: "line.3.horizontal.decrease.circle")
                }
                .buttonStyle(SettingsActionButtonStyle(variant: .secondary, compact: true))
                .focusEffectDisabled()

                if let proposal {
                    let isApplied = proposal.applied || appliedPatchIds.contains(proposal.id)
                    let isApplying = applyingPatchIds.contains(proposal.id)
                    Button {
                        onApplyProposal(proposal)
                    } label: {
                        HStack(spacing: 4) {
                            if isApplying {
                                ProgressView().controlSize(.mini).scaleEffect(0.75)
                            } else {
                                Image(systemName: isApplied ? "checkmark.circle.fill" : "shield.lefthalf.filled")
                            }
                            Text(t(isApplied ? "rule_audit_ai.drawer.finding.applied" : "rule_audit_ai.drawer.finding.apply_patch"))
                        }
                    }
                    .buttonStyle(SettingsActionButtonStyle(variant: isApplied ? .secondary : .primary, compact: true))
                    .focusEffectDisabled()
                    .disabled(isApplied || isApplying)
                }

                Spacer(minLength: 0)
            }
            .padding(.top, 2)
        }
        .padding(PlumeMetrics.space2 + 2)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(shape.fill(palette.surfaceCard))
        .overlay(shape.strokeBorder(style.fg.opacity(0.24), lineWidth: 1))
    }

    private func sourceBadge(_ report: RuleAuditAiReport) -> some View {
        if report.isDemo {
            return pillBadge(t("rule_audit_ai.drawer.badge.demo"), tint: palette.accentAi, background: palette.accentAiSoft)
        } else if report.fromCache {
            return pillBadge(t("rule_audit_ai.drawer.badge.cached"), tint: palette.inkSecondary, background: palette.surfaceSubtle)
        } else if report.isHeuristicFallback {
            return pillBadge(t("rule_audit_ai.drawer.badge.local"), tint: palette.accentWarning, background: palette.accentWarningSoft)
        } else {
            return pillBadge(t("rule_audit_ai.drawer.badge.live"), tint: palette.accentAi, background: palette.accentAiSoft)
        }
    }

    private func factGuardBadge(_ check: RuleAuditAiFactCheck) -> some View {
        if check.passed {
            let text = tf("rule_audit_ai.drawer.fact_guard.passed", Int64(check.verifiedRuleCount), Int64(check.verifiedHitCount))
            return pillBadge(text, tint: palette.accentSuccess, background: palette.accentSuccessSoft)
        } else {
            let text = tf("rule_audit_ai.drawer.fact_guard.filtered", Int64(check.droppedHallucinatedCount))
            return pillBadge(text, tint: palette.accentWarning, background: palette.accentWarningSoft)
        }
    }

    private func severityStyle(_ severity: RuleAuditAiSeverity) -> (fg: Color, bg: Color) {
        switch severity {
        case .criticalMisroute: return (palette.accentDanger, palette.accentDangerSoft)
        case .noisyOvermatch: return (palette.accentWarning, palette.accentWarningSoft)
        case .multilingualGap: return (palette.accentAi, palette.accentAiSoft)
        case .deadRule: return (palette.inkSecondary, palette.surfaceSubtle)
        case .healthy: return (palette.accentSuccess, palette.accentSuccessSoft)
        }
    }

    private func pillBadge(_ text: String, tint: Color, background: Color) -> some View {
        Text(text)
            .plumeFont(PlumeTypography.timestamp)
            .fontWeight(.semibold)
            .foregroundStyle(tint)
            .padding(.horizontal, 7)
            .padding(.vertical, 2.5)
            .background(Capsule().fill(background))
            .fixedSize(horizontal: true, vertical: false)
    }

    private func bannerStrip(text: String, icon: String, tint: Color, background: Color) -> some View {
        let shape = PlumeMetrics.roundedShape(PlumeMetrics.radiusSm)
        return HStack(spacing: PlumeMetrics.space2) {
            Image(systemName: icon)
                .font(.system(size: 11.5, weight: .semibold))
                .foregroundStyle(tint)
            Text(text)
                .plumeFont(PlumeTypography.timestamp)
                .foregroundStyle(palette.inkPrimary)
                .fixedSize(horizontal: false, vertical: true)
            Spacer(minLength: 0)
        }
        .padding(.horizontal, PlumeMetrics.space2 + 2)
        .padding(.vertical, 6)
        .background(shape.fill(background))
        .overlay(shape.strokeBorder(tint.opacity(0.24), lineWidth: 1))
    }
}
