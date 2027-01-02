import PlumeAppCore
import PlumeModels
import PlumePrivacyKit
import SwiftUI

/// Collapsible Atelier drawer inside `PrivacyPolicyDashboardView` displaying cross-correlated
/// mailbox security posture, policy contradictions, one-click domain hardening, and risk glossary.
struct SecurityPostureAiDrawerView: View {
    let report: SecurityPostureAiReport?
    let policies: [DomainTrustPolicy]
    let busyDomains: Set<String>
    @Binding var isExpanded: Bool
    @Binding var showBilingualSecondary: Bool
    let isLoading: Bool
    let isApplyingBatch: Bool
    let errorMessage: String?
    let isAiEnabled: Bool
    let isDemoMode: Bool
    let localeCode: String
    let onAnalyzeOrRefresh: (Bool) -> Void
    let onApplyPolicy: (String, DomainTrustLevel) -> Void
    let onApplyAllBlocks: () -> Void
    let onOpenComplianceStudio: (String?, SecurityComplianceIntent) -> Void
    let onOpenAiSettings: () -> Void

    @Environment(\.plumePalette) private var palette
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private func l(_ key: String) -> String {
        SecurityPostureAiL10n.string(key, localeCode: localeCode)
    }

    private func lf(_ key: String, _ args: CVarArg...) -> String {
        SecurityPostureAiL10n.formatArgs(key, localeCode: localeCode, arguments: args)
    }

    private var pendingBlockCount: Int {
        guard let report else { return 0 }
        return report.recommendations.filter { rec in
            rec.recommendedLevel == .blocked && !isPolicyApplied(domain: rec.domain, level: .blocked)
        }.count
    }

    var body: some View {
        SettingsSectionCard(
            title: l("posture_ai.drawer.section_title"),
            footer: l("posture_ai.drawer.section_footer"),
            headerAccessory: {
                headerAccessoryControls
            }
        ) {
            VStack(alignment: .leading, spacing: 10) {
                topStatusStrip

                if isExpanded {
                    if !isAiEnabled && !isDemoMode {
                        aiOffBanner
                    }

                    if isLoading && report == nil {
                        HStack(spacing: 8) {
                            ProgressView().controlSize(.small)
                            Text(l("posture_ai.drawer.loading"))
                                .plumeFont(PlumeTypography.caption)
                                .foregroundStyle(palette.inkSecondary)
                        }
                        .padding(.vertical, 4)
                    } else if let errorMessage, !errorMessage.isEmpty {
                        errorBanner(errorMessage)
                    }

                    if let report {
                        executiveSummaryBlock(report)

                        if !report.conflicts.isEmpty {
                            conflictsBlock(report.conflicts)
                        }

                        if !report.recommendations.isEmpty {
                            recommendationsBlock(report.recommendations)
                        }

                        if !report.glossaryNotes.isEmpty {
                            glossaryBlock(report.glossaryNotes)
                        }
                    } else if !isLoading {
                        HStack(spacing: 8) {
                            Text(l("posture_ai.drawer.empty"))
                                .plumeFont(PlumeTypography.caption)
                                .foregroundStyle(palette.inkSecondary)
                            Spacer()
                            Button(l("posture_ai.drawer.analyze_now")) {
                                onAnalyzeOrRefresh(false)
                            }
                            .buttonStyle(SettingsActionButtonStyle(variant: .primary, compact: true))
                        }
                    }
                }
            }
        }
    }

    // MARK: - Header Controls & Status

