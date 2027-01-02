import AppKit
import PlumeModels
import PlumeAppCore
import PlumeProductivityKit
import SwiftUI
import UniformTypeIdentifiers

struct SignatureHarvesterSheetView: View {
    @Bindable var store: AppStore
    let contactStore: ContactAutocompleteStore
    let onContactsChanged: () -> Void
    var onDismissParent: (() -> Void)? = nil

    @Environment(\.dismiss) private var dismiss
    @Environment(\.openWindow) private var openWindow
    @Environment(\.plumePalette) var palette
    @Environment(\.accessibilityReduceMotion) var reduceMotion

    @State var harvesterStore: SignatureHarvesterStore
    @State var cards: [HarvestedContactCard] = []
    @State var bodiesByMessageId: [String: String] = [:]
    @State private var selectedFilter: SignatureHarvesterFilter = .all
    @State private var searchQuery: String = ""
    @State var selectedEmails: Set<String> = []
    @State private var isScanning: Bool = false
    @State private var scanProgress: Int = 0
    @State private var scanTotal: Int = 0
    @State private var scanTask: Task<Void, Never>? = nil
    @State private var copiedToken: String? = nil
    @State var feedbackMessage: String? = nil
    @State var feedbackIsError: Bool = false

    @State var showAiDrawer: Bool = true
    @State var isAiDrawerExpanded: Bool = true
    @State var showAiStudioSheet: Bool = false
    @State var selectedAiEmail: String? = nil
    @State var aiEnrichedProfiles: [String: SignatureAiEnrichedProfile] = [:]
    @State var aiAppliedEmails: Set<String> = []
    @State var aiPortfolioAudit = SignatureAiPortfolioAudit(
        totalCards: 0, multilingualCount: 0, enrichableCount: 0,
        seniorityCounts: [:], detectedLanguages: [], topPriorityEmails: [], summaryText: ""
    )
    @State var isAiBatchParsing: Bool = false
    @State var aiBatchProgress: Int = 0
    @State var aiBatchTotal: Int = 0
    @State var aiBatchTask: Task<Void, Never>? = nil

    var localeCode: String { store.effectiveLocaleCode }
    var isDemoActive: Bool { store.isDemoMode || store.launchDemoMode }

    init(
        store: AppStore,
        contactStore: ContactAutocompleteStore,
        onContactsChanged: @escaping () -> Void,
        onDismissParent: (() -> Void)? = nil
    ) {
        self.store = store
        self.contactStore = contactStore
        self.onContactsChanged = onContactsChanged
        self.onDismissParent = onDismissParent
        let demo = store.isDemoMode || store.launchDemoMode
        _harvesterStore = State(initialValue: SignatureHarvesterStore(isDemoMode: demo))
    }

    var summary: SignatureHarvesterSummary {
        SignatureHarvesterSummary.summarize(cards)
    }

    private var filteredCards: [HarvestedContactCard] {
        SignatureHarvesterEngine.filterCards(cards, filter: selectedFilter, query: searchQuery)
    }

    private var allFilteredSelected: Bool {
        !filteredCards.isEmpty && filteredCards.allSatisfy { selectedEmails.contains($0.email) }
    }

    var body: some View {
        VStack(spacing: 0) {
            headerBar
            Divider().overlay(palette.borderSubtle)
            kpiStrip
            if showAiDrawer {
                Divider().overlay(palette.borderSubtle)
                aiDrawerSection
            }
            Divider().overlay(palette.borderSubtle)
            controlsBar
            Divider().overlay(palette.borderSubtle)
            cardListBody
            if let feedbackMessage {
                Divider().overlay(palette.borderSubtle)
                feedbackBar(message: feedbackMessage, isError: feedbackIsError)
            }
            Divider().overlay(palette.borderSubtle)
            footerBar
        }
        .frame(width: 780, height: 560)
        .background(palette.canvasDetail)
        .task {
            seedInitialBodiesAndRefresh()
        }
        .onChange(of: isDemoActive) { _, demo in
            harvesterStore = SignatureHarvesterStore(isDemoMode: demo)
            selectedEmails.removeAll()
            aiEnrichedProfiles.removeAll()
            aiAppliedEmails.removeAll()
            seedInitialBodiesAndRefresh()
        }
        .onDisappear {
            scanTask?.cancel()
            scanTask = nil
            aiBatchTask?.cancel()
            aiBatchTask = nil
        }
        .sheet(isPresented: $showAiStudioSheet) {
            aiStudioSheetContent
        }
    }

