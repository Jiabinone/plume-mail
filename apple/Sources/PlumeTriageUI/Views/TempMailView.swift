import AppKit
import PlumeModels
import PlumeAppCore
import PlumeTriageKit
import SwiftUI

package struct TempMailAliasListView: View {
    @Bindable package var store: AppStore
    @Environment(\.plumePalette) private var palette
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.accessibilityReduceTransparency) private var reduceTransparency

    @State private var note: String = ""
    @State private var ttlMinutes: Int = 60
    @State private var isCreating: Bool = false
    @State private var searchQuery: String = ""
    @State private var lifecycleFilter: TempAliasFilter = .all
    @State private var autoCopyOnCreate: Bool = true
    @State private var preferencesStore: TempMailHubPreferencesStore? = nil
    @State private var copiedCreatedAddress: String? = nil
    @State private var copiedCreatedTask: Task<Void, Never>? = nil
    @State private var isPurgingExpired: Bool = false
    @State private var selectionTask: Task<Void, Never>? = nil
    private let demoState = TempMailDemoShowcaseState.shared

    private var isDemo: Bool {
        store.isDemoMode || store.launchDemoMode
    }


    package init(
        store: AppStore
    ) {
        self.store = store
    }
    package var body: some View {
        TimelineView(.periodic(from: .now, by: 30)) { context in
            let nowTs = Int64(context.date.timeIntervalSince1970)
            let allAliases = demoState.mergedAliases(
                realAliases: store.tempAliases,
                isDemo: isDemo,
                nowTs: nowTs
            )
            let visibility = TempAliasVisibility(
                aliases: allAliases,
                query: searchQuery,
                filter: lifecycleFilter,
                nowTs: nowTs
            )
            let hiddenAliasId = visibility.selectedAlias(id: store.selectedTempAliasId) == nil
                ? store.selectedTempAliasId : nil

            VStack(spacing: 0) {
                creationHeader

                Rectangle()
                    .fill(palette.borderSubtle)
                    .frame(height: 1)

                if allAliases.isEmpty {
                    TempMailEmptyState(
                        icon: "envelope.badge.shield.half.filled",
                        title: store.l("tempmail.empty_detail.title"),
                        subtitle: store.l("tempmail.empty_detail.description")
                    )
                } else {
                    TempMailSearchAndFilterBar(
                        query: Binding(
                            get: { searchQuery },
                            set: { updateScope(query: $0, filter: lifecycleFilter) }
                        ),
                        activeFilter: Binding(
                            get: { lifecycleFilter },
                            set: { updateScope(query: searchQuery, filter: $0) }
                        ),
                        counts: visibility.counts,
                        purgeableCount: TempMailHubOrganizer.counts(for: allAliases, nowTs: nowTs).expired,
                        localeCode: store.effectiveLocaleCode,
                        isPurgingExpired: isPurgingExpired
                    ) {
                        Task { await purgeExpiredAliases(in: allAliases, nowTs: nowTs) }
                    }

                    Rectangle()
                        .fill(palette.borderSubtle)
                        .frame(height: 1)

                    if visibility.aliases.isEmpty {
                        TempMailEmptyState(
                            icon: "line.3.horizontal.decrease.circle",
                            title: TempMailHubL10n.string(
                                "tempmail.hub.empty_filtered.title",
                                localeCode: store.effectiveLocaleCode
                            ),
                            subtitle: TempMailHubL10n.string(
                                "tempmail.hub.empty_filtered.subtitle",
                                localeCode: store.effectiveLocaleCode
                            ),
                            actionTitle: TempMailHubL10n.string(
                                "tempmail.hub.empty_filtered.reset",
                                localeCode: store.effectiveLocaleCode
                            )
                        ) {
                            PlumeMotion.perform(PlumeMotion.snappy, reduceMotion: reduceMotion) {
                                updateScope(query: "", filter: .all)
                            }
                        }
                    } else {
                        List(selection: Binding(
                            get: { visibility.selectedAlias(id: store.selectedTempAliasId)?.id },
                            set: { id in
                                if id == nil || visibility.selectedAlias(id: id) != nil {
                                    changeSelection(to: id)
                                }
                            }
                        )) {
                            ForEach(visibility.aliases) { alias in
                                TempAliasRowView(
                                    alias: alias,
                                    isSelected: store.selectedTempAliasId == alias.id,
                                    nowTs: nowTs,
                                    store: store
                                )
                                .tag(alias.id)
                                .listRowInsets(EdgeInsets(top: 3, leading: 8, bottom: 3, trailing: 8))
                                .listRowSeparator(.hidden)
                                .listRowBackground(palette.canvasList)
                                .contextMenu {
                                    Button(store.l("tempmail.copy_address")) {
                                        store.copyTempAlias(alias.address)
                                    }
                                    Button(store.l("tempmail.delete_alias"), role: .destructive) {
                                        Task {
                                            await demoState.deleteAlias(
                                                alias.id,
                                                store: store,
                                                isDemo: isDemo,
                                                nowTs: nowTs
                                            )
                                        }
                                    }
                                }
                            }
                        }
                        .listStyle(.plain)
                        .scrollContentBackground(.hidden)
                        .background(palette.canvasList)
                        // 生命周期分组间的行集不同。保留外部选择，避免旧表在插入新分组行时重入代理。
                        .id(lifecycleFilter)
                        .transition(.identity)
                    }
                }
            }
            // 列表为空时也要解除选择，避免回到「全部」时恢复旧详情。
            .onChange(of: hiddenAliasId, initial: true) { _, hiddenId in
                if let hiddenId, store.selectedTempAliasId == hiddenId {
                    changeSelection(to: nil)
                }
            }
        }
        .background(palette.canvasList)
        .navigationTitle(SmartFolder.tempMail.localizedTitle(localeCode: store.effectiveLocaleCode))
        .onAppear { syncPreferencesStore() }
        .onChange(of: isDemo) { _, _ in syncPreferencesStore() }
        .onDisappear {
            copiedCreatedTask?.cancel()
            selectionTask?.cancel()
        }
    }

    private func updateScope(query: String, filter: TempAliasFilter) {
        searchQuery = query
        lifecycleFilter = filter
        let nowTs = Int64(Date.now.timeIntervalSince1970)
        let visibility = TempAliasVisibility(
            aliases: demoState.mergedAliases(realAliases: store.tempAliases, isDemo: isDemo, nowTs: nowTs),
            query: query,
            filter: filter,
            nowTs: nowTs
        )
        if visibility.selectedAlias(id: store.selectedTempAliasId) == nil {
            changeSelection(to: nil)
        }
    }

    private func changeSelection(to id: String?) {
        guard store.selectedTempAliasId != id else { return }
        selectionTask?.cancel()
        store.selectedTempAliasId = id
        store.tempMessages = []
        if let id {
            selectionTask = Task { await store.selectTempAlias(id) }
        }
    }

    private var creationHeader: some View {
        TempAliasCreationBar(
            note: $note,
            ttlMinutes: $ttlMinutes,
            autoCopyOnCreate: $autoCopyOnCreate,
            isCreating: isCreating,
            copiedAddress: copiedCreatedAddress,
            localeCode: store.effectiveLocaleCode,
            notePlaceholder: store.l("tempmail.note_placeholder"),
            expiresLabel: store.l("tempmail.expires"),
            ttl15Label: store.l("tempmail.ttl_15m"),
            ttl1hLabel: store.l("tempmail.ttl_1h"),
            ttl24hLabel: store.l("tempmail.ttl_24h"),
            generateLabel: store.l("tempmail.generate"),
            creatingLabel: store.l("tempmail.creating"),
            onAutoCopyChanged: { preferencesStore?.autoCopyOnCreate = $0 },
            onCreate: { Task { await createAlias() } }
        )
    }

    private func syncPreferencesStore() {
        let pref = TempMailHubPreferencesStore(demoMode: isDemo)
        preferencesStore = pref
        autoCopyOnCreate = pref.autoCopyOnCreate
    }

    private func createAlias() async {
        guard !isCreating else { return }
        isCreating = true
        defer { isCreating = false }

        let trimmedNote = note.trimmingCharacters(in: .whitespacesAndNewlines)
        let ttlSecs = UInt64(max(1, ttlMinutes)) * 60
        do {
            let alias = try await store.client.createTempAlias(
                note: trimmedNote.isEmpty ? nil : trimmedNote,
                ttlSecs: ttlSecs
            )
            store.tempAliases.insert(alias, at: 0)
            store.selectedTempAliasId = alias.id
            store.tempMessages = []
            note = ""
            if lifecycleFilter == .expired || lifecycleFilter == .expiringSoon {
                lifecycleFilter = .all
            }
            if !searchQuery.isEmpty,
               TempMailHubOrganizer.filter([alias], query: searchQuery, filter: .all).isEmpty {
                searchQuery = ""
            }
            if autoCopyOnCreate {
                store.copyTempAlias(alias.address)
                triggerCopiedCreatedAddress(alias.address)
            }
            await store.refreshCounts()
        } catch {
            store.showError(error.localizedDescription)
        }
    }

    private func triggerCopiedCreatedAddress(_ address: String) {
        copiedCreatedTask?.cancel()
        PlumeMotion.perform(PlumeMotion.snappy, reduceMotion: reduceMotion) {
            copiedCreatedAddress = address
        }
        copiedCreatedTask = Task {
            try? await Task.sleep(for: .milliseconds(2200))
            guard !Task.isCancelled else { return }
            PlumeMotion.perform(PlumeMotion.snappy, reduceMotion: reduceMotion) {
                copiedCreatedAddress = nil
            }
        }
    }

    private func purgeExpiredAliases(in aliases: [TempAlias], nowTs: Int64) async {
        let expired = TempMailHubOrganizer.expiredAliases(in: aliases, nowTs: nowTs)
        guard !expired.isEmpty, !isPurgingExpired else { return }
        isPurgingExpired = true
        defer { isPurgingExpired = false }

        var purgedIds: Set<String> = []
        for alias in expired {
            if demoState.isSyntheticDemoAlias(alias.id) {
                demoState.dismissedDemoAliasIds.insert(alias.id)
                purgedIds.insert(alias.id)
            } else {
                do {
                    try await store.client.deleteTempAlias(id: alias.id)
                    store.tempAliases.removeAll { $0.id == alias.id }
                    purgedIds.insert(alias.id)
                } catch {
                    store.showError(error.localizedDescription)
                }
            }
        }

        guard !purgedIds.isEmpty else { return }

        if let currentId = store.selectedTempAliasId, purgedIds.contains(currentId) {
            let remaining = demoState.mergedAliases(
                realAliases: store.tempAliases,
                isDemo: isDemo,
                nowTs: nowTs
            )
            store.selectedTempAliasId = remaining.first?.id
            store.tempMessages = []
            if let nextId = store.selectedTempAliasId {
                await store.selectTempAlias(nextId)
            }
        }

        if lifecycleFilter == .expired {
            PlumeMotion.perform(PlumeMotion.snappy, reduceMotion: reduceMotion) {
                lifecycleFilter = .all
            }
        }

        let toast = purgedIds.count == 1
            ? TempMailHubL10n.string("tempmail.hub.purge_expired.toast_one", localeCode: store.effectiveLocaleCode)
            : TempMailHubL10n.format(
                "tempmail.hub.purge_expired.toast",
                localeCode: store.effectiveLocaleCode,
                Int64(purgedIds.count)
            )
        store.showActionToast(toast)
        await store.refreshCounts()
    }
}

