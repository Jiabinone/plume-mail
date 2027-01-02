import PlumeModels
import PlumeAppCore
import PlumeProductivityKit
import SwiftUI

struct ContactsModeSegmentedBar: View {
    @Binding var activeMode: ContactsSheetMode
    let discoverCount: Int
    let localeCode: String

    @Environment(\.plumePalette) private var palette
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        HStack(spacing: 4) {
            ForEach(ContactsSheetMode.allCases) { mode in
                let active = activeMode == mode
                Button {
                    PlumeMotion.perform(PlumeMotion.snappy, reduceMotion: reduceMotion) {
                        activeMode = mode
                    }
                } label: {
                    HStack(spacing: 5) {
                        Image(systemName: icon(for: mode))
                            .font(.system(size: 11, weight: active ? .semibold : .medium))
                        Text(ContactsDiscoveryL10n.string("contacts.mode.\(mode.rawValue)", localeCode: localeCode))
                            .plumeFont(PlumeTypography.caption)
                            .fontWeight(active ? .semibold : .medium)
                        if mode == .discover && discoverCount > 0 {
                            Text("\(discoverCount)")
                                .plumeFont(PlumeTypography.timestamp)
                                .fontWeight(.semibold)
                                .foregroundStyle(active ? palette.inkOnAccent : palette.accentPrimary)
                                .padding(.horizontal, 5)
                                .padding(.vertical, 1)
                                .background(Capsule().fill(active ? palette.accentPrimary : palette.accentPrimarySoft))
                        }
                    }
                    .foregroundStyle(active ? palette.inkPrimary : palette.inkSecondary)
                    .padding(.horizontal, 12)
                    .padding(.vertical, 5)
                    .background(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm).fill(active ? palette.surfaceCardElevated : Color.clear))
                    .overlay(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm).strokeBorder(active ? palette.borderSubtle : Color.clear, lineWidth: 1))
                }
                .buttonStyle(PlumePressButtonStyle(pressedScale: 0.98, pressedOpacity: 0.94))
                .focusEffectDisabled()
            }
            Spacer()
        }
        .padding(.horizontal, PlumeMetrics.space4)
        .padding(.vertical, 6)
        .background(palette.surfaceSubtle.opacity(0.6))
    }

    private func icon(for mode: ContactsSheetMode) -> String {
        switch mode {
        case .directory: "person.2"
        case .discover: "sparkles"
        case .domains: "building.2"
        case .groups: "person.3"
        }
    }
}

struct ContactsDiscoverySectionView: View {
    let mode: ContactsSheetMode
    @Bindable var store: AppStore
    let contactStore: ContactAutocompleteStore
    let candidates: [FrequentSenderCandidate]
    let domainGroups: [ContactDomainGroup]
    let onContactsChanged: () -> Void
    let onFeedback: (String, Bool) -> Void

    @Environment(\.openWindow) var openWindow
    @Environment(\.plumePalette) var palette
    @Environment(\.accessibilityReduceMotion) var reduceMotion

    @State private var collapsedGroupIds: Set<String> = []
    @State var showAiDrawer: Bool = false
    @State var showAiStudio: Bool = false
    @State var aiStudioInitialTab: DiscoveryAiStudioTab = .candidates
    @State var aiStudioInitialRecipientEmail: String? = nil
    @State var aiStudioInitialDomain: String? = nil
    @State var aiReport: ContactsDiscoveryAiReport? = nil
    @State var aiIsQualifying: Bool = false
    @State var aiErrorMessage: String? = nil
    @State var aiQualifyTask: Task<Void, Never>? = nil

    var localeCode: String { store.effectiveLocaleCode }

    var body: some View {
        Group {
            switch mode {
            case .discover:
                discoverContent
            case .domains:
                domainsContent
            case .directory, .groups:
                EmptyView()
            }
        }
        .sheet(isPresented: $showAiStudio) {
            aiQualifierStudioSheet
        }
        .onDisappear {
            aiQualifyTask?.cancel()
        }
    }

    // MARK: - Discover View

    private var discoverContent: some View {
        VStack(spacing: 0) {
            sectionBanner(
                icon: "sparkles",
                title: l("contacts.discover.header"),
                subtitle: l("contacts.discover.subtitle")
            )
            Divider().overlay(palette.borderSubtle)

            if showAiDrawer {
                aiQualifierDrawerSlot
                Divider().overlay(palette.borderSubtle)
            }

            if candidates.isEmpty {
                emptyState(
                    icon: "person.crop.circle.badge.checkmark",
                    title: l("contacts.discover.empty.title"),
                    subtitle: l("contacts.discover.empty.subtitle")
                )
            } else {
                ScrollView {
                    LazyVStack(spacing: PlumeMetrics.space2) {
                        ForEach(candidates) { candidate in
                            candidateRow(candidate)
                        }
                    }
                    .padding(.horizontal, PlumeMetrics.space4)
                    .padding(.vertical, PlumeMetrics.space3)
                }
            }
        }
    }