    // MARK: - Header

    private var headerBar: some View {
        HStack(spacing: PlumeMetrics.space3) {
            ZStack {
                PlumeMetrics.roundedShape(PlumeMetrics.radiusSm + 1)
                    .fill(palette.accentPrimarySoft)
                PlumeMetrics.roundedShape(PlumeMetrics.radiusSm + 1)
                    .strokeBorder(palette.accentPrimary.opacity(palette.isDark ? 0.36 : 0.22), lineWidth: 1)
                Image(systemName: "person.text.rectangle.fill")
                    .font(.system(size: 13.5, weight: .semibold))
                    .foregroundStyle(palette.accentPrimary)
            }
            .frame(width: 30, height: 30)

            VStack(alignment: .leading, spacing: 2) {
                Text(l("harvester.sheet.title"))
                    .plumeFont(PlumeTypography.cardTitle)
                    .foregroundStyle(palette.inkPrimary)
                    .lineLimit(1)
                Text(l("harvester.sheet.subtitle"))
                    .plumeFont(PlumeTypography.caption)
                    .foregroundStyle(palette.inkSecondary)
                    .lineLimit(1)
            }

            Spacer(minLength: PlumeMetrics.space2)

            aiHeaderTriggerButton

            if isScanning {
                HStack(spacing: 6) {
                    ProgressView()
                        .controlSize(.small)
                    Text(lf("harvester.sheet.scanning", Int64(scanProgress), Int64(max(1, scanTotal))))
                        .plumeFont(PlumeTypography.caption)
                        .monospacedDigit()
                        .foregroundStyle(palette.inkSecondary)
                        .lineLimit(1)
                        .fixedSize(horizontal: true, vertical: false)
                    Button(l("harvester.sheet.cancel_scan")) {
                        cancelDeepScan()
                    }
                    .buttonStyle(SettingsActionButtonStyle(variant: .secondary, compact: true))
                }
            } else {
                Button {
                    startDeepScan()
                } label: {
                    Label(l("harvester.sheet.deep_scan"), systemImage: "text.magnifyingglass")
                }
                .buttonStyle(SettingsActionButtonStyle(variant: .secondary, compact: true))
            }

            Button(l("harvester.sheet.close")) {
                dismiss()
            }
            .buttonStyle(SettingsActionButtonStyle(variant: .primary, compact: true))
            .keyboardShortcut(.escape, modifiers: [])
        }
        .padding(.horizontal, PlumeMetrics.space4)
        .padding(.vertical, PlumeMetrics.space3)
    }

    // MARK: - Controls

