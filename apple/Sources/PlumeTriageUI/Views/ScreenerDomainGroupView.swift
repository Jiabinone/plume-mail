import PlumeModels
import PlumeAppCore
import PlumeTriageKit
import SwiftUI

struct ScreenerIntentBadge: View {
    let intent: ScreenerSenderIntent
    let localeCode: String

    @Environment(\.plumePalette) private var palette

    private var colors: (foreground: Color, background: Color) {
        switch intent {
        case .personal:
            (palette.accentPrimary, palette.accentPrimarySoft)
        case .newsletterBulk:
            (palette.accentWarning, palette.accentWarningSoft)
        case .automatedNoReply:
            (palette.inkSecondary, palette.surfaceSubtle)
        case .receiptBilling:
            (palette.accentSuccess, palette.accentSuccessSoft)
        }
    }

    var body: some View {
        HStack(spacing: 4) {
            Image(systemName: intent.systemImage)
                .font(.system(size: 9.5, weight: .semibold))
            Text(intent.localizedTitle(localeCode: localeCode))
                .plumeFont(PlumeTypography.badgeCount)
                .lineLimit(1)
        }
        .foregroundStyle(colors.foreground)
        .padding(.horizontal, 7)
        .padding(.vertical, 2)
        .background(Capsule().fill(colors.background))
        .fixedSize(horizontal: true, vertical: false)
    }
}

struct ScreenerSearchField: View {
    @Binding var query: String
    var isFocused: FocusState<Bool>.Binding
    let localeCode: String

    @Environment(\.plumePalette) private var palette

    var body: some View {
        HStack(spacing: PlumeMetrics.space2) {
            Image(systemName: "magnifyingglass")
                .font(.system(size: 11.5, weight: .medium))
                .foregroundStyle(query.isEmpty ? palette.inkTertiary : palette.accentPrimary)

            TextField(
                ScreenerBatchL10n.string("screener2.search.placeholder", localeCode: localeCode),
                text: $query
            )
            .textFieldStyle(.plain)
            .plumeFont(PlumeTypography.caption)
            .foregroundStyle(palette.inkPrimary)
            .focused(isFocused)

            if !query.isEmpty {
                Button {
                    query = ""
                } label: {
                    Image(systemName: "xmark.circle.fill")
                        .font(.system(size: 12))
                        .foregroundStyle(palette.inkTertiary)
                }
                .buttonStyle(.plain)
                .focusEffectDisabled()
                .help(ScreenerBatchL10n.string("screener2.search.clear", localeCode: localeCode))
                .accessibilityLabel(ScreenerBatchL10n.string("screener2.search.clear", localeCode: localeCode))
            }
        }
        .padding(.horizontal, 10)
        .padding(.vertical, 6)
        .background(Capsule().fill(palette.surfaceSubtle))
        .overlay(Capsule().strokeBorder(palette.borderSubtle, lineWidth: 1))
    }
}

struct ScreenerPendingToolbarView: View {
    @Binding var searchQuery: String
    @Binding var viewMode: ScreenerViewMode
    @Binding var activeFilter: ScreenerPendingFilter
    var isSearchFocused: FocusState<Bool>.Binding
    let bulkFeedCount: Int
    let isBulkBusy: Bool
    let localeCode: String
    let onFeedAllBulk: () -> Void

    @Environment(\.plumePalette) private var palette
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        VStack(alignment: .leading, spacing: PlumeMetrics.space2) {
            HStack(spacing: PlumeMetrics.space2) {
                ScreenerSearchField(
                    query: $searchQuery,
                    isFocused: isSearchFocused,
                    localeCode: localeCode
                )

                viewModeSegmentedToggle
            }

            HStack(spacing: PlumeMetrics.space2) {
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 6) {
                        ForEach(ScreenerPendingFilter.allCases) { filter in
                            filterChip(filter)
                        }
                    }
                }

