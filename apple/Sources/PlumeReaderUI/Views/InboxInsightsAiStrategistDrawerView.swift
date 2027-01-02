import PlumeAppCore
import PlumeModels
import PlumeReaderKit
import SwiftUI

/// Collapsible Plume Atelier drawer inside `InboxInsightsSheetView` displaying the
/// AI Executive Strategist health grade, bilingual diagnosis, typed bottleneck cards
/// with 1-click Filter/VIP actions, Focus Rhythm Playbook, and Digest Studio launcher.
struct InboxInsightsAiStrategistDrawerView: View {
    let report: InboxInsightsAiAuditReport?
    let isLoading: Bool
    let errorMessage: String?
    let isAiEnabled: Bool
    let isDemoActive: Bool
    let localeCode: String

    @Binding var outputLanguage: TranslationTargetLanguage
    @Binding var showBilingual: Bool

    let isSenderVip: (String) -> Bool
    let onRefresh: () -> Void
    let onFilterSender: (String) -> Void
    let onToggleVip: (_ senderAddr: String, _ displayName: String?) -> Void
    let onOpenDigestStudio: (InboxInsightsAiDigestKind) -> Void
    let onOpenAiSettings: () -> Void
    let onClose: () -> Void

    @Environment(\.plumePalette) private var palette
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private func s(_ key: String) -> String {
        InboxInsightsAiL10n.string(key, localeCode: localeCode)
    }

    var body: some View {
        VStack(alignment: .leading, spacing: PlumeMetrics.space2 + 2) {
            headerBar

            if isLoading && report == nil {
                loadingState
            } else if let errorMessage, report == nil {
                errorState(errorMessage)
            } else if let report {
                reportContent(report)
            } else {
                emptyState
            }
        }
        .padding(12)
        .background(
            PlumeMetrics.roundedShape(PlumeMetrics.radiusMd)
                .fill(palette.surfaceCard)
        )
        .overlay(
            PlumeMetrics.roundedShape(PlumeMetrics.radiusMd)
                .strokeBorder(palette.accentAi.opacity(palette.isDark ? 0.34 : 0.24), lineWidth: 1)
        )
    }

    // MARK: - Header

    private var headerBar: some View {
        HStack(spacing: 8) {
            ZStack {
                PlumeMetrics.roundedShape(PlumeMetrics.radiusSm)
                    .fill(palette.accentAiSoft)
                Image(systemName: "sparkles")
                    .font(.system(size: 11, weight: .semibold))
                    .foregroundStyle(palette.accentAi)
            }
            .frame(width: 24, height: 24)

            VStack(alignment: .leading, spacing: 1) {
                HStack(spacing: 6) {
                    Text(s("insights_ai.drawer.title"))
                        .plumeFont(PlumeTypography.caption)
                        .fontWeight(.semibold)
                        .foregroundStyle(palette.inkPrimary)
                    if let report {
                        provenanceBadge(report)
                    }
                }
                Text(s("insights_ai.drawer.subtitle"))
                    .plumeFont(PlumeTypography.timestamp)
                    .foregroundStyle(palette.inkTertiary)
            }

            Spacer(minLength: 4)

            Menu {
                ForEach(TranslationTargetLanguage.allCases) { lang in
                    Button {
                        outputLanguage = lang
                    } label: {
                        HStack {
                            Text(lang.nativeName)
                            if lang == outputLanguage {
                                Image(systemName: "checkmark")
                            }
                        }
                    }
                }
            } label: {
                HStack(spacing: 4) {
                    Image(systemName: "globe")
                        .font(.system(size: 9.5, weight: .semibold))
                    Text(outputLanguage.nativeName)
                        .font(.system(size: 10.5, weight: .medium))
                        .lineLimit(1)
                }
                .foregroundStyle(palette.inkPrimary)
                .padding(.horizontal, 7)
                .padding(.vertical, 3.5)
                .background(PlumeMetrics.roundedShape(PlumeMetrics.radiusXs).fill(palette.surfaceSubtle))
                .overlay(PlumeMetrics.roundedShape(PlumeMetrics.radiusXs).strokeBorder(palette.borderSubtle, lineWidth: 0.75))
            }
            .menuStyle(.borderlessButton)
            .fixedSize()

            if report?.secondarySummary != nil {
                Button {
                    PlumeMotion.perform(PlumeMotion.snappy, reduceMotion: reduceMotion) {
                        showBilingual.toggle()
                    }
                } label: {
                    Text(s("insights_ai.drawer.bilingual"))
                        .font(.system(size: 10.5, weight: showBilingual ? .semibold : .medium))
                        .foregroundStyle(showBilingual ? palette.accentAi : palette.inkSecondary)
                        .padding(.horizontal, 7)
                        .padding(.vertical, 3.5)
                        .background(Capsule().fill(showBilingual ? palette.accentAiSoft : palette.surfaceSubtle))
                        .overlay(
                            Capsule().strokeBorder(
                                showBilingual ? palette.accentAi.opacity(0.35) : palette.borderSubtle,
                                lineWidth: 0.75
                            )
                        )
                }
                .buttonStyle(.plain)
                .focusEffectDisabled()
                .help(s("insights_ai.drawer.bilingual_help"))
            }

            Button {
                onOpenDigestStudio(.weeklyOpsDigest)
            } label: {
                HStack(spacing: 4) {
                    Image(systemName: "doc.text.magnifyingglass")
                        .font(.system(size: 10, weight: .semibold))
                    Text(s("insights_ai.drawer.open_studio"))
                        .font(.system(size: 10.5, weight: .semibold))
                        .lineLimit(1)
                }
                .foregroundStyle(palette.inkOnAccent)
                .padding(.horizontal, 8.5)
                .padding(.vertical, 4)
                .background(Capsule().fill(palette.accentPrimary))
            }
            .buttonStyle(PlumePressButtonStyle())
            .focusEffectDisabled()

            PlumeIconButton(
                systemImage: "arrow.clockwise",
                isDisabled: isLoading,
                size: 22,
                iconSize: 10,
                helpText: s("insights_ai.drawer.refresh"),
                accessibilityLabelText: s("insights_ai.drawer.refresh"),
                action: onRefresh
            )

            PlumeIconButton(
                systemImage: "chevron.up",
                size: 22,
                iconSize: 10,
                helpText: s("insights_ai.drawer.close"),
                accessibilityLabelText: s("insights_ai.drawer.close"),
                action: onClose
            )
        }
    }

