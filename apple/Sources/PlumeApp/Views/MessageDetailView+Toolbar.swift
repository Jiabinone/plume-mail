import PlumeAppCore
import PlumeModels
import PlumePrivacyKit
import PlumeProductivityUI
import PlumeReaderKit
import PlumeReaderUI
import PlumeTriageUI
import SwiftUI

extension MessageDetailView {
    func compactDetailActionBar<ReplyActions: View>(
        _ detail: MessageDetail,
        showingHtmlBody: Bool,
        effectiveForceLightPaper: Bool,
        autoRecommendedLightPaper: Bool,
        hasHiddenStructuredCards: Bool,
        moreActionsExpanded: Binding<Bool>,
        @ViewBuilder replyActions: () -> ReplyActions
    ) -> some View {
        VStack(alignment: .leading, spacing: PlumeMetrics.space1) {
            HStack(spacing: 2) {
                replyActions()
                actionBarDivider
                detailActionStar(detail)
                detailActionArchiveAndDelete(detail)
                Spacer(minLength: PlumeMetrics.space1)
                detailActionReadingTools(detail, inlineTool: false, spacing: 2)
                detailActionViewControls(
                    detail, showingHtmlBody: showingHtmlBody, effectiveForceLightPaper: effectiveForceLightPaper,
                    autoRecommendedLightPaper: autoRecommendedLightPaper, hasHiddenStructuredCards: hasHiddenStructuredCards,
                    showPaperToggleLabel: false, spacing: 2
                )
                moreReaderActionsButton(detail, expanded: moreActionsExpanded)
            }

            if moreActionsExpanded.wrappedValue {
                HStack(spacing: 2) {
                    detailActionReminders(detail)
                    detailActionOrganization(detail, spacing: 2)
                    detailActionSharing(detail, spacing: 2)
                }
            }
        }
        .padding(.horizontal, PlumeMetrics.space3)
        // 极窄阅读栏沿用现有换行布局，给各组操作保留足够空间。
        .frame(minWidth: 400)
    }

    private func moreReaderActionsButton(_ detail: MessageDetail, expanded: Binding<Bool>) -> some View {
        let isExpanded = expanded.wrappedValue
        let status = ReaderToolbarStatus(
            detail.summary,
            isDraft: isDraftDetail(detail),
            isExpanded: isExpanded,
            localeCode: store.effectiveLocaleCode
        )
        return PlumeIconButton(
            systemImage: isExpanded ? "chevron.up" : "ellipsis",
            isActive: isExpanded,
            helpText: status.help,
            accessibilityLabelText: status.name
        ) {
            PlumeMotion.perform(PlumeMotion.snappy, reduceMotion: reduceMotion) {
                expanded.wrappedValue = !isExpanded
                if isExpanded {
                    showSnoozePopover = false
                    showFollowUpPopover = false
                    showLabelPicker = false
                }
            }
        }
        .overlay(alignment: .topTrailing) {
            if status.showsStatusIndicator {
                Circle()
                    .strokeBorder(palette.inkSecondary, lineWidth: 1.25)
                    .frame(width: 5, height: 5)
                    .padding(3)
                    .accessibilityHidden(true)
                    .allowsHitTesting(false)
            }
        }
        .accessibilityValue(Text(verbatim: status.value))
        .accessibilityAddTraits(isExpanded ? .isSelected : [])
        .accessibilityIdentifier("reader.toolbar.moreActions")
    }

    func detailActionReminders(_ detail: MessageDetail) -> DetailActionRemindersView {
        DetailActionRemindersView(
            store: store,
            detail: detail,
            isDraft: isDraftDetail(detail),
            showSnoozePopover: $showSnoozePopover,
            showCustomSnoozePicker: $showCustomSnoozePicker,
            customSnoozeDate: $customSnoozeDate,
            showFollowUpPopover: $showFollowUpPopover,
            showCustomFollowUpPicker: $showCustomFollowUpPicker,
            customFollowUpDate: $customFollowUpDate
        )
    }

