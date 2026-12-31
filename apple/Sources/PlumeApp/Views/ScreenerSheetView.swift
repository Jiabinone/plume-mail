import PlumeModels
import SwiftUI

struct ScreenerSheetView: View {
    @Bindable var store: AppStore
    @Environment(\.dismiss) private var dismiss
    @Environment(\.plumePalette) private var palette
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private var localeCode: String { store.effectiveLocaleCode }

    var body: some View {
        VStack(spacing: 0) {
            headerBar

            Rectangle()
                .fill(palette.borderSubtle)
                .frame(height: 1)

            tabBar

            if let error = store.screenerError, !error.isEmpty {
                feedbackStrip(text: error, isError: true)
            } else if let feedback = store.screenerFeedback, !feedback.isEmpty {
                feedbackStrip(text: feedback, isError: false)
            }

            Group {
                switch store.screenerActiveTab {
                case .pending:
                    pendingTabContent
                case .reviewed:
                    reviewedTabContent
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .background(palette.canvasDetail)

            if store.screenerActiveTab == .pending && !store.screenerCandidates.isEmpty {
                shortcutFooterBar
            }
        }
        .frame(width: 680, height: 560)
        .background(palette.canvasDetail)
        .background(keyboardShortcutTriggers)
        .task {
            await store.loadScreenerPending()
            await store.loadScreenerDecisions()
        }
    }

    // MARK: - Header

    private var headerBar: some View {
        HStack(spacing: PlumeMetrics.space3) {
            ZStack {
                PlumeMetrics.roundedShape(PlumeMetrics.radiusSm + 1)
                    .fill(palette.accentPrimarySoft)
                PlumeMetrics.roundedShape(PlumeMetrics.radiusSm + 1)
                    .strokeBorder(
                        palette.accentPrimary.opacity(palette.isDark ? 0.36 : 0.22),
                        lineWidth: 1
                    )
                Image(systemName: "person.badge.shield.checkmark.fill")
                    .font(.system(size: 13, weight: .semibold))
                    .foregroundStyle(palette.accentPrimary)
            }
            .frame(width: 30, height: 30)

            VStack(alignment: .leading, spacing: 2) {
                Text(ScreenerL10n.string("screener.sheet.title", localeCode: localeCode))
                    .plumeFont(PlumeTypography.cardTitle)
                    .foregroundStyle(palette.inkPrimary)
                Text(ScreenerL10n.string("screener.sheet.subtitle", localeCode: localeCode))
                    .plumeFont(PlumeTypography.caption)
                    .foregroundStyle(palette.inkSecondary)
            }

            Spacer()

            Button {
                dismiss()
            } label: {
                Text(ScreenerL10n.string("screener.sheet.close", localeCode: localeCode))
                    .plumeFont(PlumeTypography.caption)
                    .fontWeight(.medium)
                    .foregroundStyle(palette.inkPrimary)
                    .padding(.horizontal, 12)
                    .padding(.vertical, 5)
                    .background(
                        PlumeMetrics.roundedShape(PlumeMetrics.radiusSm)
                            .fill(palette.surfaceCard)
                    )
                    .overlay(
                        PlumeMetrics.roundedShape(PlumeMetrics.radiusSm)
                            .strokeBorder(palette.borderSubtle, lineWidth: 1)
                    )
            }
            .buttonStyle(PlumePressButtonStyle())
            .keyboardShortcut(.escape, modifiers: [])
        }
        .padding(.horizontal, PlumeMetrics.space4)
        .padding(.vertical, PlumeMetrics.space3)
        .background(palette.canvasDetail)
    }

    // MARK: - Segmented Tab Bar

    private var tabBar: some View {
        HStack(spacing: PlumeMetrics.space2) {
            tabPill(
                tab: .pending,
                title: ScreenerL10n.string("screener.tab.pending", localeCode: localeCode),
                count: store.screenerPendingCount
            )
            tabPill(
                tab: .reviewed,
                title: ScreenerL10n.string("screener.tab.reviewed", localeCode: localeCode),
                count: Int(store.screenerSummary.totalReviewedCount)
            )
            Spacer()
            if store.isLoadingScreener {
                ProgressView()
                    .controlSize(.small)
                    .scaleEffect(0.75)
            }
        }
        .padding(.horizontal, PlumeMetrics.space4)
        .padding(.vertical, PlumeMetrics.space2 + 2)
        .background(palette.canvasList.opacity(0.6))
        .overlay(alignment: .bottom) {
            Rectangle()
                .fill(palette.borderSubtle)
                .frame(height: 1)
        }
    }

    private func tabPill(tab: ScreenerSheetTab, title: String, count: Int) -> some View {
        let isSelected = store.screenerActiveTab == tab
        return Button {
            withAnimation(PlumeMotion.adaptive(PlumeMotion.snappy, reduceMotion: reduceMotion)) {
                store.screenerActiveTab = tab
            }
        } label: {
            HStack(spacing: 6) {
                Text(title)
                    .plumeFont(PlumeTypography.caption)
                    .fontWeight(isSelected ? .semibold : .medium)
                    .foregroundStyle(isSelected ? palette.inkPrimary : palette.inkSecondary)
                Text("\(count)")
                    .plumeFont(PlumeTypography.badgeCount)
                    .foregroundStyle(isSelected ? palette.accentPrimary : palette.inkTertiary)
                    .padding(.horizontal, 6)
                    .padding(.vertical, 1)
                    .background(
                        Capsule().fill(
                            isSelected ? palette.accentPrimarySoft : palette.surfaceCard
                        )
                    )
            }
            .padding(.horizontal, 10)
            .padding(.vertical, 5)
            .background(
                PlumeMetrics.roundedShape(PlumeMetrics.radiusSm)
                    .fill(isSelected ? palette.surfaceCard : Color.clear)
            )
            .overlay(
                PlumeMetrics.roundedShape(PlumeMetrics.radiusSm)
                    .strokeBorder(
                        isSelected ? palette.borderSubtle : Color.clear,
                        lineWidth: 1
                    )
            )
        }
        .buttonStyle(PlumePressButtonStyle())
    }

    private func feedbackStrip(text: String, isError: Bool) -> some View {
        HStack(spacing: PlumeMetrics.space2) {
            Image(systemName: isError ? "exclamationmark.triangle.fill" : "checkmark.circle.fill")
                .font(.system(size: 11, weight: .semibold))
                .foregroundStyle(isError ? palette.accentDanger : palette.accentPrimary)
            Text(text)
                .plumeFont(PlumeTypography.caption)
                .foregroundStyle(isError ? palette.accentDanger : palette.inkPrimary)
                .lineLimit(2)
            Spacer()
        }
        .padding(.horizontal, PlumeMetrics.space4)
        .padding(.vertical, 7)
        .background(isError ? palette.accentDangerSoft : palette.accentPrimarySoft.opacity(0.65))
    }

    // MARK: - Pending Tab

    @ViewBuilder
    private var pendingTabContent: some View {
        if store.screenerCandidates.isEmpty {
            emptyState(
                systemImage: "checkmark.shield.fill",
                title: ScreenerL10n.string("screener.empty.pending.title", localeCode: localeCode),
                subtitle: ScreenerL10n.string("screener.empty.pending.subtitle", localeCode: localeCode)
            )
        } else {
            ScrollView {
                LazyVStack(spacing: PlumeMetrics.space3) {
                    ForEach(Array(store.screenerCandidates.enumerated()), id: \.element.id) { index, candidate in
                        candidateCard(candidate, isTopCandidate: index == 0)
                    }
                }
                .padding(PlumeMetrics.space4)
            }
        }
    }

    private func candidateCard(_ candidate: ScreenerCandidate, isTopCandidate: Bool) -> some View {
        let isBusy = store.busyScreenerSenders.contains(candidate.senderAddress)
        let msgCountLabel = candidate.messageCount == 1
            ? ScreenerL10n.string("screener.candidate.msg_one", localeCode: localeCode)
            : ScreenerL10n.format("screener.candidate.msg_many", localeCode: localeCode, Int64(candidate.messageCount))
        let subjectText = candidate.latestSubject.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
            ? ScreenerL10n.string("screener.candidate.no_subject", localeCode: localeCode)
            : candidate.latestSubject

        return VStack(alignment: .leading, spacing: PlumeMetrics.space3) {
            HStack(alignment: .top, spacing: PlumeMetrics.space3) {
                avatarCircle(initials: candidate.avatarInitials)

                VStack(alignment: .leading, spacing: 3) {
                    HStack(spacing: PlumeMetrics.space2) {
                        Text(candidate.resolvedDisplayName)
                            .plumeFont(PlumeTypography.cardTitle)
                            .foregroundStyle(palette.inkPrimary)
                            .lineLimit(1)

                        if !candidate.domain.isEmpty {
                            Text(candidate.domain)
                                .plumeFont(PlumeTypography.badgeCount)
                                .foregroundStyle(palette.inkSecondary)
                                .padding(.horizontal, 6)
                                .padding(.vertical, 2)
                                .background(Capsule().fill(palette.canvasList))
                                .overlay(Capsule().strokeBorder(palette.borderSubtle, lineWidth: 1))
                        }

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

            HStack(spacing: PlumeMetrics.space2) {
                decisionButton(
                    candidate: candidate,
                    decision: .approvedPrimary,
                    foreground: palette.accentPrimary,
                    background: palette.accentPrimarySoft,
                    border: palette.accentPrimary.opacity(palette.isDark ? 0.36 : 0.24),
                    showShortcut: isTopCandidate,
                    isBusy: isBusy
                )
                decisionButton(
                    candidate: candidate,
                    decision: .approvedFeed,
                    foreground: palette.inkPrimary,
                    background: palette.canvasList,
                    border: palette.borderSubtle,
                    showShortcut: isTopCandidate,
                    isBusy: isBusy
                )
                decisionButton(
                    candidate: candidate,
                    decision: .screenedOut,
                    foreground: palette.accentDanger,
                    background: palette.accentDangerSoft,
                    border: palette.accentDanger.opacity(palette.isDark ? 0.38 : 0.25),
                    showShortcut: isTopCandidate,
                    isBusy: isBusy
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
        candidate: ScreenerCandidate,
        decision: ScreenerDecision,
        foreground: Color,
        background: Color,
        border: Color,
        showShortcut: Bool,
        isBusy: Bool
    ) -> some View {
        Button {
            Task {
                await store.applyScreenerDecision(
                    senderAddress: candidate.senderAddress,
                    displayName: candidate.resolvedDisplayName,
                    decision: decision
                )
            }
        } label: {
            HStack(spacing: 5) {
                Image(systemName: decision.systemImage)
                    .font(.system(size: 11, weight: .semibold))
                Text(decision.localizedActionLabel(localeCode: localeCode))
                    .plumeFont(PlumeTypography.caption)
                    .fontWeight(.semibold)
                if showShortcut {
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

    // MARK: - Reviewed Tab

    @ViewBuilder
    private var reviewedTabContent: some View {
        if store.screenerDecisions.isEmpty {
            emptyState(
                systemImage: "clock.arrow.circlepath",
                title: ScreenerL10n.string("screener.empty.reviewed.title", localeCode: localeCode),
                subtitle: ScreenerL10n.string("screener.empty.reviewed.subtitle", localeCode: localeCode)
            )
        } else {
            ScrollView {
                LazyVStack(spacing: PlumeMetrics.space2) {
                    ForEach(store.screenerDecisions) { record in
                        reviewedRow(record)
                    }
                }
                .padding(PlumeMetrics.space4)
            }
        }
    }

    private func reviewedRow(_ record: ScreenerDecisionRecord) -> some View {
        let isBusy = store.busyScreenerSenders.contains(record.senderAddress)
        let badgeColors: (Color, Color) = switch record.decision {
        case .approvedPrimary:
            (palette.accentPrimary, palette.accentPrimarySoft)
        case .approvedFeed:
            (palette.inkPrimary, palette.canvasList)
        case .screenedOut:
            (palette.accentDanger, palette.accentDangerSoft)
        }

        return HStack(spacing: PlumeMetrics.space3) {
            avatarCircle(initials: String(record.resolvedDisplayName.prefix(1)).uppercased())

            VStack(alignment: .leading, spacing: 2) {
                Text(record.resolvedDisplayName)
                    .plumeFont(PlumeTypography.callout)
                    .fontWeight(.medium)
                    .foregroundStyle(palette.inkPrimary)
                    .lineLimit(1)
                Text(record.senderAddress)
                    .plumeFont(PlumeTypography.caption)
                    .foregroundStyle(palette.inkSecondary)
                    .lineLimit(1)
            }

            Spacer()

            HStack(spacing: 4) {
                Image(systemName: record.decision.systemImage)
                    .font(.system(size: 10, weight: .semibold))
                Text(record.decision.localizedTitle(localeCode: localeCode))
                    .plumeFont(PlumeTypography.badgeCount)
            }
            .foregroundStyle(badgeColors.0)
            .padding(.horizontal, 8)
            .padding(.vertical, 3)
            .background(Capsule().fill(badgeColors.1))

            Button {
                Task {
                    await store.resetScreenerDecision(senderAddress: record.senderAddress)
                }
            } label: {
                Text(ScreenerL10n.string("screener.action.reset", localeCode: localeCode))
                    .plumeFont(PlumeTypography.caption)
                    .fontWeight(.medium)
                    .foregroundStyle(palette.inkSecondary)
                    .padding(.horizontal, 9)
                    .padding(.vertical, 4)
                    .background(
                        PlumeMetrics.roundedShape(PlumeMetrics.radiusSm)
                            .fill(palette.canvasList)
                    )
                    .overlay(
                        PlumeMetrics.roundedShape(PlumeMetrics.radiusSm)
                            .strokeBorder(palette.borderSubtle, lineWidth: 1)
                    )
            }
            .buttonStyle(PlumePressButtonStyle())
            .disabled(isBusy)
        }
        .padding(.horizontal, PlumeMetrics.space3)
        .padding(.vertical, PlumeMetrics.space2 + 2)
        .background(
            PlumeMetrics.roundedShape(PlumeMetrics.radiusMd)
                .fill(palette.surfaceCard)
        )
        .overlay(
            PlumeMetrics.roundedShape(PlumeMetrics.radiusMd)
                .strokeBorder(palette.borderSubtle, lineWidth: 1)
        )
    }

    // MARK: - Helpers

    private func avatarCircle(initials: String) -> some View {
        ZStack {
            Circle()
                .fill(palette.accentPrimarySoft)
            Text(initials)
                .font(.system(size: 12, weight: .semibold))
                .foregroundStyle(palette.accentPrimary)
        }
        .frame(width: 34, height: 34)
    }

    private func emptyState(systemImage: String, title: String, subtitle: String) -> some View {
        VStack(spacing: PlumeMetrics.space3) {
            ZStack {
                PlumeMetrics.roundedShape(PlumeMetrics.radiusLg)
                    .fill(palette.surfaceCard)
                    .frame(width: 52, height: 52)
                    .overlay(
                        PlumeMetrics.roundedShape(PlumeMetrics.radiusLg)
                            .strokeBorder(palette.borderSubtle, lineWidth: 1)
                    )
                Image(systemName: systemImage)
                    .font(.system(size: 20, weight: .medium))
                    .foregroundStyle(palette.accentPrimary)
            }
            Text(title)
                .plumeFont(PlumeTypography.cardTitle)
                .foregroundStyle(palette.inkPrimary)
            Text(subtitle)
                .plumeFont(PlumeTypography.callout)
                .foregroundStyle(palette.inkSecondary)
                .multilineTextAlignment(.center)
                .frame(maxWidth: 320)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .padding(PlumeMetrics.space6)
    }

    private var shortcutFooterBar: some View {
        HStack {
            Image(systemName: "keyboard")
                .font(.system(size: 11))
                .foregroundStyle(palette.inkTertiary)
            Text(ScreenerL10n.string("screener.shortcuts.hint", localeCode: localeCode))
                .plumeFont(PlumeTypography.caption)
                .foregroundStyle(palette.inkSecondary)
            Spacer()
        }
        .padding(.horizontal, PlumeMetrics.space4)
        .padding(.vertical, 8)
        .background(palette.canvasList.opacity(0.8))
        .overlay(alignment: .top) {
            Rectangle()
                .fill(palette.borderSubtle)
                .frame(height: 1)
        }
    }

    private var keyboardShortcutTriggers: some View {
        Group {
            Button("") {
                triggerTopDecision(.approvedPrimary)
            }
            .keyboardShortcut("y", modifiers: [])

            Button("") {
                triggerTopDecision(.approvedFeed)
            }
            .keyboardShortcut("f", modifiers: [])

            Button("") {
                triggerTopDecision(.screenedOut)
            }
            .keyboardShortcut("n", modifiers: [])
        }
        .opacity(0.001)
        .frame(width: 0, height: 0)
        .accessibilityHidden(true)
    }

    private func triggerTopDecision(_ decision: ScreenerDecision) {
        guard store.screenerActiveTab == .pending,
              let top = store.screenerCandidates.first
        else { return }
        Task {
            await store.applyScreenerDecision(
                senderAddress: top.senderAddress,
                displayName: top.resolvedDisplayName,
                decision: decision
            )
        }
    }
}
