import AppKit
import PlumeModels
import PlumeAppCore
import PlumeComposeKit
import PlumeComposeUI
import PlumeProductivityKit
import SwiftUI

extension ComposeWindowView {
    var composeHeaderFields: some View {
        // Header fields (Tier-1 recessed metadata studio strip)
        VStack(spacing: 0) {
            headerRow(label: store.l("compose.from")) {
                HStack(spacing: PlumeMetrics.space2) {
                    fromAccountMenu
                    Spacer(minLength: PlumeMetrics.space2)
                    if isComposeDemoMode {
                        ComposeTimezoneDemoPillButton(
                            to: store.composeState.to,
                            cc: store.composeState.cc,
                            bcc: store.composeState.bcc,
                            localeCode: store.effectiveLocaleCode,
                            isDemoMode: isComposeDemoMode,
                            onApplyDemoRecipients: { sampleLine in
                                let trimmed = store.composeState.to.trimmingCharacters(in: .whitespacesAndNewlines)
                                store.composeState.to = trimmed.isEmpty ? sampleLine : "\(trimmed), \(sampleLine)"
                                draftSaved = false
                                scheduleDraftAutosave()
                            }
                        )
                    }
                }
            }

            ComposeIdentityBannerView(
                currentAccountId: store.composeState.accountId,
                to: store.composeState.to,
                cc: store.composeState.cc,
                bcc: store.composeState.bcc,
                accounts: store.accounts,
                localeCode: store.effectiveLocaleCode,
                isDemoMode: store.isDemoMode,
                onSwitchAccount: { newAccountId in
                    store.switchComposeAccount(to: newAccountId)
                    draftSaved = false
                    scheduleDraftAutosave()
                },
                onApplyDemoMismatch: {
                    applyDemoIdentityMismatchSample()
                },
                store: store,
                subject: store.composeState.subject,
                bodyText: ComposeSignatureHelper.splitBodyAndSignature(
                    store.composeState.body,
                    signature: store.activeComposeSignature
                ).editableBody,
                onPrependNote: { note in
                    let trimmedNote = note.trimmingCharacters(in: .whitespacesAndNewlines)
                    guard !trimmedNote.isEmpty else { return }
                    let split = ComposeSignatureHelper.splitBodyAndSignature(
                        store.composeState.body,
                        signature: store.activeComposeSignature
                    )
                    let existingEditable = split.editableBody.trimmingCharacters(in: .whitespacesAndNewlines)
                    let nextEditable = existingEditable.isEmpty
                        ? trimmedNote
                        : "\(trimmedNote)\n\n\(existingEditable)"
                    store.composeState.body = ComposeSignatureHelper.rejoin(
                        editableBody: nextEditable,
                        trailingSignatureBlock: split.trailingSignatureBlock
                    )
                    draftSaved = false
                    scheduleDraftAutosave()
                },
                onReplaceBody: { newEditableBody in
                    store.composeState.body = ComposeSignatureHelper.applyPolishedBody(
                        newEditableBody,
                        toCurrentBody: store.composeState.body,
                        activeSignature: store.activeComposeSignature
                    )
                    draftSaved = false
                    scheduleDraftAutosave()
                }
            )

            ComposeRecipientTimezoneStripView(
                to: store.composeState.to,
                cc: store.composeState.cc,
                bcc: store.composeState.bcc,
                localeCode: store.effectiveLocaleCode,
                isDemoMode: isComposeDemoMode,
                onScheduleAt: { date in
                    scheduleDate = date
                    showSchedulePicker = true
                },
                onApplyDemoRecipients: { sampleLine in
                    let trimmed = store.composeState.to.trimmingCharacters(in: .whitespacesAndNewlines)
                    store.composeState.to = trimmed.isEmpty ? sampleLine : "\(trimmed), \(sampleLine)"
                    draftSaved = false
                    scheduleDraftAutosave()
                },
                store: store,
                composeSubject: store.composeState.subject,
                composeBody: store.composeState.body,
                onInsertCourtesyNote: { note, placement in
                    insertTimezoneCourtesyNote(note, placement: placement)
                }
            )

            ComposeRecipientRowsBlock(
                store: store,
                contactStore: contactStore,
                autocompleteRevision: $autocompleteRevision,
                showBccField: $showBccField,
                onMutated: {
                    draftSaved = false
                    scheduleDraftAutosave()
                }
            )

            hairlineDivider

            headerRow(label: store.l("compose.subject")) {
                HStack(spacing: PlumeMetrics.space2) {
                    ZStack(alignment: .leading) {
                        if store.composeState.subject.isEmpty {
                            Text(store.l("compose.subject_placeholder"))
                                .plumeFont(PlumeTypography.cardTitle)
                                .foregroundStyle(palette.isDark ? palette.inkTertiary.opacity(0.95) : palette.inkTertiary)
                                .allowsHitTesting(false)
                        }
                        TextField("", text: $store.composeState.subject)
                            .textFieldStyle(.plain)
                            .plumeFont(PlumeTypography.cardTitle)
                            .foregroundStyle(palette.inkPrimary)
                            .onChange(of: store.composeState.subject) { _, _ in
                                draftSaved = false
                                scheduleDraftAutosave()
                            }
                    }

                    ComposeSubjectAiButtonView(
                        store: store,
                        subject: $store.composeState.subject,
                        bodyText: ComposeSignatureHelper.splitBodyAndSignature(
                            store.composeState.body,
                            signature: store.activeComposeSignature
                        ).editableBody,
                        recipientsSummary: [store.composeState.to, store.composeState.cc]
                            .map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
                            .filter { !$0.isEmpty }
                            .joined(separator: ", "),
                        isDemoMode: isComposeDemoMode,
                        onSubjectApplied: {
                            draftSaved = false
                            scheduleDraftAutosave()
                        }
                    )
                }
            }

            composeSignatureHintStrip
        }
        .padding(.horizontal, PlumeMetrics.space5)
        .padding(.top, 2)
        .padding(.bottom, PlumeMetrics.space1)
        .background(palette.canvasList)
        .zIndex(20)
    }