private struct TempAliasRowView: View {
    let alias: TempAlias
    let isSelected: Bool
    let nowTs: Int64
    let store: AppStore

    @Environment(\.plumePalette) private var palette
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var isHovered: Bool = false
    @State private var copied: Bool = false
    @State private var copyResetTask: Task<Void, Never>? = nil

    var body: some View {
        let shape = PlumeMetrics.roundedShape(PlumeMetrics.radiusMd)
        VStack(alignment: .leading, spacing: 5) {
            HStack(spacing: PlumeMetrics.space2) {
                Text(alias.address)
                    .font(.system(size: 12.5, weight: .medium, design: .monospaced))
                    .foregroundStyle(palette.inkPrimary)
                    .lineLimit(1)
                    .truncationMode(.middle)
                    .help(alias.address)

                Spacer(minLength: 4)

                PlumeIconButton(
                    systemImage: copied ? "checkmark" : "doc.on.doc",
                    isActive: copied,
                    activeTint: palette.accentSuccess,
                    size: 22,
                    iconSize: 11,
                    helpText: copied ? store.l("action.copied") : store.l("tempmail.copy_address"),
                    accessibilityLabelText: store.l("tempmail.copy_address")
                ) {
                    store.copyTempAlias(alias.address)
                    triggerCopiedFeedback()
                }
            }

            HStack(spacing: 6) {
                if let n = alias.note, !n.isEmpty {
                    Text(n)
                        .plumeFont(PlumeTypography.caption)
                        .foregroundStyle(palette.inkSecondary)
                        .lineLimit(1)
                }
                TempMailLiveExpiryBadge(
                    expiresAtTs: alias.expiresAtTs,
                    nowTs: nowTs,
                    localeCode: store.effectiveLocaleCode
                )
                Spacer(minLength: 4)
                Label {
                    Text(String(alias.messageCount))
                        .monospacedDigit()
                } icon: {
                    Image(systemName: "envelope")
                }
                .plumeFont(PlumeTypography.timestamp)
                .foregroundStyle(palette.inkSecondary)
                .fixedSize()
                .accessibilityLabel(store.lf("tempmail.msg_count", Int64(alias.messageCount)))
            }
        }
        .padding(.horizontal, PlumeMetrics.space3)
        .padding(.vertical, PlumeMetrics.space2 + 1)
        .background(
            shape.fill(
                isSelected
                    ? palette.surfaceSelection
                    : (isHovered ? palette.surfaceHover : Color.clear)
            )
        )
        .overlay(
            shape.strokeBorder(
                isSelected ? palette.surfaceSelectionBorder : Color.clear,
                lineWidth: 1
            )
        )
        .contentShape(shape)
        .animation(PlumeMotion.adaptive(PlumeMotion.hover, reduceMotion: reduceMotion), value: isHovered)
        .onHover { isHovered = $0 }
        .onDisappear { copyResetTask?.cancel() }
    }

