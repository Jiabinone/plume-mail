import PlumeModels
import PlumeAppCore
import PlumeReaderKit
import SwiftUI

/// Compact Atelier filter, search, participant-chip, and Markdown digest bar
/// displayed at the top of an expanded `ThreadTimelineView`.
struct ThreadTimelineFilterBarView: View {
    let metrics: ThreadSnapshotMetrics
    @Binding var filterState: ThreadTimelineFilterState
    let filteredCount: Int
    let localeCode: String
    let didCopyDigest: Bool
    let onCopyDigest: () -> Void
    var briefBadgeCount: Int = 0
    var onOpenBrief: (() -> Void)? = nil
    var onOpenCaseFile: (() -> Void)? = nil

    @Environment(\.plumePalette) private var palette
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @FocusState private var isSearchFocused: Bool
    @State private var hoveredMode: ThreadTimelineFilterMode? = nil
    @State private var hoveredParticipantId: String? = nil

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            primaryControlsRow

            if !metrics.participants.isEmpty {
                participantChipsRow
            }
        }
        .padding(.horizontal, PlumeMetrics.space6)
        .padding(.vertical, 6)
        .background(palette.surfaceSubtle.opacity(palette.isDark ? 0.30 : 0.42))
        .accessibilityElement(children: .contain)
        .accessibilityLabel(ThreadTimelineInsightsL10n.string("thread.timeline.filter.bar_a11y", localeCode: localeCode))
    }

    // MARK: - Primary Row (Pills + Inline Search + Copy Digest)

    private var primaryControlsRow: some View {
        // 搜索框始终是同一个控件，调窄窗口时只让操作区换行，避免挤宽整个阅读区。
        PlumeFlowLayout(horizontalSpacing: 6, verticalSpacing: 5) {
            filterModeStrip
            inlineSearchField
            HStack(spacing: 6) {
                if let onOpenBrief {
                    openBriefButton(action: onOpenBrief)
                }
                if let onOpenCaseFile {
                    openCaseFileButton(action: onOpenCaseFile)
                }
                copyDigestButton
            }
        }
    }

    private var filterModeStrip: some View {
        HStack(spacing: 2) {
            filterModePill(
                mode: .all,
                title: ThreadTimelineInsightsL10n.string("thread.timeline.filter.all", localeCode: localeCode),
                systemImage: nil
            )

            if metrics.unreadCount > 0 || filterState.mode == .unread {
                filterModePill(
                    mode: .unread,
                    title: ThreadTimelineInsightsL10n.formatted(
                        "thread.timeline.filter.unread_with_count",
                        localeCode: localeCode,
                        Int64(metrics.unreadCount)
                    ),
                    systemImage: "circle.fill"
                )
            }

            if metrics.attachmentMessageCount > 0 || filterState.mode == .withAttachments {
                filterModePill(
                    mode: .withAttachments,
                    title: ThreadTimelineInsightsL10n.formatted(
                        "thread.timeline.filter.attachments_with_count",
                        localeCode: localeCode,
                        Int64(metrics.attachmentMessageCount)
                    ),
                    systemImage: "paperclip"
                )
            }
        }
        .padding(2)
        .background(Capsule().fill(palette.surfaceCard.opacity(palette.isDark ? 0.55 : 0.85)))
        .overlay(
            Capsule().strokeBorder(
                palette.increasedContrast ? palette.borderStrong : palette.borderSubtle,
                lineWidth: 0.75
            )
        )
    }

    private func filterModePill(
        mode: ThreadTimelineFilterMode,
        title: String,
        systemImage: String?
    ) -> some View {
        let isActive = filterState.mode == mode
        let isHovered = hoveredMode == mode

        return Button {
            PlumeMotion.perform(PlumeMotion.snappy, reduceMotion: reduceMotion) {
                filterState.mode = mode
            }
        } label: {
            HStack(spacing: 4) {
                if let systemImage {
                    Image(systemName: systemImage)
                        .font(.system(size: mode == .unread ? 6.5 : 9.5, weight: .semibold))
                        .foregroundStyle(isActive ? palette.accentPrimary : palette.inkTertiary)
                }

                Text(title)
                    .font(.system(size: 10.5, weight: isActive ? .semibold : .medium))
                    .monospacedDigit()
                    .foregroundStyle(
                        isActive
                            ? palette.inkPrimary
                            : (isHovered ? palette.inkPrimary : palette.inkSecondary)
                    )
                    .lineLimit(1)
            }
            .padding(.horizontal, 7.5)
            .padding(.vertical, 3)
            .background {
                if isActive {
                    Capsule()
                        .fill(palette.accentPrimarySoft)
                        .overlay(
                            Capsule().strokeBorder(
                                palette.accentPrimary.opacity(palette.isDark ? 0.36 : 0.24),
                                lineWidth: 0.75
                            )
                        )
                } else if isHovered {
                    Capsule().fill(palette.surfaceHover)
                }
            }
            .contentShape(Capsule())
        }
        .buttonStyle(PlumePressButtonStyle(pressedScale: 0.96))
        .focusEffectDisabled()
        .fixedSize(horizontal: true, vertical: false)
        .onHover { hovering in
            hoveredMode = hovering ? mode : (hoveredMode == mode ? nil : hoveredMode)
        }
        .accessibilityLabel(title)
        .accessibilityAddTraits(isActive ? .isSelected : [])
    }

    private var inlineSearchField: some View {
        let hasQuery = !filterState.query.isEmpty
        let fieldShape = PlumeMetrics.roundedShape(PlumeMetrics.radiusSm)

        return HStack(spacing: 5) {
            Image(systemName: "magnifyingglass")
                .font(.system(size: 10, weight: .medium))
                .foregroundStyle(isSearchFocused || hasQuery ? palette.accentPrimary : palette.inkTertiary)

            TextField(
                "",
                text: $filterState.query,
                prompt: Text(ThreadTimelineInsightsL10n.string("thread.timeline.search.placeholder", localeCode: localeCode))
                    .foregroundStyle(palette.inkTertiary)
            )
            .textFieldStyle(.plain)
            .font(.system(size: 11))
            .foregroundStyle(palette.inkPrimary)
            .focused($isSearchFocused)
            .accessibilityLabel(
                ThreadTimelineInsightsL10n.string("thread.timeline.search.a11y", localeCode: localeCode)
            )

            if hasQuery {
                Button {
                    PlumeMotion.perform(PlumeMotion.snappy, reduceMotion: reduceMotion) {
                        filterState.query = ""
                    }
                } label: {
                    Image(systemName: "xmark.circle.fill")
                        .font(.system(size: 10.5))
                        .foregroundStyle(palette.inkTertiary)
                }
                .buttonStyle(.plain)
                .focusEffectDisabled()
                .help(ThreadTimelineInsightsL10n.string("thread.timeline.search.clear_help", localeCode: localeCode))
                .accessibilityLabel(
                    ThreadTimelineInsightsL10n.string("thread.timeline.search.clear_help", localeCode: localeCode)
                )
            }
        }
        .padding(.horizontal, 7)
        .padding(.vertical, 3.5)
        .frame(minWidth: 96, idealWidth: 140, maxWidth: 195)
        .background(fieldShape.fill(palette.surfaceCard.opacity(palette.isDark ? 0.65 : 0.92)))
        .overlay(
            fieldShape.strokeBorder(
                isSearchFocused || hasQuery
                    ? palette.accentPrimary.opacity(palette.isDark ? 0.45 : 0.32)
                    : palette.borderSubtle,
                lineWidth: 0.75
            )
        )
    }

    private var copyDigestButton: some View {
        let title = ThreadTimelineInsightsL10n.string(
            didCopyDigest ? "thread.timeline.digest.copied" : "thread.timeline.digest.copy",
            localeCode: localeCode
        )
        let helpText = ThreadTimelineInsightsL10n.string(
            "thread.timeline.digest.copy_help",
            localeCode: localeCode
        )

        return Button(action: onCopyDigest) {
            HStack(spacing: 4) {
                Image(systemName: didCopyDigest ? "checkmark" : "doc.on.doc")
                    .font(.system(size: 10, weight: .semibold))
                    .foregroundStyle(didCopyDigest ? palette.accentSuccess : palette.inkSecondary)

                Text(title)
                    .font(.system(size: 10.5, weight: .medium))
                    .foregroundStyle(didCopyDigest ? palette.accentSuccess : palette.inkSecondary)
                    .lineLimit(1)
            }
            .padding(.horizontal, 8)
            .padding(.vertical, 3.5)
            .background(
                Capsule().fill(
                    didCopyDigest
                        ? palette.accentSuccessSoft
                        : palette.surfaceCard.opacity(palette.isDark ? 0.65 : 0.90)
                )
            )
            .overlay(
                Capsule().strokeBorder(
                    didCopyDigest
                        ? palette.accentSuccess.opacity(palette.isDark ? 0.40 : 0.28)
                        : palette.borderSubtle,
                    lineWidth: 0.75
                )
            )
            .contentShape(Capsule())
        }
        .buttonStyle(PlumePressButtonStyle())
        .focusEffectDisabled()
        .disabled(metrics.totalCount == 0)
        .fixedSize(horizontal: true, vertical: false)
        .help(helpText)
        .accessibilityLabel(helpText)
        .animation(PlumeMotion.adaptive(PlumeMotion.snappy, reduceMotion: reduceMotion), value: didCopyDigest)
    }

    private func openBriefButton(action: @escaping () -> Void) -> some View {
        let title = ThreadBriefL10n.string("thread.brief.trigger.title", localeCode: localeCode)
        let helpText = ThreadBriefL10n.string("thread.brief.trigger.help", localeCode: localeCode)

        return Button(action: action) {
            HStack(spacing: 4) {
                Image(systemName: "text.badge.checkmark")
                    .font(.system(size: 10, weight: .semibold))
                    .foregroundStyle(palette.accentPrimary)

                Text(title)
                    .font(.system(size: 10.5, weight: .semibold))
                    .foregroundStyle(palette.accentPrimary)
                    .lineLimit(1)

                if briefBadgeCount > 0 {
                    Text("\(briefBadgeCount)")
                        .font(.system(size: 9.5, weight: .semibold, design: .rounded))
                        .monospacedDigit()
                        .foregroundStyle(palette.accentPrimary)
                        .padding(.horizontal, 4.5)
                        .padding(.vertical, 0.5)
                        .background(
                            Capsule().fill(palette.accentPrimary.opacity(palette.isDark ? 0.24 : 0.14))
                        )
                }
            }
            .padding(.horizontal, 8)
            .padding(.vertical, 3.5)
            .background(Capsule().fill(palette.accentPrimarySoft))
            .overlay(
                Capsule().strokeBorder(
                    palette.accentPrimary.opacity(palette.isDark ? 0.36 : 0.24),
                    lineWidth: 0.75
                )
            )
            .contentShape(Capsule())
        }
        .buttonStyle(PlumePressButtonStyle())
        .focusEffectDisabled()
        .disabled(metrics.totalCount == 0)
        .fixedSize(horizontal: true, vertical: false)
        .help(helpText)
        .accessibilityLabel(helpText)
    }

    private func openCaseFileButton(action: @escaping () -> Void) -> some View {
        let title = ThreadCaseFileL10n.string("case_file.trigger.title", localeCode: localeCode)
        let helpText = ThreadCaseFileL10n.string("case_file.trigger.help", localeCode: localeCode)

        return Button(action: action) {
            HStack(spacing: 4) {
                Image(systemName: "doc.richtext")
                    .font(.system(size: 10, weight: .semibold))
                    .foregroundStyle(palette.inkSecondary)

                Text(title)
                    .font(.system(size: 10.5, weight: .medium))
                    .foregroundStyle(palette.inkPrimary)
                    .lineLimit(1)
            }
            .padding(.horizontal, 8)
            .padding(.vertical, 3.5)
            .background(Capsule().fill(palette.surfaceCard.opacity(palette.isDark ? 0.65 : 0.90)))
            .overlay(Capsule().strokeBorder(palette.borderSubtle, lineWidth: 0.75))
            .contentShape(Capsule())
        }
        .buttonStyle(PlumePressButtonStyle())
        .focusEffectDisabled()
        .disabled(metrics.totalCount == 0)
        .fixedSize(horizontal: true, vertical: false)
        .help(helpText)
        .accessibilityLabel(helpText)
    }

    // MARK: - Participant Chips Row

    private var participantChipsRow: some View {
        HStack(spacing: PlumeMetrics.space2) {
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 5) {
                    ForEach(metrics.participants) { participant in
                        participantChip(participant)
                    }
                }
                .padding(.vertical, 1)
            }

            if filterState.isActive {
                HStack(spacing: 6) {
                    Text(
                        ThreadTimelineInsightsL10n.formatted(
                            "thread.timeline.filtered_count",
                            localeCode: localeCode,
                            Int64(filteredCount),
                            Int64(metrics.totalCount)
                        )
                    )
                    .font(.system(size: 10, weight: .medium))
                    .monospacedDigit()
                    .foregroundStyle(palette.inkTertiary)
                    .fixedSize(horizontal: true, vertical: false)

                    Button {
                        PlumeMotion.perform(PlumeMotion.snappy, reduceMotion: reduceMotion) {
                            filterState.reset()
                        }
                    } label: {
                        HStack(spacing: 3) {
                            Image(systemName: "arrow.counterclockwise")
                                .font(.system(size: 9, weight: .semibold))
                            Text(
                                ThreadTimelineInsightsL10n.string(
                                    "thread.timeline.filter.reset",
                                    localeCode: localeCode
                                )
                            )
                            .font(.system(size: 10, weight: .medium))
                        }
                        .foregroundStyle(palette.accentPrimary)
                        .padding(.horizontal, 6.5)
                        .padding(.vertical, 2.5)
                        .background(Capsule().fill(palette.accentPrimarySoft))
                    }
                    .buttonStyle(PlumePressButtonStyle())
                    .focusEffectDisabled()
                    .fixedSize(horizontal: true, vertical: false)
                }
            }
        }
    }

    private func participantChip(_ participant: ThreadParticipantSummary) -> some View {
        let isSelected = filterState.normalizedParticipantAddress == participant.normalizedEmail
        let isHovered = hoveredParticipantId == participant.id
        let helpKey = isSelected ? "thread.timeline.participant.clear_help" : "thread.timeline.participant.chip_help"
        let helpText = isSelected
            ? ThreadTimelineInsightsL10n.formatted(helpKey, localeCode: localeCode, participant.displayName)
            : ThreadTimelineInsightsL10n.formatted(
                helpKey,
                localeCode: localeCode,
                participant.displayName,
                Int64(participant.messageCount)
            )

        return Button {
            PlumeMotion.perform(PlumeMotion.snappy, reduceMotion: reduceMotion) {
                if isSelected {
                    filterState.participantAddress = nil
                } else {
                    filterState.participantAddress = participant.normalizedEmail
                }
            }
        } label: {
            HStack(spacing: 4.5) {
                PlumeAvatarBadge(
                    name: participant.displayName,
                    color: deterministicAvatarColor(for: participant.normalizedEmail),
                    size: 15,
                    shape: .circle
                )

                Text(participant.displayName)
                    .font(.system(size: 10.5, weight: isSelected ? .semibold : .medium))
                    .foregroundStyle(isSelected ? palette.accentPrimary : palette.inkSecondary)
                    .lineLimit(1)
                    .frame(maxWidth: 110, alignment: .leading)

                if participant.isVip {
                    Image(systemName: "crown.fill")
                        .font(.system(size: 8.5, weight: .semibold))
                        .foregroundStyle(palette.accentStar)
                }

                Text("\(participant.messageCount)")
                    .font(.system(size: 9.5, weight: .semibold, design: .rounded))
                    .monospacedDigit()
                    .foregroundStyle(isSelected ? palette.accentPrimary : palette.inkTertiary)
            }
            .padding(.leading, 4)
            .padding(.trailing, 7)
            .padding(.vertical, 2.5)
            .background(
                Capsule().fill(
                    isSelected
                        ? palette.accentPrimarySoft
                        : (isHovered
                            ? palette.surfaceHover
                            : palette.surfaceCard.opacity(palette.isDark ? 0.58 : 0.88))
                )
            )
            .overlay(
                Capsule().strokeBorder(
                    isSelected
                        ? palette.accentPrimary.opacity(palette.isDark ? 0.42 : 0.28)
                        : palette.borderSubtle,
                    lineWidth: 0.75
                )
            )
            .contentShape(Capsule())
        }
        .buttonStyle(PlumePressButtonStyle(pressedScale: 0.96))
        .focusEffectDisabled()
        .fixedSize(horizontal: true, vertical: false)
        .onHover { hovering in
            hoveredParticipantId = hovering ? participant.id : (hoveredParticipantId == participant.id ? nil : hoveredParticipantId)
        }
        .help(helpText)
        .accessibilityLabel(helpText)
    }
}
