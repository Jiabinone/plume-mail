import AppKit
import PlumeModels
import PlumeAppCore
import PlumeComposeUI
import PlumeProductivityUI
import PlumeComposeKit
import PlumeProductivityKit
import SwiftUI

private final class WeakQuickReplyWindowBox {
    weak var window: NSWindow?
}

private struct QuickReplyWindowObserver: NSViewRepresentable {
    let windowBox: WeakQuickReplyWindowBox

    private final class ObserverView: NSView {
        weak var windowBox: WeakQuickReplyWindowBox?

        override func viewDidMoveToWindow() {
            super.viewDidMoveToWindow()
            windowBox?.window = window
        }
    }

    func makeNSView(context: Context) -> NSView {
        let view = ObserverView()
        view.windowBox = windowBox
        windowBox.window = view.window
        return view
    }

    func updateNSView(_ nsView: NSView, context: Context) {
        if let observer = nsView as? ObserverView {
            observer.windowBox = windowBox
        }
        windowBox.window = nsView.window
    }

    static func dismantleNSView(_ nsView: NSView, coordinator: ()) {
        (nsView as? ObserverView)?.windowBox?.window = nil
    }
}

struct QuickReplyBarView: View {
    @Bindable var store: AppStore
    let detail: MessageDetail
    let onExpandToCompose: (_ replyAll: Bool, _ body: String) -> Void

    @Environment(\.plumePalette) var palette
    @Environment(\.accessibilityReduceMotion) var reduceMotion

    @State var isExpanded: Bool = false
    @State private var replyAll: Bool = false
    @State private var isSending: Bool = false
    @State private var showTemplatesPopover: Bool = false
    @State private var lastUsedTemplateId: String? = nil
    @State private var isCollapsedHovering: Bool = false
    @State private var launchExpandedMessageId: String? = nil
    @State private var isViewMounted: Bool = false
    @State private var pendingFocusWorkItem: DispatchWorkItem? = nil
    @State private var focusGeneration: Int = 0
    @State private var windowBox = WeakQuickReplyWindowBox()
    @State var crossLangState = QuickReplyCrossLangState()
    @State var crossLangTask: Task<Void, Never>? = nil
    @State var aiChipsState = QuickReplyAiChipsState()
    @State var aiChipsTask: Task<Void, Never>? = nil
    @FocusState private var isEditorFocused: Bool

    var messageId: String {
        detail.summary.id
    }

    var draftText: String {
        store.quickReplyDrafts[messageId] ?? ""
    }

    var draftBinding: Binding<String> {
        Binding(
            get: { store.quickReplyDrafts[messageId] ?? "" },
            set: { newValue in
                if newValue.isEmpty {
                    store.quickReplyDrafts.removeValue(forKey: messageId)
                } else {
                    store.quickReplyDrafts[messageId] = newValue
                }
            }
        )
    }

    private var accountId: String {
        detail.summary.accountId.isEmpty ? store.preferredAccountId : detail.summary.accountId
    }

    var selfEmail: String? {
        store.accounts.first(where: { $0.id == accountId })?.email.address
    }

    private var myDisplayName: String {
        let account = store.accounts.first(where: { $0.id == accountId })
        return account?.email.name ?? account?.displayName ?? ""
    }

    private var replyRecipients: (to: [EmailAddress], cc: [EmailAddress]) {
        QuickReplyHelper.buildRecipients(detail: detail, selfEmail: selfEmail, replyAll: false)
    }

    private var replyAllRecipients: (to: [EmailAddress], cc: [EmailAddress]) {
        QuickReplyHelper.buildRecipients(detail: detail, selfEmail: selfEmail, replyAll: true)
    }

    private var canReplyAll: Bool {
        replyAllRecipients.to != replyRecipients.to || replyAllRecipients.cc != replyRecipients.cc
    }

    var effectiveReplyAll: Bool {
        replyAll && canReplyAll
    }

    private var activePlan: QuickReplyPlan {
        QuickReplyHelper.buildPlan(
            detail: detail,
            selfEmail: selfEmail,
            replyAll: effectiveReplyAll,
            body: draftText
        )
    }

    private var targetPresentation: QuickReplyTargetPresentation {
        QuickReplyTargetPresentation(plan: activePlan, security: detail.security)
    }