    // MARK: - Header Helpers

    private var isComposeDemoMode: Bool {
        store.isDemoMode || store.launchDemoMode || CommandLine.arguments.contains("--demo")
    }

    private func insertTimezoneCourtesyNote(_ note: String, placement: ComposeTimezonePlacement) {
        let trimmedNote = note.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmedNote.isEmpty else { return }
        let split = ComposeSignatureHelper.splitBodyAndSignature(
            store.composeState.body,
            signature: store.activeComposeSignature
        )
        let existingEditable = split.editableBody.trimmingCharacters(in: .whitespacesAndNewlines)
        let nextEditable: String = switch placement {
        case .prependOpening:
            existingEditable.isEmpty ? trimmedNote : "\(trimmedNote)\n\n\(existingEditable)"
        case .appendClosing:
            existingEditable.isEmpty ? trimmedNote : "\(existingEditable)\n\n\(trimmedNote)"
        }
        store.composeState.body = ComposeSignatureHelper.applyPolishedBody(
            nextEditable,
            toCurrentBody: store.composeState.body,
            activeSignature: store.activeComposeSignature
        )
        draftSaved = false
        scheduleDraftAutosave()
    }

    private var selectedComposeAccount: AccountInfo? {
        store.accounts.first(where: { $0.id == store.composeState.accountId }) ?? store.accounts.first
    }

    private func applyDemoIdentityMismatchSample() {
        let trimmedTo = store.composeState.to.trimmingCharacters(in: .whitespacesAndNewlines)
        guard trimmedTo.isEmpty || trimmedTo == "alex.chen@acme-partner.com" else { return }
        if store.accounts.contains(where: { $0.id == "gmail" }),
           store.composeState.accountId != "gmail" {
            store.switchComposeAccount(to: "gmail")
        }
        let isZh = store.effectiveLocaleCode.hasPrefix("zh")
        store.composeState.to = isZh
            ? "林知遥 <zhiyao.lin@studio.example.com>, alex.chen@acme-partner.com"
            : "Lin Zhiyao <zhiyao.lin@studio.example.com>, alex.chen@acme-partner.com"
    }

