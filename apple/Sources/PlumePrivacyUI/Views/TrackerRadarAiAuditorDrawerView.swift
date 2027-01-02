import PlumeAppCore
import PlumeModels
import PlumePrivacyKit
import SwiftUI

/// Collapsible Atelier AI Surveillance Auditor drawer inside `TrackerRadarSheetView`.
package struct TrackerRadarAiAuditorDrawerView: View {
    package let auditReport: TrackerAiAuditReport?
    package let radarReport: TrackerRadarReport
    package let busyDomains: Set<String>
    package let isLoading: Bool
    package let errorMessage: String?
    package let isAiEnabled: Bool
    package let isDemoActive: Bool
    package let localeCode: String

    @Binding package var targetLanguage: TranslationTargetLanguage
    @Binding package var showBilingualSummary: Bool

    package let onChangeLanguage: (TranslationTargetLanguage) -> Void
    package let onToggleBilingual: () -> Void
    package let onRefresh: () -> Void
    package let onCopyBrief: () -> Void
    package let onApplyPolicy: (TrackerAiPolicyRecommendation) -> Void
    package let onApplyAllHighRiskBlocks: () -> Void
    package let onDraftOptOut: (TrackerAiPolicyRecommendation) -> Void
    package let onOpenSettings: () -> Void
    package let onCollapse: () -> Void

    @Environment(\.plumePalette) private var palette

    private var hostsByName: [String: AttributedTrackerHost] {
        Dictionary(uniqueKeysWithValues: radarReport.hosts.map { ($0.host.lowercased(), $0) })
    }

    package init(
        auditReport: TrackerAiAuditReport?,
        radarReport: TrackerRadarReport,
        busyDomains: Set<String>,
        isLoading: Bool,
        errorMessage: String?,
        isAiEnabled: Bool,
        isDemoActive: Bool,
        localeCode: String,
        targetLanguage: Binding<TranslationTargetLanguage>,
        showBilingualSummary: Binding<Bool>,
        onChangeLanguage: @escaping (TranslationTargetLanguage) -> Void,
        onToggleBilingual: @escaping () -> Void,
        onRefresh: @escaping () -> Void,
        onCopyBrief: @escaping () -> Void,
        onApplyPolicy: @escaping (TrackerAiPolicyRecommendation) -> Void,
        onApplyAllHighRiskBlocks: @escaping () -> Void,
        onDraftOptOut: @escaping (TrackerAiPolicyRecommendation) -> Void,
        onOpenSettings: @escaping () -> Void,
        onCollapse: @escaping () -> Void
    ) {
        self.auditReport = auditReport
        self.radarReport = radarReport
        self.busyDomains = busyDomains
        self.isLoading = isLoading
        self.errorMessage = errorMessage
        self.isAiEnabled = isAiEnabled
        self.isDemoActive = isDemoActive
        self.localeCode = localeCode
        self._targetLanguage = targetLanguage
        self._showBilingualSummary = showBilingualSummary
        self.onChangeLanguage = onChangeLanguage
        self.onToggleBilingual = onToggleBilingual
        self.onRefresh = onRefresh
        self.onCopyBrief = onCopyBrief
        self.onApplyPolicy = onApplyPolicy
        self.onApplyAllHighRiskBlocks = onApplyAllHighRiskBlocks
        self.onDraftOptOut = onDraftOptOut
        self.onOpenSettings = onOpenSettings
        self.onCollapse = onCollapse
    }

    package var body: some View {
        PlumeGlassCard(
            cornerRadius: PlumeMetrics.radiusMd,
            padding: EdgeInsets(
                top: PlumeMetrics.space3,
                leading: PlumeMetrics.space3,
                bottom: PlumeMetrics.space3,
                trailing: PlumeMetrics.space3
            ),
            elevation: .card,
            accentBarColor: palette.accentAi
        ) {
            VStack(alignment: .leading, spacing: PlumeMetrics.space2 + 2) {
                drawerHeader

                if !isAiEnabled && !isDemoActive {
                    disabledAiStrip
                }

                if let errorMessage, !errorMessage.isEmpty {
                    errorStrip(errorMessage)
                }

                if isLoading {
                    loadingStrip
                } else if let auditReport {
                    ScrollView {
                        VStack(alignment: .leading, spacing: PlumeMetrics.space2 + 2) {
                            summaryCard(auditReport)

                            if !auditReport.profilingVectors.isEmpty {
                                vectorsSection(auditReport.profilingVectors)
                            }

                            if !auditReport.policyRecommendations.isEmpty {
                                recommendationsSection(auditReport.policyRecommendations)
                            }

                            if !auditReport.topActionItems.isEmpty {
                                actionsSection(auditReport.topActionItems)
                            }
                        }
                    }
                    .frame(maxHeight: 225)
                } else {
                    emptyPromptStrip
                }
            }
        }
    }

    // MARK: - Header

    private var drawerHeader: some View {
        HStack(spacing: PlumeMetrics.space2) {
            Image(systemName: "sparkles")
                .font(.system(size: 12, weight: .semibold))
                .foregroundStyle(palette.accentAi)

            Text(l("tracker_ai.drawer.title"))
                .plumeFont(PlumeTypography.cardTitle)
                .foregroundStyle(palette.inkPrimary)
                .lineLimit(1)

            if let auditReport {
                statusBadge(for: auditReport)
                riskScoreBadge(auditReport.surveillanceRiskScore)
            }

            Spacer(minLength: PlumeMetrics.space2)

            bilingualToggleButton
            languageMenu

            PlumeSubtlePillButton(
                title: l("tracker_ai.drawer.copy_brief"),
                systemImage: "doc.on.doc",
                horizontalPadding: 8,
                isDisabled: auditReport == nil || isLoading
            ) {
                onCopyBrief()
            }
            .fixedSize(horizontal: true, vertical: false)

            PlumeSubtlePillButton(
                title: l(auditReport == nil ? "tracker_ai.drawer.analyze" : "tracker_ai.drawer.refresh"),
                systemImage: "arrow.clockwise",
                prominentTint: auditReport == nil ? palette.accentAi : nil,
                horizontalPadding: 8,
                isLoading: isLoading,
                isDisabled: radarReport.hosts.isEmpty
            ) {
                onRefresh()
            }
            .fixedSize(horizontal: true, vertical: false)

            PlumeIconButton(
                systemImage: "chevron.up",
                size: 24,
                iconSize: 11,
                helpText: l("tracker_ai.drawer.collapse"),
                accessibilityLabelText: l("tracker_ai.drawer.collapse")
            ) {
                onCollapse()
            }
        }
    }

    private var bilingualToggleButton: some View {
        Button {
            showBilingualSummary.toggle()
            onToggleBilingual()
        } label: {
            Text(l("tracker_ai.drawer.bilingual_toggle"))
                .font(.system(size: 10.5, weight: showBilingualSummary ? .semibold : .medium))
                .foregroundStyle(showBilingualSummary ? palette.accentAi : palette.inkSecondary)
                .padding(.horizontal, 7)
                .padding(.vertical, 4)
                .background(
                    PlumeMetrics.roundedShape(PlumeMetrics.radiusSm)
                        .fill(showBilingualSummary ? palette.accentAiSoft : palette.surfaceSubtle)
                )
                .overlay(
                    PlumeMetrics.roundedShape(PlumeMetrics.radiusSm)
                        .strokeBorder(
                            showBilingualSummary ? palette.accentAi.opacity(0.36) : palette.borderSubtle,
                            lineWidth: 1
                        )
                )
        }
        .buttonStyle(PlumePressButtonStyle())
        .fixedSize(horizontal: true, vertical: false)
        .help(l("tracker_ai.drawer.bilingual_help"))
    }

    private var languageMenu: some View {
        Menu {
            ForEach(TranslationTargetLanguage.allCases) { lang in
                Button {
                    targetLanguage = lang
                    onChangeLanguage(lang)
                } label: {
                    if targetLanguage == lang {
                        Label(lang.nativeName, systemImage: "checkmark")
                    } else {
                        Text(lang.nativeName)
                    }
                }
            }
        } label: {
            HStack(spacing: 4) {
                Image(systemName: "globe")
                    .font(.system(size: 10, weight: .semibold))
                Text(targetLanguage.nativeName)
                    .plumeFont(PlumeTypography.caption)
                    .fontWeight(.medium)
                    .lineLimit(1)
            }
            .foregroundStyle(palette.inkPrimary)
            .padding(.horizontal, 8)
            .padding(.vertical, 4)
            .background(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm).fill(palette.surfaceSubtle))
            .overlay(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm).strokeBorder(palette.borderSubtle, lineWidth: 1))
        }
        .menuStyle(.borderlessButton)
        .fixedSize(horizontal: true, vertical: false)
    }

    private func statusBadge(for report: TrackerAiAuditReport) -> some View {
        let labelKey: String
        let fg: Color
        let bg: Color
        if report.fromCache {
            labelKey = "tracker_ai.drawer.badge.cached"
            fg = palette.accentPrimary
            bg = palette.accentPrimarySoft
        } else if isDemoActive && !isAiEnabled {
            labelKey = "tracker_ai.drawer.badge.demo"
            fg = palette.accentAi
            bg = palette.accentAiSoft
        } else if !report.isHeuristicFallback && isAiEnabled {
            labelKey = "tracker_ai.drawer.badge.live"
            fg = palette.accentSuccess
            bg = palette.accentSuccessSoft
        } else {
            labelKey = "tracker_ai.drawer.badge.heuristic"
            fg = palette.accentWarning
            bg = palette.accentWarningSoft
        }

        return TrackerRadarBadgePill(text: l(labelKey), fg: fg, bg: bg)
    }

    private func riskScoreBadge(_ score: Int) -> some View {
        let fg: Color = score >= 70 ? palette.accentDanger : (score >= 40 ? palette.accentWarning : palette.accentSuccess)
        let bg: Color = score >= 70 ? palette.accentDangerSoft : (score >= 40 ? palette.accentWarningSoft : palette.accentSuccessSoft)
        return TrackerRadarBadgePill(
            text: lf("tracker_ai.drawer.risk_score_label", Int64(score)),
            fg: fg,
            bg: bg
        )
    }

    // MARK: - Banners & Content Sections

    private var disabledAiStrip: some View {
        HStack(spacing: PlumeMetrics.space2 + 2) {
            Image(systemName: "sparkles")
                .font(.system(size: 12.5, weight: .semibold))
                .foregroundStyle(palette.accentAi)
            VStack(alignment: .leading, spacing: 1) {
                Text(l("tracker_ai.drawer.disabled_title"))
                    .plumeFont(PlumeTypography.caption)
                    .fontWeight(.semibold)
                    .foregroundStyle(palette.inkPrimary)
                Text(l("tracker_ai.drawer.disabled_body"))
                    .plumeFont(PlumeTypography.timestamp)
                    .foregroundStyle(palette.inkSecondary)
                    .lineLimit(2)
            }
            Spacer(minLength: 8)
            Button(l("tracker_ai.drawer.open_settings")) {
                onOpenSettings()
            }
            .buttonStyle(SettingsActionButtonStyle(variant: .secondary, compact: true))
            .fixedSize(horizontal: true, vertical: false)
        }
        .padding(.horizontal, 10)
        .padding(.vertical, 7)
        .background(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm).fill(palette.accentAiSoft))
    }

    private func errorStrip(_ message: String) -> some View {
        HStack(spacing: 6) {
            Image(systemName: "exclamationmark.triangle.fill")
                .font(.system(size: 11))
                .foregroundStyle(palette.accentDanger)
            Text(message)
                .plumeFont(PlumeTypography.caption)
                .foregroundStyle(palette.inkPrimary)
                .lineLimit(2)
        }
        .padding(.horizontal, 9)
        .padding(.vertical, 5)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm).fill(palette.accentDangerSoft))
    }

    private var loadingStrip: some View {
        HStack(spacing: 8) {
            ProgressView().controlSize(.small)
            Text(l("tracker_ai.drawer.loading"))
                .plumeFont(PlumeTypography.callout)
                .foregroundStyle(palette.inkSecondary)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.vertical, PlumeMetrics.space2)
    }

    private var emptyPromptStrip: some View {
        Text(radarReport.hosts.isEmpty ? l("tracker_ai.drawer.no_hosts") : l("tracker_ai.drawer.empty"))
            .plumeFont(PlumeTypography.caption)
            .foregroundStyle(palette.inkSecondary)
            .padding(.vertical, 4)
    }

    private func summaryCard(_ report: TrackerAiAuditReport) -> some View {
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

            if showBilingualSummary, let companion = report.bilingualSummary, !companion.isEmpty {
                VStack(alignment: .leading, spacing: 2) {
                    Text(l("tracker_ai.drawer.bilingual_label"))
                        .font(.system(size: 9.5, weight: .semibold))
                        .foregroundStyle(palette.accentAi)
                    Text(companion)
                        .plumeFont(PlumeTypography.timestamp)
                        .foregroundStyle(palette.inkSecondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
                .padding(.top, 3)
            }
        }
        .padding(.horizontal, 10)
        .padding(.vertical, 8)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm).fill(palette.surfaceSubtle))
    }

    private func vectorsSection(_ vectors: [TrackerAiProfilingVector]) -> some View {
        VStack(alignment: .leading, spacing: 5) {
            Text(l("tracker_ai.drawer.vectors_heading"))
                .plumeFont(PlumeTypography.sectionHeader)
                .foregroundStyle(palette.inkSecondary)

            ForEach(vectors) { vector in
                let sevTone = TrackerRadarStyle.riskTone(vector.severity, palette: palette)
                VStack(alignment: .leading, spacing: 3) {
                    HStack(spacing: 6) {
                        Text(vector.title)
                            .plumeFont(PlumeTypography.caption)
                            .fontWeight(.semibold)
                            .foregroundStyle(palette.inkPrimary)
                            .lineLimit(1)

                        TrackerRadarBadgePill(
                            text: vector.severity.localizedTitle(localeCode: localeCode),
                            fg: sevTone.fg,
                            bg: sevTone.bg
                        )

                        Spacer(minLength: 4)

                        Text(lf("tracker_ai.drawer.vector_hits", Int64(vector.blockedHits)))
                            .font(.system(size: 10, weight: .medium).monospacedDigit())
                            .foregroundStyle(palette.inkSecondary)
                            .fixedSize(horizontal: true, vertical: false)
                    }

                    Text(vector.dataCollectedSummary)
                        .plumeFont(PlumeTypography.timestamp)
                        .foregroundStyle(palette.inkSecondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
                .padding(.horizontal, 9)
                .padding(.vertical, 6)
                .background(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm).fill(palette.surfaceCard))
                .overlay(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm).strokeBorder(palette.borderSubtle, lineWidth: 1))
            }
        }
    }

    private func recommendationsSection(_ recs: [TrackerAiPolicyRecommendation]) -> some View {
        let lookup = hostsByName
        let pendingBlocks = recs.filter { rec in
            rec.recommendedLevel == .blocked && lookup[rec.domain.lowercased()]?.currentPolicyLevel != .blocked
        }

        return VStack(alignment: .leading, spacing: 5) {
            HStack(spacing: 8) {
                Text(l("tracker_ai.drawer.recommendations_heading"))
                    .plumeFont(PlumeTypography.sectionHeader)
                    .foregroundStyle(palette.inkSecondary)

                Spacer(minLength: 4)

                if !pendingBlocks.isEmpty {
                    Button {
                        onApplyAllHighRiskBlocks()
                    } label: {
                        Label(
                            lf("tracker_ai.drawer.apply_all_blocks", Int64(pendingBlocks.count)),
                            systemImage: "xmark.shield.fill"
                        )
                        .lineLimit(1)
                    }
                    .buttonStyle(SettingsActionButtonStyle(variant: .destructive, compact: true))
                    .fixedSize(horizontal: true, vertical: false)
                }
            }

            ForEach(recs) { rec in
                recommendationRow(rec, hostItem: lookup[rec.domain.lowercased()])
            }
        }
    }

    private func recommendationRow(_ rec: TrackerAiPolicyRecommendation, hostItem: AttributedTrackerHost?) -> some View {
        let isBusy = busyDomains.contains(rec.domain)
        let isApplied = hostItem?.currentPolicyLevel == rec.recommendedLevel
        let levelTone = TrackerRadarStyle.policyTone(rec.recommendedLevel, palette: palette)

        return HStack(alignment: .center, spacing: 8) {
            VStack(alignment: .leading, spacing: 2) {
                HStack(spacing: 6) {
                    Text(rec.domain)
                        .font(.system(size: 11, weight: .semibold, design: .monospaced))
                        .foregroundStyle(palette.inkPrimary)
                        .lineLimit(1)
                        .truncationMode(.middle)

                    TrackerRadarBadgePill(text: rec.vendorName, fg: palette.inkSecondary, bg: palette.surfaceSubtle)
                }

                Text(rec.rationale)
                    .plumeFont(PlumeTypography.timestamp)
                    .foregroundStyle(palette.inkSecondary)
                    .lineLimit(2)
            }

            Spacer(minLength: 4)

            Button {
                onDraftOptOut(rec)
            } label: {
                Text(l("tracker_ai.drawer.draft_optout"))
                    .font(.system(size: 10.5, weight: .medium))
                    .lineLimit(1)
            }
            .buttonStyle(SettingsActionButtonStyle(variant: .secondary, compact: true))
            .fixedSize(horizontal: true, vertical: false)

            if isApplied {
                TrackerRadarBadgePill(
                    text: l("tracker_ai.drawer.policy_applied"),
                    fg: levelTone.fg,
                    bg: levelTone.bg,
                    icon: "checkmark"
                )
            } else {
                Button {
                    onApplyPolicy(rec)
                } label: {
                    HStack(spacing: 4) {
                        if isBusy {
                            ProgressView().controlSize(.mini).scaleEffect(0.7).frame(width: 10, height: 10)
                        }
                        Text(lf("tracker_ai.drawer.apply_policy", rec.recommendedLevel.localizedTitle(localeCode: localeCode)))
                            .font(.system(size: 10.5, weight: .semibold))
                            .lineLimit(1)
                    }
                    .foregroundStyle(levelTone.fg)
                    .padding(.horizontal, 8)
                    .padding(.vertical, 3.5)
                    .background(PlumeMetrics.roundedShape(PlumeMetrics.radiusXs).fill(levelTone.bg))
                    .overlay(PlumeMetrics.roundedShape(PlumeMetrics.radiusXs).strokeBorder(levelTone.fg.opacity(0.35), lineWidth: 1))
                }
                .buttonStyle(PlumePressButtonStyle())
                .disabled(isBusy)
                .fixedSize(horizontal: true, vertical: false)
            }
        }
        .padding(.horizontal, 9)
        .padding(.vertical, 6)
        .background(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm).fill(palette.surfaceCard))
        .overlay(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm).strokeBorder(palette.borderSubtle, lineWidth: 1))
    }

    private func actionsSection(_ items: [String]) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(l("tracker_ai.drawer.actions_heading"))
                .plumeFont(PlumeTypography.sectionHeader)
                .foregroundStyle(palette.inkSecondary)
            ForEach(Array(items.enumerated()), id: \.offset) { _, action in
                HStack(alignment: .top, spacing: 6) {
                    Image(systemName: "arrow.right.circle.fill")
                        .font(.system(size: 10, weight: .semibold))
                        .foregroundStyle(palette.accentAi)
                        .padding(.top, 2)
                    Text(action)
                        .plumeFont(PlumeTypography.caption)
                        .foregroundStyle(palette.inkPrimary)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
        }
        .padding(.horizontal, 9)
        .padding(.vertical, 6)
        .background(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm).fill(palette.surfaceSubtle))
    }

    private func l(_ key: String) -> String {
        TrackerRadarAiL10n.string(key, localeCode: localeCode)
    }

    private func lf(_ key: String, _ args: CVarArg...) -> String {
        TrackerRadarAiL10n.formatArgs(key, localeCode: localeCode, arguments: args)
    }
}
