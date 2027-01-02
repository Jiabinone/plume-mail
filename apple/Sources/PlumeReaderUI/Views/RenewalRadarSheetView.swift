import AppKit
import PlumeModels
import PlumeAppCore
import PlumeReaderKit
import SwiftUI
import UniformTypeIdentifiers

struct RenewalRadarSheetView: View {
    @Bindable var store: AppStore
    let attachments: [IndexedAttachmentItem]

    @Environment(\.dismiss) var dismiss
    @Environment(\.openSettings) var openSettings
    @Environment(\.openWindow) var openWindow
    @Environment(\.plumePalette) var palette
    @Environment(\.accessibilityReduceMotion) var reduceMotion

    @State private var overrides: [String: RenewalRadarOverride]
    @State private var selectedFilter: RenewalRadarFilter = .all
    @State private var selectedCadence: RenewalCadence? = nil
    @State private var searchQuery: String = ""
    @State private var feedbackMessage: String? = nil
    @State private var feedbackIsError: Bool = false
    @State private var lastExportURL: URL? = nil

    @State var isAiCoachExpanded: Bool = false
    @State var aiAuditReport: RenewalAiAuditReport? = nil
    @State var aiAuditLoading: Bool = false
    @State var aiAuditError: String? = nil
    @State var aiAuditLanguage: RenewalAiLanguage = .en
    @State var aiAuditLanguageInitialized: Bool = false
    @State var didCopyAiBrief: Bool = false
    @State var aiAuditTask: Task<Void, Never>? = nil
    @State var aiBriefCopyTask: Task<Void, Never>? = nil
    @State var activeAiNegotiationRequest: RenewalAiNegotiationRequest? = nil

    init(store: AppStore, attachments: [IndexedAttachmentItem]) {
        self.store = store
        self.attachments = attachments
        let demo = store.isDemoMode || store.launchDemoMode
        _overrides = State(initialValue: RenewalRadarStore(isDemoMode: demo).loadOverrides())
    }

    var localeCode: String { store.effectiveLocaleCode }
    var isDemoActive: Bool { store.isDemoMode || store.launchDemoMode }
    private var radarStore: RenewalRadarStore { RenewalRadarStore(isDemoMode: isDemoActive) }

    var allItems: [RenewalRadarItem] {
        RenewalRadarEngine.detectItems(
            messages: store.messages,
            attachments: attachments,
            overrides: overrides,
            includeDemoFallback: isDemoActive,
            localeCode: localeCode
        )
    }

    private var summary: RenewalRadarSummary { RenewalRadarEngine.summarize(allItems) }

    private var filteredItems: [RenewalRadarItem] {
        RenewalRadarEngine.filterItems(
            allItems,
            filter: selectedFilter,
            cadence: selectedCadence,
            searchQuery: searchQuery
        )
    }

    var body: some View {
        VStack(spacing: 0) {
            headerBar
            Divider().overlay(palette.borderSubtle)
            kpiAndFilterBar
            Divider().overlay(palette.borderSubtle)
            if isAiCoachExpanded {
                aiAuditDrawerSlot
                    .transition(PlumeMotion.revealTransition(edge: .top, reduceMotion: reduceMotion))
                Divider().overlay(palette.borderSubtle)
            }
            radarListContent
            Divider().overlay(palette.borderSubtle)
            footerActionBar
        }
        .frame(width: 880, height: 600)
        .background(palette.canvasDetail)
        .onChange(of: isDemoActive) { _, demo in
            overrides = RenewalRadarStore(isDemoMode: demo).loadOverrides()
        }
        .onChange(of: aiAuditLanguage) { _, _ in
            if isAiCoachExpanded {
                triggerAiSpendAudit(forceRefresh: false)
            }
        }
        .onDisappear {
            aiAuditTask?.cancel()
            aiAuditTask = nil
            aiBriefCopyTask?.cancel()
            aiBriefCopyTask = nil
        }
        .sheet(item: $activeAiNegotiationRequest) { request in
            RenewalAiNegotiationSheetView(
                store: store,
                item: request.item,
                initialIntent: request.initialIntent
            )
            .environment(\.plumePalette, palette)
        }
    }

    // MARK: - Header