    private static func accountMenuDotImage(for color: AccountColor) -> NSImage {
        let size = NSSize(width: 8, height: 8)
        let image = NSImage(size: size, flipped: false) { rect in
            NSColor(color.swiftUIColor).setFill()
            NSBezierPath(ovalIn: rect).fill()
            return true
        }
        image.isTemplate = false
        return image
    }

    private var fromAccountMenu: some View {
        let current = selectedComposeAccount
        let displayLabel = current.map { "\($0.displayName) <\($0.email.address)>" } ?? ""
        let pillShape = PlumeMetrics.roundedShape(PlumeMetrics.radiusSm + 2)
        let accountSelection = Binding<String>(
            get: { store.composeState.accountId },
            set: { newAccountId in
                store.switchComposeAccount(to: newAccountId)
                draftSaved = false
                scheduleDraftAutosave()
            }
        )
        return Menu {
            Picker(selection: accountSelection) {
                ForEach(store.accounts) { acct in
                    Label {
                        Text("\(acct.displayName) <\(acct.email.address)>")
                    } icon: {
                        Image(nsImage: Self.accountMenuDotImage(for: acct.color))
                    }
                    .tag(acct.id)
                }
            } label: {
                EmptyView()
            }
            .pickerStyle(.inline)
            .labelsHidden()
        } label: {
            HStack(spacing: 7) {
                if let current {
                    Circle()
                        .fill(current.color.swiftUIColor)
                        .frame(width: 7.5, height: 7.5)
                }
                Text(displayLabel)
                    .plumeFont(PlumeTypography.callout)
                    .foregroundStyle(palette.inkPrimary)
                    .lineLimit(1)
                Image(systemName: "chevron.down")
                    .font(.system(size: 9.5, weight: .semibold))
                    .foregroundStyle(palette.inkTertiary)
            }
            .padding(.horizontal, 10)
            .padding(.vertical, 5)
            .background(pillShape.fill(palette.surfaceCard))
            .overlay(pillShape.strokeBorder(palette.borderStrong.opacity(palette.isDark ? 0.72 : 0.65), lineWidth: 1))
            .contentShape(pillShape)
        }
        .menuStyle(.button)
        .buttonStyle(.plain)
        .menuIndicator(.hidden)
        .focusEffectDisabled()
        .fixedSize()
    }

    var hairlineDivider: some View {
        Rectangle()
            .fill(palette.borderSubtle)
            .frame(height: 1)
    }

    @ViewBuilder
    private func headerRow<Content: View>(
        label: String,
        topAlignLabel: Bool = false,
        @ViewBuilder content: () -> Content
    ) -> some View {
        HStack(alignment: topAlignLabel ? .firstTextBaseline : .center, spacing: PlumeMetrics.space2) {
            Text(label)
                .plumeFont(PlumeTypography.caption)
                .fontWeight(.medium)
                .foregroundStyle(palette.inkSecondary)
                .frame(width: 56, alignment: .leading)
                .padding(.top, topAlignLabel ? 4 : 0)

            content()
                .frame(maxWidth: .infinity, alignment: .leading)
        }
        .padding(.vertical, PlumeMetrics.space2)
    }
}

// MARK: - Tokenized Recipient Field

struct PlumeRecipientField: View {
    @Binding var text: String
    let placeholder: String
    let removeAccessibilityFormat: (String) -> String
    let localeCode: String
    let fieldRole: ContactGroupDefaultRole
    let otherFieldEmails: Set<String>
    let contactStore: ContactAutocompleteStore
    let groupStore: ContactGroupsStore
    @Binding var autocompleteRevision: Int
    @Binding var groupsRevision: Int
    let onExpandIntoBcc: ((ContactGroupRecord) -> Void)?
    let onValueChanged: () -> Void

