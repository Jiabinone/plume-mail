import PlumeModels
import PlumeAppCore
import PlumeProductivityUI
import PlumePrivacyKit
import SwiftUI

extension MessageDetailView {
    // MARK: - Top Decoupled Action Bar

    func detailActionBar(
        _ detail: MessageDetail,
        showingHtmlBody: Bool,
        effectiveForceLightPaper: Bool,
        autoRecommendedLightPaper: Bool,
        hasHiddenStructuredCards: Bool
    ) -> some View {
        ViewThatFits(in: .horizontal) {
            singleLineDetailActionBar(
                detail, showingHtmlBody: showingHtmlBody, effectiveForceLightPaper: effectiveForceLightPaper,
                autoRecommendedLightPaper: autoRecommendedLightPaper, hasHiddenStructuredCards: hasHiddenStructuredCards,
                showPaperToggleLabel: true
            )

            singleLineDetailActionBar(
                detail, showingHtmlBody: showingHtmlBody, effectiveForceLightPaper: effectiveForceLightPaper,
                autoRecommendedLightPaper: autoRecommendedLightPaper, hasHiddenStructuredCards: hasHiddenStructuredCards,
                showPaperToggleLabel: false
            )

            singleLineDetailActionBar(
                detail, showingHtmlBody: showingHtmlBody, effectiveForceLightPaper: effectiveForceLightPaper,
                autoRecommendedLightPaper: autoRecommendedLightPaper, hasHiddenStructuredCards: hasHiddenStructuredCards,
                showPaperToggleLabel: false, compact: true
            )

            VStack(alignment: .leading, spacing: PlumeMetrics.space1) {
                HStack(spacing: PlumeMetrics.space1) {
                    detailActionReplyCluster(detail)
                    Spacer(minLength: PlumeMetrics.space2)
                    detailActionUtilityCluster(
                        detail,
                        showingHtmlBody: showingHtmlBody,
                        effectiveForceLightPaper: effectiveForceLightPaper,
                        autoRecommendedLightPaper: autoRecommendedLightPaper,
                        hasHiddenStructuredCards: hasHiddenStructuredCards,
                        showPaperToggleLabel: true
                    )
                }

                HStack(spacing: PlumeMetrics.space1) {
                    detailActionTriageCluster(detail)
                    Spacer(minLength: 0)
                }
            }
            .padding(.horizontal, PlumeMetrics.space5)
        }
        .animation(PlumeMotion.adaptive(PlumeMotion.snappy, reduceMotion: reduceMotion), value: store.showTranslationBar)
        .animation(PlumeMotion.adaptive(PlumeMotion.snappy, reduceMotion: reduceMotion), value: expandedTopCapsule)
        .animation(PlumeMotion.adaptive(PlumeMotion.snappy, reduceMotion: reduceMotion), value: store.showAiPanel)
        .padding(.vertical, PlumeMetrics.space2)
        .background {
            if reduceTransparency {
                palette.canvasDetail
            } else {
                Rectangle()
                    .fill(.bar)
                    .overlay(palette.canvasDetail.opacity(palette.isDark ? 0.65 : 0.72))
            }
        }
        .overlay(alignment: .bottom) {
            Rectangle()
                .fill(palette.borderSubtle)
                .frame(height: 1)
        }
        .messageRedactionSheetHost(store: store) {
            openWindow(id: "compose")
        }
    }