    private var headerBar: some View {
        HStack(spacing: PlumeMetrics.space3) {
            ZStack {
                PlumeMetrics.roundedShape(PlumeMetrics.radiusSm + 1).fill(palette.accentPrimarySoft)
                PlumeMetrics.roundedShape(PlumeMetrics.radiusSm + 1)
                    .strokeBorder(palette.accentPrimary.opacity(palette.isDark ? 0.36 : 0.22), lineWidth: 1)
                Image(systemName: "calendar.badge.clock")
                    .font(.system(size: 13.5, weight: .semibold))
                    .foregroundStyle(palette.accentPrimary)
            }
            .frame(width: 32, height: 32)

            VStack(alignment: .leading, spacing: 2) {
                HStack(spacing: 7) {
                    Text(l("radar.sheet.title"))
                        .plumeFont(PlumeTypography.cardTitle)
                        .foregroundStyle(palette.inkPrimary)
                        .lineLimit(1)
                    if isDemoActive {
                        Text(l("radar.sheet.demo_badge"))
                            .plumeFont(PlumeTypography.timestamp)
                            .fontWeight(.medium)
                            .foregroundStyle(palette.accentWarning)
                            .padding(.horizontal, 7)
                            .padding(.vertical, 2)
                            .background(Capsule().fill(palette.accentWarningSoft))
                            .lineLimit(1)
                            .fixedSize(horizontal: true, vertical: false)
                    }
                }
                Text(l("radar.sheet.subtitle"))
                    .plumeFont(PlumeTypography.caption)
                    .foregroundStyle(palette.inkSecondary)
                    .lineLimit(1)
            }

            Spacer(minLength: PlumeMetrics.space2)

            aiCoachToggleButton

            Button { resetOverrides() } label: {
                Text(l("radar.action.reset_overrides"))
                    .lineLimit(1)
                    .fixedSize(horizontal: true, vertical: false)
            }
            .buttonStyle(SettingsActionButtonStyle(variant: .secondary, compact: true))
            .disabled(overrides.isEmpty)
            .help(l("radar.action.reset_overrides.help"))

            Button { dismiss() } label: {
                Text(l("radar.sheet.done"))
                    .lineLimit(1)
                    .fixedSize(horizontal: true, vertical: false)
            }
            .buttonStyle(SettingsActionButtonStyle(variant: .primary, compact: true))
            .keyboardShortcut(.escape, modifiers: [])
        }
        .padding(.horizontal, PlumeMetrics.space4)
        .padding(.vertical, PlumeMetrics.space3)
    }

    // MARK: - KPI Strip & Filters