    private func candidateRow(_ candidate: FrequentSenderCandidate) -> some View {
        HStack(spacing: PlumeMetrics.space3) {
            PlumeAvatarBadge(name: candidate.effectiveTitle, size: 32, shape: .circle)

            VStack(alignment: .leading, spacing: 3) {
                HStack(spacing: 6) {
                    Text(candidate.effectiveTitle)
                        .plumeFont(PlumeTypography.cardTitle)
                        .foregroundStyle(palette.inkPrimary)
                        .lineLimit(1)

                    if !candidate.domain.isEmpty {
                        domainChip("@\(candidate.domain)")
                    }

                    if candidate.isVip {
                        statusChip(
                            ContactsDirectoryL10n.string("contacts.badge.vip", localeCode: localeCode),
                            icon: "crown.fill",
                            fg: palette.accentStar,
                            bg: palette.accentStarSoft
                        )
                    }
                }

                HStack(spacing: 6) {
                    if !candidate.displayName.isEmpty {
                        Text(candidate.email)
                            .plumeFont(PlumeTypography.caption)
                            .foregroundStyle(palette.inkSecondary)
                            .lineLimit(1)
                            .truncationMode(.middle)
                        Text("·")
                            .plumeFont(PlumeTypography.caption)
                            .foregroundStyle(palette.inkTertiary)
                    }

                    Text(
                        candidate.messageCount == 1
                            ? l("contacts.discover.messages_one")
                            : lf("contacts.discover.messages_many", Int64(candidate.messageCount))
                    )
                    .plumeFont(PlumeTypography.caption)
                    .foregroundStyle(palette.inkSecondary)

                    if candidate.unreadCount > 0 {
                        Text("·")
                            .plumeFont(PlumeTypography.caption)
                            .foregroundStyle(palette.inkTertiary)
                        Text(lf("contacts.discover.unread_badge", Int64(candidate.unreadCount)))
                            .plumeFont(PlumeTypography.caption)
                            .foregroundStyle(palette.accentPrimary)
                    }

                    if candidate.lastSeenTs > 0 {
                        Text("·")
                            .plumeFont(PlumeTypography.caption)
                            .foregroundStyle(palette.inkTertiary)
                        Text(formattedRecency(candidate.lastSeenTs))
                            .plumeFont(PlumeTypography.caption)
                            .foregroundStyle(palette.inkTertiary)
                    }
                }
            }

            Spacer(minLength: PlumeMetrics.space2)

            HStack(spacing: 6) {
                Button(l("contacts.discover.action.save")) {
                    saveCandidate(candidate, promoteToVip: false)
                }
                .buttonStyle(SettingsActionButtonStyle(variant: .secondary, compact: true))

                if !candidate.isVip {
                    Button {
                        saveCandidate(candidate, promoteToVip: true)
                    } label: {
                        Label(l("contacts.discover.action.save_vip"), systemImage: "crown.fill")
                    }
                    .buttonStyle(SettingsActionButtonStyle(variant: .primary, compact: true))
                }
            }
        }
        .padding(.horizontal, PlumeMetrics.space3)
        .padding(.vertical, PlumeMetrics.space2 + 2)
        .background(PlumeMetrics.roundedShape(PlumeMetrics.radiusMd).fill(palette.surfaceCard))
        .overlay(PlumeMetrics.roundedShape(PlumeMetrics.radiusMd).strokeBorder(palette.borderSubtle, lineWidth: 1))
    }

    // MARK: - Domains View

    private var domainsContent: some View {
        VStack(spacing: 0) {
            sectionBanner(
                icon: "building.2",
                title: l("contacts.domains.header"),
                subtitle: l("contacts.domains.subtitle")
            )
            Divider().overlay(palette.borderSubtle)

            if showAiDrawer {
                aiQualifierDrawerSlot
                Divider().overlay(palette.borderSubtle)
            }

            if domainGroups.isEmpty {
                emptyState(
                    icon: "building.2.crop.circle",
                    title: l("contacts.domains.empty.title"),
                    subtitle: l("contacts.domains.empty.subtitle")
                )
            } else {
                ScrollView {
                    LazyVStack(spacing: PlumeMetrics.space2 + 2) {
                        ForEach(domainGroups) { group in
                            domainGroupCard(group)
                        }
                    }
                    .padding(.horizontal, PlumeMetrics.space4)
                    .padding(.vertical, PlumeMetrics.space3)
                }
            }
        }
    }