    private func provenanceBadge(_ report: InboxInsightsAiAuditReport) -> some View {
        let label: String
        let fg: Color
        let bg: Color
        if report.isDemoFallback {
            label = s("insights_ai.drawer.badge.demo")
            fg = palette.accentAi
            bg = palette.accentAiSoft
        } else if report.isHeuristicFallback {
            label = s("insights_ai.drawer.badge.heuristic")
            fg = palette.accentWarning
            bg = palette.accentWarningSoft
        } else if report.fromCache {
            label = s("insights_ai.drawer.badge.cached")
            fg = palette.accentOtp
            bg = palette.accentOtpSoft
        } else {
            label = s("insights_ai.drawer.badge.live")
            fg = palette.accentSuccess
            bg = palette.accentSuccessSoft
        }

        return Text(label)
            .font(.system(size: 9.5, weight: .semibold))
            .foregroundStyle(fg)
            .padding(.horizontal, 6)
            .padding(.vertical, 1.5)
            .background(Capsule().fill(bg))
    }

    // MARK: - Loading / Error / Empty

    private var loadingState: some View {
        HStack(spacing: 8) {
            if reduceMotion {
                Circle().fill(palette.accentAi).frame(width: 6, height: 6)
            } else {
                ProgressView().controlSize(.mini).scaleEffect(0.8)
            }
            Text(s("insights_ai.drawer.loading"))
                .plumeFont(PlumeTypography.caption)
                .foregroundStyle(palette.inkSecondary)
        }
        .padding(.vertical, 6)
    }

