import PlumeModels
import PlumeAppCore
import PlumeProductivityKit
import PlumeTriageKit
import PlumeTriageUI
import SwiftUI

/// Atelier Follow-Up Radar triage bar shown at the top of `--view follow_up`.
/// Provides urgency filter pills with live counts, urgency-first sort toggle,
/// and one-click polite nudge, `+2d` / `+1w` extend, and resolve actions.
struct FollowUpRadarBarView: View {
    let summary: FollowUpRadarSummary
    @Binding var filter: FollowUpRadarFilter
    @Binding var sort: FollowUpRadarSort
    let selectedMessage: MessageSummary?
    let localeCode: String
    let onNudge: (MessageSummary, FollowUpNudgeTone) -> Void
    let onExtendDays: (MessageSummary, Int) -> Void
    let onDone: (MessageSummary) -> Void
    var store: AppStore? = nil
    var senderHintProvider: ((MessageSummary) -> FollowUpSenderHint?)? = nil
    var onOpenAiComposeDraft: ((MessageSummary, String, String, TranslationTargetLanguage?) -> Void)? = nil

    @Environment(\.plumePalette) private var palette
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Namespace private var filterNamespace
    @State private var hoveredFilter: FollowUpRadarFilter? = nil

    var body: some View {
        let cardShape = PlumeMetrics.roundedShape(PlumeMetrics.radiusSm + 2)

        VStack(alignment: .leading, spacing: 7) {
            filterSegmentedBar
            actionAndSortRow
        }
        .padding(.horizontal, 8)
        .padding(.vertical, 8)
        .background(cardShape.fill(palette.surfaceCard))
        .overlay(
            cardShape.strokeBorder(
                palette.increasedContrast ? palette.borderStrong : palette.borderSubtle,
                lineWidth: 1
            )
        )
        .padding(.horizontal, PlumeMetrics.space2)
        .padding(.top, PlumeMetrics.space2)
        .padding(.bottom, 2)
    }

    // MARK: - Urgency Filter Segmented Pills

    private var filterSegmentedBar: some View {
        ViewThatFits(in: .horizontal) {
            HStack(spacing: 2) {
                ForEach(FollowUpRadarFilter.allCases) { item in
                    filterPillButton(for: item, animateSelection: true)
                }
            }

            // 极窄列或大计数下全部筛选仍在视野内，无需水平滚动。
            VStack(spacing: 2) {
                ForEach(FollowUpRadarPresentation.filterRows, id: \.self) { row in
                    HStack(spacing: 2) {
                        ForEach(row) { item in
                            filterPillButton(for: item, animateSelection: false)
                        }
                    }
                }
            }
        }
        .padding(2.5)
        .background(PlumeMetrics.roundedShape(13).fill(palette.surfaceSubtle))
        .overlay(
            PlumeMetrics.roundedShape(13).strokeBorder(
                palette.increasedContrast ? palette.borderStrong : palette.borderSubtle,
                lineWidth: 1
            )
        )
        .animation(
            PlumeMotion.adaptive(PlumeMotion.snappy, reduceMotion: reduceMotion),
            value: filter
        )
    }