    private func domainGroupCard(_ group: ContactDomainGroup) -> some View {
        let isCollapsed = collapsedGroupIds.contains(group.id)
        let title = group.isPersonalWebmail ? l("contacts.domains.personal_bucket") : "@\(group.domain)"

        return VStack(spacing: 0) {
            HStack(spacing: PlumeMetrics.space3) {
                Button {
                    PlumeMotion.perform(PlumeMotion.snappy, reduceMotion: reduceMotion) {
                        if isCollapsed {
                            collapsedGroupIds.remove(group.id)
                        } else {
                            collapsedGroupIds.insert(group.id)
                        }
                    }
                } label: {
                    HStack(spacing: PlumeMetrics.space2 + 2) {
                        ZStack {
                            PlumeMetrics.roundedShape(PlumeMetrics.radiusSm).fill(
                                group.isPersonalWebmail ? palette.surfaceSubtle : palette.accentPrimarySoft
                            )
                            Image(systemName: group.isPersonalWebmail ? "person.crop.circle" : "building.2.fill")
                                .font(.system(size: 12, weight: .semibold))
                                .foregroundStyle(group.isPersonalWebmail ? palette.inkSecondary : palette.accentPrimary)
                        }
                        .frame(width: 28, height: 28)

                        VStack(alignment: .leading, spacing: 2) {
                            HStack(spacing: 6) {
                                Text(title)
                                    .plumeFont(PlumeTypography.cardTitle)
                                    .foregroundStyle(palette.inkPrimary)
                                    .lineLimit(1)

                                statusChip(
                                    lf("contacts.domains.vip_ratio", Int64(group.vipCount), Int64(group.members.count)),
                                    icon: "crown.fill",
                                    fg: group.vipCount > 0 ? palette.accentStar : palette.inkTertiary,
                                    bg: group.vipCount > 0 ? palette.accentStarSoft : palette.surfaceSubtle
                                )
                            }

                            HStack(spacing: 6) {
                                Text(
                                    group.members.count == 1
                                        ? l("contacts.domains.member_count_one")
                                        : lf("contacts.domains.member_count_many", Int64(group.members.count))
                                )
                                .plumeFont(PlumeTypography.caption)
                                .foregroundStyle(palette.inkSecondary)

                                if group.totalUses > 0 {
                                    Text("·")
                                        .plumeFont(PlumeTypography.caption)
                                        .foregroundStyle(palette.inkTertiary)
                                    Text(
                                        group.totalUses == 1
                                            ? l("contacts.domains.uses_one")
                                            : lf("contacts.domains.uses_many", Int64(group.totalUses))
                                    )
                                    .plumeFont(PlumeTypography.caption)
                                    .foregroundStyle(palette.inkTertiary)
                                }
                            }
                        }

                        Image(systemName: isCollapsed ? "chevron.right" : "chevron.down")
                            .font(.system(size: 10.5, weight: .semibold))
                            .foregroundStyle(palette.inkTertiary)
                            .padding(.leading, 2)
                    }
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)

                Spacer(minLength: PlumeMetrics.space2)

                if group.allVip {
                    statusChip(
                        l("contacts.domains.all_vip"),
                        icon: "crown.fill",
                        fg: palette.accentStar,
                        bg: palette.accentStarSoft
                    )
                } else if !group.isPersonalWebmail {
                    Button {
                        promoteDomainGroupToVip(group)
                    } label: {
                        Label(l("contacts.domains.promote_all"), systemImage: "crown.fill")
                    }
                    .buttonStyle(SettingsActionButtonStyle(variant: .primary, compact: true))
                }
            }
            .padding(.horizontal, PlumeMetrics.space3)
            .padding(.vertical, PlumeMetrics.space2 + 2)

            if !isCollapsed {
                Divider().overlay(palette.borderSubtle)
                VStack(spacing: 0) {
                    ForEach(Array(group.members.enumerated()), id: \.element.id) { index, member in
                        if index > 0 {
                            Divider().overlay(palette.borderSubtle).padding(.leading, 44)
                        }
                        domainMemberRow(member)
                    }
                }
            }
        }
        .background(PlumeMetrics.roundedShape(PlumeMetrics.radiusMd).fill(palette.surfaceCard))
        .overlay(PlumeMetrics.roundedShape(PlumeMetrics.radiusMd).strokeBorder(palette.borderSubtle, lineWidth: 1))
    }