    @Environment(\.plumePalette) private var palette
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var tokens: [String] = []
    @State private var draftInput: String = ""
    @State private var lastSyncedRaw: String = ""
    @State private var highlightedIndex: Int = 0
    @State private var dismissedQuery: String? = nil
    @State private var isHoveringPopover: Bool = false
    @FocusState private var isFocused: Bool

    private var activeGroupSuggestions: [ContactGroupRecord] {
        _ = groupsRevision
        let query = draftInput.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !query.isEmpty, dismissedQuery != query else { return [] }
        return groupStore.search(query: query, limit: 5)
    }

    private var activeSuggestions: [ContactSuggestion] {
        _ = autocompleteRevision
        let query = draftInput.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !query.isEmpty, query != "@", dismissedQuery != query else { return [] }
        return contactStore.search(query: query, excluding: Set(tokens), limit: 6)
    }

    private var isPopoverVisible: Bool {
        (isFocused || isHoveringPopover) && (!activeGroupSuggestions.isEmpty || !activeSuggestions.isEmpty)
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            PlumeRecipientFlowLayout(horizontalSpacing: 6, verticalSpacing: 5, minTrailingFieldWidth: 120) {
                ForEach(tokens, id: \.self) { token in
                    recipientChip(token)
                }

                ZStack(alignment: .leading) {
                    if tokens.isEmpty && draftInput.isEmpty {
                        Text(placeholder)
                            .plumeFont(PlumeTypography.body)
                            .foregroundStyle(palette.isDark ? palette.inkTertiary.opacity(0.95) : palette.inkTertiary)
                            .lineLimit(1)
                            .allowsHitTesting(false)
                    }
                    TextField("", text: $draftInput)
                        .textFieldStyle(.plain)
                        .plumeFont(PlumeTypography.body)
                        .foregroundStyle(palette.inkPrimary)
                        .focused($isFocused)
                        .onSubmit {
                            let groups = activeGroupSuggestions
                            let suggestions = activeSuggestions
                            if isPopoverVisible, !(groups.isEmpty && suggestions.isEmpty) {
                                acceptHighlighted(groups: groups, contacts: suggestions)
                            } else {
                                commitDraftInput()
                            }
                        }
                        .onKeyPress(.downArrow) {
                            let total = activeGroupSuggestions.count + activeSuggestions.count
                            guard isPopoverVisible, total > 0 else { return .ignored }
                            PlumeMotion.perform(PlumeMotion.keyboard) {
                                highlightedIndex = (highlightedIndex + 1) % total
                            }
                            return .handled
                        }
                        .onKeyPress(.upArrow) {
                            let total = activeGroupSuggestions.count + activeSuggestions.count
                            guard isPopoverVisible, total > 0 else { return .ignored }
                            PlumeMotion.perform(PlumeMotion.keyboard) {
                                highlightedIndex = (highlightedIndex - 1 + total) % total
                            }
                            return .handled
                        }
                        .onKeyPress(.tab) {
                            let groups = activeGroupSuggestions
                            let suggestions = activeSuggestions
                            guard isPopoverVisible, !(groups.isEmpty && suggestions.isEmpty) else { return .ignored }
                            acceptHighlighted(groups: groups, contacts: suggestions)
                            return .handled
                        }
                        .onKeyPress(.escape) {
                            guard isPopoverVisible else { return .ignored }
                            PlumeMotion.perform(PlumeMotion.keyboard) {
                                dismissedQuery = draftInput.trimmingCharacters(in: .whitespacesAndNewlines)
                            }
                            return .handled
                        }
                        .onKeyPress(.delete) {
                            guard draftInput.isEmpty, !tokens.isEmpty else { return .ignored }
                            // Strictly 0ms on keyboard backspace delete
                            PlumeMotion.perform(PlumeMotion.keyboard) {
                                _ = tokens.popLast()
                            }
                            publishCombined()
                            return .handled
                        }
                        .onChange(of: draftInput) { _, newValue in
                            let trimmed = newValue.trimmingCharacters(in: .whitespacesAndNewlines)
                            if dismissedQuery != trimmed {
                                dismissedQuery = nil
                            }
                            highlightedIndex = 0
                            if AccountOnboardingHelper.hasUnquotedRecipientDelimiter(newValue) {
                                commitDelimitedDraft(newValue)
                            } else {
                                publishCombined()
                            }
                        }
                        .onChange(of: isFocused) { _, focused in
                            if !focused && !isHoveringPopover && !draftInput.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                                commitDraftInput()
                            }
                        }
                }
            }
            .frame(minHeight: 24, alignment: .leading)