                if bulkFeedCount > 0 {
                    Button(action: onFeedAllBulk) {
                        HStack(spacing: 4) {
                            Image(systemName: "newspaper.fill")
                                .font(.system(size: 10, weight: .semibold))
                            Text(
                                ScreenerBatchL10n.format(
                                    "screener2.bulk_feed.button",
                                    localeCode: localeCode,
                                    Int64(bulkFeedCount)
                                )
                            )
                            .plumeFont(PlumeTypography.badgeCount)
                            .lineLimit(1)
                        }
                        .foregroundStyle(palette.accentWarning)
                        .padding(.horizontal, 9)
                        .padding(.vertical, 4)
                        .background(Capsule().fill(palette.accentWarningSoft))
                        .overlay(
                            Capsule().strokeBorder(
                                palette.accentWarning.opacity(palette.isDark ? 0.36 : 0.24),
                                lineWidth: 1
                            )
                        )
                    }
                    .buttonStyle(PlumePressButtonStyle())
                    .focusEffectDisabled()
                    .fixedSize(horizontal: true, vertical: false)
                    .disabled(isBulkBusy)
                }
            }
        }
        .padding(.horizontal, PlumeMetrics.space4)
        .padding(.vertical, PlumeMetrics.space2 + 2)
        .background(palette.canvasList.opacity(0.45))
        .overlay(alignment: .bottom) {
            Rectangle()
                .fill(palette.borderSubtle)
                .frame(height: 1)
        }
    }

    private var viewModeSegmentedToggle: some View {
        HStack(spacing: 2) {
            ForEach(ScreenerViewMode.allCases) { mode in
                let isSelected = viewMode == mode
                Button {
                    withAnimation(PlumeMotion.adaptive(PlumeMotion.snappy, reduceMotion: reduceMotion)) {
                        viewMode = mode
                    }
                } label: {
                    HStack(spacing: 4) {
                        Image(systemName: mode.systemImage)
                            .font(.system(size: 10, weight: .semibold))
                        Text(mode.localizedTitle(localeCode: localeCode))
                            .plumeFont(PlumeTypography.caption)
                            .fontWeight(isSelected ? .semibold : .medium)
                            .lineLimit(1)
                    }
                    .foregroundStyle(isSelected ? palette.inkPrimary : palette.inkSecondary)
                    .padding(.horizontal, 8)
                    .padding(.vertical, 4)
                    .background(
                        PlumeMetrics.roundedShape(PlumeMetrics.radiusSm)
                            .fill(isSelected ? palette.surfaceCard : Color.clear)
                    )
                    .overlay(
                        PlumeMetrics.roundedShape(PlumeMetrics.radiusSm)
                            .strokeBorder(isSelected ? palette.borderSubtle : Color.clear, lineWidth: 1)
                    )
                }
                .buttonStyle(PlumePressButtonStyle())
                .focusEffectDisabled()
                .fixedSize(horizontal: true, vertical: false)
            }
        }
        .padding(2)
        .background(
            PlumeMetrics.roundedShape(PlumeMetrics.radiusSm + 2)
                .fill(palette.surfaceSubtle)
        )
        .overlay(
            PlumeMetrics.roundedShape(PlumeMetrics.radiusSm + 2)
                .strokeBorder(palette.borderSubtle, lineWidth: 1)
        )
    }

    private func filterChip(_ filter: ScreenerPendingFilter) -> some View {
        let isSelected = activeFilter == filter
        return Button {
            withAnimation(PlumeMotion.adaptive(PlumeMotion.snappy, reduceMotion: reduceMotion)) {
                activeFilter = filter
            }
        } label: {
            Text(filter.localizedTitle(localeCode: localeCode))
                .plumeFont(PlumeTypography.caption)
                .fontWeight(isSelected ? .semibold : .medium)
                .foregroundStyle(isSelected ? palette.accentPrimary : palette.inkSecondary)
                .lineLimit(1)
                .padding(.horizontal, 9)
                .padding(.vertical, 4)
                .background(
                    Capsule().fill(isSelected ? palette.accentPrimarySoft : palette.surfaceSubtle)
                )
                .overlay(
                    Capsule().strokeBorder(
                        isSelected
                            ? palette.accentPrimary.opacity(palette.isDark ? 0.36 : 0.24)
                            : palette.borderSubtle,
                        lineWidth: 1
                    )
                )
        }
        .buttonStyle(PlumePressButtonStyle())
        .focusEffectDisabled()
        .fixedSize(horizontal: true, vertical: false)
    }
}

struct ScreenerDomainGroupCard: View {
    let group: ScreenerDomainGroup
    let isExpanded: Bool
    let topCandidateId: String?
    let busySenders: Set<String>
    let localeCode: String
    let onToggleExpand: () -> Void
    let onBatchDecision: (ScreenerDecision) -> Void
    let onCandidateDecision: (ScreenerCandidate, ScreenerDecision) -> Void
    var aiVerdicts: [String: ScreenerAiSenderVerdict] = [:]
    var onAiDecline: ((ScreenerCandidate) -> Void)? = nil