    private func domainMemberRow(_ member: ContactDirectoryEntry) -> some View {
        HStack(spacing: PlumeMetrics.space2 + 2) {
            PlumeAvatarBadge(name: member.effectiveTitle, size: 24, shape: .circle)

            VStack(alignment: .leading, spacing: 1) {
                Text(member.effectiveTitle)
                    .plumeFont(PlumeTypography.callout)
                    .fontWeight(.medium)
                    .foregroundStyle(palette.inkPrimary)
                    .lineLimit(1)

                if !member.displayName.isEmpty {
                    Text(member.email)
                        .plumeFont(PlumeTypography.caption)
                        .foregroundStyle(palette.inkSecondary)
                        .lineLimit(1)
                        .truncationMode(.middle)
                }
            }

            Spacer(minLength: PlumeMetrics.space2)

            if member.interactionCount > 0 {
                Text(
                    member.interactionCount == 1
                        ? ContactsDirectoryL10n.string("contacts.meta.interactions_one", localeCode: localeCode)
                        : ContactsDirectoryL10n.format("contacts.meta.interactions_many", localeCode: localeCode, Int64(member.interactionCount))
                )
                .plumeFont(PlumeTypography.caption)
                .foregroundStyle(palette.inkTertiary)
            }

            PlumeIconButton(
                systemImage: member.isVip ? "crown.fill" : "crown",
                isActive: member.isVip,
                activeTint: palette.accentStar,
                size: 24,
                iconSize: 11.5,
                helpText: ContactsDirectoryL10n.string(
                    member.isVip ? "contacts.action.vip_remove" : "contacts.action.vip_add",
                    localeCode: localeCode
                )
            ) {
                Task {
                    await store.toggleSenderVip(
                        senderAddr: member.email,
                        displayName: member.displayName.isEmpty ? nil : member.displayName
                    )
                }
            }

            PlumeIconButton(
                systemImage: "square.and.pencil",
                size: 24,
                iconSize: 11,
                helpText: ContactsDirectoryL10n.string("contacts.action.compose", localeCode: localeCode)
            ) {
                store.prepareNewCompose()
                store.composeState.to = member.formattedRecipient
                openWindow(id: "compose")
            }
        }
        .padding(.horizontal, PlumeMetrics.space3)
        .padding(.vertical, 7)
    }

    // MARK: - Actions

    func saveCandidate(_ candidate: FrequentSenderCandidate, promoteToVip: Bool) {
        let now = max(candidate.lastSeenTs, Int64(Date().timeIntervalSince1970))
        _ = contactStore.upsertManualContact(
            email: candidate.email,
            displayName: candidate.displayName,
            isPinned: false,
            now: now
        )
        onContactsChanged()

        if promoteToVip {
            onFeedback(lf("contacts.discover.feedback.saved_vip", candidate.email), false)
            Task {
                await store.setSenderVip(
                    address: candidate.email,
                    displayName: candidate.displayName.isEmpty ? nil : candidate.displayName,
                    isVip: true
                )
            }
        } else {
            onFeedback(lf("contacts.discover.feedback.saved", candidate.email), false)
        }
    }

    func promoteDomainGroupToVip(_ group: ContactDomainGroup) {
        let targets = group.nonVipMembers
        guard !targets.isEmpty else { return }

        onFeedback(lf("contacts.domains.feedback.promoted_all", Int64(targets.count), group.domain), false)
        let payload = targets.map {
            (address: $0.email, displayName: $0.displayName.isEmpty ? nil : $0.displayName)
        }
        Task {
            await store.setSendersVip(payload, isVip: true)
        }
    }

    // MARK: - Shared Subviews & Helpers

    private func sectionBanner(icon: String, title: String, subtitle: String) -> some View {
        HStack(spacing: PlumeMetrics.space2 + 2) {
            Image(systemName: icon)
                .font(.system(size: 12.5, weight: .semibold))
                .foregroundStyle(palette.accentPrimary)
            VStack(alignment: .leading, spacing: 1) {
                Text(title)
                    .plumeFont(PlumeTypography.callout)
                    .fontWeight(.semibold)
                    .foregroundStyle(palette.inkPrimary)
                Text(subtitle)
                    .plumeFont(PlumeTypography.caption)
                    .foregroundStyle(palette.inkSecondary)
                    .lineLimit(1)
            }
            Spacer()
            aiQualifierToggleButton
        }
        .padding(.horizontal, PlumeMetrics.space4)
        .padding(.vertical, PlumeMetrics.space2 + 2)
        .background(palette.canvasList.opacity(0.65))
    }