    private func triggerCopiedFeedback() {
        copyResetTask?.cancel()
        PlumeMotion.perform(PlumeMotion.snappy, reduceMotion: reduceMotion) {
            copied = true
        }
        copyResetTask = Task {
            try? await Task.sleep(for: .milliseconds(1400))
            guard !Task.isCancelled else { return }
            PlumeMotion.perform(PlumeMotion.snappy, reduceMotion: reduceMotion) {
                copied = false
            }
        }
    }
}

package struct TempMailMessagesDetailView: View {
    @Bindable package var store: AppStore
    @Environment(\.plumePalette) private var palette
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var copiedAddress: Bool = false
    @State private var copyAddressTask: Task<Void, Never>? = nil

    private let demoState = TempMailDemoShowcaseState.shared

    private var isDemo: Bool {
        store.isDemoMode || store.launchDemoMode
    }


    package init(
        store: AppStore
    ) {
        self.store = store
    }
    package var body: some View {
        TimelineView(.periodic(from: .now, by: 30)) { context in
            let nowTs = Int64(context.date.timeIntervalSince1970)
            let merged = demoState.mergedAliases(
                realAliases: store.tempAliases,
                isDemo: isDemo,
                nowTs: nowTs
            )
            let selectedAlias = store.selectedTempAliasId.flatMap { id in
                merged.first(where: { $0.id == id })
            }

            Group {
                if let alias = selectedAlias {
                    let messages = demoState.resolvedMessages(
                        realMessages: store.tempMessages,
                        for: alias,
                        isDemo: isDemo,
                        nowTs: nowTs
                    )
                    let latestOtpMessage = TempMailHubOrganizer.latestOtpMessage(in: messages)
                    let latestOtpCode = latestOtpMessage.flatMap(TempMailHubOrganizer.normalizedOtpCode(for:))

                    VStack(spacing: 0) {
                        aliasHeader(alias, nowTs: nowTs)

                        Rectangle()
                            .fill(palette.borderSubtle)
                            .frame(height: 1)

                        if messages.isEmpty {
                            TempMailEmptyState(
                                icon: "tray",
                                title: store.l("tempmail.no_messages"),
                                subtitle: alias.address
                            )
                        } else {
                            ScrollView {
                                LazyVStack(spacing: PlumeMetrics.space3) {
                                    if let latestOtpMessage, let latestOtpCode {
                                        TempMailLatestOtpBanner(
                                            message: latestOtpMessage,
                                            code: latestOtpCode,
                                            localeCode: store.effectiveLocaleCode
                                        ) { code in
                                            store.copyOtp(code)
                                        }
                                    }

                                    ForEach(messages) { msg in
                                        TempMessageCard(msg: msg, store: store)
                                    }
                                }
                                .padding(PlumeMetrics.space5)
                            }
                            .background(palette.canvasDetail)
                        }
                    }
                } else {
                    TempMailEmptyState(
                        icon: "envelope.badge.shield.half.filled",
                        title: store.l("tempmail.empty_detail.title"),
                        subtitle: store.l("tempmail.empty_detail.description")
                    )
                }
            }
        }
        .background(palette.canvasDetail)
        .onChange(of: store.selectedTempAliasId) {
            copyAddressTask?.cancel()
            copiedAddress = false
        }
        .onDisappear { copyAddressTask?.cancel() }
    }

    private func aliasHeader(_ alias: TempAlias, nowTs: Int64) -> some View {
        HStack(spacing: PlumeMetrics.space3) {
            ZStack {
                PlumeMetrics.roundedShape(PlumeMetrics.radiusMd)
                    .fill(palette.accentAiSoft)
                Image(systemName: "envelope.badge.shield.half.filled")
                    .font(.system(size: 16, weight: .semibold))
                    .foregroundStyle(palette.accentAi)
            }
            .frame(width: 36, height: 36)
            .overlay(
                PlumeMetrics.roundedShape(PlumeMetrics.radiusMd)
                    .strokeBorder(palette.accentAi.opacity(palette.isDark ? 0.34 : 0.20), lineWidth: 1)
            )

            VStack(alignment: .leading, spacing: 4) {
                Text(alias.address)
                    .font(.system(size: 15, weight: .semibold, design: .monospaced))
                    .foregroundStyle(palette.inkPrimary)
                    .textSelection(.enabled)
                    .lineLimit(1)
                    .truncationMode(.middle)
                    .help(alias.address)

                HStack(spacing: PlumeMetrics.space2) {
                    if let n = alias.note, !n.isEmpty {
                        Text(n)
                            .plumeFont(PlumeTypography.caption)
                            .foregroundStyle(palette.inkSecondary)
                    }
                    TempMailLiveExpiryBadge(
                        expiresAtTs: alias.expiresAtTs,
                        nowTs: nowTs,
                        localeCode: store.effectiveLocaleCode
                    )
                }
            }

            Spacer(minLength: PlumeMetrics.space2)

            Button {
                store.copyTempAlias(alias.address)
                copyAddressTask?.cancel()
                PlumeMotion.perform(PlumeMotion.snappy, reduceMotion: reduceMotion) {
                    copiedAddress = true
                }
                copyAddressTask = Task {
                    try? await Task.sleep(for: .milliseconds(1500))
                    guard !Task.isCancelled else { return }
                    PlumeMotion.perform(PlumeMotion.snappy, reduceMotion: reduceMotion) {
                        copiedAddress = false
                    }
                }
            } label: {
                HStack(spacing: 5) {
                    Image(systemName: copiedAddress ? "checkmark" : "doc.on.doc")
                        .font(.system(size: 11.5, weight: .semibold))
                    Text(copiedAddress ? store.l("action.copied") : store.l("tempmail.copy_address"))
                        .plumeFont(PlumeTypography.caption)
                        .fontWeight(.medium)
                }
                .foregroundStyle(copiedAddress ? palette.accentSuccess : palette.inkPrimary)
                .padding(.horizontal, 10)
                .padding(.vertical, 6)
                .background(
                    PlumeMetrics.roundedShape(PlumeMetrics.radiusSm + 2)
                        .fill(copiedAddress ? palette.accentSuccessSoft : palette.surfaceSubtle)
                )
                .overlay(
                    PlumeMetrics.roundedShape(PlumeMetrics.radiusSm + 2)
                        .strokeBorder(
                            copiedAddress ? palette.accentSuccess.opacity(0.35) : palette.borderSubtle,
                            lineWidth: 1
                        )
                )
            }
            .buttonStyle(PlumePressButtonStyle())

            PlumeIconButton(
                systemImage: "trash",
                isDestructive: true,
                helpText: store.l("tempmail.delete_alias"),
                accessibilityLabelText: store.l("tempmail.delete_alias")
            ) {
                Task {
                    await demoState.deleteAlias(
                        alias.id,
                        store: store,
                        isDemo: isDemo,
                        nowTs: nowTs
                    )
                }
            }
        }
        .padding(.horizontal, PlumeMetrics.space5)
        .padding(.vertical, PlumeMetrics.space3 + 2)
        .background(palette.canvasDetail)
    }
}

