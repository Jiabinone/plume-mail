import PlumeModels
import PlumeAppCore
import PlumeProductivityUI
import PlumePrivacyKit
import PlumeReaderUI
import SwiftUI

extension MessageDetailView {
    // MARK: - Top Decoupled Action Bar

    func detailActionBar(
        _ detail: MessageDetail,
        showingHtmlBody: Bool,
        effectiveForceLightPaper: Bool,
        autoRecommendedLightPaper: Bool,
        hasHiddenStructuredCards: Bool,
        moreActionsExpanded: Binding<Bool> = .constant(false)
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

            if visibleReaderTool == nil {
                compactDetailActionBar(
                    detail, showingHtmlBody: showingHtmlBody, effectiveForceLightPaper: effectiveForceLightPaper,
                    autoRecommendedLightPaper: autoRecommendedLightPaper, hasHiddenStructuredCards: hasHiddenStructuredCards,
                    moreActionsExpanded: moreActionsExpanded
                ) {
                    detailActionReplyCluster(detail, spacing: 2)
                }
            }

            VStack(alignment: .leading, spacing: PlumeMetrics.space1) {
                if let tool = visibleReaderTool {
                    expandedReaderTool(tool, detail: detail)
                        .padding(.horizontal, PlumeMetrics.space3)
                }

                ReaderActionRows {
                    detailActionReplyCluster(detail, spacing: PlumeMetrics.space1)
                    HStack(spacing: 1) { detailActionTriageCluster(detail, spacing: 1) }
                    detailActionUtilityCluster(
                        detail, showingHtmlBody: showingHtmlBody, effectiveForceLightPaper: effectiveForceLightPaper,
                        autoRecommendedLightPaper: autoRecommendedLightPaper, hasHiddenStructuredCards: hasHiddenStructuredCards,
                        showPaperToggleLabel: false, inlineTool: false, spacing: 2
                    )
                }
                .padding(.horizontal, PlumeMetrics.space5)
            }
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
        .bilingualExportSheetHost(store: store)
    }

    private func detailActionReplyCluster(_ detail: MessageDetail, spacing: CGFloat = PlumeMetrics.space1) -> DetailActionReplyClusterView {
        DetailActionReplyClusterView(
            store: store,
            detail: detail,
            isDraft: isDraftDetail(detail),
            spacing: spacing
        )
    }

    @ViewBuilder
    private func detailActionTriageCluster(_ detail: MessageDetail, spacing: CGFloat = PlumeMetrics.space1) -> some View {
        detailActionReminders(detail)
        detailActionStar(detail)
        detailActionOrganization(detail, spacing: spacing)
        detailActionArchiveAndDelete(detail)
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
        let clusterSpacing: CGFloat = compact ? 1 : PlumeMetrics.space1
        return HStack(spacing: clusterSpacing) {
            detailActionReplyCluster(detail, spacing: clusterSpacing)
            actionBarDivider
            detailActionTriageCluster(detail, spacing: clusterSpacing)
            Spacer(minLength: compact ? PlumeMetrics.space1 : PlumeMetrics.space2)
            detailActionUtilityCluster(
                detail,
                showingHtmlBody: showingHtmlBody,
                effectiveForceLightPaper: effectiveForceLightPaper,
                autoRecommendedLightPaper: autoRecommendedLightPaper,
                hasHiddenStructuredCards: hasHiddenStructuredCards,
                showPaperToggleLabel: showPaperToggleLabel,
                spacing: clusterSpacing
            )
        }
        .padding(.horizontal, compact ? PlumeMetrics.space3 : PlumeMetrics.space5)
    }

