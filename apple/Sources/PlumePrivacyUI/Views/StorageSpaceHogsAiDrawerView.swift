import PlumeAppCore
import PlumeModels
import PlumePrivacyKit
import SwiftUI

/// Collapsible Plume Atelier AI Storage Retention Strategist drawer
/// embedded inside `StorageSpaceHogsCardView`.
struct StorageSpaceHogsAiDrawerView: View {
    let report: StorageSpaceHogsReport?
    let aiReport: StorageSpaceHogsAiReport?
    let isLoading: Bool
    let isEvicting: Bool
    let errorMessage: String?
    let isAiEnabled: Bool
    let isDemoActive: Bool
    let localeCode: String

    let onRefresh: () -> Void
    let onEvictSafeOnly: () -> Void
    let onOpenStudio: () -> Void
    let onOpenAiSettings: () -> Void
    let onCollapse: () -> Void

    @Environment(\.plumePalette) private var palette

    private func l(_ key: String) -> String {
        StorageSpaceHogsAiL10n.string(key, localeCode: localeCode)
    }

    private func lf(_ key: String, _ args: CVarArg...) -> String {
        StorageSpaceHogsAiL10n.formatArgs(key, localeCode: localeCode, arguments: args)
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

                if isLoading && aiReport == nil {
                    HStack(spacing: 8) {
                        ProgressView().controlSize(.small)
                        Text(l("hog_ai.drawer.loading"))
                            .plumeFont(PlumeTypography.caption)
                            .foregroundStyle(palette.inkSecondary)
                    }
                    .padding(.vertical, 4)
                } else if let aiReport {
                    reportBody(aiReport)
                } else {
                    Text(l("hog_ai.drawer.empty"))
                        .plumeFont(PlumeTypography.caption)
                        .foregroundStyle(palette.inkTertiary)
                }
            }
        }
    }

    private var headerRow: some View {
        ViewThatFits(in: .horizontal) {
            HStack(spacing: 6) {
                titleCluster
                Spacer(minLength: 6)
                headerControls
            }

            VStack(alignment: .leading, spacing: 6) {
                titleCluster
                HStack(spacing: 6) {
                    Spacer(minLength: 0)
                    headerControls
                }
            }
        }
    }

    private var titleCluster: some View {
        HStack(spacing: 6) {
            Image(systemName: "sparkles")
                .font(.system(size: 11.5, weight: .semibold))
                .foregroundStyle(palette.accentAi)
                .frame(width: 22, height: 22)
                .background(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm).fill(palette.accentAiSoft))

            Text(l("hog_ai.drawer.title"))
                .plumeFont(PlumeTypography.cardTitle)
                .foregroundStyle(palette.inkPrimary)
                .fixedSize(horizontal: true, vertical: false)

            if let aiReport {
                sourceBadge(for: aiReport)
            }
        }
    }

    @ViewBuilder
    private var headerControls: some View {
        PlumeSubtlePillButton(
            title: l("hog_ai.drawer.refresh"),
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
            helpText: l("hog_ai.drawer.collapse_help"),
            accessibilityLabelText: l("hog_ai.drawer.collapse_help"),
            action: onCollapse
        )
    }

    @ViewBuilder
    private func reportBody(_ audit: StorageSpaceHogsAiReport) -> some View {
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

        let safeBytesStr = StorageSpaceHogsReport.formattedBytes(audit.safeReclaimableBytes, localeCode: localeCode)
        let protBytesStr = StorageSpaceHogsReport.formattedBytes(audit.protectedOfflineBytes, localeCode: localeCode)

        ViewThatFits(in: .horizontal) {
            HStack(spacing: 6) {
                kpiPills(audit: audit, safeBytesStr: safeBytesStr, protBytesStr: protBytesStr)
                Spacer(minLength: 4)
                factGuardBadge(audit.factCheck)
            }

            VStack(alignment: .leading, spacing: 5) {
                HStack(spacing: 6) {
                    kpiPills(audit: audit, safeBytesStr: safeBytesStr, protBytesStr: protBytesStr)
                }
                factGuardBadge(audit.factCheck)
            }
        }

        let highlights = previewFindings(from: audit)
        if !highlights.isEmpty {
            VStack(alignment: .leading, spacing: 5) {
                Text(l("hog_ai.drawer.highlights_title"))
                    .plumeFont(PlumeTypography.timestamp)
                    .fontWeight(.semibold)
                    .foregroundStyle(palette.inkSecondary)

                ForEach(highlights) { finding in
                    highlightRow(finding)
                }
            }
            .padding(.top, 2)
        }

        ViewThatFits(in: .horizontal) {
            HStack(spacing: PlumeMetrics.space2) {
                evictSafeButton(audit: audit)
                Spacer(minLength: 6)
                openStudioButton
            }

            VStack(alignment: .leading, spacing: 6) {
                evictSafeButton(audit: audit)
                openStudioButton
            }
        }
        .padding(.top, 2)
    }

    @ViewBuilder
    private func kpiPills(
        audit: StorageSpaceHogsAiReport,
        safeBytesStr: String,
        protBytesStr: String
    ) -> some View {
        statusPill(
            text: lf("hog_ai.drawer.pill_safe", Int64(audit.safeCount), safeBytesStr),
            fg: palette.accentSuccess,
            bg: palette.accentSuccessSoft
        )
        statusPill(
            text: lf("hog_ai.drawer.pill_protected", Int64(audit.protectedCount), protBytesStr),
            fg: palette.accentWarning,
            bg: palette.accentWarningSoft
        )
        statusPill(
            text: lf("hog_ai.drawer.pill_senders", Int64(audit.senderAdvices.count)),
            fg: palette.accentPrimary,
            bg: palette.accentPrimarySoft
        )
    }

    private func evictSafeButton(audit: StorageSpaceHogsAiReport) -> some View {
        let hasSafe = !audit.safeToEvictMessageIds.isEmpty
        let safeSizeStr = StorageSpaceHogsReport.formattedBytes(audit.safeReclaimableBytes, localeCode: localeCode)
        return Button(action: onEvictSafeOnly) {
            HStack(spacing: 4) {
                if isEvicting {
                    ProgressView().controlSize(.mini)
                } else {
                    Image(systemName: "checkmark.shield")
                        .font(.system(size: 11, weight: .semibold))
                }
                Text(
                    hasSafe
                        ? lf("hog_ai.drawer.cta_evict_safe", Int64(audit.safeToEvictMessageIds.count), safeSizeStr)
                        : l("hog_ai.drawer.cta_no_safe")
                )
            }
        }
        .buttonStyle(SettingsActionButtonStyle(variant: .primary, compact: true))
        .disabled(!hasSafe || isEvicting || isLoading)
        .fixedSize(horizontal: true, vertical: false)
    }

    private var openStudioButton: some View {
        PlumeSubtlePillButton(
            title: l("hog_ai.drawer.cta_open_studio"),
            systemImage: "sparkles.rectangle.stack",
            prominentTint: palette.accentAi,
            horizontalPadding: 10,
            isDisabled: report == nil || (report?.isEmpty ?? true)
        ) {
            onOpenStudio()
        }
        .fixedSize(horizontal: true, vertical: false)
    }

    private func previewFindings(from audit: StorageSpaceHogsAiReport) -> [StorageHogMessageFinding] {
        let prioritized = audit.findings.sorted { lhs, rhs in
            let lhsScore = (!lhs.translatedSubject.isEmpty ? 4 : 0)
                + (lhs.verdict == .keepOfflineCritical ? 3 : (lhs.verdict == .safeToEvictNow ? 2 : 1))
            let rhsScore = (!rhs.translatedSubject.isEmpty ? 4 : 0)
                + (rhs.verdict == .keepOfflineCritical ? 3 : (rhs.verdict == .safeToEvictNow ? 2 : 1))
            if lhsScore != rhsScore {
                return lhsScore > rhsScore
            }
            return lhs.totalBytes > rhs.totalBytes
        }
        return Array(prioritized.prefix(3))
    }

    private func highlightRow(_ finding: StorageHogMessageFinding) -> some View {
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

                Text(finding.originalSubject)
                    .plumeFont(PlumeTypography.caption)
                    .fontWeight(.medium)
                    .foregroundStyle(palette.inkPrimary)
                    .lineLimit(1)

                Spacer(minLength: 4)

                Text(StorageSpaceHogsReport.formattedBytes(finding.totalBytes, localeCode: localeCode))
                    .plumeFont(PlumeTypography.timestamp)
                    .foregroundStyle(palette.inkTertiary)
                    .monospacedDigit()
                    .fixedSize(horizontal: true, vertical: false)
            }

            if !finding.translatedSubject.isEmpty {
                HStack(spacing: 4) {
                    Text(l("hog_ai.drawer.translated_prefix"))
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
                Text(l("hog_ai.drawer.ai_off_title"))
                    .plumeFont(PlumeTypography.caption)
                    .fontWeight(.semibold)
                    .foregroundStyle(palette.inkPrimary)
                Text(l("hog_ai.drawer.ai_off_desc"))
                    .plumeFont(PlumeTypography.timestamp)
                    .foregroundStyle(palette.inkSecondary)
                    .lineLimit(2)
            }
            Spacer(minLength: 6)
            Button(l("hog_ai.drawer.open_settings"), action: onOpenAiSettings)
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

    private func sourceBadge(for audit: StorageSpaceHogsAiReport) -> some View {
        let key: String
        let fg: Color
        let bg: Color
        if audit.isFromCache {
            key = "hog_ai.drawer.badge_cached"
            fg = palette.accentPrimary
            bg = palette.accentPrimarySoft
        } else if audit.isDemoFallback {
            key = "hog_ai.drawer.badge_demo"
            fg = palette.accentAi
            bg = palette.accentAiSoft
        } else if isAiEnabled {
            key = "hog_ai.drawer.badge_live"
            fg = palette.accentSuccess
            bg = palette.accentSuccessSoft
        } else {
            key = "hog_ai.drawer.badge_local"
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

    private func factGuardBadge(_ check: StorageHogFactCheck) -> some View {
        let bytesStr = StorageSpaceHogsReport.formattedBytes(check.verifiedTotalBytes, localeCode: localeCode)
        let text = check.passed
            ? lf("hog_ai.drawer.fact_ok", Int64(check.verifiedMessageCount), Int64(check.verifiedMessageCount), bytesStr)
            : lf("hog_ai.drawer.fact_warn", Int64(max(1, check.warnings.count)))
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

    private func verdictColors(_ verdict: StorageHogRetentionVerdict) -> (Color, Color) {
        switch verdict {
        case .safeToEvictNow: (palette.accentSuccess, palette.accentSuccessSoft)
        case .archiveBeforeEvict: (palette.accentOtp, palette.accentOtpSoft)
        case .keepOfflineCritical: (palette.accentDanger, palette.accentDangerSoft)
        case .reviewLargeAttachments: (palette.accentWarning, palette.accentWarningSoft)
        }
    }
}
