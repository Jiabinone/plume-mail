import PlumeAppCore
import PlumeModels
import PlumePrivacyKit
import SwiftUI

/// Collapsible Plume Atelier AI Semantic & Bilingual Safety Auditor drawer
/// embedded inside `DuplicateCleanerCardView`.
struct DuplicateCleanerAiDrawerView: View {
    let report: DuplicateScanReport?
    let auditReport: DuplicateAiAuditReport?
    let isLoading: Bool
    let isCleaning: Bool
    let errorMessage: String?
    let isAiEnabled: Bool
    let isDemoActive: Bool
    let localeCode: String

    let onRefresh: () -> Void
    let onCleanSafeOnly: () -> Void
    let onOpenStudio: () -> Void
    let onOpenAiSettings: () -> Void
    let onCollapse: () -> Void

    @Environment(\.plumePalette) private var palette

    private func l(_ key: String) -> String {
        DuplicateCleanerAiL10n.string(key, localeCode: localeCode)
    }

    private func lf(_ key: String, _ args: CVarArg...) -> String {
        DuplicateCleanerAiL10n.formatArgs(key, localeCode: localeCode, arguments: args)
    }

    var body: some View {
        PlumeGlassCard(
            cornerRadius: PlumeMetrics.radiusMd,
            padding: EdgeInsets(top: 10, leading: 12, bottom: 10, trailing: 12),
            elevation: .card,
            accentBarColor: palette.accentAi,
            tint: palette.accentAi
        ) {
            VStack(alignment: .leading, spacing: PlumeMetrics.space2) {
                headerRow

                if !isAiEnabled && !isDemoActive {
                    aiDisabledBanner
                }

                if let errorMessage, !errorMessage.isEmpty {
                    errorBanner(errorMessage)
                }

                if isLoading && auditReport == nil {
                    HStack(spacing: 8) {
                        ProgressView().controlSize(.small)
                        Text(l("dup_ai.drawer.loading"))
                            .plumeFont(PlumeTypography.caption)
                            .foregroundStyle(palette.inkSecondary)
                    }
                    .padding(.vertical, 4)
                } else if let auditReport {
                    auditBody(auditReport)
                } else {
                    Text(l("dup_ai.drawer.empty"))
                        .plumeFont(PlumeTypography.caption)
                        .foregroundStyle(palette.inkTertiary)
                }
            }
        }
    }

