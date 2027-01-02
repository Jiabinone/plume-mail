import PlumeAppCore
import PlumeModels
import PlumeProductivityKit
import SwiftUI

/// Collapsible Atelier drawer inside `MeetingsAgendaHubView` presenting
/// cross-meeting bilingual executive briefing, conflict/readiness badges,
/// top prioritized actions, and 1-click jump to Studio or per-meeting AI Prep.
package struct MeetingsAgendaAiDrawerView: View {
    package let briefing: MeetingsAgendaAiBriefing?
    package let scopedItems: [MeetingAgendaItem]
    package let isLoading: Bool
    package let errorMessage: String?
    package let isAiEnabled: Bool
    package let isDemoActive: Bool
    package let glossaryCount: Int
    package let didCopyHandover: Bool
    package let localeCode: String
    @Binding package var scope: MeetingsAgendaAiFocusScope
    @Binding package var targetLanguage: TranslationTargetLanguage
    package let onRefresh: () -> Void
    package let onCopyMarkdown: () -> Void
    package let onOpenStudio: () -> Void
    package let onOpenMeetingPrep: (String) -> Void
    package let onOpenSourceEmail: (String) -> Void
    package let onOpenSettings: () -> Void
    package let onCollapse: () -> Void

    @Environment(\.plumePalette) private var palette
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    package init(
        briefing: MeetingsAgendaAiBriefing?,
        scopedItems: [MeetingAgendaItem],
        isLoading: Bool,
        errorMessage: String?,
        isAiEnabled: Bool,
        isDemoActive: Bool,
        glossaryCount: Int,
        didCopyHandover: Bool,
        localeCode: String,
        scope: Binding<MeetingsAgendaAiFocusScope>,
        targetLanguage: Binding<TranslationTargetLanguage>,
        onRefresh: @escaping () -> Void,
        onCopyMarkdown: @escaping () -> Void,
        onOpenStudio: @escaping () -> Void,
        onOpenMeetingPrep: @escaping (String) -> Void,
        onOpenSourceEmail: @escaping (String) -> Void,
        onOpenSettings: @escaping () -> Void,
        onCollapse: @escaping () -> Void
    ) {
        self.briefing = briefing
        self.scopedItems = scopedItems
        self.isLoading = isLoading
        self.errorMessage = errorMessage
        self.isAiEnabled = isAiEnabled
        self.isDemoActive = isDemoActive
        self.glossaryCount = glossaryCount
        self.didCopyHandover = didCopyHandover
        self.localeCode = localeCode
        self._scope = scope
        self._targetLanguage = targetLanguage
        self.onRefresh = onRefresh
        self.onCopyMarkdown = onCopyMarkdown
        self.onOpenStudio = onOpenStudio
        self.onOpenMeetingPrep = onOpenMeetingPrep
        self.onOpenSourceEmail = onOpenSourceEmail
        self.onOpenSettings = onOpenSettings
        self.onCollapse = onCollapse
    }

    private func s(_ key: String) -> String {
        MeetingsAgendaAiL10n.string(key, localeCode: localeCode)
    }

    package var body: some View {
        PlumeGlassCard(
            cornerRadius: PlumeMetrics.radiusLg,
            padding: EdgeInsets(top: 12, leading: 14, bottom: 12, trailing: 14),
            elevation: .card,
            accentBarColor: palette.accentAi,
            tint: palette.accentAi
        ) {
            VStack(alignment: .leading, spacing: PlumeMetrics.space2 + 2) {
                headerRow
                scopeAndMetricsStrip

                if !isAiEnabled && !isDemoActive {
                    offlineBanner
                }

                if let errorMessage, !errorMessage.isEmpty {
                    errorBanner(errorMessage)
                }

                Rectangle().fill(palette.borderSubtle).frame(height: 1)

                if isLoading && briefing == nil {
                    loadingState
                } else if let briefing {
                    briefingBody(briefing)
                } else {
                    Text(s("meetings_agenda_ai.drawer.empty"))
                        .plumeFont(PlumeTypography.caption)
                        .foregroundStyle(palette.inkSecondary)
                        .padding(.vertical, 4)
                }

                Rectangle().fill(palette.borderSubtle).frame(height: 1)
                footerRow
            }
        }
    }

    // MARK: - Header & Controls

    private var headerRow: some View {
        ViewThatFits(in: .horizontal) {
            HStack(spacing: PlumeMetrics.space2) {
                titleBlock
                Spacer(minLength: PlumeMetrics.space2)
                controlsBlock
            }
            VStack(alignment: .leading, spacing: 6) {
                titleBlock
                HStack(spacing: PlumeMetrics.space2) {
                    Spacer(minLength: 0)
                    controlsBlock
                }
            }
        }
    }

    private var titleBlock: some View {
        HStack(spacing: PlumeMetrics.space2) {
            ZStack {
                PlumeMetrics.roundedShape(PlumeMetrics.radiusSm).fill(palette.accentAiSoft)
                Image(systemName: "sparkles")
                    .font(.system(size: 11.5, weight: .semibold))
                    .foregroundStyle(palette.accentAi)
            }
            .frame(width: 24, height: 24)

            VStack(alignment: .leading, spacing: 1) {
                HStack(spacing: 6) {
                    Text(s("meetings_agenda_ai.drawer.title"))
                        .plumeFont(PlumeTypography.callout)
                        .fontWeight(.semibold)
                        .foregroundStyle(palette.inkPrimary)
                        .lineLimit(1)

                    if let briefing {
                        badgePill(
                            briefing.source.localizedBadge(isDemo: isDemoActive, localeCode: localeCode),
                            fg: briefing.source == .ai ? palette.accentAi : palette.inkSecondary,
                            bg: briefing.source == .ai ? palette.accentAiSoft : palette.surfaceSubtle
                        )
                        if briefing.fromCache {
                            badgePill(s("meetings_agenda_ai.badge.cached"), fg: palette.accentSuccess, bg: palette.accentSuccessSoft)
                        }
                    }
                }
                Text(s("meetings_agenda_ai.drawer.subtitle"))
                    .plumeFont(PlumeTypography.timestamp)
                    .foregroundStyle(palette.inkTertiary)
                    .lineLimit(1)
            }
        }
    }

    private var controlsBlock: some View {
        HStack(spacing: 6) {
            languageMenu
            PlumeIconButton(
                systemImage: "arrow.clockwise",
                isDisabled: isLoading,
                size: 24,
                iconSize: 11,
                helpText: s("meetings_agenda_ai.drawer.refresh"),
                accessibilityLabelText: s("meetings_agenda_ai.drawer.refresh"),
                action: onRefresh
            )
            PlumeIconButton(
                systemImage: "chevron.up",
                size: 24,
                iconSize: 10.5,
                helpText: s("meetings_agenda_ai.drawer.collapse"),
                accessibilityLabelText: s("meetings_agenda_ai.drawer.collapse"),
                action: onCollapse
            )
        }
    }

    private var languageMenu: some View {
        Menu {
            ForEach(TranslationTargetLanguage.allCases) { lang in
                Button {
                    targetLanguage = lang
                    onRefresh()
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
                    .plumeFont(PlumeTypography.timestamp)
                    .fontWeight(.semibold)
                    .lineLimit(1)
                Image(systemName: "chevron.down")
                    .font(.system(size: 8.5, weight: .semibold))
            }
            .foregroundStyle(palette.inkPrimary)
            .padding(.horizontal, 8)
            .padding(.vertical, 4)
            .background(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm).fill(palette.surfaceSubtle))
            .overlay(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm).strokeBorder(palette.borderSubtle, lineWidth: 1))
        }
        .menuStyle(.borderlessButton)
        .menuIndicator(.hidden)
        .fixedSize(horizontal: true, vertical: false)
    }

    private var scopeAndMetricsStrip: some View {
        let conflicts = scopedItems.filter(\.hasConflict).count
        let pending = scopedItems.filter { $0.rsvpState == .pending && !$0.isPast() }.count
        let missingLinks = scopedItems.filter { $0.verifiedJoinUrl == nil && $0.copyableCredentials == nil && !$0.isPast() }.count

        return PlumeFlowLayout(horizontalSpacing: 6, verticalSpacing: 5) {
            ForEach(MeetingsAgendaAiFocusScope.allCases) { option in
                let active = scope == option
                Button {
                    PlumeMotion.perform(PlumeMotion.snappy, reduceMotion: reduceMotion) {
                        scope = option
                    }
                    onRefresh()
                } label: {
                    HStack(spacing: 4) {
                        Image(systemName: option.systemImage)
                            .font(.system(size: 9.5, weight: .semibold))
                        Text(option.localizedTitle(localeCode: localeCode))
                            .plumeFont(PlumeTypography.timestamp)
                            .fontWeight(active ? .semibold : .medium)
                    }
                    .foregroundStyle(active ? palette.accentAi : palette.inkSecondary)
                    .padding(.horizontal, 8)
                    .padding(.vertical, 3.5)
                    .background(Capsule().fill(active ? palette.accentAiSoft : palette.surfaceSubtle))
                }
                .buttonStyle(.plain)
            }

            if conflicts > 0 {
                badgePill(
                    String(format: s("meetings_agenda_ai.badge.conflicts"), Int64(conflicts)),
                    fg: palette.accentDanger,
                    bg: palette.accentDangerSoft
                )
            }
            if pending > 0 {
                badgePill(
                    String(format: s("meetings_agenda_ai.badge.pending_rsvp"), Int64(pending)),
                    fg: palette.accentOtp,
                    bg: palette.accentOtpSoft
                )
            }
            if missingLinks > 0 {
                badgePill(
                    String(format: s("meetings_agenda_ai.badge.missing_links"), Int64(missingLinks)),
                    fg: palette.accentWarning,
                    bg: palette.accentWarningSoft
                )
            }
            if glossaryCount > 0 {
                badgePill(
                    String(format: s("meetings_agenda_ai.badge.glossary"), Int64(glossaryCount)),
                    fg: palette.accentPrimary,
                    bg: palette.accentPrimarySoft
                )
            }
        }
    }

    // MARK: - Briefing Content

    private func briefingBody(_ briefing: MeetingsAgendaAiBriefing) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            VStack(alignment: .leading, spacing: 3) {
                Text(briefing.headline)
                    .plumeFont(PlumeTypography.callout)
                    .fontWeight(.semibold)
                    .foregroundStyle(palette.inkPrimary)
                    .fixedSize(horizontal: false, vertical: true)

                if !briefing.secondaryHeadline.isEmpty && briefing.secondaryHeadline != briefing.headline {
                    Text(briefing.secondaryHeadline)
                        .plumeFont(PlumeTypography.timestamp)
                        .foregroundStyle(palette.inkTertiary)
                        .fixedSize(horizontal: false, vertical: true)
                }

                Text(briefing.executiveSummary)
                    .plumeFont(PlumeTypography.caption)
                    .foregroundStyle(palette.inkSecondary)
                    .fixedSize(horizontal: false, vertical: true)
            }

            if !briefing.rankedMeetings.isEmpty {
                VStack(alignment: .leading, spacing: 5) {
                    Text(s("meetings_agenda_ai.drawer.top_priorities"))
                        .plumeFont(PlumeTypography.timestamp)
                        .fontWeight(.semibold)
                        .foregroundStyle(palette.inkTertiary)

                    ForEach(briefing.rankedMeetings.prefix(3)) { rank in
                        priorityRow(rank)
                    }
                }
            }
        }
    }

    private func priorityRow(_ rank: MeetingsAgendaAiMeetingRank) -> some View {
        let tint = tierTint(rank.tier)
        return HStack(spacing: 8) {
            HStack(spacing: 4) {
                Image(systemName: rank.tier.systemImage)
                    .font(.system(size: 9.5, weight: .semibold))
                Text(rank.tier.localizedTitle(localeCode: localeCode))
                    .font(.system(size: 10, weight: .semibold))
            }
            .foregroundStyle(tint)
            .padding(.horizontal, 6.5)
            .padding(.vertical, 2.5)
            .background(Capsule().fill(tint.opacity(palette.isDark ? 0.18 : 0.11)))
            .fixedSize(horizontal: true, vertical: false)

            VStack(alignment: .leading, spacing: 1) {
                Text(rank.title)
                    .plumeFont(PlumeTypography.caption)
                    .fontWeight(.medium)
                    .foregroundStyle(palette.inkPrimary)
                    .lineLimit(1)
                Text("\(rank.readinessGap) · \(rank.recommendedAction)")
                    .plumeFont(PlumeTypography.timestamp)
                    .foregroundStyle(palette.inkSecondary)
                    .lineLimit(1)
            }

            Spacer(minLength: 4)

            PlumeSubtlePillButton(
                title: s("meetings_agenda_ai.drawer.open_prep"),
                systemImage: "sparkles",
                horizontalPadding: 7
            ) {
                onOpenMeetingPrep(rank.meetingId)
            }
            .fixedSize(horizontal: true, vertical: false)

            PlumeIconButton(
                systemImage: "envelope.open",
                size: 22,
                iconSize: 10.5,
                helpText: s("meetings_agenda_ai.drawer.open_email"),
                accessibilityLabelText: s("meetings_agenda_ai.drawer.open_email")
            ) {
                onOpenSourceEmail(rank.meetingId)
            }
        }
        .padding(.horizontal, 8)
        .padding(.vertical, 6)
        .background(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm).fill(palette.surfaceCard))
        .overlay(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm).strokeBorder(palette.borderSubtle, lineWidth: 1))
    }

    // MARK: - Footer & Notices

    private var footerRow: some View {
        HStack(spacing: PlumeMetrics.space2) {
            PlumeSubtlePillButton(
                title: didCopyHandover ? s("meetings_agenda_ai.drawer.copied_md") : s("meetings_agenda_ai.drawer.copy_md"),
                systemImage: didCopyHandover ? "checkmark" : "doc.on.doc",
                horizontalPadding: 9
            ) {
                onCopyMarkdown()
            }
            .disabled(briefing == nil)

            Spacer(minLength: PlumeMetrics.space2)

            PlumeSubtlePillButton(
                title: s("meetings_agenda_ai.drawer.open_studio"),
                systemImage: "rectangle.expand.diagonal",
                prominentTint: palette.accentAi,
                horizontalPadding: 11
            ) {
                onOpenStudio()
            }
        }
    }

    private var loadingState: some View {
        HStack(spacing: 8) {
            ProgressView().controlSize(.small)
            Text(s("meetings_agenda_ai.drawer.loading"))
                .plumeFont(PlumeTypography.caption)
                .foregroundStyle(palette.inkSecondary)
        }
        .frame(maxWidth: .infinity, alignment: .center)
        .padding(.vertical, 12)
    }

    private var offlineBanner: some View {
        HStack(spacing: 8) {
            Image(systemName: "info.circle.fill")
                .font(.system(size: 11, weight: .semibold))
                .foregroundStyle(palette.accentAi)
            Text(s("meetings_agenda_ai.drawer.offline_hint"))
                .plumeFont(PlumeTypography.timestamp)
                .foregroundStyle(palette.inkSecondary)
                .fixedSize(horizontal: false, vertical: true)
            Spacer(minLength: 4)
            Button(s("meetings_agenda_ai.drawer.open_settings"), action: onOpenSettings)
                .buttonStyle(SettingsActionButtonStyle(variant: .secondary, compact: true))
        }
        .padding(8)
        .background(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm).fill(palette.accentAiSoft.opacity(0.55)))
    }

    private func errorBanner(_ message: String) -> some View {
        HStack(spacing: 6) {
            Image(systemName: "exclamationmark.triangle.fill")
                .font(.system(size: 11, weight: .semibold))
                .foregroundStyle(palette.accentWarning)
            Text(message)
                .plumeFont(PlumeTypography.timestamp)
                .foregroundStyle(palette.accentWarning)
                .lineLimit(2)
            Spacer(minLength: 0)
        }
        .padding(8)
        .background(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm).fill(palette.accentWarningSoft))
    }

    private func badgePill(_ text: String, fg: Color, bg: Color) -> some View {
        Text(text)
            .font(.system(size: 10, weight: .semibold))
            .foregroundStyle(fg)
            .padding(.horizontal, 7)
            .padding(.vertical, 2.5)
            .background(Capsule().fill(bg))
            .fixedSize(horizontal: true, vertical: false)
    }

    private func tierTint(_ tier: MeetingsAgendaTriageTier) -> Color {
        switch tier {
        case .rescheduleCandidate: return palette.accentDanger
        case .mustAttend: return palette.accentPrimary
        case .prepNeeded: return palette.accentOtp
        case .delegateOrAsync: return palette.inkSecondary
        }
    }
}
