import PlumeModels
import PlumeAppCore
import PlumeProductivityKit
import PlumeProductivityUI
import SwiftUI

struct ComposeGroupAutocompletePopoverView: View {
    let groups: [ContactGroupRecord]
    let highlightedIndex: Int?
    let activeFieldRole: ContactGroupDefaultRole
    let localeCode: String
    var showsChrome: Bool = true
    let onSelectGroup: (ContactGroupRecord) -> Void
    let onExpandIntoBcc: ((ContactGroupRecord) -> Void)?

    @Environment(\.plumePalette) private var palette
    @State private var hoveredGroupId: UUID? = nil

    var body: some View {
        if showsChrome {
            PlumeGlassCard(
                cornerRadius: PlumeMetrics.radiusMd,
                padding: EdgeInsets(top: 6, leading: 6, bottom: 6, trailing: 6),
                elevation: .floating
            ) {
                VStack(alignment: .leading, spacing: 4) {
                    sectionContent
                    footerHintRow
                }
            }
            .background(
                PlumeMetrics.roundedShape(PlumeMetrics.radiusMd)
                    .fill(palette.surfaceCardElevated.opacity(palette.isDark ? 0.96 : 0.98))
            )
            .frame(width: 400)
        } else {
            sectionContent
        }
    }

    private var sectionContent: some View {
        VStack(alignment: .leading, spacing: 4) {
            headerRow

            VStack(spacing: 2) {
                ForEach(Array(groups.enumerated()), id: \.element.id) { index, group in
                    groupRow(group, isHighlighted: highlightedIndex == index)
                        .id(ComposeAutocompleteMergedLayout.groupRowID(index))
                }
            }
        }
    }

    private var headerRow: some View {
        HStack(spacing: 6) {
            Image(systemName: "person.3.fill")
                .font(.system(size: 10.5, weight: .semibold))
                .foregroundStyle(palette.accentPrimary)

            Text(ContactGroupsL10n.string("groups.compose.popover.header", localeCode: localeCode))
                .plumeFont(PlumeTypography.sectionHeader)
                .foregroundStyle(palette.inkSecondary)

            Spacer()

            Text(ContactGroupsL10n.format("groups.compose.popover.count", localeCode: localeCode, Int64(groups.count)))
                .plumeFont(PlumeTypography.timestamp)
                .foregroundStyle(palette.inkTertiary)
        }
        .padding(.horizontal, 8)
        .padding(.top, 2)
        .padding(.bottom, 2)
    }