    private var headerRow: some View {
        HStack(spacing: 6) {
            Image(systemName: "sparkles")
                .font(.system(size: 11.5, weight: .semibold))
                .foregroundStyle(palette.accentAi)
                .frame(width: 22, height: 22)
                .background(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm).fill(palette.accentAiSoft))

            Text(l("dup_ai.drawer.title"))
                .plumeFont(PlumeTypography.cardTitle)
                .foregroundStyle(palette.inkPrimary)
                .lineLimit(1)

            if let auditReport {
                sourceBadge(for: auditReport)
            }

            Spacer(minLength: 6)

            PlumeSubtlePillButton(
                title: l("dup_ai.drawer.refresh"),
                systemImage: "arrow.clockwise",
                horizontalPadding: 8,
                isLoading: isLoading,
                isDisabled: report == nil || (report?.isEmpty ?? true)
            ) {
                onRefresh()
            }
            .fixedSize(horizontal: true, vertical: false)

            PlumeIconButton(
                systemImage: "chevron.up",
                size: 24,
                iconSize: 11,
                helpText: l("dup_ai.drawer.collapse_help"),
                accessibilityLabelText: l("dup_ai.drawer.collapse_help"),
                action: onCollapse
            )
        }
    }

    @ViewBuilder
    private func auditBody(_ audit: DuplicateAiAuditReport) -> some View {
        VStack(alignment: .leading, spacing: 3) {
            Text(audit.headline)
                .plumeFont(PlumeTypography.caption)
                .fontWeight(.semibold)
                .foregroundStyle(palette.inkPrimary)
                .fixedSize(horizontal: false, vertical: true)
            Text(audit.executiveSummary)
                .plumeFont(PlumeTypography.timestamp)
                .foregroundStyle(palette.inkSecondary)
                .fixedSize(horizontal: false, vertical: true)
        }

        HStack(spacing: 6) {
            let safeBytesStr = DuplicateScanReport.formattedBytes(audit.safeReclaimableBytes, localeCode: localeCode)
            statusPill(
                text: lf("dup_ai.drawer.pill_safe", Int64(audit.safeGroupCount), safeBytesStr),
                fg: palette.accentSuccess,
                bg: palette.accentSuccessSoft
            )
            statusPill(
                text: lf("dup_ai.drawer.pill_review", Int64(audit.reviewGroupCount)),
                fg: palette.accentWarning,
                bg: palette.accentWarningSoft
            )
            statusPill(
                text: lf("dup_ai.drawer.pill_hold", Int64(audit.legalHoldGroupCount)),
                fg: palette.accentDanger,
                bg: palette.accentDangerSoft
            )

            Spacer(minLength: 4)

            factGuardBadge(audit.factCheck)
        }

        let highlights = previewFindings(from: audit)
        if !highlights.isEmpty {
            VStack(alignment: .leading, spacing: 5) {
                Text(l("dup_ai.drawer.flagged_preview_title"))
                    .plumeFont(PlumeTypography.timestamp)
                    .fontWeight(.semibold)
                    .foregroundStyle(palette.inkSecondary)

                ForEach(highlights) { finding in
                    highlightRow(finding)
                }
            }
            .padding(.top, 2)
        }

        HStack(spacing: PlumeMetrics.space2) {
            let hasSafe = !audit.safeRedundantMessageIds.isEmpty
            let safeSizeStr = DuplicateScanReport.formattedBytes(audit.safeReclaimableBytes, localeCode: localeCode)
            Button(action: onCleanSafeOnly) {
                HStack(spacing: 4) {
                    if isCleaning {
                        ProgressView().controlSize(.mini)
                    } else {
                        Image(systemName: "checkmark.shield")
                            .font(.system(size: 11, weight: .semibold))
                    }
                    Text(
                        hasSafe
                            ? lf("dup_ai.drawer.cta_clean_safe", Int64(audit.safeRedundantMessageIds.count), safeSizeStr)
                            : l("dup_ai.drawer.cta_no_safe")
                    )
                }
            }
            .buttonStyle(SettingsActionButtonStyle(variant: .primary, compact: true))
            .disabled(!hasSafe || isCleaning || isLoading)
            .fixedSize(horizontal: true, vertical: false)

            Spacer(minLength: 6)

            PlumeSubtlePillButton(
                title: l("dup_ai.drawer.cta_open_studio"),
                systemImage: "sparkles.rectangle.stack",
                prominentTint: palette.accentAi,
                horizontalPadding: 10,
                isDisabled: report == nil || (report?.isEmpty ?? true)
            ) {
                onOpenStudio()
            }
            .fixedSize(horizontal: true, vertical: false)
        }
        .padding(.top, 2)
    }

    private func previewFindings(from audit: DuplicateAiAuditReport) -> [DuplicateAiGroupFinding] {
        let prioritized = audit.findings.sorted { lhs, rhs in
            let lhsPriority = (lhs.verdict != .safeToPurge ? 2 : 0) + (!lhs.translatedSubject.isEmpty ? 1 : 0)
            let rhsPriority = (rhs.verdict != .safeToPurge ? 2 : 0) + (!rhs.translatedSubject.isEmpty ? 1 : 0)
            if lhsPriority != rhsPriority {
                return lhsPriority > rhsPriority
            }
            return lhs.reclaimableBytes > rhs.reclaimableBytes
        }
        return Array(prioritized.prefix(3))
    }

    private func highlightRow(_ finding: DuplicateAiGroupFinding) -> some View {
        let group = report?.groups.first { $0.dedupKey == finding.dedupKey }
        let subject = group?.subject ?? finding.dedupKey
        let (fg, bg) = verdictColors(finding.verdict)

        return VStack(alignment: .leading, spacing: 3) {
            HStack(spacing: 6) {
                Label(
                    finding.verdict.localizedShortLabel(localeCode: localeCode),
                    systemImage: finding.verdict.systemImage
                )
                .font(.system(size: 10, weight: .semibold))
                .foregroundStyle(fg)
                .padding(.horizontal, 6)
                .padding(.vertical, 2)
                .background(Capsule(style: .continuous).fill(bg))
                .fixedSize(horizontal: true, vertical: false)

                Text(subject)
                    .plumeFont(PlumeTypography.caption)
                    .fontWeight(.medium)
                    .foregroundStyle(palette.inkPrimary)
                    .lineLimit(1)

                Spacer(minLength: 4)

                Text(DuplicateScanReport.formattedBytes(finding.reclaimableBytes, localeCode: localeCode))
                    .plumeFont(PlumeTypography.timestamp)
                    .foregroundStyle(palette.inkTertiary)
                    .fixedSize(horizontal: true, vertical: false)
            }

            if !finding.translatedSubject.isEmpty {
                HStack(spacing: 4) {
                    Text(l("dup_ai.drawer.translated_prefix"))
                        .font(.system(size: 10.5, weight: .semibold))
                        .foregroundStyle(palette.accentAi)
                    Text(finding.translatedSubject)
                        .plumeFont(PlumeTypography.timestamp)
                        .foregroundStyle(palette.inkPrimary)
                        .lineLimit(1)
                }
            }

            Text(finding.rationale)
                .plumeFont(PlumeTypography.timestamp)
                .foregroundStyle(palette.inkSecondary)
                .lineLimit(2)
        }
        .padding(.horizontal, 8)
        .padding(.vertical, 6)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(
            PlumeMetrics.roundedShape(PlumeMetrics.radiusSm)
                .fill(palette.surfaceSubtle.opacity(0.8))
        )
    }

    private var aiDisabledBanner: some View {
        HStack(spacing: 8) {
            Image(systemName: "info.circle.fill")
                .font(.system(size: 11.5, weight: .semibold))
                .foregroundStyle(palette.accentAi)
            VStack(alignment: .leading, spacing: 1) {
                Text(l("dup_ai.drawer.ai_off_title"))
                    .plumeFont(PlumeTypography.caption)
                    .fontWeight(.semibold)
                    .foregroundStyle(palette.inkPrimary)
                Text(l("dup_ai.drawer.ai_off_desc"))
                    .plumeFont(PlumeTypography.timestamp)
                    .foregroundStyle(palette.inkSecondary)
                    .lineLimit(2)
            }
            Spacer(minLength: 6)
            Button(l("dup_ai.drawer.open_settings"), action: onOpenAiSettings)
                .buttonStyle(SettingsActionButtonStyle(variant: .secondary, compact: true))
                .fixedSize(horizontal: true, vertical: false)
        }
        .padding(7)
        .background(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm).fill(palette.accentAiSoft.opacity(0.65)))
    }

    private func errorBanner(_ message: String) -> some View {
        HStack(spacing: 6) {
            Image(systemName: "exclamationmark.triangle.fill")
                .font(.system(size: 11))
                .foregroundStyle(palette.accentDanger)
            Text(message)
                .plumeFont(PlumeTypography.timestamp)
                .foregroundStyle(palette.accentDanger)
                .lineLimit(2)
        }
        .padding(.horizontal, 8)
        .padding(.vertical, 5)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm).fill(palette.accentDangerSoft))
    }

    private func sourceBadge(for audit: DuplicateAiAuditReport) -> some View {
        let key: String
        let fg: Color
        let bg: Color
        if audit.isFromCache {
            key = "dup_ai.drawer.badge_cached"
            fg = palette.accentPrimary
            bg = palette.accentPrimarySoft
        } else if audit.isDemoFallback {
            key = "dup_ai.drawer.badge_demo"
            fg = palette.accentAi
            bg = palette.accentAiSoft
        } else if isAiEnabled {
            key = "dup_ai.drawer.badge_live"
            fg = palette.accentSuccess
            bg = palette.accentSuccessSoft
        } else {
            key = "dup_ai.drawer.badge_local"
            fg = palette.inkSecondary
            bg = palette.surfaceSubtle
        }
        return Text(l(key))
            .font(.system(size: 10, weight: .semibold))
            .foregroundStyle(fg)
            .padding(.horizontal, 6)
            .padding(.vertical, 2)
            .background(Capsule(style: .continuous).fill(bg))
            .fixedSize(horizontal: true, vertical: false)
    }

    private func factGuardBadge(_ check: DuplicateAiFactCheck) -> some View {
        let bytesStr = DuplicateScanReport.formattedBytes(check.verifiedReclaimableBytes, localeCode: localeCode)
        let text = check.passed
            ? lf("dup_ai.drawer.fact_ok", Int64(check.verifiedGroupCount), Int64(check.verifiedGroupCount), bytesStr)
            : lf("dup_ai.drawer.fact_warn", Int64(max(1, check.warnings.count)))
        let fg = check.passed ? palette.accentSuccess : palette.accentWarning
        let bg = check.passed ? palette.accentSuccessSoft : palette.accentWarningSoft
        return HStack(spacing: 4) {
            Image(systemName: check.passed ? "checkmark.seal.fill" : "exclamationmark.shield.fill")
                .font(.system(size: 10))
            Text(text)
                .font(.system(size: 10, weight: .medium))
                .monospacedDigit()
        }
        .foregroundStyle(fg)
        .padding(.horizontal, 6)
        .padding(.vertical, 2)
        .background(Capsule(style: .continuous).fill(bg))
        .fixedSize(horizontal: true, vertical: false)
    }

    private func statusPill(text: String, fg: Color, bg: Color) -> some View {
        Text(text)
            .font(.system(size: 10.5, weight: .semibold))
            .monospacedDigit()
            .foregroundStyle(fg)
            .padding(.horizontal, 7)
            .padding(.vertical, 2.5)
            .background(Capsule(style: .continuous).fill(bg))
            .fixedSize(horizontal: true, vertical: false)
    }

    private func verdictColors(_ verdict: DuplicateAiSafetyVerdict) -> (Color, Color) {
        switch verdict {
        case .safeToPurge: (palette.accentSuccess, palette.accentSuccessSoft)
        case .reviewDivergence: (palette.accentWarning, palette.accentWarningSoft)
        case .bilingualOrContextKeep: (palette.accentPrimary, palette.accentPrimarySoft)
        case .legalOrStarredHold: (palette.accentDanger, palette.accentDangerSoft)
        }
    }
}