    @Environment(\.plumePalette) private var palette

    private var groupHasBusySender: Bool {
        group.candidates.contains { busySenders.contains($0.senderAddress) }
    }

    private var senderCountLabel: String {
        group.candidates.count == 1
            ? ScreenerBatchL10n.string("screener2.group.sender_one", localeCode: localeCode)
            : ScreenerBatchL10n.format("screener2.group.sender_many", localeCode: localeCode, Int64(group.candidates.count))
    }

    private var messageCountLabel: String {
        group.totalMessageCount == 1
            ? ScreenerL10n.string("screener.candidate.msg_one", localeCode: localeCode)
            : ScreenerL10n.format("screener.candidate.msg_many", localeCode: localeCode, Int64(group.totalMessageCount))
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            groupHeader

            if isExpanded {
                Rectangle()
                    .fill(palette.borderSubtle)
                    .frame(height: 1)

                VStack(spacing: PlumeMetrics.space2) {
                    ForEach(group.candidates) { candidate in
                        let verdictKey = candidate.senderAddress.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
                        ScreenerCandidateCardView(
                            candidate: candidate,
                            isTopCandidate: candidate.id == topCandidateId,
                            isBusy: busySenders.contains(candidate.senderAddress),
                            showDomainPill: group.isConsumerDomain,
                            localeCode: localeCode,
                            onDecision: { decision in
                                onCandidateDecision(candidate, decision)
                            },
                            aiVerdict: aiVerdicts[verdictKey],
                            onAiDecline: onAiDecline.map { handler in
                                { handler(candidate) }
                            }
                        )
                    }
                }
                .padding(PlumeMetrics.space2 + 2)
                .background(palette.canvasList.opacity(0.45))
            }
        }
        .background(
            PlumeMetrics.roundedShape(PlumeMetrics.radiusMd)
                .fill(palette.surfaceCard)
        )
        .overlay(
            PlumeMetrics.roundedShape(PlumeMetrics.radiusMd)
                .strokeBorder(
                    group.candidates.contains(where: { $0.id == topCandidateId })
                        ? palette.accentPrimary.opacity(palette.isDark ? 0.36 : 0.24)
                        : palette.borderSubtle,
                    lineWidth: 1
                )
        )
        .clipShape(PlumeMetrics.roundedShape(PlumeMetrics.radiusMd))
    }

    private var groupHeader: some View {
        HStack(alignment: .center, spacing: PlumeMetrics.space2) {
            Button(action: onToggleExpand) {
                HStack(alignment: .top, spacing: 8) {
                    Image(systemName: isExpanded ? "chevron.down" : "chevron.right")
                        .font(.system(size: 10, weight: .semibold))
                        .foregroundStyle(palette.inkTertiary)
                        .frame(width: 12, height: 18)

                    VStack(alignment: .leading, spacing: 4) {
                        HStack(spacing: 5) {
                            Image(systemName: group.isConsumerDomain ? "person.crop.circle" : "at")
                                .font(.system(size: 11, weight: .semibold))
                                .foregroundStyle(
                                    group.isConsumerDomain ? palette.inkSecondary : palette.accentPrimary
                                )

                            Text(group.domain.isEmpty ? "—" : group.domain)
                                .plumeFont(PlumeTypography.cardTitle)
                                .foregroundStyle(palette.inkPrimary)
                                .lineLimit(1)
                        }

                        HStack(spacing: 6) {
                            Text(senderCountLabel)
                                .plumeFont(PlumeTypography.badgeCount)
                                .foregroundStyle(palette.inkSecondary)
                                .padding(.horizontal, 6)
                                .padding(.vertical, 2)
                                .background(Capsule().fill(palette.surfaceSubtle))
                                .fixedSize(horizontal: true, vertical: false)

                            Text(messageCountLabel)
                                .plumeFont(PlumeTypography.timestamp)
                                .foregroundStyle(palette.inkTertiary)
                                .lineLimit(1)
                                .fixedSize(horizontal: true, vertical: false)

                            ScreenerIntentBadge(intent: group.dominantIntent, localeCode: localeCode)
                        }
                    }
                }
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .focusEffectDisabled()

            Spacer(minLength: 8)

            if group.canBatchByDomain {
                HStack(spacing: 5) {
                    domainBatchButton(
                        titleKey: "screener2.group.batch.primary",
                        decision: .approvedPrimary,
                        foreground: palette.accentPrimary,
                        background: palette.accentPrimarySoft,
                        border: palette.accentPrimary.opacity(palette.isDark ? 0.36 : 0.24)
                    )
                    domainBatchButton(
                        titleKey: "screener2.group.batch.feed",
                        decision: .approvedFeed,
                        foreground: palette.inkPrimary,
                        background: palette.canvasList,
                        border: palette.borderSubtle
                    )
                    domainBatchButton(
                        titleKey: "screener2.group.batch.screen_out",
                        decision: .screenedOut,
                        foreground: palette.accentDanger,
                        background: palette.accentDangerSoft,
                        border: palette.accentDanger.opacity(palette.isDark ? 0.38 : 0.25)
                    )
                }
            } else if group.isConsumerDomain {
                Text(ScreenerBatchL10n.string("screener2.group.consumer_badge", localeCode: localeCode))
                    .plumeFont(PlumeTypography.timestamp)
                    .foregroundStyle(palette.inkTertiary)
                    .padding(.horizontal, 7)
                    .padding(.vertical, 3)
                    .background(Capsule().fill(palette.surfaceSubtle))
                    .fixedSize(horizontal: true, vertical: false)
            }
        }
        .padding(.horizontal, PlumeMetrics.space3)
        .padding(.vertical, PlumeMetrics.space2 + 2)
        .background(palette.surfaceCard)
    }

    private func domainBatchButton(
        titleKey: String,
        decision: ScreenerDecision,
        foreground: Color,
        background: Color,
        border: Color
    ) -> some View {
        Button {
            onBatchDecision(decision)
        } label: {
            HStack(spacing: 3.5) {
                Image(systemName: decision.systemImage)
                    .font(.system(size: 9.5, weight: .semibold))
                Text(ScreenerBatchL10n.string(titleKey, localeCode: localeCode))
                    .plumeFont(PlumeTypography.badgeCount)
                    .lineLimit(1)
            }
            .foregroundStyle(foreground)
            .padding(.horizontal, 7.5)
            .padding(.vertical, 4)
            .background(
                PlumeMetrics.roundedShape(PlumeMetrics.radiusSm)
                    .fill(background)
            )
            .overlay(
                PlumeMetrics.roundedShape(PlumeMetrics.radiusSm)
                    .strokeBorder(border, lineWidth: 1)
            )
        }
        .buttonStyle(PlumePressButtonStyle())
        .focusEffectDisabled()
        .fixedSize(horizontal: true, vertical: false)
        .disabled(groupHasBusySender)
    }
}

