import PlumeAppCore
import PlumeModels
import PlumePrivacyKit
import PlumeProductivityUI
import PlumeReaderKit
import PlumeReaderUI
import PlumeTriageUI
import SwiftUI

struct DetailActionReplyClusterView: View {
    @Bindable var store: AppStore
    let detail: MessageDetail
    let isDraft: Bool
    let spacing: CGFloat

    @Environment(\.openWindow) private var openWindow
    @Environment(\.plumePalette) private var palette

    var body: some View {
        HStack(spacing: spacing) {
            if isDraft {
                Button {
                    store.prepareEditDraft(detail: detail)
                    openWindow(id: "compose")
                } label: {
                    HStack(spacing: 5) {
                        Image(systemName: "square.and.pencil")
                            .font(.system(size: 12, weight: .semibold))
                        Text(store.l("action.edit_draft"))
                            .plumeFont(PlumeTypography.caption)
                            .fontWeight(.semibold)
                    }
                    .foregroundStyle(palette.inkOnAccent)
                    .padding(.horizontal, PlumeMetrics.space3 - 2)
                    .frame(height: PlumeMetrics.iconButtonSize)
                    .background(
                        PlumeMetrics.roundedShape(PlumeMetrics.radiusSm)
                            .fill(palette.accentPrimary)
                    )
                }
                .buttonStyle(PlumePressButtonStyle())
                .fixedSize()
            } else {
                PlumeIconButton(
                    systemImage: "arrowshape.turn.up.left",
                    helpText: store.l("action.reply_help")
                ) {
                    store.prepareReply(detail: detail, replyAll: false)
                    openWindow(id: "compose")
                }

                PlumeIconButton(
                    systemImage: "arrowshape.turn.up.left.2",
                    helpText: store.l("action.reply_all")
                ) {
                    store.prepareReply(detail: detail, replyAll: true)
                    openWindow(id: "compose")
                }

                PlumeIconButton(
                    systemImage: "arrowshape.turn.up.right",
                    helpText: store.l("action.forward")
                ) {
                    store.prepareForward(detail: detail)
                    openWindow(id: "compose")
                }
            }
        }
    }
}

struct DetailActionOrganizationView: View {
    @Bindable var store: AppStore
    let detail: MessageDetail
    let isDraft: Bool
    let spacing: CGFloat
    @Binding var showSnoozePopover: Bool
    @Binding var showFollowUpPopover: Bool
    @Binding var showLabelPicker: Bool

    @Environment(\.openSettings) private var openSettings
    @Environment(\.plumePalette) private var palette

