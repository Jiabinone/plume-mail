import AppKit
import PlumeModels
import SwiftUI
import Translation

struct MessageDetailView: View {
    @Bindable var store: AppStore
    @Environment(\.openWindow) private var openWindow
    @Environment(\.openSettings) private var openSettings
    @Environment(\.plumePalette) private var palette
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.accessibilityReduceTransparency) private var reduceTransparency

    private enum TopBarCapsule: Equatable {
        case translation
        case ai
    }

    @State private var translationConfiguration: TranslationSession.Configuration? = nil
    @State private var manualLightPaperOverride: (messageId: String, value: Bool)? = nil
    @State private var copiedOtpCode: String? = nil
    @State private var copiedOtpResetTask: Task<Void, Never>? = nil
    @State private var showAllRecipients: Bool = false
    @State private var expandedTopCapsule: TopBarCapsule? = nil
    @State private var showDraftReplyPopover: Bool = false
    @State private var draftReplyInstruction: String = ""
    @FocusState private var draftReplyFieldFocused: Bool
    @State private var showSnoozePopover: Bool = false
    @State private var showCustomSnoozePicker: Bool = false
    @State private var customSnoozeDate: Date = Date().addingTimeInterval(3600 * 24)
    @State private var showFollowUpPopover: Bool = false
    @State private var showCustomFollowUpPicker: Bool = false
    @State private var customFollowUpDate: Date = Date().addingTimeInterval(3600 * 24 * 3)
    @State private var showSecurityDetails: Bool = false
    @State private var showSecurityShieldPopover: Bool = false
    @State private var isUpdatingDomainPolicy: Bool = false
    @State private var pendingSuspiciousLink: SuspiciousLinkWarning? = nil
    @State private var showSenderDossier: Bool = false
    @State private var showLabelPicker: Bool = false
    @State private var isAvatarHovered: Bool = false
    @State private var isSenderNameHovered: Bool = false
    @State private var structuredCardsEnabled: Bool = StructuredEntityPreferences.isEnabled()
    @State private var structuredCardsCollapsed: Bool = StructuredEntityPreferences.isCollapsed()
    @State private var cachedStructuredEntities: (messageId: String, entities: [StructuredEntity])? = nil

    private var isSenderHeaderHovered: Bool {
        isAvatarHovered || isSenderNameHovered
    }

    var body: some View {
        Group {
            if case .smart(.tempMail) = store.selection {
                TempMailMessagesDetailView(store: store)
            } else if case .smart(.scheduled) = store.selection {
                if let item = store.outboxItems.first(where: { $0.id == store.selectedOutboxId }) {
                    scheduledDetailView(item)
                } else {
                    emptyScheduledDetailView
                }
            } else if store.selectedMessageIds.count > 1 {
                multiSelectionDetailView(store.selectedMessages)
            } else if let detail = store.selectedDetail {
                messageReadingCanvas(detail)
            } else {
                emptyDetailView
            }
        }
        .background(palette.canvasDetail)
        .onChange(of: store.selectedDetail?.summary.id) { _, _ in
            showAllRecipients = false
            expandedTopCapsule = nil
            showDraftReplyPopover = false
            draftReplyInstruction = ""
            showSnoozePopover = false
            showCustomSnoozePicker = false
            showFollowUpPopover = false
            showCustomFollowUpPicker = false
            copiedOtpResetTask?.cancel()
            copiedOtpResetTask = nil
            copiedOtpCode = nil
            manualLightPaperOverride = nil
            showSecurityDetails = false
            pendingSuspiciousLink = nil
            showSenderDossier = false
            showLabelPicker = false
            refreshStructuredEntities(for: store.selectedDetail)
            consumeLaunchOpenDossierIfNeeded()
        }
        .onAppear {
            structuredCardsEnabled = StructuredEntityPreferences.isEnabled()
            structuredCardsCollapsed = StructuredEntityPreferences.isCollapsed()
            refreshStructuredEntities(for: store.selectedDetail)
            consumeLaunchOpenDossierIfNeeded()
        }
        .onChange(of: store.launchOpenDossier) { _, _ in
            consumeLaunchOpenDossierIfNeeded()
        }
        .alert(
            store.l("security.link_guard.title"),
            isPresented: Binding(
                get: { pendingSuspiciousLink != nil },
                set: { isPresented in
                    if !isPresented {
                        pendingSuspiciousLink = nil
                    }
                }
            ),
            presenting: pendingSuspiciousLink
        ) { warning in
            Button(store.l("action.cancel"), role: .cancel) {
                pendingSuspiciousLink = nil
            }
            Button(store.l("security.link_guard.open_anyway"), role: .destructive) {
                let targetUrl = warning.url
                pendingSuspiciousLink = nil
                NSWorkspace.shared.open(targetUrl)
            }
        } message: { warning in
            switch warning.reason {
            case .mismatchedLink(let displayText, let displayHost):
                Text(store.lf("security.link_guard.mismatch_message", displayText, displayHost, warning.targetHost))
            case .punycodeHost:
                Text(store.lf("security.link_guard.punycode_message", warning.targetHost, warning.url.absoluteString))
            }
        }
        .onChange(of: store.snoozePopoverTriggerNonce) { _, _ in
            guard let detail = store.selectedDetail, !isDraftDetail(detail) else { return }
            showFollowUpPopover = false
            showCustomSnoozePicker = false
            customSnoozeDate = detail.summary.snoozeUntilTs.map { Date(timeIntervalSince1970: TimeInterval($0)) } ?? tomorrowNineAm()
            showSnoozePopover = true
        }
        .onChange(of: store.showTranslationBar) { _, isShown in
            if isShown {
                expandedTopCapsule = .translation
            } else if expandedTopCapsule == .translation {
                expandedTopCapsule = nil
            }
        }
        .onChange(of: store.showAiPanel) { _, isShown in
            if !isShown && expandedTopCapsule == .ai {
                expandedTopCapsule = nil
            }
        }
        .onChange(of: store.systemTranslationRequestNonce) { _, _ in
            guard let pending = store.pendingSystemTranslation else { return }
            let targetLang = pending.target.localeLanguage
            let sourceLang = pending.sourceLanguageIdentifier.map { Locale.Language(identifier: $0) }
            if translationConfiguration == nil
                || translationConfiguration?.source != sourceLang
                || translationConfiguration?.target != targetLang {
                translationConfiguration = TranslationSession.Configuration(source: sourceLang, target: targetLang)
            } else {
                translationConfiguration?.invalidate()
            }
        }
        .translationTask(translationConfiguration) { session in
            nonisolated(unsafe) let nonIsolatedSession = session
            guard let pending = store.pendingSystemTranslation else { return }

            var requests: [TranslationSession.Request] = []
            if !pending.subject.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                requests.append(TranslationSession.Request(sourceText: pending.subject, clientIdentifier: "subject"))
            }
            if let htmlDoc = pending.htmlDocument {
                for (idx, segment) in htmlDoc.uniqueTexts.enumerated() {
                    requests.append(TranslationSession.Request(sourceText: segment, clientIdentifier: "h-\(idx)"))
                }
            } else {
                for (idx, paragraph) in pending.paragraphs.enumerated() {
                    requests.append(TranslationSession.Request(sourceText: paragraph, clientIdentifier: "p-\(idx)"))
                }
            }

            do {
                let responses = try await Self.performTranslations(nonIsolatedSession, requests: requests)
                var translatedSubject = pending.subject
                var translatedParagraphMap: [Int: String] = [:]
                var translatedHtmlMap: [Int: String] = [:]
                var detectedSource: String? = nil

                for resp in responses {
                    if detectedSource == nil {
                        detectedSource = resp.sourceLanguage.minimalIdentifier
                    }
                    if resp.clientIdentifier == "subject" {
                        translatedSubject = resp.targetText
                    } else if let cid = resp.clientIdentifier, cid.hasPrefix("h-"),
                              let idx = Int(cid.dropFirst(2)) {
                        translatedHtmlMap[idx] = resp.targetText
                    } else if let cid = resp.clientIdentifier, cid.hasPrefix("p-"),
                              let idx = Int(cid.dropFirst(2)) {
                        translatedParagraphMap[idx] = resp.targetText
                    }
                }

                let translatedHtml = pending.htmlDocument?.renderTranslatedHtml(translations: translatedHtmlMap)
                let bilingualHtml = pending.htmlDocument?.renderBilingualHtml(translations: translatedHtmlMap)
                let paired = pending.htmlDocument == nil
                    ? pending.paragraphs.enumerated().map { idx, orig in
                        TranslatedParagraph(id: idx, original: orig, translated: translatedParagraphMap[idx] ?? orig)
                    }
                    : []
                let result = EmailTranslationResult(
                    messageId: pending.messageId,
                    engine: .system,
                    sourceLanguageCode: detectedSource,
                    targetLanguage: pending.target,
                    translatedSubject: translatedSubject,
                    paragraphs: paired,
                    translatedHtml: translatedHtml,
                    bilingualHtml: bilingualHtml
                )
                store.completeSystemTranslation(result)
            } catch {
                store.failSystemTranslation(
                    messageId: pending.messageId,
                    message: error.localizedDescription
                )
            }
        }
    }

    private func refreshStructuredEntities(for detail: MessageDetail?) {
        guard let detail, !isDraftDetail(detail) else {
            cachedStructuredEntities = nil
            return
        }
        if cachedStructuredEntities?.messageId == detail.summary.id {
            return
        }
        let entities = StructuredEntityExtractor.extract(from: detail)
        cachedStructuredEntities = (detail.summary.id, entities)
    }

    private func consumeLaunchOpenDossierIfNeeded() {
        guard store.launchOpenDossier, store.selectedDetail != nil else { return }
        store.launchOpenDossier = false
        Task { @MainActor in
            try? await Task.sleep(for: .milliseconds(120))
            guard store.selectedDetail != nil else { return }
            showSenderDossier = true
        }
    }

    // MARK: - Reading Canvas

    private func messageReadingCanvas(_ detail: MessageDetail) -> some View {
        let activeTranslation = (store.activeTranslation?.messageId == detail.summary.id)
            ? store.activeTranslation
            : nil
        let activeTranslatedHtml: String? = {
            guard let translation = activeTranslation,
                  store.translationDisplayMode != .original else {
                return nil
            }
            return store.translationDisplayMode == .bilingual
                ? translation.bilingualHtml
                : translation.translatedHtml
        }()
        let showingHtmlBody: Bool = {
            if let renderedHtml = activeTranslatedHtml, !renderedHtml.isEmpty {
                return true
            }
            if activeTranslation != nil && store.translationDisplayMode != .original {
                return false
            }
            if let html = detail.sanitizedHtml, !html.isEmpty {
                return true
            }
            return false
        }()
        let effectiveHtmlForPaper: String? = (activeTranslatedHtml?.isEmpty == false)
            ? activeTranslatedHtml
            : detail.sanitizedHtml
        let autoRecommendedLightPaper = EmailDarkModeAdapter.recommendsLightPaper(html: effectiveHtmlForPaper)
        let effectiveForceLightPaper: Bool = {
            if manualLightPaperOverride?.messageId == detail.summary.id {
                return manualLightPaperOverride!.value
            }
            if let explicitPref = store.senderPreference(for: detail.summary.from.address)?.forceLightPaper {
                return explicitPref
            }
            return autoRecommendedLightPaper
        }()

        let extractedEntities: [StructuredEntity] = {
            guard !isDraftDetail(detail) else { return [] }
            if let cached = cachedStructuredEntities, cached.messageId == detail.summary.id {
                return cached.entities
            }
            return []
        }()
        let showStructuredCards = structuredCardsEnabled && !extractedEntities.isEmpty

        return VStack(spacing: 0) {
            // 1. Decoupled Translucent Borderless Action Bar
            detailActionBar(
                detail,
                showingHtmlBody: showingHtmlBody,
                effectiveForceLightPaper: effectiveForceLightPaper,
                autoRecommendedLightPaper: autoRecommendedLightPaper,
                hasHiddenStructuredCards: !extractedEntities.isEmpty && !structuredCardsEnabled
            )

            // 2. Editorial Subject & Sender Header
            detailHeader(detail)

            // 3. Cohesive Atelier Cards Stack (Security, OTP, Triage, Snooze, Follow-up, Calendar, Smart Entities, Privacy, Translation, AI, Attachments)
            let showSecurityBanner = detail.security.riskLevel != .none
            let showTriageBanner = !isDraftDetail(detail)
                && (detail.summary.category == .promotions || detail.summary.category == .newsletters)
            let showAiCard = shouldShowAiResultCard
            let hasCards = showSecurityBanner
                || detail.summary.otpCode != nil
                || showTriageBanner
                || detail.summary.snoozeUntilTs != nil
                || detail.summary.followUpAtTs != nil
                || !detail.calendarInvites.isEmpty
                || showStructuredCards
                || (detail.blockedRemoteCount > 0 && !detail.remoteAllowed)
                || (store.showTranslationBar && store.translationError != nil)
                || showAiCard
                || !detail.attachments.isEmpty

            if hasCards {
                VStack(spacing: PlumeMetrics.space2 + 2) {
                    if showSecurityBanner {
                        securityWarningBanner(detail)
                            .padding(.horizontal, PlumeMetrics.space6)
                            .transition(PlumeMotion.revealTransition(edge: .top, reduceMotion: reduceMotion))
                    }

                    if let code = detail.summary.otpCode {
                        otpBanner(code: code, service: detail.summary.otpService)
                            .padding(.horizontal, PlumeMetrics.space6)
                    }

                    if showTriageBanner {
                        triageBanner(detail)
                            .padding(.horizontal, PlumeMetrics.space6)
                            .transition(PlumeMotion.revealTransition(edge: .top, reduceMotion: reduceMotion))
                    }

                    if let snoozeTs = detail.summary.snoozeUntilTs {
                        snoozeStatusBanner(detail, untilTs: snoozeTs)
                            .padding(.horizontal, PlumeMetrics.space6)
                    }

                    if let followUpTs = detail.summary.followUpAtTs {
                        followUpStatusBanner(detail, remindAtTs: followUpTs)
                            .padding(.horizontal, PlumeMetrics.space6)
                    }

                    if !detail.calendarInvites.isEmpty {
                        ForEach(detail.calendarInvites) { invite in
                            CalendarInviteCardView(
                                store: store,
                                detail: detail,
                                invite: invite,
                                onRsvpReply: { status in
                                    store.prepareCalendarRsvpReply(detail: detail, invite: invite, status: status)
                                    openWindow(id: "compose")
                                }
                            )
                            .padding(.horizontal, PlumeMetrics.space6)
                        }
                    }

                    if showStructuredCards {
                        StructuredEntityCardView(
                            store: store,
                            entities: extractedEntities,
                            isCollapsed: $structuredCardsCollapsed,
                            onHideCards: {
                                PlumeMotion.perform(PlumeMotion.snappy, reduceMotion: reduceMotion) {
                                    structuredCardsEnabled = false
                                }
                                StructuredEntityPreferences.setEnabled(false)
                            }
                        )
                        .padding(.horizontal, PlumeMetrics.space6)
                        .transition(PlumeMotion.revealTransition(edge: .top, reduceMotion: reduceMotion))
                    }

                    if detail.blockedRemoteCount > 0 && !detail.remoteAllowed {
                        privacyBanner(detail)
                            .padding(.horizontal, PlumeMetrics.space6)
                    }

                    if store.showTranslationBar, let err = store.translationError {
                        translationErrorBanner(detail, error: err)
                            .padding(.horizontal, PlumeMetrics.space6)
                            .transition(PlumeMotion.revealTransition(edge: .top, reduceMotion: reduceMotion))
                    }

                    if showAiCard {
                        aiResultCard(detail)
                            .padding(.horizontal, PlumeMetrics.space6)
                            .transition(PlumeMotion.revealTransition(edge: .top, reduceMotion: reduceMotion))
                    }

                    if !detail.attachments.isEmpty {
                        attachmentsStrip(detail)
                    }
                }
                .padding(.bottom, PlumeMetrics.space3)
                .animation(PlumeMotion.adaptive(PlumeMotion.standard, reduceMotion: reduceMotion), value: showSecurityBanner)
                .animation(PlumeMotion.adaptive(PlumeMotion.standard, reduceMotion: reduceMotion), value: showTriageBanner)
                .animation(PlumeMotion.adaptive(PlumeMotion.standard, reduceMotion: reduceMotion), value: store.translationError != nil)
                .animation(PlumeMotion.adaptive(PlumeMotion.standard, reduceMotion: reduceMotion), value: showAiCard)
                .animation(PlumeMotion.adaptive(PlumeMotion.standard, reduceMotion: reduceMotion), value: showStructuredCards)
            }

            // Hairline separator between editorial header/cards and body canvas
            Rectangle()
                .fill(palette.borderSubtle)
                .frame(height: 1)

            // Interactive Thread Conversation Timeline
            if store.threadMessages.count > 1 {
                ThreadTimelineView(
                    store: store,
                    currentMessageId: detail.summary.id
                )

                Rectangle()
                    .fill(palette.borderSubtle)
                    .frame(height: 1)
            }

            // 4. Body Renderer: HTML layout-preserving translation, plain-text translation, or original
            if activeTranslation != nil,
               store.translationDisplayMode != .original,
               let renderedHtml = activeTranslatedHtml,
               !renderedHtml.isEmpty {
                EmailWebView(
                    html: renderedHtml,
                    allowRemote: detail.remoteAllowed,
                    forceLightPaper: effectiveForceLightPaper,
                    zoomLevel: store.readerZoom,
                    maxContentWidth: store.readerWidthMode.maxContentWidth,
                    mismatchedLinks: detail.security.mismatchedLinks,
                    onInterceptSuspiciousLink: { warning in
                        pendingSuspiciousLink = warning
                    }
                )
                .frame(minWidth: 0, maxWidth: .infinity, minHeight: 0, maxHeight: .infinity)
            } else if let translation = activeTranslation,
                      store.translationDisplayMode != .original {
                if store.translationDisplayMode == .bilingual {
                    bilingualBodyView(translation: translation)
                        .frame(minWidth: 0, maxWidth: .infinity, minHeight: 0, maxHeight: .infinity)
                } else {
                    translatedBodyView(translation: translation)
                        .frame(minWidth: 0, maxWidth: .infinity, minHeight: 0, maxHeight: .infinity)
                }
            } else if let html = detail.sanitizedHtml, !html.isEmpty {
                EmailWebView(
                    html: html,
                    allowRemote: detail.remoteAllowed,
                    forceLightPaper: effectiveForceLightPaper,
                    zoomLevel: store.readerZoom,
                    maxContentWidth: store.readerWidthMode.maxContentWidth,
                    mismatchedLinks: detail.security.mismatchedLinks,
                    onInterceptSuspiciousLink: { warning in
                        pendingSuspiciousLink = warning
                    }
                )
                .frame(minWidth: 0, maxWidth: .infinity, minHeight: 0, maxHeight: .infinity)
            } else {
                ScrollView {
                    Text(detail.textBody)
                        .font(.system(size: round(14 * store.readerZoom)))
                        .foregroundStyle(palette.inkPrimary)
                        .lineSpacing(5)
                        .textSelection(.enabled)
                        .frame(maxWidth: store.readerWidthMode.maxContentWidth ?? .infinity, alignment: .leading)
                        .padding(.horizontal, PlumeMetrics.space6)
                        .padding(.vertical, PlumeMetrics.space5)
                        .frame(maxWidth: .infinity, alignment: .center)
                }
                .frame(minWidth: 0, maxWidth: .infinity, minHeight: 0, maxHeight: .infinity)
            }

            if !isDraftDetail(detail) {
                QuickReplyBarView(
                    store: store,
                    detail: detail,
                    onExpandToCompose: { replyAll, body in
                        store.expandQuickReplyToCompose(detail: detail, replyAll: replyAll, body: body)
                        openWindow(id: "compose")
                    }
                )
            }
        }
        .frame(minWidth: 0, maxWidth: .infinity, minHeight: 0, maxHeight: .infinity, alignment: .top)
        .background(palette.canvasDetail)
    }

    // MARK: - Top Decoupled Action Bar

    private func detailActionBar(
        _ detail: MessageDetail,
        showingHtmlBody: Bool,
        effectiveForceLightPaper: Bool,
        autoRecommendedLightPaper: Bool,
        hasHiddenStructuredCards: Bool
    ) -> some View {
        HStack(spacing: PlumeMetrics.space1) {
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

            actionBarDivider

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
                    customSnoozeDate = detail.summary.snoozeUntilTs.map { Date(timeIntervalSince1970: TimeInterval($0)) } ?? tomorrowNineAm()
                    showSnoozePopover.toggle()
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

            Spacer(minLength: PlumeMetrics.space2)

            // Cluster 3: Intelligence & View (Twin Morphing Capsules)
            let isTranslationExpanded = store.showTranslationBar && expandedTopCapsule != .ai
            let isAiExpanded = expandedTopCapsule == .ai
                || (store.showAiPanel && !store.showTranslationBar && expandedTopCapsule == nil)

            if isTranslationExpanded {
                inlineTranslationCapsule(detail)
                    .transition(
                        reduceMotion
                            ? .opacity
                            : .opacity.combined(with: .scale(scale: 0.96, anchor: .trailing))
                    )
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
                    .transition(
                        reduceMotion
                            ? .opacity
                            : .opacity.combined(with: .scale(scale: 0.96, anchor: .trailing))
                    )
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

            if palette.isDark && showingHtmlBody {
                PlumeIconButton(
                    systemImage: effectiveForceLightPaper ? "moon.stars" : "doc.plaintext",
                    label: store.l(effectiveForceLightPaper ? "detail.html.adaptive_dark" : "detail.html.light_paper"),
                    isActive: effectiveForceLightPaper,
                    activeTint: palette.accentPrimary,
                    iconSize: 12,
                    helpText: store.l("detail.html.paper_toggle_help")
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
            }

            ExportToolbarMenuButton(
                helpText: store.l("export.menu"),
                printTitle: store.l("export.print"),
                printHelpText: store.l("export.print_help"),
                pdfTitle: store.l("export.pdf"),
                markdownTitle: store.l("export.markdown"),
                markdownThreadTitle: store.l("export.markdown_thread"),
                emlTitle: store.l("export.eml"),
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
                }
            )
        }
        .animation(PlumeMotion.adaptive(PlumeMotion.snappy, reduceMotion: reduceMotion), value: store.showTranslationBar)
        .animation(PlumeMotion.adaptive(PlumeMotion.snappy, reduceMotion: reduceMotion), value: expandedTopCapsule)
        .animation(PlumeMotion.adaptive(PlumeMotion.snappy, reduceMotion: reduceMotion), value: store.showAiPanel)
        .padding(.horizontal, PlumeMetrics.space5)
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
    }

    private var actionBarDivider: some View {
        Rectangle()
            .fill(palette.borderSubtle)
            .frame(width: 1, height: 14)
            .padding(.horizontal, PlumeMetrics.space1)
    }

    // MARK: - Editorial Subject & Sender Header

    private func detailHeader(_ detail: MessageDetail) -> some View {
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
                        .help(store.l(isVipSender ? "vip.button.remove_help" : "vip.button.add_help"))
                        .accessibilityLabel(store.l(isVipSender ? "vip.action.remove" : "vip.action.add"))

                        securityShieldPillButton(detail)

                        Text("<\(detail.summary.from.address)>")
                            .plumeFont(PlumeTypography.caption)
                            .foregroundStyle(palette.inkTertiary)
                            .lineLimit(1)
                            .truncationMode(.middle)
                    }

                    recipientSummaryView(recipients)
                }

                Spacer(minLength: PlumeMetrics.space3)

                Text(
                    detail.summary.date.formatted(
                        Date.FormatStyle(date: .abbreviated, time: .shortened, locale: store.effectiveLocale)
                    )
                )
                .plumeFont(PlumeTypography.timestamp)
                .foregroundStyle(palette.inkTertiary)
                .fixedSize()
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

    @ViewBuilder
    private func recipientSummaryView(_ recipients: [EmailAddress]) -> some View {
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

    // MARK: - Cohesive Atelier Cards

    private func triageSourceLabel(for source: String?) -> String {
        switch source {
        case "ai":
            return store.l("triage.source.ai")
        case "sender_pref":
            return store.l("triage.source.sender_pref")
        case "manual":
            return store.l("triage.source.manual")
        default:
            return store.l("triage.source.rule")
        }
    }

    private func triageBanner(_ detail: MessageDetail) -> some View {
        let isPromo = detail.summary.category == .promotions
        let tint = isPromo ? palette.accentWarning : palette.accentAi
        let iconName = isPromo ? "tag.fill" : "newspaper.fill"
        let categoryTitle = detail.summary.category.localizedTitle(localeCode: store.effectiveLocaleCode)
        let sourceLabel = triageSourceLabel(for: detail.summary.categorySource)
        let normalizedSender = SenderPreference.normalizedAddress(detail.summary.from.address)
        let isAlreadyUnsubscribed = store.senderPreference(for: detail.summary.from.address)?.unsubscribedAtTs != nil
        let isUnsubscribingThisSender = store.isUnsubscribingSender.map(SenderPreference.normalizedAddress) == normalizedSender

        return PlumeGlassCard(
            cornerRadius: PlumeMetrics.radiusMd,
            padding: EdgeInsets(top: 10, leading: 14, bottom: 10, trailing: 14),
            elevation: .flat,
            accentBarColor: tint,
            tint: tint
        ) {
            HStack(spacing: PlumeMetrics.space2 + 2) {
                Image(systemName: iconName)
                    .font(.system(size: 13, weight: .semibold))
                    .foregroundStyle(tint)

                Text(store.lf("triage.banner.classified_by", categoryTitle, sourceLabel))
                    .plumeFont(PlumeTypography.caption)
                    .fontWeight(.medium)
                    .foregroundStyle(palette.inkPrimary)
                    .lineLimit(1)
                    .truncationMode(.tail)

                Spacer(minLength: PlumeMetrics.space2)

                HStack(spacing: 6) {
                    if detail.summary.hasUnsubscribeAction {
                        if isAlreadyUnsubscribed {
                            HStack(spacing: 4) {
                                Image(systemName: "checkmark.circle.fill")
                                    .font(.system(size: 10.5, weight: .semibold))
                                Text(store.l("subscriptions.badge.unsubscribed"))
                                    .plumeFont(PlumeTypography.caption)
                                    .fontWeight(.semibold)
                                    .lineLimit(1)
                            }
                            .foregroundStyle(palette.accentSuccess)
                            .padding(.horizontal, 8)
                            .padding(.vertical, 5)
                            .background(
                                PlumeMetrics.roundedShape(PlumeMetrics.radiusSm)
                                    .fill(palette.accentSuccessSoft)
                            )
                            .overlay(
                                PlumeMetrics.roundedShape(PlumeMetrics.radiusSm)
                                    .strokeBorder(palette.accentSuccess.opacity(0.24), lineWidth: 1)
                            )
                            .fixedSize(horizontal: true, vertical: false)
                            .layoutPriority(1)
                        } else {
                            PlumeSubtlePillButton(
                                title: store.l("subscriptions.action.unsubscribe"),
                                systemImage: detail.summary.unsubscribeOneClick ? "bolt.fill" : "hand.raised.fill",
                                horizontalPadding: 8,
                                isLoading: isUnsubscribingThisSender,
                                isDisabled: store.isUnsubscribingSender != nil
                            ) {
                                Task {
                                    await store.unsubscribeSender(
                                        senderAddr: detail.summary.from.address,
                                        messageId: detail.summary.id,
                                        archiveExisting: false
                                    )
                                }
                            }
                            .fixedSize(horizontal: true, vertical: false)
                            .layoutPriority(1)
                        }
                    }

                    PlumeSubtlePillButton(
                        title: store.l(
                            store.isClassifyingMessage ? "triage.action.ai_classifying" : "triage.action.ai_reclassify"
                        ),
                        systemImage: "sparkles",
                        horizontalPadding: 8,
                        isDisabled: store.isClassifyingMessage
                    ) {
                        Task { await store.runAiClassify(messageId: detail.summary.id) }
                    }
                    .fixedSize(horizontal: true, vertical: false)
                    .layoutPriority(1)

                    PlumeSubtlePillButton(
                        title: store.l("triage.banner.rescue_button"),
                        prominentTint: tint,
                        horizontalPadding: 8,
                        isDisabled: store.isClassifyingMessage
                    ) {
                        Task {
                            await store.setMessageCategory(
                                messageId: detail.summary.id,
                                category: .primary,
                                applyToSender: true
                            )
                        }
                    }
                    .fixedSize(horizontal: true, vertical: false)
                    .layoutPriority(1)
                }
            }
        }
    }

    private func snoozeStatusBanner(_ detail: MessageDetail, untilTs: Int64) -> some View {
        let formatted = ReminderTimeFormatter.compactLabel(
            until: Date(timeIntervalSince1970: TimeInterval(untilTs)),
            localeCode: store.effectiveLocaleCode
        )
        return PlumeGlassCard(
            cornerRadius: PlumeMetrics.radiusMd,
            padding: EdgeInsets(top: 10, leading: 14, bottom: 10, trailing: 14),
            elevation: .flat,
            accentBarColor: palette.accentAi,
            tint: palette.accentAi
        ) {
            HStack(spacing: PlumeMetrics.space3 - 2) {
                Image(systemName: "clock.fill")
                    .font(.system(size: 13, weight: .semibold))
                    .foregroundStyle(palette.accentAi)

                Text(store.lf("snooze.banner_until", formatted))
                    .plumeFont(PlumeTypography.caption)
                    .fontWeight(.medium)
                    .foregroundStyle(palette.inkPrimary)
                    .fixedSize(horizontal: false, vertical: true)

                Spacer(minLength: PlumeMetrics.space2)

                HStack(spacing: 6) {
                    PlumeSubtlePillButton(title: store.l("action.reschedule")) {
                        showCustomSnoozePicker = true
                        customSnoozeDate = Date(timeIntervalSince1970: TimeInterval(untilTs))
                        showSnoozePopover = true
                    }
                    PlumeSubtlePillButton(
                        title: store.l("action.unsnooze"),
                        prominentTint: palette.accentAi
                    ) {
                        Task { await store.unsnoozeMessage(detail.summary) }
                    }
                }
            }
        }
    }

    private func followUpStatusBanner(_ detail: MessageDetail, remindAtTs: Int64) -> some View {
        let formatted = ReminderTimeFormatter.compactLabel(
            until: Date(timeIntervalSince1970: TimeInterval(remindAtTs)),
            localeCode: store.effectiveLocaleCode
        )
        return PlumeGlassCard(
            cornerRadius: PlumeMetrics.radiusMd,
            padding: EdgeInsets(top: 10, leading: 14, bottom: 10, trailing: 14),
            elevation: .flat,
            accentBarColor: palette.accentWarning,
            tint: palette.accentWarning
        ) {
            HStack(spacing: PlumeMetrics.space3 - 2) {
                Image(systemName: "bell.badge.fill")
                    .font(.system(size: 13, weight: .semibold))
                    .foregroundStyle(palette.accentWarning)

                Text(store.lf("followup.banner_until", formatted))
                    .plumeFont(PlumeTypography.caption)
                    .fontWeight(.medium)
                    .foregroundStyle(palette.inkPrimary)
                    .fixedSize(horizontal: false, vertical: true)

                Spacer(minLength: PlumeMetrics.space2)

                HStack(spacing: 6) {
                    PlumeSubtlePillButton(title: store.l("action.reschedule")) {
                        showCustomFollowUpPicker = true
                        customFollowUpDate = Date(timeIntervalSince1970: TimeInterval(remindAtTs))
                        showFollowUpPopover = true
                    }
                    PlumeSubtlePillButton(title: store.l("action.cancel_follow_up")) {
                        Task { await store.dismissFollowUp(detail.summary) }
                    }
                }
            }
        }
    }

    private func snoozePickerPopover(_ detail: MessageDetail) -> some View {
        VStack(alignment: .leading, spacing: PlumeMetrics.space2 + 2) {
            HStack(spacing: 6) {
                Image(systemName: "clock.fill")
                    .font(.system(size: 11.5, weight: .semibold))
                    .foregroundStyle(palette.accentAi)
                Text(store.l("action.snooze"))
                    .plumeFont(PlumeTypography.caption)
                    .fontWeight(.semibold)
                    .foregroundStyle(palette.inkPrimary)
                Spacer()
                PlumeKeycapBadge(text: "H")
            }

            VStack(spacing: 4) {
                reminderPresetRow(icon: "hourglass", title: store.l("snooze.1h"), accent: palette.accentAi) {
                    showSnoozePopover = false
                    Task { await store.snoozeMessage(detail.summary, hours: 1) }
                }
                reminderPresetRow(icon: "sun.max", title: store.l("snooze.4h"), accent: palette.accentAi) {
                    showSnoozePopover = false
                    Task { await store.snoozeMessage(detail.summary, hours: 4) }
                }
                reminderPresetRow(icon: "sunrise", title: store.l("snooze.tomorrow_9am"), accent: palette.accentAi) {
                    showSnoozePopover = false
                    Task { await store.snoozeMessage(detail.summary, until: tomorrowNineAm()) }
                }
                reminderPresetRow(icon: "calendar", title: store.l("snooze.next_week_short"), accent: palette.accentAi) {
                    showSnoozePopover = false
                    Task { await store.snoozeMessage(detail.summary, hours: 168) }
                }
            }

            Rectangle()
                .fill(palette.borderSubtle)
                .frame(height: 1)

            Button {
                showCustomSnoozePicker.toggle()
            } label: {
                HStack(spacing: 6) {
                    Image(systemName: "calendar.badge.clock")
                        .font(.system(size: 11.5, weight: .medium))
                        .foregroundStyle(palette.accentAi)
                    Text(store.l("snooze.custom_time"))
                        .plumeFont(PlumeTypography.caption)
                        .fontWeight(.medium)
                        .foregroundStyle(palette.inkPrimary)
                    Spacer()
                    Image(systemName: showCustomSnoozePicker ? "chevron.up" : "chevron.down")
                        .font(.system(size: 9.5, weight: .semibold))
                        .foregroundStyle(palette.inkTertiary)
                }
                .padding(.horizontal, 8)
                .padding(.vertical, 5)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)

            if showCustomSnoozePicker {
                VStack(alignment: .trailing, spacing: PlumeMetrics.space2) {
                    DatePicker(
                        "",
                        selection: $customSnoozeDate,
                        in: Date().addingTimeInterval(300)...,
                        displayedComponents: [.date, .hourAndMinute]
                    )
                    .labelsHidden()
                    .datePickerStyle(.compact)
                    .frame(maxWidth: .infinity, alignment: .leading)

                    PlumeSubtlePillButton(
                        title: store.l("snooze.confirm_custom"),
                        prominentTint: palette.accentAi
                    ) {
                        showSnoozePopover = false
                        Task { await store.snoozeMessage(detail.summary, until: customSnoozeDate) }
                    }
                }
                .padding(.horizontal, 6)
            }

            if detail.summary.snoozeUntilTs != nil {
                Rectangle()
                    .fill(palette.borderSubtle)
                    .frame(height: 1)

                reminderPresetRow(
                    icon: "bell.slash",
                    title: store.l("action.unsnooze"),
                    accent: palette.accentDanger
                ) {
                    showSnoozePopover = false
                    Task { await store.unsnoozeMessage(detail.summary) }
                }
            }
        }
        .padding(PlumeMetrics.space3 + 2)
        .frame(width: 268)
        .presentationBackground(palette.surfaceCard)
    }

    private func followUpPickerPopover(_ detail: MessageDetail) -> some View {
        VStack(alignment: .leading, spacing: PlumeMetrics.space2 + 2) {
            HStack(spacing: 6) {
                Image(systemName: "bell.badge.fill")
                    .font(.system(size: 11.5, weight: .semibold))
                    .foregroundStyle(palette.accentWarning)
                Text(store.l("action.follow_up"))
                    .plumeFont(PlumeTypography.caption)
                    .fontWeight(.semibold)
                    .foregroundStyle(palette.inkPrimary)
                Spacer()
            }

            VStack(spacing: 4) {
                reminderPresetRow(icon: "1.circle", title: store.l("followup.1d"), accent: palette.accentWarning) {
                    showFollowUpPopover = false
                    Task { await store.setFollowUp(detail.summary, days: 1) }
                }
                reminderPresetRow(icon: "3.circle", title: store.l("followup.3d"), accent: palette.accentWarning) {
                    showFollowUpPopover = false
                    Task { await store.setFollowUp(detail.summary, days: 3) }
                }
                reminderPresetRow(icon: "7.circle", title: store.l("followup.7d"), accent: palette.accentWarning) {
                    showFollowUpPopover = false
                    Task { await store.setFollowUp(detail.summary, days: 7) }
                }
            }

            Rectangle()
                .fill(palette.borderSubtle)
                .frame(height: 1)

            Button {
                showCustomFollowUpPicker.toggle()
            } label: {
                HStack(spacing: 6) {
                    Image(systemName: "calendar.badge.clock")
                        .font(.system(size: 11.5, weight: .medium))
                        .foregroundStyle(palette.accentWarning)
                    Text(store.l("followup.custom_time"))
                        .plumeFont(PlumeTypography.caption)
                        .fontWeight(.medium)
                        .foregroundStyle(palette.inkPrimary)
                    Spacer()
                    Image(systemName: showCustomFollowUpPicker ? "chevron.up" : "chevron.down")
                        .font(.system(size: 9.5, weight: .semibold))
                        .foregroundStyle(palette.inkTertiary)
                }
                .padding(.horizontal, 8)
                .padding(.vertical, 5)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)

            if showCustomFollowUpPicker {
                VStack(alignment: .trailing, spacing: PlumeMetrics.space2) {
                    DatePicker(
                        "",
                        selection: $customFollowUpDate,
                        in: Date().addingTimeInterval(300)...,
                        displayedComponents: [.date, .hourAndMinute]
                    )
                    .labelsHidden()
                    .datePickerStyle(.compact)
                    .frame(maxWidth: .infinity, alignment: .leading)

                    PlumeSubtlePillButton(
                        title: store.l("followup.confirm_custom"),
                        prominentTint: palette.accentWarning
                    ) {
                        showFollowUpPopover = false
                        Task { await store.setFollowUp(detail.summary, until: customFollowUpDate) }
                    }
                }
                .padding(.horizontal, 6)
            }

            if detail.summary.followUpAtTs != nil {
                Rectangle()
                    .fill(palette.borderSubtle)
                    .frame(height: 1)

                reminderPresetRow(
                    icon: "bell.slash",
                    title: store.l("action.cancel_follow_up"),
                    accent: palette.accentDanger
                ) {
                    showFollowUpPopover = false
                    Task { await store.dismissFollowUp(detail.summary) }
                }
            }
        }
        .padding(PlumeMetrics.space3 + 2)
        .frame(width: 268)
        .presentationBackground(palette.surfaceCard)
    }

    private func reminderPresetRow(
        icon: String,
        title: String,
        accent: Color,
        action: @escaping () -> Void
    ) -> some View {
        Button(action: action) {
            HStack(spacing: 8) {
                Image(systemName: icon)
                    .font(.system(size: 11.5, weight: .semibold))
                    .foregroundStyle(accent)
                    .frame(width: 14)
                Text(title)
                    .plumeFont(PlumeTypography.caption)
                    .fontWeight(.medium)
                    .foregroundStyle(palette.inkPrimary)
                    .lineLimit(1)
                Spacer()
            }
            .padding(.horizontal, 8)
            .padding(.vertical, 6)
            .background(
                PlumeMetrics.roundedShape(PlumeMetrics.radiusSm)
                    .fill(palette.surfaceSubtle)
            )
            .overlay(
                PlumeMetrics.roundedShape(PlumeMetrics.radiusSm)
                    .strokeBorder(palette.borderSubtle, lineWidth: 1)
            )
            .contentShape(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm))
        }
        .buttonStyle(PlumePressButtonStyle(pressedScale: 0.97))
    }

    private func otpBanner(code: String, service: String?) -> some View {
        let isCopied = copiedOtpCode == code

        return PlumeGlassCard(
            cornerRadius: PlumeMetrics.radiusMd,
            padding: EdgeInsets(top: 11, leading: 14, bottom: 11, trailing: 14),
            elevation: .card,
            accentBarColor: palette.accentOtp,
            tint: palette.accentOtp
        ) {
            HStack(spacing: PlumeMetrics.space3) {
                ZStack {
                    PlumeMetrics.roundedShape(PlumeMetrics.radiusSm + 2)
                        .fill(palette.accentOtpSoft)
                        .frame(width: 34, height: 34)
                    Image(systemName: "key.fill")
                        .font(.system(size: 14, weight: .semibold))
                        .foregroundStyle(palette.accentOtp)
                }

                VStack(alignment: .leading, spacing: 2) {
                    Text(service.map { store.lf("otp.banner_service", $0) } ?? store.l("otp.banner_detected"))
                        .plumeFont(PlumeTypography.caption)
                        .fontWeight(.medium)
                        .foregroundStyle(palette.inkSecondary)

                    Text(code)
                        .plumeFont(PlumeTypography.otpCode)
                        .foregroundStyle(palette.inkPrimary)
                        .textSelection(.enabled)
                }

                Spacer(minLength: PlumeMetrics.space2)

                Button {
                    store.copyOtp(code)
                    triggerOtpCopiedFeedback(for: code)
                } label: {
                    HStack(spacing: 6) {
                        Image(systemName: isCopied ? "checkmark" : "doc.on.doc")
                            .font(.system(size: 11.5, weight: .semibold))
                        Text(store.l(isCopied ? "action.copied" : "action.copy_code"))
                            .plumeFont(PlumeTypography.caption)
                            .fontWeight(.semibold)
                    }
                    .foregroundStyle(palette.inkOnAccent)
                    .padding(.horizontal, PlumeMetrics.space3)
                    .padding(.vertical, 6)
                    .background(
                        PlumeMetrics.roundedShape(PlumeMetrics.radiusSm)
                            .fill(
                                isCopied
                                    ? palette.accentSuccess
                                    : (palette.isDark ? Color(red: 0.055, green: 0.580, blue: 0.518) : palette.accentOtp)
                            )
                    )
                    .animation(PlumeMotion.adaptive(PlumeMotion.snappy, reduceMotion: reduceMotion), value: isCopied)
                }
                .buttonStyle(PlumePressButtonStyle())
            }
        }
    }

    private func triggerOtpCopiedFeedback(for code: String) {
        copiedOtpResetTask?.cancel()
        PlumeMotion.perform(PlumeMotion.snappy, reduceMotion: reduceMotion) {
            copiedOtpCode = code
        }
        copiedOtpResetTask = Task { @MainActor in
            try? await Task.sleep(for: .seconds(2))
            guard !Task.isCancelled else { return }
            PlumeMotion.perform(PlumeMotion.snappy, reduceMotion: reduceMotion) {
                if copiedOtpCode == code {
                    copiedOtpCode = nil
                }
            }
        }
    }

    private func securityWarningBanner(_ detail: MessageDetail) -> some View {
        let report = detail.security
        let isHigh = report.riskLevel == .high
        let accent = isHigh ? palette.accentDanger : palette.accentWarning
        let punycodeSignals = report.signals.filter {
            $0.kind == .punycodeOrHomograph && !$0.detail.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
        }
        let hasTechnicalDetails = !(report.replyTo ?? "").isEmpty
            || !report.mismatchedLinks.isEmpty
            || !report.trackerHosts.isEmpty
            || !punycodeSignals.isEmpty

        var seenKinds: Set<SecuritySignalKind> = []
        let uniqueSignals = report.signals.filter { seenKinds.insert($0.kind).inserted }

        return PlumeGlassCard(
            cornerRadius: PlumeMetrics.radiusMd,
            padding: EdgeInsets(top: 11, leading: 14, bottom: 11, trailing: 14),
            elevation: .flat,
            accentBarColor: accent,
            tint: accent
        ) {
            VStack(alignment: .leading, spacing: PlumeMetrics.space2) {
                HStack(alignment: .center, spacing: PlumeMetrics.space2 + 2) {
                    Image(systemName: isHigh ? "exclamationmark.shield.fill" : "shield.lefthalf.filled")
                        .font(.system(size: 13.5, weight: .semibold))
                        .foregroundStyle(accent)

                    Text(store.l(isHigh ? "security.banner.high_title" : "security.banner.caution_title"))
                        .plumeFont(PlumeTypography.callout)
                        .fontWeight(.semibold)
                        .foregroundStyle(palette.inkPrimary)
                        .lineLimit(1)
                        .truncationMode(.tail)

                    if let applied = report.appliedPolicy, let dom = report.policyDomain {
                        policyStatusBadge(level: applied, domain: dom)
                    }

                    Spacer(minLength: PlumeMetrics.space2)

                    if report.auth.hasAnyResult {
                        HStack(spacing: 5) {
                            if report.auth.spf != .none {
                                authStatusPill(label: "SPF", status: report.auth.spf)
                            }
                            if report.auth.dkim != .none {
                                authStatusPill(label: "DKIM", status: report.auth.dkim)
                            }
                            if report.auth.dmarc != .none {
                                authStatusPill(label: "DMARC", status: report.auth.dmarc)
                            }
                        }
                        .fixedSize(horizontal: true, vertical: false)
                    }
                }

                if !uniqueSignals.isEmpty {
                    VStack(alignment: .leading, spacing: 4) {
                        ForEach(uniqueSignals) { signal in
                            HStack(alignment: .firstTextBaseline, spacing: 7) {
                                Circle()
                                    .fill(signal.severity == .high ? palette.accentDanger : palette.accentWarning)
                                    .frame(width: 4.5, height: 4.5)
                                    .offset(y: -1)
                                Text(signal.kind.localizedDescription(localeCode: store.effectiveLocaleCode))
                                    .plumeFont(PlumeTypography.caption)
                                    .foregroundStyle(palette.inkSecondary)
                                    .fixedSize(horizontal: false, vertical: true)
                            }
                        }
                    }
                    .padding(.leading, 2)
                }

                if hasTechnicalDetails {
                    Button {
                        PlumeMotion.perform(PlumeMotion.snappy, reduceMotion: reduceMotion) {
                            showSecurityDetails.toggle()
                        }
                    } label: {
                        HStack(spacing: 4) {
                            Text(store.l(showSecurityDetails ? "security.banner.hide_details" : "security.banner.show_details"))
                                .plumeFont(PlumeTypography.timestamp)
                                .fontWeight(.medium)
                            Image(systemName: showSecurityDetails ? "chevron.up" : "chevron.down")
                                .font(.system(size: 9, weight: .semibold))
                        }
                        .foregroundStyle(accent)
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .focusEffectDisabled()

                    if showSecurityDetails {
                        VStack(alignment: .leading, spacing: 5) {
                            if let replyTo = report.replyTo, !replyTo.isEmpty {
                                HStack(alignment: .firstTextBaseline, spacing: 6) {
                                    Text(store.l("security.details.reply_to"))
                                        .plumeFont(PlumeTypography.timestamp)
                                        .fontWeight(.semibold)
                                        .foregroundStyle(palette.inkTertiary)
                                    Text(replyTo)
                                        .font(.system(size: 11, design: .monospaced))
                                        .foregroundStyle(palette.inkSecondary)
                                        .textSelection(.enabled)
                                }
                            }
                            if !report.mismatchedLinks.isEmpty {
                                VStack(alignment: .leading, spacing: 2) {
                                    Text(store.l("security.details.mismatched_links"))
                                        .plumeFont(PlumeTypography.timestamp)
                                        .fontWeight(.semibold)
                                        .foregroundStyle(palette.inkTertiary)
                                    ForEach(report.mismatchedLinks) { link in
                                        Text("\(link.displayHost) → \(link.targetHost)")
                                            .font(.system(size: 11, design: .monospaced))
                                            .foregroundStyle(palette.inkSecondary)
                                            .textSelection(.enabled)
                                    }
                                }
                            }
                            if !punycodeSignals.isEmpty {
                                VStack(alignment: .leading, spacing: 2) {
                                    Text(store.l("security.details.punycode_domains"))
                                        .plumeFont(PlumeTypography.timestamp)
                                        .fontWeight(.semibold)
                                        .foregroundStyle(palette.inkTertiary)
                                    ForEach(punycodeSignals) { signal in
                                        Text(signal.detail)
                                            .font(.system(size: 11, design: .monospaced))
                                            .foregroundStyle(palette.inkSecondary)
                                            .textSelection(.enabled)
                                    }
                                }
                            }
                            if !report.trackerHosts.isEmpty {
                                HStack(alignment: .firstTextBaseline, spacing: 6) {
                                    Text(store.l("security.details.trackers"))
                                        .plumeFont(PlumeTypography.timestamp)
                                        .fontWeight(.semibold)
                                        .foregroundStyle(palette.inkTertiary)
                                    Text(report.trackerHosts.joined(separator: ", "))
                                        .font(.system(size: 11, design: .monospaced))
                                        .foregroundStyle(palette.inkSecondary)
                                        .textSelection(.enabled)
                                }
                            }
                        }
                        .padding(.horizontal, 10)
                        .padding(.vertical, 8)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .background(
                            PlumeMetrics.roundedShape(PlumeMetrics.radiusSm)
                                .fill(palette.surfaceSubtle.opacity(0.65))
                        )
                        .overlay(
                            PlumeMetrics.roundedShape(PlumeMetrics.radiusSm)
                                .strokeBorder(palette.borderSubtle, lineWidth: 1)
                        )
                        .transition(PlumeMotion.revealTransition(edge: .top, reduceMotion: reduceMotion))
                    }
                }
            }
        }
    }

    private func policyColor(for level: DomainTrustLevel) -> Color {
        switch level {
        case .trusted: return palette.accentSuccess
        case .suspicious: return palette.accentWarning
        case .blocked: return palette.accentDanger
        }
    }

    private func policySoftBackground(for level: DomainTrustLevel) -> Color {
        switch level {
        case .trusted: return palette.accentSuccessSoft
        case .suspicious: return palette.accentWarningSoft
        case .blocked: return palette.accentDangerSoft
        }
    }

    private func policyStatusBadge(level: DomainTrustLevel, domain: String) -> some View {
        let fg = policyColor(for: level)
        let bg = policySoftBackground(for: level)
        return HStack(spacing: 4) {
            Image(systemName: level.symbolName)
                .font(.system(size: 9.5, weight: .semibold))
            Text(
                store.lf(
                    "security.policy.badge.applied",
                    level.localizedTitle(localeCode: store.effectiveLocaleCode),
                    domain
                )
            )
            .plumeFont(PlumeTypography.timestamp)
            .fontWeight(.semibold)
            .lineLimit(1)
        }
        .foregroundStyle(fg)
        .padding(.horizontal, 7)
        .padding(.vertical, 2.5)
        .background(PlumeMetrics.roundedShape(PlumeMetrics.radiusXs).fill(bg))
        .overlay(
            PlumeMetrics.roundedShape(PlumeMetrics.radiusXs)
                .strokeBorder(fg.opacity(0.24), lineWidth: 1)
        )
        .fixedSize(horizontal: true, vertical: false)
    }

    private func securityShieldPillButton(_ detail: MessageDetail) -> some View {
        let report = detail.security
        let (icon, tint, softBg): (String, Color, Color) = {
            if report.riskLevel == .high || report.appliedPolicy == .blocked {
                return ("exclamationmark.shield.fill", palette.accentDanger, palette.accentDangerSoft)
            }
            if report.riskLevel == .caution || report.appliedPolicy == .suspicious {
                return ("shield.lefthalf.filled", palette.accentWarning, palette.accentWarningSoft)
            }
            if report.appliedPolicy == .trusted {
                return ("checkmark.shield.fill", palette.accentSuccess, palette.accentSuccessSoft)
            }
            return ("lock.shield", palette.inkTertiary, palette.surfaceSubtle)
        }()

        return Button {
            showSecurityShieldPopover.toggle()
        } label: {
            HStack(spacing: 3.5) {
                Image(systemName: icon)
                    .font(.system(size: 9.5, weight: .semibold))
                if let applied = report.appliedPolicy {
                    Text(applied.localizedTitle(localeCode: store.effectiveLocaleCode))
                        .font(.system(size: 10, weight: .semibold))
                        .lineLimit(1)
                }
            }
            .foregroundStyle(tint)
            .padding(.horizontal, report.appliedPolicy != nil ? 6.5 : 5)
            .padding(.vertical, 2)
            .background(Capsule().fill(softBg))
            .overlay(
                Capsule().strokeBorder(
                    report.appliedPolicy != nil || report.riskLevel != .none
                        ? tint.opacity(0.32)
                        : palette.borderSubtle,
                    lineWidth: 0.75
                )
            )
        }
        .buttonStyle(PlumePressButtonStyle())
        .focusEffectDisabled()
        .help(store.l("security.policy.shield.title"))
        .popover(isPresented: $showSecurityShieldPopover, arrowEdge: .bottom) {
            securityShieldPopoverContent(detail)
        }
    }

    private func securityShieldPopoverContent(_ detail: MessageDetail) -> some View {
        let report = detail.security
        let senderDomain = DomainTrustPolicyHelper.extractSenderDomain(from: detail.summary.from.address)
            .flatMap { DomainTrustPolicyHelper.normalizeDomainInput($0) }
        let targetDomain = report.policyDomain ?? senderDomain

        return VStack(alignment: .leading, spacing: 12) {
            HStack(spacing: 8) {
                Image(systemName: "lock.shield.fill")
                    .font(.system(size: 14, weight: .semibold))
                    .foregroundStyle(palette.accentPrimary)
                Text(store.l("security.policy.shield.title"))
                    .plumeFont(PlumeTypography.cardTitle)
                    .foregroundStyle(palette.inkPrimary)
                Spacer()
                if isUpdatingDomainPolicy {
                    ProgressView()
                        .controlSize(.small)
                }
            }

            if report.auth.hasAnyResult {
                VStack(alignment: .leading, spacing: 6) {
                    Text(store.l("security.policy.shield.auth_title"))
                        .plumeFont(PlumeTypography.timestamp)
                        .fontWeight(.semibold)
                        .foregroundStyle(palette.inkTertiary)
                    HStack(spacing: 6) {
                        if report.auth.spf != .none {
                            authStatusPill(label: "SPF", status: report.auth.spf)
                        }
                        if report.auth.dkim != .none {
                            authStatusPill(label: "DKIM", status: report.auth.dkim)
                        }
                        if report.auth.dmarc != .none {
                            authStatusPill(label: "DMARC", status: report.auth.dmarc)
                        }
                    }
                }
            }

            HStack(spacing: 6) {
                Image(systemName: report.blockedTrackerCount > 0 ? "eye.slash.fill" : "checkmark.circle")
                    .font(.system(size: 11.5, weight: .semibold))
                    .foregroundStyle(report.blockedTrackerCount > 0 ? palette.accentDanger : palette.accentSuccess)
                Text(
                    report.blockedTrackerCount > 0
                        ? store.lf("security.policy.shield.trackers_blocked", Int64(report.blockedTrackerCount))
                        : store.l("security.policy.shield.trackers_none")
                )
                .plumeFont(PlumeTypography.caption)
                .foregroundStyle(palette.inkSecondary)
            }

            if let domain = targetDomain {
                Divider()

                VStack(alignment: .leading, spacing: 8) {
                    Text(store.lf("security.policy.shield.domain_title", domain))
                        .plumeFont(PlumeTypography.timestamp)
                        .fontWeight(.semibold)
                        .foregroundStyle(palette.inkTertiary)

                    if let applied = report.appliedPolicy, let matchedDom = report.policyDomain {
                        policyStatusBadge(level: applied, domain: matchedDom)
                    } else {
                        Text(store.l("security.policy.shield.no_policy"))
                            .plumeFont(PlumeTypography.caption)
                            .foregroundStyle(palette.inkSecondary)
                    }

                    HStack(spacing: 6) {
                        domainPolicyQuickActionButton(
                            title: store.l("security.policy.action.trust"),
                            level: .trusted,
                            isActive: report.appliedPolicy == .trusted,
                            domain: domain,
                            detail: detail
                        )
                        domainPolicyQuickActionButton(
                            title: store.l("security.policy.action.suspicious"),
                            level: .suspicious,
                            isActive: report.appliedPolicy == .suspicious,
                            domain: domain,
                            detail: detail
                        )
                        domainPolicyQuickActionButton(
                            title: store.l("security.policy.action.block"),
                            level: .blocked,
                            isActive: report.appliedPolicy == .blocked,
                            domain: domain,
                            detail: detail
                        )
                    }

                    if let matchedDom = report.policyDomain {
                        Button(role: .destructive) {
                            Task {
                                await removeDomainPolicy(domain: matchedDom, detail: detail)
                            }
                        } label: {
                            HStack(spacing: 4) {
                                Image(systemName: "trash")
                                    .font(.system(size: 10.5, weight: .medium))
                                Text(store.l("security.policy.action.remove"))
                                    .plumeFont(PlumeTypography.timestamp)
                                    .fontWeight(.medium)
                            }
                            .foregroundStyle(palette.accentDanger)
                        }
                        .buttonStyle(.plain)
                        .disabled(isUpdatingDomainPolicy)
                    }
                }
            }

            Text(store.l("security.policy.shield.safety_note"))
                .plumeFont(PlumeTypography.timestamp)
                .foregroundStyle(palette.inkTertiary)
                .fixedSize(horizontal: false, vertical: true)
        }
        .padding(14)
        .frame(width: 330)
    }

    private func domainPolicyQuickActionButton(
        title: String,
        level: DomainTrustLevel,
        isActive: Bool,
        domain: String,
        detail: MessageDetail
    ) -> some View {
        let fg = policyColor(for: level)
        let bg = isActive ? policySoftBackground(for: level) : palette.surfaceSubtle
        return Button {
            Task {
                await applyDomainPolicy(domain: domain, level: level, detail: detail)
            }
        } label: {
            Text(title)
                .plumeFont(PlumeTypography.timestamp)
                .fontWeight(.semibold)
                .foregroundStyle(isActive ? fg : palette.inkPrimary)
                .padding(.horizontal, 8)
                .padding(.vertical, 5)
                .frame(maxWidth: .infinity)
                .background(
                    PlumeMetrics.roundedShape(PlumeMetrics.radiusXs)
                        .fill(bg)
                )
                .overlay(
                    PlumeMetrics.roundedShape(PlumeMetrics.radiusXs)
                        .strokeBorder(isActive ? fg.opacity(0.45) : palette.borderSubtle, lineWidth: 1)
                )
        }
        .buttonStyle(.plain)
        .disabled(isUpdatingDomainPolicy)
    }

    private func applyDomainPolicy(domain: String, level: DomainTrustLevel, detail: MessageDetail) async {
        if detail.security.appliedPolicy == level,
           detail.security.policyDomain == domain {
            return
        }
        isUpdatingDomainPolicy = true
        defer { isUpdatingDomainPolicy = false }
        do {
            _ = try await store.client.upsertDomainTrustPolicy(domain: domain, level: level, note: nil)
            await store.loadMessageDetail(id: detail.summary.id, allowRemote: detail.remoteAllowed)
        } catch {
            store.showActionToast(error.localizedDescription)
        }
    }

    private func removeDomainPolicy(domain: String, detail: MessageDetail) async {
        isUpdatingDomainPolicy = true
        defer { isUpdatingDomainPolicy = false }
        do {
            _ = try await store.client.deleteDomainTrustPolicy(domain: domain)
            await store.loadMessageDetail(id: detail.summary.id, allowRemote: detail.remoteAllowed)
        } catch {
            store.showActionToast(error.localizedDescription)
        }
    }

    private func authStatusPill(label: String, status: AuthCheckStatus) -> some View {
        let fg: Color
        let bg: Color
        switch status {
        case .pass:
            fg = palette.accentSuccess
            bg = palette.accentSuccessSoft
        case .fail:
            fg = palette.accentDanger
            bg = palette.accentDangerSoft
        case .softfail:
            fg = palette.accentWarning
            bg = palette.accentWarningSoft
        case .neutral, .none:
            fg = palette.inkSecondary
            bg = palette.surfaceSubtle
        }
        return Text("\(label) · \(status.localizedTitle(localeCode: store.effectiveLocaleCode))")
            .plumeFont(PlumeTypography.timestamp)
            .fontWeight(.semibold)
            .foregroundStyle(fg)
            .padding(.horizontal, 6.5)
            .padding(.vertical, 2.5)
            .background(
                PlumeMetrics.roundedShape(PlumeMetrics.radiusXs)
                    .fill(bg)
            )
            .overlay(
                PlumeMetrics.roundedShape(PlumeMetrics.radiusXs)
                    .strokeBorder(fg.opacity(0.24), lineWidth: 1)
            )
    }

    private func privacyBanner(_ detail: MessageDetail) -> some View {
        PlumeGlassCard(
            cornerRadius: PlumeMetrics.radiusMd,
            padding: EdgeInsets(top: 10, leading: 14, bottom: 10, trailing: 14),
            elevation: .flat,
            accentBarColor: palette.accentWarning,
            tint: palette.accentWarning
        ) {
            HStack(spacing: PlumeMetrics.space3 - 2) {
                Image(systemName: "shield.lefthalf.filled")
                    .font(.system(size: 13, weight: .semibold))
                    .foregroundStyle(palette.accentWarning)

                Text(store.lf("privacy.blocked_banner", Int64(detail.blockedRemoteCount)))
                    .plumeFont(PlumeTypography.caption)
                    .foregroundStyle(palette.inkSecondary)
                    .fixedSize(horizontal: false, vertical: true)

                if detail.security.blockedTrackerCount > 0 {
                    HStack(spacing: 4) {
                        Image(systemName: "eye.slash.fill")
                            .font(.system(size: 10, weight: .semibold))
                        Text(store.lf("privacy.trackers_blocked_badge", Int64(detail.security.blockedTrackerCount)))
                            .plumeFont(PlumeTypography.timestamp)
                            .fontWeight(.semibold)
                            .lineLimit(1)
                    }
                    .foregroundStyle(palette.accentDanger)
                    .padding(.horizontal, 7)
                    .padding(.vertical, 3)
                    .background(
                        PlumeMetrics.roundedShape(PlumeMetrics.radiusXs)
                            .fill(palette.accentDangerSoft)
                    )
                    .overlay(
                        PlumeMetrics.roundedShape(PlumeMetrics.radiusXs)
                            .strokeBorder(palette.accentDanger.opacity(0.24), lineWidth: 1)
                    )
                    .fixedSize(horizontal: true, vertical: false)
                }

                Spacer(minLength: PlumeMetrics.space2)

                HStack(spacing: 6) {
                    PlumeSubtlePillButton(title: store.l("privacy.load_once")) {
                        Task { await store.loadMessageDetail(id: detail.summary.id, allowRemote: true) }
                    }
                    PlumeSubtlePillButton(title: store.l("privacy.trust_sender")) {
                        Task { await store.trustSenderAndReload(detail.summary.from.address) }
                    }
                }
            }
        }
    }

    private func inlineTranslationCapsule(_ detail: MessageDetail) -> some View {
        let capsuleShape = PlumeMetrics.roundedShape(PlumeMetrics.radiusSm + 2)
        let loadingHelp = store.activeTranslationEngine == .system
            ? store.l("translation.loading_system")
            : store.l("translation.loading_ai")
        let senderPref = store.senderPreference(for: detail.summary.from.address)
        let hasSenderPref = senderPref != nil
        let baseTooltip = "\(store.l("translation.target_label")): \(store.activeTranslationTarget.nativeName) · \(store.l("translation.engine_label")): \(store.activeTranslationEngine.localizedTitle(localeCode: store.effectiveLocaleCode))"
        let settingsTooltip = hasSenderPref
            ? "\(baseTooltip) · \(store.l("translation.sender_pref.active_hint"))"
            : baseTooltip

        return HStack(spacing: 2) {
            if store.translationLoading {
                ProgressView()
                    .controlSize(.mini)
                    .scaleEffect(0.8)
                    .frame(width: 18, height: 18)
                    .padding(.leading, 2)
                    .help(loadingHelp)
                    .accessibilityLabel(loadingHelp)
            }

            HStack(spacing: 2) {
                ForEach(TranslationDisplayMode.allCases) { mode in
                    let isSelected = store.translationDisplayMode == mode
                    Button {
                        PlumeMotion.perform(PlumeMotion.hover, reduceMotion: reduceMotion) {
                            store.translationDisplayMode = mode
                        }
                    } label: {
                        Text(mode.localizedTitle(localeCode: store.effectiveLocaleCode))
                            .plumeFont(PlumeTypography.caption)
                            .fontWeight(isSelected ? .semibold : .medium)
                            .foregroundStyle(isSelected ? palette.inkOnAccent : palette.inkSecondary)
                            .padding(.horizontal, 7.5)
                            .padding(.vertical, 3.5)
                            .background(
                                PlumeMetrics.roundedShape(PlumeMetrics.radiusSm)
                                    .fill(isSelected ? palette.accentPrimary : Color.clear)
                            )
                            .contentShape(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm))
                    }
                    .buttonStyle(PlumePressButtonStyle(pressedScale: 0.96))
                    .fixedSize()
                }
            }

            Rectangle()
                .fill(palette.borderSubtle)
                .frame(width: 1, height: 13)
                .padding(.horizontal, 3)

            Menu {
                Section(store.l("translation.target_label")) {
                    ForEach(TranslationTargetLanguage.allCases) { lang in
                        Button {
                            Task {
                                await store.requestTranslation(
                                    for: detail,
                                    target: lang,
                                    engine: store.activeTranslationEngine
                                )
                            }
                        } label: {
                            HStack {
                                Text(lang.nativeName)
                                if lang == store.activeTranslationTarget {
                                    Image(systemName: "checkmark")
                                }
                            }
                        }
                    }
                }

                Section(store.l("translation.engine_label")) {
                    ForEach(TranslationEngine.allCases) { engine in
                        Button {
                            Task {
                                await store.requestTranslation(
                                    for: detail,
                                    target: store.activeTranslationTarget,
                                    engine: engine
                                )
                            }
                        } label: {
                            HStack {
                                Text(engine.localizedTitle(localeCode: store.effectiveLocaleCode))
                                if engine == store.activeTranslationEngine {
                                    Image(systemName: "checkmark")
                                }
                            }
                        }
                    }
                }

                Section(store.l("translation.sender_pref.section")) {
                    let preferredMode: TranslationDisplayMode = store.translationDisplayMode == .bilingual ? .bilingual : .translated
                    let isRememberedAuto = senderPref?.autoTranslate == true
                        && senderPref?.parsedDisplayMode == preferredMode
                        && senderPref?.parsedEngine == store.activeTranslationEngine
                    Button {
                        Task {
                            await store.rememberSenderTranslationPreference(
                                for: detail.summary.from.address,
                                autoTranslate: true,
                                displayMode: preferredMode,
                                engine: store.activeTranslationEngine
                            )
                        }
                    } label: {
                        HStack {
                            Text(store.l("translation.sender_pref.remember_current"))
                            if isRememberedAuto {
                                Image(systemName: "checkmark")
                            }
                        }
                    }

                    Button {
                        Task {
                            await store.rememberSenderTranslationPreference(
                                for: detail.summary.from.address,
                                autoTranslate: false,
                                displayMode: nil,
                                engine: nil
                            )
                        }
                    } label: {
                        HStack {
                            Text(store.l("translation.sender_pref.never_auto"))
                            if senderPref?.autoTranslate == false {
                                Image(systemName: "checkmark")
                            }
                        }
                    }

                    if hasSenderPref {
                        Button(role: .destructive) {
                            Task {
                                await store.resetSenderPreference(for: detail.summary.from.address)
                            }
                        } label: {
                            Label(store.l("translation.sender_pref.reset"), systemImage: "arrow.counterclockwise")
                        }
                    }
                }
            } label: {
                ZStack(alignment: .topTrailing) {
                    Image(systemName: "globe")
                        .font(.system(size: 12, weight: .medium))
                        .foregroundStyle(hasSenderPref ? palette.accentPrimary : palette.inkSecondary)
                        .frame(width: 22, height: 22)
                    if hasSenderPref {
                        Circle()
                            .fill(palette.accentPrimary)
                            .frame(width: 5, height: 5)
                            .offset(x: -2, y: 2)
                    }
                }
            }
            .menuStyle(.borderlessButton)
            .menuIndicator(.hidden)
            .fixedSize()
            .help(settingsTooltip)
            .accessibilityLabel(settingsTooltip)

            PlumeIconButton(
                systemImage: "xmark",
                size: 22,
                iconSize: 10,
                helpText: store.l("translation.close"),
                accessibilityLabelText: store.l("translation.close")
            ) {
                PlumeMotion.perform(PlumeMotion.snappy, reduceMotion: reduceMotion) {
                    expandedTopCapsule = nil
                    store.dismissTranslation()
                }
            }
        }
        .padding(.horizontal, 4)
        .frame(height: PlumeMetrics.iconButtonSize)
        .background(
            capsuleShape.fill(palette.isDark ? palette.surfaceCard : palette.surfaceSubtle)
        )
        .overlay(
            capsuleShape.strokeBorder(
                palette.accentPrimary.opacity(palette.isDark ? 0.34 : 0.24),
                lineWidth: 1
            )
        )
    }

    private func inlineAiCapsule(_ detail: MessageDetail) -> some View {
        let capsuleShape = PlumeMetrics.roundedShape(PlumeMetrics.radiusSm + 2)
        let activeOutputLang = AiOutputLanguage.from(code: store.settings.ai.outputLanguage)
        let langTooltip = "\(store.l("ai.output_language_help")): \(activeOutputLang.localizedTitle(localeCode: store.effectiveLocaleCode))"
        let hasSummary = store.aiSummary != nil
        let hasTodos = !store.aiTodos.isEmpty

        return HStack(spacing: 2) {
            if store.aiLoading {
                ProgressView()
                    .controlSize(.mini)
                    .scaleEffect(0.8)
                    .frame(width: 18, height: 18)
                    .padding(.leading, 2)
                    .help(store.l("ai.analyzing"))
                    .accessibilityLabel(store.l("ai.analyzing"))
            }

            HStack(spacing: 2) {
                Button {
                    PlumeMotion.perform(PlumeMotion.standard, reduceMotion: reduceMotion) {
                        store.showAiPanel = true
                    }
                    Task { await store.runAiSummarize() }
                } label: {
                    Text(store.l("ai.summarize"))
                        .plumeFont(PlumeTypography.caption)
                        .fontWeight(hasSummary ? .semibold : .medium)
                        .foregroundStyle(hasSummary ? palette.inkOnAccent : palette.inkSecondary)
                        .padding(.horizontal, 7.5)
                        .padding(.vertical, 3.5)
                        .background(
                            PlumeMetrics.roundedShape(PlumeMetrics.radiusSm)
                                .fill(hasSummary ? palette.accentAi : Color.clear)
                        )
                        .contentShape(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm))
                }
                .buttonStyle(PlumePressButtonStyle(pressedScale: 0.96))
                .disabled(store.aiLoading)
                .fixedSize()

                Button {
                    PlumeMotion.perform(PlumeMotion.standard, reduceMotion: reduceMotion) {
                        store.showAiPanel = true
                    }
                    Task { await store.runAiTodos() }
                } label: {
                    Text(store.l("ai.extract_todos"))
                        .plumeFont(PlumeTypography.caption)
                        .fontWeight(hasTodos ? .semibold : .medium)
                        .foregroundStyle(hasTodos ? palette.accentAi : palette.inkSecondary)
                        .padding(.horizontal, 7.5)
                        .padding(.vertical, 3.5)
                        .background(
                            PlumeMetrics.roundedShape(PlumeMetrics.radiusSm)
                                .fill(hasTodos ? palette.accentAiSoft : Color.clear)
                        )
                        .contentShape(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm))
                }
                .buttonStyle(PlumePressButtonStyle(pressedScale: 0.96))
                .disabled(store.aiLoading)
                .fixedSize()

                Button {
                    showDraftReplyPopover.toggle()
                } label: {
                    HStack(spacing: 4) {
                        Text(store.l("ai.draft_reply"))
                            .plumeFont(PlumeTypography.caption)
                            .fontWeight(.medium)
                        Image(systemName: "chevron.down")
                            .font(.system(size: 8.5, weight: .semibold))
                            .foregroundStyle(palette.accentAi)
                    }
                    .foregroundStyle(palette.inkPrimary)
                    .padding(.horizontal, 7.5)
                    .padding(.vertical, 3.5)
                    .background(
                        PlumeMetrics.roundedShape(PlumeMetrics.radiusSm)
                            .fill(palette.accentAiSoft.opacity(palette.isDark ? 0.72 : 0.85))
                    )
                    .contentShape(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm))
                }
                .buttonStyle(PlumePressButtonStyle(pressedScale: 0.96))
                .disabled(store.aiLoading && !store.isStreamingSummary)
                .fixedSize()
                .help("\(store.l("ai.draft_reply")) (⌥⌘R)")
                .popover(isPresented: $showDraftReplyPopover, arrowEdge: .bottom) {
                    draftReplyIntentPopover(detail)
                }
            }

            Rectangle()
                .fill(palette.borderSubtle)
                .frame(width: 1, height: 13)
                .padding(.horizontal, 3)

            Menu {
                Section(store.l("ai.output_language_help")) {
                    ForEach(AiOutputLanguage.allCases) { lang in
                        Button {
                            Task {
                                await store.setAiOutputLanguage(lang)
                                if store.aiSummary != nil {
                                    await store.runAiSummarize()
                                }
                            }
                        } label: {
                            HStack {
                                Text(lang.localizedTitle(localeCode: store.effectiveLocaleCode))
                                if lang == activeOutputLang {
                                    Image(systemName: "checkmark")
                                }
                            }
                        }
                    }
                }
            } label: {
                Image(systemName: "globe")
                    .font(.system(size: 12, weight: .medium))
                    .foregroundStyle(palette.inkSecondary)
                    .frame(width: 22, height: 22)
            }
            .menuStyle(.borderlessButton)
            .menuIndicator(.hidden)
            .fixedSize()
            .help(langTooltip)
            .accessibilityLabel(langTooltip)

            PlumeIconButton(
                systemImage: "xmark",
                size: 22,
                iconSize: 10,
                helpText: store.l("compose.translate.preview.close"),
                accessibilityLabelText: store.l("compose.translate.preview.close")
            ) {
                store.cancelActiveSummaryStream()
                PlumeMotion.perform(PlumeMotion.snappy, reduceMotion: reduceMotion) {
                    expandedTopCapsule = nil
                    store.showAiPanel = false
                }
            }
        }
        .padding(.horizontal, 4)
        .frame(height: PlumeMetrics.iconButtonSize)
        .background(
            capsuleShape.fill(palette.isDark ? palette.surfaceCard : palette.surfaceSubtle)
        )
        .overlay(
            capsuleShape.strokeBorder(
                palette.accentAi.opacity(palette.isDark ? 0.36 : 0.26),
                lineWidth: 1
            )
        )
    }

    private func draftReplyIntentPopover(_ detail: MessageDetail) -> some View {
        VStack(alignment: .leading, spacing: PlumeMetrics.space3) {
            HStack(spacing: 6) {
                Image(systemName: "sparkles")
                    .font(.system(size: 11.5, weight: .semibold))
                    .foregroundStyle(palette.accentAi)
                Text(store.l("ai.draft_intent.title"))
                    .plumeFont(PlumeTypography.caption)
                    .fontWeight(.semibold)
                    .foregroundStyle(palette.inkPrimary)
                Spacer()
                PlumeKeycapBadge(text: "⌥⌘R")
            }

            LazyVGrid(
                columns: [
                    GridItem(.flexible(), spacing: PlumeMetrics.space2),
                    GridItem(.flexible(), spacing: PlumeMetrics.space2),
                ],
                spacing: PlumeMetrics.space2
            ) {
                ForEach(AiDraftIntentPreset.allCases) { preset in
                    Button {
                        submitDraftReply(detail: detail, instruction: preset.instructionPrompt)
                    } label: {
                        HStack(spacing: 6) {
                            Image(systemName: preset.iconName)
                                .font(.system(size: 11, weight: .semibold))
                                .foregroundStyle(palette.accentAi)
                            Text(preset.localizedTitle(localeCode: store.effectiveLocaleCode))
                                .plumeFont(PlumeTypography.caption)
                                .fontWeight(.medium)
                                .foregroundStyle(palette.inkPrimary)
                                .lineLimit(1)
                            Spacer(minLength: 0)
                        }
                        .padding(.horizontal, PlumeMetrics.space2 + 2)
                        .padding(.vertical, 7)
                        .background(
                            PlumeMetrics.roundedShape(PlumeMetrics.radiusSm)
                                .fill(palette.surfaceSubtle)
                        )
                        .overlay(
                            PlumeMetrics.roundedShape(PlumeMetrics.radiusSm)
                                .strokeBorder(palette.borderSubtle, lineWidth: 1)
                        )
                    }
                    .buttonStyle(PlumePressButtonStyle(pressedScale: 0.97))
                }
            }

            HStack(spacing: PlumeMetrics.space2) {
                ZStack(alignment: .leading) {
                    if draftReplyInstruction.isEmpty {
                        Text(store.l("ai.draft_intent.placeholder"))
                            .plumeFont(PlumeTypography.caption)
                            .foregroundStyle(palette.inkSecondary)
                            .lineLimit(1)
                            .allowsHitTesting(false)
                    }
                    TextField("", text: $draftReplyInstruction)
                        .textFieldStyle(.plain)
                        .plumeFont(PlumeTypography.caption)
                        .foregroundStyle(palette.inkPrimary)
                        .focused($draftReplyFieldFocused)
                        .onSubmit {
                            submitDraftReply(detail: detail, instruction: draftReplyInstruction)
                        }
                }

                Button {
                    submitDraftReply(detail: detail, instruction: draftReplyInstruction)
                } label: {
                    Image(systemName: "arrow.up.circle.fill")
                        .font(.system(size: 17, weight: .semibold))
                        .foregroundStyle(palette.accentAi)
                }
                .buttonStyle(PlumePressButtonStyle())
                .help(store.l("ai.draft_intent.submit_help"))
                .accessibilityLabel(store.l("ai.draft_intent.submit_help"))
            }
            .padding(.horizontal, PlumeMetrics.space3 - 2)
            .padding(.vertical, 8)
            .background(
                PlumeMetrics.roundedShape(PlumeMetrics.radiusSm)
                    .fill(palette.surfaceSubtle)
            )
            .overlay(
                PlumeMetrics.roundedShape(PlumeMetrics.radiusSm)
                    .strokeBorder(
                        draftReplyFieldFocused ? palette.accentAi.opacity(0.65) : palette.borderSubtle,
                        lineWidth: 1
                    )
            )
        }
        .padding(PlumeMetrics.space3 + 2)
        .frame(width: 316)
        .presentationBackground(palette.surfaceCard)
        .onAppear {
            draftReplyFieldFocused = true
        }
    }

    private func submitDraftReply(detail: MessageDetail, instruction: String?) {
        let cleaned = instruction?.trimmingCharacters(in: .whitespacesAndNewlines)
        showDraftReplyPopover = false
        draftReplyInstruction = ""
        openWindow(id: "compose")
        Task {
            await store.startAiDraftReplyStream(detail: detail, instruction: cleaned)
        }
    }

    private func translationErrorBanner(_ detail: MessageDetail, error err: String) -> some View {
        PlumeGlassCard(
            cornerRadius: PlumeMetrics.radiusMd,
            padding: EdgeInsets(top: 9, leading: 14, bottom: 9, trailing: 12),
            elevation: .flat,
            accentBarColor: palette.accentWarning,
            tint: palette.accentWarning
        ) {
            HStack(spacing: PlumeMetrics.space2 + 2) {
                Image(systemName: "exclamationmark.triangle.fill")
                    .font(.system(size: 12))
                    .foregroundStyle(palette.accentWarning)
                Text(err)
                    .plumeFont(PlumeTypography.caption)
                    .foregroundStyle(palette.inkSecondary)
                    .lineLimit(2)
                Spacer()
                PlumeSubtlePillButton(title: store.l("translation.retry")) {
                    Task {
                        await store.requestTranslation(
                            for: detail,
                            target: store.activeTranslationTarget,
                            engine: store.activeTranslationEngine
                        )
                    }
                }
                if store.activeTranslationEngine == .system {
                    PlumeSubtlePillButton(
                        title: store.l("translation.try_ai"),
                        prominentTint: palette.accentPrimary
                    ) {
                        Task {
                            await store.requestTranslation(
                                for: detail,
                                target: store.activeTranslationTarget,
                                engine: .ai
                            )
                        }
                    }
                }
            }
        }
    }

    private func bilingualBodyView(translation: EmailTranslationResult) -> some View {
        ScrollView {
            LazyVStack(alignment: .leading, spacing: PlumeMetrics.space4 + 2) {
                ForEach(translation.paragraphs) { paragraph in
                    VStack(alignment: .leading, spacing: 7) {
                        if !paragraph.original.isEmpty {
                            Text(paragraph.original)
                                .font(.system(size: round(13 * store.readerZoom)))
                                .foregroundStyle(palette.inkSecondary)
                                .lineSpacing(4)
                                .textSelection(.enabled)
                        }
                        if !paragraph.translated.isEmpty {
                            Text(paragraph.translated)
                                .font(.system(size: round(14 * store.readerZoom)))
                                .foregroundStyle(palette.inkPrimary)
                                .lineSpacing(5)
                                .textSelection(.enabled)
                                .padding(.leading, 12.5)
                                .padding(.vertical, 2)
                                .overlay(alignment: .leading) {
                                    RoundedRectangle(cornerRadius: 1.5, style: .continuous)
                                        .fill(palette.accentPrimary.opacity(0.75))
                                        .frame(width: 2.5)
                                }
                        }
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                }
            }
            .frame(maxWidth: store.readerWidthMode.maxContentWidth ?? .infinity, alignment: .leading)
            .padding(.horizontal, PlumeMetrics.space6)
            .padding(.vertical, PlumeMetrics.space5)
            .frame(maxWidth: .infinity, alignment: .center)
        }
    }

    private func translatedBodyView(translation: EmailTranslationResult) -> some View {
        ScrollView {
            VStack(alignment: .leading, spacing: PlumeMetrics.space4) {
                ForEach(translation.paragraphs) { paragraph in
                    if !paragraph.translated.isEmpty {
                        Text(paragraph.translated)
                            .font(.system(size: round(14 * store.readerZoom)))
                            .foregroundStyle(palette.inkPrimary)
                            .lineSpacing(6)
                            .textSelection(.enabled)
                            .frame(maxWidth: .infinity, alignment: .leading)
                    }
                }
            }
            .frame(maxWidth: store.readerWidthMode.maxContentWidth ?? .infinity, alignment: .leading)
            .padding(.horizontal, PlumeMetrics.space6)
            .padding(.vertical, PlumeMetrics.space5)
            .frame(maxWidth: .infinity, alignment: .center)
        }
    }

    private func attachmentsStrip(_ detail: MessageDetail) -> some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: PlumeMetrics.space2) {
                ForEach(detail.attachments) { att in
                    let key = "\(detail.summary.id):\(att.partId)"
                    AttachmentChipButton(
                        filename: att.filename,
                        sizeText: ByteCountFormatter.string(fromByteCount: Int64(att.sizeBytes), countStyle: .file),
                        isDownloading: store.downloadingAttachmentKeys.contains(key),
                        helpText: store.l("detail.attachment_open_help")
                    ) {
                        Task { await store.downloadAndPreviewAttachment(messageId: detail.summary.id, partId: att.partId) }
                    }
                }
            }
            .padding(.horizontal, PlumeMetrics.space6)
            .padding(.vertical, 2)
        }
    }

    private var shouldShowAiResultCard: Bool {
        store.showAiPanel
            && (store.aiLoading
                || store.aiError != nil
                || store.aiSummary != nil
                || !store.aiTodos.isEmpty)
    }

    private func aiResultCard(_ detail: MessageDetail) -> some View {
        PlumeGlassCard(
            cornerRadius: PlumeMetrics.radiusMd,
            padding: EdgeInsets(top: 11, leading: 14, bottom: 12, trailing: 12),
            elevation: .card,
            accentBarColor: palette.accentAi,
            tint: palette.accentAi
        ) {
            VStack(alignment: .leading, spacing: PlumeMetrics.space2 + 2) {
                HStack(spacing: PlumeMetrics.space2) {
                    HStack(spacing: 5) {
                        Image(systemName: "sparkles")
                            .font(.system(size: 11.5, weight: .semibold))
                            .foregroundStyle(palette.accentAi)
                        Text(store.l("ai.title"))
                            .plumeFont(PlumeTypography.sectionHeader)
                            .foregroundStyle(palette.accentAi)
                        if store.isStreamingSummary {
                            HStack(spacing: 4) {
                                if reduceMotion {
                                    Circle()
                                        .fill(palette.accentAi)
                                        .frame(width: 5, height: 5)
                                } else {
                                    ProgressView()
                                        .controlSize(.mini)
                                        .scaleEffect(0.68)
                                        .frame(width: 12, height: 12)
                                }
                                Text(store.l("ai.stream.generating"))
                                    .plumeFont(PlumeTypography.timestamp)
                                    .foregroundStyle(palette.inkSecondary)
                            }
                            .padding(.leading, 4)
                        }
                    }

                    Spacer(minLength: PlumeMetrics.space2)

                    HStack(spacing: 4) {
                        if store.isStreamingSummary {
                            Button {
                                store.cancelActiveSummaryStream()
                            } label: {
                                HStack(spacing: 4) {
                                    Image(systemName: "stop.fill")
                                        .font(.system(size: 8.5, weight: .semibold))
                                    Text(store.l("ai.stream.stop"))
                                        .plumeFont(PlumeTypography.timestamp)
                                        .fontWeight(.medium)
                                }
                                .foregroundStyle(palette.accentAi)
                                .padding(.horizontal, 8)
                                .padding(.vertical, 3)
                                .background(
                                    PlumeMetrics.roundedShape(PlumeMetrics.radiusSm)
                                        .fill(palette.accentAiSoft)
                                )
                            }
                            .buttonStyle(PlumePressButtonStyle(pressedScale: 0.96))
                            .help(store.l("ai.stream.stop_help"))
                            .accessibilityLabel(store.l("ai.stream.stop_help"))
                        }

                        if !store.aiLoading && (store.aiSummary != nil || !store.aiTodos.isEmpty) {
                            PlumeIconButton(
                                systemImage: "arrow.clockwise",
                                size: 22,
                                iconSize: 10.5,
                                helpText: store.l("ai.summarize"),
                                accessibilityLabelText: store.l("ai.summarize")
                            ) {
                                Task { await store.runAiSummarize() }
                            }
                        }

                        PlumeIconButton(
                            systemImage: "square.and.pencil",
                            isDisabled: store.aiLoading && !store.isStreamingSummary,
                            size: 22,
                            iconSize: 11,
                            helpText: "\(store.l("ai.draft_reply")) (⌥⌘R)",
                            accessibilityLabelText: store.l("ai.draft_reply")
                        ) {
                            PlumeMotion.perform(PlumeMotion.snappy, reduceMotion: reduceMotion) {
                                expandedTopCapsule = .ai
                            }
                            showDraftReplyPopover = true
                        }

                        PlumeIconButton(
                            systemImage: "xmark",
                            size: 22,
                            iconSize: 10,
                            helpText: store.l("compose.translate.preview.close"),
                            accessibilityLabelText: store.l("compose.translate.preview.close")
                        ) {
                            store.cancelActiveSummaryStream()
                            PlumeMotion.perform(PlumeMotion.standard, reduceMotion: reduceMotion) {
                                store.showAiPanel = false
                            }
                        }
                    }
                }

                if store.aiLoading && !store.isStreamingSummary {
                    HStack(spacing: PlumeMetrics.space2) {
                        if reduceMotion {
                            Circle()
                                .fill(palette.accentAi)
                                .frame(width: 6, height: 6)
                        } else {
                            ProgressView()
                                .controlSize(.small)
                                .scaleEffect(0.8)
                        }
                        Text(store.l("ai.analyzing"))
                            .plumeFont(PlumeTypography.caption)
                            .foregroundStyle(palette.inkSecondary)
                    }
                } else if store.isStreamingSummary && store.aiSummary == nil {
                    Text(store.l("ai.analyzing"))
                        .plumeFont(PlumeTypography.caption)
                        .foregroundStyle(palette.inkTertiary)
                }

                if let err = store.aiError {
                    HStack(spacing: PlumeMetrics.space2) {
                        Image(systemName: "exclamationmark.triangle.fill")
                            .font(.system(size: 12))
                            .foregroundStyle(palette.accentDanger)
                        Text(err)
                            .plumeFont(PlumeTypography.caption)
                            .foregroundStyle(palette.accentDanger)
                            .lineLimit(3)
                        Spacer(minLength: PlumeMetrics.space2)
                        PlumeSubtlePillButton(title: store.l("translation.retry")) {
                            Task { await store.runAiSummarize() }
                        }
                        PlumeIconButton(
                            systemImage: "xmark",
                            size: 22,
                            iconSize: 10,
                            helpText: store.l("compose.translate.preview.close"),
                            accessibilityLabelText: store.l("compose.translate.preview.close")
                        ) {
                            PlumeMotion.perform(PlumeMotion.snappy, reduceMotion: reduceMotion) {
                                store.aiError = nil
                            }
                        }
                    }
                    .padding(.horizontal, PlumeMetrics.space3 - 2)
                    .padding(.vertical, PlumeMetrics.space2)
                    .background(
                        PlumeMetrics.roundedShape(PlumeMetrics.radiusSm)
                            .fill(palette.accentDangerSoft)
                    )
                }

                if let sum = store.aiSummary {
                    VStack(alignment: .leading, spacing: 6) {
                        Text(sum.tldr)
                            .plumeFont(PlumeTypography.callout)
                            .fontWeight(.medium)
                            .foregroundStyle(palette.inkPrimary)
                            .textSelection(.enabled)

                        if !sum.bulletPoints.isEmpty {
                            VStack(alignment: .leading, spacing: 4) {
                                ForEach(Array(sum.bulletPoints.enumerated()), id: \.offset) { _, bp in
                                    HStack(alignment: .firstTextBaseline, spacing: 7) {
                                        Circle()
                                            .fill(palette.accentAi.opacity(0.75))
                                            .frame(width: 4, height: 4)
                                            .offset(y: -2)
                                        Text(bp)
                                            .plumeFont(PlumeTypography.caption)
                                            .foregroundStyle(palette.inkSecondary)
                                            .textSelection(.enabled)
                                    }
                                }
                            }
                        }
                    }
                }

                if !store.aiTodos.isEmpty {
                    if store.aiSummary != nil {
                        Rectangle()
                            .fill(palette.borderSubtle)
                            .frame(height: 1)
                    }

                    VStack(alignment: .leading, spacing: 6) {
                        Text(store.l("ai.action_items"))
                            .plumeFont(PlumeTypography.sectionHeader)
                            .foregroundStyle(palette.inkTertiary)

                        ForEach(store.aiTodos) { todo in
                            HStack(alignment: .center, spacing: 7) {
                                Image(systemName: "checklist")
                                    .font(.system(size: 11, weight: .semibold))
                                    .foregroundStyle(palette.accentAi)
                                Text(todo.task)
                                    .plumeFont(PlumeTypography.caption)
                                    .foregroundStyle(palette.inkPrimary)
                                    .textSelection(.enabled)
                                    .fixedSize(horizontal: false, vertical: true)
                                if let due = todo.dueHint, !due.isEmpty {
                                    Text(due)
                                        .plumeFont(PlumeTypography.timestamp)
                                        .foregroundStyle(palette.accentAi)
                                        .padding(.horizontal, 6)
                                        .padding(.vertical, 1.5)
                                        .background(
                                            PlumeMetrics.roundedShape(PlumeMetrics.radiusXs)
                                                .fill(palette.accentAiSoft)
                                        )
                                        .fixedSize()
                                }
                                Spacer(minLength: 4)
                                HStack(spacing: 2) {
                                    PlumeIconButton(
                                        systemImage: "clock",
                                        size: 20,
                                        iconSize: 10,
                                        helpText: store.l("ai.todo.snooze_help"),
                                        accessibilityLabelText: store.l("ai.todo.snooze_help")
                                    ) {
                                        let snoozeUntil = AiTodoSnoozeHelper.suggestedSnoozeDate(forDueHint: todo.dueHint)
                                        Task { await store.snoozeMessage(detail.summary, until: snoozeUntil) }
                                    }
                                    PlumeIconButton(
                                        systemImage: "doc.on.doc",
                                        size: 20,
                                        iconSize: 10,
                                        helpText: store.l("ai.todo.copy_help"),
                                        accessibilityLabelText: store.l("ai.todo.copy_help")
                                    ) {
                                        let copiedText = (todo.dueHint.map { !$0.isEmpty } == true)
                                            ? "\(todo.task) (\(todo.dueHint!))"
                                            : todo.task
                                        store.copyWithToast(value: copiedText, label: store.l("toast.copied_todo"))
                                    }
                                }
                            }
                        }
                    }
                }
            }
        }
    }

    // MARK: - Bespoke Empty, Scheduled & Multi-Selection States

    private var emptyDetailView: some View {
        VStack(spacing: PlumeMetrics.space5) {
            ZStack {
                Circle()
                    .fill(
                        RadialGradient(
                            colors: [
                                palette.accentPrimary.opacity(palette.isDark ? 0.22 : 0.13),
                                palette.accentPrimary.opacity(0.02),
                            ],
                            center: .center,
                            startRadius: 6,
                            endRadius: 42
                        )
                    )
                    .frame(width: 76, height: 76)

                Circle()
                    .strokeBorder(
                        palette.isDark ? palette.specularRimGradient : LinearGradient(
                            colors: [palette.borderSubtle, palette.borderSubtle],
                            startPoint: .top,
                            endPoint: .bottom
                        ),
                        lineWidth: 1
                    )
                    .frame(width: 64, height: 64)

                Image(systemName: "envelope.open")
                    .font(.system(size: 24, weight: .light))
                    .foregroundStyle(palette.accentPrimary)
            }

            VStack(spacing: 6) {
                Text(store.l("detail.empty.title"))
                    .plumeFont(PlumeTypography.windowTitle)
                    .foregroundStyle(palette.inkPrimary)

                Text(store.l("detail.empty.subtitle"))
                    .plumeFont(PlumeTypography.callout)
                    .foregroundStyle(palette.inkSecondary)
                    .multilineTextAlignment(.center)
            }

            PlumeGlassCard(
                cornerRadius: PlumeMetrics.radiusMd,
                padding: EdgeInsets(top: 12, leading: 16, bottom: 12, trailing: 16),
                elevation: .flat
            ) {
                VStack(alignment: .leading, spacing: PlumeMetrics.space2 + 2) {
                    Text(store.l("detail.empty.shortcuts_title"))
                        .plumeFont(PlumeTypography.sectionHeader)
                        .foregroundStyle(palette.inkTertiary)

                    VStack(spacing: PlumeMetrics.space2) {
                        emptyShortcutRow(label: store.l("toolbar.command_palette"), keycap: "⌘K")
                        emptyShortcutRow(label: store.l("toolbar.compose"), keycap: "⌘N")
                        emptyShortcutRow(label: store.l("action.snooze"), keycap: "H")
                        emptyShortcutRow(label: store.l("menu.translate"), keycap: "T")
                        emptyShortcutRow(label: store.l("menu.ai_summarize"), keycap: "S")
                        emptyShortcutRow(label: store.l("toolbar.sync"), keycap: "⇧⌘N")
                    }
                }
                .frame(width: 244)
            }
        }
        .padding(PlumeMetrics.space8)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(palette.canvasDetail)
    }

    private func emptyShortcutRow(label: String, keycap: String) -> some View {
        HStack {
            Text(label)
                .plumeFont(PlumeTypography.caption)
                .foregroundStyle(palette.inkSecondary)
            Spacer()
            PlumeKeycapBadge(text: keycap)
        }
    }

    private var emptyScheduledDetailView: some View {
        VStack(spacing: PlumeMetrics.space3) {
            Image(systemName: "calendar.badge.clock")
                .font(.system(size: 32, weight: .light))
                .foregroundStyle(palette.inkTertiary)
            Text(store.l("scheduled.empty_detail.title"))
                .plumeFont(PlumeTypography.windowTitle)
                .foregroundStyle(palette.inkPrimary)
            Text(store.l("scheduled.empty_detail.description"))
                .plumeFont(PlumeTypography.callout)
                .foregroundStyle(palette.inkSecondary)
                .multilineTextAlignment(.center)
                .frame(maxWidth: 320)
        }
        .padding(PlumeMetrics.space6)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(palette.canvasDetail)
    }

    private func scheduledDetailView(_ item: OutboxItem) -> some View {
        let senderDisplay: String = {
            if let acc = store.accounts.first(where: { $0.id == item.accountId }) {
                let addr = acc.email.address
                if !acc.displayName.isEmpty && acc.displayName != addr {
                    return "\(acc.displayName) <\(addr)>"
                }
                return addr
            }
            return item.accountId
        }()
        let recipientsDisplay: String = item.to.map { addr in
            if let name = addr.name, !name.isEmpty {
                return "\(name) <\(addr.address)>"
            }
            return addr.address
        }.joined(separator: ", ")
        let sendAtDate: Date? = item.sendAtTs.map { Date(timeIntervalSince1970: TimeInterval($0)) }
        let formattedSendAt: String? = sendAtDate.map { date in
            date.formatted(
                Date.FormatStyle(date: .abbreviated, time: .shortened, locale: store.effectiveLocale)
            )
        }
        let relativeSendAt: String? = sendAtDate.flatMap { date in
            guard date.timeIntervalSinceNow > 60 else { return nil }
            let formatter = RelativeDateTimeFormatter()
            formatter.locale = store.effectiveLocale
            formatter.unitsStyle = .short
            return formatter.localizedString(for: date, relativeTo: Date())
        }
        let formattedCreatedAt = Date(timeIntervalSince1970: TimeInterval(item.createdAtTs)).formatted(
            Date.FormatStyle(date: .abbreviated, time: .shortened, locale: store.effectiveLocale)
        )

        return ScrollView {
            VStack(alignment: .leading, spacing: PlumeMetrics.space5) {
                HStack(alignment: .firstTextBaseline, spacing: PlumeMetrics.space3) {
                    Text(item.subject.isEmpty ? store.l("common.no_subject") : item.subject)
                        .plumeFont(PlumeTypography.detailSubject)
                        .foregroundStyle(palette.inkPrimary)
                        .textSelection(.enabled)
                    Spacer(minLength: PlumeMetrics.space2)
                    Text(item.status.localizedTitle(localeCode: store.effectiveLocaleCode))
                        .plumeFont(PlumeTypography.caption)
                        .fontWeight(.semibold)
                        .padding(.horizontal, 10)
                        .padding(.vertical, 4)
                        .background(Capsule().fill(palette.accentPrimarySoft))
                        .overlay(Capsule().strokeBorder(palette.accentPrimary.opacity(0.22), lineWidth: 1))
                        .foregroundStyle(palette.accentPrimary)
                }

                PlumeGlassCard(
                    cornerRadius: PlumeMetrics.radiusMd,
                    padding: EdgeInsets(top: 14, leading: 16, bottom: 14, trailing: 16),
                    elevation: .card
                ) {
                    VStack(alignment: .leading, spacing: 11) {
                        scheduledMetaRow(label: store.l("scheduled.meta.from")) {
                            Text(senderDisplay)
                                .plumeFont(PlumeTypography.callout)
                                .foregroundStyle(palette.inkPrimary)
                                .textSelection(.enabled)
                        }

                        Rectangle()
                            .fill(palette.borderSubtle)
                            .frame(height: 1)

                        scheduledMetaRow(label: store.l("scheduled.meta.to")) {
                            Text(recipientsDisplay)
                                .plumeFont(PlumeTypography.callout)
                                .foregroundStyle(palette.inkPrimary)
                                .textSelection(.enabled)
                        }

                        if let formattedSendAt {
                            Rectangle()
                                .fill(palette.borderSubtle)
                                .frame(height: 1)

                            scheduledMetaRow(label: store.l("scheduled.meta.send_at")) {
                                HStack(spacing: 8) {
                                    Label(formattedSendAt, systemImage: "calendar.badge.clock")
                                        .plumeFont(PlumeTypography.callout)
                                        .fontWeight(.medium)
                                        .foregroundStyle(palette.inkPrimary)
                                    if let relativeSendAt {
                                        Text(relativeSendAt)
                                            .plumeFont(PlumeTypography.timestamp)
                                            .fontWeight(.medium)
                                            .foregroundStyle(palette.accentPrimary)
                                            .padding(.horizontal, 7)
                                            .padding(.vertical, 2)
                                            .background(Capsule().fill(palette.accentPrimarySoft))
                                    }
                                }
                            }
                        }

                        Rectangle()
                            .fill(palette.borderSubtle)
                            .frame(height: 1)

                        scheduledMetaRow(label: store.l("scheduled.meta.created_at")) {
                            Text(formattedCreatedAt)
                                .plumeFont(PlumeTypography.callout)
                                .foregroundStyle(palette.inkSecondary)
                        }

                        if let err = item.lastError, !err.isEmpty {
                            Rectangle()
                                .fill(palette.borderSubtle)
                                .frame(height: 1)

                            Label(err, systemImage: "exclamationmark.triangle.fill")
                                .plumeFont(PlumeTypography.caption)
                                .foregroundStyle(palette.accentDanger)
                        }
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                }

                PlumeGlassCard(
                    cornerRadius: PlumeMetrics.radiusMd,
                    padding: EdgeInsets(top: 14, leading: 16, bottom: 14, trailing: 16),
                    elevation: .flat
                ) {
                    HStack(alignment: .center, spacing: PlumeMetrics.space3) {
                        ZStack {
                            PlumeMetrics.roundedShape(PlumeMetrics.radiusSm)
                                .fill(palette.accentPrimarySoft)
                                .frame(width: 36, height: 36)
                            Image(systemName: "clock.badge.checkmark")
                                .font(.system(size: 16, weight: .semibold))
                                .foregroundStyle(palette.accentPrimary)
                        }

                        VStack(alignment: .leading, spacing: 3) {
                            Text(store.l("scheduled.delivery_card.title"))
                                .plumeFont(PlumeTypography.cardTitle)
                                .foregroundStyle(palette.inkPrimary)
                            Text(store.l("scheduled.delivery_card.desc"))
                                .plumeFont(PlumeTypography.caption)
                                .foregroundStyle(palette.inkSecondary)
                                .fixedSize(horizontal: false, vertical: true)
                        }

                        Spacer(minLength: PlumeMetrics.space3)

                        if item.status == .scheduled || item.status == .undoWindow {
                            let isCanceling = store.cancelingOutboxIds.contains(item.id)
                            Button(role: .destructive) {
                                Task { await store.undoSend(outboxId: item.id) }
                            } label: {
                                HStack(spacing: 6) {
                                    if isCanceling {
                                        ProgressView()
                                            .controlSize(.small)
                                            .scaleEffect(0.8)
                                    } else {
                                        Image(systemName: "xmark.circle")
                                            .font(.system(size: 12.5, weight: .semibold))
                                    }
                                    Text(store.l("action.cancel_send"))
                                        .plumeFont(PlumeTypography.caption)
                                        .fontWeight(.semibold)
                                }
                                .foregroundStyle(palette.accentDanger)
                                .padding(.horizontal, PlumeMetrics.space3 + 2)
                                .padding(.vertical, 7)
                                .background(
                                    PlumeMetrics.roundedShape(PlumeMetrics.radiusSm)
                                        .fill(palette.surfaceCardElevated)
                                )
                                .overlay(
                                    PlumeMetrics.roundedShape(PlumeMetrics.radiusSm)
                                        .strokeBorder(palette.accentDanger.opacity(0.45), lineWidth: 1)
                                )
                            }
                            .buttonStyle(PlumePressButtonStyle())
                            .disabled(isCanceling)
                        }
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                }
            }
            .frame(maxWidth: 680, alignment: .leading)
            .padding(PlumeMetrics.space6)
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .background(palette.canvasDetail)
    }

    @ViewBuilder
    private func scheduledMetaRow<Content: View>(label: String, @ViewBuilder content: () -> Content) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: PlumeMetrics.space3) {
            Text(label)
                .plumeFont(PlumeTypography.caption)
                .fontWeight(.medium)
                .foregroundStyle(palette.inkSecondary)
                .frame(width: 96, alignment: .leading)
            content()
            Spacer(minLength: 0)
        }
    }

    @ViewBuilder
    private func multiSelectionDetailView(_ targets: [MessageSummary]) -> some View {
        let count = targets.count
        let allInTrash = !targets.isEmpty && targets.allSatisfy { store.isMessageInTrash($0) }
        let allInTrashOrArchive = !targets.isEmpty && targets.allSatisfy {
            store.isMessageInTrash($0) || store.isMessageInArchive($0)
        }
        let shouldMarkRead = targets.contains { !$0.isRead }

        VStack(spacing: PlumeMetrics.space4) {
            ZStack {
                Circle()
                    .fill(palette.accentPrimarySoft)
                    .frame(width: 60, height: 60)
                Image(systemName: "tray.2")
                    .font(.system(size: 24, weight: .light))
                    .foregroundStyle(palette.accentPrimary)
            }

            VStack(spacing: 6) {
                Text(store.lf("multiselect.title", Int64(count)))
                    .plumeFont(PlumeTypography.windowTitle)
                    .foregroundStyle(palette.inkPrimary)
                Text(store.l("multiselect.subtitle"))
                    .plumeFont(PlumeTypography.callout)
                    .foregroundStyle(palette.inkSecondary)
            }

            HStack(spacing: PlumeMetrics.space2 + 2) {
                PlumeSubtlePillButton(
                    title: store.l(shouldMarkRead ? "action.mark_read" : "action.mark_unread"),
                    systemImage: shouldMarkRead ? "envelope.open" : "envelope.badge"
                ) {
                    Task { await store.setMessagesRead(targets, isRead: shouldMarkRead) }
                }

                if allInTrashOrArchive {
                    PlumeSubtlePillButton(
                        title: store.l("action.move_to_inbox"),
                        systemImage: "tray.and.arrow.down"
                    ) {
                        Task { await store.moveMessagesToInbox(targets) }
                    }
                } else {
                    PlumeSubtlePillButton(
                        title: store.l("action.archive"),
                        systemImage: "archivebox"
                    ) {
                        Task { await store.archiveMessages(targets) }
                    }
                }

                PlumeSubtlePillButton(
                    title: store.l(allInTrash ? "action.delete_permanently" : "action.delete"),
                    systemImage: "trash",
                    prominentTint: palette.accentDanger
                ) {
                    Task { await store.deleteMessages(targets) }
                }
            }

            Button(store.l("multiselect.clear")) {
                store.selectSingleMessage(targets.first?.id)
            }
            .buttonStyle(PlumePressButtonStyle())
            .plumeFont(PlumeTypography.caption)
            .foregroundStyle(palette.inkTertiary)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(palette.canvasDetail)
    }

    // MARK: - Helpers & Apple Translation Pipeline (Preserved Verbatim)

    private struct SendableSessionBox: @unchecked Sendable {
        let session: TranslationSession
    }

    nonisolated private static func performTranslations(
        _ session: TranslationSession,
        requests: [TranslationSession.Request]
    ) async throws -> [TranslationSession.Response] {
        let box = SendableSessionBox(session: session)
        let chunkSize = 60
        var allResponses: [TranslationSession.Response] = []
        allResponses.reserveCapacity(requests.count)
        var firstError: Error? = nil

        var start = 0
        while start < requests.count {
            let end = min(start + chunkSize, requests.count)
            nonisolated(unsafe) let batch = Array(requests[start..<end])
            do {
                let batchResponses = try await box.session.translations(from: batch)
                allResponses.append(contentsOf: batchResponses)
            } catch {
                if firstError == nil {
                    firstError = error
                }
                // Mixed-script / brand-token segments can cause Apple's batch call to throw
                // `unableToTranslate` for the whole chunk; degrade gracefully per segment so
                // translatable prose still succeeds while untranslatable tokens stay intact.
                for req in batch {
                    nonisolated(unsafe) let single = [req]
                    if let one = try? await box.session.translations(from: single) {
                        allResponses.append(contentsOf: one)
                    }
                }
            }
            start = end
        }

        if allResponses.isEmpty, let firstError {
            throw firstError
        }
        return allResponses
    }

    private func isDraftDetail(_ detail: MessageDetail) -> Bool {
        if detail.summary.isDraft { return true }
        switch store.selection {
        case .smart(.drafts):
            return true
        case .folder(let accountId, let path, _):
            if let folder = store.folders.first(where: { $0.accountId == accountId && $0.path == path }),
               folder.specialUse == .drafts {
                return true
            }
            return path.lowercased().contains("draft")
        default:
            return false
        }
    }

    private func tomorrowNineAm() -> Date {
        let tomorrow = Calendar.current.date(byAdding: .day, value: 1, to: Date()) ?? Date().addingTimeInterval(86400)
        return Calendar.current.date(bySettingHour: 9, minute: 0, second: 0, of: tomorrow) ?? tomorrow
    }
}

// MARK: - Private Atelier Controls

private struct TriageToolbarMenuButton: View {
    let currentCategory: MailCategory
    let isClassifying: Bool
    let localeCode: String
    let helpText: String
    let sectionTitle: String
    let aiReclassifyTitle: String
    let onSelectCategory: (MailCategory) -> Void
    let onAiReclassify: () -> Void
    let createRuleForSenderTitle: String
    let onCreateRuleForSender: () -> Void

    @Environment(\.plumePalette) private var palette
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var isHovering: Bool = false

    private var isActive: Bool {
        currentCategory != .primary
    }

    private var activeTint: Color {
        switch currentCategory {
        case .promotions: palette.accentWarning
        case .newsletters: palette.accentAi
        case .updates: palette.accentPrimary
        case .primary: palette.accentPrimary
        }
    }

    private var foregroundColor: Color {
        if isActive {
            return activeTint
        }
        return isHovering ? palette.inkPrimary : palette.inkSecondary
    }

    private var backgroundFill: Color {
        if isActive {
            return activeTint.opacity(palette.isDark ? 0.20 : 0.13)
        }
        return isHovering ? palette.surfaceHover : .clear
    }

    var body: some View {
        let shape = PlumeMetrics.roundedShape(PlumeMetrics.radiusSm)
        Menu {
            Section(sectionTitle) {
                ForEach(MailCategory.allCases) { category in
                    Button {
                        onSelectCategory(category)
                    } label: {
                        HStack {
                            Text(category.localizedTitle(localeCode: localeCode))
                            if category == currentCategory {
                                Image(systemName: "checkmark")
                            }
                        }
                    }
                }
            }

            Divider()

            Button {
                onAiReclassify()
            } label: {
                Label(aiReclassifyTitle, systemImage: "sparkles")
            }
            .disabled(isClassifying)

            Divider()

            Button {
                onCreateRuleForSender()
            } label: {
                Label(createRuleForSenderTitle, systemImage: "slider.horizontal.3")
            }
        } label: {
            Group {
                if isClassifying {
                    ProgressView()
                        .controlSize(.mini)
                        .scaleEffect(0.75)
                } else {
                    Image(systemName: "tray.2")
                        .font(.system(size: 13, weight: isActive ? .semibold : .medium))
                        .foregroundStyle(foregroundColor)
                }
            }
            .frame(width: PlumeMetrics.iconButtonSize, height: PlumeMetrics.iconButtonSize)
            .background(shape.fill(backgroundFill))
            .contentShape(shape)
            .animation(PlumeMotion.adaptive(PlumeMotion.hover, reduceMotion: reduceMotion), value: isHovering)
        }
        .menuStyle(.button)
        .buttonStyle(.plain)
        .menuIndicator(.hidden)
        .focusEffectDisabled()
        .fixedSize()
        .onHover { isHovering = $0 }
        .help(helpText)
        .accessibilityLabel(helpText)
    }
}

private struct ExportToolbarMenuButton: View {
    let helpText: String
    let printTitle: String
    let printHelpText: String
    let pdfTitle: String
    let markdownTitle: String
    let markdownThreadTitle: String
    let emlTitle: String
    let showThreadOption: Bool
    let onPrint: () -> Void
    let onExportPDF: () -> Void
    let onExportMarkdown: () -> Void
    let onExportMarkdownThread: () -> Void
    let onExportEML: () -> Void

    @Environment(\.plumePalette) private var palette
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var isHovering: Bool = false

    var body: some View {
        let shape = PlumeMetrics.roundedShape(PlumeMetrics.radiusSm)
        Menu {
            Button(action: onPrint) {
                Label("\(printTitle)  ⌘P", systemImage: "printer")
            }
            .help(printHelpText)

            Divider()

            Button(action: onExportPDF) {
                Label(pdfTitle, systemImage: "doc.richtext")
            }

            Button(action: onExportMarkdown) {
                Label(markdownTitle, systemImage: "doc.text")
            }

            if showThreadOption {
                Button(action: onExportMarkdownThread) {
                    Label(markdownThreadTitle, systemImage: "text.document")
                }
            }

            Button(action: onExportEML) {
                Label(emlTitle, systemImage: "envelope.open")
            }
        } label: {
            Image(systemName: "square.and.arrow.up")
                .font(.system(size: 13, weight: .medium))
                .foregroundStyle(isHovering ? palette.inkPrimary : palette.inkSecondary)
                .frame(width: PlumeMetrics.iconButtonSize, height: PlumeMetrics.iconButtonSize)
                .background(shape.fill(isHovering ? palette.surfaceHover : .clear))
                .contentShape(shape)
                .animation(PlumeMotion.adaptive(PlumeMotion.hover, reduceMotion: reduceMotion), value: isHovering)
        }
        .menuStyle(.button)
        .buttonStyle(.plain)
        .menuIndicator(.hidden)
        .focusEffectDisabled()
        .fixedSize()
        .onHover { isHovering = $0 }
        .help(helpText)
        .accessibilityLabel(helpText)
    }
}

struct PlumeSubtlePillButton: View {
    let title: String
    var systemImage: String? = nil
    var prominentTint: Color? = nil
    var horizontalPadding: CGFloat = 10
    var isLoading: Bool = false
    var isDisabled: Bool = false
    let action: () -> Void

    @Environment(\.plumePalette) private var palette
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var isHovering: Bool = false

    var body: some View {
        let effectivelyDisabled = isDisabled || isLoading
        Button(action: action) {
            HStack(spacing: 5) {
                if isLoading {
                    ProgressView()
                        .controlSize(.mini)
                        .scaleEffect(0.75)
                        .frame(width: 11, height: 11)
                } else if let systemImage {
                    Image(systemName: systemImage)
                        .font(.system(size: 11, weight: .semibold))
                }
                Text(title)
                    .plumeFont(PlumeTypography.caption)
                    .fontWeight(.medium)
                    .lineLimit(1)
            }
            .foregroundStyle(foregroundColor)
            .padding(.horizontal, horizontalPadding)
            .padding(.vertical, 5)
            .background(
                PlumeMetrics.roundedShape(PlumeMetrics.radiusSm)
                    .fill(backgroundColor)
            )
            .overlay(
                PlumeMetrics.roundedShape(PlumeMetrics.radiusSm)
                    .strokeBorder(borderColor, lineWidth: 1)
            )
            .contentShape(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm))
            .animation(PlumeMotion.adaptive(PlumeMotion.hover, reduceMotion: reduceMotion), value: isHovering)
        }
        .buttonStyle(PlumePressButtonStyle())
        .disabled(effectivelyDisabled)
        .opacity(effectivelyDisabled ? 0.55 : 1)
        .onHover { isHovering = $0 }
    }

    private var foregroundColor: Color {
        if prominentTint != nil {
            return palette.inkOnAccent
        }
        return isHovering ? palette.inkPrimary : palette.inkSecondary
    }

    private var backgroundColor: Color {
        if let prominentTint {
            return isHovering ? prominentTint.opacity(0.90) : prominentTint
        }
        return isHovering ? palette.surfaceHover : palette.surfaceSubtle
    }

    private var borderColor: Color {
        if prominentTint != nil {
            return .clear
        }
        return isHovering ? palette.borderStrong : palette.borderSubtle
    }
}