    func detailActionStar(_ detail: MessageDetail) -> some View {
        PlumeIconButton(
            systemImage: detail.summary.isStarred ? "star.fill" : "star",
            isActive: detail.summary.isStarred,
            activeTint: palette.accentStar,
            helpText: store.l(detail.summary.isStarred ? "action.remove_star" : "action.star")
        ) {
            Task { await store.toggleStar(detail.summary) }
        }
    }

    func detailActionOrganization(_ detail: MessageDetail, spacing: CGFloat = PlumeMetrics.space1) -> DetailActionOrganizationView {
        DetailActionOrganizationView(
            store: store,
            detail: detail,
            isDraft: isDraftDetail(detail),
            spacing: spacing,
            showSnoozePopover: $showSnoozePopover,
            showFollowUpPopover: $showFollowUpPopover,
            showLabelPicker: $showLabelPicker
        )
    }

    @ViewBuilder
    func detailActionArchiveAndDelete(_ detail: MessageDetail) -> some View {
        if store.isMessageInTrash(detail.summary) || store.isMessageInArchive(detail.summary) {
            PlumeIconButton(
                systemImage: "tray.and.arrow.down",
                helpText: store.l("action.move_to_inbox")
            ) {
                Task { await store.moveToInbox(detail.summary) }
            }
        } else {
            PlumeIconButton(
                systemImage: "archivebox",
                helpText: store.l("action.archive_help")
            ) {
                Task { await store.archiveMessage(detail.summary) }
            }
        }

        PlumeIconButton(
            systemImage: "trash",
            isDestructive: true,
            helpText: "\(store.l(store.isMessageInTrash(detail.summary) ? "action.delete_permanently" : "action.delete")) (⌫ / ⌘⌫)"
        ) {
            Task { await store.deleteMessage(detail.summary) }
        }
    }

    func detailActionReadingTools(
        _ detail: MessageDetail,
        inlineTool: Bool,
        spacing: CGFloat = PlumeMetrics.space1
    ) -> DetailActionReadingToolsView {
        DetailActionReadingToolsView(
            store: store,
            detail: detail,
            visibleReaderTool: visibleReaderTool,
            shouldShowAiResultCard: shouldShowAiResultCard,
            inlineTool: inlineTool,
            spacing: spacing,
            expandedTopCapsule: $expandedTopCapsule,
            showDraftReplyPopover: $showDraftReplyPopover,
            draftReplyInstruction: $draftReplyInstruction
        )
    }

    func detailActionViewControls(
        _ detail: MessageDetail,
        showingHtmlBody: Bool,
        effectiveForceLightPaper: Bool,
        autoRecommendedLightPaper: Bool,
        hasHiddenStructuredCards: Bool,
        showPaperToggleLabel: Bool,
        spacing: CGFloat = PlumeMetrics.space1
    ) -> DetailActionViewControlsView {
        DetailActionViewControlsView(
            store: store,
            detail: detail,
            isDraft: isDraftDetail(detail),
            isDemoForReadAloud: isEffectiveDemoModeForActionTasks,
            readAloudService: readAloudService,
            showingHtmlBody: showingHtmlBody,
            effectiveForceLightPaper: effectiveForceLightPaper,
            autoRecommendedLightPaper: autoRecommendedLightPaper,
            hasHiddenStructuredCards: hasHiddenStructuredCards,
            showPaperToggleLabel: showPaperToggleLabel,
            spacing: spacing,
            structuredCardsEnabled: $structuredCardsEnabled,
            manualLightPaperOverride: $manualLightPaperOverride
        )
    }

    func detailActionSharing(_ detail: MessageDetail, spacing: CGFloat = PlumeMetrics.space1) -> DetailActionSharingView {
        DetailActionSharingView(
            store: store,
            detail: detail,
            isDraft: isDraftDetail(detail),
            spacing: spacing
        )
    }
}