    private func domainChip(_ text: String) -> some View {
        Text(text)
            .plumeFont(PlumeTypography.timestamp)
            .foregroundStyle(palette.inkSecondary)
            .padding(.horizontal, 6)
            .padding(.vertical, 2)
            .background(Capsule().fill(palette.surfaceSubtle))
            .overlay(Capsule().strokeBorder(palette.borderSubtle, lineWidth: 1))
    }

    private func statusChip(_ text: String, icon: String, fg: Color, bg: Color) -> some View {
        HStack(spacing: 3) {
            Image(systemName: icon).font(.system(size: 8.5, weight: .semibold))
            Text(text).plumeFont(PlumeTypography.timestamp).fontWeight(.semibold)
        }
        .foregroundStyle(fg)
        .padding(.horizontal, 6)
        .padding(.vertical, 2)
        .background(Capsule().fill(bg))
    }

    private func emptyState(icon: String, title: String, subtitle: String) -> some View {
        VStack(spacing: PlumeMetrics.space2 + 2) {
            Spacer()
            Image(systemName: icon)
                .font(.system(size: 28, weight: .medium))
                .foregroundStyle(palette.inkTertiary)
            Text(title)
                .plumeFont(PlumeTypography.cardTitle)
                .foregroundStyle(palette.inkPrimary)
            Text(subtitle)
                .plumeFont(PlumeTypography.caption)
                .foregroundStyle(palette.inkSecondary)
                .multilineTextAlignment(.center)
                .frame(maxWidth: 380)
            Spacer()
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .padding(PlumeMetrics.space5)
    }

    private func formattedRecency(_ ts: Int64) -> String {
        PlumeDateFormatterPool.shared.string(
            from: Date(timeIntervalSince1970: TimeInterval(ts)),
            dateFormat: "MM-dd HH:mm",
            locale: Locale(identifier: localeCode)
        )
    }

    private func l(_ key: String) -> String {
        ContactsDiscoveryL10n.string(key, localeCode: localeCode)
    }

    private func lf(_ key: String, _ args: CVarArg...) -> String {
        String(format: l(key), locale: Locale(identifier: localeCode), arguments: args)
    }
}

package extension AppStore {
    func setSenderVip(address: String, displayName: String? = nil, isVip: Bool) async {
        await setSendersVip([(address: address, displayName: displayName)], isVip: isVip)
    }

    func setSendersVip(_ targets: [(address: String, displayName: String?)], isVip: Bool) async {
        var pending: [(norm: String, previous: SenderPreference?, seq: Int)] = []

        for target in targets {
            let norm = SenderPreference.normalizedAddress(target.address)
            guard !norm.isEmpty else { continue }
            let seq = (senderPrefMutationSeq[norm] ?? 0) + 1
            senderPrefMutationSeq[norm] = seq

            let previous = senderPreferencesByAddress[norm]
            var optimistic = previous ?? SenderPreference(senderAddr: norm)
            optimistic.senderAddr = norm
            optimistic.isVip = isVip ? true : nil
            upsertLocalSenderPreference(optimistic.isEmpty ? nil : optimistic, forNormalizedAddress: norm)
            applyLocalVipFlag(senderNorm: norm, isVip: isVip)
            pending.append((norm: norm, previous: previous, seq: seq))
        }

        guard !pending.isEmpty else { return }

        if pending.count == 1, let first = targets.first {
            let rawName = first.displayName?.trimmingCharacters(in: .whitespacesAndNewlines)
            let label = (rawName?.isEmpty == false ? rawName : nil) ?? first.address
            showActionToast(isVip ? lf("toast.vip_added", label) : lf("toast.vip_removed", label))
        }

        var hadSuccess = false
        for item in pending {
            do {
                let persisted = try await client.setSenderVip(senderAddr: item.norm, isVip: isVip)
                guard senderPrefMutationSeq[item.norm] == item.seq else { continue }
                upsertLocalSenderPreference(persisted, forNormalizedAddress: item.norm)
                applyLocalVipFlag(senderNorm: item.norm, isVip: persisted?.isVip == true)
                hadSuccess = true
            } catch {
                guard senderPrefMutationSeq[item.norm] == item.seq else { continue }
                upsertLocalSenderPreference(item.previous, forNormalizedAddress: item.norm)
                applyLocalVipFlag(senderNorm: item.norm, isVip: item.previous?.isVip == true)
                showError(error.localizedDescription)
            }
        }

        if hadSuccess {
            await refreshCounts()
            if selection == .smart(.unifiedInbox) && inboxTriageFilter != .all {
                await loadMessages()
            }
        }
    }
}
