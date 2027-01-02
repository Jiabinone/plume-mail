import AppKit
import PlumeModels
import PlumeAppCore
import PlumePrivacyKit
import PlumePrivacyUI
import PlumeProductivityKit
import PlumeProductivityUI
import PlumeReaderKit
import PlumeReaderUI
import PlumeTriageUI
import SwiftUI
import Translation

struct MessageDetailView: View {
    @Bindable var store: AppStore
    @Environment(\.openWindow) var openWindow
    @Environment(\.openSettings) var openSettings
    @Environment(\.plumePalette) var palette
    @Environment(\.accessibilityReduceMotion) var reduceMotion
    @Environment(\.accessibilityReduceTransparency) var reduceTransparency

    enum TopBarCapsule: Equatable {
        case translation
        case ai
    }

    @State var translationConfiguration: TranslationSession.Configuration? = nil
    @State var manualLightPaperOverride: (messageId: String, value: Bool)? = nil
    @State var copiedOtpCode: String? = nil
    @State var copiedOtpResetTask: Task<Void, Never>? = nil
    @State var showAllRecipients: Bool = false
    @State var expandedTopCapsule: TopBarCapsule? = nil
    @State private var moreReaderActionsExpanded: Bool = false
    @State var preferredReaderResult: ReaderResultPresentation.Section = .summary
    @State var showDraftReplyPopover: Bool = false
    @State var draftReplyInstruction: String = ""
    @State var showSnoozePopover: Bool = false
    @State var showCustomSnoozePicker: Bool = false
    @State var customSnoozeDate: Date = Date().addingTimeInterval(3600 * 24)
    @State var showFollowUpPopover: Bool = false
    @State var showCustomFollowUpPicker: Bool = false
    @State var customFollowUpDate: Date = Date().addingTimeInterval(3600 * 24 * 3)
    @State var showSecurityDetails: Bool = false
    @State var showSecurityShieldPopover: Bool = false
    @State var isUpdatingDomainPolicy: Bool = false
    @State var pendingSuspiciousLink: SuspiciousLinkWarning? = nil
    @State var showSenderDossier: Bool = false
    @State var showLabelPicker: Bool = false
    @State var isAvatarHovered: Bool = false
    @State var isSenderNameHovered: Bool = false
    @State var structuredCardsEnabled: Bool = StructuredEntityPreferences.isEnabled()
    @State var structuredCardsCollapsed: Bool = StructuredEntityPreferences.isCollapsed()
    @State var cachedStructuredEntities: (messageId: String, entities: [StructuredEntity])? = nil
    @State var showParticipantsPopover: Bool = false
    @State var showReaderOutlinePopover: Bool = false
    @State var outlineScrollTarget: (anchorId: String, nonce: Int)? = nil
    @State var semanticFindScrollTarget: (quote: String, nonce: Int)? = nil
    @State var showLinkInspectorPopover: Bool = false
    @State var showTableExtractorSheet: Bool = false
    @State var showCodeInspectorSheet: Bool = false
    @State var showStakeholdersAiStudio: Bool = false
    @State var readAloudService = EmailReadAloudService()
    @State var actionTasksStore: EmailActionTaskStore? = nil
    @State var cachedActionTasks: CachedActionTasksState? = nil
    @State var actionTasksCollapsed: Bool = true
    @State var relatedThreadsCollapsed: Bool = true
    @State var isExportingActionTasks: Bool = false
    @State var actionTaskExportFeedback: RemindersExportResult? = nil
    @State var selectionAssist = SelectionTranslateViewState()

    var isSenderHeaderHovered: Bool {
        isAvatarHovered || isSenderNameHovered
    }

