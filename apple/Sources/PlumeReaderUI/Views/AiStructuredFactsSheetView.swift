import PlumeAppCore
import PlumeModels
import PlumeReaderKit
import SwiftUI

/// 780x580 Atelier Studio sheet for inspecting, filtering, verifying verbatim source quotes,
/// exporting Markdown briefs, creating action tasks, and snoozing deadlines.
package struct AiStructuredFactsSheetView: View {
    @Bindable package var store: AppStore
    package let detail: MessageDetail
    @Bindable package var controller: AiStructuredFactsController
    package let onAddActionTask: (String, String?, Date?) -> Void
    package let onSnoozeDeadline: (Date) -> Void
    package let onCopy: (String, String) -> Void

    @Environment(\.dismiss) var dismiss
    @Environment(\.openWindow) var openWindow
    @Environment(\.openSettings) private var openSettings
    @Environment(\.plumePalette) var palette
    @Environment(\.accessibilityReduceMotion) var reduceMotion

    @State private var selectedCategory: AiFactCategory
    @State private var searchQuery: String = ""
    @State private var expandedQuoteIds: Set<String> = []
    @State private var copiedItemIds: Set<String> = []
    @State var addedTaskItemIds: Set<String> = []
    @State private var snoozedItemIds: Set<String> = []
    @State var didCopyMarkdown: Bool = false
    @State var batchAddedCount: Int? = nil

    package init(
        store: AppStore,
        detail: MessageDetail,
        controller: AiStructuredFactsController,
        onAddActionTask: @escaping (String, String?, Date?) -> Void,
        onSnoozeDeadline: @escaping (Date) -> Void,
        onCopy: @escaping (String, String) -> Void
    ) {
        self.store = store
        self.detail = detail
        self.controller = controller
        self.onAddActionTask = onAddActionTask
        self.onSnoozeDeadline = onSnoozeDeadline
        self.onCopy = onCopy
        _selectedCategory = State(initialValue: controller.preferredSheetCategory)
    }

    var messageId: String { detail.summary.id }
    var localeCode: String { store.effectiveLocaleCode }
    var report: AiStructuredFactsReport? { controller.report(for: messageId) }
    var isLoading: Bool { controller.isLoading(for: messageId) }
    private var errorMessage: String? { controller.error(for: messageId) }

    func s(_ key: String) -> String {
        AiStructuredFactsL10n.string(key, localeCode: localeCode)
    }

    package var body: some View {
        VStack(spacing: 0) {
            headerBar
            Rectangle().fill(palette.borderSubtle).frame(height: 1)

            if isLoading && report == nil {
                streamingLoadingState
            } else if let errorMessage, report == nil {
                errorState(errorMessage)
            } else if let report {
                filterAndSearchBar(report)
                Rectangle().fill(palette.borderSubtle).frame(height: 1)
                if !report.isEmpty {
                    streamingActionToolbar(report: report)
                    Rectangle().fill(palette.borderSubtle).frame(height: 1)
                }
                reportContentScroll(report)
            } else if controller.liveState(for: messageId)?.wasCanceled == true {
                canceledEmptyState
            } else {
                streamingLoadingState
            }
        }
        .frame(width: 780, height: 580)
        .background(palette.canvasDetail)
        .task(id: messageId) {
            batchAddedCount = nil
            let wasCanceled = controller.liveState(for: messageId)?.wasCanceled == true
            if controller.report(for: messageId) == nil
                && !isLoading
                && !wasCanceled
                && controller.error(for: messageId) == nil
            {
                await controller.extract(detail: detail, store: store)
            }
        }
    }

    // MARK: - Filter & Search Bar

    private func filterAndSearchBar(_ report: AiStructuredFactsReport) -> some View {
        VStack(spacing: PlumeMetrics.space2) {
            HStack(spacing: PlumeMetrics.space2) {
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 6) {
                        ForEach(AiFactCategory.allCases) { category in
                            categoryTabPill(category, count: report.count(for: category))
                        }
                    }
                }

                Spacer(minLength: PlumeMetrics.space2)

                HStack(spacing: 6) {
                    Image(systemName: "magnifyingglass")
                        .font(.system(size: 11, weight: .medium))
                        .foregroundStyle(palette.inkTertiary)
                    TextField(s("facts.sheet.search_placeholder"), text: $searchQuery)
                        .textFieldStyle(.plain)
                        .plumeFont(PlumeTypography.caption)
                        .foregroundStyle(palette.inkPrimary)
                    if !searchQuery.isEmpty {
                        Button {
                            searchQuery = ""
                        } label: {
                            Image(systemName: "xmark.circle.fill")
                                .font(.system(size: 11))
                                .foregroundStyle(palette.inkTertiary)
                        }
                        .buttonStyle(.plain)
                    }
                }
                .padding(.horizontal, 9)
                .padding(.vertical, 5)
                .frame(width: 220)
                .background(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm).fill(palette.surfaceSubtle))
                .overlay(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm).strokeBorder(palette.borderSubtle, lineWidth: 1))
            }
        }
        .padding(.horizontal, PlumeMetrics.space4)
        .padding(.vertical, PlumeMetrics.space2 + 2)
        .background(palette.canvasDetail)
    }

    private func categoryTabPill(_ category: AiFactCategory, count: Int) -> some View {
        let isSelected = selectedCategory == category
        let tint = categoryTint(category)
        return Button {
            PlumeMotion.perform(PlumeMotion.snappy, reduceMotion: reduceMotion) {
                selectedCategory = category
            }
        } label: {
            HStack(spacing: 5) {
                Image(systemName: category.systemImage)
                    .font(.system(size: 10.5, weight: .semibold))
                    .foregroundStyle(isSelected ? palette.inkOnAccent : tint)
                Text(category.localizedTitle(localeCode: localeCode))
                    .plumeFont(PlumeTypography.caption)
                    .fontWeight(isSelected ? .semibold : .medium)
                Text("\(count)")
                    .plumeFont(PlumeTypography.badgeCount)
                    .opacity(0.88)
            }
            .foregroundStyle(isSelected ? palette.inkOnAccent : palette.inkPrimary)
            .padding(.horizontal, 9.5)
            .padding(.vertical, 5)
            .background(Capsule().fill(isSelected ? tint : palette.surfaceCard))
            .overlay(Capsule().strokeBorder(isSelected ? Color.clear : palette.borderSubtle, lineWidth: 1))
        }
        .buttonStyle(PlumePressButtonStyle())
    }

    // MARK: - Content Scroll

    private func reportContentScroll(_ report: AiStructuredFactsReport) -> some View {
        let q = searchQuery.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        let commitments = filteredCommitments(report.commitments, query: q)
        let deadlines = filteredDeadlines(report.deadlines, query: q)
        let costs = filteredCosts(report.costs, query: q)
        let clauses = filteredClauses(report.contractClauses, query: q)
        let tracking = filteredTracking(report.trackingIdentifiers, query: q)

        let showCommitments = (selectedCategory == .all || selectedCategory == .commitments) && !commitments.isEmpty
        let showDeadlines = (selectedCategory == .all || selectedCategory == .deadlines) && !deadlines.isEmpty
        let showCosts = (selectedCategory == .all || selectedCategory == .costs) && !costs.isEmpty
        let showClauses = (selectedCategory == .all || selectedCategory == .clauses) && !clauses.isEmpty
        let showTracking = (selectedCategory == .all || selectedCategory == .tracking) && !tracking.isEmpty
        let hasAnyVisible = showCommitments || showDeadlines || showCosts || showClauses || showTracking

        return ScrollView {
            VStack(alignment: .leading, spacing: PlumeMetrics.space4) {
                if isLoading || (controller.liveState(for: messageId)?.hasVisibleTraceOrTelemetry == true) {
                    streamingBannerSection
                }

                if !report.executiveBrief.isEmpty && selectedCategory == .all && q.isEmpty {
                    executiveBriefBanner(report.executiveBrief)
                }

                if report.isEmpty {
                    emptyPlaceholder(
                        icon: "doc.text.magnifyingglass",
                        title: s("facts.sheet.empty_report_title"),
                        subtitle: s("facts.sheet.empty_report_subtitle")
                    )
                } else if !hasAnyVisible {
                    emptyPlaceholder(
                        icon: "line.3.horizontal.decrease.circle",
                        title: s("facts.sheet.empty_filter_title"),
                        subtitle: s("facts.sheet.empty_filter_subtitle")
                    )
                } else {
                    if showCommitments {
                        sectionBlock(category: .commitments, count: commitments.count) {
                            ForEach(commitments) { item in
                                commitmentCard(item)
                            }
                        }
                    }
                    if showDeadlines {
                        sectionBlock(category: .deadlines, count: deadlines.count) {
                            ForEach(deadlines) { item in
                                deadlineCard(item)
                            }
                        }
                    }
                    if showCosts {
                        sectionBlock(category: .costs, count: costs.count) {
                            ForEach(costs) { item in
                                costCard(item)
                            }
                        }
                    }
                    if showClauses {
                        sectionBlock(category: .clauses, count: clauses.count) {
                            ForEach(clauses) { item in
                                clauseCard(item)
                            }
                        }
                    }
                    if showTracking {
                        sectionBlock(category: .tracking, count: tracking.count) {
                            ForEach(tracking) { item in
                                trackingCard(item)
                            }
                        }
                    }
                }
            }
            .padding(PlumeMetrics.space4)
            .frame(maxWidth: .infinity, alignment: .leading)
        }
    }

    private func executiveBriefBanner(_ brief: String) -> some View {
        PlumeGlassCard(
            cornerRadius: PlumeMetrics.radiusMd,
            padding: EdgeInsets(top: 10, leading: 14, bottom: 10, trailing: 14),
            elevation: .card,
            accentBarColor: palette.accentAi,
            tint: palette.accentAi
        ) {
            VStack(alignment: .leading, spacing: 4) {
                Text(s("facts.sheet.executive_brief"))
                    .plumeFont(PlumeTypography.sectionHeader)
                    .foregroundStyle(palette.accentAi)
                Text(brief)
                    .plumeFont(PlumeTypography.callout)
                    .foregroundStyle(palette.inkPrimary)
                    .textSelection(.enabled)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
    }

    private func sectionBlock<Content: View>(
        category: AiFactCategory,
        count: Int,
        @ViewBuilder content: () -> Content
    ) -> some View {
        let tint = categoryTint(category)
        return VStack(alignment: .leading, spacing: PlumeMetrics.space2) {
            HStack(spacing: 6) {
                Image(systemName: category.systemImage)
                    .font(.system(size: 11.5, weight: .semibold))
                    .foregroundStyle(tint)
                Text(category.localizedTitle(localeCode: localeCode))
                    .plumeFont(PlumeTypography.sectionHeader)
                    .foregroundStyle(palette.inkSecondary)
                Text("\(count)")
                    .plumeFont(PlumeTypography.badgeCount)
                    .foregroundStyle(tint)
                    .padding(.horizontal, 6)
                    .padding(.vertical, 1.5)
                    .background(Capsule().fill(categorySoftTint(category)))
            }

            VStack(spacing: PlumeMetrics.space2) {
                content()
            }
        }
    }

    // MARK: - Dimension Cards

    private func commitmentCard(_ item: AiCommitmentItem) -> some View {
        let statusTint: Color = switch item.status {
        case .confirmed: palette.accentSuccess
        case .atRisk: palette.accentDanger
        case .pending: palette.accentAi
        }
        let statusSoft: Color = switch item.status {
        case .confirmed: palette.accentSuccessSoft
        case .atRisk: palette.accentDangerSoft
        case .pending: palette.accentAiSoft
        }
        return factCardContainer(
            id: item.id,
            quote: item.sourceQuote,
            badges: {
                tagBadge(item.status.localizedTitle(localeCode: localeCode), fg: statusTint, bg: statusSoft)
                tagBadge(AiStructuredFactsL10n.formatted("facts.sheet.owner_label", localeCode: localeCode, item.owner), fg: palette.inkSecondary, bg: palette.surfaceSubtle)
                if item.counterparty != "—" {
                    tagBadge(AiStructuredFactsL10n.formatted("facts.sheet.counterparty_label", localeCode: localeCode, item.counterparty), fg: palette.inkSecondary, bg: palette.surfaceSubtle)
                }
                if let due = item.dueHint {
                    tagBadge(due, fg: palette.accentWarning, bg: palette.accentWarningSoft)
                }
            },
            bodyContent: {
                Text(item.summary)
                    .plumeFont(PlumeTypography.callout)
                    .foregroundStyle(palette.inkPrimary)
                    .textSelection(.enabled)
            },
            actions: {
                addTaskActionButton(
                    itemId: item.id,
                    title: "\(item.owner): \(item.summary)",
                    dueHint: item.dueHint,
                    dueDate: item.dueHint.map { AiStructuredFactsEngine.parseDeadlineDate(isoHint: nil, dateText: $0) }
                )
                copyActionButton(itemId: item.id, value: item.summary)
            }
        )
    }

    private func deadlineCard(_ item: AiDeadlineItem) -> some View {
        let (fg, bg) = severityColors(item.urgency)
        let targetDate = AiStructuredFactsEngine.parseDeadlineDate(isoHint: item.isoDateHint, dateText: item.dateText)
        let didSnooze = snoozedItemIds.contains(item.id)

        return factCardContainer(
            id: item.id,
            quote: item.sourceQuote,
            badges: {
                tagBadge(item.urgency.localizedTitle(localeCode: localeCode), fg: fg, bg: bg)
                tagBadge(item.dateText, fg: palette.accentPrimary, bg: palette.accentPrimarySoft)
                if let owner = item.owner {
                    tagBadge(AiStructuredFactsL10n.formatted("facts.sheet.owner_label", localeCode: localeCode, owner), fg: palette.inkSecondary, bg: palette.surfaceSubtle)
                }
            },
            bodyContent: {
                Text(item.title)
                    .plumeFont(PlumeTypography.callout)
                    .fontWeight(.medium)
                    .foregroundStyle(palette.inkPrimary)
                    .textSelection(.enabled)
            },
            actions: {
                PlumeSubtlePillButton(
                    title: s(didSnooze ? "facts.sheet.snoozed" : "facts.sheet.snooze_deadline"),
                    systemImage: didSnooze ? "checkmark" : "clock",
                    prominentTint: didSnooze ? palette.accentSuccess : nil,
                    horizontalPadding: 8
                ) {
                    onSnoozeDeadline(targetDate)
                    snoozedItemIds.insert(item.id)
                }
                addTaskActionButton(itemId: item.id, title: item.title, dueHint: item.dateText, dueDate: targetDate)
                copyActionButton(itemId: item.id, value: "\(item.title) — \(item.dateText)")
            }
        )
    }

    private func costCard(_ item: AiCostFactItem) -> some View {
        factCardContainer(
            id: item.id,
            quote: item.sourceQuote,
            badges: {
                tagBadge(item.category.localizedTitle(localeCode: localeCode), fg: palette.accentSuccess, bg: palette.accentSuccessSoft)
                if let currency = item.currency {
                    tagBadge(currency, fg: palette.inkSecondary, bg: palette.surfaceSubtle)
                }
                if let due = item.dueHint {
                    tagBadge(AiStructuredFactsL10n.formatted("facts.sheet.due_label", localeCode: localeCode, due), fg: palette.accentWarning, bg: palette.accentWarningSoft)
                }
            },
            bodyContent: {
                HStack(alignment: .firstTextBaseline, spacing: PlumeMetrics.space3) {
                    Text(item.amountDisplay)
                        .font(.system(size: 16, weight: .bold, design: .monospaced))
                        .foregroundStyle(palette.accentSuccess)
                        .textSelection(.enabled)
                    Text(item.label)
                        .plumeFont(PlumeTypography.callout)
                        .foregroundStyle(palette.inkPrimary)
                        .textSelection(.enabled)
                }
            },
            actions: {
                addTaskActionButton(
                    itemId: item.id,
                    title: "\(item.label) (\(item.amountDisplay))",
                    dueHint: item.dueHint,
                    dueDate: item.dueHint.map { AiStructuredFactsEngine.parseDeadlineDate(isoHint: nil, dateText: $0) }
                )
                copyActionButton(itemId: item.id, value: item.amountDisplay)
            }
        )
    }

    private func clauseCard(_ item: AiContractClauseItem) -> some View {
        let (fg, bg) = severityColors(item.severity)
        return factCardContainer(
            id: item.id,
            quote: item.sourceQuote,
            badges: {
                tagBadge(item.severity.localizedTitle(localeCode: localeCode), fg: fg, bg: bg)
                tagBadge(item.clauseType.localizedTitle(localeCode: localeCode), fg: palette.accentAi, bg: palette.accentAiSoft)
            },
            bodyContent: {
                VStack(alignment: .leading, spacing: 4) {
                    Text(item.title)
                        .plumeFont(PlumeTypography.callout)
                        .fontWeight(.semibold)
                        .foregroundStyle(palette.inkPrimary)
                    Text(item.plainExplanation)
                        .plumeFont(PlumeTypography.caption)
                        .foregroundStyle(palette.inkSecondary)
                        .textSelection(.enabled)
                }
            },
            actions: {
                addTaskActionButton(
                    itemId: item.id,
                    title: "[\(item.clauseType.localizedTitle(localeCode: localeCode))] \(item.title)",
                    dueHint: nil,
                    dueDate: nil
                )
                copyActionButton(itemId: item.id, value: "\(item.title): \(item.plainExplanation)")
            }
        )
    }

    private func trackingCard(_ item: AiTrackingIdentifierItem) -> some View {
        factCardContainer(
            id: item.id,
            quote: item.sourceQuote,
            badges: {
                tagBadge(item.kind.localizedTitle(localeCode: localeCode), fg: palette.accentOtp, bg: palette.accentOtpSoft)
                if let sys = item.carrierOrSystem {
                    tagBadge(AiStructuredFactsL10n.formatted("facts.sheet.carrier_label", localeCode: localeCode, sys), fg: palette.inkSecondary, bg: palette.surfaceSubtle)
                }
                if let status = item.statusHint {
                    tagBadge(status, fg: palette.accentPrimary, bg: palette.accentPrimarySoft)
                }
            },
            bodyContent: {
                Text(item.code)
                    .font(.system(size: 14, weight: .bold, design: .monospaced))
                    .foregroundStyle(palette.inkPrimary)
                    .textSelection(.enabled)
            },
            actions: {
                copyActionButton(itemId: item.id, value: item.code)
            }
        )
    }

    // MARK: - Reusable Card Container & Controls

    private func factCardContainer<Badges: View, BodyContent: View, Actions: View>(
        id: String,
        quote: String?,
        @ViewBuilder badges: () -> Badges,
        @ViewBuilder bodyContent: () -> BodyContent,
        @ViewBuilder actions: () -> Actions
    ) -> some View {
        let quoteExpanded = expandedQuoteIds.contains(id)
        let hasQuote = quote.map { !$0.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty } ?? false

        return VStack(alignment: .leading, spacing: PlumeMetrics.space2) {
            HStack(alignment: .top, spacing: PlumeMetrics.space2) {
                VStack(alignment: .leading, spacing: 6) {
                    PlumeFlowLayout(horizontalSpacing: 6, verticalSpacing: 4) {
                        badges()
                    }
                    bodyContent()
                }

                Spacer(minLength: PlumeMetrics.space2)

                HStack(spacing: 6) {
                    actions()
                }
            }

            if hasQuote, let quote {
                HStack(spacing: 6) {
                    Button {
                        PlumeMotion.perform(PlumeMotion.snappy, reduceMotion: reduceMotion) {
                            if quoteExpanded {
                                expandedQuoteIds.remove(id)
                            } else {
                                expandedQuoteIds.insert(id)
                            }
                        }
                    } label: {
                        HStack(spacing: 4) {
                            Image(systemName: quoteExpanded ? "chevron.down" : "quote.opening")
                                .font(.system(size: 9.5, weight: .semibold))
                            Text(s(quoteExpanded ? "facts.sheet.hide_quote" : "facts.sheet.show_quote"))
                                .plumeFont(PlumeTypography.timestamp)
                                .fontWeight(.medium)
                        }
                        .foregroundStyle(palette.inkTertiary)
                    }
                    .buttonStyle(.plain)
                }

                if quoteExpanded {
                    Text("“\(quote)”")
                        .plumeFont(PlumeTypography.caption)
                        .italic()
                        .foregroundStyle(palette.inkSecondary)
                        .textSelection(.enabled)
                        .padding(.horizontal, 10)
                        .padding(.vertical, 6)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .background(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm).fill(palette.surfaceSubtle))
                        .overlay(alignment: .leading) {
                            RoundedRectangle(cornerRadius: 1.5)
                                .fill(palette.accentAi.opacity(0.6))
                                .frame(width: 2.5)
                                .padding(.vertical, 4)
                        }
                }
            }
        }
        .padding(12)
        .background(PlumeMetrics.roundedShape(PlumeMetrics.radiusMd).fill(palette.surfaceCard))
        .overlay(PlumeMetrics.roundedShape(PlumeMetrics.radiusMd).strokeBorder(palette.borderSubtle, lineWidth: 1))
    }

    private func addTaskActionButton(itemId: String, title: String, dueHint: String?, dueDate: Date?) -> some View {
        let added = addedTaskItemIds.contains(itemId)
        return PlumeSubtlePillButton(
            title: s(added ? "facts.sheet.added_task" : "facts.sheet.add_task"),
            systemImage: added ? "checkmark" : "plus.circle",
            prominentTint: added ? palette.accentSuccess : nil,
            horizontalPadding: 8
        ) {
            onAddActionTask(title, dueHint, dueDate)
            addedTaskItemIds.insert(itemId)
        }
    }

    private func copyActionButton(itemId: String, value: String) -> some View {
        let copied = copiedItemIds.contains(itemId)
        return PlumeSubtlePillButton(
            title: s(copied ? "facts.sheet.copied" : "facts.sheet.copy_value"),
            systemImage: copied ? "checkmark" : "doc.on.doc",
            prominentTint: copied ? palette.accentPrimary : nil,
            horizontalPadding: 8
        ) {
            onCopy(value, s("facts.toast.copied_value"))
            copiedItemIds.insert(itemId)
        }
    }

    private func tagBadge(_ text: String, fg: Color, bg: Color) -> some View {
        Text(text)
            .plumeFont(PlumeTypography.timestamp)
            .fontWeight(.medium)
            .foregroundStyle(fg)
            .padding(.horizontal, 7)
            .padding(.vertical, 2)
            .background(Capsule().fill(bg))
            .fixedSize()
    }

    // MARK: - States & Filtering

    private var streamingLoadingState: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: PlumeMetrics.space4) {
                streamingBannerSection
            }
            .padding(PlumeMetrics.space4)
            .frame(maxWidth: .infinity, alignment: .leading)
        }
    }

    private var canceledEmptyState: some View {
        VStack(alignment: .leading, spacing: PlumeMetrics.space4) {
            streamingBannerSection
            HStack {
                Spacer()
                PlumeSubtlePillButton(
                    title: s("facts.action.retry"),
                    systemImage: "arrow.clockwise",
                    prominentTint: palette.accentPrimary
                ) {
                    Task { await controller.extract(detail: detail, store: store, forceRefresh: true) }
                }
                Spacer()
            }
            Spacer()
        }
        .padding(PlumeMetrics.space4)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    private func errorState(_ message: String) -> some View {
        let isDemoActive = store.isDemoMode || store.launchDemoMode || CommandLine.arguments.contains("--demo")
        let isAiDisabled = !store.settings.ai.enabled && !isDemoActive
        return VStack(spacing: PlumeMetrics.space3) {
            if controller.liveState(for: messageId)?.hasVisibleTraceOrTelemetry == true {
                streamingBannerSection
            }
            Image(systemName: isAiDisabled ? "sparkles" : "exclamationmark.triangle.fill")
                .font(.system(size: 28, weight: .medium))
                .foregroundStyle(isAiDisabled ? palette.accentAi : palette.accentDanger)
            Text(message)
                .plumeFont(PlumeTypography.callout)
                .foregroundStyle(palette.inkSecondary)
                .multilineTextAlignment(.center)
                .frame(maxWidth: 420)
            if isAiDisabled {
                PlumeSubtlePillButton(title: s("facts.action.open_ai_settings"), prominentTint: palette.accentPrimary) {
                    dismiss()
                    store.selectedSettingsTab = .ai
                    openSettings()
                }
            } else {
                PlumeSubtlePillButton(title: s("facts.action.retry"), prominentTint: palette.accentPrimary) {
                    Task { await controller.extract(detail: detail, store: store, forceRefresh: true) }
                }
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .padding(PlumeMetrics.space6)
    }

    private func emptyPlaceholder(icon: String, title: String, subtitle: String) -> some View {
        VStack(spacing: PlumeMetrics.space2) {
            Image(systemName: icon)
                .font(.system(size: 26, weight: .medium))
                .foregroundStyle(palette.inkTertiary)
            Text(title)
                .plumeFont(PlumeTypography.cardTitle)
                .foregroundStyle(palette.inkPrimary)
            Text(subtitle)
                .plumeFont(PlumeTypography.caption)
                .foregroundStyle(palette.inkSecondary)
                .multilineTextAlignment(.center)
                .frame(maxWidth: 380)
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, PlumeMetrics.space8)
    }

    private func severityColors(_ severity: AiFactSeverity) -> (Color, Color) {
        switch severity {
        case .high: return (palette.accentDanger, palette.accentDangerSoft)
        case .medium: return (palette.accentWarning, palette.accentWarningSoft)
        case .low: return (palette.accentSuccess, palette.accentSuccessSoft)
        }
    }

    private func categoryTint(_ category: AiFactCategory) -> Color {
        switch category {
        case .all: return palette.accentPrimary
        case .commitments: return palette.accentAi
        case .deadlines: return palette.accentWarning
        case .costs: return palette.accentSuccess
        case .clauses: return palette.accentDanger
        case .tracking: return palette.accentOtp
        }
    }

    private func categorySoftTint(_ category: AiFactCategory) -> Color {
        switch category {
        case .all: return palette.accentPrimarySoft
        case .commitments: return palette.accentAiSoft
        case .deadlines: return palette.accentWarningSoft
        case .costs: return palette.accentSuccessSoft
        case .clauses: return palette.accentDangerSoft
        case .tracking: return palette.accentOtpSoft
        }
    }

    private func matches(_ q: String, fields: String?...) -> Bool {
        guard !q.isEmpty else { return true }
        return fields.compactMap { $0?.lowercased() }.contains { $0.contains(q) }
    }

    private func filteredCommitments(_ items: [AiCommitmentItem], query: String) -> [AiCommitmentItem] {
        items.filter { matches(query, fields: $0.owner, $0.counterparty, $0.summary, $0.dueHint, $0.sourceQuote) }
    }

    private func filteredDeadlines(_ items: [AiDeadlineItem], query: String) -> [AiDeadlineItem] {
        items.filter { matches(query, fields: $0.title, $0.dateText, $0.isoDateHint, $0.owner, $0.sourceQuote) }
    }

    private func filteredCosts(_ items: [AiCostFactItem], query: String) -> [AiCostFactItem] {
        items.filter { matches(query, fields: $0.label, $0.amountDisplay, $0.currency, $0.dueHint, $0.sourceQuote) }
    }

    private func filteredClauses(_ items: [AiContractClauseItem], query: String) -> [AiContractClauseItem] {
        items.filter { matches(query, fields: $0.title, $0.plainExplanation, $0.clauseType.rawValue, $0.sourceQuote) }
    }

    private func filteredTracking(_ items: [AiTrackingIdentifierItem], query: String) -> [AiTrackingIdentifierItem] {
        items.filter { matches(query, fields: $0.code, $0.carrierOrSystem, $0.statusHint, $0.sourceQuote) }
    }
}
