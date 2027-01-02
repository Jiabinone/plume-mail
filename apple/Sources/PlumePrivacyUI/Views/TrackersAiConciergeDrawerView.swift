import PlumeAppCore
import PlumeModels
import PlumePrivacyKit
import SwiftUI

/// Collapsible Atelier drawer inside `TrackersHubSheetView` presenting the AI Bilingual
/// Executive Status Brief, Priority Action Queue with one-click Outreach Studio launches,
/// and Multi-Currency Bill & Delay Risk strip.
package struct TrackersAiConciergeDrawerView: View {
    package let report: TrackersAiConciergeReport?
    package let items: [TrackerHubItem]
    package let isLoading: Bool
    package let errorMessage: String?
    package let isAiEnabled: Bool
    package let isDemoActive: Bool
    package let localeCode: String
    @Binding package var targetLanguage: TrackersAiLanguage

    package let onChangeLanguage: (TrackersAiLanguage) -> Void
    package let onRefresh: () -> Void
    package let onCopyBrief: () -> Void
    package let onDraftSupport: (TrackerHubItem, TrackersAiSupportIntent) -> Void
    package let onOpenSettings: () -> Void
    package let onCollapse: () -> Void

    @Environment(\.plumePalette) private var palette

    private var itemsByDedupKey: [String: TrackerHubItem] {
        Dictionary(uniqueKeysWithValues: items.map { ($0.dedupKey, $0) })
    }

    package init(
        report: TrackersAiConciergeReport?,
        items: [TrackerHubItem],
        isLoading: Bool,
        errorMessage: String?,
        isAiEnabled: Bool,
        isDemoActive: Bool,
        localeCode: String,
        targetLanguage: Binding<TrackersAiLanguage>,
        onChangeLanguage: @escaping (TrackersAiLanguage) -> Void,
        onRefresh: @escaping () -> Void,
        onCopyBrief: @escaping () -> Void,
        onDraftSupport: @escaping (TrackerHubItem, TrackersAiSupportIntent) -> Void,
        onOpenSettings: @escaping () -> Void,
        onCollapse: @escaping () -> Void
    ) {
        self.report = report
        self.items = items
        self.isLoading = isLoading
        self.errorMessage = errorMessage
        self.isAiEnabled = isAiEnabled
        self.isDemoActive = isDemoActive
        self.localeCode = localeCode
        self._targetLanguage = targetLanguage
        self.onChangeLanguage = onChangeLanguage
        self.onRefresh = onRefresh
        self.onCopyBrief = onCopyBrief
        self.onDraftSupport = onDraftSupport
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
                } else {
                    if let errorMessage, !errorMessage.isEmpty {
                        errorStrip(errorMessage)
                    }

                    if isLoading {
                        loadingState
                    } else if let report {
                        ScrollView {
                            VStack(alignment: .leading, spacing: PlumeMetrics.space2 + 2) {
                                executiveBriefBlock(report)

                                if !report.actionQueue.isEmpty {
                                    priorityQueueSection(report.actionQueue)
                                }

                                if !report.riskStripItems.isEmpty {
                                    riskStripSection(report.riskStripItems)
                                }
                            }
                        }
                        .frame(maxHeight: 205)
                    } else {
                        emptyPromptStrip
                    }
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

            Text(l("trackers_ai.drawer.title"))
                .plumeFont(PlumeTypography.cardTitle)
                .foregroundStyle(palette.inkPrimary)
                .lineLimit(1)

            if let report, isAiEnabled || isDemoActive {
                statusBadge(for: report)
            }

            Spacer(minLength: PlumeMetrics.space2)

            Menu {
                ForEach(TrackersAiLanguage.allCases) { lang in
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
                title: l("trackers_ai.drawer.copy_brief"),
                systemImage: "doc.on.doc",
                horizontalPadding: 8,
                isDisabled: report == nil || isLoading
            ) {
                onCopyBrief()
            }
            .fixedSize(horizontal: true, vertical: false)

            PlumeSubtlePillButton(
                title: l(report == nil ? "trackers_ai.drawer.analyze" : "trackers_ai.drawer.refresh"),
                systemImage: "arrow.clockwise",
                prominentTint: report == nil && (isAiEnabled || isDemoActive) ? palette.accentAi : nil,
                horizontalPadding: 8,
                isLoading: isLoading,
                isDisabled: items.isEmpty || (!isAiEnabled && !isDemoActive)
            ) {
                onRefresh()
            }
            .fixedSize(horizontal: true, vertical: false)

            PlumeIconButton(
                systemImage: "chevron.up",
                size: 24,
                iconSize: 11,
                helpText: l("trackers_ai.drawer.collapse"),
                accessibilityLabelText: l("trackers_ai.drawer.collapse")
            ) {
                onCollapse()
            }
        }
    }

    private func statusBadge(for report: TrackersAiConciergeReport) -> some View {
        let labelKey: String
        let fg: Color
        let bg: Color
        if report.fromCache {
            labelKey = "trackers_ai.drawer.badge.cached"
            fg = palette.accentPrimary
            bg = palette.accentPrimarySoft
        } else if report.isDemoFallback {
            labelKey = "trackers_ai.drawer.badge.demo"
            fg = palette.accentAi
            bg = palette.accentAiSoft
        } else if isAiEnabled {
            labelKey = "trackers_ai.drawer.badge.live"
            fg = palette.accentSuccess
            bg = palette.accentSuccessSoft
        } else {
            labelKey = "trackers_ai.drawer.badge.heuristic"
            fg = palette.accentWarning
            bg = palette.accentWarningSoft
        }

        return Text(l(labelKey))
            .font(.system(size: 10, weight: .semibold))
            .foregroundStyle(fg)
            .padding(.horizontal, 7)
            .padding(.vertical, 2)
            .background(Capsule().fill(bg))
            .fixedSize(horizontal: true, vertical: false)
    }

    // MARK: - States & Sections

    private var disabledAiStrip: some View {
        HStack(spacing: PlumeMetrics.space2 + 2) {
            Image(systemName: "sparkles")
                .font(.system(size: 13, weight: .semibold))
                .foregroundStyle(palette.accentAi)
            VStack(alignment: .leading, spacing: 2) {
                Text(l("trackers_ai.drawer.disabled_title"))
                    .plumeFont(PlumeTypography.caption)
                    .fontWeight(.semibold)
                    .foregroundStyle(palette.inkPrimary)
                Text(l("trackers_ai.drawer.disabled_body"))
                    .plumeFont(PlumeTypography.caption)
                    .foregroundStyle(palette.inkSecondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
            Spacer(minLength: 8)
            Button(l("trackers_ai.drawer.open_settings")) {
                onOpenSettings()
            }
            .buttonStyle(SettingsActionButtonStyle(variant: .primary, compact: true))
            .fixedSize(horizontal: true, vertical: false)
        }
        .padding(.horizontal, 10)
        .padding(.vertical, 8)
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

    private var loadingState: some View {
        HStack(spacing: 8) {
            ProgressView()
                .controlSize(.small)
            Text(l("trackers_ai.drawer.loading"))
                .plumeFont(PlumeTypography.callout)
                .foregroundStyle(palette.inkSecondary)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.vertical, PlumeMetrics.space2)
    }

    private var emptyPromptStrip: some View {
        Text(items.isEmpty ? l("trackers_ai.drawer.no_items") : l("trackers_ai.drawer.empty"))
            .plumeFont(PlumeTypography.caption)
            .foregroundStyle(palette.inkSecondary)
            .padding(.vertical, 4)
    }

    private func executiveBriefBlock(_ report: TrackersAiConciergeReport) -> some View {
        VStack(alignment: .leading, spacing: 3) {
            Text(l("trackers_ai.drawer.brief_title"))
                .plumeFont(PlumeTypography.sectionHeader)
                .foregroundStyle(palette.inkSecondary)
            Text(report.executiveBrief)
                .plumeFont(PlumeTypography.callout)
                .foregroundStyle(palette.inkPrimary)
                .fixedSize(horizontal: false, vertical: true)
        }
        .padding(.horizontal, 10)
        .padding(.vertical, 7)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm).fill(palette.surfaceSubtle))
    }

    private func priorityQueueSection(_ actions: [TrackersAiActionItem]) -> some View {
        let lookup = itemsByDedupKey
        return VStack(alignment: .leading, spacing: 5) {
            Text(l("trackers_ai.drawer.queue_title"))
                .plumeFont(PlumeTypography.sectionHeader)
                .foregroundStyle(palette.inkSecondary)

            ForEach(Array(actions.prefix(4).enumerated()), id: \.element.id) { idx, action in
                let matchedItem = lookup[action.dedupKey]
                actionQueueRow(rank: idx + 1, action: action, item: matchedItem)
            }
        }
    }

    private func actionQueueRow(rank: Int, action: TrackersAiActionItem, item: TrackerHubItem?) -> some View {
        let sevFg = severityColor(action.severity)
        let sevBg = severitySoftColor(action.severity)

        return HStack(alignment: .center, spacing: 8) {
            Text("#\(rank)")
                .font(.system(size: 10.5, weight: .bold, design: .rounded).monospacedDigit())
                .foregroundStyle(palette.accentAi)
                .frame(width: 22, height: 22)
                .background(Circle().fill(palette.accentAiSoft))

            VStack(alignment: .leading, spacing: 2) {
                HStack(spacing: 6) {
                    Text(action.title)
                        .plumeFont(PlumeTypography.callout)
                        .fontWeight(.medium)
                        .foregroundStyle(palette.inkPrimary)
                        .lineLimit(1)

                    Text(action.severity.localizedTitle(localeCode: localeCode))
                        .font(.system(size: 9.5, weight: .semibold))
                        .foregroundStyle(sevFg)
                        .padding(.horizontal, 5.5)
                        .padding(.vertical, 1.5)
                        .background(Capsule().fill(sevBg))
                        .fixedSize(horizontal: true, vertical: false)
                }

                Text(action.nextStep)
                    .plumeFont(PlumeTypography.caption)
                    .foregroundStyle(palette.inkSecondary)
                    .lineLimit(1)
            }

            Spacer(minLength: 4)

            if let item {
                PlumeSubtlePillButton(
                    title: "\(l("trackers_ai.drawer.draft_btn")) · \(action.recommendedIntent.localizedTitle(localeCode: localeCode))",
                    systemImage: "sparkles",
                    prominentTint: palette.accentAi,
                    horizontalPadding: 8
                ) {
                    onDraftSupport(item, action.recommendedIntent)
                }
                .fixedSize(horizontal: true, vertical: false)
            }
        }
        .padding(.horizontal, 8)
        .padding(.vertical, 6)
        .background(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm).fill(palette.surfaceCard))
        .overlay(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm).strokeBorder(palette.borderSubtle, lineWidth: 1))
    }

    private func riskStripSection(_ risks: [String]) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(l("trackers_ai.drawer.risks_title"))
                .plumeFont(PlumeTypography.sectionHeader)
                .foregroundStyle(palette.accentWarning)

            ForEach(Array(risks.enumerated()), id: \.offset) { _, risk in
                HStack(alignment: .top, spacing: 6) {
                    Image(systemName: "exclamationmark.triangle.fill")
                        .font(.system(size: 10.5))
                        .foregroundStyle(palette.accentWarning)
                        .padding(.top, 2)
                    Text(risk)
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

    private func severityColor(_ severity: TrackersAiSeverity) -> Color {
        switch severity {
        case .urgent: return palette.accentDanger
        case .attention: return palette.accentWarning
        case .ok: return palette.accentSuccess
        }
    }

    private func severitySoftColor(_ severity: TrackersAiSeverity) -> Color {
        switch severity {
        case .urgent: return palette.accentDangerSoft
        case .attention: return palette.accentWarningSoft
        case .ok: return palette.accentSuccessSoft
        }
    }

    private func l(_ key: String) -> String {
        TrackersAiConciergeL10n.string(key, localeCode: localeCode)
    }
}
