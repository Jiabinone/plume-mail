import PlumeAppCore
import PlumeModels
import PlumeProductivityKit
import SwiftUI

package struct ActionItemsAiCopilotDrawerView: View {
    package let plan: ActionAiExecutionPlan?
    package let entries: [ActionHubEntry]
    package let isLoading: Bool
    package let isStale: Bool
    package let errorMessage: String?
    package let isAiEnabled: Bool
    package let isDemoActive: Bool
    package let localeCode: String
    @Binding package var targetLanguage: TranslationTargetLanguage

    package let onChangeLanguage: (TranslationTargetLanguage) -> Void
    package let onRefresh: () -> Void
    package let onCopyPlan: () -> Void
    package let onFocusEntry: (String) -> Void
    package let onDraftFollowUp: (ActionHubEntry, ActionAiFollowUpIntent) -> Void
    package let onOpenSettings: () -> Void
    package let onCollapse: () -> Void

    @Environment(\.plumePalette) private var palette

    private var entriesById: [String: ActionHubEntry] {
        Dictionary(uniqueKeysWithValues: entries.map { ($0.id, $0) })
    }

    package init(
        plan: ActionAiExecutionPlan?,
        entries: [ActionHubEntry],
        isLoading: Bool,
        isStale: Bool = false,
        errorMessage: String?,
        isAiEnabled: Bool,
        isDemoActive: Bool,
        localeCode: String,
        targetLanguage: Binding<TranslationTargetLanguage>,
        onChangeLanguage: @escaping (TranslationTargetLanguage) -> Void,
        onRefresh: @escaping () -> Void,
        onCopyPlan: @escaping () -> Void,
        onFocusEntry: @escaping (String) -> Void,
        onDraftFollowUp: @escaping (ActionHubEntry, ActionAiFollowUpIntent) -> Void,
        onOpenSettings: @escaping () -> Void,
        onCollapse: @escaping () -> Void
    ) {
        self.plan = plan
        self.entries = entries
        self.isLoading = isLoading
        self.isStale = isStale
        self.errorMessage = errorMessage
        self.isAiEnabled = isAiEnabled
        self.isDemoActive = isDemoActive
        self.localeCode = localeCode
        self._targetLanguage = targetLanguage
        self.onChangeLanguage = onChangeLanguage
        self.onRefresh = onRefresh
        self.onCopyPlan = onCopyPlan
        self.onFocusEntry = onFocusEntry
        self.onDraftFollowUp = onDraftFollowUp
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

                if isStale && plan != nil && !isLoading {
                    stalePlanStrip
                }

                if isLoading {
                    loadingState
                } else if let plan {
                    ScrollView {
                        VStack(alignment: .leading, spacing: PlumeMetrics.space2 + 2) {
                            executiveSummaryBlock(plan)
                            if !plan.focusOrderEntryIds.isEmpty {
                                focusQueueSection(plan)
                            }
                            if !plan.blockerAlerts.isEmpty {
                                blockerAlertsSection(plan.blockerAlerts)
                            }
                        }
                    }
                    .frame(maxHeight: 205)
                } else {
                    Text(l("action_ai.drawer.empty_open"))
                        .plumeFont(PlumeTypography.caption)
                        .foregroundStyle(palette.inkSecondary)
                        .padding(.vertical, 4)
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

            Text(l("action_ai.drawer.title"))
                .plumeFont(PlumeTypography.cardTitle)
                .foregroundStyle(palette.inkPrimary)
                .lineLimit(1)

            if let plan {
                statusBadge(for: plan)
            }

            Spacer(minLength: PlumeMetrics.space2)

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

            PlumeSubtlePillButton(
                title: l("action_ai.drawer.copy_plan"),
                systemImage: "doc.on.doc",
                horizontalPadding: 8,
                isDisabled: plan == nil || isLoading
            ) {
                onCopyPlan()
            }
            .fixedSize(horizontal: true, vertical: false)

            PlumeIconButton(
                systemImage: "arrow.clockwise",
                isDisabled: isLoading,
                size: 24,
                iconSize: 11,
                helpText: l("action_ai.drawer.refresh"),
                accessibilityLabelText: l("action_ai.drawer.refresh")
            ) {
                onRefresh()
            }

            PlumeIconButton(
                systemImage: "chevron.up",
                size: 24,
                iconSize: 11,
                helpText: l("action_ai.drawer.collapse"),
                accessibilityLabelText: l("action_ai.drawer.collapse")
            ) {
                onCollapse()
            }
        }
    }

    private func statusBadge(for plan: ActionAiExecutionPlan) -> some View {
        let labelKey: String
        let fg: Color
        let bg: Color
        if plan.fromCache {
            labelKey = "action_ai.drawer.badge.cached"
            fg = palette.accentPrimary
            bg = palette.accentPrimarySoft
        } else if plan.isDemo {
            labelKey = "action_ai.drawer.badge.demo"
            fg = palette.accentAi
            bg = palette.accentAiSoft
        } else if plan.isHeuristicFallback {
            labelKey = "action_ai.drawer.badge.heuristic"
            fg = palette.accentWarning
            bg = palette.accentWarningSoft
        } else {
            labelKey = "action_ai.drawer.badge.live"
            fg = palette.accentSuccess
            bg = palette.accentSuccessSoft
        }

        return Text(l(labelKey))
            .font(.system(size: 10, weight: .semibold))
            .foregroundStyle(fg)
            .padding(.horizontal, 7)
            .padding(.vertical, 2)
            .background(Capsule().fill(bg))
            .fixedSize(horizontal: true, vertical: false)
    }

    // MARK: - Sections

    private var disabledAiStrip: some View {
        HStack(spacing: PlumeMetrics.space2) {
            Image(systemName: "info.circle.fill")
                .font(.system(size: 11.5))
                .foregroundStyle(palette.accentAi)
            Text(l("action_ai.drawer.disabled_banner"))
                .plumeFont(PlumeTypography.caption)
                .foregroundStyle(palette.inkSecondary)
                .lineLimit(2)
            Spacer(minLength: 6)
            Button(l("action_ai.drawer.open_settings")) {
                onOpenSettings()
            }
            .buttonStyle(SettingsActionButtonStyle(variant: .primary, compact: true))
            .fixedSize(horizontal: true, vertical: false)
        }
        .padding(.horizontal, 9)
        .padding(.vertical, 6)
        .background(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm).fill(palette.accentAiSoft))
    }

    private var stalePlanStrip: some View {
        HStack(spacing: PlumeMetrics.space2) {
            Image(systemName: "exclamationmark.arrow.trianglehead.counterclockwise")
                .font(.system(size: 11.5, weight: .semibold))
                .foregroundStyle(palette.accentWarning)
            Text(l("action_ai.drawer.stale_notice"))
                .plumeFont(PlumeTypography.caption)
                .foregroundStyle(palette.inkPrimary)
                .lineLimit(2)
            Spacer(minLength: 6)
            Button(l("action_ai.drawer.stale_refresh")) {
                onRefresh()
            }
            .buttonStyle(SettingsActionButtonStyle(variant: .primary, compact: true))
            .fixedSize(horizontal: true, vertical: false)
        }
        .padding(.horizontal, 9)
        .padding(.vertical, 6)
        .background(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm).fill(palette.accentWarningSoft))
        .overlay(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm).strokeBorder(palette.accentWarning.opacity(0.24), lineWidth: 1))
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

    private var loadingState: some View {
        HStack(spacing: 8) {
            ProgressView()
                .controlSize(.small)
            Text(l("action_ai.drawer.generating"))
                .plumeFont(PlumeTypography.callout)
                .foregroundStyle(palette.inkSecondary)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.vertical, PlumeMetrics.space2)
    }

    private func executiveSummaryBlock(_ plan: ActionAiExecutionPlan) -> some View {
        VStack(alignment: .leading, spacing: 3) {
            Text(l("action_ai.drawer.summary_title"))
                .plumeFont(PlumeTypography.sectionHeader)
                .foregroundStyle(palette.inkSecondary)
            Text(plan.executiveSummary)
                .plumeFont(PlumeTypography.callout)
                .foregroundStyle(palette.inkPrimary)
                .fixedSize(horizontal: false, vertical: true)
        }
        .padding(.horizontal, 10)
        .padding(.vertical, 7)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm).fill(palette.surfaceSubtle))
    }

    private func focusQueueSection(_ plan: ActionAiExecutionPlan) -> some View {
        let lookup = entriesById
        return VStack(alignment: .leading, spacing: 5) {
            Text(l("action_ai.drawer.focus_title"))
                .plumeFont(PlumeTypography.sectionHeader)
                .foregroundStyle(palette.inkSecondary)

            ForEach(Array(plan.focusOrderEntryIds.enumerated()), id: \.offset) { idx, entryId in
                if let entry = lookup[entryId] {
                    let insight = plan.insightsByEntryId[entryId]
                    focusRow(rank: idx + 1, entry: entry, insight: insight)
                }
            }
        }
    }

    private func focusRow(rank: Int, entry: ActionHubEntry, insight: ActionAiTaskInsight?) -> some View {
        let priority = insight?.priority ?? .normal
        let pTint = priorityColor(priority)
        let pSoft = prioritySoftColor(priority)
        let intent = insight?.recommendedIntent ?? .statusUpdate

        return HStack(alignment: .center, spacing: 8) {
            Text("#\(rank)")
                .font(.system(size: 10.5, weight: .bold, design: .rounded).monospacedDigit())
                .foregroundStyle(palette.accentAi)
                .frame(width: 22, height: 22)
                .background(Circle().fill(palette.accentAiSoft))

            VStack(alignment: .leading, spacing: 2) {
                HStack(spacing: 6) {
                    Text(insight?.translatedTitle ?? entry.task.title)
                        .plumeFont(PlumeTypography.callout)
                        .fontWeight(.medium)
                        .foregroundStyle(palette.inkPrimary)
                        .lineLimit(1)

                    Text(priority.localizedTitle(localeCode: localeCode))
                        .font(.system(size: 9.5, weight: .semibold))
                        .foregroundStyle(pTint)
                        .padding(.horizontal, 5.5)
                        .padding(.vertical, 1.5)
                        .background(Capsule().fill(pSoft))
                        .fixedSize(horizontal: true, vertical: false)

                    if let effort = insight?.effortLabel, !effort.isEmpty {
                        Text(effort)
                            .font(.system(size: 9.5, weight: .semibold, design: .monospaced))
                            .foregroundStyle(palette.inkSecondary)
                            .padding(.horizontal, 5)
                            .padding(.vertical, 1.5)
                            .background(Capsule().fill(palette.surfaceSubtle))
                            .fixedSize(horizontal: true, vertical: false)
                    }
                }

                if let rationale = insight?.rationale, !rationale.isEmpty {
                    Text(rationale)
                        .plumeFont(PlumeTypography.caption)
                        .foregroundStyle(palette.inkSecondary)
                        .lineLimit(1)
                }
            }

            Spacer(minLength: 4)

            PlumeSubtlePillButton(
                title: l("action_ai.drawer.focus_locate"),
                systemImage: "scope",
                horizontalPadding: 7
            ) {
                onFocusEntry(entry.id)
            }
            .fixedSize(horizontal: true, vertical: false)

            PlumeSubtlePillButton(
                title: intent.localizedTitle(localeCode: localeCode),
                systemImage: "sparkles",
                prominentTint: palette.accentAi,
                horizontalPadding: 8
            ) {
                onDraftFollowUp(entry, intent)
            }
            .fixedSize(horizontal: true, vertical: false)
        }
        .padding(.horizontal, 8)
        .padding(.vertical, 6)
        .background(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm).fill(palette.surfaceCard))
        .overlay(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm).strokeBorder(palette.borderSubtle, lineWidth: 1))
    }

    private func blockerAlertsSection(_ alerts: [String]) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(l("action_ai.drawer.blockers_title"))
                .plumeFont(PlumeTypography.sectionHeader)
                .foregroundStyle(palette.accentWarning)

            ForEach(Array(alerts.enumerated()), id: \.offset) { _, alert in
                HStack(alignment: .top, spacing: 6) {
                    Image(systemName: "exclamationmark.triangle.fill")
                        .font(.system(size: 10.5))
                        .foregroundStyle(palette.accentWarning)
                        .padding(.top, 2)
                    Text(alert)
                        .plumeFont(PlumeTypography.caption)
                        .foregroundStyle(palette.inkPrimary)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
        }
        .padding(.horizontal, 10)
        .padding(.vertical, 7)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm).fill(palette.accentWarningSoft))
        .overlay(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm).strokeBorder(palette.accentWarning.opacity(0.24), lineWidth: 1))
    }

    // MARK: - Helpers

    private func priorityColor(_ level: ActionAiPriorityLevel) -> Color {
        switch level {
        case .critical: palette.accentDanger
        case .high: palette.accentWarning
        case .normal: palette.accentPrimary
        }
    }

    private func prioritySoftColor(_ level: ActionAiPriorityLevel) -> Color {
        switch level {
        case .critical: palette.accentDangerSoft
        case .high: palette.accentWarningSoft
        case .normal: palette.accentPrimarySoft
        }
    }

    private func l(_ key: String) -> String {
        ActionItemsAiCopilotL10n.string(key, localeCode: localeCode)
    }
}