    private func groupRow(_ group: ContactGroupRecord, isHighlighted: Bool) -> some View {
        let isHovered = hoveredGroupId == group.id
        let rowShape = PlumeMetrics.roundedShape(PlumeMetrics.radiusSm)
        let tagColor = group.color.swatchColor(palette: palette)
        let showBccRouteButton = group.defaultRole == .bcc && activeFieldRole != .bcc && onExpandIntoBcc != nil

        return HStack(spacing: 8) {
            Button {
                onSelectGroup(group)
            } label: {
                HStack(spacing: 9) {
                    ZStack {
                        Circle()
                            .fill(tagColor.opacity(palette.isDark ? 0.24 : 0.14))
                        Circle()
                            .fill(tagColor)
                            .frame(width: 9, height: 9)
                    }
                    .frame(width: 26, height: 26)

                    VStack(alignment: .leading, spacing: 2) {
                        HStack(spacing: 6) {
                            Text(group.handleTag)
                                .plumeFont(PlumeTypography.rowSenderUnread)
                                .foregroundStyle(palette.inkPrimary)
                                .lineLimit(1)

                            Text(group.name)
                                .plumeFont(PlumeTypography.caption)
                                .foregroundStyle(palette.inkSecondary)
                                .lineLimit(1)
                                .truncationMode(.tail)

                            if group.defaultRole == .bcc {
                                HStack(spacing: 3) {
                                    Image(systemName: "lock.fill")
                                        .font(.system(size: 8, weight: .semibold))
                                    Text(ContactGroupsL10n.string("groups.compose.popover.bcc_badge", localeCode: localeCode))
                                        .font(.system(size: 9.5, weight: .semibold))
                                }
                                .foregroundStyle(palette.accentWarning)
                                .padding(.horizontal, 5)
                                .padding(.vertical, 1)
                                .background(Capsule().fill(palette.accentWarningSoft))
                            }
                        }

                        Text(memberSummary(group))
                            .plumeFont(PlumeTypography.caption)
                            .foregroundStyle(palette.inkTertiary)
                            .lineLimit(1)
                            .truncationMode(.tail)
                    }

                    Spacer(minLength: 4)

                    Text(memberCountText(group.members.count))
                        .plumeFont(PlumeTypography.timestamp)
                        .foregroundStyle(palette.inkSecondary)
                        .fixedSize()
                }
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .focusEffectDisabled()

            if showBccRouteButton, let onExpandIntoBcc {
                Button {
                    onExpandIntoBcc(group)
                } label: {
                    HStack(spacing: 3) {
                        Image(systemName: "shield.lefthalf.filled")
                            .font(.system(size: 9.5, weight: .semibold))
                        Text(ContactGroupsL10n.string("groups.compose.popover.expand_bcc", localeCode: localeCode))
                            .font(.system(size: 10, weight: .semibold))
                    }
                    .foregroundStyle(palette.accentWarning)
                    .padding(.horizontal, 7)
                    .padding(.vertical, 4)
                    .background(
                        PlumeMetrics.roundedShape(PlumeMetrics.radiusXs + 2)
                            .fill(palette.accentWarningSoft)
                    )
                    .overlay(
                        PlumeMetrics.roundedShape(PlumeMetrics.radiusXs + 2)
                            .strokeBorder(palette.accentWarning.opacity(0.32), lineWidth: 1)
                    )
                }
                .buttonStyle(PlumePressButtonStyle(pressedScale: 0.94))
                .focusEffectDisabled()
                .help(ContactGroupsL10n.string("groups.compose.popover.expand_bcc_help", localeCode: localeCode))
                .fixedSize()
            }
        }
        .padding(.horizontal, 8)
        .padding(.vertical, 6)
        .background(
            rowShape.fill(
                isHighlighted
                    ? palette.surfaceSelection
                    : (isHovered ? palette.surfaceHover : Color.clear)
            )
        )
        .overlay(
            rowShape.strokeBorder(
                isHighlighted ? palette.surfaceSelectionBorder : Color.clear,
                lineWidth: 1
            )
        )
        .onHover { hovering in
            hoveredGroupId = hovering ? group.id : (hoveredGroupId == group.id ? nil : hoveredGroupId)
        }
    }

    private var footerHintRow: some View {
        HStack(spacing: 10) {
            hintItem(key: "↑↓", labelKey: "groups.compose.popover.hint.navigate")
            hintItem(key: "↩ / Tab", labelKey: "groups.compose.popover.hint.expand")
            hintItem(key: "Esc", labelKey: "groups.compose.popover.hint.dismiss")
            Spacer(minLength: 0)
        }
        .padding(.horizontal, 8)
        .padding(.top, 4)
        .padding(.bottom, 2)
        .overlay(alignment: .top) {
            Rectangle()
                .fill(palette.borderSubtle)
                .frame(height: 1)
        }
    }

    private func hintItem(key: String, labelKey: String) -> some View {
        HStack(spacing: 4) {
            PlumeKeycapBadge(text: key)
            Text(ContactGroupsL10n.string(labelKey, localeCode: localeCode))
                .plumeFont(PlumeTypography.timestamp)
                .foregroundStyle(palette.inkTertiary)
                .lineLimit(1)
        }
    }

    private func memberCountText(_ count: Int) -> String {
        count == 1
            ? ContactGroupsL10n.string("groups.member_count_one", localeCode: localeCode)
            : ContactGroupsL10n.format("groups.member_count_many", localeCode: localeCode, Int64(count))
    }

    private func memberSummary(_ group: ContactGroupRecord) -> String {
        guard !group.members.isEmpty else {
            return ContactGroupsL10n.string("groups.no_members", localeCode: localeCode)
        }
        let preview = group.members.prefix(3).joined(separator: ", ")
        let overflow = group.members.count - 3
        if overflow > 0 {
            return "\(preview) \(ContactGroupsL10n.format("groups.member_overflow", localeCode: localeCode, Int64(overflow)))"
        }
        return preview
    }
}

struct ComposeRecipientRowsBlock: View {
    @Bindable var store: AppStore
    let contactStore: ContactAutocompleteStore
    @Binding var autocompleteRevision: Int
    @Binding var showBccField: Bool
    let onMutated: () -> Void