    var body: some View {
        detailContentBody
            .background(palette.canvasDetail)
            .onChange(of: store.selectedDetail?.summary.id) { _, _ in
                handleSelectedDetailChanged()
            }
            .onDisappear {
                readAloudService.stop()
                resetSelectionTranslateState()
            }
            .onAppear {
                handleDetailAppear()
            }
            .onChange(of: store.isDemoMode) { _, _ in
                readAloudService.configureForDemoIfNeeded(isDemo: isEffectiveDemoModeForActionTasks)
                refreshActionTasks(for: store.selectedDetail)
            }
            .onChange(of: store.launchOpenDossier) { _, _ in
                consumeLaunchOpenDossierIfNeeded()
            }
            .alert(
                store.l("security.link_guard.title"),
                isPresented: suspiciousLinkAlertBinding,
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
                handleSnoozePopoverTrigger()
            }
            .onChange(of: store.showTranslationBar) { _, isShown in
                if isShown {
                    expandedTopCapsule = .translation
                } else if expandedTopCapsule == .translation {
                    expandedTopCapsule = nil
                }
            }
            .onChange(of: readerResultPresentation.loading, initial: true) { _, section in
                if let section {
                    preferredReaderResult = section
                }
            }
            .onChange(of: store.showAiPanel) { _, isShown in
                if !isShown && expandedTopCapsule == .ai {
                    expandedTopCapsule = nil
                }
            }
            .onChange(of: store.systemTranslationRequestNonce) { _, _ in
                handleSystemTranslationRequest()
            }
            .translationTask(translationConfiguration) { session in
                await handleSystemTranslationSession(session)
            }
    }

