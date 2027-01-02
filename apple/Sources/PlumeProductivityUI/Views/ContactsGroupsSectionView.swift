import AppKit
import PlumeModels
import PlumeAppCore
import PlumeProductivityKit
import SwiftUI

package extension ContactGroupColor {
    func swatchColor(palette: PlumePalette) -> Color {
        switch self {
        case .blue: palette.accentPrimary
        case .indigo: Color(red: 0.38, green: 0.36, blue: 0.88)
        case .emerald: palette.accentSuccess
        case .amber: palette.accentWarning
        case .rose: palette.accentDanger
        case .slate: palette.inkSecondary
        }
    }
}

struct ContactsGroupsSectionView: View {
    @Bindable var store: AppStore
    let groupStore: ContactGroupsStore
    let contactStore: ContactAutocompleteStore
    @Binding var groupsRevision: Int
    let onComposeToGroup: (ContactGroupRecord) -> Void
    let onFeedback: (String, Bool) -> Void

    @Environment(\.plumePalette) var palette
    @Environment(\.accessibilityReduceMotion) var reduceMotion

    @State private var searchQuery: String = ""
    @State private var showEditor: Bool = false
    @State private var editingGroupId: UUID? = nil
    @State private var draftName: String = ""
    @State private var draftHandle: String = ""
    @State private var handleEditedManually: Bool = false
    @State private var draftColor: ContactGroupColor = .blue
    @State private var draftRole: ContactGroupDefaultRole = .to
    @State private var draftMembers: [String] = []
    @State private var memberQuery: String = ""
    @State private var formError: String? = nil

    @State var showAiDrawer: Bool = false
    @State var showAiStudioSheet: Bool = false
    @State var aiStudioInitialTab: ContactGroupAiStudioTab = .architect
    @State var aiStudioInitialGroupId: UUID? = nil

    var localeCode: String { store.effectiveLocaleCode }

    var displayedGroups: [ContactGroupRecord] {
        _ = groupsRevision
        let trimmed = searchQuery.trimmingCharacters(in: .whitespacesAndNewlines)
        if trimmed.isEmpty {
            return groupStore.allGroups()
        }
        return groupStore.search(query: trimmed, limit: 60)
    }

    private var totalGroupCount: Int {
        _ = groupsRevision
        return groupStore.allGroups().count
    }

    private var contactPickerSuggestions: [ContactSuggestion] {
        let excluded = Set(draftMembers)
        let trimmed = memberQuery.trimmingCharacters(in: .whitespacesAndNewlines)
        if trimmed.isEmpty {
            let existingEmails = Set(draftMembers.compactMap(ContactGroupRecord.memberEmail(from:)))
            return Array(
                contactStore.allContacts()
                    .filter { !existingEmails.contains($0.email.lowercased()) }
                    .sorted { lhs, rhs in
                        if lhs.isPinned != rhs.isPinned { return lhs.isPinned && !rhs.isPinned }
                        if lhs.interactionCount != rhs.interactionCount { return lhs.interactionCount > rhs.interactionCount }
                        return lhs.email < rhs.email
                    }
                    .prefix(6)
            )
        }
        return contactStore.search(query: trimmed, excluding: excluded, limit: 6)
    }

    var body: some View {
        VStack(spacing: 0) {
            bannerHeader
            Divider().overlay(palette.borderSubtle)
            controlsBar
            if showAiDrawer {
                Divider().overlay(palette.borderSubtle)
                aiDrawerSection
            }
            if showEditor {
                Divider().overlay(palette.borderSubtle)
                editorCard
            }
            Divider().overlay(palette.borderSubtle)
            listBody
        }
        .sheet(isPresented: $showAiStudioSheet) {
            aiStudioSheetContent
        }
    }