    private func filterPillButton(for item: FollowUpRadarFilter, animateSelection: Bool) -> some View {
        let isActive = filter == item
        let isHovered = hoveredFilter == item
        let count = summary.count(for: item)
        let tint = filterAccent(for: item, count: count)

        return Button {
            PlumeMotion.perform(PlumeMotion.snappy, reduceMotion: reduceMotion) {
                filter = item
            }
        } label: {
            HStack(spacing: 2.5) {
                Text(item.localizedTitle(localeCode: localeCode))
                    .font(.system(size: 10.5, weight: isActive ? .semibold : .medium))
                    .foregroundStyle(
                        isActive
                            ? palette.inkPrimary
                            : (isHovered ? palette.inkPrimary : palette.inkSecondary)
                    )
                    .lineLimit(1)
                    .fixedSize(horizontal: true, vertical: false)

                if count > 0 || item == .all {
                    Text(count > 99 ? "99+" : "\(count)")
                        .font(.system(size: 9, weight: .semibold, design: .rounded))
                        .monospacedDigit()
                        .foregroundStyle(isActive || (item == .overdue && count > 0) ? tint : palette.inkTertiary)
                        .padding(.horizontal, 3.5)
                        .padding(.vertical, 0.5)
                        .background {
                            if isActive || (item == .overdue && count > 0) {
                                Capsule().fill(tint.opacity(palette.isDark ? 0.18 : 0.12))
                            }
                        }
                        .fixedSize(horizontal: true, vertical: false)
                }
            }
            .padding(.horizontal, 4.5)
            .padding(.vertical, 2)
            .frame(maxWidth: .infinity, minHeight: 22)
            .background {
                if isActive {
                    let activePill = Capsule()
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
                    if animateSelection {
                        activePill.matchedGeometryEffect(id: "followUpFilterPill", in: filterNamespace)
                    } else {
                        activePill
                    }
                } else if isHovered {
                    Capsule().fill(palette.surfaceHover)
                }
            }
            .contentShape(Capsule())
        }
        .buttonStyle(PlumePressButtonStyle())
        .focusEffectDisabled()
        .onHover { hovering in
            hoveredFilter = hovering ? item : (hoveredFilter == item ? nil : hoveredFilter)
        }
        .accessibilityLabel(item.localizedTitle(localeCode: localeCode))
        .accessibilityValue(Text("\(count)"))
        .accessibilityAddTraits(isActive ? .isSelected : [])
    }

    // MARK: - Selected Actions & Sort Toggle Row