    private var canSend: Bool {
        !isSending && QuickReplyHelper.canSend(body: draftText, to: activePlan.to)
    }

    var smartReplyChips: [SmartReplyChip] {
        SmartReplyChipEngine.suggestions(
            for: detail,
            selfEmail: selfEmail,
            fallbackLocaleCode: store.effectiveLocaleCode
        )
    }

    private var shouldShowSmartReplyChips: Bool {
        !smartReplyChips.isEmpty
            && draftText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
    }

    private var templateContext: ReplyTemplateRenderer.Context {
        ReplyTemplateRenderer.Context(
            senderName: detail.summary.from.name,
            senderEmail: detail.summary.from.address,
            subject: detail.summary.subject,
            myName: myDisplayName
        )
    }

    private var pendingSlashMatch: (token: String, template: ReplyTemplate)? {
        guard let tokenMatch = ReplyTemplateRenderer.trailingSlashToken(in: draftText) else {
            return nil
        }
        guard let expansion = ReplyTemplateRenderer.expandTrailingSlash(
            in: draftText,
            templates: store.replyTemplates,
            context: templateContext
        ) else {
            return nil
        }
        return (token: tokenMatch.token, template: expansion.matchedTemplate)
    }

    var body: some View {
        VStack(spacing: 0) {
            Rectangle()
                .fill(palette.borderSubtle)
                .frame(height: 1)

            Group {
                if isExpanded {
                    expandedComposer
                        .transition(PlumeMotion.revealTransition(edge: .bottom, reduceMotion: reduceMotion))
                } else {
                    VStack(alignment: .leading, spacing: PlumeMetrics.space2) {
                        if shouldShowSmartReplyChips {
                            smartReplyStrip
                        }
                        collapsedBar
                    }
                    .transition(.opacity)
                }
            }
            .padding(.horizontal, PlumeMetrics.space4)
            .padding(.vertical, 10)
        }
        .background(palette.canvasDetail)
        .background(QuickReplyWindowObserver(windowBox: windowBox))
        .onAppear {
            isViewMounted = true
            syncCrossLangForCurrentMessage()
            syncAiSmartChipsForCurrentMessage()
            syncExpansionForCurrentMessage(consumeLaunchFlag: true)
        }
        .onDisappear {
            isViewMounted = false
            focusGeneration &+= 1
            pendingFocusWorkItem?.cancel()
            pendingFocusWorkItem = nil
            crossLangTask?.cancel()
            crossLangTask = nil
            cancelAiSmartChipsTask()
            unregisterActiveQuickReplyStream(cancelRemote: true)
        }
        .onChange(of: messageId) { _, _ in
            focusGeneration &+= 1
            pendingFocusWorkItem?.cancel()
            pendingFocusWorkItem = nil
            replyAll = false
            lastUsedTemplateId = nil
            isSending = false
            showTemplatesPopover = false
            syncCrossLangForCurrentMessage()
            syncAiSmartChipsForCurrentMessage()
            syncExpansionForCurrentMessage(consumeLaunchFlag: true)
        }
        .onChange(of: store.launchOpenQuickReply) { _, shouldOpen in
            if shouldOpen && store.hasCompletedLaunchRouting {
                expandAndFocus(consumeLaunchFlag: true)
            }
        }
        .onChange(of: store.hasCompletedLaunchRouting) { _, ready in
            if ready && store.launchOpenQuickReply {
                expandAndFocus(consumeLaunchFlag: true)
            }
        }
        .onChange(of: store.quickReplyFocusNonce) { _, _ in
            expandAndFocus(consumeLaunchFlag: false)
        }
        .onChange(of: draftText) { oldValue, newValue in
            handleSlashSpaceExpansion(oldValue: oldValue, newValue: newValue)
        }
    }

    // MARK: - Collapsed Bar