            Color.clear
                .frame(height: 0)
                .overlay(alignment: .topLeading) {
                    if isPopoverVisible {
                        let groups = activeGroupSuggestions
                        let suggestions = activeSuggestions
                        let safeIndex = ComposeAutocompleteMergedLayout.clampHighlightedIndex(
                            highlightedIndex,
                            groupCount: groups.count,
                            contactCount: suggestions.count
                        )
                        let expandIntoBccAction: ((ContactGroupRecord) -> Void)? = onExpandIntoBcc.map { route in
                            { group in
                                PlumeMotion.perform(PlumeMotion.keyboard) {
                                    clearDraftAndResetPopover()
                                }
                                publishCombined()
                                route(group)
                                isFocused = true
                            }
                        }
                        let togglePinAction: (ContactSuggestion) -> Void = { suggestion in
                            contactStore.togglePin(email: suggestion.email)
                            autocompleteRevision += 1
                            isFocused = true
                        }
                        Group {
                            if !groups.isEmpty && !suggestions.isEmpty {
                                ComposeAutocompleteMergedPopoverView(
                                    groups: groups,
                                    suggestions: suggestions,
                                    highlightedIndex: safeIndex,
                                    activeFieldRole: fieldRole,
                                    localeCode: localeCode,
                                    onSelectGroup: { acceptGroup($0) },
                                    onExpandIntoBcc: expandIntoBccAction,
                                    onSelectContact: { acceptSuggestion($0) },
                                    onTogglePin: togglePinAction
                                )
                            } else if !groups.isEmpty {
                                ComposeGroupAutocompletePopoverView(
                                    groups: groups,
                                    highlightedIndex: safeIndex,
                                    activeFieldRole: fieldRole,
                                    localeCode: localeCode,
                                    onSelectGroup: { acceptGroup($0) },
                                    onExpandIntoBcc: expandIntoBccAction
                                )
                            } else if !suggestions.isEmpty {
                                ContactAutocompletePopoverView(
                                    suggestions: suggestions,
                                    highlightedIndex: safeIndex,
                                    localeCode: localeCode,
                                    onSelect: { acceptSuggestion($0) },
                                    onTogglePin: togglePinAction
                                )
                            }
                        }
                        .padding(.top, 6)
                        .onHover { hovering in
                            isHoveringPopover = hovering
                        }
                        .transition(PlumeMotion.scaleRevealTransition(anchor: .topLeading, reduceMotion: reduceMotion))
                    }
                }
        }
        .onAppear {
            syncFromExternalIfNeeded(text)
        }
        .onChange(of: text) { _, newValue in
            syncFromExternalIfNeeded(newValue)
        }
    }

    private func acceptHighlighted(groups: [ContactGroupRecord], contacts: [ContactSuggestion]) {
        let total = groups.count + contacts.count
        guard total > 0 else { return }
        let safeIndex = min(max(0, highlightedIndex), total - 1)
        if safeIndex < groups.count {
            acceptGroup(groups[safeIndex])
        } else {
            acceptSuggestion(contacts[safeIndex - groups.count])
        }
    }

    private func acceptGroup(_ group: ContactGroupRecord) {
        let expansion = ContactGroupExpander.expand(
            group: group,
            existingTokens: tokens,
            existingOtherFieldEmails: otherFieldEmails
        )
        PlumeMotion.perform(PlumeMotion.keyboard) {
            for recipient in expansion.addedRecipients {
                _ = appendTokenIfNeeded(recipient)
            }
            clearDraftAndResetPopover()
        }
        publishCombined()
        isFocused = true
    }

    private func acceptSuggestion(_ suggestion: ContactSuggestion) {
        PlumeMotion.perform(PlumeMotion.keyboard) {
            _ = appendTokenIfNeeded(suggestion.formattedRecipient)
            clearDraftAndResetPopover()
        }
        publishCombined()
        isFocused = true
    }

    private func clearDraftAndResetPopover() {
        draftInput = ""
        dismissedQuery = nil
        highlightedIndex = 0
        isHoveringPopover = false
    }

    @ViewBuilder
    private func recipientChip(_ token: String) -> some View {
        let parsed = AccountOnboardingHelper.parseRecipientAddress(token)
        let isValid = parsed.map { AccountOnboardingHelper.isValidEmail($0.address) } ?? false
        let bg = isValid ? palette.accentPrimarySoft : palette.accentDangerSoft
        let border = isValid
            ? palette.accentPrimary.opacity(palette.isDark ? 0.34 : 0.22)
            : palette.accentDanger.opacity(palette.isDark ? 0.45 : 0.32)
        let fg = isValid ? palette.inkPrimary : palette.accentDanger

        HStack(spacing: 4) {
            Text(token)
                .plumeFont(PlumeTypography.caption)
                .fontWeight(.medium)
                .foregroundStyle(fg)
                .lineLimit(1)

            Button {
                PlumeMotion.perform(PlumeMotion.snappy, reduceMotion: reduceMotion) {
                    tokens.removeAll { $0 == token }
                }
                publishCombined()
            } label: {
                Image(systemName: "xmark")
                    .font(.system(size: 8.5, weight: .bold))
                    .foregroundStyle(isValid ? palette.inkSecondary : palette.accentDanger)
                    .frame(width: 14, height: 14)
                    .contentShape(Circle())
            }
            .buttonStyle(PlumePressButtonStyle(pressedScale: 0.92))
            .accessibilityLabel(removeAccessibilityFormat(token))
        }
        .padding(.leading, 8)
        .padding(.trailing, 5)
        .padding(.vertical, 3)
        .background(
            PlumeMetrics.roundedShape(PlumeMetrics.radiusPill)
                .fill(bg)
        )
        .overlay(
            PlumeMetrics.roundedShape(PlumeMetrics.radiusPill)
                .strokeBorder(border, lineWidth: 1)
        )
    }

    private func syncFromExternalIfNeeded(_ raw: String) {
        guard raw != lastSyncedRaw else { return }
        let parsed = parseTokens(raw)
        tokens = parsed
        draftInput = ""
        lastSyncedRaw = raw
    }

    private func commitDelimitedDraft(_ raw: String) {
        let endsWithDelimiter = AccountOnboardingHelper.endsWithUnquotedRecipientDelimiter(raw)
        let parts = AccountOnboardingHelper.splitRecipientList(raw)

        if endsWithDelimiter {
            for part in parts {
                _ = appendTokenIfNeeded(part)
            }
            draftInput = ""
        } else {
            for part in parts.dropLast() {
                _ = appendTokenIfNeeded(part)
            }
            draftInput = (parts.last ?? "").trimmingCharacters(in: .whitespaces)
        }

        publishCombined()
    }

    private func commitDraftInput() {
        let trimmed = draftInput.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return }
        let parts = AccountOnboardingHelper.splitRecipientList(trimmed)
        // Strictly 0ms on keyboard Enter/Return commit
        PlumeMotion.perform(PlumeMotion.keyboard) {
            for part in parts {
                _ = appendTokenIfNeeded(part)
            }
            draftInput = ""
        }
        publishCombined()
    }

    private func appendTokenIfNeeded(_ raw: String) -> Bool {
        let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return false }
        if !tokens.contains(where: { $0.caseInsensitiveCompare(trimmed) == .orderedSame }) {
            tokens.append(trimmed)
            return true
        }
        return false
    }

    private func parseTokens(_ raw: String) -> [String] {
        var result: [String] = []
        for part in AccountOnboardingHelper.splitRecipientList(raw) {
            let trimmed = part.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !trimmed.isEmpty else { continue }
            if !result.contains(where: { $0.caseInsensitiveCompare(trimmed) == .orderedSame }) {
                result.append(trimmed)
            }
        }
        return result
    }

    private func publishCombined() {
        var all = tokens
        let pending = draftInput.trimmingCharacters(in: .whitespacesAndNewlines)
        if !pending.isEmpty {
            all.append(pending)
        }
        let combined = all.joined(separator: ", ")
        lastSyncedRaw = combined
        if text != combined {
            text = combined
            onValueChanged()
        }
    }
}