    @ViewBuilder
    private var actionAndSortRow: some View {
        if let msg = selectedMessage, let followUpTs = msg.followUpAtTs {
            let urgency = FollowUpRadarEngine.classify(followUpAtTs: followUpTs)
            let color = urgencyAccent(for: urgency)
            let fill = urgencySoftFill(for: urgency)
            let label = FollowUpRadarEngine.relativeUrgencyLabel(
                followUpAtTs: followUpTs,
                localeCode: localeCode
            )

            let deadline = FollowUpRadarPresentation.deadlineLabel(timestamp: followUpTs, localeCode: localeCode)
            ViewThatFits(in: .horizontal) {
                HStack(spacing: 5) {
                    urgencyBadge(label, color: color, fill: fill).help(deadline)
                    Spacer(minLength: 2)
                    followUpActions(for: msg)
                    sortToggleButton(compact: true)
                }

                VStack(alignment: .leading, spacing: 5) {
                    HStack(spacing: 5) {
                        urgencyBadge(label, color: color, fill: fill)
                        Text(deadline)
                            .font(.system(size: 10, weight: .medium))
                            .foregroundStyle(palette.inkSecondary)
                            .lineLimit(1)
                            .help(deadline)
                        Spacer(minLength: 1)
                        sortToggleButton(compact: true)
                    }
                    PlumeFlowLayout(horizontalSpacing: 5, verticalSpacing: 4) {
                        followUpActions(for: msg)
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            }
        } else if summary.count(for: filter) > 0 {
            HStack(spacing: 6) {
                ViewThatFits(in: .horizontal) {
                    Text(FollowUpRadarL10n.string("followup.radar.select_hint", localeCode: localeCode))
                        .plumeFont(PlumeTypography.timestamp)
                        .foregroundStyle(palette.inkSecondary)
                        .fixedSize()
                    PlumeKeycapBadge(text: FollowUpRadarL10n.string("followup.radar.shortcut.nav_badge", localeCode: localeCode))
                }
                .help(FollowUpRadarL10n.string("followup.radar.shortcut.nav_help", localeCode: localeCode))
                Spacer(minLength: 4)
                sortToggleButton(compact: false)
            }
        }
    }

    private func urgencyBadge(_ text: String, color: Color, fill: Color) -> some View {
        HStack(spacing: 3.5) {
            Circle().fill(color).frame(width: 5.5, height: 5.5)
            Text(text)
                .font(.system(size: 10.5, weight: .semibold))
                .lineLimit(1)
                .fixedSize(horizontal: true, vertical: false)
        }
        .foregroundStyle(color)
        .padding(.horizontal, 7)
        .padding(.vertical, 3.5)
        .background(Capsule().fill(fill))
    }

    @ViewBuilder
    private func followUpActions(for msg: MessageSummary) -> some View {
        nudgeSplitPill(for: msg)
        if let store {
            FollowUpAiChaseTriggerView(
                store: store,
                message: msg,
                senderHint: senderHintProvider?(msg),
                onOpenComposeDraft: { subject, body, targetLang in
                    onOpenAiComposeDraft?(msg, subject, body, targetLang)
                },
                onFallbackNudge: {
                    onNudge(msg, .gentle)
                },
                onExtendDays: { days in
                    onExtendDays(msg, days)
                },
                onDone: {
                    onDone(msg)
                }
            )
        }
        ForEach(FollowUpRadarPresentation.extensionDays, id: \.self) { days in
            let key = days == 7 ? "followup.radar.action.extend_1w" : "followup.radar.action.extend_2d"
            compactActionPill(
                title: FollowUpRadarL10n.string(key, localeCode: localeCode),
                help: FollowUpRadarL10n.string(key + "_full", localeCode: localeCode),
                foreground: palette.inkPrimary, background: palette.surfaceSubtle,
                border: palette.borderSubtle
            ) { onExtendDays(msg, days) }
        }
        doneAction(for: msg)
    }

    private func doneAction(for msg: MessageSummary) -> some View {
        compactActionPill(
            title: FollowUpRadarL10n.string("followup.radar.action.done", localeCode: localeCode),
            help: FollowUpRadarL10n.string("followup.radar.action.done_help", localeCode: localeCode),
            foreground: palette.accentSuccess, background: palette.accentSuccessSoft,
            border: palette.accentSuccess.opacity(palette.isDark ? 0.34 : 0.24)
        ) { onDone(msg) }
    }

    private func nudgeSplitPill(for msg: MessageSummary) -> some View {
        HStack(spacing: 0) {
            Button {
                onNudge(msg, .gentle)
            } label: {
                HStack(spacing: 4) {
                    Image(systemName: "paperplane.fill")
                        .font(.system(size: 9.5, weight: .semibold))
                    Text(FollowUpRadarL10n.string("followup.radar.action.nudge", localeCode: localeCode))
                        .font(.system(size: 10.5, weight: .semibold))
                        .lineLimit(1)
                }
                .foregroundStyle(palette.accentPrimary)
                .padding(.leading, 7.5)
                .padding(.trailing, 5)
                .padding(.vertical, 3.5)
                .contentShape(Rectangle())
            }
            .buttonStyle(PlumePressButtonStyle())
            .focusEffectDisabled()
            .help(FollowUpRadarL10n.string("followup.radar.action.nudge_help", localeCode: localeCode))

            Rectangle()
                .fill(palette.accentPrimary.opacity(palette.isDark ? 0.32 : 0.22))
                .frame(width: 1, height: 12)

            Menu {
                ForEach(FollowUpNudgeTone.allCases) { tone in
                    Button(tone.localizedTitle(localeCode: localeCode)) {
                        onNudge(msg, tone)
                    }
                }
            } label: {
                Image(systemName: "chevron.down")
                    .font(.system(size: 8.5, weight: .semibold))
                    .foregroundStyle(palette.accentPrimary)
                    .padding(.horizontal, 5.5)
                    .padding(.vertical, 5)
                    .contentShape(Rectangle())
            }
            .menuStyle(.borderlessButton)
            .menuIndicator(.hidden)
            .focusEffectDisabled()
            .fixedSize()
        }
        .background(Capsule().fill(palette.accentPrimarySoft))
        .overlay(
            Capsule().strokeBorder(
                palette.accentPrimary.opacity(palette.isDark ? 0.36 : 0.24),
                lineWidth: 1
            )
        )
        .fixedSize(horizontal: true, vertical: false)
    }

    private func compactActionPill(
        title: String,
        help: String,
        foreground: Color,
        background: Color,
        border: Color,
        action: @escaping () -> Void
    ) -> some View {
        Button(action: action) {
            Text(title)
                .font(.system(size: 10.5, weight: .semibold))
                .foregroundStyle(foreground)
                .lineLimit(1)
                .padding(.horizontal, 6.5)
                .padding(.vertical, 3.5)
                .background(Capsule().fill(background))
                .overlay(Capsule().strokeBorder(border, lineWidth: 1))
        }
        .buttonStyle(PlumePressButtonStyle())
        .focusEffectDisabled()
        .fixedSize(horizontal: true, vertical: false)
        .help(help)
        .accessibilityLabel(help)
    }

    private func sortToggleButton(compact: Bool) -> some View {
        let isUrgent = sort == .mostUrgent
        let title = sort.localizedTitle(localeCode: localeCode)
        return Button {
            PlumeMotion.perform(PlumeMotion.snappy, reduceMotion: reduceMotion) {
                sort = isUrgent ? .newest : .mostUrgent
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
            .foregroundStyle(isUrgent ? palette.accentPrimary : palette.inkSecondary)
            .padding(.horizontal, compact ? 6.5 : 8)
            .padding(.vertical, 3.5)
            .background(Capsule().fill(isUrgent ? palette.accentPrimarySoft : palette.surfaceSubtle))
            .overlay(
                Capsule().strokeBorder(
                    isUrgent ? palette.accentPrimary.opacity(palette.isDark ? 0.34 : 0.22) : palette.borderSubtle,
                    lineWidth: 1
                )
            )
        }
        .buttonStyle(PlumePressButtonStyle())
        .focusEffectDisabled()
        .fixedSize(horizontal: true, vertical: false)
        .help("\(FollowUpRadarL10n.string("followup.radar.sort.tooltip", localeCode: localeCode)): \(title)")
        .accessibilityLabel("\(FollowUpRadarL10n.string("followup.radar.sort.tooltip", localeCode: localeCode)): \(title)")
    }

    private func filterAccent(for filter: FollowUpRadarFilter, count: Int) -> Color {
        switch filter {
        case .all: palette.inkPrimary
        case .overdue: count > 0 ? palette.accentDanger : palette.inkSecondary
        case .dueToday: palette.accentWarning
        case .upcoming: palette.accentPrimary
        }
    }

    private func urgencyAccent(for urgency: FollowUpUrgency) -> Color {
        switch urgency {
        case .overdue: palette.accentDanger
        case .dueToday: palette.accentWarning
        case .upcoming: palette.accentPrimary
        }
    }

    private func urgencySoftFill(for urgency: FollowUpUrgency) -> Color {
        switch urgency {
        case .overdue: palette.accentDangerSoft
        case .dueToday: palette.accentWarningSoft
        case .upcoming: palette.accentPrimarySoft
        }
    }
}

// MARK: - MessageListView Follow-Up Radar Wiring

extension MessageListView {
    var followUpRadarBar: some View {
        FollowUpRadarBarView(
            summary: FollowUpRadarEngine.summarize(store.messages),
            filter: $followUpFilter,
            sort: $followUpSort,
            selectedMessage: store.selectedMessages.first(where: { $0.followUpAtTs != nil }),
            localeCode: store.effectiveLocaleCode,
            onNudge: { msg, tone in
                nudgeFollowUp(msg, tone: tone)
            },
            onExtendDays: { msg, days in
                extendFollowUp(msg, addDays: days)
            },
            onDone: { msg in
                Task { await store.dismissFollowUp(msg) }
            },
            store: store,
            senderHintProvider: { msg in
                followUpSenderHint(for: msg)
            },
            onOpenAiComposeDraft: { msg, subject, body, targetLang in
                openAiChaseCompose(msg, subject: subject, body: body, targetLanguage: targetLang)
            }
        )
        .task(id: followUpAutoSelectKey) {
            ensurePreferredFollowUpSelectionIfNeeded()
        }
    }

    private var followUpAutoSelectKey: String {
        let ids = store.messages.map(\.id).joined(separator: ",")
        return "\(isFollowUpView):\(ids)"
    }

    private func ensurePreferredFollowUpSelectionIfNeeded() {
        guard isFollowUpView, !hasChangedFollowUpFilter, !isApplyingLocalFilterSelection, followUpFilter == .all,
              store.selectedMessageId == nil, store.selectedMessageIds.isEmpty,
              let preferred = FollowUpRadarEngine.preferredInitialSelection(in: displayedMessages)
        else { return }
        store.selectSingleMessage(preferred.id)
    }

    func nudgeFollowUp(_ msg: MessageSummary, tone: FollowUpNudgeTone) {
        store.cancelActiveDraftStream()
        let ownAddresses = Set(
            store.accounts.map { $0.email.address.trimmingCharacters(in: .whitespacesAndNewlines).lowercased() }
        )
        let draft = FollowUpRadarEngine.buildNudgeDraft(
            for: msg,
            tone: tone,
            localeCode: store.effectiveLocaleCode,
            ownAddresses: ownAddresses
        )
        let accountId = store.accounts.contains(where: { $0.id == msg.accountId })
            ? msg.accountId
            : store.preferredAccountId
        let bodyWithSignature = ComposeSignatureHelper.applyInitialSignature(
            body: draft.body,
            signature: store.signatureForAccount(id: accountId)
        )
        store.composeState = ComposeDraftState(
            accountId: accountId,
            to: draft.recipientAddress,
            cc: "",
            bcc: "",
            subject: draft.subject,
            body: bodyWithSignature,
            inReplyTo: draft.inReplyTo,
            references: draft.inReplyTo.map { [$0] } ?? []
        )
        store.lastComposeError = nil
        openWindow(id: "compose")
    }

    func extendFollowUp(_ msg: MessageSummary, addDays: Int) {
        let nextTs = FollowUpRadarEngine.extendedFollowUpTimestamp(addDays: addDays)
        let targetDate = Date(timeIntervalSince1970: TimeInterval(nextTs))
        Task { await store.setFollowUp(msg, until: targetDate) }
    }

    private func followUpSenderHint(for msg: MessageSummary) -> FollowUpSenderHint? {
        let ownAddresses = Set(
            store.accounts.map { $0.email.address.trimmingCharacters(in: .whitespacesAndNewlines).lowercased() }
        )
        let recipient = FollowUpAiChaseEngine.resolveRecipient(for: msg, ownAddresses: ownAddresses)
        let profileStore = SenderLanguageProfileStore.shared
        guard profileStore.hasCustomProfile(for: recipient.address) else { return nil }
        let profile = profileStore.profile(for: recipient.address)
        let toneLabel = profile.translationTone == .inherit
            ? nil
            : profile.translationTone.localizedTitle(localeCode: store.effectiveLocaleCode)
        return FollowUpSenderHint(
            preferredReplyLanguage: profile.preferredReplyLanguage,
            toneLabel: toneLabel,
            culturalNote: profile.culturalEtiquetteNote
        )
    }

    func openAiChaseCompose(
        _ msg: MessageSummary,
        subject: String,
        body: String,
        targetLanguage: TranslationTargetLanguage?
    ) {
        store.cancelActiveDraftStream()
        let ownAddresses = Set(
            store.accounts.map { $0.email.address.trimmingCharacters(in: .whitespacesAndNewlines).lowercased() }
        )
        let recipient = FollowUpAiChaseEngine.resolveRecipient(for: msg, ownAddresses: ownAddresses)
        let accountId = store.accounts.contains(where: { $0.id == msg.accountId })
            ? msg.accountId
            : store.preferredAccountId
        let bodyWithSignature = ComposeSignatureHelper.applyInitialSignature(
            body: body,
            signature: store.signatureForAccount(id: accountId, context: .reply)
        )
        store.composeState = ComposeDraftState(
            accountId: accountId,
            to: recipient.address,
            cc: "",
            bcc: "",
            subject: subject,
            body: bodyWithSignature,
            inReplyTo: msg.messageIdHeader,
            references: msg.messageIdHeader.map { [$0] } ?? [],
            suggestedTranslateLanguage: targetLanguage
        )
        store.lastComposeError = nil
        openWindow(id: "compose")
    }
}
