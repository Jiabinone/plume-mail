import AppKit
import PlumeModels
import PlumeAppCore
import PlumeTriageKit
import SwiftUI

package struct TempMailAliasListView: View {
    @Bindable package var store: AppStore
    @Environment(\.plumePalette) private var palette
    @Environment(\.tempMailFilterScope) private var scope
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.accessibilityReduceTransparency) private var reduceTransparency

    @State private var note: String = ""
    @State private var ttlMinutes: Int = 60
    @State private var isCreating: Bool = false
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
            let visibility = scope.wrappedValue.visibility(for: allAliases, nowTs: nowTs)
            let hiddenAliasId = visibility.selectedAlias(id: store.selectedTempAliasId) == nil
                ? store.selectedTempAliasId : nil

            VStack(spacing: 0) {
                creationHeader

                Rectangle()
                    .fill(palette.borderSubtle)
                    .frame(height: 1)

                if !visibility.hasAddresses {
                    TempMailEmptyState(
                        icon: "envelope.badge.shield.half.filled",
                        title: TempMailHubL10n.string("tempmail.hub.empty_addresses.title", localeCode: store.effectiveLocaleCode),
                        subtitle: TempMailHubL10n.string("tempmail.hub.empty_addresses.subtitle", localeCode: store.effectiveLocaleCode)
                    )
                } else {
                    TempMailSearchAndFilterBar(
                        query: Binding(
                            get: { scope.wrappedValue.query },
                            set: { updateScope(query: $0, filter: scope.wrappedValue.filter) }
                        ),
                        activeFilter: Binding(
                            get: { scope.wrappedValue.filter },
                            set: { updateScope(query: scope.wrappedValue.query, filter: $0) }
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
                                    let copyTitle = store.l("tempmail.copy_address")
                                    let deleteTitle = store.l("tempmail.delete_alias")
                                    Button(copyTitle) {
                                        store.copyTempAlias(alias.address)
                                    }
                                    .accessibilityLabel(TempAlias.actionLabel(copyTitle, address: alias.address))
                                    Button(deleteTitle, role: .destructive) {
                                        Task {
                                            await demoState.deleteAlias(
                                                alias.id,
                                                store: store,
                                                isDemo: isDemo,
                                                nowTs: nowTs
                                            )
                                        }
                                    }
                                    .accessibilityLabel(TempAlias.actionLabel(deleteTitle, address: alias.address))
                                }
                            }
                        }
                        .listStyle(.plain)
                        .scrollContentBackground(.hidden)
                        .background(palette.canvasList)
                        // 生命周期分组间的行集不同。保留外部选择，避免旧表在插入新分组行时重入代理。
                        .id(scope.wrappedValue.filter)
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
        let nextScope = TempMailFilterScope(query: query, filter: filter)
        scope.wrappedValue = nextScope
        let nowTs = Int64(Date.now.timeIntervalSince1970)
        let aliases = demoState.mergedAliases(realAliases: store.tempAliases, isDemo: isDemo, nowTs: nowTs)
        let visibility = nextScope.visibility(for: aliases, nowTs: nowTs)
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
            if scope.wrappedValue.filter == .expired || scope.wrappedValue.filter == .expiringSoon {
                scope.wrappedValue.filter = .all
            }
            if !scope.wrappedValue.query.isEmpty,
               TempMailHubOrganizer.filter([alias], query: scope.wrappedValue.query, filter: .all).isEmpty {
                scope.wrappedValue.query = ""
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

        if scope.wrappedValue.filter == .expired {
            PlumeMotion.perform(PlumeMotion.snappy, reduceMotion: reduceMotion) {
                scope.wrappedValue.filter = .all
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
                    accessibilityLabelText: TempAlias.actionLabel(
                        store.l("tempmail.copy_address"), address: alias.address
                    )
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
    @Environment(\.tempMailFilterScope) private var scope
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var copiedAddress: Bool = false
    @State private var copyAddressTask: Task<Void, Never>? = nil
    @State private var aiState = TempMailAiViewState()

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
            let visibility = scope.wrappedValue.visibility(for: merged, nowTs: nowTs)
            let content = TempMailEmptyContext(visibility: visibility, selectedAliasId: store.selectedTempAliasId) { alias in
                demoState.resolvedMessages(
                    realMessages: store.tempMessages,
                    for: alias,
                    isDemo: isDemo,
                    nowTs: nowTs
                )
            }

            switch content {
            case .noAliases:
                detailEmptyState(icon: "tray", title: "inbox", subtitle: "awaiting_mail")
            case .noMatches:
                detailEmptyState(icon: "tray", title: "inbox", subtitle: "show_matching")
            case .unselected:
                TempMailEmptyState(
                    icon: "envelope",
                    title: TempMailHubL10n.string("tempmail.hub.detail.select_alias", localeCode: store.effectiveLocaleCode),
                    subtitle: visibility.mailSummary(localeCode: store.effectiveLocaleCode)
                )
            case .noMessages(let alias):
                selectedInbox(alias, messages: [], nowTs: nowTs) {
                    detailEmptyState(icon: "tray", title: "no_messages", subtitle: "awaiting_mail")
                }
            case .messages(let alias, let messages):
                selectedInbox(alias, messages: messages, nowTs: nowTs) {
                    messageList(messages, alias: alias)
                }
            }
        }
        .background(palette.canvasDetail)
        .sheet(isPresented: $aiState.showShieldSheet) {
            if let sheetAlias = aiState.activeShieldAlias {
                TempMailAiShieldSheetView(
                    store: store,
                    alias: sheetAlias,
                    messages: aiState.activeShieldMessages,
                    aiState: aiState
                )
            }
        }
        .onChange(of: store.selectedTempAliasId) {
            copyAddressTask?.cancel()
            copiedAddress = false
        }
        .onDisappear { copyAddressTask?.cancel() }
    }

    private func detailEmptyState(icon: String, title: String, subtitle: String) -> some View {
        TempMailEmptyState(
            icon: icon,
            title: TempMailHubL10n.string("tempmail.hub.detail.\(title)", localeCode: store.effectiveLocaleCode),
            subtitle: TempMailHubL10n.string("tempmail.hub.detail.\(subtitle)", localeCode: store.effectiveLocaleCode)
        )
    }

    private func selectedInbox<Content: View>(
        _ alias: TempAlias, messages: [TempMessage], nowTs: Int64, @ViewBuilder content: () -> Content
    ) -> some View {
        VStack(spacing: 0) {
            aliasHeader(alias, nowTs: nowTs)
            aiShieldHeaderStrip(alias: alias, messages: messages, aiState: aiState)
            Rectangle()
                .fill(palette.borderSubtle)
                .frame(height: 1)
            content()
        }
    }

    private func messageList(_ messages: [TempMessage], alias: TempAlias) -> some View {
        let latestOtpMessage = TempMailHubOrganizer.latestOtpMessage(in: messages)
        let latestOtpCode = latestOtpMessage.flatMap(TempMailHubOrganizer.normalizedOtpCode(for:))
        return ScrollView {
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
                    TempMessageCard(msg: msg, alias: alias, store: store, aiState: aiState)
                }
            }
            .padding(PlumeMetrics.space5)
        }
        .background(palette.canvasDetail)
    }

    private func aliasHeader(_ alias: TempAlias, nowTs: Int64) -> some View {
        TempAliasHeader(
            alias: alias,
            nowTs: nowTs,
            localeCode: store.effectiveLocaleCode,
            copied: copiedAddress,
            onCopy: {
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
            },
            onDelete: {
                Task {
                    await demoState.deleteAlias(
                        alias.id,
                        store: store,
                        isDemo: isDemo,
                        nowTs: nowTs
                    )
                }
            }
        )
    }
}

private struct TempMessageCard: View {
    let msg: TempMessage
    let alias: TempAlias
    let store: AppStore
    @Bindable var aiState: TempMailAiViewState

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

                if !(aiState.expandedMessageIds.contains(msg.id) && aiState.decodeResults[msg.id] != nil) {
                    Text(msg.textBody)
                        .plumeFont(PlumeTypography.body)
                        .foregroundStyle(palette.inkPrimary)
                        .textSelection(.enabled)
                        .frame(maxWidth: .infinity, alignment: .leading)
                }

                TempMailAiDecoderDrawerView(
                    message: msg,
                    alias: alias,
                    store: store,
                    aiState: aiState
                )
                .padding(.top, 2)
            }
        }
        .onDisappear { otpResetTask?.cancel() }
    }
}