    private var collapsedBar: some View {
        let capsuleShape = PlumeMetrics.roundedShape(PlumeMetrics.radiusMd)
        let presentation = targetPresentation
        let addresses = presentation.helperText(
            toPrefix: store.l("quick_reply.to_prefix"),
            ccPrefix: store.l("quick_reply.cc_prefix")
        )
        let mode = store.l(effectiveReplyAll ? "quick_reply.mode.reply_all" : "quick_reply.mode.reply")
        let spokenLabel = [store.l("quick_reply.prompt"), mode, addresses].compactMap { $0 }.joined(separator: " · ")
        return HStack(spacing: PlumeMetrics.space2) {
            Button {
                expandAndFocus(consumeLaunchFlag: false)
            } label: {
                HStack(spacing: PlumeMetrics.space2) {
                    Image(systemName: "arrowshape.turn.up.left")
                        .font(.system(size: 12, weight: .medium))
                        .foregroundStyle(isCollapsedHovering ? palette.accentPrimary : palette.inkTertiary)

                    Text(store.l("quick_reply.prompt"))
                        .plumeFont(PlumeTypography.callout)
                        .foregroundStyle(palette.inkSecondary)
                        .lineLimit(1)

                    if let target = presentation.summary {
                        HStack(spacing: 4) {
                            Text(store.l("quick_reply.to_prefix"))
                                .font(.system(size: 10.5, weight: .semibold))
                                .foregroundStyle(palette.inkTertiary)
                            Text(target)
                                .plumeFont(PlumeTypography.caption)
                                .foregroundStyle(detail.security.requiresReplyReview ? palette.inkPrimary : palette.inkSecondary)
                                .lineLimit(1)
                                .truncationMode(.middle)
                        }
                        .padding(.horizontal, 6)
                        .padding(.vertical, 2)
                        .background(
                            PlumeMetrics.roundedShape(PlumeMetrics.radiusXs)
                                .fill(palette.surfaceSubtle)
                        )
                        .overlay(
                            PlumeMetrics.roundedShape(PlumeMetrics.radiusXs)
                                .strokeBorder(palette.borderSubtle, lineWidth: 1)
                        )
                        .help(addresses ?? target)
                    }

                    Spacer(minLength: 0)
                }
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .focusEffectDisabled()
            .accessibilityLabel(spokenLabel)

            collapsedCrossLangChip

            PlumeIconButton(
                systemImage: "arrow.up.left.and.arrow.down.right",
                size: 24,
                iconSize: 11,
                helpText: store.l("quick_reply.expand"),
                accessibilityLabelText: store.l("quick_reply.expand")
            ) {
                onExpandToCompose(effectiveReplyAll, draftText)
            }
        }
        .padding(.horizontal, PlumeMetrics.space3)
        .padding(.vertical, 7)
        .background(
            capsuleShape.fill(isCollapsedHovering ? palette.surfaceHover : palette.surfaceCard)
        )
        .overlay {
            if palette.isDark {
                capsuleShape.strokeBorder(palette.specularRimGradient, lineWidth: 1)
            } else {
                capsuleShape.strokeBorder(
                    isCollapsedHovering ? palette.borderStrong : palette.borderSubtle,
                    lineWidth: 1
                )
            }
        }
        .onHover { hovering in
            withAnimation(PlumeMotion.adaptive(PlumeMotion.hover, reduceMotion: reduceMotion)) {
                isCollapsedHovering = hovering
            }
        }
    }

    // MARK: - Expanded Composer

    private var expandedComposer: some View {
        let cardShape = PlumeMetrics.roundedShape(PlumeMetrics.radiusMd)
        return VStack(alignment: .leading, spacing: PlumeMetrics.space2) {
            metaHeaderRow

            Rectangle()
                .fill(palette.borderSubtle)
                .frame(height: 1)

            quickReplyAiAssistantBar

            TextField(
                store.l("quick_reply.placeholder"),
                text: draftBinding,
                prompt: Text(store.l("quick_reply.placeholder")).foregroundStyle(palette.inkSecondary),
                axis: .vertical
            )
            .textFieldStyle(.plain)
            .plumeFont(PlumeTypography.body)
            .foregroundStyle(palette.inkPrimary)
            .lineLimit(2...8)
            .focused($isEditorFocused)
            .padding(.horizontal, 2)
            .padding(.vertical, 2)
            .onKeyPress(.escape) {
                if draftText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                    collapseEditor()
                    return .handled
                }
                return .ignored
            }

            if let slashMatch = pendingSlashMatch {
                slashHintChip(token: slashMatch.token, template: slashMatch.template)
                    .transition(PlumeMotion.revealTransition(edge: .bottom, reduceMotion: reduceMotion))
            } else if shouldShowSmartReplyChips {
                smartReplyStrip
            }

            quickReplyBackTranslationStrip

            bottomActionBar
        }
        .padding(.horizontal, PlumeMetrics.space3)
        .padding(.vertical, 10)
        .background(cardShape.fill(palette.surfaceCard))
        .clipShape(cardShape)
        .overlay {
            if palette.isDark {
                cardShape.strokeBorder(palette.specularRimGradient, lineWidth: 1)
            } else {
                cardShape.strokeBorder(
                    isEditorFocused ? palette.accentPrimary.opacity(0.42) : palette.borderStrong.opacity(0.75),
                    lineWidth: 1
                )
            }
        }
        .plumeShadow(palette.shadowContact)
    }