    private var headerAccessoryControls: some View {
        HStack(spacing: 6) {
            Button {
                PlumeMotion.perform(PlumeMotion.snappy, reduceMotion: reduceMotion) {
                    showBilingualSecondary.toggle()
                }
            } label: {
                HStack(spacing: 4) {
                    Image(systemName: "character.book.closed")
                        .font(.system(size: 10, weight: .semibold))
                    Text(l("posture_ai.drawer.bilingual_toggle"))
                        .plumeFont(PlumeTypography.timestamp)
                        .fontWeight(showBilingualSecondary ? .semibold : .medium)
                }
                .foregroundStyle(showBilingualSecondary ? palette.accentAi : palette.inkSecondary)
                .padding(.horizontal, 7)
                .padding(.vertical, 3.5)
                .background(
                    PlumeMetrics.roundedShape(PlumeMetrics.radiusSm)
                        .fill(showBilingualSecondary ? palette.accentAiSoft : palette.surfaceSubtle)
                        .overlay(
                            PlumeMetrics.roundedShape(PlumeMetrics.radiusSm)
                                .strokeBorder(
                                    showBilingualSecondary ? palette.accentAi.opacity(0.32) : palette.borderSubtle,
                                    lineWidth: 1
                                )
                        )
                )
            }
            .buttonStyle(PlumePressButtonStyle())
            .help(l("posture_ai.drawer.bilingual_help"))

            Button {
                onOpenComplianceStudio(report?.recommendations.first?.domain ?? report?.conflicts.first?.domain, .vendorAuthFixRequest)
            } label: {
                HStack(spacing: 4) {
                    Image(systemName: "doc.badge.gearshape")
                        .font(.system(size: 10, weight: .semibold))
                    Text(l("posture_ai.drawer.studio_button"))
                        .plumeFont(PlumeTypography.timestamp)
                        .fontWeight(.semibold)
                }
            }
            .buttonStyle(SettingsActionButtonStyle(variant: .secondary, compact: true))
            .help(l("posture_ai.drawer.studio_help"))

            PlumeIconButton(
                systemImage: "arrow.clockwise",
                isDisabled: isLoading,
                size: 24,
                iconSize: 10.5,
                helpText: l("posture_ai.drawer.refresh_help"),
                accessibilityLabelText: l("posture_ai.drawer.refresh"),
                action: { onAnalyzeOrRefresh(true) }
            )

            PlumeIconButton(
                systemImage: isExpanded ? "chevron.up" : "chevron.down",
                size: 24,
                iconSize: 10.5,
                helpText: l(isExpanded ? "posture_ai.drawer.collapse_help" : "posture_ai.drawer.expand_help"),
                accessibilityLabelText: l(isExpanded ? "posture_ai.drawer.collapse_help" : "posture_ai.drawer.expand_help"),
                action: {
                    PlumeMotion.perform(PlumeMotion.snappy, reduceMotion: reduceMotion) {
                        isExpanded.toggle()
                    }
                }
            )
        }
    }