    var body: some View {
        HStack(spacing: spacing) {
            PlumeIconButton(
                systemImage: detail.summary.isPinned ? "pin.fill" : "pin",
                isActive: detail.summary.isPinned,
                activeTint: palette.accentPrimary,
                helpText: store.l(detail.summary.isPinned ? "action.unpin" : "action.pin")
            ) {
                Task { await store.togglePin(detail.summary) }
            }

            if !isDraft {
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

                SmartFolderFilingAiButtonView(store: store, detail: detail)

                AiEmailPlaybooksButtonView(store: store, detail: detail)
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
    }
}

struct DetailActionReadingToolsView: View {
    @Bindable var store: AppStore
    let detail: MessageDetail
    let visibleReaderTool: MessageDetailView.TopBarCapsule?
    let shouldShowAiResultCard: Bool
    let inlineTool: Bool
    let spacing: CGFloat
    @Binding var expandedTopCapsule: MessageDetailView.TopBarCapsule?
    @Binding var showDraftReplyPopover: Bool
    @Binding var draftReplyInstruction: String

    @Environment(\.plumePalette) private var palette
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        HStack(spacing: spacing) {
            if visibleReaderTool == .translation {
                if inlineTool {
                    ExpandedReaderToolView(
                        tool: .translation,
                        detail: detail,
                        store: store,
                        expandedTopCapsule: $expandedTopCapsule,
                        showDraftReplyPopover: $showDraftReplyPopover,
                        draftReplyInstruction: $draftReplyInstruction
                    )
                }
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
                if inlineTool {
                    ExpandedReaderToolView(
                        tool: .ai,
                        detail: detail,
                        store: store,
                        expandedTopCapsule: $expandedTopCapsule,
                        showDraftReplyPopover: $showDraftReplyPopover,
                        draftReplyInstruction: $draftReplyInstruction
                    )
                }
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
    }
}

struct DetailActionViewControlsView: View {
    @Bindable var store: AppStore
    let detail: MessageDetail
    let isDraft: Bool
    let isDemoForReadAloud: Bool
    let readAloudService: EmailReadAloudService
    let showingHtmlBody: Bool
    let effectiveForceLightPaper: Bool
    let autoRecommendedLightPaper: Bool
    let hasHiddenStructuredCards: Bool
    let showPaperToggleLabel: Bool
    let spacing: CGFloat
    @Binding var structuredCardsEnabled: Bool
    @Binding var manualLightPaperOverride: (messageId: String, value: Bool)?

    @Environment(\.plumePalette) private var palette
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        HStack(spacing: spacing) {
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

            ReadAloudToolbarButtonView(
                store: store,
                detail: detail,
                isDraft: isDraft,
                isDemo: isDemoForReadAloud,
                readAloudService: readAloudService
            )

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
    }
}

struct ReadAloudToolbarButtonView: View {
    @Bindable var store: AppStore
    let detail: MessageDetail
    let isDraft: Bool
    let isDemo: Bool
    let readAloudService: EmailReadAloudService

    @Environment(\.plumePalette) private var palette
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        let hasText = !isDraft && EmailReadAloudService.hasSpeakableContent(for: detail)
        let isActive = readAloudService.isActive(for: detail.summary.id)
        let localeCode = store.effectiveLocaleCode

        let helpKey: String = if isDraft {
            "read_aloud.button.draft_disabled"
        } else if !hasText {
            "read_aloud.button.empty_body"
        } else if isActive {
            "read_aloud.button.stop"
        } else {
            "read_aloud.button.start"
        }

        PlumeIconButton(
            systemImage: isActive ? "speaker.wave.2.fill" : "speaker.wave.2",
            isActive: isActive,
            activeTint: palette.accentPrimary,
            isDisabled: isDraft || !hasText,
            helpText: EmailReadAloudL10n.l(helpKey, localeCode: localeCode),
            accessibilityLabelText: EmailReadAloudL10n.l(helpKey, localeCode: localeCode)
        ) {
            readAloudService.configureForDemoIfNeeded(isDemo: isDemo)
            PlumeMotion.perform(PlumeMotion.snappy, reduceMotion: reduceMotion) {
                readAloudService.toggle(for: detail)
            }
        }
    }
}

struct DetailActionSharingView: View {
    @Bindable var store: AppStore
    let detail: MessageDetail
    let isDraft: Bool
    let spacing: CGFloat

    @Environment(\.openWindow) private var openWindow

    var body: some View {
        HStack(spacing: spacing) {
            DeepLinkCopyMenuButton(summary: detail.summary, store: store)

            BilingualPhrasebookButtonView(
                store: store,
                detail: detail,
                onOpenCompose: { openWindow(id: "compose") }
            )

            SubtextIntentXrayButtonView(
                store: store,
                detail: detail,
                onOpenCompose: { openWindow(id: "compose") }
            )

            BilingualJargonDecoderButtonView(
                store: store,
                detail: detail,
                onOpenCompose: { openWindow(id: "compose") }
            )

            ThreadFactDriftAuditorButtonView(
                store: store,
                detail: detail,
                onOpenCompose: { openWindow(id: "compose") }
            )

            ReaderDecisionMatrixButtonView(
                store: store,
                detail: detail,
                onOpenCompose: { openWindow(id: "compose") }
            )

            if !isDraft {
                ReaderBilingualForwardButtonView(
                    store: store,
                    detail: detail,
                    onOpenCompose: { openWindow(id: "compose") }
                )
            }

            ExportToolbarMenuButton(
                helpText: store.l("export.menu"),
                printTitle: store.l("export.print"),
                printHelpText: store.l("export.print_help"),
                pdfTitle: store.l("export.pdf"),
                markdownTitle: store.l("export.markdown"),
                markdownThreadTitle: store.l("export.markdown_thread"),
                emlTitle: store.l("export.eml"),
                bilingualExportTitle: BilingualExportAiL10n.string("bilingual_export.menu.title", localeCode: store.effectiveLocaleCode),
                redactShareTitle: isDraft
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
                onBilingualExport: {
                    BilingualExportCoordinator.shared.open(detail: detail)
                },
                onRedactShare: isDraft
                    ? nil
                    : { MessageRedactionCoordinator.shared.open(detail: detail) }
            )
        }
    }

    private func runExport(_ operation: @escaping @MainActor () async throws -> URL?) {
        Task {
            do {
                if let url = try await operation() {
                    store.showActionToast(store.lf("export.toast.saved", url.lastPathComponent))
                }
            } catch {
                store.showActionToast(store.lf("export.toast.failed", error.localizedDescription))
            }
        }
    }
}

struct DetailActionUtilityClusterView: View {
    @Bindable var store: AppStore
    let detail: MessageDetail
    let isDraft: Bool
    let isDemoForReadAloud: Bool
    let readAloudService: EmailReadAloudService
    let visibleReaderTool: MessageDetailView.TopBarCapsule?
    let shouldShowAiResultCard: Bool
    let showingHtmlBody: Bool
    let effectiveForceLightPaper: Bool
    let autoRecommendedLightPaper: Bool
    let hasHiddenStructuredCards: Bool
    let showPaperToggleLabel: Bool
    let inlineTool: Bool
    let spacing: CGFloat
    @Binding var expandedTopCapsule: MessageDetailView.TopBarCapsule?
    @Binding var showDraftReplyPopover: Bool
    @Binding var draftReplyInstruction: String
    @Binding var structuredCardsEnabled: Bool
    @Binding var manualLightPaperOverride: (messageId: String, value: Bool)?

    var body: some View {
        HStack(spacing: spacing) {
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
            DetailActionViewControlsView(
                store: store,
                detail: detail,
                isDraft: isDraft,
                isDemoForReadAloud: isDemoForReadAloud,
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
            DetailActionSharingView(
                store: store,
                detail: detail,
                isDraft: isDraft,
                spacing: spacing
            )
        }
    }
}