    private var bannerHeader: some View {
        HStack(spacing: PlumeMetrics.space2 + 2) {
            Image(systemName: "person.3.fill")
                .font(.system(size: 12.5, weight: .semibold))
                .foregroundStyle(palette.accentPrimary)
            VStack(alignment: .leading, spacing: 1) {
                Text(l("groups.banner.title"))
                    .plumeFont(PlumeTypography.callout)
                    .fontWeight(.semibold)
                    .foregroundStyle(palette.inkPrimary)
                Text(l("groups.banner.subtitle"))
                    .plumeFont(PlumeTypography.caption)
                    .foregroundStyle(palette.inkSecondary)
                    .lineLimit(1)
            }
            Spacer()
            aiHeaderTriggerButton
        }
        .padding(.horizontal, PlumeMetrics.space4)
        .padding(.vertical, PlumeMetrics.space2 + 2)
        .background(palette.canvasList.opacity(0.65))
    }

    private var controlsBar: some View {
        HStack(spacing: PlumeMetrics.space2) {
            HStack(spacing: 6) {
                Image(systemName: "magnifyingglass")
                    .font(.system(size: 12, weight: .medium))
                    .foregroundStyle(palette.inkTertiary)
                TextField(l("groups.search.placeholder"), text: $searchQuery)
                    .textFieldStyle(.plain)
                    .plumeFont(PlumeTypography.callout)
                    .foregroundStyle(palette.inkPrimary)
                if !searchQuery.isEmpty {
                    Button { searchQuery = "" } label: {
                        Image(systemName: "xmark.circle.fill")
                            .font(.system(size: 12))
                            .foregroundStyle(palette.inkTertiary)
                    }
                    .buttonStyle(.plain)
                }
            }
            .padding(.horizontal, 9)
            .padding(.vertical, 6)
            .background(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm).fill(palette.surfaceSubtle))
            .overlay(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm).strokeBorder(palette.borderSubtle, lineWidth: 1))