struct ScreenerCandidateCardView: View {
    let candidate: ScreenerCandidate
    let isTopCandidate: Bool
    let isBusy: Bool
    let showDomainPill: Bool
    let localeCode: String
    let onDecision: (ScreenerDecision) -> Void
    var aiVerdict: ScreenerAiSenderVerdict? = nil
    var onAiDecline: (() -> Void)? = nil

    @Environment(\.plumePalette) private var palette

    private var intent: ScreenerSenderIntent {
        ScreenerBatchEngine.classifyIntent(for: candidate)
    }

    private var msgCountLabel: String {
        candidate.messageCount == 1
            ? ScreenerL10n.string("screener.candidate.msg_one", localeCode: localeCode)
            : ScreenerL10n.format("screener.candidate.msg_many", localeCode: localeCode, Int64(candidate.messageCount))
    }

    private var subjectText: String {
        candidate.latestSubject.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
            ? ScreenerL10n.string("screener.candidate.no_subject", localeCode: localeCode)
            : candidate.latestSubject
    }

    var body: some View {
        VStack(alignment: .leading, spacing: PlumeMetrics.space3) {
            HStack(alignment: .top, spacing: PlumeMetrics.space3) {
                ZStack {
                    Circle()
                        .fill(palette.accentPrimarySoft)
                    Text(candidate.avatarInitials)
                        .font(.system(size: 12, weight: .semibold))
                        .foregroundStyle(palette.accentPrimary)
                }
                .frame(width: 34, height: 34)

                VStack(alignment: .leading, spacing: 3) {
                    HStack(spacing: PlumeMetrics.space2) {
                        Text(candidate.resolvedDisplayName)
                            .plumeFont(PlumeTypography.cardTitle)
                            .foregroundStyle(palette.inkPrimary)
                            .lineLimit(1)

                        if showDomainPill && !candidate.domain.isEmpty {
                            Text(candidate.domain)
                                .plumeFont(PlumeTypography.badgeCount)
                                .foregroundStyle(palette.inkSecondary)
                                .padding(.horizontal, 6)
                                .padding(.vertical, 2)
                                .background(Capsule().fill(palette.canvasList))
                                .overlay(Capsule().strokeBorder(palette.borderSubtle, lineWidth: 1))
                        }

                        ScreenerIntentBadge(intent: intent, localeCode: localeCode)

                        Spacer()

                        Text(msgCountLabel)
                            .plumeFont(PlumeTypography.badgeCount)
                            .foregroundStyle(palette.accentPrimary)
                            .padding(.horizontal, 7)
                            .padding(.vertical, 2)
                            .background(Capsule().fill(palette.accentPrimarySoft))
                    }

                    Text(candidate.senderAddress)
                        .plumeFont(PlumeTypography.caption)
                        .foregroundStyle(palette.inkSecondary)
                        .lineLimit(1)
                }
            }

            VStack(alignment: .leading, spacing: 4) {
                Text(subjectText)
                    .plumeFont(PlumeTypography.callout)
                    .fontWeight(.medium)
                    .foregroundStyle(palette.inkPrimary)
                    .lineLimit(1)

                if !candidate.latestSnippet.isEmpty {
                    Text(candidate.latestSnippet)
                        .plumeFont(PlumeTypography.caption)
                        .foregroundStyle(palette.inkSecondary)
                        .lineLimit(2)
                }
            }
            .padding(.horizontal, 10)
            .padding(.vertical, 8)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(
                PlumeMetrics.roundedShape(PlumeMetrics.radiusSm)
                    .fill(palette.canvasList.opacity(0.75))
            )

            if let aiVerdict {
                ScreenerAiVerdictBadgeView(
                    candidate: candidate,
                    verdict: aiVerdict,
                    isBusy: isBusy,
                    localeCode: localeCode,
                    onAcceptVerdict: onDecision,
                    onPoliteDecline: onAiDecline
                )
            }

            HStack(spacing: PlumeMetrics.space2) {
                decisionButton(
                    decision: .approvedPrimary,
                    foreground: palette.accentPrimary,
                    background: palette.accentPrimarySoft,
                    border: palette.accentPrimary.opacity(palette.isDark ? 0.36 : 0.24)
                )
                decisionButton(
                    decision: .approvedFeed,
                    foreground: palette.inkPrimary,
                    background: palette.canvasList,
                    border: palette.borderSubtle
                )
                decisionButton(
                    decision: .screenedOut,
                    foreground: palette.accentDanger,
                    background: palette.accentDangerSoft,
                    border: palette.accentDanger.opacity(palette.isDark ? 0.38 : 0.25)
                )
                Spacer()
            }
        }
        .padding(PlumeMetrics.space3 + 2)
        .background(
            PlumeMetrics.roundedShape(PlumeMetrics.radiusMd)
                .fill(palette.surfaceCard)
        )
        .overlay(
            PlumeMetrics.roundedShape(PlumeMetrics.radiusMd)
                .strokeBorder(
                    isTopCandidate
                        ? palette.accentPrimary.opacity(palette.isDark ? 0.42 : 0.28)
                        : palette.borderSubtle,
                    lineWidth: 1
                )
        )
    }