    private func errorState(_ message: String) -> some View {
        HStack(spacing: 8) {
            Image(systemName: "exclamationmark.triangle.fill")
                .font(.system(size: 11, weight: .semibold))
                .foregroundStyle(palette.accentDanger)
            Text(message)
                .plumeFont(PlumeTypography.caption)
                .foregroundStyle(palette.accentDanger)
                .lineLimit(2)
            Spacer(minLength: 4)
            PlumeSubtlePillButton(title: s("insights_ai.drawer.retry"), horizontalPadding: 8, action: onRefresh)
        }
        .padding(8)
        .background(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm).fill(palette.accentDangerSoft))
    }

    private var emptyState: some View {
        HStack(spacing: 8) {
            Text(s("insights_ai.drawer.empty"))
                .plumeFont(PlumeTypography.caption)
                .foregroundStyle(palette.inkSecondary)
            Spacer(minLength: 4)
            PlumeSubtlePillButton(title: s("insights_ai.drawer.refresh"), systemImage: "sparkles", horizontalPadding: 8, action: onRefresh)
        }
    }

    // MARK: - Report Body

    @ViewBuilder
    private func reportContent(_ report: InboxInsightsAiAuditReport) -> some View {
        if report.isHeuristicFallback && !isAiEnabled && !isDemoActive {
            HStack(spacing: 8) {
                Image(systemName: "sparkles")
                    .font(.system(size: 10.5))
                    .foregroundStyle(palette.accentAi)
                Text(s("insights_ai.drawer.ai_disabled"))
                    .font(.system(size: 11))
                    .foregroundStyle(palette.inkSecondary)
                    .fixedSize(horizontal: false, vertical: true)
                Spacer(minLength: 4)
                PlumeSubtlePillButton(
                    title: s("insights_ai.drawer.open_settings"),
                    prominentTint: palette.accentPrimary,
                    horizontalPadding: 8,
                    action: onOpenAiSettings
                )
            }
            .padding(7)
            .background(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm).fill(palette.surfaceSubtle))
        }

        // Grade + Bilingual Executive Diagnosis
        HStack(alignment: .top, spacing: 10) {
            let gradeTint = gradeColor(report.grade)
            VStack(spacing: 1) {
                Text(report.grade.rawValue)
                    .font(.system(size: 19, weight: .bold, design: .rounded))
                    .foregroundStyle(gradeTint)
            }
            .frame(width: 40, height: 40)
            .background(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm).fill(gradeSoftColor(report.grade)))
            .overlay(
                PlumeMetrics.roundedShape(PlumeMetrics.radiusSm)
                    .strokeBorder(gradeTint.opacity(0.32), lineWidth: 1)
            )

            VStack(alignment: .leading, spacing: 4) {
                Text(report.headline)
                    .plumeFont(PlumeTypography.callout)
                    .fontWeight(.semibold)
                    .foregroundStyle(palette.inkPrimary)

                Text(report.executiveSummary)
                    .plumeFont(PlumeTypography.caption)
                    .foregroundStyle(palette.inkSecondary)
                    .fixedSize(horizontal: false, vertical: true)

                if showBilingual, let secondary = report.secondarySummary, !secondary.isEmpty {
                    Rectangle()
                        .fill(palette.borderSubtle)
                        .frame(height: 1)
                        .padding(.vertical, 2)
                    Text(secondary)
                        .font(.system(size: 11))
                        .foregroundStyle(palette.inkTertiary)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
        }

        // Bottleneck & Noise Audit Cards
        if !report.findings.isEmpty {
            VStack(alignment: .leading, spacing: 6) {
                Text(s("insights_ai.drawer.findings_section"))
                    .plumeFont(PlumeTypography.sectionHeader)
                    .foregroundStyle(palette.inkTertiary)

                ForEach(report.findings) { finding in
                    findingRow(finding)
                }
            }
        }

        // Focus Rhythm & Quiet-Hours Playbook
        if !report.playbook.isEmpty {
            VStack(alignment: .leading, spacing: 6) {
                Text(s("insights_ai.drawer.playbook_section"))
                    .plumeFont(PlumeTypography.sectionHeader)
                    .foregroundStyle(palette.inkTertiary)

                let columns = Array(
                    repeating: GridItem(.flexible(), spacing: 8),
                    count: min(3, max(1, report.playbook.count))
                )
                LazyVGrid(columns: columns, alignment: .leading, spacing: 8) {
                    ForEach(report.playbook) { step in
                        playbookCard(step)
                    }
                }
            }
        }
    }

    private func findingRow(_ finding: InboxInsightsAiFinding) -> some View {
        let sevTint = severityColor(finding.severity)
        return HStack(alignment: .top, spacing: 8) {
            Image(systemName: finding.kind.systemImage)
                .font(.system(size: 11, weight: .semibold))
                .foregroundStyle(sevTint)
                .frame(width: 22, height: 22)
                .background(PlumeMetrics.roundedShape(6).fill(sevTint.opacity(palette.isDark ? 0.18 : 0.12)))

            VStack(alignment: .leading, spacing: 2.5) {
                HStack(spacing: 6) {
                    Text(finding.title)
                        .plumeFont(PlumeTypography.caption)
                        .fontWeight(.semibold)
                        .foregroundStyle(palette.inkPrimary)
                    Text(finding.severity.localizedLabel(localeCode: localeCode))
                        .font(.system(size: 9.5, weight: .semibold))
                        .foregroundStyle(sevTint)
                        .padding(.horizontal, 5.5)
                        .padding(.vertical, 1)
                        .background(Capsule().fill(sevTint.opacity(palette.isDark ? 0.18 : 0.11)))
                }
                Text(finding.detail)
                    .plumeFont(PlumeTypography.timestamp)
                    .foregroundStyle(palette.inkSecondary)
                    .fixedSize(horizontal: false, vertical: true)
            }

            Spacer(minLength: 6)

            if let query = finding.senderFilterQuery, let addr = finding.targetSenderAddr {
                let isVip = isSenderVip(addr)
                HStack(spacing: 4) {
                    Button {
                        onFilterSender(query)
                    } label: {
                        Text(s("insights_ai.drawer.action.filter_sender"))
                            .font(.system(size: 10, weight: .medium))
                            .foregroundStyle(palette.inkPrimary)
                            .padding(.horizontal, 7)
                            .padding(.vertical, 3.5)
                            .background(Capsule().fill(palette.surfaceCard))
                            .overlay(Capsule().strokeBorder(palette.borderSubtle, lineWidth: 0.75))
                    }
                    .buttonStyle(PlumePressButtonStyle())
                    .focusEffectDisabled()

                    Button {
                        onToggleVip(addr, finding.targetSenderDisplay)
                    } label: {
                        Image(systemName: isVip ? "crown.fill" : "crown")
                            .font(.system(size: 10, weight: .semibold))
                            .foregroundStyle(isVip ? palette.accentStar : palette.inkSecondary)
                            .frame(width: 22, height: 22)
                            .background(Circle().fill(isVip ? palette.accentStarSoft : palette.surfaceCard))
                            .overlay(
                                Circle().strokeBorder(
                                    isVip ? palette.accentStar.opacity(0.35) : palette.borderSubtle,
                                    lineWidth: 0.75
                                )
                            )
                    }
                    .buttonStyle(PlumePressButtonStyle())
                    .focusEffectDisabled()
                    .accessibilityLabel(
                        s(isVip ? "insights_ai.drawer.action.remove_vip" : "insights_ai.drawer.action.mark_vip")
                    )
                }
            }
        }
        .padding(8)
        .background(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm).fill(palette.surfaceSubtle))
        .overlay(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm).strokeBorder(palette.borderSubtle, lineWidth: 0.8))
    }

    private func playbookCard(_ step: InboxInsightsAiPlaybookStep) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(step.windowLabel)
                .font(.system(size: 10, weight: .semibold, design: .monospaced))
                .foregroundStyle(palette.accentPrimary)
                .padding(.horizontal, 6)
                .padding(.vertical, 2)
                .background(Capsule().fill(palette.accentPrimarySoft))

            Text(step.title)
                .plumeFont(PlumeTypography.caption)
                .fontWeight(.semibold)
                .foregroundStyle(palette.inkPrimary)
                .lineLimit(1)

            Text(step.rationale)
                .font(.system(size: 10.5))
                .foregroundStyle(palette.inkSecondary)
                .fixedSize(horizontal: false, vertical: true)
        }
        .padding(8)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .background(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm).fill(palette.surfaceSubtle))
        .overlay(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm).strokeBorder(palette.borderSubtle, lineWidth: 0.8))
    }

    // MARK: - Styling

    private func gradeColor(_ grade: InboxInsightsAiHealthGrade) -> Color {
        switch grade {
        case .a: return palette.accentSuccess
        case .b: return palette.accentPrimary
        case .c: return palette.accentOtp
        case .d: return palette.accentWarning
        case .f: return palette.accentDanger
        }
    }

    private func gradeSoftColor(_ grade: InboxInsightsAiHealthGrade) -> Color {
        switch grade {
        case .a: return palette.accentSuccessSoft
        case .b: return palette.accentPrimarySoft
        case .c: return palette.accentOtpSoft
        case .d: return palette.accentWarningSoft
        case .f: return palette.accentDangerSoft
        }
    }

    private func severityColor(_ severity: InboxInsightsAiSeverity) -> Color {
        switch severity {
        case .high: return palette.accentDanger
        case .medium: return palette.accentWarning
        case .tip: return palette.accentPrimary
        }
    }
}