    @Environment(\.plumePalette) private var palette
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var groupStore: ContactGroupsStore
    @State private var groupsRevision: Int = 0
    @State private var showCcField: Bool

    private var isDemoActive: Bool {
        store.isDemoMode || store.launchDemoMode || CommandLine.arguments.contains("--demo")
    }

    init(
        store: AppStore,
        contactStore: ContactAutocompleteStore,
        autocompleteRevision: Binding<Int>,
        showBccField: Binding<Bool>,
        onMutated: @escaping () -> Void
    ) {
        self.store = store
        self.contactStore = contactStore
        _autocompleteRevision = autocompleteRevision
        _showBccField = showBccField
        self.onMutated = onMutated
        _showCcField = State(initialValue: ComposeRecipientDisclosure.initiallyExpanded(value: store.composeState.cc))
        let demo = store.isDemoMode || store.launchDemoMode || CommandLine.arguments.contains("--demo")
        let initial = ContactGroupsStore(storageURL: ContactGroupsStore.defaultStorageURL(isDemoMode: demo))
        _ = initial.seedDemoGroupsIfEmpty(isDemoMode: demo)
        _groupStore = State(initialValue: initial)
    }

    var body: some View {
        let toEmails = ContactGroupExpander.extractEmails(from: store.composeState.to)
        let ccEmails = ContactGroupExpander.extractEmails(from: store.composeState.cc)
        let bccEmails = ContactGroupExpander.extractEmails(from: store.composeState.bcc)
        let showsCcField = ComposeRecipientDisclosure.isVisible(value: store.composeState.cc, isExpanded: showCcField)
        let showsBccField = ComposeRecipientDisclosure.isVisible(value: store.composeState.bcc, isExpanded: showBccField)

        Group {
            divider
            row(label: store.l("compose.to")) {
                HStack(alignment: .firstTextBaseline, spacing: PlumeMetrics.space2) {
                    PlumeRecipientField(
                        text: $store.composeState.to,
                        placeholder: store.l("compose.to_placeholder"),
                        removeAccessibilityFormat: { store.lf("compose.recipient.remove", $0) },
                        localeCode: store.effectiveLocaleCode,
                        fieldRole: .to,
                        otherFieldEmails: ccEmails.union(bccEmails),
                        contactStore: contactStore,
                        groupStore: groupStore,
                        autocompleteRevision: $autocompleteRevision,
                        groupsRevision: $groupsRevision,
                        onExpandIntoBcc: { expandGroupIntoBcc($0) },
                        onValueChanged: onMutated
                    )
                    if !showsCcField {
                        disclosureButton(labelKey: "compose.cc_toggle", helpKey: "compose.cc_toggle_help") {
                            PlumeMotion.perform(PlumeMotion.snappy, reduceMotion: reduceMotion) { showCcField = true }
                        }
                    }
                    if !showsBccField {
                        disclosureButton(labelKey: "compose.bcc_toggle", helpKey: "compose.bcc_toggle_help") {
                            PlumeMotion.perform(PlumeMotion.snappy, reduceMotion: reduceMotion) { showBccField = true }
                        }
                    }
                }
            }
            .zIndex(4)

            if showsCcField {
                divider
                row(label: store.l("compose.cc")) {
                    PlumeRecipientField(
                        text: $store.composeState.cc,
                        placeholder: store.l("compose.cc_placeholder"),
                        removeAccessibilityFormat: { store.lf("compose.recipient.remove", $0) },
                        localeCode: store.effectiveLocaleCode,
                        fieldRole: .cc,
                        otherFieldEmails: toEmails.union(bccEmails),
                        contactStore: contactStore,
                        groupStore: groupStore,
                        autocompleteRevision: $autocompleteRevision,
                        groupsRevision: $groupsRevision,
                        onExpandIntoBcc: { expandGroupIntoBcc($0) },
                        onValueChanged: onMutated
                    )
                }
                .zIndex(3)
                .transition(PlumeMotion.revealTransition(edge: .top, reduceMotion: reduceMotion))
            }

            if showsBccField {
                divider
                row(label: store.l("compose.bcc")) {
                    PlumeRecipientField(
                        text: $store.composeState.bcc,
                        placeholder: store.l("compose.bcc_placeholder"),
                        removeAccessibilityFormat: { store.lf("compose.recipient.remove", $0) },
                        localeCode: store.effectiveLocaleCode,
                        fieldRole: .bcc,
                        otherFieldEmails: toEmails.union(ccEmails),
                        contactStore: contactStore,
                        groupStore: groupStore,
                        autocompleteRevision: $autocompleteRevision,
                        groupsRevision: $groupsRevision,
                        onExpandIntoBcc: nil,
                        onValueChanged: onMutated
                    )
                }
                .zIndex(2)
                .transition(PlumeMotion.revealTransition(edge: .top, reduceMotion: reduceMotion))
            }
        }
        .onReceive(NotificationCenter.default.publisher(for: ContactGroupsStore.didChangeNotification)) { _ in
            groupStore.reload()
            groupsRevision += 1
        }
        .onChange(of: store.composeState.sessionId) { _, _ in
            showCcField = ComposeRecipientDisclosure.initiallyExpanded(value: store.composeState.cc)
        }
        .onChange(of: store.composeState.cc) { _, newValue in
            if ComposeRecipientDisclosure.initiallyExpanded(value: newValue) && !showCcField {
                showCcField = true
            }
        }
        .onChange(of: isDemoActive) { _, demo in
            let next = ContactGroupsStore(storageURL: ContactGroupsStore.defaultStorageURL(isDemoMode: demo))
            _ = next.seedDemoGroupsIfEmpty(isDemoMode: demo)
            groupStore = next
            groupsRevision += 1
        }
    }

