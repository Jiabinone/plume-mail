import PlumeModels
import SwiftUI

struct ThreadTimelineView: View {
    @Bindable var store: AppStore
    let currentMessageId: String

    @Environment(\.plumePalette) private var palette
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    @State private var isExpanded: Bool = false
    @State private var isHeaderHovered: Bool = false
    @State private var hoveredRowId: String? = nil

    private var orderedMessages: [MessageSummary] {
        ThreadTimelineHelper.orderedChronologically(store.threadMessages)
    }

    private var position: (current: Int, total: Int)? {
        ThreadTimelineHelper.positionLabel(in: store.threadMessages, currentId: currentMessageId)
    }

    private var previousMessageId: String? {
        ThreadTimelineHelper.adjacentMessageId(
            in: store.threadMessages,
            currentId: currentMessageId,
            delta: -1
        )
    }

    private var nextMessageId: String? {
        ThreadTimelineHelper.adjacentMessageId(
            in: store.threadMessages,
            currentId: currentMessageId,
            delta: 1
        )
    }

    var body: some View {
        VStack(spacing: 0) {
            headerBar

            if isExpanded {
                Rectangle()
                    .fill(palette.borderSubtle.opacity(0.75))
                    .frame(height: 1)

                expandedTimelineList
                    .transition(PlumeMotion.revealTransition(edge: .top, reduceMotion: reduceMotion))
            }
        }
        .clipped()
        .background(palette.surfaceSubtle.opacity(palette.isDark ? 0.45 : 0.60))
        .onAppear {
            consumeLaunchExpandIfNeeded()
        }
        .onChange(of: store.launchExpandThread) { _, _ in
            consumeLaunchExpandIfNeeded()
        }
    }

    // MARK: - Header Bar

