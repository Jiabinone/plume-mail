import AppKit
import PlumeModels
import PlumeAppCore
import PlumeProductivityKit
import SwiftUI

package struct SenderDossierPopover: View {
    @Bindable package var store: AppStore
    package let senderAddr: String
    package let fallbackName: String
    package let accountId: String?
    package let onDismiss: () -> Void

    @Environment(\.plumePalette) private var palette
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.openSettings) private var openSettings

    @State private var profile: SenderProfile? = nil
    @State private var isLoading: Bool = true
    @State private var copiedEmail: Bool = false
    @State private var hoveredRecentId: String? = nil
    @State private var persistedNote: String = ""
    @State private var knownContacts: [ContactSuggestion] = []
    @State private var notesStore: SenderNotesStore? = nil
    @State private var strategyAdoptionVersion: Int = 0

    private var isDemoActive: Bool {
        store.isDemoMode || store.launchDemoMode
    }

    private var normalizedAddr: String {
        senderAddr.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
    }

    private var displayName: String {
        let fromProfile = profile?.senderName?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        if !fromProfile.isEmpty { return fromProfile }
        let trimmedFallback = fallbackName.trimmingCharacters(in: .whitespacesAndNewlines)
        return trimmedFallback.isEmpty ? senderAddr : trimmedFallback
    }

    private var isVip: Bool {
        if let pref = store.senderPreference(for: normalizedAddr) {
            return pref.isVip == true
        }
        return profile?.isVip ?? false
    }

    private var isTrustedRemote: Bool {
        store.trustedSenders.contains(where: {
            $0.trimmingCharacters(in: .whitespacesAndNewlines).lowercased() == normalizedAddr
        })
    }

    private var relationshipInsights: SenderRelationshipInsights {
        var combinedMessages = store.messages
        if let recent = profile?.recentMessages {
            let existingIds = Set(combinedMessages.map(\.id))
            combinedMessages.append(contentsOf: recent.filter { !existingIds.contains($0.id) })
        }
        return SenderRelationshipEngine.analyze(
            senderAddr: senderAddr,
            profile: profile,
            knownContacts: knownContacts,
            loadedMessages: combinedMessages
        )
    }

    private var aggregatedSenderMessages: [MessageSummary] {
        SenderAiRelationshipEngine.collectSenderMessages(
            senderAddr: senderAddr,
            profile: profile,
            loadedMessages: store.messages
        )
    }

    private var anchorMessageId: String? {
        if let selected = store.selectedDetail {
            let fromNorm = SenderRelationshipEngine.normalizeEmail(selected.summary.from.address)
            let toMatch = selected.summary.to.contains {
                SenderRelationshipEngine.normalizeEmail($0.address) == normalizedAddr
            }
            if fromNorm == normalizedAddr || toMatch {
                return selected.summary.id
            }
        }
        return aggregatedSenderMessages.first?.id
    }


    package init(
        store: AppStore,
        senderAddr: String,
        fallbackName: String,
        accountId: String?,
        onDismiss: @escaping () -> Void
    ) {
        self.store = store
        self.senderAddr = senderAddr
        self.fallbackName = fallbackName
        self.accountId = accountId
        self.onDismiss = onDismiss
    }
    package var body: some View {
        ViewThatFits(in: .vertical) {
            popoverContent
            ScrollView(.vertical, showsIndicators: true) {
                popoverContent
            }
            .frame(height: 560)
        }
        .frame(width: 360)
        .background(palette.surfaceCard)
        .presentationBackground(palette.surfaceCard)
        .task(id: normalizedAddr) {
            loadLocalIntel()
            await loadProfile()
        }
    }

    private var popoverContent: some View {
        VStack(alignment: .leading, spacing: PlumeMetrics.space3) {
            headerSection

            metricsStrip

            actionGrid

            Rectangle()
                .fill(palette.borderSubtle)
                .frame(height: 1)

            SenderDossierIntelSectionView(
                senderAddr: senderAddr,
                displayName: displayName,
                isVip: isVip,
                profile: profile,
                insights: relationshipInsights,
                persistedNote: persistedNote,
                localeCode: store.effectiveLocaleCode,
                onFilterDomain: { domain in
                    onDismiss()
                    store.filterMessagesBySender("@\(domain)")
                },
                onSelectColleague: { colleagueEmail in
                    onDismiss()
                    store.filterMessagesBySender(colleagueEmail)
                },
                onSaveNote: { newNote in
                    savePrivateNote(newNote)
                }
            )

            SenderAiBriefCardView(
                store: store,
                senderAddr: senderAddr,
                displayName: displayName,
                isVip: isVip,
                senderMessages: aggregatedSenderMessages,
                anchorMessageId: anchorMessageId,
                privateNote: persistedNote,
                onDismissPopover: onDismiss,
                onStrategyAdopted: {
                    strategyAdoptionVersion += 1
                }
            )

            SenderLanguageStrategyCardView(
                store: store,
                senderAddr: senderAddr,
                adoptionVersion: strategyAdoptionVersion
            )

            SenderSignatureCardView(
                store: store,
                senderAddr: senderAddr,
                fallbackName: displayName
            )

            Rectangle()
                .fill(palette.borderSubtle)
                .frame(height: 1)

            recentMessagesSection
        }
        .padding(PlumeMetrics.space4)
    }

    // MARK: - Header

    private var headerSection: some View {
        HStack(alignment: .center, spacing: PlumeMetrics.space3) {
            PlumeAvatarBadge(
                name: displayName,
                color: deterministicAvatarColor(for: senderAddr),
                size: 36,
                shape: .circle
            )

            VStack(alignment: .leading, spacing: 2.5) {
                HStack(alignment: .center, spacing: 6) {
                    Text(displayName)
                        .plumeFont(PlumeTypography.cardTitle)
                        .foregroundStyle(palette.inkPrimary)
                        .lineLimit(1)

                    if isVip {
                        HStack(spacing: 3) {
                            Image(systemName: "crown.fill")
                                .font(.system(size: 8.5, weight: .semibold))
                            Text(store.l("vip.badge.short"))
                                .font(.system(size: 9.5, weight: .semibold))
                        }
                        .foregroundStyle(palette.accentStar)
                        .padding(.horizontal, 6)
                        .padding(.vertical, 1.5)
                        .background(
                            Capsule().fill(palette.accentStarSoft)
                        )
                        .overlay(
                            Capsule().strokeBorder(
                                palette.accentStar.opacity(palette.isDark ? 0.36 : 0.28),
                                lineWidth: 0.75
                            )
                        )
                    }
                }

                Button {
                    copySenderEmail()
                } label: {
                    HStack(spacing: 4) {
                        Text(senderAddr)
                            .plumeFont(PlumeTypography.caption)
                            .foregroundStyle(copiedEmail ? palette.accentSuccess : palette.inkTertiary)
                            .lineLimit(1)
                            .truncationMode(.middle)

                        Image(systemName: copiedEmail ? "checkmark" : "doc.on.doc")
                            .font(.system(size: 9.5, weight: .medium))
                            .foregroundStyle(copiedEmail ? palette.accentSuccess : palette.inkTertiary.opacity(0.85))
                    }
                }
                .buttonStyle(.plain)
                .focusEffectDisabled()
            }

            Spacer(minLength: 0)
        }
    }

    // MARK: - Metrics Strip

    private var metricsStrip: some View {
        HStack(spacing: PlumeMetrics.space2) {
            metricTile(
                value: profile?.totalMessages ?? 0,
                label: store.l("dossier.metric.messages"),
                highlight: false
            )
            metricTile(
                value: profile?.unreadMessages ?? 0,
                label: store.l("dossier.metric.unread"),
                highlight: (profile?.unreadMessages ?? 0) > 0
            )
            metricTile(
                value: profile?.attachmentCount ?? 0,
                label: store.l("dossier.metric.attachments"),
                highlight: false
            )
        }
    }

    private func metricTile(value: UInt64, label: String, highlight: Bool) -> some View {
        let shape = PlumeMetrics.roundedShape(PlumeMetrics.radiusSm)
        return VStack(spacing: 2) {
            Text("\(value)")
                .font(.system(size: 15, weight: .semibold, design: .rounded))
                .monospacedDigit()
                .foregroundStyle(highlight ? palette.accentPrimary : palette.inkPrimary)
            Text(label)
                .plumeFont(PlumeTypography.timestamp)
                .foregroundStyle(palette.inkTertiary)
                .lineLimit(1)
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 7)
        .background(shape.fill(palette.surfaceSubtle))
        .overlay(shape.strokeBorder(palette.borderSubtle, lineWidth: 1))
    }

    // MARK: - Action Pills (2×2 Grid)

    private var actionGrid: some View {
        let columns = [
            GridItem(.flexible(), spacing: 6),
            GridItem(.flexible(), spacing: 6),
        ]
        return LazyVGrid(columns: columns, spacing: 6) {
            actionPill(
                icon: isVip ? "crown.fill" : "crown",
                title: store.l(isVip ? "vip.action.remove" : "vip.action.add"),
                tint: isVip ? palette.accentStar : nil,
                softBg: isVip ? palette.accentStarSoft : nil
            ) {
                Task {
                    await store.toggleSenderVip(senderAddr: senderAddr, displayName: displayName)
                    await loadProfile()
                }
            }

            actionPill(
                icon: isTrustedRemote ? "photo.badge.checkmark" : "photo",
                title: store.l(isTrustedRemote ? "dossier.action.images_trusted" : "dossier.action.trust_images"),
                tint: isTrustedRemote ? palette.accentSuccess : nil,
                softBg: isTrustedRemote ? palette.accentSuccessSoft : nil
            ) {
                let targetTrusted = !isTrustedRemote
                Task {
                    if targetTrusted {
                        await store.trustSenderAndReload(senderAddr)
                    } else {
                        await store.untrustSender(senderAddr)
                    }
                    await loadProfile()
                }
            }

            actionPill(
                icon: "line.3.horizontal.decrease.circle",
                title: store.l("dossier.action.filter_sender"),
                tint: nil,
                softBg: nil
            ) {
                onDismiss()
                store.filterMessagesBySender(senderAddr)
            }

            actionPill(
                icon: "slider.horizontal.3",
                title: store.l("dossier.action.create_rule"),
                tint: nil,
                softBg: nil
            ) {
                onDismiss()
                store.openRuleCreatorForSender(
                    address: senderAddr,
                    name: displayName,
                    accountId: accountId
                )
                openSettings()
            }
        }
    }

    private func actionPill(
        icon: String,
        title: String,
        tint: Color?,
        softBg: Color?,
        action: @escaping () -> Void
    ) -> some View {
        let shape = PlumeMetrics.roundedShape(PlumeMetrics.radiusSm)
        return Button(action: action) {
            HStack(spacing: 5) {
                Image(systemName: icon)
                    .font(.system(size: 11, weight: .medium))
                    .foregroundStyle(tint ?? palette.inkSecondary)
                Text(title)
                    .plumeFont(PlumeTypography.caption)
                    .fontWeight(.medium)
                    .foregroundStyle(tint ?? palette.inkPrimary)
                    .lineLimit(1)
                    .truncationMode(.tail)
                Spacer(minLength: 0)
            }
            .padding(.horizontal, 8)
            .padding(.vertical, 6)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(shape.fill(softBg ?? palette.surfaceSubtle))
            .overlay(
                shape.strokeBorder(
                    tint?.opacity(palette.isDark ? 0.36 : 0.28) ?? palette.borderSubtle,
                    lineWidth: 1
                )
            )
            .contentShape(shape)
        }
        .buttonStyle(PlumePressButtonStyle(pressedScale: 0.97))
        .focusEffectDisabled()
        .help(title)
    }

    // MARK: - Recent Messages

    private var recentMessagesSection: some View {
        VStack(alignment: .leading, spacing: PlumeMetrics.space2 - 2) {
            Text(store.l("dossier.recent.title"))
                .plumeFont(PlumeTypography.caption)
                .fontWeight(.semibold)
                .foregroundStyle(palette.inkTertiary)

            if isLoading && profile == nil {
                HStack(spacing: PlumeMetrics.space2) {
                    ProgressView()
                        .controlSize(.small)
                    Text(store.l("dossier.loading"))
                        .plumeFont(PlumeTypography.caption)
                        .foregroundStyle(palette.inkSecondary)
                }
                .padding(.vertical, PlumeMetrics.space2)
            } else if let recent = profile?.recentMessages, !recent.isEmpty {
                VStack(spacing: 2) {
                    ForEach(recent.prefix(5)) { msg in
                        recentMessageRow(msg)
                    }
                }
            } else {
                Text(store.l("dossier.recent.empty"))
                    .plumeFont(PlumeTypography.caption)
                    .foregroundStyle(palette.inkTertiary)
                    .padding(.vertical, PlumeMetrics.space1)
            }
        }
    }

    private func recentMessageRow(_ msg: MessageSummary) -> some View {
        let isHovered = hoveredRecentId == msg.id
        let trimmedSubject = msg.subject.trimmingCharacters(in: .whitespacesAndNewlines)
        let subjectText = trimmedSubject.isEmpty ? store.l("common.no_subject") : trimmedSubject
        let snippetText = msg.snippet.trimmingCharacters(in: .whitespacesAndNewlines)
        let rowShape = PlumeMetrics.roundedShape(PlumeMetrics.radiusXs + 2)

        return Button {
            onDismiss()
            Task { await store.openMessageById(msg.id) }
        } label: {
            VStack(alignment: .leading, spacing: 2) {
                HStack(alignment: .center, spacing: 5) {
                    if !msg.isRead {
                        Circle()
                            .fill(palette.accentPrimary)
                            .frame(width: 5.5, height: 5.5)
                    }

                    Text(subjectText)
                        .plumeFont(PlumeTypography.caption)
                        .fontWeight(msg.isRead ? .medium : .semibold)
                        .foregroundStyle(palette.inkPrimary)
                        .lineLimit(1)

                    Spacer(minLength: PlumeMetrics.space2)

                    Text(relativeTimeString(for: msg.date, localeCode: store.effectiveLocaleCode))
                        .plumeFont(PlumeTypography.timestamp)
                        .monospacedDigit()
                        .foregroundStyle(palette.inkTertiary)
                        .fixedSize()
                }

                if !snippetText.isEmpty {
                    Text(snippetText)
                        .plumeFont(PlumeTypography.timestamp)
                        .foregroundStyle(palette.inkTertiary)
                        .lineLimit(1)
                }
            }
            .padding(.horizontal, 8)
            .padding(.vertical, 5.5)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(rowShape.fill(isHovered ? palette.surfaceHover : Color.clear))
            .contentShape(rowShape)
        }
        .buttonStyle(.plain)
        .focusEffectDisabled()
        .onHover { hovering in
            PlumeMotion.perform(PlumeMotion.hover, reduceMotion: reduceMotion) {
                hoveredRecentId = hovering ? msg.id : (hoveredRecentId == msg.id ? nil : hoveredRecentId)
            }
        }
    }

    // MARK: - Actions

    private func loadLocalIntel() {
        let demo = isDemoActive
        let contactStore = ContactAutocompleteStore(
            storageURL: ContactAutocompleteStore.defaultStorageURL(isDemoMode: demo)
        )
        _ = contactStore.seedDemoContactsIfEmpty(isDemoMode: demo)
        knownContacts = contactStore.allContacts()

        let activeNotesStore = notesStore ?? SenderNotesStore(
            storageURL: SenderNotesStore.defaultStorageURL(isDemoMode: demo)
        )
        _ = activeNotesStore.seedDemoNotesIfEmpty(
            isDemoMode: demo,
            localeCode: store.effectiveLocaleCode
        )
        notesStore = activeNotesStore
        persistedNote = activeNotesStore.note(for: senderAddr)
        SenderLanguageProfileStore.shared.configureDemoModeIfNeeded(
            isDemo: demo,
            localeCode: store.effectiveLocaleCode
        )
    }

    private func savePrivateNote(_ text: String) {
        let demo = isDemoActive
        let activeNotesStore = notesStore ?? SenderNotesStore(
            storageURL: SenderNotesStore.defaultStorageURL(isDemoMode: demo)
        )
        activeNotesStore.saveNote(text, for: senderAddr)
        notesStore = activeNotesStore
        persistedNote = activeNotesStore.note(for: senderAddr)
        SenderLanguageProfileStore.shared.configureDemoModeIfNeeded(
            isDemo: demo,
            localeCode: store.effectiveLocaleCode
        )
    }

    private func loadProfile() async {
        isLoading = true
        defer { isLoading = false }
        if let loaded = try? await store.fetchSenderProfile(senderAddr: senderAddr, recentLimit: 5) {
            profile = loaded
        }
    }

    private func copySenderEmail() {
        NSPasteboard.general.clearContents()
        NSPasteboard.general.setString(senderAddr, forType: .string)
        copiedEmail = true
        Task { @MainActor in
            try? await Task.sleep(for: .seconds(1.5))
            copiedEmail = false
        }
    }
}
