import PlumeModels
import PlumeAppCore
import PlumeTriageKit
import SwiftUI

/// Atelier SLA & Triage Bar shown at the top of `--view needs_reply`.
/// Provides horizontally-scrollable bucket pills (`All`, `>24h`, `VIP`, `Today`),
/// SLA max-wait indicator, FIFO/newest sort toggle, and one-click `Clear >7d` cleanup.
package struct NeedsReplySlaBarView: View {
    package let summary: NeedsReplySlaSummary
    @Binding package var filter: NeedsReplySlaBucket
    @Binding package var sort: NeedsReplySlaSort
    package let selectedMessage: MessageSummary?
    package let localeCode: String
    package let onDismissSelected: (MessageSummary) -> Void
    package let onClearStale: () -> Void

    @Environment(\.plumePalette) private var palette
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Namespace private var bucketNamespace
    @State private var hoveredBucket: NeedsReplySlaBucket? = nil


    package init(
        summary: NeedsReplySlaSummary,
        filter: Binding<NeedsReplySlaBucket>,
        sort: Binding<NeedsReplySlaSort>,
        selectedMessage: MessageSummary?,
        localeCode: String,
        onDismissSelected: @escaping (MessageSummary) -> Void,
        onClearStale: @escaping () -> Void
    ) {
        self.summary = summary
        self._filter = filter
        self._sort = sort
        self.selectedMessage = selectedMessage
        self.localeCode = localeCode
        self.onDismissSelected = onDismissSelected
        self.onClearStale = onClearStale
    }
    package var body: some View {
        let cardShape = PlumeMetrics.roundedShape(PlumeMetrics.radiusSm + 2)

        VStack(alignment: .leading, spacing: 7) {
            bucketPillStrip
            slaMicroRow
        }
        .padding(.horizontal, 10)
        .padding(.vertical, 8)
        .background(cardShape.fill(palette.surfaceCard))
        .overlay(
            cardShape.strokeBorder(
                palette.increasedContrast ? palette.borderStrong : palette.borderSubtle,
                lineWidth: 1
            )
        )
        .padding(.horizontal, PlumeMetrics.space2 + 2)
        .padding(.top, PlumeMetrics.space2)
        .padding(.bottom, 2)
    }

    // MARK: - Horizontally Scrollable Bucket Pill Strip

    private var bucketPillStrip: some View {
        ScrollViewReader { proxy in
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 3) {
                    ForEach(NeedsReplySlaBucket.allCases) { bucket in
                        bucketPillButton(for: bucket)
                            .id(bucket)
                    }
                }
                .padding(2.5)
            }
            .onAppear {
                proxy.scrollTo(filter, anchor: .center)
            }
            .onChange(of: filter) { _, newFilter in
                PlumeMotion.perform(PlumeMotion.snappy, reduceMotion: reduceMotion) {
                    proxy.scrollTo(newFilter, anchor: .center)
                }
            }
        }
        .background(Capsule().fill(palette.surfaceSubtle))
        .overlay(
            Capsule().strokeBorder(
                palette.increasedContrast ? palette.borderStrong : palette.borderSubtle,
                lineWidth: 1
            )
        )
        .clipShape(Capsule())
        .animation(
            PlumeMotion.adaptive(PlumeMotion.snappy, reduceMotion: reduceMotion),
            value: filter
        )
    }

    private func bucketPillButton(for bucket: NeedsReplySlaBucket) -> some View {
        let isActive = filter == bucket
        let isHovered = hoveredBucket == bucket
        let count = NeedsReplySlaEngine.bucketCount(bucket, in: summary)
        let tint = bucketAccent(for: bucket, count: count)

        return Button {
            PlumeMotion.perform(PlumeMotion.snappy, reduceMotion: reduceMotion) {
                filter = bucket
            }
        } label: {
            HStack(spacing: 3.5) {
                Text(bucket.localizedTitle(localeCode: localeCode))
                    .font(.system(size: 10.5, weight: isActive ? .semibold : .medium))
                    .foregroundStyle(
                        isActive
                            ? palette.inkPrimary
                            : (isHovered ? palette.inkPrimary : palette.inkSecondary)
                    )
                    .lineLimit(1)
                    .fixedSize(horizontal: true, vertical: false)

                if count > 0 || bucket == .all {
                    Text(count > 99 ? "99+" : "\(count)")
                        .font(.system(size: 9, weight: .semibold, design: .rounded))
                        .monospacedDigit()
                        .foregroundStyle(
                            isActive || (bucket == .overdue24h && count > 0) || (bucket == .vip && count > 0)
                                ? tint
                                : palette.inkTertiary
                        )
                        .padding(.horizontal, 3.5)
                        .padding(.vertical, 0.5)
                        .background {
                            if isActive || (bucket == .overdue24h && count > 0) {
                                Capsule().fill(tint.opacity(palette.isDark ? 0.18 : 0.12))
                            }
                        }
                        .fixedSize(horizontal: true, vertical: false)
                }
            }
            .padding(.horizontal, 7)
            .padding(.vertical, 2)
            .frame(minHeight: 22)
            .background {
                if isActive {
                    Capsule()
                        .fill(palette.surfaceCardElevated)
                        .overlay(
                            Capsule().fill(tint.opacity(palette.isDark ? 0.10 : 0.06))
                        )
                        .overlay(
                            Capsule().strokeBorder(
                                tint.opacity(palette.isDark ? 0.34 : 0.22),
                                lineWidth: 0.75
                            )
                        )
                        .matchedGeometryEffect(id: "needsReplySlaBucketPill", in: bucketNamespace)
                } else if isHovered {
                    Capsule().fill(palette.surfaceHover)
                }
            }
            .contentShape(Capsule())
        }
        .buttonStyle(PlumePressButtonStyle())
        .focusEffectDisabled()
        .fixedSize(horizontal: true, vertical: false)
        .onHover { hovering in
            hoveredBucket = hovering ? bucket : (hoveredBucket == bucket ? nil : hoveredBucket)
        }
        .accessibilityLabel(bucket.localizedTitle(localeCode: localeCode))
        .accessibilityValue(Text("\(count)"))
        .accessibilityAddTraits(isActive ? .isSelected : [])
    }

    // MARK: - SLA Summary, Batch Cleanup & Sort Micro-Row

    private var slaMicroRow: some View {
        ViewThatFits(in: .horizontal) {
            microRowContent(compactSort: false)
            microRowContent(compactSort: true)
        }
    }

    private func microRowContent(compactSort: Bool) -> some View {
        let hasOverdue = summary.overdueCount > 0
        let waitAge = NeedsReplySlaEngine.formatWaitDuration(
            summary.maxWaitSeconds,
            localeCode: localeCode
        )
        let badgeText = NeedsReplySlaL10n.format(
            "needs_reply.sla.max_wait",
            localeCode: localeCode,
            waitAge
        )

        return HStack(spacing: 5) {
            HStack(spacing: 4) {
                if hasOverdue {
                    Circle()
                        .fill(palette.accentWarning)
                        .frame(width: 5.5, height: 5.5)
                }
                Text(badgeText)
                    .font(.system(size: 10.5, weight: hasOverdue ? .semibold : .medium))
                    .lineLimit(1)
            }
            .foregroundStyle(hasOverdue ? palette.accentWarning : palette.inkSecondary)
            .padding(.horizontal, 7)
            .padding(.vertical, 3.5)
            .background(Capsule().fill(hasOverdue ? palette.accentWarningSoft : palette.surfaceSubtle))
            .fixedSize(horizontal: true, vertical: false)

            Spacer(minLength: 2)

            if let selected = selectedMessage, selected.needsReply {
                Button {
                    onDismissSelected(selected)
                } label: {
                    HStack(spacing: 3) {
                        Image(systemName: "checkmark.circle")
                            .font(.system(size: 9.5, weight: .semibold))
                        Text(NeedsReplySlaL10n.string("needs_reply.sla.action.dismiss", localeCode: localeCode))
                            .font(.system(size: 10.5, weight: .semibold))
                            .lineLimit(1)
                    }
                    .foregroundStyle(palette.accentSuccess)
                    .padding(.horizontal, 6.5)
                    .padding(.vertical, 3.5)
                    .background(Capsule().fill(palette.accentSuccessSoft))
                    .overlay(
                        Capsule().strokeBorder(
                            palette.accentSuccess.opacity(palette.isDark ? 0.34 : 0.24),
                            lineWidth: 1
                        )
                    )
                }
                .buttonStyle(PlumePressButtonStyle())
                .focusEffectDisabled()
                .fixedSize(horizontal: true, vertical: false)
                .help(NeedsReplySlaL10n.string("needs_reply.sla.action.dismiss_help", localeCode: localeCode))
            }

            if summary.staleOver7DaysCount > 0 {
                let staleHelp = NeedsReplySlaL10n.format(
                    "needs_reply.sla.action.clear_stale_help",
                    localeCode: localeCode,
                    Int64(summary.staleOver7DaysCount)
                )
                Button(action: onClearStale) {
                    Text(NeedsReplySlaL10n.string("needs_reply.sla.action.clear_stale", localeCode: localeCode))
                        .font(.system(size: 10.5, weight: .semibold))
                        .foregroundStyle(palette.accentWarning)
                        .lineLimit(1)
                        .padding(.horizontal, 7)
                        .padding(.vertical, 3.5)
                        .background(Capsule().fill(palette.accentWarningSoft))
                        .overlay(
                            Capsule().strokeBorder(
                                palette.accentWarning.opacity(palette.isDark ? 0.34 : 0.24),
                                lineWidth: 1
                            )
                        )
                }
                .buttonStyle(PlumePressButtonStyle())
                .focusEffectDisabled()
                .fixedSize(horizontal: true, vertical: false)
                .help(staleHelp)
                .accessibilityLabel(staleHelp)
            }

            sortToggleButton(compact: compactSort)
        }
    }

    private func sortToggleButton(compact: Bool) -> some View {
        let isLongest = sort == .longestWaiting
        let title = sort.localizedTitle(localeCode: localeCode)
        let tooltip = "\(NeedsReplySlaL10n.string("needs_reply.sla.sort.tooltip", localeCode: localeCode)): \(title)"

        return Button {
            PlumeMotion.perform(PlumeMotion.snappy, reduceMotion: reduceMotion) {
                sort = isLongest ? .newestFirst : .longestWaiting
            }
        } label: {
            HStack(spacing: 3.5) {
                Image(systemName: "arrow.up.arrow.down")
                    .font(.system(size: 9.5, weight: .semibold))
                if !compact {
                    Text(title)
                        .font(.system(size: 10.5, weight: .medium))
                        .lineLimit(1)
                }
            }
            .foregroundStyle(isLongest ? palette.accentPrimary : palette.inkSecondary)
            .padding(.horizontal, compact ? 6.5 : 8)
            .padding(.vertical, 3.5)
            .background(Capsule().fill(isLongest ? palette.accentPrimarySoft : palette.surfaceSubtle))
            .overlay(
                Capsule().strokeBorder(
                    isLongest ? palette.accentPrimary.opacity(palette.isDark ? 0.34 : 0.22) : palette.borderSubtle,
                    lineWidth: 1
                )
            )
        }
        .buttonStyle(PlumePressButtonStyle())
        .focusEffectDisabled()
        .fixedSize(horizontal: true, vertical: false)
        .help(tooltip)
        .accessibilityLabel(tooltip)
    }

    private func bucketAccent(for bucket: NeedsReplySlaBucket, count: Int) -> Color {
        switch bucket {
        case .all: palette.inkPrimary
        case .overdue24h: count > 0 ? palette.accentWarning : palette.inkSecondary
        case .vip: count > 0 ? palette.accentStar : palette.inkSecondary
        case .today: palette.accentPrimary
        }
    }
}