    private var headerBar: some View {
        HStack(spacing: PlumeMetrics.space2) {
            Button {
                PlumeMotion.perform(PlumeMotion.snappy, reduceMotion: reduceMotion) {
                    isExpanded.toggle()
                }
            } label: {
                HStack(spacing: PlumeMetrics.space2 - 2) {
                    Image(systemName: "bubble.left.and.bubble.right")
                        .font(.system(size: 11, weight: .medium))
                        .foregroundStyle(isExpanded ? palette.accentPrimary : palette.inkTertiary)

                    Text(store.lf("detail.conversation_count", Int64(orderedMessages.count)))
                        .plumeFont(PlumeTypography.caption)
                        .fontWeight(.medium)
                        .foregroundStyle(palette.inkSecondary)

                    if let pos = position {
                        Text("\(pos.current) / \(pos.total)")
                            .font(.system(size: 10.5, weight: .semibold, design: .rounded))
                            .monospacedDigit()
                            .foregroundStyle(isExpanded ? palette.accentPrimary : palette.inkSecondary)
                            .padding(.horizontal, 6)
                            .padding(.vertical, 1.5)
                            .background(
                                Capsule().fill(
                                    isExpanded
                                        ? palette.accentPrimarySoft
                                        : palette.surfaceCard.opacity(palette.isDark ? 0.72 : 0.90)
                                )
                            )
                            .overlay(
                                Capsule().strokeBorder(
                                    isExpanded
                                        ? palette.accentPrimary.opacity(0.28)
                                        : palette.borderSubtle,
                                    lineWidth: 0.75
                                )
                            )
                    }

                    Image(systemName: "chevron.right")
                        .font(.system(size: 9.5, weight: .semibold))
                        .foregroundStyle(palette.inkTertiary)
                        .rotationEffect(.degrees(isExpanded ? 90 : 0))
                        .animation(
                            PlumeMotion.adaptive(PlumeMotion.snappy, reduceMotion: reduceMotion),
                            value: isExpanded
                        )

                    Spacer(minLength: PlumeMetrics.space2)
                }
                .padding(.vertical, PlumeMetrics.space2)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .focusEffectDisabled()
            .help(store.l("thread.timeline.toggle_help"))
            .onHover { hovering in
                withAnimation(PlumeMotion.hover) {
                    isHeaderHovered = hovering
                }
            }

            stepperControls
        }
        .padding(.horizontal, PlumeMetrics.space6)
        .background(isHeaderHovered ? palette.surfaceHover.opacity(0.55) : Color.clear)
    }

    private var stepperControls: some View {
        HStack(spacing: 2) {
            Button {
                if let targetId = previousMessageId {
                    Task { await store.openThreadMessage(id: targetId) }
                }
            } label: {
                Image(systemName: "chevron.up")
                    .font(.system(size: 10, weight: .semibold))
                    .foregroundStyle(previousMessageId == nil ? palette.inkTertiary.opacity(0.40) : palette.inkSecondary)
                    .frame(width: 22, height: 20)
                    .contentShape(Rectangle())
            }
            .buttonStyle(PlumePressButtonStyle(pressedScale: 0.92))
            .focusEffectDisabled()
            .disabled(previousMessageId == nil)
            .help(store.l("thread.timeline.prev_help"))
            .accessibilityLabel(store.l("thread.timeline.prev_help"))

            Rectangle()
                .fill(palette.borderSubtle)
                .frame(width: 1, height: 11)

            Button {
                if let targetId = nextMessageId {
                    Task { await store.openThreadMessage(id: targetId) }
                }
            } label: {
                Image(systemName: "chevron.down")
                    .font(.system(size: 10, weight: .semibold))
                    .foregroundStyle(nextMessageId == nil ? palette.inkTertiary.opacity(0.40) : palette.inkSecondary)
                    .frame(width: 22, height: 20)
                    .contentShape(Rectangle())
            }
            .buttonStyle(PlumePressButtonStyle(pressedScale: 0.92))
            .focusEffectDisabled()
            .disabled(nextMessageId == nil)
            .help(store.l("thread.timeline.next_help"))
            .accessibilityLabel(store.l("thread.timeline.next_help"))
        }
        .padding(.horizontal, 2)
        .background(
            PlumeMetrics.roundedShape(PlumeMetrics.radiusXs + 2)
                .fill(palette.surfaceCard.opacity(palette.isDark ? 0.65 : 0.88))
        )
        .overlay(
            PlumeMetrics.roundedShape(PlumeMetrics.radiusXs + 2)
                .strokeBorder(palette.borderSubtle, lineWidth: 1)
        )
    }

    // MARK: - Expanded Timeline List

    private var expandedTimelineList: some View {
        ScrollViewReader { proxy in
            ScrollView(.vertical, showsIndicators: true) {
                VStack(spacing: 0) {
                    ForEach(Array(orderedMessages.enumerated()), id: \.element.id) { index, msg in
                        timelineRow(
                            msg,
                            isFirst: index == 0,
                            isLast: index == orderedMessages.count - 1
                        )
                        .id(msg.id)
                    }
                }
                .padding(.horizontal, PlumeMetrics.space6)
                .padding(.vertical, PlumeMetrics.space2)
            }
            .frame(maxHeight: 230)
            .onAppear {
                proxy.scrollTo(currentMessageId, anchor: .center)
            }
            .onChange(of: currentMessageId) { _, newId in
                if reduceMotion {
                    proxy.scrollTo(newId, anchor: .center)
                } else {
                    withAnimation(PlumeMotion.snappy) {
                        proxy.scrollTo(newId, anchor: .center)
                    }
                }
            }
        }
    }

    private func timelineRow(
        _ msg: MessageSummary,
        isFirst: Bool,
        isLast: Bool
    ) -> some View {
        let isCurrent = msg.id == currentMessageId
        let isHovered = hoveredRowId == msg.id
        let isVip = msg.isVip || store.isSenderVip(address: msg.from.address)
        let previewText: String = {
            let trimmedSnippet = msg.snippet.trimmingCharacters(in: .whitespacesAndNewlines)
            if !trimmedSnippet.isEmpty { return trimmedSnippet }
            let trimmedSubject = msg.subject.trimmingCharacters(in: .whitespacesAndNewlines)
            return trimmedSubject.isEmpty ? store.l("common.no_subject") : trimmedSubject
        }()
        let cardShape = PlumeMetrics.roundedShape(PlumeMetrics.radiusSm)

        return HStack(alignment: .center, spacing: PlumeMetrics.space2 + 2) {
            // Vertical 1.5pt timeline spine with 24pt avatar node
            ZStack {
                VStack(spacing: 0) {
                    Rectangle()
                        .fill(isFirst ? Color.clear : palette.borderSubtle)
                        .frame(width: 1.5)
                    Rectangle()
                        .fill(isLast ? Color.clear : palette.borderSubtle)
                        .frame(width: 1.5)
                }

                PlumeAvatarBadge(
                    name: msg.from.displayLabel,
                    color: deterministicAvatarColor(for: msg.from.address),
                    size: 24,
                    shape: .circle
                )
                .overlay(
                    Circle()
                        .strokeBorder(
                            isCurrent ? palette.accentPrimary : palette.canvasDetail,
                            lineWidth: isCurrent ? 1.5 : 1.5
                        )
                )
            }
            .frame(width: 28)

            // Message summary card
            Button {
                Task { await store.openThreadMessage(id: msg.id) }
            } label: {
                VStack(alignment: .leading, spacing: 3) {
                    HStack(alignment: .center, spacing: 5) {
                        if !msg.isRead {
                            Circle()
                                .fill(palette.accentPrimary)
                                .frame(width: 6, height: 6)
                        }

                        Text(msg.from.displayLabel)
                            .plumeFont(PlumeTypography.caption)
                            .fontWeight(isCurrent || !msg.isRead ? .semibold : .medium)
                            .foregroundStyle(palette.inkPrimary)
                            .lineLimit(1)

                        if isVip {
                            Image(systemName: "crown.fill")
                                .font(.system(size: 9, weight: .semibold))
                                .foregroundStyle(palette.accentStar)
                        }

                        if isCurrent {
                            Text(store.l("thread.timeline.viewing_badge"))
                                .font(.system(size: 9.5, weight: .semibold))
                                .foregroundStyle(palette.accentPrimary)
                                .padding(.horizontal, 5.5)
                                .padding(.vertical, 1)
                                .background(
                                    Capsule().fill(palette.accentPrimarySoft)
                                )
                        }

                        Spacer(minLength: PlumeMetrics.space2)

                        if msg.hasAttachments {
                            Image(systemName: "paperclip")
                                .font(.system(size: 10, weight: .medium))
                                .foregroundStyle(palette.inkTertiary)
                        }

                        Text(relativeTimeString(for: msg.date, localeCode: store.effectiveLocaleCode))
                            .plumeFont(PlumeTypography.timestamp)
                            .monospacedDigit()
                            .foregroundStyle(palette.inkTertiary)
                            .fixedSize()
                    }

                    Text(previewText)
                        .plumeFont(PlumeTypography.caption)
                        .foregroundStyle(palette.inkSecondary)
                        .lineLimit(2)
                        .multilineTextAlignment(.leading)
                        .frame(maxWidth: .infinity, alignment: .leading)
                }
                .padding(.horizontal, 10)
                .padding(.vertical, 7)
                .background(
                    cardShape.fill(
                        isCurrent
                            ? palette.surfaceSelection
                            : (isHovered
                                ? palette.surfaceHover
                                : palette.surfaceCard.opacity(palette.isDark ? 0.56 : 0.78))
                    )
                )
                .overlay(
                    cardShape.strokeBorder(
                        isCurrent ? palette.surfaceSelectionBorder : palette.borderSubtle,
                        lineWidth: 1
                    )
                )
                .contentShape(cardShape)
            }
            .buttonStyle(.plain)
            .focusEffectDisabled()
            .onHover { hovering in
                withAnimation(PlumeMotion.hover) {
                    hoveredRowId = hovering ? msg.id : (hoveredRowId == msg.id ? nil : hoveredRowId)
                }
            }
            .padding(.vertical, 3)
        }
    }

    private func consumeLaunchExpandIfNeeded() {
        guard store.launchExpandThread else { return }
        store.launchExpandThread = false
        isExpanded = true
    }
}