            Button {
                openCreateEditor()
            } label: {
                Label(l("groups.action.new"), systemImage: "plus.circle.fill")
            }
            .buttonStyle(SettingsActionButtonStyle(variant: showEditor && editingGroupId == nil ? .primary : .secondary, compact: true))
        }
        .padding(.horizontal, PlumeMetrics.space4)
        .padding(.vertical, PlumeMetrics.space2 + 2)
        .background(palette.canvasList.opacity(0.4))
    }

    private var editorCard: some View {
        VStack(alignment: .leading, spacing: PlumeMetrics.space2) {
            HStack {
                Text(l(editingGroupId == nil ? "groups.editor.title_new" : "groups.editor.title_edit"))
                    .plumeFont(PlumeTypography.cardTitle)
                    .foregroundStyle(palette.inkPrimary)
                Spacer()
                Button(l(editingGroupId == nil ? "groups.editor.save" : "groups.editor.update")) {
                    saveGroup()
                }
                .buttonStyle(SettingsActionButtonStyle(variant: .primary, compact: true))
                Button(l("groups.editor.cancel")) {
                    closeEditor()
                }
                .buttonStyle(SettingsActionButtonStyle(variant: .secondary, compact: true))
            }

            HStack(spacing: PlumeMetrics.space2) {
                VStack(alignment: .leading, spacing: 3) {
                    Text(l("groups.editor.name_label"))
                        .plumeFont(PlumeTypography.timestamp)
                        .foregroundStyle(palette.inkSecondary)
                    TextField(l("groups.editor.name_placeholder"), text: $draftName)
                        .textFieldStyle(.roundedBorder)
                        .onChange(of: draftName) { _, newValue in
                            if editingGroupId == nil && !handleEditedManually {
                                draftHandle = ContactGroupRecord.deriveHandle(from: newValue)
                            }
                        }
                }
                .frame(minWidth: 180)

                VStack(alignment: .leading, spacing: 3) {
                    Text(l("groups.editor.handle_label"))
                        .plumeFont(PlumeTypography.timestamp)
                        .foregroundStyle(palette.inkSecondary)
                    HStack(spacing: 4) {
                        Text("@")
                            .plumeFont(PlumeTypography.callout)
                            .foregroundStyle(palette.inkSecondary)
                        TextField(l("groups.editor.handle_placeholder"), text: $draftHandle)
                            .textFieldStyle(.roundedBorder)
                            .onChange(of: draftHandle) { _, newVal in
                                let derived = ContactGroupRecord.deriveHandle(from: draftName)
                                if newVal != derived && !newVal.isEmpty {
                                    handleEditedManually = true
                                }
                            }
                    }
                }
                .frame(minWidth: 150)

                VStack(alignment: .leading, spacing: 3) {
                    Text(l("groups.editor.color_label"))
                        .plumeFont(PlumeTypography.timestamp)
                        .foregroundStyle(palette.inkSecondary)
                    HStack(spacing: 6) {
                        ForEach(ContactGroupColor.allCases) { color in
                            let swatch = color.swatchColor(palette: palette)
                            Button {
                                draftColor = color
                            } label: {
                                Circle()
                                    .fill(swatch)
                                    .frame(width: 16, height: 16)
                                    .overlay(
                                        Circle()
                                            .strokeBorder(palette.inkPrimary, lineWidth: draftColor == color ? 2 : 0)
                                            .padding(-2)
                                    )
                            }
                            .buttonStyle(.plain)
                        }
                    }
                    .frame(height: 24)
                }

                VStack(alignment: .leading, spacing: 3) {
                    Text(l("groups.role.label"))
                        .plumeFont(PlumeTypography.timestamp)
                        .foregroundStyle(palette.inkSecondary)
                    HStack(spacing: 4) {
                        ForEach(ContactGroupDefaultRole.allCases) { role in
                            let active = draftRole == role
                            Button {
                                draftRole = role
                            } label: {
                                Text(roleTitle(role))
                                    .plumeFont(PlumeTypography.caption)
                                    .fontWeight(active ? .semibold : .medium)
                                    .foregroundStyle(active ? (role == .bcc ? palette.accentWarning : palette.accentPrimary) : palette.inkSecondary)
                                    .padding(.horizontal, 8)
                                    .padding(.vertical, 4)
                                    .background(
                                        PlumeMetrics.roundedShape(PlumeMetrics.radiusXs + 1)
                                            .fill(active ? (role == .bcc ? palette.accentWarningSoft : palette.accentPrimarySoft) : palette.surfaceSubtle)
                                    )
                            }
                            .buttonStyle(.plain)
                        }
                    }
                }
            }

            if draftRole == .bcc {
                HStack(spacing: 5) {
                    Image(systemName: "lock.shield.fill")
                        .font(.system(size: 11))
                        .foregroundStyle(palette.accentWarning)
                    Text(l("groups.role.bcc_privacy_hint"))
                        .plumeFont(PlumeTypography.caption)
                        .foregroundStyle(palette.accentWarning)
                }
            }

            VStack(alignment: .leading, spacing: 6) {
                HStack(spacing: 6) {
                    TextField(l("groups.editor.member_input_placeholder"), text: $memberQuery)
                        .textFieldStyle(.roundedBorder)
                        .onSubmit {
                            addTypedMember()
                        }
                    Button(l("groups.editor.add_member_button")) {
                        addTypedMember()
                    }
                    .buttonStyle(SettingsActionButtonStyle(variant: .secondary, compact: true))
                }

                if !contactPickerSuggestions.isEmpty {
                    ScrollView(.horizontal, showsIndicators: false) {
                        HStack(spacing: 6) {
                            Text(l("groups.editor.pick_from_contacts"))
                                .plumeFont(PlumeTypography.timestamp)
                                .foregroundStyle(palette.inkTertiary)
                            ForEach(contactPickerSuggestions) { contact in
                                Button {
                                    addMemberRecipient(contact.formattedRecipient)
                                } label: {
                                    HStack(spacing: 4) {
                                        Image(systemName: "plus")
                                            .font(.system(size: 9, weight: .bold))
                                        Text(contact.displayName.isEmpty ? contact.email : contact.displayName)
                                            .plumeFont(PlumeTypography.caption)
                                    }
                                    .foregroundStyle(palette.inkPrimary)
                                    .padding(.horizontal, 8)
                                    .padding(.vertical, 3)
                                    .background(Capsule().fill(palette.surfaceSubtle))
                                    .overlay(Capsule().strokeBorder(palette.borderSubtle, lineWidth: 1))
                                }
                                .buttonStyle(.plain)
                            }
                        }
                    }
                }

                if !draftMembers.isEmpty {
                    ScrollView(.horizontal, showsIndicators: false) {
                        HStack(spacing: 6) {
                            ForEach(draftMembers, id: \.self) { member in
                                HStack(spacing: 4) {
                                    Text(member)
                                        .plumeFont(PlumeTypography.caption)
                                        .foregroundStyle(palette.inkPrimary)
                                        .lineLimit(1)
                                    Button {
                                        draftMembers.removeAll { $0 == member }
                                    } label: {
                                        Image(systemName: "xmark")
                                            .font(.system(size: 8.5, weight: .bold))
                                            .foregroundStyle(palette.inkSecondary)
                                    }
                                    .buttonStyle(.plain)
                                }
                                .padding(.leading, 8)
                                .padding(.trailing, 6)
                                .padding(.vertical, 3)
                                .background(Capsule().fill(palette.accentPrimarySoft))
                            }
                        }
                    }
                }
            }

            if let formError {
                Text(formError)
                    .plumeFont(PlumeTypography.caption)
                    .foregroundStyle(palette.accentDanger)
            }
        }
        .padding(.horizontal, PlumeMetrics.space4)
        .padding(.vertical, PlumeMetrics.space3)
        .background(palette.surfaceCard)
    }

    private var listBody: some View {
        Group {
            if displayedGroups.isEmpty {
                VStack(spacing: PlumeMetrics.space2 + 2) {
                    Spacer()
                    Image(systemName: totalGroupCount == 0 ? "person.3" : "magnifyingglass")
                        .font(.system(size: 28, weight: .medium))
                        .foregroundStyle(palette.inkTertiary)
                    Text(l(totalGroupCount == 0 ? "groups.empty.all.title" : "groups.empty.filtered.title"))
                        .plumeFont(PlumeTypography.cardTitle)
                        .foregroundStyle(palette.inkPrimary)
                    Text(l(totalGroupCount == 0 ? "groups.empty.all.subtitle" : "groups.empty.filtered.subtitle"))
                        .plumeFont(PlumeTypography.caption)
                        .foregroundStyle(palette.inkSecondary)
                        .multilineTextAlignment(.center)
                        .frame(maxWidth: 380)
                    Spacer()
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .padding(PlumeMetrics.space5)
            } else {
                ScrollView {
                    LazyVStack(spacing: PlumeMetrics.space2) {
                        ForEach(displayedGroups) { group in
                            groupCard(group)
                        }
                    }
                    .padding(.horizontal, PlumeMetrics.space4)
                    .padding(.vertical, PlumeMetrics.space3)
                }
            }
        }
    }

    private func groupCard(_ group: ContactGroupRecord) -> some View {
        let tagColor = group.color.swatchColor(palette: palette)
        return HStack(spacing: PlumeMetrics.space3) {
            ZStack {
                PlumeMetrics.roundedShape(PlumeMetrics.radiusSm)
                    .fill(tagColor.opacity(palette.isDark ? 0.22 : 0.12))
                Circle()
                    .fill(tagColor)
                    .frame(width: 10, height: 10)
            }
            .frame(width: 32, height: 32)

            VStack(alignment: .leading, spacing: 3) {
                HStack(spacing: 6) {
                    Text(group.name)
                        .plumeFont(PlumeTypography.cardTitle)
                        .foregroundStyle(palette.inkPrimary)
                        .lineLimit(1)

                    Text(group.handleTag)
                        .plumeFont(PlumeTypography.timestamp)
                        .fontWeight(.semibold)
                        .foregroundStyle(tagColor)
                        .padding(.horizontal, 6)
                        .padding(.vertical, 2)
                        .background(Capsule().fill(tagColor.opacity(palette.isDark ? 0.18 : 0.11)))

                    roleBadge(group.defaultRole)

                    Text(memberCountText(group.members.count))
                        .plumeFont(PlumeTypography.caption)
                        .foregroundStyle(palette.inkSecondary)
                }

                Text(memberPreviewText(group))
                    .plumeFont(PlumeTypography.caption)
                    .foregroundStyle(palette.inkSecondary)
                    .lineLimit(1)
                    .truncationMode(.tail)
            }

            Spacer(minLength: PlumeMetrics.space2)

            HStack(spacing: 4) {
                aiRowBroadcastButton(for: group)
                PlumeIconButton(
                    systemImage: "doc.on.doc",
                    size: 26,
                    iconSize: 11.5,
                    helpText: l("groups.action.copy")
                ) {
                    copyMembers(group)
                }
                PlumeIconButton(
                    systemImage: "square.and.pencil",
                    size: 26,
                    iconSize: 11.5,
                    helpText: l("groups.action.compose")
                ) {
                    onComposeToGroup(group)
                }
                PlumeIconButton(
                    systemImage: "pencil",
                    size: 26,
                    iconSize: 11.5,
                    helpText: l("groups.action.edit")
                ) {
                    openEditEditor(group)
                }
                PlumeIconButton(
                    systemImage: "trash",
                    isDestructive: true,
                    size: 26,
                    iconSize: 11.5,
                    helpText: l("groups.action.delete")
                ) {
                    deleteGroup(group)
                }
            }
        }
        .padding(.horizontal, PlumeMetrics.space3)
        .padding(.vertical, PlumeMetrics.space2 + 2)
        .background(PlumeMetrics.roundedShape(PlumeMetrics.radiusMd).fill(palette.surfaceCard))
        .overlay(PlumeMetrics.roundedShape(PlumeMetrics.radiusMd).strokeBorder(palette.borderSubtle, lineWidth: 1))
    }

    private func roleBadge(_ role: ContactGroupDefaultRole) -> some View {
        let isBcc = role == .bcc
        return HStack(spacing: 3) {
            if isBcc {
                Image(systemName: "lock.fill")
                    .font(.system(size: 8.5, weight: .semibold))
            }
            Text(roleTitle(role))
                .plumeFont(PlumeTypography.timestamp)
                .fontWeight(.semibold)
        }
        .foregroundStyle(isBcc ? palette.accentWarning : palette.inkSecondary)
        .padding(.horizontal, 6)
        .padding(.vertical, 2)
        .background(Capsule().fill(isBcc ? palette.accentWarningSoft : palette.surfaceSubtle))
    }

    // MARK: - Actions

    private func openCreateEditor() {
        if showEditor && editingGroupId == nil {
            closeEditor()
            return
        }
        editingGroupId = nil
        draftName = ""
        draftHandle = ""
        handleEditedManually = false
        draftColor = .blue
        draftRole = .to
        draftMembers = []
        memberQuery = ""
        formError = nil
        PlumeMotion.perform(PlumeMotion.snappy, reduceMotion: reduceMotion) {
            showEditor = true
        }
    }

    private func openEditEditor(_ group: ContactGroupRecord) {
        editingGroupId = group.id
        draftName = group.name
        draftHandle = group.handle
        handleEditedManually = true
        draftColor = group.color
        draftRole = group.defaultRole
        draftMembers = group.members
        memberQuery = ""
        formError = nil
        PlumeMotion.perform(PlumeMotion.snappy, reduceMotion: reduceMotion) {
            showEditor = true
        }
    }

    private func closeEditor() {
        PlumeMotion.perform(PlumeMotion.snappy, reduceMotion: reduceMotion) {
            showEditor = false
        }
        editingGroupId = nil
        formError = nil
    }

    private func addTypedMember() {
        let raw = memberQuery.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !raw.isEmpty else { return }
        let parts = AccountOnboardingHelper.splitRecipientList(raw)
        let candidates = parts.isEmpty ? [raw] : parts
        var addedAny = false
        for candidate in candidates {
            if addMemberRecipient(candidate) {
                addedAny = true
            }
        }
        if addedAny {
            memberQuery = ""
            formError = nil
        }
    }

    @discardableResult
    private func addMemberRecipient(_ raw: String) -> Bool {
        guard let formatted = ContactGroupRecord.formatMemberRecipient(raw),
              let email = ContactGroupRecord.memberEmail(from: formatted) else {
            formError = l("groups.error.invalid_member_email")
            return false
        }
        let existingEmails = Set(draftMembers.compactMap(ContactGroupRecord.memberEmail(from:)))
        guard !existingEmails.contains(email) else {
            formError = lf("groups.error.duplicate_member_email", email)
            return false
        }
        draftMembers.append(formatted)
        formError = nil
        return true
    }

    private func saveGroup() {
        let resolvedHandle = draftHandle.trimmingCharacters(in: .whitespacesAndNewlines)
        let finalHandle = resolvedHandle.isEmpty
            ? ContactGroupRecord.deriveHandle(from: draftName)
            : resolvedHandle

        do {
            let saved = try groupStore.saveDraft(
                id: editingGroupId ?? UUID(),
                name: draftName,
                handle: finalHandle,
                color: draftColor,
                defaultRole: draftRole,
                members: draftMembers
            )
            groupsRevision += 1
            onFeedback(lf("groups.feedback.saved", saved.handle), false)
            closeEditor()
        } catch let error as ContactGroupValidationError {
            formError = localizedError(error)
        } catch {
            formError = error.localizedDescription
        }
    }

    private func deleteGroup(_ group: ContactGroupRecord) {
        if groupStore.delete(id: group.id) {
            groupsRevision += 1
            if editingGroupId == group.id {
                closeEditor()
            }
            onFeedback(lf("groups.feedback.deleted", group.handle), false)
        }
    }

    private func copyMembers(_ group: ContactGroupRecord) {
        guard !group.members.isEmpty else {
            onFeedback(lf("groups.feedback.copy_empty", group.handle), true)
            return
        }
        let joined = group.members.joined(separator: ", ")
        NSPasteboard.general.clearContents()
        NSPasteboard.general.setString(joined, forType: .string)
        onFeedback(lf("groups.feedback.copied", Int64(group.members.count), group.handle), false)
    }

    // MARK: - L10n Helpers

    private func roleTitle(_ role: ContactGroupDefaultRole) -> String {
        switch role {
        case .to: l("groups.role.to")
        case .cc: l("groups.role.cc")
        case .bcc: l("groups.role.bcc")
        }
    }

    private func memberCountText(_ count: Int) -> String {
        count == 1
            ? l("groups.member_count_one")
            : lf("groups.member_count_many", Int64(count))
    }

    private func memberPreviewText(_ group: ContactGroupRecord) -> String {
        guard !group.members.isEmpty else { return l("groups.no_members") }
        let preview = group.members.prefix(3).joined(separator: ", ")
        let overflow = group.members.count - 3
        return overflow > 0 ? "\(preview) \(lf("groups.member_overflow", Int64(overflow)))" : preview
    }

    private func localizedError(_ error: ContactGroupValidationError) -> String {
        switch error {
        case .emptyName: l("groups.error.empty_name")
        case .invalidHandle: l("groups.error.invalid_handle")
        case .duplicateHandle(let handle): lf("groups.error.duplicate_handle", handle)
        case .invalidMemberEmail: l("groups.error.invalid_member_email")
        case .duplicateMemberEmail(let email): lf("groups.error.duplicate_member_email", email)
        }
    }

    func l(_ key: String) -> String {
        ContactGroupsL10n.string(key, localeCode: localeCode)
    }

    private func lf(_ key: String, _ args: CVarArg...) -> String {
        String(format: l(key), locale: Locale(identifier: localeCode), arguments: args)
    }
}