    private var controlsBar: some View {
        let active = cards.filter { !$0.isDismissed }
        let phoneCount = active.filter { !$0.phones.isEmpty }.count
        let roleCount = active.filter(\.hasRoleOrCompany).count
        let actionableCount = active.filter { !$0.isMerged && (!$0.isExistingContact || $0.isEnrichable) }.count
        let dismissedCount = cards.filter(\.isDismissed).count

        return VStack(spacing: PlumeMetrics.space2) {
            HStack(spacing: PlumeMetrics.space2) {
                HStack(spacing: 6) {
                    Image(systemName: "magnifyingglass")
                        .font(.system(size: 12, weight: .medium))
                        .foregroundStyle(palette.inkTertiary)
                    TextField(l("harvester.search.placeholder"), text: $searchQuery)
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

                Button(l(allFilteredSelected ? "harvester.select.none" : "harvester.select.all")) {
                    toggleSelectAllFiltered()
                }
                .buttonStyle(SettingsActionButtonStyle(variant: .secondary, compact: true))
                .disabled(filteredCards.isEmpty)
            }

            HStack(spacing: 6) {
                filterPill(.all, title: lf("harvester.filter.all", Int64(active.count)))
                filterPill(.hasPhone, title: lf("harvester.filter.has_phone", Int64(phoneCount)))
                filterPill(.hasTitleOrCompany, title: lf("harvester.filter.has_role", Int64(roleCount)))
                filterPill(.newOrEnrichable, title: lf("harvester.filter.new_or_enrichable", Int64(actionableCount)))
                filterPill(.dismissed, title: lf("harvester.filter.dismissed", Int64(dismissedCount)))
                Spacer()
                if !selectedEmails.isEmpty {
                    Text(lf("harvester.select.count", Int64(selectedEmails.count)))
                        .plumeFont(PlumeTypography.caption)
                        .monospacedDigit()
                        .foregroundStyle(palette.accentPrimary)
                        .lineLimit(1)
                        .fixedSize(horizontal: true, vertical: false)
                }
            }
        }
        .padding(.horizontal, PlumeMetrics.space4)
        .padding(.vertical, PlumeMetrics.space2 + 2)
        .background(palette.canvasList.opacity(0.65))
    }

    private func filterPill(_ filter: SignatureHarvesterFilter, title: String) -> some View {
        let active = selectedFilter == filter
        return Button {
            PlumeMotion.perform(PlumeMotion.snappy, reduceMotion: reduceMotion) {
                selectedFilter = filter
            }
        } label: {
            Text(title)
                .plumeFont(PlumeTypography.caption)
                .fontWeight(active ? .semibold : .medium)
                .lineLimit(1)
                .fixedSize(horizontal: true, vertical: false)
                .foregroundStyle(active ? palette.accentPrimary : palette.inkSecondary)
                .padding(.horizontal, 9)
                .padding(.vertical, 4)
                .background(Capsule().fill(active ? palette.accentPrimarySoft : palette.surfaceSubtle))
                .overlay(
                    Capsule().strokeBorder(
                        active ? palette.accentPrimary.opacity(0.35) : palette.borderSubtle,
                        lineWidth: 1
                    )
                )
        }
        .buttonStyle(PlumePressButtonStyle())
        .focusEffectDisabled()
    }

    // MARK: - Card List

    private var cardListBody: some View {
        Group {
            if filteredCards.isEmpty {
                VStack(spacing: PlumeMetrics.space2 + 2) {
                    Spacer()
                    Image(systemName: cards.isEmpty ? "person.text.rectangle" : "magnifyingglass")
                        .font(.system(size: 28, weight: .medium))
                        .foregroundStyle(palette.inkTertiary)
                    Text(l(cards.isEmpty ? "harvester.empty.title" : "harvester.empty.filtered_title"))
                        .plumeFont(PlumeTypography.cardTitle)
                        .foregroundStyle(palette.inkPrimary)
                    Text(l(cards.isEmpty ? "harvester.empty.subtitle" : "harvester.empty.filtered_subtitle"))
                        .plumeFont(PlumeTypography.caption)
                        .foregroundStyle(palette.inkSecondary)
                        .multilineTextAlignment(.center)
                        .frame(maxWidth: 420)
                    Spacer()
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .padding(PlumeMetrics.space5)
            } else {
                ScrollView {
                    LazyVStack(spacing: PlumeMetrics.space2 + 2) {
                        ForEach(filteredCards) { card in
                            cardRow(card)
                        }
                    }
                    .padding(.horizontal, PlumeMetrics.space4)
                    .padding(.vertical, PlumeMetrics.space3)
                }
            }
        }
    }

    private func cardRow(_ card: HarvestedContactCard) -> some View {
        let isSelected = selectedEmails.contains(card.email)
        let rowShape = PlumeMetrics.roundedShape(PlumeMetrics.radiusMd)

        return VStack(alignment: .leading, spacing: PlumeMetrics.space2) {
            HStack(alignment: .top, spacing: PlumeMetrics.space2 + 2) {
                Button {
                    toggleSelection(for: card.email)
                } label: {
                    Image(systemName: isSelected ? "checkmark.square.fill" : "square")
                        .font(.system(size: 14, weight: .medium))
                        .foregroundStyle(isSelected ? palette.accentPrimary : palette.inkTertiary)
                        .frame(width: 20, height: 24)
                }
                .buttonStyle(.plain)
                .focusEffectDisabled()
                .accessibilityLabel(lf("harvester.a11y.select_card", card.effectiveName))

                PlumeAvatarBadge(
                    name: card.effectiveName,
                    color: deterministicAvatarColor(for: card.email),
                    size: 32,
                    shape: .circle
                )

                VStack(alignment: .leading, spacing: 3) {
                    HStack(spacing: 6) {
                        Text(card.effectiveName)
                            .plumeFont(PlumeTypography.cardTitle)
                            .foregroundStyle(palette.inkPrimary)
                            .lineLimit(1)

                        statusBadge(for: card)

                        badgePill(
                            lf("harvester.badge.confidence", Int64(card.confidencePercent)),
                            fg: palette.inkSecondary,
                            bg: palette.surfaceSubtle
                        )

                        if card.isDemoSample {
                            badgePill(l("harvester.badge.demo"), fg: palette.accentAi, bg: palette.accentAiSoft)
                        }
                    }

                    HStack(spacing: 6) {
                        Text(card.email)
                            .plumeFont(PlumeTypography.caption)
                            .foregroundStyle(palette.inkSecondary)
                            .lineLimit(1)
                            .truncationMode(.middle)

                        if let role = card.roleSummary {
                            Text("·")
                                .plumeFont(PlumeTypography.caption)
                                .foregroundStyle(palette.inkTertiary)
                            Text(role)
                                .plumeFont(PlumeTypography.caption)
                                .fontWeight(.medium)
                                .foregroundStyle(palette.inkPrimary)
                                .lineLimit(1)
                                .truncationMode(.tail)
                        }
                    }
                }

                Spacer(minLength: PlumeMetrics.space2)

                rowActionButtons(for: card)
            }

            SignatureCardChipsView(
                card: card,
                localeCode: localeCode,
                copiedToken: copiedToken,
                onCopyValue: { value, token in copyValue(value, token: token) }
            )
            .padding(.leading, 28)

            if !card.sourceSubject.isEmpty {
                HStack(spacing: 5) {
                    Image(systemName: "envelope")
                        .font(.system(size: 10, weight: .medium))
                        .foregroundStyle(palette.inkTertiary)
                    Text(lf("harvester.field.source", card.sourceSubject))
                        .plumeFont(PlumeTypography.timestamp)
                        .foregroundStyle(palette.inkTertiary)
                        .lineLimit(1)
                        .truncationMode(.tail)
                }
                .padding(.leading, 28)
            }
        }
        .padding(.horizontal, PlumeMetrics.space3)
        .padding(.vertical, PlumeMetrics.space2 + 3)
        .background(rowShape.fill(isSelected ? palette.surfaceSelection : palette.surfaceCard))
        .overlay(
            rowShape.strokeBorder(
                isSelected ? palette.surfaceSelectionBorder : palette.borderSubtle,
                lineWidth: 1
            )
        )
    }

    @ViewBuilder
    private func statusBadge(for card: HarvestedContactCard) -> some View {
        if card.isDismissed {
            badgePill(l("harvester.badge.dismissed"), fg: palette.inkTertiary, bg: palette.surfaceSubtle)
        } else if card.isMerged {
            badgePill(l("harvester.badge.merged"), fg: palette.accentSuccess, bg: palette.accentSuccessSoft)
        } else if !card.isExistingContact {
            badgePill(l("harvester.badge.new"), fg: palette.accentPrimary, bg: palette.accentPrimarySoft)
        } else if card.isEnrichable {
            badgePill(l("harvester.badge.enrichable"), fg: palette.accentWarning, bg: palette.accentWarningSoft)
        }
    }

    private func badgePill(_ title: String, fg: Color, bg: Color) -> some View {
        Text(title)
            .plumeFont(PlumeTypography.timestamp)
            .fontWeight(.semibold)
            .lineLimit(1)
            .fixedSize(horizontal: true, vertical: false)
            .foregroundStyle(fg)
            .padding(.horizontal, 6)
            .padding(.vertical, 2)
            .background(Capsule().fill(bg))
    }

    private func rowActionButtons(for card: HarvestedContactCard) -> some View {
        let vcardCopied = copiedToken == "vcard:\(card.email)"
        return HStack(spacing: 5) {
            if !card.isDismissed {
                PlumeIconButton(
                    systemImage: "sparkles",
                    isActive: aiEnrichedProfiles[card.email] != nil,
                    activeTint: palette.accentAi,
                    size: 26, iconSize: 11.5,
                    helpText: SignatureHarvesterAiL10n.string("sig_ai.row.inspect_help", localeCode: localeCode)
                ) { openAiStudio(for: card) }
                Button { mergeCards([card]) } label: {
                    Label(
                        l(card.isMerged ? "harvester.action.merged" : "harvester.action.merge"),
                        systemImage: card.isMerged ? "checkmark.circle.fill" : "person.badge.plus"
                    )
                }
                .buttonStyle(SettingsActionButtonStyle(variant: card.isMerged ? .secondary : .primary, compact: true))
                .disabled(card.isMerged)
            }
            PlumeIconButton(
                systemImage: vcardCopied ? "checkmark" : "doc.on.doc",
                isActive: vcardCopied, activeTint: palette.accentSuccess,
                size: 26, iconSize: 11.5,
                helpText: l(vcardCopied ? "harvester.action.copied_vcard" : "harvester.action.copy_vcard")
            ) { copyVCard(for: card) }
            PlumeIconButton(
                systemImage: "arrow.up.right.square", size: 26, iconSize: 11.5,
                helpText: l("harvester.action.locate_email")
            ) { locateSourceEmail(for: card) }
            if card.isDismissed {
                PlumeIconButton(
                    systemImage: "arrow.uturn.backward", size: 26, iconSize: 11.5,
                    helpText: l("harvester.action.restore")
                ) { restoreCard(card) }
            } else {
                PlumeIconButton(
                    systemImage: "eye.slash", size: 26, iconSize: 11.5,
                    helpText: l("harvester.action.dismiss")
                ) { dismissCard(card) }
            }
        }
    }

    // MARK: - Footer & Feedback

    private var footerBar: some View {
        let selectedCards = cards.filter { selectedEmails.contains($0.email) && !$0.isDismissed }
        let exportTargets = selectedCards.isEmpty ? filteredCards.filter { !$0.isDismissed } : selectedCards

        return HStack(spacing: PlumeMetrics.space2) {
            if !selectedCards.isEmpty {
                Button {
                    mergeCards(selectedCards)
                } label: {
                    Label(lf("harvester.action.merge_selected", Int64(selectedCards.count)), systemImage: "person.2.badge.plus")
                }
                .buttonStyle(SettingsActionButtonStyle(variant: .primary, compact: true))
            }

            Spacer(minLength: PlumeMetrics.space2)

            Button {
                exportCards(exportTargets, asVCard: true)
            } label: {
                Label(l("harvester.action.export_vcf"), systemImage: "person.crop.square.filled.and.at.rectangle")
            }
            .buttonStyle(SettingsActionButtonStyle(variant: .secondary, compact: true))
            .disabled(exportTargets.isEmpty)

            Button {
                exportCards(exportTargets, asVCard: false)
            } label: {
                Label(l("harvester.action.export_csv"), systemImage: "tablecells")
            }
            .buttonStyle(SettingsActionButtonStyle(variant: .secondary, compact: true))
            .disabled(exportTargets.isEmpty)
        }
        .padding(.horizontal, PlumeMetrics.space4)
        .padding(.vertical, PlumeMetrics.space2 + 2)
        .background(palette.surfaceCard)
    }

    // MARK: - Actions & Scanning

    private func seedInitialBodiesAndRefresh() {
        if let detail = store.selectedDetail, !detail.textBody.isEmpty {
            bodiesByMessageId[detail.summary.id] = detail.textBody
        }
        refreshCards()
    }

    func refreshCards() {
        let existingContacts = contactStore.allContacts()
        let existingSet = Set(existingContacts.map { ContactsDirectoryBuilder.normalizeEmail($0.email) })
        let dismissed = harvesterStore.dismissedEmails()
        let merged = harvesterStore.mergedEmails()

        let scanned = SignatureHarvesterEngine.harvest(
            from: store.messages,
            bodiesByMessageId: bodiesByMessageId,
            existingContacts: existingContacts,
            dismissedEmails: dismissed,
            mergedEmails: merged
        )

        if !scanned.isEmpty {
            let unapplied = scanned.filter { !aiAppliedEmails.contains($0.email) }
            if !unapplied.isEmpty {
                harvesterStore.upsertCachedCards(unapplied)
            }
        }

        var byEmail: [String: HarvestedContactCard] = [:]
        for cached in harvesterStore.allCachedCards() {
            var card = cached
            card.isExistingContact = existingSet.contains(card.email)
            card.isDismissed = dismissed.contains(card.email)
            card.isMerged = merged.contains(card.email)
            byEmail[card.email] = card
        }
        for fresh in scanned {
            if aiAppliedEmails.contains(fresh.email), byEmail[fresh.email] != nil {
                continue
            }
            byEmail[fresh.email] = fresh
        }

        if isDemoActive && byEmail.count < 3 {
            for demoCard in SignatureHarvesterEngine.demoShowcaseCards(localeCode: localeCode) {
                if byEmail[demoCard.email] == nil {
                    var card = demoCard
                    card.isExistingContact = existingSet.contains(card.email)
                    card.isDismissed = dismissed.contains(card.email)
                    card.isMerged = merged.contains(card.email)
                    byEmail[card.email] = card
                }
            }
        }

        cards = byEmail.values.sorted { lhs, rhs in
            if lhs.isDismissed != rhs.isDismissed { return !lhs.isDismissed && rhs.isDismissed }
            if lhs.isMerged != rhs.isMerged { return !lhs.isMerged && rhs.isMerged }
            if lhs.confidence != rhs.confidence { return lhs.confidence > rhs.confidence }
            return lhs.extractedAtTs > rhs.extractedAtTs
        }
        refreshAiPortfolioAudit()
    }

    private func startDeepScan() {
        guard !isScanning else { return }
        let candidates = store.messages
            .filter { !$0.isDraft && bodiesByMessageId[$0.id] == nil }
            .prefix(25)
        let messageBatch = Array(candidates)

        if messageBatch.isEmpty {
            refreshCards()
            feedbackMessage = lf("harvester.feedback.scan_complete", Int64(store.messages.count), Int64(cards.filter { !$0.isDismissed }.count))
            feedbackIsError = false
            return
        }

        isScanning = true
        scanProgress = 0
        scanTotal = messageBatch.count
        scanTask = Task { @MainActor in
            var checked = 0
            for msg in messageBatch {
                if Task.isCancelled { break }
                if let detail = try? await store.client.readMessage(id: msg.id, allowRemote: false) {
                    let body = detail.textBody.trimmingCharacters(in: .whitespacesAndNewlines)
                    if !body.isEmpty {
                        bodiesByMessageId[msg.id] = body
                    }
                }
                checked += 1
                scanProgress = checked
            }
            let cancelled = Task.isCancelled
            isScanning = false
            scanTask = nil
            refreshCards()
            feedbackMessage = cancelled
                ? l("harvester.feedback.scan_cancelled")
                : lf("harvester.feedback.scan_complete", Int64(checked), Int64(cards.filter { !$0.isDismissed }.count))
            feedbackIsError = false
        }
    }

    private func cancelDeepScan() {
        scanTask?.cancel()
    }

    private func mergeCards(_ targets: [HarvestedContactCard]) {
        guard !targets.isEmpty else { return }
        let imports = targets.map { card in
            ImportedContact(
                email: card.email,
                displayName: card.displayName,
                isVip: false,
                isPinned: false
            )
        }
        let result = contactStore.importContacts(imports)
        harvesterStore.markMerged(emails: targets.map(\.email))
        selectedEmails.subtract(targets.map(\.email))
        onContactsChanged()
        refreshCards()

        if targets.count == 1, let single = targets.first {
            feedbackMessage = lf("harvester.feedback.merged_one", single.effectiveName)
        } else {
            feedbackMessage = lf(
                "harvester.feedback.merged_many",
                Int64(targets.count),
                Int64(result.addedCount),
                Int64(result.updatedCount)
            )
        }
        feedbackIsError = false
    }

    private func copyVCard(for card: HarvestedContactCard) {
        let vcf = SignatureHarvesterEngine.exportVCard([card])
        NSPasteboard.general.clearContents()
        NSPasteboard.general.setString(vcf, forType: .string)
        let token = "vcard:\(card.email)"
        setTransientCopiedToken(token)
        feedbackMessage = l("harvester.action.copied_vcard")
        feedbackIsError = false
    }

    private func copyValue(_ value: String, token: String) {
        NSPasteboard.general.clearContents()
        NSPasteboard.general.setString(value, forType: .string)
        setTransientCopiedToken(token)
        feedbackMessage = lf("harvester.action.copied_value", value)
        feedbackIsError = false
    }

    private func setTransientCopiedToken(_ token: String) {
        copiedToken = token
        Task { @MainActor in
            try? await Task.sleep(for: .seconds(1.5))
            if copiedToken == token {
                copiedToken = nil
            }
        }
    }

    private func locateSourceEmail(for card: HarvestedContactCard) {
        let hasExact = store.messages.contains(where: { $0.id == card.sourceMessageId })
        Task { @MainActor in
            if hasExact || !card.isDemoSample {
                await store.openMessageById(card.sourceMessageId)
            } else if let senderMsg = store.messages.first(where: {
                ContactsDirectoryBuilder.normalizeEmail($0.from.address) == card.email
            }) {
                await store.openMessageById(senderMsg.id)
            } else {
                store.filterMessagesBySender(card.email)
            }
            openWindow(id: "main")
            dismiss()
            onDismissParent?()
        }
    }

    private func dismissCard(_ card: HarvestedContactCard) {
        harvesterStore.markDismissed(email: card.email)
        selectedEmails.remove(card.email)
        refreshCards()
        feedbackMessage = lf("harvester.feedback.dismissed", card.effectiveName)
        feedbackIsError = false
    }

    private func restoreCard(_ card: HarvestedContactCard) {
        harvesterStore.restoreDismissed(email: card.email)
        refreshCards()
        feedbackMessage = lf("harvester.feedback.restored", card.effectiveName)
        feedbackIsError = false
    }

    private func toggleSelection(for email: String) {
        if selectedEmails.contains(email) {
            selectedEmails.remove(email)
        } else {
            selectedEmails.insert(email)
        }
    }

    private func toggleSelectAllFiltered() {
        if allFilteredSelected {
            selectedEmails.subtract(filteredCards.map(\.email))
        } else {
            selectedEmails.formUnion(filteredCards.map(\.email))
        }
    }

    private func exportCards(_ targets: [HarvestedContactCard], asVCard: Bool) {
        guard !targets.isEmpty else {
            feedbackMessage = l("harvester.export.empty")
            feedbackIsError = true
            return
        }
        let panel = NSSavePanel()
        panel.title = l(asVCard ? "harvester.export.vcf_title" : "harvester.export.csv_title")
        panel.allowedContentTypes = [asVCard ? .vCard : .commaSeparatedText]
        panel.nameFieldStringValue = l(asVCard ? "harvester.export.default_vcf_filename" : "harvester.export.default_csv_filename")
        panel.canCreateDirectories = true
        guard panel.runModal() == .OK, let url = panel.url else { return }

        let content = asVCard
            ? SignatureHarvesterEngine.exportVCard(targets)
            : SignatureHarvesterEngine.exportCSV(targets)
        do {
            try content.write(to: url, atomically: true, encoding: .utf8)
            feedbackMessage = lf("harvester.export.success", Int64(targets.count), url.lastPathComponent)
            feedbackIsError = false
        } catch {
            feedbackMessage = lf("harvester.export.failed", error.localizedDescription)
            feedbackIsError = true
        }
    }

    func l(_ key: String) -> String {
        SignatureHarvesterL10n.string(key, localeCode: localeCode)
    }

    func lf(_ key: String, _ args: CVarArg...) -> String {
        String(format: l(key), locale: Locale(identifier: localeCode), arguments: args)
    }
}