private struct PlumeRecipientFlowLayout: Layout {
    var horizontalSpacing: CGFloat = 6
    var verticalSpacing: CGFloat = 5
    var minTrailingFieldWidth: CGFloat = 120

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        guard !subviews.isEmpty else { return .zero }
        let maxWidth = max(proposal.width ?? 400, 120)
        var x: CGFloat = 0
        var y: CGFloat = 0
        var rowHeight: CGFloat = 0

        for idx in subviews.indices {
            let isLast = idx == subviews.indices.last
            if isLast {
                let remaining = maxWidth - x - (x > 0 ? horizontalSpacing : 0)
                let minNeeded = min(minTrailingFieldWidth, maxWidth)
                if x > 0 && remaining < minNeeded {
                    y += rowHeight + verticalSpacing
                    x = 0
                    rowHeight = 0
                }
                let fieldWidth = maxWidth - x - (x > 0 ? horizontalSpacing : 0)
                let size = subviews[idx].sizeThatFits(ProposedViewSize(width: max(fieldWidth, minNeeded), height: nil))
                rowHeight = max(rowHeight, size.height)
                x = maxWidth
            } else {
                let measured = subviews[idx].sizeThatFits(.unspecified)
                let itemWidth = min(measured.width, maxWidth)
                if x > 0 && x + horizontalSpacing + itemWidth > maxWidth {
                    y += rowHeight + verticalSpacing
                    x = 0
                    rowHeight = 0
                }
                x += (x > 0 ? horizontalSpacing : 0) + itemWidth
                rowHeight = max(rowHeight, measured.height)
            }
        }

