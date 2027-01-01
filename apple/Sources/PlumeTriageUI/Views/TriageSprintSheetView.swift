import AppKit
import PlumeModels
import PlumeAppCore
import PlumeTriageKit
import SwiftUI

/// Distraction-free, keyboard-first Inbox Zero Speed-Triage Deck (`⇧⌘I`).
package struct TriageSprintSheetView: View {
    @Bindable package var store: AppStore
    @Environment(\.dismiss) private var dismiss
    @Environment(\.openWindow) private var openWindow
    @Environment(\.plumePalette) private var palette
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    @State private var session: TriageSprintSession
    @State private var candidatePool: [MessageSummary] = []
    @State private var previewBodyById: [String: String] = [:]
    @State private var cachedDetailById: [String: MessageDetail] = [:]
    @State private var isLoadingPool: Bool = false
    @State private var isApplyingAction: Bool = false
    @State private var showSnoozePicker: Bool = false
    @State private var inlineFeedback: String? = nil
    @State private var feedbackTask: Task<Void, Never>? = nil
    @State private var keyMonitor: Any? = nil

    package init(store: AppStore) {
        self.store = store
        let initialPool = Self.mergeCandidateMessages(
            primary: store.messages,
            secondary: store.recentUnreadMessages
        )
        let vip = Self.vipAddressSet(from: store)
        let scope = TriageSprintEngine.recommendedInitialScope(messages: initialPool, vipAddresses: vip)
        _candidatePool = State(initialValue: initialPool)
        _session = State(initialValue: TriageSprintSession(messages: initialPool, scope: scope, vipAddresses: vip))
    }

    private var localeCode: String { store.effectiveLocaleCode }
    private var vipAddresses: Set<String> { Self.vipAddressSet(from: store) }

    package var body: some View {
        VStack(spacing: 0) {
            headerBar
            progressTrack
            Rectangle().fill(palette.borderSubtle).frame(height: 1)

            Group {
                if session.queue.isEmpty {
                    emptyScopeView
                } else if session.isComplete {
                    completionSummaryView
                } else if let current = session.currentMessage {
                    activeDeckView(for: current)
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .background(palette.canvasDetail)

            if !session.isComplete, !session.queue.isEmpty {
                Rectangle().fill(palette.borderSubtle).frame(height: 1)
                actionBar
            }
        }
        .frame(width: 700, height: 560)
        .background(palette.canvasDetail)
        .task { await loadExpandedCandidatePool() }
        .task(id: session.currentMessage?.id) {
            if let current = session.currentMessage {
                await loadPreviewDetailIfNeeded(for: current)
            }
        }
        .onAppear { installKeyMonitor() }
        .onDisappear {
            feedbackTask?.cancel()
            removeKeyMonitor()
        }
    }

    // MARK: - Header & Progress Track

    private var headerBar: some View {
        HStack(spacing: PlumeMetrics.space3) {
            ZStack {
                PlumeMetrics.roundedShape(PlumeMetrics.radiusSm + 1)
                    .fill(palette.accentPrimarySoft)
                    .overlay(
                        PlumeMetrics.roundedShape(PlumeMetrics.radiusSm + 1)
                            .strokeBorder(palette.accentPrimary.opacity(palette.isDark ? 0.36 : 0.22), lineWidth: 1)
                    )
                Image(systemName: "bolt.fill")
                    .font(.system(size: 13, weight: .semibold))
                    .foregroundStyle(palette.accentPrimary)
            }
            .frame(width: 28, height: 28)

            VStack(alignment: .leading, spacing: 1) {
                Text(l("sprint.title")).plumeFont(PlumeTypography.cardTitle).foregroundStyle(palette.inkPrimary).lineLimit(1)
                Text(l("sprint.subtitle")).plumeFont(PlumeTypography.timestamp).foregroundStyle(palette.inkTertiary).lineLimit(1)
            }

            Spacer(minLength: PlumeMetrics.space2)
            scopeSegmentedControl
            if !session.queue.isEmpty { progressAndPacePills }

            if !session.isComplete && !session.queue.isEmpty {
                compactPillButton(title: l("sprint.finish"), isPrimary: false, verticalPadding: 5, horizontalPadding: 9) {
                    PlumeMotion.perform(PlumeMotion.snappy, reduceMotion: reduceMotion) {
                        showSnoozePicker = false
                        session.finishEarly()
                    }
                }
                .fixedSize(horizontal: true, vertical: false)
            }

            PlumeIconButton(
                systemImage: "xmark",
                size: 26,
                iconSize: 11,
                helpText: l("sprint.close"),
                accessibilityLabelText: l("sprint.close")
            ) { dismiss() }
        }
        .padding(.horizontal, PlumeMetrics.space4)
        .padding(.vertical, PlumeMetrics.space3)
        .background(palette.surfaceCard)
    }

    private var scopeSegmentedControl: some View {
        HStack(spacing: 2) {
            ForEach(TriageSprintScope.allCases) { scope in
                let isSelected = session.scope == scope
                Button { switchScope(to: scope) } label: {
                    Text(scope.localizedTitle(localeCode: localeCode))
                        .plumeFont(PlumeTypography.caption)
                        .fontWeight(isSelected ? .semibold : .medium)
                        .foregroundStyle(isSelected ? palette.inkPrimary : palette.inkSecondary)
                        .padding(.horizontal, 9)
                        .padding(.vertical, 4)
                        .background(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm).fill(isSelected ? palette.surfaceCardElevated : .clear))
                        .overlay(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm).strokeBorder(isSelected ? palette.borderSubtle : .clear, lineWidth: 1))
                }
                .buttonStyle(PlumePressButtonStyle())
                .focusEffectDisabled()
            }
        }
        .padding(2)
        .background(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm + 2).fill(palette.surfaceSubtle))
    }

    private var progressAndPacePills: some View {
        TimelineView(.periodic(from: .now, by: 1)) { context in
            let metrics = session.summary(now: context.date)
            let paceText = TriageSprintEngine.formatPace(seconds: metrics.averageSecondsPerEmail)
            HStack(spacing: PlumeMetrics.space1 + 2) {
                Text(TriageSprintL10n.format("sprint.progress", localeCode: localeCode, Int64(session.displayCardPosition), Int64(session.totalCount)))
                    .plumeFont(PlumeTypography.badgeCount)
                    .foregroundStyle(palette.accentPrimary)
                    .padding(.horizontal, 8)
                    .padding(.vertical, 4)
                    .background(Capsule().fill(palette.accentPrimarySoft))

                if metrics.processedCount > 0 {
                    Text(TriageSprintL10n.format("sprint.pace_pill", localeCode: localeCode, paceText))
                        .plumeFont(PlumeTypography.timestamp)
                        .foregroundStyle(palette.inkSecondary)
                        .padding(.horizontal, 8)
                        .padding(.vertical, 4)
                        .background(Capsule().fill(palette.surfaceSubtle))
                }
            }
        }
    }

    private var progressTrack: some View {
        GeometryReader { geo in
            let fraction = session.queue.isEmpty ? 0 : (session.isComplete ? 1.0 : session.progressFraction)
            ZStack(alignment: .leading) {
                Rectangle().fill(palette.surfaceSubtle)
                Rectangle()
                    .fill(session.isComplete ? palette.accentSuccess : palette.accentPrimary)
                    .frame(width: max(0, geo.size.width * fraction))
                    .animation(PlumeMotion.adaptive(PlumeMotion.snappy, reduceMotion: reduceMotion), value: fraction)
            }
        }
        .frame(height: 3)
    }

    // MARK: - Active Deck Card

    private func activeDeckView(for msg: MessageSummary) -> some View {
        let senderName = msg.from.displayLabel.isEmpty ? msg.from.address : msg.from.displayLabel
        let isVip = msg.isVip || vipAddresses.contains(msg.from.address.trimmingCharacters(in: .whitespacesAndNewlines).lowercased())
        let accountName = store.accounts.first(where: { $0.id == msg.accountId })?.displayName
        let bodyText = TriageSprintEngine.sanitizedPreviewBody(textBody: previewBodyById[msg.id], snippet: msg.snippet)

        return VStack(spacing: PlumeMetrics.space3) {
            ZStack(alignment: .top) {
                if session.nextMessage != nil {
                    PlumeMetrics.roundedShape(PlumeMetrics.radiusLg)
                        .fill(palette.surfaceSubtle)
                        .overlay(PlumeMetrics.roundedShape(PlumeMetrics.radiusLg).strokeBorder(palette.borderSubtle, lineWidth: 1))
                        .padding(.horizontal, PlumeMetrics.space4)
                        .offset(y: 10)
                }

                PlumeGlassCard(
                    cornerRadius: PlumeMetrics.radiusLg,
                    padding: EdgeInsets(top: PlumeMetrics.space5, leading: PlumeMetrics.space5, bottom: PlumeMetrics.space4, trailing: PlumeMetrics.space5),
                    elevation: .floating
                ) {
                    VStack(alignment: .leading, spacing: PlumeMetrics.space3) {
                        cardSenderRow(msg: msg, senderName: senderName, accountName: accountName)
                        cardBadgesRow(msg: msg, isVip: isVip)

                        VStack(alignment: .leading, spacing: 4) {
                            Text(msg.subject.isEmpty ? l("sprint.no_subject") : msg.subject)
                                .font(.system(size: 17.5, weight: .semibold))
                                .tracking(-0.22)
                                .foregroundStyle(palette.inkPrimary)
                                .lineLimit(2)
                                .fixedSize(horizontal: false, vertical: true)

                            if !msg.to.isEmpty {
                                let recipients = msg.to.map(\.displayLabel).joined(separator: ", ")
                                Text(TriageSprintL10n.format("sprint.to_prefix", localeCode: localeCode, recipients))
                                    .plumeFont(PlumeTypography.caption)
                                    .foregroundStyle(palette.inkTertiary)
                                    .lineLimit(1)
                            }
                        }

                        Rectangle().fill(palette.borderSubtle).frame(height: 1)

                        ScrollView(.vertical) {
                            Text(bodyText.isEmpty ? l("sprint.no_preview") : bodyText)
                                .plumeFont(PlumeTypography.body)
                                .foregroundStyle(bodyText.isEmpty ? palette.inkTertiary : palette.inkSecondary)
                                .frame(maxWidth: .infinity, alignment: .leading)
                                .textSelection(.enabled)
                        }
                        .frame(maxWidth: .infinity, maxHeight: .infinity)
                    }
                }
                .id(msg.id)
                .transition(reduceMotion ? .opacity : .asymmetric(insertion: .opacity.combined(with: .scale(scale: 0.985)), removal: .opacity))
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)

            deckFooterStatusRow
        }
        .padding(.horizontal, PlumeMetrics.space5)
        .padding(.top, PlumeMetrics.space4)
        .padding(.bottom, PlumeMetrics.space3)
    }

    private func cardSenderRow(msg: MessageSummary, senderName: String, accountName: String?) -> some View {
        HStack(spacing: PlumeMetrics.space3) {
            PlumeAvatarBadge(name: senderName, color: deterministicAvatarColor(for: msg.from.address), size: 38, shape: .squircle)

            VStack(alignment: .leading, spacing: 2) {
                HStack(spacing: 6) {
                    Text(senderName).plumeFont(PlumeTypography.windowTitle).foregroundStyle(palette.inkPrimary).lineLimit(1)
                    if let accountName, !accountName.isEmpty {
                        Text(accountName)
                            .plumeFont(PlumeTypography.timestamp)
                            .foregroundStyle(palette.inkSecondary)
                            .padding(.horizontal, 6)
                            .padding(.vertical, 2)
                            .background(PlumeMetrics.roundedShape(PlumeMetrics.radiusXs).fill(palette.surfaceSubtle))
                            .lineLimit(1)
                    }
                }
                Text(msg.from.address).plumeFont(PlumeTypography.caption).foregroundStyle(palette.inkTertiary).lineLimit(1)
            }

            Spacer(minLength: PlumeMetrics.space2)

            VStack(alignment: .trailing, spacing: 4) {
                Text(relativeTimeString(for: msg.date, localeCode: localeCode))
                    .plumeFont(PlumeTypography.timestamp)
                    .foregroundStyle(palette.inkTertiary)

                PlumeIconButton(
                    systemImage: msg.isStarred ? "star.fill" : "star",
                    isActive: msg.isStarred,
                    activeTint: palette.accentStar,
                    size: 24,
                    iconSize: 12,
                    helpText: l(msg.isStarred ? "sprint.action.unstar" : "sprint.action.star"),
                    accessibilityLabelText: l(msg.isStarred ? "sprint.action.unstar" : "sprint.action.star")
                ) { Task { await handleToggleStar() } }
            }
        }
    }

    @ViewBuilder
    private func cardBadgesRow(msg: MessageSummary, isVip: Bool) -> some View {
        let hasAnyBadge = isVip || msg.needsReply || !msg.isRead || msg.hasAttachments || (msg.otpCode != nil) || msg.isStarred
        if hasAnyBadge {
            HStack(spacing: 6) {
                if isVip { badgePill(icon: "crown.fill", text: l("sprint.badge.vip"), tint: palette.accentStar, soft: palette.accentStarSoft) }
                if !msg.isRead { badgePill(icon: "circle.fill", text: l("sprint.badge.unread"), tint: palette.accentPrimary, soft: palette.accentPrimarySoft) }
                if msg.needsReply { badgePill(icon: "arrowshape.turn.up.left.fill", text: l("sprint.badge.needs_reply"), tint: palette.accentAi, soft: palette.accentAiSoft) }
                if msg.isStarred { badgePill(icon: "star.fill", text: l("sprint.badge.starred"), tint: palette.accentStar, soft: palette.accentStarSoft) }
                if msg.hasAttachments { badgePill(icon: "paperclip", text: l("sprint.badge.attachment"), tint: palette.inkSecondary, soft: palette.surfaceSubtle) }
                if let code = msg.otpCode, !code.isEmpty {
                    badgePill(icon: "key.fill", text: TriageSprintL10n.format("sprint.badge.otp", localeCode: localeCode, code), tint: palette.accentOtp, soft: palette.accentOtpSoft)
                }
                Spacer(minLength: 0)
            }
        }
    }

    private func badgePill(icon: String, text: String, tint: Color, soft: Color) -> some View {
        HStack(spacing: 4) {
            Image(systemName: icon).font(.system(size: 9.5, weight: .semibold))
            Text(text).plumeFont(PlumeTypography.timestamp).fontWeight(.medium)
        }
        .foregroundStyle(tint)
        .padding(.horizontal, 7)
        .padding(.vertical, 3)
        .background(Capsule().fill(soft))
    }

    private var deckFooterStatusRow: some View {
        HStack(spacing: PlumeMetrics.space2) {
            if let inlineFeedback {
                HStack(spacing: 5) {
                    Image(systemName: "checkmark.circle.fill").font(.system(size: 11, weight: .semibold)).foregroundStyle(palette.accentSuccess)
                    Text(inlineFeedback).plumeFont(PlumeTypography.caption).foregroundStyle(palette.inkPrimary)
                }
                .padding(.horizontal, 8)
                .padding(.vertical, 3)
                .background(Capsule().fill(palette.accentSuccessSoft))
                .transition(.opacity)
            } else if let next = session.nextMessage {
                let nextTitle = next.subject.isEmpty ? next.from.displayLabel : next.subject
                Text(TriageSprintL10n.format("sprint.up_next", localeCode: localeCode, nextTitle))
                    .plumeFont(PlumeTypography.caption)
                    .foregroundStyle(palette.inkTertiary)
                    .lineLimit(1)
            }

            Spacer(minLength: PlumeMetrics.space2)

            let remaining = session.remainingCount
            Text(remaining == 1 ? l("sprint.remaining_one") : TriageSprintL10n.format("sprint.remaining_many", localeCode: localeCode, Int64(remaining)))
                .plumeFont(PlumeTypography.timestamp)
                .foregroundStyle(palette.inkTertiary)
        }
        .frame(height: 20)
    }

    // MARK: - Bottom Action Bar

    private var actionBar: some View {
        VStack(spacing: PlumeMetrics.space2) {
            HStack(spacing: 6) {
                deckActionButton(key: "E", label: l("sprint.action.archive"), icon: "archivebox", tint: palette.accentPrimary) {
                    Task { await performDeckAction(.archive) }
                }
                deckActionButton(key: "U", label: l("sprint.action.mark_read"), icon: "envelope.open", tint: palette.inkPrimary) {
                    Task { await performDeckAction(.markRead) }
                }
                deckActionButton(key: "H", label: l("sprint.action.snooze"), icon: "clock", tint: palette.accentAi) {
                    showSnoozePicker.toggle()
                }
                .popover(isPresented: $showSnoozePicker, arrowEdge: .top) { snoozePopoverContent }

                let isStarred = session.currentMessage?.isStarred == true
                deckActionButton(key: "S", label: l(isStarred ? "sprint.action.unstar" : "sprint.action.star"), icon: isStarred ? "star.fill" : "star", tint: palette.accentStar) {
                    Task { await handleToggleStar() }
                }
                deckActionButton(key: "R", label: l("sprint.action.reply"), icon: "arrowshape.turn.up.left", tint: palette.inkPrimary) {
                    Task { await handleReplyAndExit() }
                }
                deckActionButton(key: "D", label: l("sprint.action.delete"), icon: "trash", tint: palette.accentDanger, isDestructive: true) {
                    Task { await performDeckAction(.delete) }
                }
                Spacer(minLength: 4)
                deckActionButton(key: "Space", label: l("sprint.action.skip"), icon: "forward.frame", tint: palette.inkSecondary) {
                    Task { await performDeckAction(.skip) }
                }
                deckActionButton(key: "Z", label: l("sprint.action.undo"), icon: "arrow.uturn.backward", tint: palette.inkSecondary, disabled: !session.canUndo) {
                    Task { await handleUndo() }
                }
            }
            .disabled(isApplyingAction)

            Text(l("sprint.hint.bar")).plumeFont(PlumeTypography.timestamp).foregroundStyle(palette.inkTertiary).lineLimit(1)
        }
        .padding(.horizontal, PlumeMetrics.space4)
        .padding(.vertical, PlumeMetrics.space2 + 2)
        .background(palette.surfaceCard)
    }

    private func deckActionButton(
        key: String,
        label: String,
        icon: String,
        tint: Color,
        isDestructive: Bool = false,
        disabled: Bool = false,
        action: @escaping () -> Void
    ) -> some View {
        Button(action: action) {
            HStack(spacing: 5) {
                PlumeKeycapBadge(text: key, prominent: !disabled && !isDestructive && key == "E")
                Image(systemName: icon).font(.system(size: 11, weight: .semibold))
                Text(label).plumeFont(PlumeTypography.caption).fontWeight(.medium).lineLimit(1)
            }
            .foregroundStyle(disabled ? palette.inkTertiary.opacity(0.55) : tint)
            .padding(.horizontal, 7)
            .padding(.vertical, 5)
            .background(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm).fill(isDestructive && !disabled ? palette.accentDangerSoft.opacity(0.6) : palette.surfaceSubtle))
            .overlay(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm).strokeBorder(palette.borderSubtle, lineWidth: 1))
        }
        .buttonStyle(PlumePressButtonStyle())
        .focusEffectDisabled()
        .disabled(disabled)
    }

    private var snoozePopoverContent: some View {
        VStack(alignment: .leading, spacing: PlumeMetrics.space2) {
            Text(l("sprint.snooze.title")).plumeFont(PlumeTypography.sectionHeader).foregroundStyle(palette.inkTertiary).padding(.horizontal, PlumeMetrics.space1)
            ForEach(Array(TriageSprintSnoozePreset.allCases.enumerated()), id: \.element.id) { idx, preset in
                Button {
                    showSnoozePicker = false
                    Task { await performSnooze(preset: preset) }
                } label: {
                    HStack(spacing: PlumeMetrics.space2) {
                        PlumeKeycapBadge(text: "\(idx + 1)")
                        Text(preset.localizedTitle(localeCode: localeCode)).plumeFont(PlumeTypography.callout).foregroundStyle(palette.inkPrimary)
                        Spacer(minLength: PlumeMetrics.space3)
                    }
                    .padding(.horizontal, PlumeMetrics.space2)
                    .padding(.vertical, 6)
                    .background(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm).fill(palette.surfaceSubtle))
                }
                .buttonStyle(PlumePressButtonStyle())
                .focusEffectDisabled()
            }
        }
        .padding(PlumeMetrics.space3)
        .frame(width: 230)
        .environment(\.plumePalette, palette)
    }

    // MARK: - Empty Scope & Completion Scorecard

    private var emptyScopeView: some View {
        let (titleKey, subtitleKey): (String, String) = switch session.scope {
        case .unread: ("sprint.empty.unread.title", "sprint.empty.unread.subtitle")
        case .needsReply: ("sprint.empty.needs_reply.title", "sprint.empty.needs_reply.subtitle")
        case .recent: ("sprint.empty.recent.title", "sprint.empty.recent.subtitle")
        }
        let recentExists = !TriageSprintEngine.buildQueue(messages: candidatePool, scope: .recent, vipAddresses: vipAddresses).isEmpty

        return VStack(spacing: PlumeMetrics.space4) {
            Spacer()
            ZStack {
                PlumeMetrics.roundedShape(PlumeMetrics.radiusLg).fill(palette.accentSuccessSoft).frame(width: 54, height: 54)
                Image(systemName: session.scope == .recent ? "tray" : "checkmark.seal.fill")
                    .font(.system(size: 24, weight: .semibold))
                    .foregroundStyle(session.scope == .recent ? palette.inkSecondary : palette.accentSuccess)
            }
            VStack(spacing: 6) {
                Text(l(titleKey)).plumeFont(PlumeTypography.windowTitle).foregroundStyle(palette.inkPrimary)
                Text(l(subtitleKey)).plumeFont(PlumeTypography.callout).foregroundStyle(palette.inkSecondary).multilineTextAlignment(.center).frame(maxWidth: 380)
            }
            HStack(spacing: PlumeMetrics.space2) {
                if session.scope != .recent && recentExists {
                    compactPillButton(title: l("sprint.empty.switch_recent"), isPrimary: true) { switchScope(to: .recent) }
                }
                compactPillButton(title: l("sprint.summary.done"), isPrimary: false) { dismiss() }
            }
            Spacer()
        }
        .padding(PlumeMetrics.space5)
    }

    private var completionSummaryView: some View {
        let metrics = session.summary()
        let clearedAll = !session.isFinishedEarly
        let paceString = TriageSprintEngine.formatPace(seconds: metrics.averageSecondsPerEmail)
        let durationString = TriageSprintEngine.formatDuration(seconds: metrics.elapsedSeconds, localeCode: localeCode)

        return VStack(spacing: PlumeMetrics.space4) {
            Spacer()
            ZStack {
                PlumeMetrics.roundedShape(PlumeMetrics.radiusLg).fill(palette.accentSuccessSoft).frame(width: 56, height: 56)
                Image(systemName: clearedAll ? "checkmark.seal.fill" : "flag.checkered")
                    .font(.system(size: 25, weight: .semibold))
                    .foregroundStyle(palette.accentSuccess)
            }
            VStack(spacing: 4) {
                Text(l(clearedAll ? "sprint.summary.title_cleared" : "sprint.summary.title_finished")).plumeFont(PlumeTypography.detailSubject).foregroundStyle(palette.inkPrimary)
                Text(l(clearedAll ? "sprint.summary.subtitle_cleared" : "sprint.summary.subtitle_finished")).plumeFont(PlumeTypography.callout).foregroundStyle(palette.inkSecondary)
            }
            HStack(spacing: PlumeMetrics.space3) {
                heroMetricCard(title: l("sprint.summary.stat.processed"), value: "\(metrics.processedCount)", tint: palette.accentPrimary)
                heroMetricCard(title: l("sprint.summary.stat.duration"), value: durationString, tint: palette.accentAi)
                heroMetricCard(title: l("sprint.summary.stat.pace"), value: paceString, tint: palette.accentSuccess)
            }
            .frame(maxWidth: 500)

            LazyVGrid(columns: [GridItem(.flexible()), GridItem(.flexible()), GridItem(.flexible())], spacing: PlumeMetrics.space2) {
                breakdownChip(label: l("sprint.summary.stat.archived"), count: metrics.archivedCount, icon: "archivebox")
                breakdownChip(label: l("sprint.summary.stat.marked_read"), count: metrics.markedReadCount, icon: "envelope.open")
                breakdownChip(label: l("sprint.summary.stat.snoozed"), count: metrics.snoozedCount, icon: "clock")
                breakdownChip(label: l("sprint.summary.stat.deleted"), count: metrics.deletedCount, icon: "trash")
                breakdownChip(label: l("sprint.summary.stat.starred"), count: metrics.starredCount, icon: "star.fill")
                breakdownChip(label: l("sprint.summary.stat.skipped"), count: metrics.skippedCount, icon: "forward.frame")
            }
            .frame(maxWidth: 500)

            HStack(spacing: PlumeMetrics.space3) {
                compactPillButton(title: l("sprint.summary.restart"), isPrimary: false) { restartSprint() }
                compactPillButton(title: l("sprint.summary.done"), isPrimary: true, horizontalPadding: PlumeMetrics.space5) { dismiss() }
            }
            .padding(.top, PlumeMetrics.space1)
            Spacer()
        }
        .padding(PlumeMetrics.space5)
    }

    private func heroMetricCard(title: String, value: String, tint: Color) -> some View {
        PlumeGlassCard(
            cornerRadius: PlumeMetrics.radiusMd,
            padding: EdgeInsets(top: PlumeMetrics.space3, leading: PlumeMetrics.space3, bottom: PlumeMetrics.space3, trailing: PlumeMetrics.space3),
            elevation: .card
        ) {
            VStack(spacing: 4) {
                Text(value).font(.system(size: 20, weight: .bold).monospacedDigit()).foregroundStyle(tint)
                Text(title).plumeFont(PlumeTypography.caption).foregroundStyle(palette.inkSecondary)
            }
            .frame(maxWidth: .infinity)
        }
    }

    private func breakdownChip(label: String, count: Int, icon: String) -> some View {
        HStack(spacing: 6) {
            Image(systemName: icon).font(.system(size: 11, weight: .medium)).foregroundStyle(palette.inkTertiary)
            Text(label).plumeFont(PlumeTypography.caption).foregroundStyle(palette.inkSecondary).lineLimit(1)
            Spacer(minLength: 4)
            Text("\(count)").plumeFont(PlumeTypography.badgeCount).foregroundStyle(palette.inkPrimary)
        }
        .padding(.horizontal, PlumeMetrics.space3)
        .padding(.vertical, 7)
        .background(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm).fill(palette.surfaceSubtle))
    }

    private func compactPillButton(
        title: String,
        isPrimary: Bool,
        verticalPadding: CGFloat = 8,
        horizontalPadding: CGFloat = PlumeMetrics.space4,
        action: @escaping () -> Void
    ) -> some View {
        Button(action: action) {
            Text(title)
                .plumeFont(verticalPadding <= 6 ? PlumeTypography.caption : PlumeTypography.callout)
                .fontWeight(isPrimary ? .semibold : .medium)
                .foregroundStyle(isPrimary ? palette.inkOnAccent : palette.inkPrimary)
                .padding(.horizontal, horizontalPadding)
                .padding(.vertical, verticalPadding)
                .background(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm + 2).fill(isPrimary ? palette.accentPrimary : palette.surfaceSubtle))
                .overlay(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm + 2).strokeBorder(isPrimary ? .clear : palette.borderSubtle, lineWidth: 1))
        }
        .buttonStyle(PlumePressButtonStyle())
        .focusEffectDisabled()
    }

    // MARK: - Actions & Data Loading

    private func l(_ key: String) -> String { TriageSprintL10n.string(key, localeCode: localeCode) }

    private func switchScope(to scope: TriageSprintScope) {
        showSnoozePicker = false
        inlineFeedback = nil
        PlumeMotion.perform(PlumeMotion.snappy, reduceMotion: reduceMotion) {
            session = TriageSprintSession(messages: candidatePool, scope: scope, vipAddresses: vipAddresses)
        }
    }

    private func restartSprint() {
        showSnoozePicker = false
        inlineFeedback = nil
        let refreshedPool = Self.mergeCandidateMessages(primary: store.messages, secondary: candidatePool + store.recentUnreadMessages)
        candidatePool = refreshedPool
        PlumeMotion.perform(PlumeMotion.snappy, reduceMotion: reduceMotion) {
            session = TriageSprintSession(messages: refreshedPool, scope: session.scope, vipAddresses: vipAddresses)
        }
    }

    private func showFeedback(_ message: String) {
        feedbackTask?.cancel()
        inlineFeedback = message
        feedbackTask = Task {
            try? await Task.sleep(for: .seconds(1.5))
            guard !Task.isCancelled else { return }
            inlineFeedback = nil
        }
    }

    private func performDeckAction(_ action: TriageSprintAction) async {
        guard !isApplyingAction, let current = session.currentMessage else { return }
        showSnoozePicker = false
        isApplyingAction = true
        defer { isApplyingAction = false }

        switch action {
        case .archive:
            guard await store.archiveMessage(current) else { return }
        case .delete:
            await store.deleteMessage(current)
        case .markRead:
            if !current.isRead {
                guard await store.setMessagesRead([current], isRead: true) else { return }
            }
        case .snooze:
            await store.snoozeMessage(current, hours: 1)
        case .skip:
            break
        }

        PlumeMotion.perform(PlumeMotion.snappy, reduceMotion: reduceMotion) {
            _ = session.apply(action: action)
        }
    }

    private func performSnooze(preset: TriageSprintSnoozePreset) async {
        guard !isApplyingAction, let current = session.currentMessage else { return }
        isApplyingAction = true
        defer { isApplyingAction = false }
        await store.snoozeMessage(current, until: preset.targetDate())
        PlumeMotion.perform(PlumeMotion.snappy, reduceMotion: reduceMotion) {
            _ = session.apply(action: .snooze)
        }
    }

    private func handleToggleStar() async {
        guard !isApplyingAction, let current = session.currentMessage else { return }
        isApplyingAction = true
        defer { isApplyingAction = false }
        guard await store.toggleStar(current) else { return }
        if let updated = session.toggleStarOnCurrent() {
            showFeedback(l(updated.isStarred ? "sprint.feedback.starred" : "sprint.feedback.unstarred"))
        }
    }

    private func handleUndo() async {
        guard !isApplyingAction, session.canUndo else { return }
        showSnoozePicker = false
        isApplyingAction = true
        defer { isApplyingAction = false }

        guard let undone = session.undo() else { return }
        switch undone.action {
        case .archive, .delete, .markRead:
            if store.canUndoTriage {
                await store.performTriageUndo()
            }
        case .snooze:
            await store.unsnoozeMessage(undone.message)
        case .skip:
            break
        }
        showFeedback(l("sprint.feedback.undone"))
    }

    private func handleReplyAndExit() async {
        guard !isApplyingAction, let current = session.currentMessage else { return }
        showSnoozePicker = false
        isApplyingAction = true
        defer { isApplyingAction = false }

        var detail = cachedDetailById[current.id]
        if detail == nil {
            detail = try? await store.client.readMessage(id: current.id, allowRemote: false)
        }
        if let detail {
            store.prepareReply(detail: detail, replyAll: false)
            dismiss()
            openWindow(id: "compose")
        } else {
            store.openMessageInInbox(id: current.id)
            dismiss()
        }
    }

    private func loadExpandedCandidatePool() async {
        guard !isLoadingPool else { return }
        isLoadingPool = true
        defer { isLoadingPool = false }

        async let inboxFetch = try? store.client.listMessages(smartFolder: .unifiedInbox, unreadOnly: false, categoryFilter: nil, limit: 80)
        async let replyFetch = try? store.client.listMessages(smartFolder: .needsReply, unreadOnly: false, categoryFilter: nil, limit: 40)

        let merged = Self.mergeCandidateMessages(
            primary: (await inboxFetch ?? []) + (await replyFetch ?? []),
            secondary: store.messages + store.recentUnreadMessages
        )
        guard !merged.isEmpty else { return }
        candidatePool = merged

        if session.processedCount == 0 && session.skippedCount == 0 && session.undoStack.isEmpty {
            let vip = vipAddresses
            let scope = TriageSprintEngine.recommendedInitialScope(messages: merged, vipAddresses: vip)
            session = TriageSprintSession(messages: merged, scope: scope, vipAddresses: vip)
        }
    }

    private func loadPreviewDetailIfNeeded(for msg: MessageSummary) async {
        if previewBodyById[msg.id] != nil { return }
        guard let detail = try? await store.client.readMessage(id: msg.id, allowRemote: false) else { return }
        cachedDetailById[msg.id] = detail
        previewBodyById[msg.id] = TriageSprintEngine.sanitizedPreviewBody(textBody: detail.textBody, snippet: msg.snippet)
    }

    // MARK: - Scoped Keyboard Monitor

    private func installKeyMonitor() {
        guard keyMonitor == nil else { return }
        keyMonitor = NSEvent.addLocalMonitorForEvents(matching: .keyDown) { event in
            guard let keyWindow = NSApp.keyWindow, keyWindow.sheetParent != nil else { return event }
            if let responder = keyWindow.firstResponder, responder is NSText || responder is NSTextView || responder is NSTextField { return event }
            guard event.modifierFlags.intersection([.command, .control, .option]).isEmpty else { return event }

            if event.keyCode == 53 {
                if showSnoozePicker { showSnoozePicker = false } else { dismiss() }
                return nil
            }
            if showSnoozePicker {
                if let ch = event.charactersIgnoringModifiers, let idx = Int(ch), (1...TriageSprintSnoozePreset.allCases.count).contains(idx) {
                    showSnoozePicker = false
                    Task { await performSnooze(preset: TriageSprintSnoozePreset.allCases[idx - 1]) }
                    return nil
                }
                return event
            }
            guard !session.isComplete, !session.queue.isEmpty else { return event }
            if event.keyCode == 124 || event.keyCode == 49 {
                Task { await performDeckAction(.skip) }
                return nil
            }
            switch event.charactersIgnoringModifiers?.lowercased() {
            case "e": Task { await performDeckAction(.archive) }; return nil
            case "d": Task { await performDeckAction(.delete) }; return nil
            case "u": Task { await performDeckAction(.markRead) }; return nil
            case "s": Task { await handleToggleStar() }; return nil
            case "h": showSnoozePicker.toggle(); return nil
            case "r": Task { await handleReplyAndExit() }; return nil
            case "z": Task { await handleUndo() }; return nil
            default: return event
            }
        }
    }

    private func removeKeyMonitor() {
        if let monitor = keyMonitor {
            NSEvent.removeMonitor(monitor)
            keyMonitor = nil
        }
    }

    private static func vipAddressSet(from store: AppStore) -> Set<String> {
        Set(
            store.senderPreferences
                .filter { $0.isVip == true }
                .map { $0.senderAddr.trimmingCharacters(in: .whitespacesAndNewlines).lowercased() }
                .filter { !$0.isEmpty }
        )
    }

    private static func mergeCandidateMessages(primary: [MessageSummary], secondary: [MessageSummary]) -> [MessageSummary] {
        var seen = Set<String>()
        var result: [MessageSummary] = []
        for msg in primary + secondary where seen.insert(msg.id).inserted {
            result.append(msg)
        }
        return result
    }
}
