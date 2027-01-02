import PlumeAppCore
import PlumeModels
import PlumeReaderKit
import SwiftUI

/// Collapsible AI semantic redline brief drawer embedded beside the revision diff viewer.
struct EmailRevisionAiRedlineDrawerView: View {
    let report: EmailRevisionAiReport?
    let isLoading: Bool
    let errorMessage: String?
    let hasDiffChanges: Bool
    let isAiEnabled: Bool
    let isDemoActive: Bool
    let isViewingDemoPair: Bool
    let localeCode: String
    @Binding var targetLanguage: TranslationTargetLanguage
    @Binding var selectedSeverityFilter: EmailRevisionRiskSeverity?
    let didCopyMemo: Bool
    let onAnalyze: (_ forceRefresh: Bool) -> Void
    let onJumpToChange: (_ change: EmailRevisionSemanticChange) -> Void
    let onCopyMemo: () -> Void
    let onOpenCounterProposal: () -> Void
    let onOpenAiSettings: () -> Void

    @Environment(\.plumePalette) private var palette
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private func s(_ key: String) -> String {
        EmailRevisionAiL10n.string(key, localeCode: localeCode)
    }

    private func sf(_ key: String, _ args: CVarArg...) -> String {
        String(format: EmailRevisionAiL10n.string(key, localeCode: localeCode), locale: Locale(identifier: localeCode), arguments: args)
    }

    var body: some View {
        VStack(spacing: 0) {
            drawerHeader
            Rectangle().fill(palette.borderSubtle).frame(height: 1)
            drawerContent
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            if let report, !report.changes.isEmpty {
                Rectangle().fill(palette.borderSubtle).frame(height: 1)
                drawerFooter(report: report)
            }
        }
        .background(palette.surfaceCard.opacity(0.65))
    }

    // MARK: - Header

    private var drawerHeader: some View {
        HStack(spacing: PlumeMetrics.space2) {
            Image(systemName: "sparkles")
                .font(.system(size: 11.5, weight: .semibold))
                .foregroundStyle(palette.accentAi)
            Text(s("rev_ai.drawer.title"))
                .plumeFont(PlumeTypography.cardTitle)
                .foregroundStyle(palette.inkPrimary)
                .lineLimit(1)

            if let report {
                if report.isDemoFallback {
                    statusPill(s("rev_ai.drawer.badge_demo"), fg: palette.accentWarning, bg: palette.accentWarningSoft)
                } else if report.isHeuristicFallback {
                    statusPill(s("rev_ai.drawer.badge_heuristic"), fg: palette.inkSecondary, bg: palette.surfaceSubtle)
                } else if report.fromCache {
                    statusPill(s("rev_ai.drawer.badge_cached"), fg: palette.accentPrimary, bg: palette.accentPrimarySoft)
                }
            }

            Spacer(minLength: PlumeMetrics.space1)

            Menu {
                ForEach(TranslationTargetLanguage.allCases) { lang in
                    Button {
                        targetLanguage = lang
                    } label: {
                        HStack {
                            Text(lang.nativeName)
                            if lang == targetLanguage {
                                Image(systemName: "checkmark")
                            }
                        }
                    }
                }
            } label: {
                HStack(spacing: 3) {
                    Image(systemName: "globe")
                        .font(.system(size: 10, weight: .medium))
                    Text(targetLanguage.nativeName)
                        .font(.system(size: 10.5, weight: .medium))
                        .lineLimit(1)
                }
                .foregroundStyle(palette.inkSecondary)
                .padding(.horizontal, 6)
                .padding(.vertical, 3)
                .background(PlumeMetrics.roundedShape(PlumeMetrics.radiusXs).fill(palette.surfaceSubtle))
                .overlay(PlumeMetrics.roundedShape(PlumeMetrics.radiusXs).strokeBorder(palette.borderSubtle, lineWidth: 0.75))
            }
            .menuStyle(.borderlessButton)
            .fixedSize()
            .help(s("rev_ai.toolbar.lang_label"))

            PlumeIconButton(
                systemImage: "arrow.clockwise",
                isDisabled: isLoading || !hasDiffChanges,
                size: 22,
                iconSize: 10.5,
                helpText: s("rev_ai.toolbar.refresh_help"),
                accessibilityLabelText: s("rev_ai.toolbar.refresh")
            ) {
                onAnalyze(true)
            }
        }
        .padding(.horizontal, PlumeMetrics.space3)
        .padding(.vertical, 8)
        .background(palette.surfaceCard)
    }