    private var kpiAndFilterBar: some View {
        VStack(spacing: PlumeMetrics.space2 + 2) {
            HStack(spacing: PlumeMetrics.space2) {
                kpiBadge(
                    title: l("radar.kpi.urgent_trials"),
                    value: "\(summary.urgentCount)",
                    tint: summary.urgentCount > 0 ? palette.accentDanger : palette.inkSecondary,
                    softFill: summary.urgentCount > 0 ? palette.accentDangerSoft : palette.surfaceSubtle
                )
                kpiBadge(
                    title: l("radar.kpi.upcoming_14d"),
                    value: "\(summary.upcomingCount)",
                    tint: summary.upcomingCount > 0 ? palette.accentWarning : palette.inkSecondary,
                    softFill: summary.upcomingCount > 0 ? palette.accentWarningSoft : palette.surfaceSubtle
                )
                kpiBadge(
                    title: l("radar.kpi.duplicates"),
                    value: "\(summary.duplicateCount)",
                    tint: summary.duplicateCount > 0 ? palette.accentAi : palette.inkSecondary,
                    softFill: summary.duplicateCount > 0 ? palette.accentAiSoft : palette.surfaceSubtle
                )

                Spacer(minLength: PlumeMetrics.space2)

                burnRateSummaryCluster
            }

            HStack(spacing: PlumeMetrics.space2) {
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 6) {
                        ForEach(RenewalRadarFilter.allCases) { filterPill($0) }
                    }
                }
                cadenceMenu
                searchField
            }
        }
        .padding(.horizontal, PlumeMetrics.space4)
        .padding(.vertical, PlumeMetrics.space2 + 2)
        .background(palette.canvasList.opacity(0.70))
    }

    private func kpiBadge(title: String, value: String, tint: Color, softFill: Color) -> some View {
        HStack(spacing: 6) {
            Text(value)
                .plumeFont(PlumeTypography.callout)
                .fontWeight(.bold)
                .monospacedDigit()
                .foregroundStyle(tint)
            Text(title)
                .plumeFont(PlumeTypography.timestamp)
                .foregroundStyle(palette.inkSecondary)
                .lineLimit(1)
        }
        .padding(.horizontal, 10)
        .padding(.vertical, 5)
        .background(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm).fill(softFill))
        .overlay(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm).strokeBorder(palette.borderSubtle, lineWidth: 1))
        .fixedSize(horizontal: true, vertical: false)
    }

    private var burnRateSummaryCluster: some View {
        HStack(spacing: 6) {
            Text(l("radar.kpi.burn_rate"))
                .plumeFont(PlumeTypography.timestamp)
                .foregroundStyle(palette.inkTertiary)
                .lineLimit(1)

            if summary.burnRates.isEmpty {
                Text(l("radar.kpi.no_burn_rate"))
                    .plumeFont(PlumeTypography.caption)
                    .foregroundStyle(palette.inkTertiary)
            } else {
                ForEach(summary.burnRates) { rate in
                    HStack(spacing: 4) {
                        Text("\(rate.formattedMonthly)\(l("radar.kpi.per_month"))")
                            .fontWeight(.semibold)
                            .foregroundStyle(palette.accentPrimary)
                        Text("·")
                            .foregroundStyle(palette.inkTertiary)
                        Text("\(rate.formattedAnnual)\(l("radar.kpi.per_year"))")
                            .foregroundStyle(palette.inkSecondary)
                    }
                    .plumeFont(PlumeTypography.caption)
                    .monospacedDigit()
                    .padding(.horizontal, 8)
                    .padding(.vertical, 4)
                    .background(Capsule().fill(palette.accentPrimarySoft))
                    .fixedSize(horizontal: true, vertical: false)
                }
            }
        }
    }

    private func filterPill(_ filter: RenewalRadarFilter) -> some View {
        let active = selectedFilter == filter
        return Button {
            PlumeMotion.perform(PlumeMotion.snappy, reduceMotion: reduceMotion) { selectedFilter = filter }
        } label: {
            Text(filter.localizedTitle(localeCode: localeCode))
                .plumeFont(PlumeTypography.caption)
                .fontWeight(active ? .semibold : .medium)
                .foregroundStyle(active ? palette.inkPrimary : palette.inkSecondary)
                .lineLimit(1)
                .fixedSize(horizontal: true, vertical: false)
                .padding(.horizontal, 10)
                .padding(.vertical, 4.5)
                .background(Capsule().fill(active ? palette.surfaceSelection : palette.surfaceSubtle))
                .overlay(Capsule().strokeBorder(active ? palette.surfaceSelectionBorder : palette.borderSubtle, lineWidth: 1))
        }
        .buttonStyle(PlumePressButtonStyle())
        .focusEffectDisabled()
    }

    private var cadenceMenu: some View {
        Menu {
            Button { selectedCadence = nil } label: {
                if selectedCadence == nil { Label(l("radar.cadence.all"), systemImage: "checkmark") }
                else { Text(l("radar.cadence.all")) }
            }
            Divider()
            ForEach(RenewalCadence.allCases) { cadence in
                Button { selectedCadence = cadence } label: {
                    if selectedCadence == cadence {
                        Label(cadence.localizedTitle(localeCode: localeCode), systemImage: "checkmark")
                    } else {
                        Label(cadence.localizedTitle(localeCode: localeCode), systemImage: cadence.systemImage)
                    }
                }
            }
        } label: {
            HStack(spacing: 5) {
                Image(systemName: selectedCadence?.systemImage ?? "line.3.horizontal.decrease.circle")
                    .font(.system(size: 11, weight: .medium))
                    .foregroundStyle(selectedCadence == nil ? palette.inkSecondary : palette.accentPrimary)
                Text(selectedCadence?.localizedTitle(localeCode: localeCode) ?? l("radar.cadence.all"))
                    .plumeFont(PlumeTypography.caption)
                    .fontWeight(.medium)
                    .lineLimit(1)
                Image(systemName: "chevron.down").font(.system(size: 8.5, weight: .semibold))
            }
            .foregroundStyle(palette.inkPrimary)
            .padding(.horizontal, 9)
            .padding(.vertical, 5)
            .background(Capsule().fill(selectedCadence == nil ? palette.surfaceSubtle : palette.surfaceSelection))
            .overlay(Capsule().strokeBorder(selectedCadence == nil ? palette.borderSubtle : palette.surfaceSelectionBorder, lineWidth: 1))
        }
        .menuStyle(.borderlessButton)
        .menuIndicator(.hidden)
        .fixedSize()
    }

    private var searchField: some View {
        HStack(spacing: 6) {
            Image(systemName: "magnifyingglass")
                .font(.system(size: 11, weight: .medium))
                .foregroundStyle(palette.inkTertiary)
            TextField(l("radar.search.placeholder"), text: $searchQuery)
                .textFieldStyle(.plain)
                .plumeFont(PlumeTypography.caption)
                .foregroundStyle(palette.inkPrimary)
            if !searchQuery.isEmpty {
                Button { searchQuery = "" } label: {
                    Image(systemName: "xmark.circle.fill")
                        .font(.system(size: 11))
                        .foregroundStyle(palette.inkTertiary)
                }
                .buttonStyle(.plain)
            }
        }
        .padding(.horizontal, 9)
        .padding(.vertical, 5)
        .frame(width: 210)
        .background(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm).fill(palette.surfaceSubtle))
        .overlay(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm).strokeBorder(palette.borderSubtle, lineWidth: 1))
    }

    // MARK: - List Content

    private var radarListContent: some View {
        Group {
            if filteredItems.isEmpty {
                VStack(spacing: PlumeMetrics.space2 + 2) {
                    Spacer()
                    Image(systemName: allItems.isEmpty ? "calendar.badge.checkmark" : "line.3.horizontal.decrease.circle")
                        .font(.system(size: 28, weight: .medium))
                        .foregroundStyle(palette.inkTertiary)
                    Text(l(allItems.isEmpty ? "radar.empty.all.title" : "radar.empty.filtered.title"))
                        .plumeFont(PlumeTypography.cardTitle)
                        .foregroundStyle(palette.inkPrimary)
                    Text(l(allItems.isEmpty ? "radar.empty.all.subtitle" : "radar.empty.filtered.subtitle"))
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
                        ForEach(filteredItems) { item in
                            RenewalRadarItemCard(
                                item: item,
                                localeCode: localeCode,
                                bilingualTranslation: aiAuditReport?.translation(forItemId: item.id),
                                onOpenEmail: { openEmailOrCopyDraft(item) },
                                onCopyCancelDraft: { copyCancelDraft(item) },
                                onAiNegotiate: { openNegotiationStudio(for: item) },
                                onToggleReviewed: {
                                    overrides = radarStore.setReviewed(item.id, value: !item.isReviewed)
                                },
                                onToggleCancelled: {
                                    overrides = radarStore.setCancelled(item.id, value: !item.isCancelled)
                                },
                                onDismiss: {
                                    overrides = radarStore.setDismissed(item.id, value: true)
                                }
                            )
                        }
                    }
                    .padding(PlumeMetrics.space4)
                }
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    // MARK: - Footer

    private var footerActionBar: some View {
        HStack(spacing: PlumeMetrics.space2 + 2) {
            if let feedbackMessage {
                HStack(spacing: 7) {
                    Image(systemName: feedbackIsError ? "exclamationmark.triangle.fill" : "checkmark.circle.fill")
                        .font(.system(size: 12.5))
                        .foregroundStyle(feedbackIsError ? palette.accentDanger : palette.accentSuccess)
                    Text(feedbackMessage)
                        .plumeFont(PlumeTypography.caption)
                        .foregroundStyle(feedbackIsError ? palette.accentDanger : palette.inkPrimary)
                        .lineLimit(1)
                        .truncationMode(.middle)
                    if let lastExportURL, !feedbackIsError {
                        Button { NSWorkspace.shared.activateFileViewerSelecting([lastExportURL]) } label: {
                            Label(l("radar.action.reveal_finder"), systemImage: "folder")
                                .lineLimit(1)
                                .fixedSize(horizontal: true, vertical: false)
                        }
                        .buttonStyle(SettingsActionButtonStyle(variant: .secondary, compact: true))
                    }
                }
            }

            Spacer(minLength: PlumeMetrics.space2)

            Button { copyMarkdown() } label: {
                Label(l("radar.action.copy_markdown"), systemImage: "doc.on.clipboard")
                    .lineLimit(1)
                    .fixedSize(horizontal: true, vertical: false)
            }
            .buttonStyle(SettingsActionButtonStyle(variant: .secondary, compact: true))
            .disabled(filteredItems.isEmpty)

            Button { exportCSV() } label: {
                Label(l("radar.action.export_csv"), systemImage: "tablecells")
                    .lineLimit(1)
                    .fixedSize(horizontal: true, vertical: false)
            }
            .buttonStyle(SettingsActionButtonStyle(variant: .primary, compact: true))
            .disabled(filteredItems.isEmpty)
        }
        .padding(.horizontal, PlumeMetrics.space4)
        .padding(.vertical, PlumeMetrics.space3)
        .background(palette.surfaceCard)
    }

    // MARK: - Actions

    private func openEmailOrCopyDraft(_ item: RenewalRadarItem) {
        if item.isDemoItem {
            copyDraftToClipboard(item)
            lastExportURL = nil
            setFeedback(lf("radar.feedback.demo_email_hint", item.vendorName), isError: false)
            return
        }
        store.openMessageInInbox(id: item.sourceMessageId)
        dismiss()
    }

    private func copyCancelDraft(_ item: RenewalRadarItem) {
        copyDraftToClipboard(item)
        lastExportURL = nil
        setFeedback(lf("radar.feedback.copied_draft", item.vendorName), isError: false)
    }

    private func copyDraftToClipboard(_ item: RenewalRadarItem) {
        let draft = RenewalRadarEngine.cancellationDraft(for: item, localeCode: localeCode)
        NSPasteboard.general.clearContents()
        NSPasteboard.general.setString(draft, forType: .string)
    }

    private func resetOverrides() {
        overrides = radarStore.resetAll()
        lastExportURL = nil
        setFeedback(l("radar.feedback.reset_done"), isError: false)
    }

    private func copyMarkdown() {
        guard !filteredItems.isEmpty else {
            setFeedback(l("radar.feedback.empty_export"), isError: true)
            return
        }
        let md = RenewalRadarEngine.exportMarkdown(items: filteredItems, summary: RenewalRadarEngine.summarize(filteredItems), localeCode: localeCode)
        NSPasteboard.general.clearContents()
        NSPasteboard.general.setString(md, forType: .string)
        lastExportURL = nil
        setFeedback(lf("radar.feedback.copied_markdown", Int64(filteredItems.count)), isError: false)
    }

    private func exportCSV() {
        guard !filteredItems.isEmpty else {
            setFeedback(l("radar.feedback.empty_export"), isError: true)
            return
        }
        let panel = NSSavePanel()
        panel.title = l("radar.export.csv_panel_title")
        panel.canCreateDirectories = true
        panel.allowedContentTypes = [.commaSeparatedText]
        panel.nameFieldStringValue = l("radar.export.csv_default_name")
        guard panel.runModal() == .OK, let destURL = panel.url else { return }

        do {
            let csv = RenewalRadarEngine.exportCSV(items: filteredItems, localeCode: localeCode, includeUTF8BOM: true)
            try Data(csv.utf8).write(to: destURL, options: .atomic)
            lastExportURL = destURL
            setFeedback(lf("radar.feedback.exported_csv", Int64(filteredItems.count), destURL.lastPathComponent), isError: false)
        } catch {
            lastExportURL = nil
            setFeedback(lf("radar.feedback.export_failed", error.localizedDescription), isError: true)
        }
    }

    private func setFeedback(_ message: String, isError: Bool) {
        feedbackMessage = message
        feedbackIsError = isError
    }

    private func l(_ key: String) -> String { RenewalRadarL10n.string(key, localeCode: localeCode) }

    private func lf(_ key: String, _ args: CVarArg...) -> String {
        String(format: RenewalRadarL10n.string(key, localeCode: localeCode), locale: Locale(identifier: localeCode), arguments: args)
    }
}

private struct RenewalRadarItemCard: View {
    let item: RenewalRadarItem
    let localeCode: String
    let bilingualTranslation: RenewalAiItemTranslation?
    let onOpenEmail: () -> Void
    let onCopyCancelDraft: () -> Void
    let onAiNegotiate: () -> Void
    let onToggleReviewed: () -> Void
    let onToggleCancelled: () -> Void
    let onDismiss: () -> Void

    @Environment(\.plumePalette) private var palette
    @State private var isHovered: Bool = false

    private var accentColor: Color {
        switch item.urgency {
        case .urgent: palette.accentDanger
        case .upcoming: palette.accentWarning
        case .active: palette.accentPrimary
        case .reviewed: palette.accentSuccess
        case .cancelled: palette.inkTertiary
        }
    }

    private var countdownSoftColor: Color {
        switch item.urgency {
        case .urgent: palette.accentDangerSoft
        case .upcoming: palette.accentWarningSoft
        case .active: palette.accentPrimarySoft
        case .reviewed: palette.accentSuccessSoft
        case .cancelled: palette.surfaceSubtle
        }
    }

    var body: some View {
        PlumeGlassCard(
            cornerRadius: PlumeMetrics.radiusMd,
            padding: EdgeInsets(top: 11, leading: 14, bottom: 11, trailing: 14),
            elevation: .card,
            accentBarColor: accentColor,
            tint: isHovered ? palette.surfaceHover.opacity(0.45) : nil
        ) {
            VStack(alignment: .leading, spacing: 8) {
                HStack(alignment: .center, spacing: 8) {
                    Text(item.vendorName)
                        .plumeFont(PlumeTypography.cardTitle)
                        .foregroundStyle(item.isCancelled ? palette.inkTertiary : palette.inkPrimary)
                        .strikethrough(item.isCancelled, color: palette.inkTertiary)
                        .lineLimit(1)

                    pill(item.planHint, fg: palette.inkSecondary, bg: palette.surfaceSubtle)

                    Label(item.cadence.localizedTitle(localeCode: localeCode), systemImage: item.cadence.systemImage)
                        .plumeFont(PlumeTypography.timestamp)
                        .foregroundStyle(palette.inkSecondary)
                        .padding(.horizontal, 7)
                        .padding(.vertical, 2.5)
                        .background(Capsule().fill(palette.surfaceSubtle))
                        .lineLimit(1)
                        .fixedSize(horizontal: true, vertical: false)

                    if item.isDuplicateSuspect && !item.isCancelled {
                        Label(RenewalRadarL10n.string("radar.badge.duplicate", localeCode: localeCode), systemImage: "exclamationmark.2")
                            .plumeFont(PlumeTypography.timestamp)
                            .fontWeight(.semibold)
                            .foregroundStyle(palette.accentAi)
                            .padding(.horizontal, 7)
                            .padding(.vertical, 2.5)
                            .background(Capsule().fill(palette.accentAiSoft))
                            .lineLimit(1)
                            .fixedSize(horizontal: true, vertical: false)
                    }

                    if item.isDemoItem {
                        pill(RenewalRadarL10n.string("radar.badge.demo", localeCode: localeCode), fg: palette.accentWarning, bg: palette.accentWarningSoft)
                    }

                    Spacer(minLength: 8)

                    Text(RenewalRadarEngine.countdownText(days: item.daysUntilRenewal, localeCode: localeCode))
                        .plumeFont(PlumeTypography.caption)
                        .fontWeight(.semibold)
                        .monospacedDigit()
                        .foregroundStyle(accentColor)
                        .padding(.horizontal, 8)
                        .padding(.vertical, 3)
                        .background(Capsule().fill(countdownSoftColor))
                        .lineLimit(1)
                        .fixedSize(horizontal: true, vertical: false)

                    Text(item.formattedRenewalDate())
                        .plumeFont(PlumeTypography.timestamp)
                        .monospacedDigit()
                        .foregroundStyle(palette.inkTertiary)
                        .fixedSize(horizontal: true, vertical: false)

                    Text(item.formattedAmount ?? RenewalRadarL10n.string("radar.amount.unknown", localeCode: localeCode))
                        .plumeFont(PlumeTypography.callout)
                        .fontWeight(.semibold)
                        .monospacedDigit()
                        .foregroundStyle(item.amount == nil ? palette.inkTertiary : (item.isCancelled ? palette.inkTertiary : palette.inkPrimary))
                        .fixedSize(horizontal: true, vertical: false)
                }

                HStack(alignment: .center, spacing: 8) {
                    VStack(alignment: .leading, spacing: 2) {
                        HStack(spacing: 6) {
                            Text(item.sourceSubject)
                                .plumeFont(PlumeTypography.caption)
                                .foregroundStyle(palette.inkSecondary)
                                .lineLimit(1)
                                .truncationMode(.tail)

                            Text("·")
                                .foregroundStyle(palette.inkTertiary)

                            Text(item.sourceSender)
                                .plumeFont(PlumeTypography.timestamp)
                                .foregroundStyle(palette.inkTertiary)
                                .lineLimit(1)
                                .truncationMode(.middle)
                        }

                        if let bilingualTranslation {
                            HStack(spacing: 4) {
                                Image(systemName: "sparkles")
                                    .font(.system(size: 9.5, weight: .semibold))
                                    .foregroundStyle(palette.accentAi)
                                Text("\(RenewalAiStudioL10n.string("renewal_ai.row.bilingual_prefix", localeCode: localeCode)): \(bilingualTranslation.translatedSubject)")
                                    .font(.system(size: 11))
                                    .foregroundStyle(palette.inkSecondary)
                                    .lineLimit(1)
                                    .truncationMode(.tail)
                            }
                        }
                    }

                    Spacer(minLength: 8)

                    actionButtonsRow
                }
            }
        }
        .opacity(item.isCancelled ? 0.68 : 1.0)
        .onHover { isHovered = $0 }
    }

    private var actionButtonsRow: some View {
        HStack(spacing: 6) {
            Button(action: onOpenEmail) {
                Label(RenewalRadarL10n.string("radar.action.open_email", localeCode: localeCode), systemImage: "envelope.open")
                    .lineLimit(1)
                    .fixedSize(horizontal: true, vertical: false)
            }
            .buttonStyle(SettingsActionButtonStyle(variant: .secondary, compact: true))

            Button(action: onCopyCancelDraft) {
                Label(RenewalRadarL10n.string("radar.action.copy_cancel_draft", localeCode: localeCode), systemImage: "doc.on.doc")
                    .lineLimit(1)
                    .fixedSize(horizontal: true, vertical: false)
            }
            .buttonStyle(SettingsActionButtonStyle(variant: .secondary, compact: true))

            Button(action: onAiNegotiate) {
                Label(RenewalAiStudioL10n.string("renewal_ai.row.negotiate", localeCode: localeCode), systemImage: "sparkles")
                    .lineLimit(1)
                    .fixedSize(horizontal: true, vertical: false)
            }
            .buttonStyle(SettingsActionButtonStyle(variant: .secondary, compact: true))
            .help(RenewalAiStudioL10n.string("renewal_ai.row.negotiate.help", localeCode: localeCode))

            Button(action: onToggleReviewed) {
                Text(RenewalRadarL10n.string(item.isReviewed ? "radar.action.unmark_reviewed" : "radar.action.mark_reviewed", localeCode: localeCode))
                    .lineLimit(1)
                    .fixedSize(horizontal: true, vertical: false)
            }
            .buttonStyle(SettingsActionButtonStyle(variant: .secondary, compact: true))
            .disabled(item.isCancelled)

            Button(action: onToggleCancelled) {
                Text(RenewalRadarL10n.string(item.isCancelled ? "radar.action.restore_active" : "radar.action.mark_cancelled", localeCode: localeCode))
                    .lineLimit(1)
                    .fixedSize(horizontal: true, vertical: false)
            }
            .buttonStyle(SettingsActionButtonStyle(variant: item.isCancelled ? .secondary : .destructive, compact: true))

            PlumeIconButton(
                systemImage: "eye.slash",
                helpText: RenewalRadarL10n.string("radar.action.dismiss", localeCode: localeCode),
                action: onDismiss
            )
        }
    }

    private func pill(_ text: String, fg: Color, bg: Color) -> some View {
        Text(text)
            .plumeFont(PlumeTypography.timestamp)
            .fontWeight(.medium)
            .foregroundStyle(fg)
            .padding(.horizontal, 7)
            .padding(.vertical, 2.5)
            .background(Capsule().fill(bg))
            .lineLimit(1)
            .fixedSize(horizontal: true, vertical: false)
    }
}
