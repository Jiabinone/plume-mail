import PlumeAppCore
import PlumeModels
import PlumeProductivityKit
import SwiftUI

/// Compact Plume Atelier inline drawer inside `EmailActionTasksCardView`,
/// surfacing AI-mined implicit commitments, owner/priority badges, Fact Guard status,
/// 1-click adoption in Native / Original / Bilingual format, and launch to the 780x580 Studio.
package struct EmailActionTasksAiDrawerView: View {
    package let analysis: EmailTaskAiAnalysis?
    package let isLoading: Bool
    package let errorMessage: String?
    package let statusMessage: String?
    package let isAiEnabled: Bool
    package let isDemoActive: Bool
    package let localeCode: String
    @Binding package var titleFormat: EmailTaskAiTitleFormat
    package let onRefresh: () -> Void
    package let onAdoptItem: (EmailTaskAiExtractedItem) -> Void
    package let onAdoptAllNew: () -> Void
    package let onOpenStudio: () -> Void
    package let onOpenSettings: () -> Void
    package let onClose: () -> Void

    @Environment(\.plumePalette) private var palette
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    package init(
        analysis: EmailTaskAiAnalysis?,
        isLoading: Bool,
        errorMessage: String?,
        statusMessage: String?,
        isAiEnabled: Bool,
        isDemoActive: Bool,
        localeCode: String,
        titleFormat: Binding<EmailTaskAiTitleFormat>,
        onRefresh: @escaping () -> Void,
        onAdoptItem: @escaping (EmailTaskAiExtractedItem) -> Void,
        onAdoptAllNew: @escaping () -> Void,
        onOpenStudio: @escaping () -> Void,
        onOpenSettings: @escaping () -> Void,
        onClose: @escaping () -> Void
    ) {
        self.analysis = analysis
        self.isLoading = isLoading
        self.errorMessage = errorMessage
        self.statusMessage = statusMessage
        self.isAiEnabled = isAiEnabled
        self.isDemoActive = isDemoActive
        self.localeCode = localeCode
        self._titleFormat = titleFormat
        self.onRefresh = onRefresh
        self.onAdoptItem = onAdoptItem
        self.onAdoptAllNew = onAdoptAllNew
        self.onOpenStudio = onOpenStudio
        self.onOpenSettings = onOpenSettings
        self.onClose = onClose
    }

    private func s(_ key: String) -> String {
        EmailActionTasksAiL10n.string(key, localeCode: localeCode)
    }

    private func sf(_ key: String, _ args: CVarArg...) -> String {
        let isZh = localeCode.lowercased().hasPrefix("zh")
        let locale = Locale(identifier: isZh ? "zh_Hans" : "en")
        return String(format: s(key), locale: locale, arguments: args)
    }

    package var body: some View {
        PlumeGlassCard(
            cornerRadius: PlumeMetrics.radiusMd,
            padding: EdgeInsets(top: 10, leading: 12, bottom: 10, trailing: 12),
            elevation: .flat,
            accentBarColor: palette.accentAi,
            tint: palette.accentAi
        ) {
            VStack(alignment: .leading, spacing: PlumeMetrics.space2) {
                headerRow
                Rectangle().fill(palette.borderSubtle).frame(height: 1)

                if let errorMessage, !errorMessage.isEmpty {
                    noticeBanner(errorMessage, icon: "exclamationmark.triangle.fill", tint: palette.accentWarning, softBg: palette.accentWarningSoft)
                }

                if let statusMessage, !statusMessage.isEmpty {
                    noticeBanner(statusMessage, icon: "checkmark.circle.fill", tint: palette.accentSuccess, softBg: palette.accentSuccessSoft)
                }

                if !isAiEnabled && !isDemoActive {
                    offlineHintBar
                }

                if isLoading && analysis == nil {
                    loadingView
                } else if let analysis {
                    statsAndFormatBar(analysis)
                    itemsPreviewList(analysis)
                    footerRow(analysis)
                } else {
                    Text(s("action_tasks_ai.drawer.empty"))
                        .plumeFont(PlumeTypography.caption)
                        .foregroundStyle(palette.inkSecondary)
                        .padding(.vertical, 4)
                }
            }
        }
    }

    // MARK: - Header

    private var headerRow: some View {
        HStack(spacing: PlumeMetrics.space2) {
            ZStack {
                PlumeMetrics.roundedShape(PlumeMetrics.radiusSm)
                    .fill(palette.accentAiSoft)
                Image(systemName: "sparkles")
                    .font(.system(size: 11, weight: .semibold))
                    .foregroundStyle(palette.accentAi)
            }
            .frame(width: 22, height: 22)

            VStack(alignment: .leading, spacing: 1) {
                HStack(spacing: 6) {
                    Text(s("action_tasks_ai.drawer.title"))
                        .plumeFont(PlumeTypography.callout)
                        .fontWeight(.semibold)
                        .foregroundStyle(palette.inkPrimary)
                        .lineLimit(1)

                    if let analysis {
                        engineBadge(analysis)
                        factGuardBadge(analysis.factCheck)
                    }
                }
                Text(s("action_tasks_ai.drawer.subtitle"))
                    .plumeFont(PlumeTypography.timestamp)
                    .foregroundStyle(palette.inkTertiary)
                    .lineLimit(1)
            }

            Spacer(minLength: PlumeMetrics.space2)

            PlumeIconButton(
                systemImage: "arrow.clockwise",
                isDisabled: isLoading,
                size: 22,
                iconSize: 10.5,
                helpText: s("action_tasks_ai.drawer.refresh"),
                accessibilityLabelText: s("action_tasks_ai.drawer.refresh"),
                action: onRefresh
            )

            PlumeIconButton(
                systemImage: "xmark",
                size: 22,
                iconSize: 10,
                helpText: s("action_tasks_ai.drawer.close"),
                accessibilityLabelText: s("action_tasks_ai.drawer.close"),
                action: onClose
            )
        }
    }

    // MARK: - Stats & Format Selector

    private func statsAndFormatBar(_ analysis: EmailTaskAiAnalysis) -> some View {
        HStack(spacing: 6) {
            statCapsule(sf("action_tasks_ai.stat.new_tasks", Int64(analysis.newItemsCount)), fg: palette.accentAi, bg: palette.accentAiSoft)
            statCapsule(sf("action_tasks_ai.stat.my_tasks", Int64(analysis.myActionCount)), fg: palette.accentPrimary, bg: palette.accentPrimarySoft)
            if analysis.senderWaitCount > 0 {
                statCapsule(sf("action_tasks_ai.stat.sender_tasks", Int64(analysis.senderWaitCount)), fg: palette.inkSecondary, bg: palette.surfaceSubtle)
            }
            if analysis.urgentOrHighCount > 0 {
                statCapsule(sf("action_tasks_ai.stat.urgent_tasks", Int64(analysis.urgentOrHighCount)), fg: palette.accentWarning, bg: palette.accentWarningSoft)
            }

            Spacer(minLength: PlumeMetrics.space1)

            HStack(spacing: 3) {
                Text(s("action_tasks_ai.format.label"))
                    .font(.system(size: 10, weight: .medium))
                    .foregroundStyle(palette.inkTertiary)

                ForEach(EmailTaskAiTitleFormat.allCases) { fmt in
                    let active = titleFormat == fmt
                    Button {
                        PlumeMotion.perform(PlumeMotion.snappy, reduceMotion: reduceMotion) {
                            titleFormat = fmt
                        }
                    } label: {
                        Text(fmt.localizedTitle(localeCode: localeCode))
                            .font(.system(size: 10, weight: active ? .semibold : .medium))
                            .foregroundStyle(active ? palette.inkPrimary : palette.inkSecondary)
                            .padding(.horizontal, 6)
                            .padding(.vertical, 2.5)
                            .background(Capsule().fill(active ? palette.accentAiSoft : palette.surfaceSubtle))
                    }
                    .buttonStyle(.plain)
                }
            }
        }
    }

    // MARK: - Mined Items Preview

    private func itemsPreviewList(_ analysis: EmailTaskAiAnalysis) -> some View {
        VStack(alignment: .leading, spacing: 5) {
            if analysis.items.isEmpty {
                Text(s("action_tasks_ai.drawer.empty"))
                    .plumeFont(PlumeTypography.caption)
                    .foregroundStyle(palette.inkSecondary)
                    .padding(.vertical, 4)
            } else {
                ForEach(analysis.items.prefix(4)) { item in
                    previewItemRow(item)
                }
                if analysis.items.count > 4 {
                    Text(sf("action_tasks_ai.drawer.more_items", Int64(analysis.items.count - 4)))
                        .plumeFont(PlumeTypography.timestamp)
                        .foregroundStyle(palette.accentAi)
                        .padding(.top, 1)
                }
            }
        }
    }

    private func previewItemRow(_ item: EmailTaskAiExtractedItem) -> some View {
        let shape = PlumeMetrics.roundedShape(PlumeMetrics.radiusSm)
        let formattedTitle = EmailActionTasksAiEngine.formatTitle(for: item, format: titleFormat)
        let priorityTint = color(for: item.priority)
        let ownerTint = color(for: item.owner)

        return HStack(alignment: .top, spacing: PlumeMetrics.space2) {
            VStack(alignment: .leading, spacing: 3) {
                HStack(spacing: 5) {
                    badgePill(
                        item.priority.localizedTitle(localeCode: localeCode),
                        systemImage: item.priority.systemImage,
                        fg: priorityTint,
                        bg: priorityTint.opacity(palette.isDark ? 0.20 : 0.12)
                    )
                    badgePill(
                        item.owner.localizedTitle(localeCode: localeCode),
                        systemImage: item.owner.systemImage,
                        fg: ownerTint,
                        bg: ownerTint.opacity(palette.isDark ? 0.18 : 0.10)
                    )
                    if let dueHint = item.dueHint, !dueHint.isEmpty {
                        badgePill(
                            dueHint,
                            systemImage: "clock",
                            fg: palette.accentWarning,
                            bg: palette.accentWarningSoft
                        )
                    }
                    if let tz = item.timezoneCue, !tz.isEmpty {
                        Text(tz)
                            .font(.system(size: 9.5, weight: .semibold))
                            .foregroundStyle(palette.inkTertiary)
                            .lineLimit(1)
                    }
                }

                Text(formattedTitle)
                    .plumeFont(PlumeTypography.caption)
                    .fontWeight(.medium)
                    .foregroundStyle(palette.inkPrimary)
                    .lineLimit(2)
                    .fixedSize(horizontal: false, vertical: true)

                if titleFormat == .targetLanguage && item.sourceTitle != item.translatedTitle {
                    Text(item.sourceTitle)
                        .font(.system(size: 10.5))
                        .foregroundStyle(palette.inkTertiary)
                        .lineLimit(1)
                }
            }

            Spacer(minLength: PlumeMetrics.space2)

            if item.isAlreadyInChecklist {
                HStack(spacing: 3) {
                    Image(systemName: "checkmark.circle.fill")
                        .font(.system(size: 10, weight: .semibold))
                    Text(s("action_tasks_ai.drawer.in_checklist"))
                        .font(.system(size: 10.5, weight: .semibold))
                }
                .foregroundStyle(palette.accentSuccess)
                .padding(.horizontal, 7)
                .padding(.vertical, 4)
                .background(Capsule().fill(palette.accentSuccessSoft))
                .fixedSize(horizontal: true, vertical: false)
            } else {
                PlumeSubtlePillButton(
                    title: s("action_tasks_ai.drawer.adopt_one"),
                    systemImage: "plus",
                    prominentTint: palette.accentPrimary,
                    horizontalPadding: 8
                ) {
                    onAdoptItem(item)
                }
                .fixedSize(horizontal: true, vertical: false)
            }
        }
        .padding(.horizontal, 8)
        .padding(.vertical, 6)
        .background(shape.fill(palette.surfaceSubtle.opacity(0.8)))
        .overlay(shape.strokeBorder(palette.borderSubtle, lineWidth: 1))
    }

    // MARK: - Footer & Notices

    private func footerRow(_ analysis: EmailTaskAiAnalysis) -> some View {
        HStack(spacing: PlumeMetrics.space2) {
            if analysis.newItemsCount > 0 {
                PlumeSubtlePillButton(
                    title: sf("action_tasks_ai.drawer.adopt_all", Int64(analysis.newItemsCount)),
                    systemImage: "checklist.checked",
                    prominentTint: palette.accentPrimary,
                    horizontalPadding: 9,
                    action: onAdoptAllNew
                )
            } else {
                badgePill(
                    s("action_tasks_ai.drawer.adopt_all_done"),
                    systemImage: "checkmark.seal.fill",
                    fg: palette.accentSuccess,
                    bg: palette.accentSuccessSoft
                )
            }

            Spacer(minLength: 0)

            PlumeSubtlePillButton(
                title: s("action_tasks_ai.drawer.open_studio"),
                systemImage: "rectangle.expand.diagonal",
                prominentTint: palette.accentAi,
                horizontalPadding: 10,
                action: onOpenStudio
            )
        }
        .padding(.top, 2)
    }

    private var loadingView: some View {
        HStack(spacing: PlumeMetrics.space2) {
            ProgressView().controlSize(.small)
            Text(s("action_tasks_ai.drawer.loading"))
                .plumeFont(PlumeTypography.caption)
                .foregroundStyle(palette.inkSecondary)
        }
        .padding(.vertical, 6)
    }

    private var offlineHintBar: some View {
        HStack(spacing: PlumeMetrics.space2) {
            Image(systemName: "info.circle")
                .font(.system(size: 11, weight: .semibold))
                .foregroundStyle(palette.accentAi)
            Text(s("action_tasks_ai.drawer.offline_hint"))
                .plumeFont(PlumeTypography.timestamp)
                .foregroundStyle(palette.inkSecondary)
                .lineLimit(2)
            Spacer(minLength: 0)
            PlumeSubtlePillButton(
                title: s("action_tasks_ai.drawer.open_settings"),
                horizontalPadding: 8,
                action: onOpenSettings
            )
        }
        .padding(.horizontal, 8)
        .padding(.vertical, 5)
        .background(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm).fill(palette.surfaceSubtle))
    }

    private func noticeBanner(_ text: String, icon: String, tint: Color, softBg: Color) -> some View {
        HStack(spacing: 6) {
            Image(systemName: icon)
                .font(.system(size: 11, weight: .semibold))
                .foregroundStyle(tint)
            Text(text)
                .plumeFont(PlumeTypography.timestamp)
                .foregroundStyle(palette.inkPrimary)
                .lineLimit(2)
            Spacer(minLength: 0)
        }
        .padding(.horizontal, 8)
        .padding(.vertical, 5)
        .background(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm).fill(softBg))
    }

    // MARK: - Badges & Color Helpers

    private func engineBadge(_ analysis: EmailTaskAiAnalysis) -> some View {
        let labelKey: String = if analysis.isDemoData {
            "action_tasks_ai.badge.demo"
        } else if analysis.fromCache {
            "action_tasks_ai.badge.cached"
        } else if analysis.usedLiveAi {
            "action_tasks_ai.badge.live"
        } else {
            "action_tasks_ai.badge.local"
        }
        let tint: Color = analysis.usedLiveAi ? palette.accentAi : palette.inkSecondary
        let bg: Color = analysis.usedLiveAi ? palette.accentAiSoft : palette.surfaceSubtle
        return statCapsule(s(labelKey), fg: tint, bg: bg)
    }

    private func factGuardBadge(_ factCheck: EmailTaskAiFactCheck) -> some View {
        if factCheck.isClean {
            return badgePill(
                s("action_tasks_ai.badge.fact_ok"),
                systemImage: "checkmark.shield",
                fg: palette.accentSuccess,
                bg: palette.accentSuccessSoft
            )
        }
        return badgePill(
            sf("action_tasks_ai.badge.fact_warn", Int64(factCheck.missingFacts.count)),
            systemImage: "exclamationmark.shield",
            fg: palette.accentWarning,
            bg: palette.accentWarningSoft
        )
    }

    private func statCapsule(_ text: String, fg: Color, bg: Color) -> some View {
        Text(text)
            .font(.system(size: 10, weight: .semibold))
            .foregroundStyle(fg)
            .padding(.horizontal, 6.5)
            .padding(.vertical, 2)
            .background(Capsule().fill(bg))
            .fixedSize(horizontal: true, vertical: false)
    }

    private func badgePill(_ text: String, systemImage: String, fg: Color, bg: Color) -> some View {
        HStack(spacing: 3) {
            Image(systemName: systemImage)
                .font(.system(size: 8.5, weight: .semibold))
            Text(text)
                .font(.system(size: 10, weight: .semibold))
                .lineLimit(1)
        }
        .foregroundStyle(fg)
        .padding(.horizontal, 6)
        .padding(.vertical, 2)
        .background(Capsule().fill(bg))
        .fixedSize(horizontal: true, vertical: false)
    }

    private func color(for priority: EmailTaskAiPriority) -> Color {
        switch priority {
        case .urgent: palette.accentDanger
        case .high: palette.accentWarning
        case .normal: palette.accentPrimary
        }
    }

    private func color(for owner: EmailTaskAiOwner) -> Color {
        switch owner {
        case .me: palette.accentPrimary
        case .sender: palette.accentWarning
        case .colleague: palette.accentAi
        }
    }
}