    // MARK: - Main Content

    @ViewBuilder
    private var drawerContent: some View {
        if !hasDiffChanges {
            centeredState(
                icon: "checkmark.circle",
                title: s("rev_ai.drawer.no_diff_title"),
                subtitle: s("rev_ai.drawer.no_diff_subtitle")
            )
        } else if isLoading && report == nil {
            VStack(spacing: PlumeMetrics.space2) {
                ProgressView().controlSize(.small)
                Text(s("rev_ai.drawer.loading"))
                    .plumeFont(PlumeTypography.caption)
                    .foregroundStyle(palette.inkSecondary)
                    .multilineTextAlignment(.center)
                    .padding(.horizontal, PlumeMetrics.space4)
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        } else if let errorMessage, report == nil {
            VStack(spacing: PlumeMetrics.space2) {
                Image(systemName: "exclamationmark.triangle.fill")
                    .font(.system(size: 18, weight: .semibold))
                    .foregroundStyle(palette.accentDanger)
                Text(errorMessage)
                    .plumeFont(PlumeTypography.caption)
                    .foregroundStyle(palette.accentDanger)
                    .multilineTextAlignment(.center)
                    .padding(.horizontal, PlumeMetrics.space4)
                Button(s("rev_ai.drawer.error_retry")) {
                    onAnalyze(true)
                }
                .buttonStyle(SettingsActionButtonStyle(variant: .secondary, compact: true))
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        } else if let report {
            reportScrollView(report)
        } else {
            centeredState(
                icon: "sparkles",
                title: s("rev_ai.drawer.empty_title"),
                subtitle: s("rev_ai.drawer.empty_subtitle"),
                actionTitle: s("rev_ai.drawer.run_now"),
                action: { onAnalyze(false) }
            )
        }
    }

    private func reportScrollView(_ report: EmailRevisionAiReport) -> some View {
        let filtered = report.changes.filter { selectedSeverityFilter == nil || $0.severity == selectedSeverityFilter }
        return ScrollView {
            VStack(alignment: .leading, spacing: PlumeMetrics.space3) {
                if report.isHeuristicFallback && !isAiEnabled && !isDemoActive && !isViewingDemoPair {
                    aiDisabledNotice
                }

                executiveBanner(report)
                severityFilterRow(report)

                if filtered.isEmpty {
                    Text(s("rev_ai.drawer.no_filtered_changes"))
                        .plumeFont(PlumeTypography.caption)
                        .foregroundStyle(palette.inkTertiary)
                        .padding(.vertical, PlumeMetrics.space3)
                        .frame(maxWidth: .infinity, alignment: .center)
                } else {
                    ForEach(filtered) { change in
                        changeCard(change)
                    }
                }

                if !report.unchangedAssurances.isEmpty {
                    unchangedAssurancesCard(report.unchangedAssurances)
                }
            }
            .padding(PlumeMetrics.space3)
        }
    }

    private var aiDisabledNotice: some View {
        HStack(spacing: PlumeMetrics.space2) {
            Image(systemName: "info.circle")
                .font(.system(size: 11, weight: .semibold))
                .foregroundStyle(palette.accentAi)
            Text(s("rev_ai.drawer.ai_disabled_notice"))
                .font(.system(size: 10.5))
                .foregroundStyle(palette.inkSecondary)
                .fixedSize(horizontal: false, vertical: true)
            Spacer(minLength: 4)
            Button(s("rev_ai.drawer.open_ai_settings")) {
                onOpenAiSettings()
            }
            .buttonStyle(SettingsActionButtonStyle(variant: .secondary, compact: true))
            .fixedSize()
        }
        .padding(PlumeMetrics.space2)
        .background(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm).fill(palette.surfaceSubtle))
        .overlay(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm).strokeBorder(palette.borderSubtle, lineWidth: 0.75))
    }