    private var divider: some View {
        Rectangle().fill(palette.borderSubtle).frame(height: 1)
    }

    private func disclosureButton(labelKey: String, helpKey: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Text(store.l(labelKey))
                .plumeFont(PlumeTypography.caption)
                .fontWeight(.medium)
                .foregroundStyle(palette.inkSecondary)
                .padding(.horizontal, 7)
                .padding(.vertical, 2.5)
                .background(PlumeMetrics.roundedShape(PlumeMetrics.radiusXs + 2).fill(palette.surfaceSubtle))
                .overlay(PlumeMetrics.roundedShape(PlumeMetrics.radiusXs + 2).strokeBorder(palette.borderSubtle, lineWidth: 1))
        }
        .buttonStyle(PlumePressButtonStyle(pressedScale: 0.96))
        .help(store.l(helpKey))
        .fixedSize()
    }

    @ViewBuilder
    private func row<Content: View>(label: String, @ViewBuilder content: () -> Content) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: PlumeMetrics.space2) {
            Text(label)
                .plumeFont(PlumeTypography.caption)
                .fontWeight(.medium)
                .foregroundStyle(palette.inkSecondary)
                .frame(width: 56, alignment: .leading)
                .padding(.top, 4)
            content().frame(maxWidth: .infinity, alignment: .leading)
        }
        .padding(.vertical, PlumeMetrics.space2)
    }

    private func expandGroupIntoBcc(_ group: ContactGroupRecord) {
        let existingBcc = AccountOnboardingHelper.splitRecipientList(store.composeState.bcc)
        let otherEmails = ContactGroupExpander.extractEmails(from: store.composeState.to)
            .union(ContactGroupExpander.extractEmails(from: store.composeState.cc))
        let result = ContactGroupExpander.expand(
            group: group,
            existingTokens: existingBcc,
            existingOtherFieldEmails: otherEmails
        )
        let combined = (existingBcc + result.addedRecipients).joined(separator: ", ")
        PlumeMotion.perform(PlumeMotion.snappy, reduceMotion: reduceMotion) { showBccField = true }
        if store.composeState.bcc != combined {
            store.composeState.bcc = combined
            onMutated()
        }
    }
}