    private func decisionButton(
        decision: ScreenerDecision,
        foreground: Color,
        background: Color,
        border: Color
    ) -> some View {
        Button {
            onDecision(decision)
        } label: {
            HStack(spacing: 5) {
                Image(systemName: decision.systemImage)
                    .font(.system(size: 11, weight: .semibold))
                Text(decision.localizedActionLabel(localeCode: localeCode))
                    .plumeFont(PlumeTypography.caption)
                    .fontWeight(.semibold)
                if isTopCandidate {
                    Text(decision.shortcutKey)
                        .font(.system(size: 10, weight: .semibold, design: .monospaced))
                        .padding(.horizontal, 4)
                        .padding(.vertical, 1)
                        .background(
                            RoundedRectangle(cornerRadius: 4, style: .continuous)
                                .fill(foreground.opacity(0.14))
                        )
                }
            }
            .foregroundStyle(foreground)
            .padding(.horizontal, 10)
            .padding(.vertical, 6)
            .background(
                PlumeMetrics.roundedShape(PlumeMetrics.radiusSm)
                    .fill(background)
            )
            .overlay(
                PlumeMetrics.roundedShape(PlumeMetrics.radiusSm)
                    .strokeBorder(border, lineWidth: 1)
            )
        }
        .buttonStyle(PlumePressButtonStyle())
        .disabled(isBusy)
    }
}