    private var topStatusStrip: some View {
        HStack(spacing: 8) {
            Image(systemName: "sparkles")
                .font(.system(size: 12, weight: .semibold))
                .foregroundStyle(palette.accentAi)
                .frame(width: 24, height: 24)
                .background(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm).fill(palette.accentAiSoft))

            Text(l("posture_ai.drawer.title"))
                .plumeFont(PlumeTypography.cardTitle)
                .foregroundStyle(palette.inkPrimary)
                .lineLimit(1)

            if let report {
                urgencyBadge(report.urgency)
                sourceBadge(report)
            }

            Spacer(minLength: 4)

            if isLoading && report != nil {
                ProgressView().controlSize(.mini)
            }
        }
    }

    // MARK: - Executive Summary, Conflicts & Hardening

    private func executiveSummaryBlock(_ report: SecurityPostureAiReport) -> some View {
        VStack(alignment: .leading, spacing: 5) {
            Text(report.headline)
                .plumeFont(PlumeTypography.callout)
                .fontWeight(.semibold)
                .foregroundStyle(palette.inkPrimary)
                .fixedSize(horizontal: false, vertical: true)

            Text(report.executiveSummary)
                .plumeFont(PlumeTypography.caption)
                .foregroundStyle(palette.inkSecondary)
                .fixedSize(horizontal: false, vertical: true)

            if showBilingualSecondary,
               let secondary = report.secondarySummary?.trimmingCharacters(in: .whitespacesAndNewlines),
               !secondary.isEmpty
            {
                Text(secondary)
                    .plumeFont(PlumeTypography.timestamp)
                    .foregroundStyle(palette.inkTertiary)
                    .padding(.horizontal, 8)
                    .padding(.vertical, 5)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .background(
                        PlumeMetrics.roundedShape(PlumeMetrics.radiusXs)
                            .fill(palette.surfaceSubtle.opacity(0.75))
                    )
            }
        }
    }

    private func conflictsBlock(_ conflicts: [SecurityPostureAiConflict]) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack(spacing: 6) {
                Image(systemName: "exclamationmark.triangle.fill")
                    .font(.system(size: 11, weight: .semibold))
                    .foregroundStyle(palette.accentDanger)
                Text(lf("posture_ai.drawer.conflicts_title", Int64(conflicts.count)))
                    .plumeFont(PlumeTypography.caption)
                    .fontWeight(.semibold)
                    .foregroundStyle(palette.accentDanger)
            }

            ForEach(conflicts) { conflict in
                let isBusy = busyDomains.contains(conflict.domain)
                let alreadyDowngraded = isPolicyApplied(domain: conflict.domain, level: .suspicious) || isPolicyApplied(domain: conflict.domain, level: .blocked)
                HStack(alignment: .center, spacing: 8) {
                    VStack(alignment: .leading, spacing: 2) {
                        HStack(spacing: 6) {
                            Text(conflict.domain)
                                .font(.system(size: 11.5, weight: .semibold, design: .monospaced))
                                .foregroundStyle(palette.inkPrimary)
                                .lineLimit(1)
                            pill(
                                lf("posture_ai.drawer.conflict_badge", Int64(conflict.findingCount)),
                                fg: palette.accentDanger,
                                bg: palette.accentDangerSoft
                            )
                        }
                        Text(conflict.explanation)
                            .plumeFont(PlumeTypography.timestamp)
                            .foregroundStyle(palette.inkSecondary)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                    Spacer(minLength: 6)
                    if alreadyDowngraded {
                        appliedBadge
                    } else {
                        Button {
                            onApplyPolicy(conflict.domain, .suspicious)
                        } label: {
                            if isBusy {
                                ProgressView().controlSize(.mini)
                            } else {
                                Text(l("posture_ai.drawer.conflict_downgrade"))
                            }
                        }
                        .buttonStyle(SettingsActionButtonStyle(variant: .secondary, compact: true))
                        .disabled(isBusy)
                    }
                }
                .padding(8)
                .background(
                    PlumeMetrics.roundedShape(PlumeMetrics.radiusSm)
                        .fill(palette.accentDangerSoft.opacity(0.45))
                        .overlay(
                            PlumeMetrics.roundedShape(PlumeMetrics.radiusSm)
                                .strokeBorder(palette.accentDanger.opacity(0.25), lineWidth: 1)
                        )
                )
            }
        }
    }

    private func recommendationsBlock(_ recs: [SecurityPostureAiPolicyAction]) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack(spacing: 8) {
                Text(lf("posture_ai.drawer.recs_title", Int64(recs.count)))
                    .plumeFont(PlumeTypography.caption)
                    .fontWeight(.semibold)
                    .foregroundStyle(palette.inkPrimary)
                Spacer()
                if pendingBlockCount > 1 {
                    Button {
                        onApplyAllBlocks()
                    } label: {
                        HStack(spacing: 4) {
                            if isApplyingBatch {
                                ProgressView().controlSize(.mini)
                            } else {
                                Image(systemName: "shield.slash.fill").font(.system(size: 10, weight: .semibold))
                            }
                            Text(lf("posture_ai.drawer.apply_all_blocks", Int64(pendingBlockCount)))
                        }
                    }
                    .buttonStyle(SettingsActionButtonStyle(variant: .primary, compact: true))
                    .disabled(isApplyingBatch)
                }
            }

            ForEach(recs.prefix(5)) { rec in
                let isBusy = busyDomains.contains(rec.domain)
                let applied = isPolicyApplied(domain: rec.domain, level: rec.recommendedLevel)
                HStack(alignment: .center, spacing: 8) {
                    VStack(alignment: .leading, spacing: 2) {
                        HStack(spacing: 6) {
                            Text(rec.domain)
                                .font(.system(size: 11.5, weight: .semibold, design: .monospaced))
                                .foregroundStyle(palette.inkPrimary)
                                .lineLimit(1)
                            pill(
                                lf("posture_ai.drawer.findings_count", Int64(rec.affectedFindingsCount)),
                                fg: palette.inkSecondary,
                                bg: palette.surfaceSubtle
                            )
                        }
                        Text(rec.rationale)
                            .plumeFont(PlumeTypography.timestamp)
                            .foregroundStyle(palette.inkSecondary)
                            .lineLimit(2)
                    }
                    Spacer(minLength: 6)
                    Button {
                        onOpenComplianceStudio(
                            rec.domain,
                            rec.recommendedLevel == .blocked ? .itSecurityIncidentBrief : .vendorAuthFixRequest
                        )
                    } label: {
                        Text(l("posture_ai.drawer.draft_notice"))
                    }
                    .buttonStyle(SettingsActionButtonStyle(variant: .secondary, compact: true))
                    .help(lf("posture_ai.drawer.draft_notice_help", rec.domain))

                    if applied {
                        appliedBadge
                    } else {
                        Button {
                            onApplyPolicy(rec.domain, rec.recommendedLevel)
                        } label: {
                            if isBusy {
                                ProgressView().controlSize(.mini)
                            } else {
                                Text(rec.actionKind.localizedActionLabel(localeCode: localeCode))
                            }
                        }
                        .buttonStyle(
                            SettingsActionButtonStyle(
                                variant: rec.recommendedLevel == .blocked ? .destructive : .secondary,
                                compact: true
                            )
                        )
                        .disabled(isBusy)
                    }
                }
                .padding(.horizontal, 9)
                .padding(.vertical, 7)
                .background(
                    PlumeMetrics.roundedShape(PlumeMetrics.radiusSm)
                        .fill(palette.surfaceSubtle.opacity(0.65))
                        .overlay(
                            PlumeMetrics.roundedShape(PlumeMetrics.radiusSm)
                                .strokeBorder(palette.borderSubtle, lineWidth: 1)
                        )
                )
            }
        }
    }

    private func glossaryBlock(_ items: [SecurityPostureAiTermExplanation]) -> some View {
        VStack(alignment: .leading, spacing: 5) {
            Text(l("posture_ai.drawer.glossary_title"))
                .plumeFont(PlumeTypography.timestamp)
                .fontWeight(.semibold)
                .foregroundStyle(palette.inkTertiary)

            ForEach(items.prefix(3)) { item in
                HStack(alignment: .top, spacing: 6) {
                    Text(item.term)
                        .font(.system(size: 10.5, weight: .semibold))
                        .foregroundStyle(palette.accentAi)
                        .padding(.horizontal, 6)
                        .padding(.vertical, 2)
                        .background(Capsule().fill(palette.accentAiSoft))
                        .fixedSize(horizontal: true, vertical: false)
                    Text(item.plainLanguageSummary)
                        .plumeFont(PlumeTypography.timestamp)
                        .foregroundStyle(palette.inkSecondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
        }
    }

    // MARK: - Banners & Badges

    private var aiOffBanner: some View {
        HStack(spacing: 8) {
            Image(systemName: "info.circle.fill")
                .font(.system(size: 11.5, weight: .semibold))
                .foregroundStyle(palette.accentAi)
            VStack(alignment: .leading, spacing: 1) {
                Text(l("posture_ai.drawer.ai_off_title"))
                    .plumeFont(PlumeTypography.caption)
                    .fontWeight(.semibold)
                    .foregroundStyle(palette.inkPrimary)
                Text(l("posture_ai.drawer.ai_off_desc"))
                    .plumeFont(PlumeTypography.timestamp)
                    .foregroundStyle(palette.inkSecondary)
                    .lineLimit(2)
            }
            Spacer(minLength: 6)
            Button(l("posture_ai.drawer.open_settings"), action: onOpenAiSettings)
                .buttonStyle(SettingsActionButtonStyle(variant: .secondary, compact: true))
                .fixedSize()
        }
        .padding(8)
        .background(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm).fill(palette.accentAiSoft.opacity(0.65)))
    }

    private func errorBanner(_ message: String) -> some View {
        HStack(spacing: 8) {
            Image(systemName: "exclamationmark.triangle.fill")
                .font(.system(size: 11.5))
                .foregroundStyle(palette.accentDanger)
            Text(message)
                .plumeFont(PlumeTypography.timestamp)
                .foregroundStyle(palette.accentDanger)
                .lineLimit(2)
            Spacer()
        }
        .padding(7)
        .background(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm).fill(palette.accentDangerSoft))
    }

    private var appliedBadge: some View {
        HStack(spacing: 3) {
            Image(systemName: "checkmark.circle.fill").font(.system(size: 10, weight: .semibold))
            Text(l("posture_ai.drawer.applied_badge"))
        }
        .font(.system(size: 10.5, weight: .semibold))
        .foregroundStyle(palette.accentSuccess)
        .padding(.horizontal, 7)
        .padding(.vertical, 3)
        .background(Capsule().fill(palette.accentSuccessSoft))
    }

    private func isPolicyApplied(domain: String, level: DomainTrustLevel) -> Bool {
        policies.contains { $0.domain.caseInsensitiveCompare(domain) == .orderedSame && $0.level == level }
    }

    private func urgencyBadge(_ urgency: SecurityPostureAiUrgency) -> some View {
        let colors: (fg: Color, bg: Color) = switch urgency {
        case .critical: (palette.accentDanger, palette.accentDangerSoft)
        case .elevated: (palette.accentWarning, palette.accentWarningSoft)
        case .steady: (palette.accentSuccess, palette.accentSuccessSoft)
        }
        return pill(urgency.localizedTitle(localeCode: localeCode), fg: colors.fg, bg: colors.bg)
    }

    private func sourceBadge(_ report: SecurityPostureAiReport) -> some View {
        if report.fromCache {
            return pill(l("posture_ai.drawer.badge_cached"), fg: palette.accentPrimary, bg: palette.accentPrimarySoft)
        } else if report.isDemoSample {
            return pill(l("posture_ai.drawer.badge_demo"), fg: palette.accentAi, bg: palette.accentAiSoft)
        } else if report.isHeuristicFallback || !isAiEnabled {
            return pill(
                l(isAiEnabled ? "posture_ai.drawer.badge_heuristic" : "posture_ai.drawer.badge_ai_off"),
                fg: palette.inkSecondary,
                bg: palette.surfaceSubtle
            )
        } else {
            return pill(l("posture_ai.drawer.badge_live"), fg: palette.accentSuccess, bg: palette.accentSuccessSoft)
        }
    }

    private func pill(_ text: String, fg: Color, bg: Color) -> some View {
        Text(text)
            .font(.system(size: 10, weight: .semibold))
            .lineLimit(1)
            .foregroundStyle(fg)
            .padding(.horizontal, 7)
            .padding(.vertical, 2.5)
            .background(Capsule().fill(bg))
            .fixedSize()
    }
}