    private func executiveBanner(_ report: EmailRevisionAiReport) -> some View {
        let riskColor = severityColor(report.overallRisk)
        let riskBg = severitySoftColor(report.overallRisk)
        let detectedName = TranslationTargetLanguage.from(code: report.detectedLanguage).nativeName

        return VStack(alignment: .leading, spacing: 6) {
            HStack(spacing: 6) {
                HStack(spacing: 4) {
                    Image(systemName: report.overallRisk.systemImage)
                        .font(.system(size: 9.5, weight: .semibold))
                    Text(report.overallRisk.localizedTitle(localeCode: localeCode))
                        .font(.system(size: 10, weight: .semibold))
                }
                .foregroundStyle(riskColor)
                .padding(.horizontal, 7)
                .padding(.vertical, 2.5)
                .background(Capsule().fill(riskBg))

                Text(sf("rev_ai.drawer.detected_lang", detectedName))
                    .font(.system(size: 10, weight: .medium))
                    .foregroundStyle(palette.inkTertiary)
                    .lineLimit(1)

                Spacer(minLength: 2)
                if isLoading { ProgressView().controlSize(.mini) }
            }

            Text(report.executiveSummary)
                .plumeFont(PlumeTypography.caption)
                .foregroundStyle(palette.inkPrimary)
                .fixedSize(horizontal: false, vertical: true)
                .textSelection(.enabled)
        }
        .padding(PlumeMetrics.space2 + 2)
        .background(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm).fill(palette.surfaceCardElevated))
        .overlay(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm).strokeBorder(riskColor.opacity(0.24), lineWidth: 1))
    }

    private func severityFilterRow(_ report: EmailRevisionAiReport) -> some View {
        let options: [EmailRevisionRiskSeverity?] = [nil, .critical, .watch, .favorable, .neutral]
        return PlumeFlowLayout(horizontalSpacing: 5, verticalSpacing: 5) {
            ForEach(Array(options.enumerated()), id: \.offset) { _, sev in
                let isSelected = selectedSeverityFilter == sev
                let count = sev.map { report.count(for: $0) } ?? report.changes.count
                if sev == nil || count > 0 {
                    let fg: Color = sev.map { severityColor($0) } ?? palette.inkPrimary
                    let bg: Color = isSelected
                        ? (sev.map { severitySoftColor($0) } ?? palette.accentPrimarySoft)
                        : palette.surfaceSubtle
                    Button {
                        PlumeMotion.perform(PlumeMotion.snappy, reduceMotion: reduceMotion) {
                            selectedSeverityFilter = sev
                        }
                    } label: {
                        HStack(spacing: 3.5) {
                            Text(sev?.localizedTitle(localeCode: localeCode) ?? s("rev_ai.severity.all"))
                            Text("\(count)").monospacedDigit()
                        }
                        .font(.system(size: 10, weight: isSelected ? .semibold : .medium))
                        .foregroundStyle(isSelected ? fg : palette.inkSecondary)
                        .padding(.horizontal, 7)
                        .padding(.vertical, 3)
                        .background(Capsule().fill(bg))
                        .overlay(Capsule().strokeBorder(isSelected ? fg.opacity(0.35) : palette.borderSubtle, lineWidth: 0.75))
                    }
                    .buttonStyle(PlumePressButtonStyle())
                    .focusEffectDisabled()
                }
            }
        }
    }

    private func changeCard(_ change: EmailRevisionSemanticChange) -> some View {
        let sevColor = severityColor(change.severity)
        let sevBg = severitySoftColor(change.severity)

        return VStack(alignment: .leading, spacing: 6) {
            HStack(alignment: .center, spacing: 5) {
                HStack(spacing: 3.5) {
                    Image(systemName: change.category.systemImage)
                        .font(.system(size: 9.5, weight: .semibold))
                    Text(change.category.localizedTitle(localeCode: localeCode))
                        .font(.system(size: 10, weight: .semibold))
                }
                .foregroundStyle(palette.inkSecondary)
                .padding(.horizontal, 6)
                .padding(.vertical, 2)
                .background(PlumeMetrics.roundedShape(PlumeMetrics.radiusXs).fill(palette.surfaceSubtle))

                Text(change.severity.localizedTitle(localeCode: localeCode))
                    .font(.system(size: 10, weight: .semibold))
                    .foregroundStyle(sevColor)
                    .padding(.horizontal, 6)
                    .padding(.vertical, 2)
                    .background(Capsule().fill(sevBg))

                Spacer(minLength: 2)

                if let hunkIdx = change.hunkIndex {
                    Button {
                        onJumpToChange(change)
                    } label: {
                        HStack(spacing: 3) {
                            Image(systemName: "scope")
                                .font(.system(size: 9.5, weight: .semibold))
                            Text(sf("rev_ai.drawer.jump_hunk_numbered", Int64(hunkIdx + 1)))
                                .font(.system(size: 10, weight: .semibold))
                        }
                        .foregroundStyle(palette.accentPrimary)
                        .padding(.horizontal, 6.5)
                        .padding(.vertical, 2.5)
                        .background(Capsule().fill(palette.accentPrimarySoft))
                    }
                    .buttonStyle(PlumePressButtonStyle())
                    .focusEffectDisabled()
                    .help(s("rev_ai.drawer.jump_hunk"))
                }
            }

            Text(change.title)
                .plumeFont(PlumeTypography.cardTitle)
                .font(.system(size: 12, weight: .semibold))
                .foregroundStyle(palette.inkPrimary)
                .fixedSize(horizontal: false, vertical: true)

            if !change.beforeExcerpt.isEmpty || !change.afterExcerpt.isEmpty {
                VStack(alignment: .leading, spacing: 3) {
                    if !change.beforeExcerpt.isEmpty {
                        excerptRow(label: s("rev_ai.drawer.before_label"), text: change.beforeExcerpt, fg: palette.accentDanger, bg: palette.accentDangerSoft)
                    }
                    if !change.afterExcerpt.isEmpty {
                        excerptRow(label: s("rev_ai.drawer.after_label"), text: change.afterExcerpt, fg: palette.accentSuccess, bg: palette.accentSuccessSoft)
                    }
                }
            }

            Text(change.bilingualSummary)
                .plumeFont(PlumeTypography.caption)
                .foregroundStyle(palette.inkPrimary)
                .fixedSize(horizontal: false, vertical: true)
                .textSelection(.enabled)

            if !change.impactNote.isEmpty {
                HStack(alignment: .top, spacing: 4) {
                    Text(s("rev_ai.drawer.impact_label") + ":")
                        .font(.system(size: 10.5, weight: .semibold))
                        .foregroundStyle(sevColor)
                    Text(change.impactNote)
                        .font(.system(size: 10.5))
                        .foregroundStyle(palette.inkSecondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
        }
        .padding(PlumeMetrics.space2 + 2)
        .background(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm).fill(palette.surfaceCardElevated))
        .overlay(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm).strokeBorder(palette.borderSubtle, lineWidth: 1))
        .overlay(alignment: .leading) {
            RoundedRectangle(cornerRadius: 2, style: .continuous)
                .fill(sevColor)
                .frame(width: 3)
                .padding(.vertical, 6)
        }
    }

    private func excerptRow(label: String, text: String, fg: Color, bg: Color) -> some View {
        HStack(alignment: .top, spacing: 5) {
            Text(label)
                .font(.system(size: 9.5, weight: .semibold))
                .foregroundStyle(fg)
                .padding(.horizontal, 4.5)
                .padding(.vertical, 1.5)
                .background(PlumeMetrics.roundedShape(3).fill(bg))
            Text(text)
                .font(.system(size: 10.5, design: .monospaced))
                .foregroundStyle(palette.inkSecondary)
                .fixedSize(horizontal: false, vertical: true)
                .textSelection(.enabled)
        }
    }

    private func unchangedAssurancesCard(_ items: [String]) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(s("rev_ai.drawer.unchanged_title"))
                .font(.system(size: 10.5, weight: .semibold))
                .foregroundStyle(palette.inkTertiary)
            ForEach(items, id: \.self) { item in
                HStack(alignment: .top, spacing: 5) {
                    Image(systemName: "checkmark.circle.fill")
                        .font(.system(size: 10))
                        .foregroundStyle(palette.accentSuccess)
                        .padding(.top, 1.5)
                    Text(item)
                        .font(.system(size: 11))
                        .foregroundStyle(palette.inkSecondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
        }
        .padding(PlumeMetrics.space2 + 2)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm).fill(palette.surfaceSubtle.opacity(0.7)))
        .overlay(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm).strokeBorder(palette.borderSubtle, lineWidth: 0.75))
    }

    // MARK: - Footer

    private func drawerFooter(report: EmailRevisionAiReport) -> some View {
        HStack(spacing: PlumeMetrics.space2) {
            Button { onCopyMemo() } label: {
                Label(
                    s(didCopyMemo ? "rev_ai.drawer.copied_memo" : "rev_ai.drawer.copy_memo"),
                    systemImage: didCopyMemo ? "checkmark" : "doc.on.doc"
                )
                .plumeFont(PlumeTypography.caption)
                .fontWeight(.medium)
                .lineLimit(1)
            }
            .buttonStyle(SettingsActionButtonStyle(variant: .secondary, compact: true))
            .fixedSize(horizontal: true, vertical: false)

            Spacer(minLength: 4)

            Button { onOpenCounterProposal() } label: {
                Label(s("rev_ai.drawer.draft_counter"), systemImage: "square.and.pencil")
                    .plumeFont(PlumeTypography.caption)
                    .fontWeight(.semibold)
                    .lineLimit(1)
            }
            .buttonStyle(SettingsActionButtonStyle(variant: .primary, compact: true))
            .disabled(report.changes.isEmpty)
            .fixedSize(horizontal: true, vertical: false)
        }
        .padding(.horizontal, PlumeMetrics.space3)
        .padding(.vertical, 8)
        .background(palette.surfaceCard)
    }

    // MARK: - Helpers

    private func centeredState(
        icon: String,
        title: String,
        subtitle: String,
        actionTitle: String? = nil,
        action: (() -> Void)? = nil
    ) -> some View {
        VStack(spacing: PlumeMetrics.space2) {
            Image(systemName: icon)
                .font(.system(size: 20, weight: .medium))
                .foregroundStyle(palette.accentAi)
            Text(title)
                .plumeFont(PlumeTypography.cardTitle)
                .foregroundStyle(palette.inkPrimary)
                .multilineTextAlignment(.center)
            Text(subtitle)
                .plumeFont(PlumeTypography.caption)
                .foregroundStyle(palette.inkSecondary)
                .multilineTextAlignment(.center)
                .frame(maxWidth: 260)
            if let actionTitle, let action {
                Button(actionTitle, action: action)
                    .buttonStyle(SettingsActionButtonStyle(variant: .primary, compact: true))
                    .padding(.top, 4)
            }
        }
        .padding(PlumeMetrics.space4)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    private func statusPill(_ title: String, fg: Color, bg: Color) -> some View {
        Text(title)
            .font(.system(size: 9.5, weight: .semibold))
            .foregroundStyle(fg)
            .padding(.horizontal, 6)
            .padding(.vertical, 2)
            .background(Capsule().fill(bg))
            .fixedSize()
    }

    private func severityColor(_ severity: EmailRevisionRiskSeverity) -> Color {
        switch severity {
        case .critical: palette.accentDanger
        case .watch: palette.accentWarning
        case .favorable: palette.accentSuccess
        case .neutral: palette.inkSecondary
        }
    }

    private func severitySoftColor(_ severity: EmailRevisionRiskSeverity) -> Color {
        switch severity {
        case .critical: palette.accentDangerSoft
        case .watch: palette.accentWarningSoft
        case .favorable: palette.accentSuccessSoft
        case .neutral: palette.surfaceSubtle
        }
    }
}
