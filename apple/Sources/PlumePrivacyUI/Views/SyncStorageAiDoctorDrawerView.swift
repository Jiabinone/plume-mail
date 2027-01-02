import PlumeAppCore
import PlumeModels
import PlumePrivacyKit
import SwiftUI

/// Compact collapsible inline AI Doctor card placed at the top of `StorageAndSyncHealthView`.
package struct SyncStorageAiDoctorDrawerView: View {
    package let report: SyncStorageAiDiagnosticReport?
    package let isLoading: Bool
    package let errorMessage: String?
    package let isAiEnabled: Bool
    package let isDemoActive: Bool
    package let localeCode: String

    @Binding package var isExpanded: Bool
    package let onRunDiagnosis: () -> Void
    package let onOpenStudio: () -> Void

    @Environment(\.plumePalette) private var palette
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private var isZh: Bool { AppLanguage.from(code: localeCode) == .zhHans }

    private func l(_ key: String) -> String {
        SyncStorageAiDoctorL10n.string(key, localeCode: localeCode)
    }

    private func lf(_ key: String, _ args: CVarArg...) -> String {
        SyncStorageAiDoctorL10n.formatArgs(key, localeCode: localeCode, arguments: args)
    }

    package init(
        report: SyncStorageAiDiagnosticReport?,
        isLoading: Bool,
        errorMessage: String?,
        isAiEnabled: Bool,
        isDemoActive: Bool,
        localeCode: String,
        isExpanded: Binding<Bool>,
        onRunDiagnosis: @escaping () -> Void,
        onOpenStudio: @escaping () -> Void
    ) {
        self.report = report
        self.isLoading = isLoading
        self.errorMessage = errorMessage
        self.isAiEnabled = isAiEnabled
        self.isDemoActive = isDemoActive
        self.localeCode = localeCode
        self._isExpanded = isExpanded
        self.onRunDiagnosis = onRunDiagnosis
        self.onOpenStudio = onOpenStudio
    }

    package var body: some View {
        SettingsSectionCard(
            title: l("sync_doctor_ai.drawer.section_title"),
            headerAccessory: {
                headerControls
            }
        ) {
            VStack(alignment: .leading, spacing: PlumeMetrics.space2) {
                summaryStrip

                if let errorMessage, !errorMessage.isEmpty {
                    HStack(spacing: 6) {
                        Image(systemName: "exclamationmark.triangle.fill")
                            .font(.system(size: 11, weight: .semibold))
                            .foregroundStyle(palette.accentWarning)
                        Text(errorMessage)
                            .plumeFont(PlumeTypography.caption)
                            .foregroundStyle(palette.inkSecondary)
                            .lineLimit(2)
                    }
                    .padding(.horizontal, 8)
                    .padding(.vertical, 5)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .background(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm).fill(palette.accentWarningSoft))
                }

                if isExpanded {
                    expandedContent
                }
            }
        }
    }

    private var headerControls: some View {
        HStack(spacing: 6) {
            PlumeSubtlePillButton(
                title: l("sync_doctor_ai.drawer.run_diagnosis_short"),
                systemImage: "arrow.clockwise",
                horizontalPadding: 8,
                isLoading: isLoading
            ) {
                onRunDiagnosis()
            }
            .help(l("sync_doctor_ai.drawer.run_diagnosis"))
            .fixedSize(horizontal: true, vertical: false)

            Button {
                onOpenStudio()
            } label: {
                HStack(spacing: 4) {
                    Image(systemName: "sparkles")
                        .font(.system(size: 10.5, weight: .semibold))
                    Text(l("sync_doctor_ai.drawer.open_studio_short"))
                        .plumeFont(PlumeTypography.caption)
                        .fontWeight(.semibold)
                        .lineLimit(1)
                }
            }
            .buttonStyle(SettingsActionButtonStyle(variant: .primary, compact: true))
            .help(l("sync_doctor_ai.drawer.open_studio"))
            .fixedSize(horizontal: true, vertical: false)

            PlumeIconButton(
                systemImage: isExpanded ? "chevron.up" : "chevron.down",
                size: 22,
                iconSize: 10.5,
                helpText: l(isExpanded ? "sync_doctor_ai.drawer.collapse" : "sync_doctor_ai.drawer.expand"),
                accessibilityLabelText: l(isExpanded ? "sync_doctor_ai.drawer.collapse" : "sync_doctor_ai.drawer.expand")
            ) {
                PlumeMotion.perform(PlumeMotion.snappy, reduceMotion: reduceMotion) {
                    isExpanded.toggle()
                }
            }
        }
    }

    @ViewBuilder
    private var summaryStrip: some View {
        if let report {
            VStack(alignment: .leading, spacing: PlumeMetrics.space2) {
                HStack(spacing: PlumeMetrics.space2) {
                    summaryGradeIcon(for: report.grade)
                    summaryStatusPills(for: report)
                    Spacer(minLength: 6)
                    sourceBadge(for: report)
                }

                VStack(alignment: .leading, spacing: 4) {
                    Text(isZh ? report.summaryZh : report.summaryEn)
                        .plumeFont(PlumeTypography.callout)
                        .foregroundStyle(palette.inkPrimary)
                        .lineSpacing(2)
                        .lineLimit(isExpanded ? nil : 2)
                        .fixedSize(horizontal: false, vertical: true)

                    if let top = report.storageRecommendations.first {
                        let topName = top.segmentLabel(localeCode: localeCode)
                        let topSize = PlumeByteFormatter.format(top.bytes, localeCode: localeCode)
                        HStack(spacing: 5) {
                            Image(systemName: "externaldrive")
                                .font(.system(size: 10.5, weight: .medium))
                                .foregroundStyle(palette.inkSecondary)
                            Text(lf("sync_doctor_ai.drawer.top_driver", topName, topSize, Int64(top.sharePercent)))
                                .plumeFont(PlumeTypography.caption)
                                .foregroundStyle(palette.inkSecondary)
                                .lineLimit(1)
                                .truncationMode(.tail)
                        }
                    }
                }
            }
        } else {
            HStack(spacing: PlumeMetrics.space2) {
                summaryGradeIcon(for: nil)
                if isLoading {
                    ProgressView().controlSize(.mini)
                    Text(l("sync_doctor_ai.drawer.loading"))
                        .plumeFont(PlumeTypography.caption)
                        .foregroundStyle(palette.inkSecondary)
                        .fixedSize(horizontal: false, vertical: true)
                    Spacer(minLength: 0)
                } else {
                    Text(l("sync_doctor_ai.drawer.empty"))
                        .plumeFont(PlumeTypography.caption)
                        .foregroundStyle(palette.inkSecondary)
                        .fixedSize(horizontal: false, vertical: true)
                    Spacer(minLength: 0)
                }
            }
        }
    }

    private func summaryGradeIcon(for grade: SyncStorageAiHealthGrade?) -> some View {
        Image(systemName: grade?.systemImage ?? "stethoscope")
            .font(.system(size: 13, weight: .semibold))
            .foregroundStyle(gradeColor(grade))
            .frame(width: 26, height: 26)
            .background(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm).fill(gradeSoftBackground(grade)))
    }

    @ViewBuilder
    private func summaryStatusPills(for report: SyncStorageAiDiagnosticReport) -> some View {
        pill(
            "\(lf("sync_doctor_ai.drawer.score_badge", Int64(report.healthScore))) · \(report.grade.localizedTitle(localeCode: localeCode))",
            fg: gradeColor(report.grade),
            bg: gradeSoftBackground(report.grade)
        )

        if report.failingAccountCount > 0 {
            pill(
                lf("sync_doctor_ai.drawer.failing_pill", Int64(report.failingAccountCount)),
                fg: palette.accentDanger,
                bg: palette.accentDangerSoft
            )
        }

        if report.backoffAccountCount > 0 {
            pill(
                lf("sync_doctor_ai.drawer.backoff_pill", Int64(report.backoffAccountCount)),
                fg: palette.accentWarning,
                bg: palette.accentWarningSoft
            )
        }

        if report.failingAccountCount == 0 && report.backoffAccountCount == 0 {
            pill(
                l("sync_doctor_ai.drawer.all_synced_pill"),
                fg: palette.accentSuccess,
                bg: palette.accentSuccessSoft
            )
        }
    }

    @ViewBuilder
    private var expandedContent: some View {
        if let report {
            let boxFill = palette.isDark
                ? palette.surfaceCardElevated.opacity(0.85)
                : palette.surfaceSubtle.opacity(0.75)
            VStack(alignment: .leading, spacing: PlumeMetrics.space2 + 2) {
                SettingsRowDivider()

                let counterpart = isZh ? report.summaryEn : report.summaryZh
                Text(counterpart)
                    .plumeFont(PlumeTypography.caption)
                    .foregroundStyle(palette.inkSecondary)
                    .lineSpacing(2)
                    .fixedSize(horizontal: false, vertical: true)
                    .padding(.horizontal, 10)
                    .padding(.vertical, 7)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .background(
                        PlumeMetrics.roundedShape(PlumeMetrics.radiusSm)
                            .fill(boxFill)
                    )
                    .overlay(
                        PlumeMetrics.roundedShape(PlumeMetrics.radiusSm)
                            .strokeBorder(palette.borderSubtle, lineWidth: 0.75)
                    )

                let flagged = report.accountDiagnoses.filter { $0.state == .error || $0.state == .backoff }
                if !flagged.isEmpty {
                    VStack(alignment: .leading, spacing: 6) {
                        Text(l("sync_doctor_ai.drawer.preview_accounts"))
                            .plumeFont(PlumeTypography.sectionHeader)
                            .foregroundStyle(palette.inkSecondary)

                        ForEach(flagged.prefix(2)) { acct in
                            HStack(alignment: .top, spacing: 8) {
                                Image(systemName: acct.category.systemImage)
                                    .font(.system(size: 11.5, weight: .semibold))
                                    .foregroundStyle(acct.state == .error ? palette.accentDanger : palette.accentWarning)
                                    .padding(.top, 2)

                                VStack(alignment: .leading, spacing: 3) {
                                    HStack(spacing: 6) {
                                        Text(acct.displayName)
                                            .plumeFont(PlumeTypography.caption)
                                            .fontWeight(.semibold)
                                            .foregroundStyle(palette.inkPrimary)
                                        pill(
                                            acct.displayProtocolName,
                                            fg: palette.inkSecondary,
                                            bg: palette.isDark ? palette.surfaceHover : palette.surfaceCardElevated
                                        )
                                        pill(
                                            acct.category.localizedTitle(localeCode: localeCode),
                                            fg: palette.accentAi,
                                            bg: palette.accentAiSoft
                                        )
                                    }
                                    Text(isZh ? acct.rootCauseZh : acct.rootCauseEn)
                                        .plumeFont(PlumeTypography.caption)
                                        .foregroundStyle(palette.inkSecondary)
                                        .lineSpacing(1.5)
                                        .lineLimit(2)
                                        .fixedSize(horizontal: false, vertical: true)
                                }
                                Spacer(minLength: 0)
                            }
                            .padding(.horizontal, 10)
                            .padding(.vertical, 8)
                            .background(
                                PlumeMetrics.roundedShape(PlumeMetrics.radiusSm)
                                    .fill(boxFill)
                            )
                            .overlay(
                                PlumeMetrics.roundedShape(PlumeMetrics.radiusSm)
                                    .strokeBorder(palette.borderSubtle, lineWidth: 0.75)
                            )
                        }
                    }
                }

                if let top = report.storageRecommendations.first {
                    let topTitle = isZh ? top.titleZh : top.titleEn
                    let reclaimFmt = PlumeByteFormatter.format(top.estimatedReclaimBytes, localeCode: localeCode)
                    SettingsRowDivider()
                    HStack(spacing: 6) {
                        Image(systemName: "externaldrive.badge.checkmark")
                            .font(.system(size: 11.5, weight: .semibold))
                            .foregroundStyle(palette.accentPrimary)
                        Text(lf("sync_doctor_ai.drawer.preview_storage", topTitle, reclaimFmt))
                            .plumeFont(PlumeTypography.caption)
                            .foregroundStyle(palette.inkPrimary)
                            .lineLimit(2)
                            .fixedSize(horizontal: false, vertical: true)
                        Spacer(minLength: 0)
                        if report.redactedSecretCount > 0 {
                            pill(
                                lf("sync_doctor_ai.badge.redacted", Int64(report.redactedSecretCount)),
                                fg: palette.accentSuccess,
                                bg: palette.accentSuccessSoft
                            )
                        }
                    }
                }
            }
        }
    }

    private func sourceBadge(for report: SyncStorageAiDiagnosticReport) -> some View {
        let (label, fg, bg): (String, Color, Color) = if report.isFromCache {
            (l("sync_doctor_ai.badge.cached"), palette.accentPrimary, palette.accentPrimarySoft)
        } else if isDemoActive && !isAiEnabled {
            (l("sync_doctor_ai.badge.demo"), palette.accentAi, palette.accentAiSoft)
        } else if !report.isDemoFallback && isAiEnabled {
            (l("sync_doctor_ai.badge.live"), palette.accentSuccess, palette.accentSuccessSoft)
        } else {
            (l("sync_doctor_ai.badge.heuristic"), palette.inkSecondary, palette.surfaceSubtle)
        }
        return pill(label, fg: fg, bg: bg)
    }

    private func gradeColor(_ grade: SyncStorageAiHealthGrade?) -> Color {
        switch grade {
        case .healthy: palette.accentSuccess
        case .degraded: palette.accentWarning
        case .critical: palette.accentDanger
        case nil: palette.accentAi
        }
    }

    private func gradeSoftBackground(_ grade: SyncStorageAiHealthGrade?) -> Color {
        switch grade {
        case .healthy: palette.accentSuccessSoft
        case .degraded: palette.accentWarningSoft
        case .critical: palette.accentDangerSoft
        case nil: palette.accentAiSoft
        }
    }

    private func pill(_ text: String, fg: Color, bg: Color) -> some View {
        Text(text)
            .plumeFont(PlumeTypography.badgeCount)
            .foregroundStyle(fg)
            .lineLimit(1)
            .padding(.horizontal, 7)
            .padding(.vertical, 2)
            .background(Capsule(style: .continuous).fill(bg))
            .fixedSize(horizontal: true, vertical: false)
    }
}