private struct TempMessageCard: View {
    let msg: TempMessage
    let store: AppStore

    @Environment(\.plumePalette) private var palette
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var copiedOtp: Bool = false
    @State private var otpResetTask: Task<Void, Never>? = nil

    var body: some View {
        let normalizedOtp = TempMailHubOrganizer.normalizedOtpCode(for: msg)
        PlumeGlassCard(
            cornerRadius: PlumeMetrics.radiusMd,
            padding: EdgeInsets(
                top: PlumeMetrics.space4,
                leading: PlumeMetrics.space4,
                bottom: PlumeMetrics.space4,
                trailing: PlumeMetrics.space4
            ),
            elevation: .card,
            accentBarColor: normalizedOtp != nil ? palette.accentOtp : nil
        ) {
            VStack(alignment: .leading, spacing: PlumeMetrics.space2) {
                HStack(alignment: .top, spacing: PlumeMetrics.space2) {
                    Text(msg.subject)
                        .plumeFont(PlumeTypography.cardTitle)
                        .foregroundStyle(palette.inkPrimary)
                        .frame(maxWidth: .infinity, alignment: .leading)

                    if let otp = normalizedOtp {
                        Button {
                            store.copyOtp(otp)
                            otpResetTask?.cancel()
                            PlumeMotion.perform(PlumeMotion.snappy, reduceMotion: reduceMotion) {
                                copiedOtp = true
                            }
                            otpResetTask = Task {
                                try? await Task.sleep(for: .milliseconds(1500))
                                guard !Task.isCancelled else { return }
                                PlumeMotion.perform(PlumeMotion.snappy, reduceMotion: reduceMotion) {
                                    copiedOtp = false
                                }
                            }
                        } label: {
                            HStack(spacing: 4) {
                                Image(systemName: copiedOtp ? "checkmark.circle.fill" : "key.fill")
                                    .font(.system(size: 10.5, weight: .semibold))
                                Text(copiedOtp ? store.l("action.copied") : otp)
                                    .plumeFont(PlumeTypography.otpPill)
                            }
                            .foregroundStyle(copiedOtp ? palette.accentSuccess : palette.accentOtp)
                            .padding(.horizontal, 9)
                            .padding(.vertical, 4)
                            .background(
                                Capsule().fill(copiedOtp ? palette.accentSuccessSoft : palette.accentOtpSoft)
                            )
                            .overlay(
                                Capsule().strokeBorder(
                                    (copiedOtp ? palette.accentSuccess : palette.accentOtp)
                                        .opacity(palette.isDark ? 0.36 : 0.22),
                                    lineWidth: 1
                                )
                            )
                        }
                        .buttonStyle(PlumePressButtonStyle())
                    }
                }

                Text(store.lf("tempmail.from_prefix", msg.fromAddr))
                    .plumeFont(PlumeTypography.caption)
                    .foregroundStyle(palette.inkSecondary)

                Rectangle()
                    .fill(palette.borderSubtle)
                    .frame(height: 1)
                    .padding(.vertical, 2)

                Text(msg.textBody)
                    .plumeFont(PlumeTypography.body)
                    .foregroundStyle(palette.inkPrimary)
                    .textSelection(.enabled)
                    .frame(maxWidth: .infinity, alignment: .leading)
            }
        }
        .onDisappear { otpResetTask?.cancel() }
    }
}
