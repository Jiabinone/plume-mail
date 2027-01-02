import AppKit
import PlumeModels
import PlumeAppCore
import PlumeReaderKit
import SwiftUI

package struct ThreadTimelineView: View {
    @Bindable package var store: AppStore
    package let currentMessageId: String

    @Environment(\.plumePalette) var palette
    @Environment(\.accessibilityReduceMotion) var reduceMotion

    @Binding private var isExpanded: Bool
    @State private var isHeaderHovered: Bool = false
    @State private var hoveredRowId: String? = nil
    @State private var filterState: ThreadTimelineFilterState = .default
    @State private var didCopyDigest: Bool = false
    @State private var copyFeedbackTask: Task<Void, Never>? = nil
    @State private var showBriefSheet: Bool = false
    @State private var showRevisionDiffSheet: Bool = false
    @State private var showCaseFileSheet: Bool = false
    @State private var showCopilotSheet: Bool = false
    @State var showAiArcSheet: Bool = false
    @State var aiArcAutoRefreshToken: Int = 0

    var orderedMessages: [MessageSummary] {
        ThreadTimelineHelper.orderedChronologically(store.threadMessages)
    }

    private var vipAddresses: Set<String> {
        Set(
            store.senderPreferencesByAddress.values
                .filter { $0.isVip == true }
                .map(\.senderAddr)
        )
    }

    private var metrics: ThreadSnapshotMetrics {
        ThreadTimelineInsightsEngine.metrics(for: orderedMessages, vipAddresses: vipAddresses)
    }

    var filteredMessages: [MessageSummary] {
        ThreadTimelineInsightsEngine.filter(orderedMessages, state: filterState)
    }

    private var threadBrief: ThreadExecutiveBrief {
        var bodyTextById: [String: String] = [:]
        if let detail = store.selectedDetail, !detail.textBody.isEmpty {
            bodyTextById[detail.summary.id] = detail.textBody
        }
        return ThreadBriefEngine.build(
            messages: orderedMessages,
            bodyTextById: bodyTextById,
            vipAddresses: vipAddresses,
            isDemo: store.isDemoMode || store.launchDemoMode,
            localeCode: store.effectiveLocaleCode
        )
    }

    private var threadIdentitySignature: [String] {
        orderedMessages.map { "\($0.threadId):\($0.id)" }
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


    package init(
        store: AppStore,
        currentMessageId: String,
        isExpanded: Binding<Bool>
    ) {
        self.store = store
        self.currentMessageId = currentMessageId
        _isExpanded = isExpanded
    }
    package var body: some View {
        VStack(spacing: 0) {
            headerBar

            if isExpanded {
                Rectangle()
                    .fill(palette.borderSubtle.opacity(0.75))
                    .frame(height: 1)

                ThreadTimelineFilterBarView(
                    metrics: metrics,
                    filterState: $filterState,
                    filteredCount: filteredMessages.count,
                    localeCode: store.effectiveLocaleCode,
                    didCopyDigest: didCopyDigest,
                    onCopyDigest: copyMarkdownDigest,
                    briefBadgeCount: threadBrief.totalExtractedCount,
                    onOpenBrief: {
                        showBriefSheet = true
                    },
                    onOpenCaseFile: {
                        showCaseFileSheet = true
                    }
                )

                Rectangle()
                    .fill(palette.borderSubtle.opacity(0.55))
                    .frame(height: 1)

                aiArcInlineStrip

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
        .onChange(of: threadIdentitySignature) { _, _ in
            filterState.reset()
            copyFeedbackTask?.cancel()
            copyFeedbackTask = nil
            didCopyDigest = false
            showBriefSheet = false
            showRevisionDiffSheet = false
            showCaseFileSheet = false
            showCopilotSheet = false
            showAiArcSheet = false
        }
        .onDisappear {
            copyFeedbackTask?.cancel()
            copyFeedbackTask = nil
        }
        .sheet(isPresented: $showBriefSheet) {
            ThreadBriefSheetView(
                brief: threadBrief,
                store: store,
                localeCode: store.effectiveLocaleCode,
                onJumpToMessage: { messageId in
                    Task { await store.openThreadMessage(id: messageId) }
                }
            )
            .environment(\.plumePalette, palette)
        }
        .sheet(isPresented: $showRevisionDiffSheet) {
            EmailRevisionDiffSheetView(
                store: store,
                currentMessageId: currentMessageId
            )
            .environment(\.plumePalette, palette)
        }
        .sheet(isPresented: $showCaseFileSheet) {
            ThreadCaseFileSheetView(
                store: store,
                currentMessageId: currentMessageId
            )
            .environment(\.plumePalette, palette)
        }
        .sheet(isPresented: $showCopilotSheet) {
            ThreadCopilotSheetView(store: store, currentMessageId: currentMessageId) { messageId in
                Task { await store.openThreadMessage(id: messageId) }
            }
            .environment(\.plumePalette, palette)
        }
        .sheet(isPresented: $showAiArcSheet) {
            aiArcStudioSheet
        }
    }

    // MARK: - Header Bar

    private var headerBar: some View {
        HStack(spacing: PlumeMetrics.space2) {
            Button {
                // 先完成内容布局，再由信头滚动区统一定位，避免两个动画相互覆盖。
                isExpanded.toggle()
            } label: {
                HStack(spacing: PlumeMetrics.space2 - 2) {
                    Image(systemName: "bubble.left.and.bubble.right")
                        .font(.system(size: 11, weight: .medium))
                        .foregroundStyle(isExpanded ? palette.accentPrimary : palette.inkTertiary)

                    Text(position == nil
                        ? store.lf("detail.conversation_count", Int64(orderedMessages.count))
                        : ThreadTimelineInsightsL10n.string("thread.timeline.title", localeCode: store.effectiveLocaleCode))
                        .plumeFont(PlumeTypography.caption)
                        .fontWeight(.medium)
                        .foregroundStyle(palette.inkSecondary)
                        .lineLimit(1)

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

                    if !isExpanded { headerSummaryBadges }

                    Image(systemName: "chevron.right")
                        .font(.system(size: 9.5, weight: .semibold))
                        .foregroundStyle(palette.inkTertiary)
                        .rotationEffect(.degrees(isExpanded ? 90 : 0))
                        .animation(
                            reduceMotion ? PlumeMotion.keyboard : PlumeMotion.snappy,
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
                PlumeMotion.perform(PlumeMotion.hover, reduceMotion: reduceMotion) {
                    isHeaderHovered = hovering
                }
            }

            copilotButton

            if orderedMessages.count >= 2 || store.isDemoMode || store.launchDemoMode {
                revisionDiffButton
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

    private var copilotButton: some View {
        let locale = store.effectiveLocaleCode
        let title = ThreadCopilotL10n.string("thread.copilot.trigger.title", localeCode: locale)
        let helpText = ThreadCopilotL10n.string("thread.copilot.trigger.help", localeCode: locale)
        let shape = PlumeMetrics.roundedShape(PlumeMetrics.radiusXs + 2)
        return Button { showCopilotSheet = true } label: {
            HStack(spacing: 4) {
                Image(systemName: "sparkles").font(.system(size: 10, weight: .semibold)).foregroundStyle(palette.accentAi)
                Text(title).font(.system(size: 10.5, weight: .semibold)).foregroundStyle(palette.accentAi).lineLimit(1)
            }
            .padding(.horizontal, 7).frame(height: 20)
            .background(shape.fill(palette.accentAiSoft))
            .overlay(shape.strokeBorder(palette.accentAi.opacity(palette.isDark ? 0.38 : 0.24), lineWidth: 1))
            .contentShape(shape)
        }
        .buttonStyle(PlumePressButtonStyle(pressedScale: 0.94))
        .focusEffectDisabled().fixedSize(horizontal: true, vertical: false)
        .help(helpText).accessibilityLabel(helpText)
    }

    private var revisionDiffButton: some View {
        let locale = store.effectiveLocaleCode
        let title = EmailRevisionDiffL10n.string("email_diff.trigger.title", localeCode: locale)
        let helpText = EmailRevisionDiffL10n.string("email_diff.trigger.help", localeCode: locale)

        return Button {
            showRevisionDiffSheet = true
        } label: {
            HStack(spacing: 4) {
                Image(systemName: "doc.text.magnifyingglass")
                    .font(.system(size: 10, weight: .semibold))
                    .foregroundStyle(palette.accentPrimary)

                Text(title)
                    .font(.system(size: 10.5, weight: .semibold))
                    .foregroundStyle(palette.inkPrimary)
                    .lineLimit(1)
            }
            .padding(.horizontal, 7)
            .frame(height: 20)
            .background(
                PlumeMetrics.roundedShape(PlumeMetrics.radiusXs + 2)
                    .fill(palette.surfaceCard.opacity(palette.isDark ? 0.65 : 0.88))
            )
            .overlay(
                PlumeMetrics.roundedShape(PlumeMetrics.radiusXs + 2)
                    .strokeBorder(palette.borderSubtle, lineWidth: 1)
            )
            .contentShape(PlumeMetrics.roundedShape(PlumeMetrics.radiusXs + 2))
        }
        .buttonStyle(PlumePressButtonStyle(pressedScale: 0.94))
        .focusEffectDisabled()
        .fixedSize(horizontal: true, vertical: false)
        .help(helpText)
        .accessibilityLabel(helpText)
    }

    // MARK: - Expanded Timeline List

    @ViewBuilder
    private var expandedTimelineList: some View {
        if filteredMessages.isEmpty {
            emptyFilterStateView
        } else {
            ScrollViewReader { proxy in
                ScrollView(.vertical, showsIndicators: true) {
                    VStack(spacing: 0) {
                        ForEach(Array(filteredMessages.enumerated()), id: \.element.id) { index, msg in
                            timelineRow(
                                msg,
                                isFirst: index == 0,
                                isLast: index == filteredMessages.count - 1
                            )
                            .id(msg.id)
                        }
                    }
                    .padding(.horizontal, PlumeMetrics.space6)
                    .padding(.vertical, PlumeMetrics.space1)
                }
                .frame(maxHeight: 230)
                .onAppear {
                    if filteredMessages.contains(where: { $0.id == currentMessageId }) {
                        proxy.scrollTo(currentMessageId, anchor: .center)
                    }
                }
                .onChange(of: currentMessageId) { _, newId in
                    guard filteredMessages.contains(where: { $0.id == newId }) else { return }
                    PlumeMotion.perform(reduceMotion ? PlumeMotion.keyboard : PlumeMotion.snappy, reduceMotion: reduceMotion) {
                        proxy.scrollTo(newId, anchor: .center)
                    }
                }
            }
        }
    }

    private var emptyFilterStateView: some View {
        let locale = store.effectiveLocaleCode

        return VStack(spacing: PlumeMetrics.space2) {
            Image(systemName: "line.3.horizontal.decrease.circle")
                .font(.system(size: 18, weight: .medium))
                .foregroundStyle(palette.inkTertiary)

            Text(ThreadTimelineInsightsL10n.string("thread.timeline.empty.title", localeCode: locale))
                .plumeFont(PlumeTypography.caption)
                .fontWeight(.semibold)
                .foregroundStyle(palette.inkPrimary)

            Text(ThreadTimelineInsightsL10n.string("thread.timeline.empty.subtitle", localeCode: locale))
                .plumeFont(PlumeTypography.timestamp)
                .foregroundStyle(palette.inkSecondary)
                .multilineTextAlignment(.center)

            Button {
                PlumeMotion.perform(PlumeMotion.snappy, reduceMotion: reduceMotion) {
                    filterState.reset()
                }
            } label: {
                HStack(spacing: 4) {
                    Image(systemName: "arrow.counterclockwise")
                        .font(.system(size: 10, weight: .semibold))
                    Text(ThreadTimelineInsightsL10n.string("thread.timeline.filter.reset", localeCode: locale))
                        .font(.system(size: 11, weight: .semibold))
                }
                .foregroundStyle(palette.accentPrimary)
                .padding(.horizontal, 10)
                .padding(.vertical, 4)
                .background(Capsule().fill(palette.accentPrimarySoft))
                .overlay(
                    Capsule().strokeBorder(
                        palette.accentPrimary.opacity(palette.isDark ? 0.36 : 0.24),
                        lineWidth: 0.75
                    )
                )
            }
            .buttonStyle(PlumePressButtonStyle())
            .focusEffectDisabled()
        }
        .frame(maxWidth: .infinity)
        .padding(.horizontal, PlumeMetrics.space6)
        .padding(.vertical, PlumeMetrics.space4)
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
                PlumeMotion.perform(PlumeMotion.hover, reduceMotion: reduceMotion) {
                    hoveredRowId = hovering ? msg.id : (hoveredRowId == msg.id ? nil : hoveredRowId)
                }
            }
            .padding(.vertical, 3)
        }
    }

    @ViewBuilder
    private var headerSummaryBadges: some View {
        let locale = store.effectiveLocaleCode

        if metrics.unreadCount > 0 {
            HStack(spacing: 4) {
                Circle()
                    .fill(palette.accentPrimary)
                    .frame(width: 5, height: 5)
                Text(
                    ThreadTimelineInsightsL10n.formatted(
                        "thread.timeline.badge.unread",
                        localeCode: locale,
                        Int64(metrics.unreadCount)
                    )
                )
                .font(.system(size: 10.5, weight: .medium))
                .monospacedDigit()
                .foregroundStyle(palette.accentPrimary)
            }
            .padding(.horizontal, 6)
            .padding(.vertical, 1.5)
            .background(Capsule().fill(palette.accentPrimarySoft))
            .overlay(
                Capsule().strokeBorder(
                    palette.accentPrimary.opacity(palette.isDark ? 0.30 : 0.20),
                    lineWidth: 0.75
                )
            )
            .fixedSize(horizontal: true, vertical: false)
            .help(
                ThreadTimelineInsightsL10n.formatted(
                    "thread.timeline.badge.unread_help",
                    localeCode: locale,
                    Int64(metrics.unreadCount)
                )
            )
        }

        if metrics.attachmentMessageCount > 0 {
            HStack(spacing: 3) {
                Image(systemName: "paperclip")
                    .font(.system(size: 9.5, weight: .medium))
                    .foregroundStyle(palette.inkSecondary)
                Text("\(metrics.attachmentMessageCount)")
                    .font(.system(size: 10.5, weight: .medium, design: .rounded))
                    .monospacedDigit()
                    .foregroundStyle(palette.inkSecondary)
            }
            .padding(.horizontal, 6)
            .padding(.vertical, 1.5)
            .background(
                Capsule().fill(palette.surfaceCard.opacity(palette.isDark ? 0.68 : 0.88))
            )
            .overlay(
                Capsule().strokeBorder(palette.borderSubtle, lineWidth: 0.75)
            )
            .fixedSize(horizontal: true, vertical: false)
            .help(
                ThreadTimelineInsightsL10n.formatted(
                    "thread.timeline.badge.attachments_help",
                    localeCode: locale,
                    Int64(metrics.attachmentMessageCount)
                )
            )
        }
    }

    private func copyMarkdownDigest() {
        let targetMessages = (filterState.isActive && !filteredMessages.isEmpty)
            ? filteredMessages
            : orderedMessages
        let digest = ThreadTimelineInsightsEngine.exportMarkdownDigest(
            messages: targetMessages,
            localeCode: store.effectiveLocaleCode
        )
        guard !digest.isEmpty else { return }

        NSPasteboard.general.clearContents()
        NSPasteboard.general.setString(digest, forType: .string)

        PlumeMotion.perform(PlumeMotion.snappy, reduceMotion: reduceMotion) {
            didCopyDigest = true
        }
        copyFeedbackTask?.cancel()
        copyFeedbackTask = Task { @MainActor in
            try? await Task.sleep(for: .seconds(1.6))
            guard !Task.isCancelled else { return }
            PlumeMotion.perform(PlumeMotion.hover, reduceMotion: reduceMotion) {
                didCopyDigest = false
            }
        }
    }

    private func consumeLaunchExpandIfNeeded() {
        guard store.launchExpandThread else { return }
        store.launchExpandThread = false
        isExpanded = true
    }
}
