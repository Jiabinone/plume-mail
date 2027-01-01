import PlumeAppCore
import PlumeModels
import PlumePrivacyKit
import PlumeProductivityUI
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
                detailActionReadingTools(detail, inlineTool: false)
                detailActionViewControls(
                    detail, showingHtmlBody: showingHtmlBody, effectiveForceLightPaper: effectiveForceLightPaper,
                    autoRecommendedLightPaper: autoRecommendedLightPaper, hasHiddenStructuredCards: hasHiddenStructuredCards,
                    showPaperToggleLabel: false
                )
                moreReaderActionsButton(detail, expanded: moreActionsExpanded)
            }

            if moreActionsExpanded.wrappedValue {
                HStack(spacing: 2) {
                    detailActionReminders(detail)
                    detailActionOrganization(detail)
                    detailActionSharing(detail)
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

    @ViewBuilder
    func detailActionReminders(_ detail: MessageDetail) -> some View {
        if !isDraftDetail(detail) {
            PlumeIconButton(
                systemImage: detail.summary.snoozeUntilTs != nil ? "clock.fill" : "clock",
                isActive: detail.summary.snoozeUntilTs != nil,
                activeTint: palette.accentAi,
                helpText: store.l("action.snooze_help"),
                accessibilityLabelText: store.l("action.snooze")
            ) {
                showFollowUpPopover = false
                showCustomSnoozePicker = false
                showSnoozePopover = false
                PlumeMotion.perform(PlumeMotion.keyboard) {
                    SmartSnoozeController.shared.open(for: [detail.summary])
                }
            }
            .popover(isPresented: $showSnoozePopover, arrowEdge: .bottom) {
                snoozePickerPopover(detail)
            }

            PlumeIconButton(
                systemImage: detail.summary.followUpAtTs != nil ? "bell.badge.fill" : "bell",
                isActive: detail.summary.followUpAtTs != nil,
                activeTint: palette.accentWarning,
                helpText: store.l("action.follow_up"),
                accessibilityLabelText: store.l("action.follow_up")
            ) {
                showSnoozePopover = false
                showCustomFollowUpPicker = false
                customFollowUpDate = detail.summary.followUpAtTs.map { Date(timeIntervalSince1970: TimeInterval($0)) } ?? Date().addingTimeInterval(3600 * 24 * 3)
                showFollowUpPopover.toggle()
            }
            .popover(isPresented: $showFollowUpPopover, arrowEdge: .bottom) {
                followUpPickerPopover(detail)
            }
        }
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

    @ViewBuilder
    func detailActionOrganization(_ detail: MessageDetail) -> some View {
        PlumeIconButton(
            systemImage: detail.summary.isPinned ? "pin.fill" : "pin",
            isActive: detail.summary.isPinned,
            activeTint: palette.accentPrimary,
            helpText: store.l(detail.summary.isPinned ? "action.unpin" : "action.pin")
        ) {
            Task { await store.togglePin(detail.summary) }
        }

        if !isDraftDetail(detail) {
            PlumeIconButton(
                systemImage: detail.summary.needsReply
                    ? "arrowshape.turn.up.left.circle.fill"
                    : "arrowshape.turn.up.left.circle",
                isActive: detail.summary.needsReply,
                activeTint: palette.accentPrimary,
                helpText: store.l(
                    detail.summary.needsReply ? "action.clear_needs_reply" : "action.mark_needs_reply"
                )
            ) {
                Task { await store.toggleNeedsReply(detail.summary) }
            }

            PlumeIconButton(
                systemImage: detail.summary.isMuted ? "bell.slash.fill" : "bell.slash",
                isActive: detail.summary.isMuted,
                activeTint: palette.accentWarning,
                helpText: store.l(detail.summary.isMuted ? "action.unmute_thread" : "action.mute_thread"),
                accessibilityLabelText: store.l(detail.summary.isMuted ? "action.unmute_thread" : "action.mute_thread")
            ) {
                Task { await store.toggleThreadMute(for: detail.summary) }
            }

            TriageToolbarMenuButton(
                currentCategory: detail.summary.category,
                isClassifying: store.isClassifyingMessage,
                localeCode: store.effectiveLocaleCode,
                helpText: store.l("triage.menu.help"),
                sectionTitle: store.l("triage.menu.section_move"),
                aiReclassifyTitle: store.l(
                    store.isClassifyingMessage ? "triage.action.ai_classifying" : "triage.action.ai_reclassify"
                ),
                onSelectCategory: { category in
                    Task {
                        await store.setMessageCategory(
                            messageId: detail.summary.id,
                            category: category,
                            applyToSender: true
                        )
                    }
                },
                onAiReclassify: {
                    Task { await store.runAiClassify(messageId: detail.summary.id) }
                },
                createRuleForSenderTitle: store.l("rules.detail.create_for_sender"),
                onCreateRuleForSender: {
                    store.openRuleCreatorForSender(
                        address: detail.summary.from.address,
                        name: detail.summary.from.name,
                        accountId: detail.summary.accountId
                    )
                    openSettings()
                }
            )
        }

        PlumeIconButton(
            systemImage: detail.summary.labels.isEmpty ? "tag" : "tag.fill",
            isActive: !detail.summary.labels.isEmpty,
            activeTint: palette.accentPrimary,
            helpText: store.l("labels.manage")
        ) {
            showSnoozePopover = false
            showFollowUpPopover = false
            showLabelPicker.toggle()
        }
        .popover(isPresented: $showLabelPicker, arrowEdge: .bottom) {
            LabelPickerPopover(
                store: store,
                messageIds: [detail.summary.id],
                currentLabelIds: Set(detail.summary.labels.map(\.id)),
                isBulkMode: false,
                onDismiss: { showLabelPicker = false }
            )
        }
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

    @ViewBuilder
    func detailActionReadingTools(_ detail: MessageDetail, inlineTool: Bool) -> some View {
        if visibleReaderTool == .translation {
            if inlineTool { expandedReaderTool(.translation, detail: detail) }
        } else {
            PlumeIconButton(
                systemImage: "translate",
                isActive: store.showTranslationBar,
                activeTint: palette.accentPrimary,
                helpText: store.l("translation.button_help")
            ) {
                if store.showTranslationBar {
                    PlumeMotion.perform(PlumeMotion.snappy, reduceMotion: reduceMotion) {
                        expandedTopCapsule = .translation
                    }
                } else {
                    PlumeMotion.perform(PlumeMotion.snappy, reduceMotion: reduceMotion) {
                        expandedTopCapsule = .translation
                    }
                    Task { await store.requestTranslation(for: detail) }
                }
            }
        }

        if visibleReaderTool == .ai {
            if inlineTool { expandedReaderTool(.ai, detail: detail) }
        } else {
            PlumeIconButton(
                systemImage: "sparkles",
                isActive: shouldShowAiResultCard || store.aiLoading,
                activeTint: palette.accentAi,
                helpText: store.l("ai.button_help")
            ) {
                PlumeMotion.perform(PlumeMotion.snappy, reduceMotion: reduceMotion) {
                    expandedTopCapsule = .ai
                }
            }
        }
    }

    @ViewBuilder
    func detailActionViewControls(
        _ detail: MessageDetail,
        showingHtmlBody: Bool,
        effectiveForceLightPaper: Bool,
        autoRecommendedLightPaper: Bool,
        hasHiddenStructuredCards: Bool,
        showPaperToggleLabel: Bool
    ) -> some View {
        if hasHiddenStructuredCards {
            PlumeIconButton(
                systemImage: "rectangle.text.magnifyingglass",
                helpText: StructuredEntityL10n.string(.actionShowCards, localeCode: store.effectiveLocaleCode),
                accessibilityLabelText: StructuredEntityL10n.string(.actionShowCards, localeCode: store.effectiveLocaleCode)
            ) {
                PlumeMotion.perform(PlumeMotion.snappy, reduceMotion: reduceMotion) {
                    structuredCardsEnabled = true
                }
                StructuredEntityPreferences.setEnabled(true)
            }
        }

        readAloudToolbarButton(detail)

        if palette.isDark && showingHtmlBody {
            let paperLabel = store.l(effectiveForceLightPaper ? "detail.html.adaptive_dark" : "detail.html.light_paper")
            PlumeIconButton(
                systemImage: effectiveForceLightPaper ? "moon.stars" : "doc.plaintext",
                label: showPaperToggleLabel ? paperLabel : nil,
                isActive: effectiveForceLightPaper,
                activeTint: palette.accentPrimary,
                iconSize: 12,
                helpText: store.l("detail.html.paper_toggle_help"),
                accessibilityLabelText: paperLabel
            ) {
                let newLightPaper = !effectiveForceLightPaper
                manualLightPaperOverride = (detail.summary.id, newLightPaper)
                let senderAddr = detail.summary.from.address
                Task {
                    await store.saveSenderLightPaperPreference(
                        for: senderAddr,
                        forceLightPaper: newLightPaper,
                        autoRecommendedLightPaper: autoRecommendedLightPaper
                    )
                }
            }
            .fixedSize()
        }
    }

    @ViewBuilder
    func detailActionSharing(_ detail: MessageDetail) -> some View {
        DeepLinkCopyMenuButton(summary: detail.summary, store: store)

        ExportToolbarMenuButton(
            helpText: store.l("export.menu"),
            printTitle: store.l("export.print"),
            printHelpText: store.l("export.print_help"),
            pdfTitle: store.l("export.pdf"),
            markdownTitle: store.l("export.markdown"),
            markdownThreadTitle: store.l("export.markdown_thread"),
            emlTitle: store.l("export.eml"),
            redactShareTitle: isDraftDetail(detail)
                ? nil
                : MessageRedactionL10n.string("redaction.menu.title", localeCode: store.effectiveLocaleCode),
            showThreadOption: store.threadMessages.count > 1,
            onPrint: {
                let labelNames = detail.summary.labels.map(\.name)
                let localeCode = store.effectiveLocaleCode
                Task {
                    do {
                        try await MessageExportService.printMessage(
                            detail: detail,
                            labels: labelNames,
                            localeCode: localeCode
                        )
                    } catch {
                        store.showActionToast(store.lf("export.toast.failed", error.localizedDescription))
                    }
                }
            },
            onExportPDF: {
                let labelNames = detail.summary.labels.map(\.name)
                let localeCode = store.effectiveLocaleCode
                runExport {
                    try await MessageExportService.exportPDF(
                        detail: detail,
                        labels: labelNames,
                        localeCode: localeCode
                    )
                }
            },
            onExportMarkdown: {
                let labelNames = detail.summary.labels.map(\.name)
                runExport {
                    try await MessageExportService.exportMarkdown(
                        detail: detail,
                        labels: labelNames,
                        includeThread: false
                    )
                }
            },
            onExportMarkdownThread: {
                let labelNames = detail.summary.labels.map(\.name)
                let threadMessages = store.threadMessages
                runExport {
                    try await MessageExportService.exportMarkdown(
                        detail: detail,
                        labels: labelNames,
                        threadMessages: threadMessages,
                        includeThread: true
                    )
                }
            },
            onExportEML: {
                runExport {
                    try await MessageExportService.exportEML(detail: detail)
                }
            },
            onRedactShare: isDraftDetail(detail)
                ? nil
                : { openRedactionStudio(for: detail) }
        )
    }
}