    private var metaHeaderRow: some View {
        let presentation = targetPresentation
        let addresses = presentation.helperText(
            toPrefix: store.l("quick_reply.to_prefix"),
            ccPrefix: store.l("quick_reply.cc_prefix")
        ) ?? ""
        return HStack(alignment: .center, spacing: PlumeMetrics.space2) {
            if canReplyAll {
                modeSelector
            } else {
                Image(systemName: "arrowshape.turn.up.left")
                    .font(.system(size: 12, weight: .medium))
                    .foregroundStyle(palette.inkSecondary)
                    .accessibilityHidden(true)
            }

            VStack(alignment: .leading, spacing: 2) {
                HStack(spacing: 5) {
                    Text(store.l("quick_reply.to_prefix"))
                        .font(.system(size: 10.5, weight: .semibold))
                        .foregroundStyle(palette.inkSecondary)
                    Text(verbatim: presentation.toSummary)
                        .plumeFont(PlumeTypography.caption)
                        .fontWeight(detail.security.requiresReplyReview ? .medium : .regular)
                        .foregroundStyle(detail.security.requiresReplyReview ? palette.inkPrimary : palette.inkSecondary)
                        .lineLimit(1)
                        .truncationMode(.middle)
                }

                if !presentation.ccSummary.isEmpty {
                    HStack(spacing: 5) {
                        Text(store.l("quick_reply.cc_prefix"))
                            .font(.system(size: 10.5, weight: .semibold))
                            .foregroundStyle(palette.inkTertiary)
                        Text(verbatim: presentation.ccSummary)
                            .plumeFont(PlumeTypography.caption)
                            .foregroundStyle(palette.inkSecondary)
                            .lineLimit(1)
                            .truncationMode(.middle)
                    }
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .help(Text(verbatim: addresses))
            .accessibilityRepresentation {
                Text(verbatim: addresses)
            }

            PlumeIconButton(
                systemImage: "chevron.down",
                size: 24,
                iconSize: 11,
                helpText: store.l("quick_reply.collapse"),
                accessibilityLabelText: store.l("quick_reply.collapse")
            ) {
                collapseEditor()
            }
        }
    }

    private var modeSelector: some View {
        let shape = PlumeMetrics.roundedShape(PlumeMetrics.radiusSm)
        return HStack(spacing: 2) {
            modePillButton(
                label: store.l("quick_reply.mode.reply"),
                isSelected: !effectiveReplyAll
            ) {
                PlumeMotion.perform(PlumeMotion.snappy, reduceMotion: reduceMotion) {
                    replyAll = false
                }
            }

            modePillButton(
                label: store.l("quick_reply.mode.reply_all"),
                isSelected: effectiveReplyAll
            ) {
                PlumeMotion.perform(PlumeMotion.snappy, reduceMotion: reduceMotion) {
                    replyAll = true
                }
            }
        }
        .padding(2)
        .background(shape.fill(palette.surfaceSubtle))
        .overlay(shape.strokeBorder(palette.borderSubtle, lineWidth: 1))
        .fixedSize()
    }

    private func modePillButton(
        label: String,
        isSelected: Bool,
        action: @escaping () -> Void
    ) -> some View {
        let pillShape = PlumeMetrics.roundedShape(PlumeMetrics.radiusXs + 1)
        return Button(action: action) {
            Text(label)
                .font(.system(size: 11, weight: isSelected ? .semibold : .medium))
                .foregroundStyle(isSelected ? palette.accentPrimary : palette.inkSecondary)
                .padding(.horizontal, 8)
                .padding(.vertical, 3)
                .background(
                    pillShape.fill(isSelected ? palette.accentPrimarySoft : Color.clear)
                )
        }
        .buttonStyle(PlumePressButtonStyle(pressedScale: 0.96))
        .focusEffectDisabled()
        .accessibilityAddTraits(isSelected ? .isSelected : [])
    }

    private func slashHintChip(token: String, template: ReplyTemplate) -> some View {
        let chipShape = Capsule()
        return Button {
            expandCurrentSlashToken()
        } label: {
            HStack(spacing: 6) {
                Image(systemName: "text.insert")
                    .font(.system(size: 10.5, weight: .semibold))
                    .foregroundStyle(palette.accentPrimary)
                Text("/\(token)")
                    .font(.system(size: 10.5, weight: .semibold, design: .monospaced))
                    .foregroundStyle(palette.accentPrimary)
                Text("→")
                    .font(.system(size: 10.5, weight: .medium))
                    .foregroundStyle(palette.inkTertiary)
                Text(template.title)
                    .plumeFont(PlumeTypography.caption)
                    .fontWeight(.medium)
                    .foregroundStyle(palette.inkPrimary)
                    .lineLimit(1)
            }
            .padding(.horizontal, 9)
            .padding(.vertical, 4)
            .background(chipShape.fill(palette.accentPrimarySoft))
            .overlay(chipShape.strokeBorder(palette.accentPrimary.opacity(0.28), lineWidth: 1))
        }
        .buttonStyle(PlumePressButtonStyle(pressedScale: 0.97))
        .focusEffectDisabled()
    }

    private var bottomActionBar: some View {
        HStack(spacing: PlumeMetrics.space2) {
            PlumeIconButton(
                systemImage: "text.insert",
                label: store.l("quick_reply.templates"),
                isActive: showTemplatesPopover,
                size: 26,
                iconSize: 11.5,
                helpText: store.l("quick_reply.templates"),
                accessibilityLabelText: store.l("quick_reply.templates")
            ) {
                showTemplatesPopover.toggle()
            }
            .popover(isPresented: $showTemplatesPopover, arrowEdge: .top) {
                ReplyTemplatesPopover(
                    store: store,
                    onInsert: { template in
                        insertTemplate(template)
                    },
                    onDismiss: {
                        showTemplatesPopover = false
                    }
                )
            }

            PlumeIconButton(
                systemImage: "arrow.up.left.and.arrow.down.right",
                label: store.l("quick_reply.expand_short"),
                size: 26,
                iconSize: 11,
                helpText: store.l("quick_reply.expand"),
                accessibilityLabelText: store.l("quick_reply.expand")
            ) {
                onExpandToCompose(effectiveReplyAll, draftText)
            }

            Spacer(minLength: 0)

            Button {
                Task { await sendNow() }
            } label: {
                HStack(spacing: 5) {
                    if isSending {
                        ProgressView()
                            .controlSize(.mini)
                    } else {
                        Image(systemName: "paperplane.fill")
                            .font(.system(size: 11, weight: .semibold))
                    }
                    Text(store.l("quick_reply.send"))
                        .plumeFont(PlumeTypography.caption)
                        .fontWeight(.semibold)
                }
                .foregroundStyle(canSend ? palette.inkOnAccent : palette.inkSecondary)
                .padding(.horizontal, 12)
                .padding(.vertical, 5.5)
                .background(
                    PlumeMetrics.roundedShape(PlumeMetrics.radiusSm)
                        .fill(canSend ? palette.accentPrimary : palette.surfaceSubtle)
                )
            }
            .buttonStyle(PlumePressButtonStyle(pressedScale: 0.96))
            .focusEffectDisabled()
            .disabled(!canSend)
            .keyboardShortcut(.return, modifiers: .command)
            .help(store.l("quick_reply.send_help"))
            .accessibilityLabel(store.l("quick_reply.send_help"))
        }
    }

    // MARK: - Actions & Helpers

    private func syncExpansionForCurrentMessage(consumeLaunchFlag: Bool) {
        let hasDraft = !draftText.isEmpty
        if launchExpandedMessageId != messageId {
            launchExpandedMessageId = nil
        }
        let shouldStayExpanded = hasDraft || launchExpandedMessageId == messageId
        if store.launchOpenQuickReply {
            guard store.hasCompletedLaunchRouting else {
                isExpanded = shouldStayExpanded
                if !shouldStayExpanded {
                    isEditorFocused = false
                }
                return
            }
            expandAndFocus(consumeLaunchFlag: consumeLaunchFlag)
        } else {
            isExpanded = shouldStayExpanded
            if !shouldStayExpanded {
                focusGeneration &+= 1
                pendingFocusWorkItem?.cancel()
                pendingFocusWorkItem = nil
                isEditorFocused = false
            }
        }
    }

    func expandAndFocus(consumeLaunchFlag: Bool) {
        if consumeLaunchFlag && store.launchOpenQuickReply {
            store.launchOpenQuickReply = false
            launchExpandedMessageId = messageId
        }
        PlumeMotion.perform(PlumeMotion.snappy, reduceMotion: reduceMotion) {
            isExpanded = true
        }
        scheduleEditorFocus()
    }

    private func collapseEditor() {
        focusGeneration &+= 1
        pendingFocusWorkItem?.cancel()
        pendingFocusWorkItem = nil
        launchExpandedMessageId = nil
        isEditorFocused = false
        showTemplatesPopover = false
        PlumeMotion.perform(PlumeMotion.snappy, reduceMotion: reduceMotion) {
            isExpanded = false
        }
    }

    private var smartReplyStrip: some View {
        aiEnhancedSmartReplyStrip
    }

    func insertSmartReplyChip(_ chip: SmartReplyChip) {
        draftBinding.wrappedValue = chip.body
        expandAndFocus(consumeLaunchFlag: false)
    }

    private func insertTemplate(_ template: ReplyTemplate) {
        let rendered = ReplyTemplateRenderer.render(body: template.body, context: templateContext)
        draftBinding.wrappedValue = ReplyTemplateRenderer.insertRendered(rendered, into: draftText)
        lastUsedTemplateId = template.id
        scheduleEditorFocus()
    }

    private func scheduleEditorFocus() {
        pendingFocusWorkItem?.cancel()
        pendingFocusWorkItem = nil
        focusGeneration &+= 1
        let expectedGeneration = focusGeneration
        let targetMessageId = messageId
        let workItem = DispatchWorkItem { [weak windowBox] in
            guard focusGeneration == expectedGeneration else { return }
            pendingFocusWorkItem = nil
            guard isViewMounted,
                  isExpanded,
                  store.selectedMessageId == targetMessageId,
                  let window = windowBox?.window,
                  window.isVisible else {
                return
            }
            isEditorFocused = true
        }
        pendingFocusWorkItem = workItem
        DispatchQueue.main.async(execute: workItem)
    }

    private func expandCurrentSlashToken() {
        guard let expansion = ReplyTemplateRenderer.expandTrailingSlash(
            in: draftText,
            templates: store.replyTemplates,
            context: templateContext
        ) else {
            return
        }
        PlumeMotion.perform(PlumeMotion.snappy, reduceMotion: reduceMotion) {
            draftBinding.wrappedValue = expansion.expanded
            lastUsedTemplateId = expansion.matchedTemplate.id
        }
    }

    private func handleSlashSpaceExpansion(oldValue: String, newValue: String) {
        guard newValue.count == oldValue.count + 1,
              let lastChar = newValue.last,
              lastChar == " " || lastChar == "\t" else {
            return
        }
        let candidate = String(newValue.dropLast())
        guard let expansion = ReplyTemplateRenderer.expandTrailingSlash(
            in: candidate,
            templates: store.replyTemplates,
            context: templateContext
        ) else {
            return
        }
        lastUsedTemplateId = expansion.matchedTemplate.id
        draftBinding.wrappedValue = expansion.expanded
    }

    private func sendNow() async {
        guard canSend else { return }
        isSending = true
        let ok = await store.sendQuickReply(
            detail: detail,
            replyAll: effectiveReplyAll,
            body: draftText,
            templateIdToRecord: lastUsedTemplateId
        )
        isSending = false
        if ok {
            lastUsedTemplateId = nil
            resetCrossLangAfterSend()
            collapseEditor()
        }
    }
}