        return CGSize(width: maxWidth, height: y + rowHeight)
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        guard !subviews.isEmpty else { return }
        let maxWidth = max(bounds.width, 120)
        var x: CGFloat = 0
        var y: CGFloat = 0
        var rowHeight: CGFloat = 0

        for idx in subviews.indices {
            let isLast = idx == subviews.indices.last
            if isLast {
                let remaining = maxWidth - x - (x > 0 ? horizontalSpacing : 0)
                let minNeeded = min(minTrailingFieldWidth, maxWidth)
                if x > 0 && remaining < minNeeded {
                    y += rowHeight + verticalSpacing
                    x = 0
                    rowHeight = 0
                }
                let startX = x > 0 ? x + horizontalSpacing : 0
                let fieldWidth = max(maxWidth - startX, minNeeded)
                let size = subviews[idx].sizeThatFits(ProposedViewSize(width: fieldWidth, height: nil))
                let effectiveRowHeight = max(rowHeight, size.height)
                let centeredY = bounds.minY + y + max(0, (effectiveRowHeight - size.height) / 2)
                subviews[idx].place(
                    at: CGPoint(x: bounds.minX + startX, y: centeredY),
                    anchor: .topLeading,
                    proposal: ProposedViewSize(width: fieldWidth, height: size.height)
                )
            } else {
                let measured = subviews[idx].sizeThatFits(.unspecified)
                let itemWidth = min(measured.width, maxWidth)
                if x > 0 && x + horizontalSpacing + itemWidth > maxWidth {
                    y += rowHeight + verticalSpacing
                    x = 0
                    rowHeight = 0
                }
                let startX = x > 0 ? x + horizontalSpacing : 0
                subviews[idx].place(
                    at: CGPoint(x: bounds.minX + startX, y: bounds.minY + y),
                    anchor: .topLeading,
                    proposal: ProposedViewSize(width: itemWidth, height: measured.height)
                )
                x = startX + itemWidth
                rowHeight = max(rowHeight, measured.height)
            }
        }
    }
}