    private func detailActionUtilityCluster(
        _ detail: MessageDetail,
        showingHtmlBody: Bool,
        effectiveForceLightPaper: Bool,
        autoRecommendedLightPaper: Bool,
        hasHiddenStructuredCards: Bool,
        showPaperToggleLabel: Bool = true,
        inlineTool: Bool = true,
        spacing: CGFloat = PlumeMetrics.space1
    ) -> DetailActionUtilityClusterView {
        DetailActionUtilityClusterView(
            store: store,
            detail: detail,
            isDraft: isDraftDetail(detail),
            isDemoForReadAloud: isEffectiveDemoModeForActionTasks,
            readAloudService: readAloudService,
            visibleReaderTool: visibleReaderTool,
            shouldShowAiResultCard: shouldShowAiResultCard,
            showingHtmlBody: showingHtmlBody,
            effectiveForceLightPaper: effectiveForceLightPaper,
            autoRecommendedLightPaper: autoRecommendedLightPaper,
            hasHiddenStructuredCards: hasHiddenStructuredCards,
            showPaperToggleLabel: showPaperToggleLabel,
            inlineTool: inlineTool,
            spacing: spacing,
            expandedTopCapsule: $expandedTopCapsule,
            showDraftReplyPopover: $showDraftReplyPopover,
            draftReplyInstruction: $draftReplyInstruction,
            structuredCardsEnabled: $structuredCardsEnabled,
            manualLightPaperOverride: $manualLightPaperOverride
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
        let subjectText = detail.summary.readerSubject(localeCode: store.effectiveLocaleCode)
        let isDraft = isDraftDetail(detail)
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
        let recipients = isDraft ? nil : ReaderRecipientDisclosure(detail: detail, localeCode: store.effectiveLocaleCode)
        let avatarSize: CGFloat = 38
        let senderIdentity = SenderProfileIdentity(sender: detail.summary.from, localeCode: store.effectiveLocaleCode)

        return VStack(alignment: .leading, spacing: PlumeMetrics.space2 + 2) {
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

            if isDraft {
                draftRecipientRows(detail)
            }

            HStack(alignment: .center, spacing: PlumeMetrics.space3) {
                Button {
                    showSenderDossier.toggle()
                } label: {
                    PlumeAvatarBadge(
                        name: detail.summary.from.displayLabel,
                        color: deterministicAvatarColor(for: detail.summary.from.address),
                        size: avatarSize,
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
                .help(senderIdentity.hoverHelp)
                .accessibilityHidden(true)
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
                        .help(senderIdentity.hoverHelp)
                        .accessibilityLabel(Text(verbatim: senderIdentity.accessibilityLabel))
                        .accessibilityHint(Text(verbatim: senderIdentity.actionHint))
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
                            .fixedSize(horizontal: true, vertical: false)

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
                        Text(isDraft ? draftSenderAddress(detail.summary.from.address) : detail.summary.from.address)
                            .plumeFont(PlumeTypography.caption)
                            .foregroundStyle(palette.inkTertiary)
                            .lineLimit(1)
                            .truncationMode(.middle)
                            .padding(.leading, 4)
                            .help(senderIdentity.fullIdentity)
                            .accessibilityHidden(true)

                        if let recipients, !recipients.groups.isEmpty {
                            Text("·")
                                .plumeFont(PlumeTypography.caption)
                                .foregroundStyle(palette.inkTertiary)
                                .accessibilityHidden(true)
                            recipientDisclosureButton(recipients)
                        }
                    }
                }
            }
            // 在风险提示和快捷回复之间，姓名、地址与安全标识一起进入下一段。
            .readerHeaderRow()

            if let recipients, showAllRecipients {
                recipientDisclosureRows(recipients)
                    .padding(.leading, avatarSize + PlumeMetrics.space3 + 4)
            }

            if !isDraft {
                ContractRedlineAiBannerView(store: store, detail: detail) { subject, body, targetLanguage in
                    store.prepareReply(detail: detail, replyAll: false)
                    let existing = store.composeState.body
                    store.composeState.subject = subject
                    let cleanedBody = body.trimmingCharacters(in: .whitespacesAndNewlines)
                    let separator = existing.hasPrefix("\n\n") ? "" : "\n\n"
                    let combined = cleanedBody + separator + existing
                    let sig = store.signatureForAccount(id: detail.summary.accountId, context: .reply)
                    let split = ComposeSignatureHelper.splitBodyAndSignature(combined, signature: sig)
                    store.composeState.body = ComposeSignatureHelper.rejoin(
                        editableBody: split.editableBody,
                        trailingSignatureBlock: split.trailingSignatureBlock
                    )
                    if let targetLanguage {
                        store.composeState.suggestedTranslateLanguage = targetLanguage
                    }
                    openWindow(id: "compose")
                }
            }
        }
        .padding(.horizontal, PlumeMetrics.space6)
        .padding(.top, PlumeMetrics.space4)
        .padding(.bottom, PlumeMetrics.space2 + 2)
    }

    @ViewBuilder
    func detailLabels(_ detail: MessageDetail) -> some View {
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
            .frame(minHeight: 26)
        }
        ForEach(detail.summary.labels) { label in
            MailLabelPillView(label: label, compact: false)
                .frame(minHeight: 26)
        }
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
}
