import AppKit
import PlumeModels
import PlumeAppCore
import PlumeProductivityKit
import SwiftUI
import UniformTypeIdentifiers

package struct ContactsDirectorySettingsCard: View {
    @Bindable package var store: AppStore
    @Binding package var showSheet: Bool
    @Environment(\.plumePalette) private var palette
    @State private var totalCount: Int = 0
    @State private var vipCount: Int = 0

    private var locale: String { store.effectiveLocaleCode }


    package init(
        store: AppStore,
        showSheet: Binding<Bool>
    ) {
        self.store = store
        self._showSheet = showSheet
    }
    package var body: some View {
        SettingsSectionCard(
            title: ContactsDirectoryL10n.string("contacts.settings.card_title", localeCode: locale)
        ) {
            HStack(spacing: PlumeMetrics.space3) {
                ZStack {
                    PlumeMetrics.roundedShape(PlumeMetrics.radiusSm + 1)
                        .fill(palette.accentPrimarySoft)
                    PlumeMetrics.roundedShape(PlumeMetrics.radiusSm + 1)
                        .strokeBorder(palette.accentPrimary.opacity(palette.isDark ? 0.34 : 0.22), lineWidth: 1)
                    Image(systemName: "person.crop.circle.badge.checkmark")
                        .font(.system(size: 14, weight: .semibold))
                        .foregroundStyle(palette.accentPrimary)
                }
                .frame(width: 32, height: 32)

                VStack(alignment: .leading, spacing: 2) {
                    Text(ContactsDirectoryL10n.format("contacts.settings.card_summary", localeCode: locale, Int64(totalCount), Int64(vipCount)))
                        .plumeFont(PlumeTypography.cardTitle)
                        .foregroundStyle(palette.inkPrimary)
                    Text(ContactsDirectoryL10n.string("contacts.settings.card_subtitle", localeCode: locale))
                        .plumeFont(PlumeTypography.caption)
                        .foregroundStyle(palette.inkSecondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
                .layoutPriority(1)

                Spacer(minLength: PlumeMetrics.space2)

                Button(ContactsDirectoryL10n.string("contacts.settings.open_button", localeCode: locale)) {
                    showSheet = true
                }
                .buttonStyle(SettingsActionButtonStyle(variant: .secondary, compact: true))
            }
            .padding(.vertical, 2)
        }
        .task(id: store.isDemoMode) { refreshSummary() }
        .onChange(of: showSheet) { _, presented in if !presented { refreshSummary() } }
        .onChange(of: store.senderPreferences) { _, _ in refreshSummary() }
    }

    private func refreshSummary() {
        let demo = store.isDemoMode || store.launchDemoMode
        let contactStore = ContactAutocompleteStore(storageURL: ContactAutocompleteStore.defaultStorageURL(isDemoMode: demo))
        _ = contactStore.seedDemoContactsIfEmpty(isDemoMode: demo)
        let vipEmails = Set(store.senderPreferences.filter { $0.isVip == true }.map(\.senderAddr))
        let merged = ContactsDirectoryBuilder.merge(contacts: contactStore.allContacts(), vipEmails: vipEmails)
        totalCount = merged.count
        vipCount = merged.filter(\.isVip).count
    }
}

package struct ContactsDirectorySheetView: View {
    @Bindable package var store: AppStore
    @Environment(\.dismiss) var dismiss
    @Environment(\.openWindow) var openWindow
    @Environment(\.openSettings) var openSettings
    @Environment(\.plumePalette) var palette
    @Environment(\.accessibilityReduceMotion) var reduceMotion

    @State var contactStore: ContactAutocompleteStore
    @State var contactsRevision: Int = 0
    @State var groupStore: ContactGroupsStore
    @State var groupsRevision: Int = 0
    @State var activeMode: ContactsSheetMode = .directory
    @State var searchQuery: String = ""
    @State var selectedFilter: ContactsDirectoryFilter = .all
    @State private var selectedSort: ContactsDirectorySort = .frequency

    @State private var showComposerBar: Bool = false
    @State private var editingEmail: String? = nil
    @State private var draftEmail: String = ""
    @State private var draftName: String = ""
    @State private var draftIsVip: Bool = true
    @State private var draftIsPinned: Bool = false
    @State private var formError: String? = nil
    @State var feedbackMessage: String? = nil
    @State var feedbackIsError: Bool = false
    @State private var showSignatureHarvester: Bool = false

    @State var showAiDrawer: Bool = false
    @State var aiDrawerTab: ContactsAiDrawerTab = .network
    @State var aiOutputLanguage: TranslationTargetLanguage = .en
    @State var aiOutputLanguageInitialized: Bool = false
    @State var aiNetworkReport: ContactsAiNetworkReport? = nil
    @State var aiIsAnalyzing: Bool = false
    @State var aiErrorMessage: String? = nil
    @State var aiTask: Task<Void, Never>? = nil
    @State var aiOutreachTarget: ContactsAiOutreachTarget? = nil

    var localeCode: String { store.effectiveLocaleCode }
    var isDemoActive: Bool { store.isDemoMode || store.launchDemoMode }

    package init(store: AppStore) {
        self.store = store
        let demo = store.isDemoMode || store.launchDemoMode
        let initial = ContactAutocompleteStore(storageURL: ContactAutocompleteStore.defaultStorageURL(isDemoMode: demo))
        _ = initial.seedDemoContactsIfEmpty(isDemoMode: demo)
        _contactStore = State(initialValue: initial)
        let initialGroups = ContactGroupsStore(storageURL: ContactGroupsStore.defaultStorageURL(isDemoMode: demo))
        _ = initialGroups.seedDemoGroupsIfEmpty(isDemoMode: demo)
        _groupStore = State(initialValue: initialGroups)
    }

    var vipEmailSet: Set<String> {
        Set(store.senderPreferences.filter { $0.isVip == true }.map(\.senderAddr))
    }

    var allRecords: [DirectoryContactRecord] {
        _ = contactsRevision
        return ContactsDirectoryBuilder.merge(contacts: contactStore.allContacts(), vipEmails: vipEmailSet)
    }

    private var filteredRecords: [DirectoryContactRecord] {
        ContactsDirectoryBuilder.filterAndSort(allRecords, filter: selectedFilter, sort: selectedSort, query: searchQuery)
    }

    var discoverCandidates: [FrequentSenderCandidate] {
        _ = contactsRevision
        let existing = Set(contactStore.allContacts().map { ContactsDirectoryBuilder.normalizeEmail($0.email) })
        return ContactsDiscoveryEngine.discoverCandidates(
            from: store.messages,
            existingEmails: existing,
            vipEmails: vipEmailSet,
            isDemoMode: isDemoActive
        )
    }

    var domainGroups: [ContactDomainGroup] {
        ContactsDiscoveryEngine.groupByDomain(entries: allRecords)
    }

    package var body: some View {
        HStack(spacing: 0) {
            VStack(spacing: 0) {
                headerBar
                Divider().overlay(palette.borderSubtle)
                ContactsModeSegmentedBar(
                    activeMode: $activeMode,
                    discoverCount: discoverCandidates.count,
                    localeCode: localeCode
                )
                Divider().overlay(palette.borderSubtle)
                if activeMode == .directory {
                    controlsBar
                    if showComposerBar {
                        Divider().overlay(palette.borderSubtle)
                        inlineEditorBar
                    }
                    Divider().overlay(palette.borderSubtle)
                    listBody
                } else if activeMode == .groups {
                    ContactsGroupsSectionView(
                        store: store,
                        groupStore: groupStore,
                        contactStore: contactStore,
                        groupsRevision: $groupsRevision,
                        onComposeToGroup: { group in
                            composeToGroup(group)
                        },
                        onFeedback: { msg, isErr in
                            feedbackMessage = msg
                            feedbackIsError = isErr
                        }
                    )
                } else {
                    ContactsDiscoverySectionView(
                        mode: activeMode,
                        store: store,
                        contactStore: contactStore,
                        candidates: discoverCandidates,
                        domainGroups: domainGroups,
                        onContactsChanged: { contactsRevision += 1 },
                        onFeedback: { msg, isErr in
                            feedbackMessage = msg
                            feedbackIsError = isErr
                        }
                    )
                }
                if let feedbackMessage {
                    Divider().overlay(palette.borderSubtle)
                    feedbackBar(message: feedbackMessage, isError: feedbackIsError)
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)

            if showAiDrawer {
                Divider().overlay(palette.borderSubtle)
                aiStrategistDrawerPane
                    .transition(.move(edge: .trailing).combined(with: .opacity))
            }
        }
        .frame(width: showAiDrawer ? 1060 : 740, height: 580)
        .background(palette.canvasDetail)
        .sheet(isPresented: $showSignatureHarvester) {
            SignatureHarvesterSheetView(
                store: store,
                contactStore: contactStore,
                onContactsChanged: { contactsRevision += 1 },
                onDismissParent: { dismiss() }
            )
        }
        .sheet(item: $aiOutreachTarget) { target in
            aiOutreachSheetContent(target)
        }
        .onChange(of: aiOutputLanguage) { _, _ in
            if showAiDrawer {
                triggerAiNetworkAnalysis(forceRefresh: false)
            }
        }
        .onDisappear {
            aiTask?.cancel()
        }
        .onChange(of: isDemoActive) { _, demo in
            let nextStore = ContactAutocompleteStore(storageURL: ContactAutocompleteStore.defaultStorageURL(isDemoMode: demo))
            _ = nextStore.seedDemoContactsIfEmpty(isDemoMode: demo)
            contactStore = nextStore
            contactsRevision += 1

            let nextGroupStore = ContactGroupsStore(storageURL: ContactGroupsStore.defaultStorageURL(isDemoMode: demo))
            _ = nextGroupStore.seedDemoGroupsIfEmpty(isDemoMode: demo)
            groupStore = nextGroupStore
            groupsRevision += 1
        }
    }

    private var headerBar: some View {
        HStack(spacing: PlumeMetrics.space3) {
            ZStack {
                PlumeMetrics.roundedShape(PlumeMetrics.radiusSm + 1).fill(palette.accentPrimarySoft)
                PlumeMetrics.roundedShape(PlumeMetrics.radiusSm + 1)
                    .strokeBorder(palette.accentPrimary.opacity(palette.isDark ? 0.36 : 0.22), lineWidth: 1)
                Image(systemName: "person.2.fill")
                    .font(.system(size: 13, weight: .semibold))
                    .foregroundStyle(palette.accentPrimary)
            }
            .frame(width: 30, height: 30)

            VStack(alignment: .leading, spacing: 2) {
                Text(l("contacts.sheet.title")).plumeFont(PlumeTypography.cardTitle).foregroundStyle(palette.inkPrimary)
                Text(l("contacts.sheet.subtitle")).plumeFont(PlumeTypography.caption).foregroundStyle(palette.inkSecondary).lineLimit(1)
            }

            Spacer(minLength: PlumeMetrics.space2)

            aiStrategistToggleButton

            ContactsEntityResolutionButtonView(
                store: store,
                contactStore: contactStore,
                records: allRecords,
                isDemoMode: isDemoActive,
                onContactsChanged: { contactsRevision += 1 },
                onFeedback: { msg, isErr in
                    feedbackMessage = msg
                    feedbackIsError = isErr
                },
                onOpenCompose: {
                    openWindow(id: "compose")
                    dismiss()
                }
            )

            Button { showSignatureHarvester = true } label: {
                Label(SignatureHarvesterL10n.string("harvester.entry.button", localeCode: localeCode), systemImage: "person.text.rectangle.fill")
            }
            .buttonStyle(SettingsActionButtonStyle(variant: .secondary, compact: true))
            .help(SignatureHarvesterL10n.string("harvester.entry.help", localeCode: localeCode))

            Button { importFromFilePanel() } label: {
                Label(l("contacts.portability.import"), systemImage: "square.and.arrow.down")
            }
            .buttonStyle(SettingsActionButtonStyle(variant: .secondary, compact: true))

            Menu {
                Button(l("contacts.portability.export_vcard")) { exportContacts(asVCard: true) }
                Button(l("contacts.portability.export_csv")) { exportContacts(asVCard: false) }
            } label: {
                Label(l("contacts.portability.export"), systemImage: "square.and.arrow.up")
            }
            .menuStyle(.borderlessButton)
            .fixedSize()
            .padding(.horizontal, 8)
            .padding(.vertical, 4)
            .background(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm).fill(palette.surfaceCard))
            .overlay(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm).strokeBorder(palette.borderSubtle, lineWidth: 1))

            Button(l("contacts.sheet.close")) { dismiss() }
                .buttonStyle(SettingsActionButtonStyle(variant: .primary, compact: true))
                .keyboardShortcut(.escape, modifiers: [])
        }
        .padding(.horizontal, PlumeMetrics.space4)
        .padding(.vertical, PlumeMetrics.space3)
    }

    private var controlsBar: some View {
        let vipCount = allRecords.filter(\.isVip).count
        let pinnedCount = allRecords.filter(\.isPinned).count
        return VStack(spacing: PlumeMetrics.space2) {
            HStack(spacing: PlumeMetrics.space2) {
                HStack(spacing: 6) {
                    Image(systemName: "magnifyingglass")
                        .font(.system(size: 12, weight: .medium))
                        .foregroundStyle(palette.inkTertiary)
                    TextField(l("contacts.search.placeholder"), text: $searchQuery)
                        .textFieldStyle(.plain)
                        .plumeFont(PlumeTypography.callout)
                        .foregroundStyle(palette.inkPrimary)
                    if !searchQuery.isEmpty {
                        Button { searchQuery = "" } label: {
                            Image(systemName: "xmark.circle.fill").font(.system(size: 12)).foregroundStyle(palette.inkTertiary)
                        }
                        .buttonStyle(.plain)
                    }
                }
                .padding(.horizontal, 9)
                .padding(.vertical, 6)
                .background(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm).fill(palette.surfaceSubtle))
                .overlay(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm).strokeBorder(palette.borderSubtle, lineWidth: 1))

                Button { openAddForm() } label: {
                    Label(l("contacts.add.toggle"), systemImage: "person.badge.plus")
                }
                .buttonStyle(SettingsActionButtonStyle(variant: showComposerBar && editingEmail == nil ? .primary : .secondary, compact: true))
            }

            HStack(spacing: PlumeMetrics.space2) {
                HStack(spacing: 6) {
                    filterPill(.all, title: lf("contacts.filter.all", Int64(allRecords.count)))
                    filterPill(.vip, title: lf("contacts.filter.vip", Int64(vipCount)))
                    filterPill(.pinned, title: lf("contacts.filter.pinned", Int64(pinnedCount)))
                }
                Spacer()
                Menu {
                    ForEach(ContactsDirectorySort.allCases) { sort in
                        Button { selectedSort = sort } label: {
                            if selectedSort == sort { Label(sortTitle(sort), systemImage: "checkmark") }
                            else { Text(sortTitle(sort)) }
                        }
                    }
                } label: {
                    HStack(spacing: 4) {
                        Image(systemName: "arrow.up.arrow.down").font(.system(size: 10.5, weight: .medium))
                        Text("\(l("contacts.sort.label")): \(sortTitle(selectedSort))").plumeFont(PlumeTypography.caption)
                    }
                    .foregroundStyle(palette.inkSecondary)
                    .padding(.horizontal, 8)
                    .padding(.vertical, 4)
                    .background(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm).fill(palette.surfaceSubtle))
                    .overlay(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm).strokeBorder(palette.borderSubtle, lineWidth: 1))
                }
                .menuStyle(.borderlessButton)
                .fixedSize()
            }
        }
        .padding(.horizontal, PlumeMetrics.space4)
        .padding(.vertical, PlumeMetrics.space2 + 2)
        .background(palette.canvasList.opacity(0.65))
    }

    private func filterPill(_ filter: ContactsDirectoryFilter, title: String) -> some View {
        let active = selectedFilter == filter
        return Button {
            PlumeMotion.perform(PlumeMotion.snappy, reduceMotion: reduceMotion) { selectedFilter = filter }
        } label: {
            Text(title)
                .plumeFont(PlumeTypography.caption)
                .fontWeight(active ? .semibold : .medium)
                .foregroundStyle(active ? palette.accentPrimary : palette.inkSecondary)
                .padding(.horizontal, 10)
                .padding(.vertical, 4)
                .background(Capsule().fill(active ? palette.accentPrimarySoft : palette.surfaceSubtle))
                .overlay(Capsule().strokeBorder(active ? palette.accentPrimary.opacity(0.35) : palette.borderSubtle, lineWidth: 1))
        }
        .buttonStyle(PlumePressButtonStyle())
    }

    private var inlineEditorBar: some View {
        VStack(alignment: .leading, spacing: PlumeMetrics.space2) {
            HStack(spacing: PlumeMetrics.space2) {
                TextField(l("contacts.add.email_placeholder"), text: $draftEmail)
                    .textFieldStyle(.roundedBorder)
                    .disabled(editingEmail != nil)
                    .frame(minWidth: 210)
                TextField(l("contacts.add.name_placeholder"), text: $draftName)
                    .textFieldStyle(.roundedBorder)
                    .frame(minWidth: 150)
                Toggle(isOn: $draftIsVip) {
                    Label(l("contacts.add.vip_toggle"), systemImage: "crown.fill").plumeFont(PlumeTypography.caption)
                }
                .toggleStyle(.button)
                .tint(palette.accentStar)
                Toggle(isOn: $draftIsPinned) {
                    Label(l("contacts.add.pin_toggle"), systemImage: "pin.fill").plumeFont(PlumeTypography.caption)
                }
                .toggleStyle(.button)
                .tint(palette.accentPrimary)
                Button(l(editingEmail == nil ? "contacts.add.save" : "contacts.add.update")) { saveDraftContact() }
                    .buttonStyle(SettingsActionButtonStyle(variant: .primary, compact: true))
                Button(l("contacts.add.cancel")) { closeEditorBar() }
                    .buttonStyle(SettingsActionButtonStyle(variant: .secondary, compact: true))
            }
            if let formError {
                Text(formError).plumeFont(PlumeTypography.caption).foregroundStyle(palette.accentDanger)
            }
        }
        .padding(.horizontal, PlumeMetrics.space4)
        .padding(.vertical, PlumeMetrics.space2 + 2)
        .background(palette.surfaceCard)
    }

    private var listBody: some View {
        Group {
            if filteredRecords.isEmpty {
                VStack(spacing: PlumeMetrics.space2 + 2) {
                    Spacer()
                    Image(systemName: allRecords.isEmpty ? "person.crop.circle.badge.plus" : "magnifyingglass")
                        .font(.system(size: 28, weight: .medium))
                        .foregroundStyle(palette.inkTertiary)
                    Text(l(allRecords.isEmpty ? "contacts.empty.all.title" : "contacts.empty.filtered.title"))
                        .plumeFont(PlumeTypography.cardTitle).foregroundStyle(palette.inkPrimary)
                    Text(l(allRecords.isEmpty ? "contacts.empty.all.subtitle" : "contacts.empty.filtered.subtitle"))
                        .plumeFont(PlumeTypography.caption).foregroundStyle(palette.inkSecondary)
                        .multilineTextAlignment(.center).frame(maxWidth: 380)
                    Spacer()
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .padding(PlumeMetrics.space5)
            } else {
                ScrollView {
                    LazyVStack(spacing: PlumeMetrics.space2) {
                        ForEach(filteredRecords) { record in contactRow(record) }
                    }
                    .padding(.horizontal, PlumeMetrics.space4)
                    .padding(.vertical, PlumeMetrics.space3)
                }
            }
        }
    }

    private func contactRow(_ record: DirectoryContactRecord) -> some View {
        HStack(spacing: PlumeMetrics.space3) {
            PlumeAvatarBadge(name: record.effectiveTitle, size: 32, shape: .circle)
            VStack(alignment: .leading, spacing: 3) {
                HStack(spacing: 6) {
                    Text(record.effectiveTitle).plumeFont(PlumeTypography.cardTitle).foregroundStyle(palette.inkPrimary).lineLimit(1)
                    if record.isVip {
                        badgePill(l("contacts.badge.vip"), icon: "crown.fill", fg: palette.accentStar, bg: palette.accentStarSoft)
                    }
                    if record.isPinned {
                        badgePill(l("contacts.badge.pinned"), icon: "pin.fill", fg: palette.accentPrimary, bg: palette.accentPrimarySoft)
                    }
                }
                HStack(spacing: 6) {
                    if !record.displayName.isEmpty {
                        Text(record.email).plumeFont(PlumeTypography.caption).foregroundStyle(palette.inkSecondary).lineLimit(1).truncationMode(.middle)
                        Text("·").plumeFont(PlumeTypography.caption).foregroundStyle(palette.inkTertiary)
                    }
                    Text(sourceTitle(record.source)).plumeFont(PlumeTypography.caption).foregroundStyle(palette.inkTertiary)
                    if record.interactionCount > 0 {
                        Text("·").plumeFont(PlumeTypography.caption).foregroundStyle(palette.inkTertiary)
                        Text(record.interactionCount == 1 ? l("contacts.meta.interactions_one") : lf("contacts.meta.interactions_many", Int64(record.interactionCount)))
                            .plumeFont(PlumeTypography.caption).foregroundStyle(palette.inkTertiary)
                    }
                }
            }
            Spacer(minLength: PlumeMetrics.space2)
            HStack(spacing: 4) {
                PlumeIconButton(systemImage: record.isVip ? "crown.fill" : "crown", isActive: record.isVip, activeTint: palette.accentStar, size: 26, iconSize: 12, helpText: l(record.isVip ? "contacts.action.vip_remove" : "contacts.action.vip_add")) {
                    Task { await store.toggleSenderVip(senderAddr: record.email, displayName: record.displayName.isEmpty ? nil : record.displayName) }
                }
                PlumeIconButton(systemImage: record.isPinned ? "pin.fill" : "pin", isActive: record.isPinned, activeTint: palette.accentPrimary, size: 26, iconSize: 12, helpText: l(record.isPinned ? "contacts.action.unpin" : "contacts.action.pin")) {
                    togglePin(for: record)
                }
                PlumeIconButton(systemImage: "pencil", size: 26, iconSize: 11.5, helpText: l("contacts.action.edit")) {
                    openEditForm(for: record)
                }
                PlumeIconButton(systemImage: "square.and.pencil", size: 26, iconSize: 11.5, helpText: l("contacts.action.compose")) {
                    store.prepareNewCompose()
                    store.composeState.to = record.formattedRecipient
                    openWindow(id: "compose")
                }
                PlumeIconButton(systemImage: "line.3.horizontal.decrease.circle", size: 26, iconSize: 12, helpText: l("contacts.action.filter_mail")) {
                    store.filterMessagesBySender(record.email)
                    openWindow(id: "main")
                    dismiss()
                }
                PlumeIconButton(systemImage: "trash", isDestructive: true, size: 26, iconSize: 11.5, helpText: l("contacts.action.remove")) {
                    removeRecord(record)
                }
            }
        }
        .padding(.horizontal, PlumeMetrics.space3)
        .padding(.vertical, PlumeMetrics.space2 + 2)
        .background(PlumeMetrics.roundedShape(PlumeMetrics.radiusMd).fill(palette.surfaceCard))
        .overlay(PlumeMetrics.roundedShape(PlumeMetrics.radiusMd).strokeBorder(palette.borderSubtle, lineWidth: 1))
    }

    private func badgePill(_ text: String, icon: String, fg: Color, bg: Color) -> some View {
        HStack(spacing: 3) {
            Image(systemName: icon).font(.system(size: 8.5, weight: .semibold))
            Text(text).plumeFont(PlumeTypography.timestamp).fontWeight(.semibold)
        }
        .foregroundStyle(fg).padding(.horizontal, 6).padding(.vertical, 2).background(Capsule().fill(bg))
    }

    private func feedbackBar(message: String, isError: Bool) -> some View {
        HStack(spacing: 6) {
            Image(systemName: isError ? "exclamationmark.triangle.fill" : "checkmark.circle.fill")
                .font(.system(size: 11.5))
                .foregroundStyle(isError ? palette.accentDanger : palette.accentSuccess)
            Text(message).plumeFont(PlumeTypography.caption)
                .foregroundStyle(isError ? palette.accentDanger : palette.inkSecondary).lineLimit(1)
            Spacer()
        }
        .padding(.horizontal, PlumeMetrics.space4)
        .padding(.vertical, 7)
        .background(palette.surfaceCard)
    }

    private func openAddForm() {
        editingEmail = nil; draftEmail = ""; draftName = ""
        draftIsVip = true; draftIsPinned = false; formError = nil
        showComposerBar.toggle()
    }

    private func openEditForm(for record: DirectoryContactRecord) {
        editingEmail = record.email; draftEmail = record.email; draftName = record.displayName
        draftIsVip = record.isVip; draftIsPinned = record.isPinned; formError = nil
        showComposerBar = true
    }

    private func closeEditorBar() {
        showComposerBar = false; editingEmail = nil; formError = nil
    }

    private func saveDraftContact() {
        let targetEmail = ContactsDirectoryBuilder.normalizeEmail(editingEmail ?? draftEmail)
        guard ContactsDirectoryBuilder.isValidContactEmail(targetEmail),
              contactStore.upsertManualContact(email: targetEmail, displayName: draftName, isPinned: draftIsPinned) != nil else {
            formError = l("contacts.add.invalid_email")
            return
        }
        contactsRevision += 1
        if store.isSenderVip(address: targetEmail) != draftIsVip {
            let trimmedName = draftName.trimmingCharacters(in: .whitespacesAndNewlines)
            Task { await store.toggleSenderVip(senderAddr: targetEmail, displayName: trimmedName.isEmpty ? nil : trimmedName) }
        }
        feedbackMessage = lf("contacts.feedback.saved", targetEmail); feedbackIsError = false
        closeEditorBar()
    }

    private func togglePin(for record: DirectoryContactRecord) {
        if contactStore.suggestion(for: record.email) != nil {
            contactStore.setPinned(email: record.email, isPinned: !record.isPinned)
        } else {
            _ = contactStore.upsertManualContact(email: record.email, displayName: record.displayName, isPinned: true)
        }
        contactsRevision += 1
    }

    private func removeRecord(_ record: DirectoryContactRecord) {
        _ = contactStore.removeContact(email: record.email)
        contactsRevision += 1
        if record.isVip {
            Task { await store.toggleSenderVip(senderAddr: record.email, displayName: record.displayName.isEmpty ? nil : record.displayName) }
        }
        feedbackMessage = lf("contacts.feedback.removed", record.email); feedbackIsError = false
    }

    private func exportContacts(asVCard: Bool) {
        let items = filteredRecords
        guard !items.isEmpty else {
            feedbackMessage = l("contacts.portability.export_empty"); feedbackIsError = true
            return
        }
        let panel = NSSavePanel()
        panel.title = l(asVCard ? "contacts.portability.export_vcard_title" : "contacts.portability.export_csv_title")
        panel.allowedContentTypes = [asVCard ? .vCard : .commaSeparatedText]
        panel.nameFieldStringValue = l(asVCard ? "contacts.portability.default_vcard_filename" : "contacts.portability.default_csv_filename")
        panel.canCreateDirectories = true
        guard panel.runModal() == .OK, let url = panel.url else { return }
        let text = asVCard ? ContactsPortabilityCodec.exportVCard(items) : ContactsPortabilityCodec.exportCSV(items)
        do {
            try text.write(to: url, atomically: true, encoding: .utf8)
            feedbackMessage = lf("contacts.portability.export_success", Int64(items.count), url.lastPathComponent); feedbackIsError = false
        } catch {
            feedbackMessage = lf("contacts.portability.export_failed", error.localizedDescription); feedbackIsError = true
        }
    }

    private func importFromFilePanel() {
        let panel = NSOpenPanel()
        panel.title = l("contacts.portability.import_panel_title")
        panel.allowedContentTypes = [.vCard, .commaSeparatedText]
        panel.allowsMultipleSelection = false; panel.canChooseDirectories = false; panel.canChooseFiles = true
        guard panel.runModal() == .OK, let url = panel.url else { return }
        do {
            let text = try String(contentsOf: url, encoding: .utf8)
            let isVCard = url.pathExtension.lowercased() == "vcf" || text.uppercased().contains("BEGIN:VCARD")
            let preview = isVCard ? ContactsPortabilityCodec.parseVCard(text) : ContactsPortabilityCodec.parseCSV(text)
            guard !preview.valid.isEmpty else {
                feedbackMessage = lf("contacts.portability.import_none", Int64(preview.skippedCount)); feedbackIsError = true
                return
            }
            let result = contactStore.importContacts(preview.valid)
            contactsRevision += 1
            let vipCandidates = preview.valid.filter { $0.isVip && !store.isSenderVip(address: $0.email) }
            if !vipCandidates.isEmpty {
                Task {
                    for c in vipCandidates {
                        await store.toggleSenderVip(senderAddr: c.email, displayName: c.displayName.isEmpty ? nil : c.displayName)
                    }
                }
            }
            feedbackMessage = lf("contacts.portability.import_success", Int64(result.addedCount), Int64(result.updatedCount), Int64(preview.skippedCount + result.skippedCount))
            feedbackIsError = false
        } catch {
            feedbackMessage = lf("contacts.portability.import_failed", error.localizedDescription); feedbackIsError = true
        }
    }

    private func sortTitle(_ sort: ContactsDirectorySort) -> String {
        switch sort {
        case .frequency: l("contacts.sort.frequency")
        case .recent: l("contacts.sort.recent")
        case .name: l("contacts.sort.name")
        }
    }

    private func sourceTitle(_ source: DirectoryContactSource) -> String {
        switch source {
        case .mailbox: l("contacts.source.mailbox")
        case .sent: l("contacts.source.sent")
        case .pinned: l("contacts.source.pinned")
        case .manual: l("contacts.source.manual")
        case .vipOnly: l("contacts.source.vip_only")
        }
    }

    private func composeToGroup(_ group: ContactGroupRecord) {
        let joined = group.members.joined(separator: ", ")
        store.prepareNewCompose()
        switch group.defaultRole {
        case .to:
            store.composeState.to = joined
        case .cc:
            store.composeState.cc = joined
        case .bcc:
            store.composeState.bcc = joined
        }
        openWindow(id: "compose")
    }

    private func l(_ key: String) -> String { ContactsDirectoryL10n.string(key, localeCode: localeCode) }
    private func lf(_ key: String, _ args: CVarArg...) -> String {
        String(format: l(key), locale: Locale(identifier: localeCode), arguments: args)
    }
}