    @ViewBuilder
    private var detailContentBody: some View {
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

    private var suspiciousLinkAlertBinding: Binding<Bool> {
        Binding(
            get: { pendingSuspiciousLink != nil },
            set: { isPresented in
                if !isPresented {
                    pendingSuspiciousLink = nil
                }
            }
        )
    }

    private func handleSelectedDetailChanged() {
        moreReaderActionsExpanded = false
        showAllRecipients = false
        expandedTopCapsule = nil
        preferredReaderResult = .summary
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
        showSecurityShieldPopover = false
        pendingSuspiciousLink = nil
        showSenderDossier = false
        showLabelPicker = false
        showParticipantsPopover = false
        showReaderOutlinePopover = false
        outlineScrollTarget = nil
        semanticFindScrollTarget = nil
        showLinkInspectorPopover = false
        showTableExtractorSheet = false
        showCodeInspectorSheet = false
        showStakeholdersAiStudio = false
        readAloudService.stop()
        resetSelectionTranslateState()
        glossarySession.resetForMessageChange()
        relatedThreadsCollapsed = true
        actionTasksCollapsed = true
        refreshStructuredEntities(for: store.selectedDetail)
        refreshActionTasks(for: store.selectedDetail)
        consumeLaunchOpenDossierIfNeeded()
    }

    private func handleDetailAppear() {
        structuredCardsEnabled = StructuredEntityPreferences.isEnabled()
        structuredCardsCollapsed = StructuredEntityPreferences.isCollapsed()
        readAloudService.configureForDemoIfNeeded(isDemo: isEffectiveDemoModeForActionTasks)
        refreshStructuredEntities(for: store.selectedDetail)
        refreshActionTasks(for: store.selectedDetail)
        consumeLaunchOpenDossierIfNeeded()
    }

    private func handleSnoozePopoverTrigger() {
        guard let detail = store.selectedDetail, !isDraftDetail(detail) else { return }
        showFollowUpPopover = false
        showCustomSnoozePicker = false
        customSnoozeDate = detail.summary.snoozeUntilTs.map { Date(timeIntervalSince1970: TimeInterval($0)) } ?? tomorrowNineAm()
        showSnoozePopover = true
    }

    private func handleSystemTranslationRequest() {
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

    private func handleSystemTranslationSession(_ session: TranslationSession) async {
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

    func refreshStructuredEntities(for detail: MessageDetail?) {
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

    func consumeLaunchOpenDossierIfNeeded() {
        guard store.launchOpenDossier, store.selectedDetail != nil else { return }
        store.launchOpenDossier = false
        Task { @MainActor in
            try? await Task.sleep(for: .milliseconds(120))
            guard store.selectedDetail != nil else { return }
            showSenderDossier = true
        }
    }

    // MARK: - Reading Canvas

    func messageReadingCanvas(_ detail: MessageDetail) -> some View {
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
        let baseHtmlBody = effectiveHtmlBody(for: detail) ?? demoTableHtmlBody(for: detail)
        let showingHtmlBody: Bool = {
            if let renderedHtml = activeTranslatedHtml, !renderedHtml.isEmpty {
                return true
            }
            if activeTranslation != nil && store.translationDisplayMode != .original {
                return false
            }
            if let html = baseHtmlBody, !html.isEmpty {
                return true
            }
            return false
        }()
        let effectiveHtmlForPaper: String? = (activeTranslatedHtml?.isEmpty == false)
            ? activeTranslatedHtml
            : baseHtmlBody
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
        let showSecurityBanner = detail.security.riskLevel != .none
        let resultPresentation = readerResultPresentation
        let showPrivacyBanner = detail.blockedRemoteCount > 0 && !detail.remoteAllowed

        return VStack(spacing: 0) {
            detailActionBar(
                detail,
                showingHtmlBody: showingHtmlBody,
                effectiveForceLightPaper: effectiveForceLightPaper,
                autoRecommendedLightPaper: autoRecommendedLightPaper,
                hasHiddenStructuredCards: !extractedEntities.isEmpty && !structuredCardsEnabled,
                moreActionsExpanded: Binding(
                    // 快捷键和提醒横幅也能打开弹窗，紧凑栏要同时显示对应的锚点。
                    get: { moreReaderActionsExpanded || showSnoozePopover || showFollowUpPopover },
                    set: { moreReaderActionsExpanded = $0 }
                )
            )

            // 风险警告独立于可滚动的信头，展开任务或会话时仍能看到。
            if showSecurityBanner {
                securityWarningBanner(detail)
                    .padding(.horizontal, PlumeMetrics.space6)
                    .padding(.vertical, PlumeMetrics.space2)
            }

            ReaderBodyFirstLayout(localeCode: store.effectiveLocaleCode, resultPresentation: resultPresentation) { timelineExpanded in
                VStack(spacing: 0) {
                    detailHeader(detail)

                    if showPrivacyBanner || resultPresentation.showsCard {
                        // 定位结果时，远程内容警示与结果一起出现在信头滚动区。
                        VStack(spacing: PlumeMetrics.space2) {
                            if showPrivacyBanner {
                                privacyBanner(detail)
                            }
                            if resultPresentation.showsCard {
                                aiResultCard(detail)
                                    .transition(PlumeMotion.revealTransition(edge: .top, reduceMotion: reduceMotion))
                            }
                        }
                        .padding(.horizontal, PlumeMetrics.space6)
                        .padding(.bottom, PlumeMetrics.space2)
                        .readerHeaderRow(isResult: true)
                        .id(ReaderResultPresentation.Destination.result)
                        .animation(PlumeMotion.adaptive(PlumeMotion.standard, reduceMotion: reduceMotion),
                                   value: resultPresentation.showsCard)
                    }

                    // 让标签和阅读工具按自身宽度换行，避免每个入口独占一行。
                    PlumeFlowLayout(horizontalSpacing: PlumeMetrics.space2, verticalSpacing: PlumeMetrics.space1) {
                        detailLabels(detail)
                        threadParticipantsStrip(detail)
                        readerOutlineStrip(
                            detail,
                            showingHtmlBody: showingHtmlBody,
                            effectiveHtml: effectiveHtmlForPaper
                        )
                        emailTablesStrip(detail, effectiveHtml: effectiveHtmlForPaper)
                        codeInspectorStrip(detail, effectiveHtml: effectiveHtmlForPaper)
                    }
                    .padding(.horizontal, PlumeMetrics.space6)
                    .padding(.bottom, PlumeMetrics.space2)
                    .readerHeaderRow()

                    if readAloudService.isActive(for: detail.summary.id) {
                        readAloudPlayerBar(detail)
                    }

                    let bounceDiagnostic: BounceDiagnosticItem? = isDraftDetail(detail)
                        ? nil
                        : BounceRecoveryEngine.parseBounce(
                            detail: detail,
                            ownAddresses: Set(store.accounts.map { BounceRecoveryStore.normalizeRecipient($0.email.address) }),
                            hygieneState: BounceRecoveryStore.shared(isDemoMode: store.isDemoMode || store.launchDemoMode).snapshot()
                        )
                    let showTriageBanner = !isDraftDetail(detail)
                        && (detail.summary.category == .promotions || detail.summary.category == .newsletters)
                    let showActionTasks = shouldShowActionTasksCard(for: detail)
                    let relatedThreads: [RelatedThreadCandidate] = isDraftDetail(detail)
                        ? []
                        : RelatedThreadsEngine.findRelated(
                            to: detail,
                            in: RelatedThreadsEngine.mergeCandidates(
                                primary: store.messages,
                                secondary: store.recentUnreadMessages
                            )
                        )
                    let showRelatedThreads = !relatedThreads.isEmpty
                    let hasCards = bounceDiagnostic != nil
                        || detail.summary.otpCode != nil
                        || showTriageBanner
                        || detail.summary.snoozeUntilTs != nil
                        || detail.summary.followUpAtTs != nil
                        || !detail.calendarInvites.isEmpty
                        || showStructuredCards
                        || showActionTasks
                        || showRelatedThreads
                        || (store.showTranslationBar && store.translationError != nil)
                        || shouldShowTranslationTelemetryBanner(detail)
                        || !detail.attachments.isEmpty

                    if hasCards {
                        VStack(spacing: PlumeMetrics.space2) {
                            if let bounceDiagnostic {
                                BounceDiagnosticCardView(store: store, item: bounceDiagnostic)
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
                                    // 展开收件人后空间不足时，将邀请卡移到下一段，避免切掉标题。
                                    .readerHeaderRow()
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

                            if showActionTasks {
                                actionTasksCardSection(detail)
                                    .readerHeaderRow()
                            }

                            if showRelatedThreads {
                                RelatedThreadsCardView(
                                    store: store,
                                    detail: detail,
                                    candidates: relatedThreads,
                                    isCollapsed: $relatedThreadsCollapsed
                                )
                                .padding(.horizontal, PlumeMetrics.space6)
                                .readerHeaderRow()
                                .transition(PlumeMotion.revealTransition(edge: .top, reduceMotion: reduceMotion))
                            }

                            if store.showTranslationBar, let err = store.translationError {
                                translationErrorBanner(detail, error: err)
                                    .padding(.horizontal, PlumeMetrics.space6)
                                    .transition(PlumeMotion.revealTransition(edge: .top, reduceMotion: reduceMotion))
                            }

                            if shouldShowTranslationTelemetryBanner(detail) {
                                translationReasoningTelemetryBanner(detail)
                                    .padding(.horizontal, PlumeMetrics.space6)
                                    .transition(PlumeMotion.revealTransition(edge: .top, reduceMotion: reduceMotion))
                            }

                            if !detail.attachments.isEmpty {
                                attachmentsStrip(detail)
                                    .readerHeaderRow()
                            }
                        }
                        .padding(.bottom, PlumeMetrics.space2)
                        .animation(PlumeMotion.adaptive(PlumeMotion.standard, reduceMotion: reduceMotion), value: showTriageBanner)
                        .animation(PlumeMotion.adaptive(PlumeMotion.standard, reduceMotion: reduceMotion), value: store.translationError != nil)
                        .animation(PlumeMotion.adaptive(PlumeMotion.standard, reduceMotion: reduceMotion), value: showStructuredCards)
                        .animation(PlumeMotion.adaptive(PlumeMotion.standard, reduceMotion: reduceMotion), value: showActionTasks)
                        .animation(PlumeMotion.adaptive(PlumeMotion.standard, reduceMotion: reduceMotion), value: showRelatedThreads)
                    }

                    if store.threadMessages.count > 1 {
                        Rectangle()
                            .fill(palette.borderSubtle)
                            .frame(height: 1)
                        ThreadTimelineView(
                            store: store, currentMessageId: detail.summary.id, isExpanded: timelineExpanded
                        )
                        .readerHeaderRow(isTimeline: true)
                        .id(ReaderResultPresentation.Destination.timeline)
                    }
                }
            } message: {
                Group {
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
                            scrollToOutlineAnchor: outlineScrollTarget,
                            highlightPassageQuote: semanticFindScrollTarget,
                            onInterceptSuspiciousLink: { warning in
                                pendingSuspiciousLink = warning
                            },
                            onSelectionChange: { selection in
                                handleWebViewSelectionChange(selection, for: detail)
                            },
                            glossaryHighlights: activeGlossaryDescriptors(for: detail),
                            focusGlossaryTarget: glossarySession.focusTarget,
                            onSelectGlossaryHit: { handleGlossaryWebViewClick($0, for: detail) }
                        )
                    } else if let translation = activeTranslation,
                              store.translationDisplayMode != .original {
                        if store.translationDisplayMode == .bilingual {
                            bilingualBodyView(translation: translation)
                        } else {
                            translatedBodyView(translation: translation)
                        }
                    } else if let html = baseHtmlBody, !html.isEmpty {
                        EmailWebView(
                            html: html,
                            allowRemote: detail.remoteAllowed,
                            forceLightPaper: effectiveForceLightPaper,
                            zoomLevel: store.readerZoom,
                            maxContentWidth: store.readerWidthMode.maxContentWidth,
                            mismatchedLinks: detail.security.mismatchedLinks,
                            scrollToOutlineAnchor: outlineScrollTarget,
                            highlightPassageQuote: semanticFindScrollTarget,
                            onInterceptSuspiciousLink: { warning in
                                pendingSuspiciousLink = warning
                            },
                            onSelectionChange: { selection in
                                handleWebViewSelectionChange(selection, for: detail)
                            },
                            glossaryHighlights: activeGlossaryDescriptors(for: detail),
                            focusGlossaryTarget: glossarySession.focusTarget,
                            onSelectGlossaryHit: { handleGlossaryWebViewClick($0, for: detail) }
                        )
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
                    }
                }
                .frame(minWidth: 0, maxWidth: .infinity, minHeight: 0, maxHeight: .infinity)
                .overlay(alignment: .topTrailing) {
                    selectionTranslateOverlay(detail)
                }
            }
            .id(detail.summary.id)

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
        .sheet(isPresented: $showTableExtractorSheet) {
            tableExtractorSheetContent(detail, effectiveHtml: effectiveHtmlForPaper)
        }
        .sheet(isPresented: $showCodeInspectorSheet) {
            codeInspectorSheetContent(detail, effectiveHtml: effectiveHtmlForPaper)
        }
        .sheet(isPresented: $showStakeholdersAiStudio) {
            threadStakeholdersAiSheet(for: detail)
        }
        .sheet(item: glossaryInspectorBinding) { item in
            glossaryInspectorSheetContent(detail, item: item)
        }
        .animation(
            PlumeMotion.adaptive(PlumeMotion.standard, reduceMotion: reduceMotion),
            value: readAloudService.isActive(for: detail.summary.id)
        )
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

    func isDraftDetail(_ detail: MessageDetail) -> Bool {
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

    func tomorrowNineAm() -> Date {
        let tomorrow = Calendar.current.date(byAdding: .day, value: 1, to: Date()) ?? Date().addingTimeInterval(86400)
        return Calendar.current.date(bySettingHour: 9, minute: 0, second: 0, of: tomorrow) ?? tomorrow
    }
}