    @ViewBuilder
    private func detailActionReplyCluster(_ detail: MessageDetail) -> some View {
        // Cluster 1: Reply / Draft
        if isDraftDetail(detail) {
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

    @ViewBuilder
    private func detailActionTriageCluster(_ detail: MessageDetail) -> some View {
        // Cluster 2: Triage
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

        PlumeIconButton(
            systemImage: detail.summary.isStarred ? "star.fill" : "star",
            isActive: detail.summary.isStarred,
            activeTint: palette.accentStar,
            helpText: store.l(detail.summary.isStarred ? "action.remove_star" : "action.star")
        ) {
            Task { await store.toggleStar(detail.summary) }
        }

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

    private func singleLineDetailActionBar(
        _ detail: MessageDetail,
        showingHtmlBody: Bool,
        effectiveForceLightPaper: Bool,
        autoRecommendedLightPaper: Bool,
        hasHiddenStructuredCards: Bool,
        showPaperToggleLabel: Bool,
        compact: Bool = false
    ) -> some View {
        HStack(spacing: compact ? 1 : PlumeMetrics.space1) {
            detailActionReplyCluster(detail)
            actionBarDivider
            detailActionTriageCluster(detail)
            Spacer(minLength: compact ? PlumeMetrics.space1 : PlumeMetrics.space2)
            detailActionUtilityCluster(
                detail,
                showingHtmlBody: showingHtmlBody,
                effectiveForceLightPaper: effectiveForceLightPaper,
                autoRecommendedLightPaper: autoRecommendedLightPaper,
                hasHiddenStructuredCards: hasHiddenStructuredCards,
                showPaperToggleLabel: showPaperToggleLabel
            )
        }
        .padding(.horizontal, compact ? PlumeMetrics.space3 : PlumeMetrics.space5)
    }

    @ViewBuilder
    private func detailActionUtilityCluster(
        _ detail: MessageDetail,
        showingHtmlBody: Bool,
        effectiveForceLightPaper: Bool,
        autoRecommendedLightPaper: Bool,
        hasHiddenStructuredCards: Bool,
        showPaperToggleLabel: Bool = true
    ) -> some View {
        // Cluster 3: Intelligence & View (Twin Morphing Capsules + Link & Export)
        let isTranslationExpanded = store.showTranslationBar && expandedTopCapsule != .ai
        let isAiExpanded = expandedTopCapsule == .ai
            || (store.showAiPanel && !store.showTranslationBar && expandedTopCapsule == nil)

        if isTranslationExpanded {
            inlineTranslationCapsule(detail)
                .transition(PlumeMotion.scaleRevealTransition(anchor: .trailing, reduceMotion: reduceMotion))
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

        if isAiExpanded {
            inlineAiCapsule(detail)
                .transition(PlumeMotion.scaleRevealTransition(anchor: .trailing, reduceMotion: reduceMotion))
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

    var actionBarDivider: some View {
        Rectangle()
            .fill(palette.borderSubtle)
            .frame(width: 1, height: 14)
            .padding(.horizontal, PlumeMetrics.space1)
    }

    // MARK: - Editorial Subject & Sender Header

    func detailHeader(_ detail: MessageDetail) -> some View {
        let subjectText = detail.summary.subject.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
            ? store.l("common.no_subject")
            : detail.summary.subject
        let translatedSubjectText: String? = {
            guard store.showTranslationBar,
                  store.translationDisplayMode != .original,
                  let tr = store.activeTranslation,
                  tr.messageId == detail.summary.id else {
                return nil
            }
            let cleaned = tr.translatedSubject.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !cleaned.isEmpty, cleaned != subjectText else { return nil }
            return cleaned
        }()
        let recipients = detail.summary.to

        return VStack(alignment: .leading, spacing: PlumeMetrics.space3 + 2) {
            VStack(alignment: .leading, spacing: store.translationDisplayMode == .bilingual ? 6 : 4) {
                if let translatedSubj = translatedSubjectText,
                   store.translationDisplayMode == .translated {
                    // Translated mode: display translated subject as primary headline + quiet muted original below
                    Text(translatedSubj)
                        .plumeFont(PlumeTypography.detailSubject)
                        .foregroundStyle(palette.inkPrimary)
                        .textSelection(.enabled)
                        .fixedSize(horizontal: false, vertical: true)
                        .frame(maxWidth: .infinity, alignment: .leading)

                    Text(subjectText)
                        .plumeFont(PlumeTypography.caption)
                        .foregroundStyle(palette.inkTertiary)
                        .lineLimit(1)
                        .truncationMode(.tail)
                        .textSelection(.enabled)
                        .frame(maxWidth: .infinity, alignment: .leading)
                } else {
                    Text(subjectText)
                        .plumeFont(PlumeTypography.detailSubject)
                        .foregroundStyle(palette.inkPrimary)
                        .textSelection(.enabled)
                        .fixedSize(horizontal: false, vertical: true)
                        .frame(maxWidth: .infinity, alignment: .leading)

                    if let translatedSubj = translatedSubjectText,
                       store.translationDisplayMode == .bilingual {
                        // Bilingual mode: paired translated subtitle directly beneath original subject
                        Text(translatedSubj)
                            .plumeFont(PlumeTypography.callout)
                            .fontWeight(.medium)
                            .foregroundStyle(palette.inkPrimary.opacity(0.90))
                            .textSelection(.enabled)
                            .fixedSize(horizontal: false, vertical: true)
                            .padding(.leading, 10)
                            .padding(.vertical, 1)
                            .overlay(alignment: .leading) {
                                RoundedRectangle(cornerRadius: 1.5, style: .continuous)
                                    .fill(palette.accentPrimary.opacity(0.80))
                                    .frame(width: 2.5)
                            }
                            .frame(maxWidth: .infinity, alignment: .leading)
                    }
                }
            }

            HStack(alignment: .center, spacing: PlumeMetrics.space3) {
                Button {
                    showSenderDossier.toggle()
                } label: {
                    PlumeAvatarBadge(
                        name: detail.summary.from.displayLabel,
                        color: deterministicAvatarColor(for: detail.summary.from.address),
                        size: 38,
                        shape: .circle
                    )
                    .overlay(
                        Circle()
                            .strokeBorder(
                                isSenderHeaderHovered || showSenderDossier
                                    ? palette.accentPrimary.opacity(0.55)
                                    : Color.clear,
                                lineWidth: 1.5
                            )
                    )
                }
                .buttonStyle(.plain)
                .focusEffectDisabled()
                .help(store.l("dossier.button_help"))
                .onHover { hovering in
                    withAnimation(PlumeMotion.adaptive(PlumeMotion.hover, reduceMotion: reduceMotion)) {
                        isAvatarHovered = hovering
                    }
                }
                .popover(isPresented: $showSenderDossier, arrowEdge: .bottom) {
                    SenderDossierPopover(
                        store: store,
                        senderAddr: detail.summary.from.address,
                        fallbackName: detail.summary.from.displayLabel,
                        accountId: detail.summary.accountId,
                        onDismiss: { showSenderDossier = false }
                    )
                }

                VStack(alignment: .leading, spacing: 3) {
                    HStack(alignment: .center, spacing: 6) {
                        Button {
                            showSenderDossier.toggle()
                        } label: {
                            Text(detail.summary.from.displayLabel)
                                .plumeFont(PlumeTypography.cardTitle)
                                .foregroundStyle(
                                    isSenderHeaderHovered || showSenderDossier
                                        ? palette.accentPrimary
                                        : palette.inkPrimary
                                )
                                .underline(isSenderHeaderHovered, color: palette.accentPrimary.opacity(0.65))
                                .lineLimit(1)
                                .padding(.horizontal, 4)
                                .padding(.vertical, 1)
                                .background(
                                    PlumeMetrics.roundedShape(PlumeMetrics.radiusXs)
                                        .fill(
                                            isSenderHeaderHovered || showSenderDossier
                                                ? palette.surfaceHover
                                                : Color.clear
                                        )
                                )
                        }
                        .buttonStyle(.plain)
                        .focusEffectDisabled()
                        .layoutPriority(1)
                        .help(store.l("dossier.button_help"))
                        .onHover { hovering in
                            withAnimation(PlumeMotion.adaptive(PlumeMotion.hover, reduceMotion: reduceMotion)) {
                                isSenderNameHovered = hovering
                            }
                        }

                        let isVipSender = detail.summary.isVip || store.isSenderVip(address: detail.summary.from.address)
                        Button {
                            Task {
                                await store.toggleSenderVip(
                                    senderAddr: detail.summary.from.address,
                                    displayName: detail.summary.from.displayLabel
                                )
                            }
                        } label: {
                            HStack(spacing: 3) {
                                Image(systemName: isVipSender ? "crown.fill" : "crown")
                                    .font(.system(size: 9.5, weight: .semibold))
                                if isVipSender {
                                    Text(store.l("vip.badge.short"))
                                        .font(.system(size: 10, weight: .semibold))
                                }
                            }
                            .foregroundStyle(isVipSender ? palette.accentStar : palette.inkTertiary)
                            .padding(.horizontal, isVipSender ? 6.5 : 5)
                            .padding(.vertical, 2)
                            .background(
                                Capsule().fill(
                                    isVipSender
                                        ? palette.accentStar.opacity(palette.isDark ? 0.18 : 0.14)
                                        : palette.surfaceSubtle
                                )
                            )
                            .overlay(
                                Capsule().strokeBorder(
                                    isVipSender
                                        ? palette.accentStar.opacity(palette.isDark ? 0.40 : 0.28)
                                        : palette.borderSubtle,
                                    lineWidth: 0.75
                                )
                            )
                        }
                        .buttonStyle(PlumePressButtonStyle())
                        .focusEffectDisabled()
                        .fixedSize(horizontal: true, vertical: false)
                        .help(store.l(isVipSender ? "vip.button.remove_help" : "vip.button.add_help"))
                        .accessibilityLabel(store.l(isVipSender ? "vip.action.remove" : "vip.action.add"))

                        securityShieldPillButton(detail)

                        Spacer(minLength: PlumeMetrics.space2)

                        Text(
                            detail.summary.date.formatted(
                                Date.FormatStyle(date: .abbreviated, time: .shortened, locale: store.effectiveLocale)
                            )
                        )
                        .plumeFont(PlumeTypography.timestamp)
                        .foregroundStyle(palette.inkTertiary)
                        .fixedSize(horizontal: true, vertical: false)
                        .layoutPriority(1)
                    }

                    HStack(alignment: .center, spacing: 6) {
                        Text(detail.summary.from.address)
                            .plumeFont(PlumeTypography.caption)
                            .foregroundStyle(palette.inkTertiary)
                            .lineLimit(1)
                            .truncationMode(.middle)
                            .padding(.leading, 4)

                        if !recipients.isEmpty {
                            Text("·")
                                .plumeFont(PlumeTypography.caption)
                                .foregroundStyle(palette.inkTertiary)
                            recipientSummaryView(recipients)
                        }
                    }
                }
            }

            if !detail.summary.labels.isEmpty || detail.summary.isMuted {
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 6) {
                        if detail.summary.isMuted {
                            HStack(spacing: 4) {
                                Image(systemName: "bell.slash.fill")
                                    .font(.system(size: 10, weight: .semibold))
                                Text(store.l("badge.muted"))
                                    .plumeFont(PlumeTypography.caption)
                                    .fontWeight(.medium)
                            }
                            .foregroundStyle(palette.accentWarning)
                            .padding(.horizontal, 7.5)
                            .padding(.vertical, 2.5)
                            .background(Capsule().fill(palette.accentWarningSoft))
                            .overlay(
                                Capsule().strokeBorder(
                                    palette.accentWarning.opacity(palette.isDark ? 0.34 : 0.24),
                                    lineWidth: 1
                                )
                            )
                        }
                        ForEach(detail.summary.labels) { label in
                            MailLabelPillView(label: label, compact: false)
                        }
                    }
                }
            }
        }
        .padding(.horizontal, PlumeMetrics.space6)
        .padding(.top, PlumeMetrics.space5)
        .padding(.bottom, PlumeMetrics.space4)
    }

    func runExport(_ operation: @escaping @MainActor () async throws -> URL?) {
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

    @ViewBuilder
    func recipientSummaryView(_ recipients: [EmailAddress]) -> some View {
        if recipients.count > 2 && !showAllRecipients {
            let visible = recipients.prefix(2).map(\.displayLabel).joined(separator: ", ")
            let remaining = recipients.count - 2
            HStack(spacing: 6) {
                Text(store.lf("common.to_prefix", visible))
                    .plumeFont(PlumeTypography.caption)
                    .foregroundStyle(palette.inkSecondary)
                    .lineLimit(1)

                Button {
                    PlumeMotion.perform(PlumeMotion.snappy, reduceMotion: reduceMotion) {
                        showAllRecipients = true
                    }
                } label: {
                    Text(store.lf("detail.recipients.more", Int64(remaining)))
                        .plumeFont(PlumeTypography.timestamp)
                        .foregroundStyle(palette.accentPrimary)
                        .padding(.horizontal, 6)
                        .padding(.vertical, 1.5)
                        .background(
                            PlumeMetrics.roundedShape(PlumeMetrics.radiusXs)
                                .fill(palette.accentPrimarySoft)
                        )
                }
                .buttonStyle(PlumePressButtonStyle())
            }
        } else {
            let toStr = recipients.map(\.displayLabel).joined(separator: ", ")
            Text(store.lf("common.to_prefix", toStr.isEmpty ? store.l("common.me") : toStr))
                .plumeFont(PlumeTypography.caption)
                .foregroundStyle(palette.inkSecondary)
                .lineLimit(showAllRecipients ? 3 : 1)
                .onTapGesture {
                    if recipients.count > 2 {
                        PlumeMotion.perform(PlumeMotion.snappy, reduceMotion: reduceMotion) {
                            showAllRecipients = false
                        }
                    }
                }
        }
    }
}