private struct AttachmentChipButton: View {
    let filename: String
    let sizeText: String
    let isDownloading: Bool
    let helpText: String
    let action: () -> Void

    @Environment(\.plumePalette) private var palette
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var isHovered: Bool = false

    private var fileIcon: String {
        let ext = (filename as NSString).pathExtension.lowercased()
        switch ext {
        case "pdf":
            return "doc.richtext.fill"
        case "png", "jpg", "jpeg", "gif", "webp", "heic", "svg":
            return "photo.fill"
        case "zip", "tar", "gz", "7z", "rar":
            return "doc.zipper"
        case "xls", "xlsx", "csv", "numbers":
            return "tablecells.fill"
        case "mp3", "wav", "m4a", "aac", "flac":
            return "waveform"
        case "mp4", "mov", "webm", "mkv":
            return "film.fill"
        case "swift", "rs", "ts", "js", "py", "json", "md", "html", "css":
            return "chevron.left.forwardslash.chevron.right"
        default:
            return "doc.fill"
        }
    }

    var body: some View {
        let shape = PlumeMetrics.roundedShape(PlumeMetrics.radiusSm + 2)
        Button(action: action) {
            HStack(spacing: 8) {
                ZStack {
                    PlumeMetrics.roundedShape(PlumeMetrics.radiusSm)
                        .fill(palette.accentPrimarySoft)
                        .frame(width: 28, height: 28)

                    if isDownloading {
                        ProgressView()
                            .controlSize(.small)
                            .scaleEffect(0.72)
                    } else {
                        Image(systemName: fileIcon)
                            .font(.system(size: 12.5, weight: .semibold))
                            .foregroundStyle(palette.accentPrimary)
                    }
                }

                VStack(alignment: .leading, spacing: 1.5) {
                    Text(filename)
                        .plumeFont(PlumeTypography.caption)
                        .fontWeight(.medium)
                        .foregroundStyle(palette.inkPrimary)
                        .lineLimit(1)
                    Text(sizeText)
                        .plumeFont(PlumeTypography.timestamp)
                        .foregroundStyle(palette.inkTertiary)
                }

                if !isDownloading {
                    Image(systemName: "arrow.down.circle")
                        .font(.system(size: 12, weight: .medium))
                        .foregroundStyle(isHovered ? palette.accentPrimary : palette.inkTertiary)
                        .padding(.leading, 2)
                }
            }
            .padding(.horizontal, 10)
            .padding(.vertical, 7)
            .background(
                shape.fill(isHovered && !isDownloading ? palette.surfaceCardElevated : palette.surfaceCard)
            )
            .overlay {
                if isHovered && !isDownloading {
                    shape.strokeBorder(palette.borderStrong, lineWidth: 1)
                } else if palette.isDark {
                    shape.strokeBorder(palette.specularRimGradient, lineWidth: 1)
                } else {
                    shape.strokeBorder(palette.borderSubtle, lineWidth: 1)
                }
            }
            .contentShape(shape)
            .animation(PlumeMotion.adaptive(PlumeMotion.hover, reduceMotion: reduceMotion), value: isHovered)
        }
        .buttonStyle(PlumePressButtonStyle())
        .disabled(isDownloading)
        .opacity(isDownloading ? 0.72 : 1)
        .onHover { isHovered = $0 }
        .help(helpText)
    }
}
