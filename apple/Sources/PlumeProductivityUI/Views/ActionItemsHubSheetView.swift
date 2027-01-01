import PlumeModels
import PlumeAppCore
import PlumeProductivityKit
import SwiftUI

package struct ActionItemsHubSheetView: View {
    @Bindable package var store: AppStore
    @Environment(\.dismiss) private var dismiss
    @Environment(\.plumePalette) private var palette
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    @State private var allEntries: [ActionHubEntry] = []
    @State private var activeFilter: ActionItemFilter = .open
    @State private var searchQuery: String = ""
    @State private var activeSort: ActionItemSort = .urgency
    @State private var quickAddTitle: String = ""
    @State private var quickAddDueHint: String = ""
    @State private var hoveredEntryId: String? = nil
    @State private var isExporting: Bool = false
    @State private var exportFeedback: RemindersExportResult? = nil
    @State private var justCopiedMarkdown: Bool = false
    @State private var copyResetTask: Task<Void, Never>? = nil

    private var localeCode: String { store.effectiveLocaleCode }
    private var isDemoActive: Bool { store.isDemoMode || store.launchDemoMode }

    private var taskStore: EmailActionTaskStore {
        EmailActionTaskStore(storageURL: EmailActionTaskStore.defaultStorageURL(isDemoMode: isDemoActive))
    }

    private var summary: ActionHubSummary { ActionItemsHubEngine.summarize(allEntries) }

    private var displayedEntries: [ActionHubEntry] {
        ActionItemsHubEngine.filterAndSort(allEntries, filter: activeFilter, query: searchQuery, sort: activeSort)
    }

    private var isShowingDemoSamples: Bool { allEntries.contains(where: \.isDemoEntry) }
    private var pendingExportEntries: [ActionHubEntry] {
        displayedEntries.filter { !$0.task.isCompleted && !$0.task.exportedToReminders }
    }


    package init(
        store: AppStore
    ) {
        self.store = store
    }
    package var body: some View {
        VStack(spacing: 0) {
            headerBar
            Rectangle().fill(palette.borderSubtle).frame(height: 1)

            VStack(spacing: PlumeMetrics.space3) {
                kpiStrip
                controlsRow
                quickAddBar
                entriesContent
            }
            .padding(PlumeMetrics.space4)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .background(palette.canvasDetail)

            if let exportFeedback {
                feedbackBanner(exportFeedback)
                    .padding(.horizontal, PlumeMetrics.space4)
                    .padding(.bottom, PlumeMetrics.space2)
                    .background(palette.canvasDetail)
                    .transition(PlumeMotion.revealTransition(edge: .bottom, reduceMotion: reduceMotion))
            }

            Rectangle().fill(palette.borderSubtle).frame(height: 1)
            footerBar
        }
        .frame(width: 820, height: 580)
        .background(palette.canvasDetail)
        .onAppear { reloadEntries() }
        .onDisappear {
            copyResetTask?.cancel()
            copyResetTask = nil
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
                Image(systemName: "checklist")
                    .font(.system(size: 13, weight: .semibold))
                    .foregroundStyle(palette.accentPrimary)
            }
            .frame(width: 30, height: 30)

            VStack(alignment: .leading, spacing: 2) {
                HStack(spacing: 7) {
                    Text(ActionItemsHubL10n.string("hub.sheet.title", localeCode: localeCode))
                        .plumeFont(PlumeTypography.cardTitle)
                        .foregroundStyle(palette.inkPrimary)
                        .lineLimit(1)

                    Text(ActionItemsHubL10n.format("hub.sheet.count_badge", localeCode: localeCode, Int64(summary.openCount)))
                        .font(.system(size: 10.5, weight: .semibold).monospacedDigit())
                        .foregroundStyle(palette.accentPrimary)
                        .padding(.horizontal, 7)
                        .padding(.vertical, 2)
                        .background(Capsule().fill(palette.accentPrimarySoft))
                        .fixedSize(horizontal: true, vertical: false)

                    if isShowingDemoSamples {
                        Text(ActionItemsHubL10n.string("hub.sheet.demo_badge", localeCode: localeCode))
                            .font(.system(size: 10, weight: .semibold))
                            .foregroundStyle(palette.accentAi)
                            .padding(.horizontal, 7)
                            .padding(.vertical, 2)
                            .background(Capsule().fill(palette.accentAiSoft))
                            .fixedSize(horizontal: true, vertical: false)
                    }
                }

                Text(ActionItemsHubL10n.string("hub.sheet.subtitle", localeCode: localeCode))
                    .plumeFont(PlumeTypography.caption)
                    .foregroundStyle(palette.inkSecondary)
                    .lineLimit(1)
            }

            Spacer(minLength: PlumeMetrics.space2)

            Button {
                PlumeMotion.perform(PlumeMotion.snappy, reduceMotion: reduceMotion) { reloadEntries() }
            } label: {
                Image(systemName: "arrow.clockwise")
                    .font(.system(size: 11.5, weight: .medium))
                    .foregroundStyle(palette.inkSecondary)
                    .frame(width: 26, height: 26)
                    .background(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm).fill(palette.surfaceCard))
                    .overlay(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm).strokeBorder(palette.borderSubtle, lineWidth: 1))
            }
            .buttonStyle(PlumePressButtonStyle())
            .focusEffectDisabled()
            .help(ActionItemsHubL10n.string("hub.sheet.refresh", localeCode: localeCode))
            .accessibilityLabel(ActionItemsHubL10n.string("hub.sheet.refresh", localeCode: localeCode))

            Button { dismiss() } label: {
                Text(ActionItemsHubL10n.string("hub.sheet.close", localeCode: localeCode))
                    .plumeFont(PlumeTypography.caption)
                    .fontWeight(.medium)
                    .foregroundStyle(palette.inkPrimary)
                    .lineLimit(1)
                    .padding(.horizontal, 12)
                    .padding(.vertical, 5)
                    .background(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm).fill(palette.surfaceCard))
                    .overlay(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm).strokeBorder(palette.borderSubtle, lineWidth: 1))
            }
            .buttonStyle(PlumePressButtonStyle())
            .focusEffectDisabled()
            .fixedSize(horizontal: true, vertical: false)
            .keyboardShortcut(.escape, modifiers: [])
        }
        .padding(.horizontal, PlumeMetrics.space4)
        .padding(.vertical, PlumeMetrics.space3)
        .background(palette.canvasDetail)
    }

    // MARK: - KPI Strip

    private var kpiStrip: some View {
        HStack(spacing: PlumeMetrics.space2 + 2) {
            kpiCard("hub.kpi.overdue", count: summary.overdueCount, icon: "exclamationmark.circle.fill", tint: palette.accentDanger, softTint: palette.accentDangerSoft, filter: .overdue)
            kpiCard("hub.kpi.due_today", count: summary.dueTodayCount, icon: "sun.max.fill", tint: palette.accentWarning, softTint: palette.accentWarningSoft, filter: .dueToday)
            kpiCard("hub.kpi.due_this_week", count: summary.dueThisWeekCount, icon: "calendar", tint: palette.accentPrimary, softTint: palette.accentPrimarySoft, filter: .dueThisWeek)
            kpiCard("hub.kpi.open", count: summary.openCount, icon: "tray.full.fill", tint: palette.inkPrimary, softTint: palette.surfaceSubtle, filter: .open)
            kpiCard("hub.kpi.completed", count: summary.completedCount, icon: "checkmark.circle.fill", tint: palette.accentSuccess, softTint: palette.accentSuccessSoft, filter: .completed)
        }
    }

    private func kpiCard(_ key: String, count: Int, icon: String, tint: Color, softTint: Color, filter: ActionItemFilter) -> some View {
        let isActive = activeFilter == filter
        let shape = PlumeMetrics.roundedShape(PlumeMetrics.radiusMd)
        return Button {
            PlumeMotion.perform(PlumeMotion.snappy, reduceMotion: reduceMotion) {
                activeFilter = isActive ? .all : filter
            }
        } label: {
            HStack(spacing: PlumeMetrics.space2) {
                ZStack {
                    PlumeMetrics.roundedShape(PlumeMetrics.radiusSm).fill(softTint)
                    Image(systemName: icon)
                        .font(.system(size: 12, weight: .semibold))
                        .foregroundStyle(tint)
                }
                .frame(width: 28, height: 28)

                VStack(alignment: .leading, spacing: 1) {
                    Text("\(count)")
                        .font(.system(size: 16, weight: .semibold, design: .rounded).monospacedDigit())
                        .foregroundStyle(palette.inkPrimary)
                    Text(ActionItemsHubL10n.string(key, localeCode: localeCode))
                        .plumeFont(PlumeTypography.caption)
                        .foregroundStyle(palette.inkSecondary)
                        .lineLimit(1)
                }
                Spacer(minLength: 0)
            }
            .padding(.horizontal, 10)
            .padding(.vertical, 8)
            .background(shape.fill(isActive ? softTint.opacity(palette.isDark ? 0.45 : 0.75) : palette.surfaceCard))
            .overlay(shape.strokeBorder(isActive ? tint.opacity(palette.isDark ? 0.55 : 0.42) : palette.borderSubtle, lineWidth: isActive ? 1.25 : 1))
        }
        .buttonStyle(PlumePressButtonStyle())
        .focusEffectDisabled()
        .frame(maxWidth: .infinity)
    }

    // MARK: - Search, Filter & Sort Controls

    private var controlsRow: some View {
        HStack(spacing: PlumeMetrics.space2) {
            HStack(spacing: 6) {
                Image(systemName: "magnifyingglass")
                    .font(.system(size: 11.5, weight: .medium))
                    .foregroundStyle(palette.inkTertiary)
                TextField(ActionItemsHubL10n.string("hub.search.placeholder", localeCode: localeCode), text: $searchQuery)
                    .textFieldStyle(.plain)
                    .plumeFont(PlumeTypography.callout)
                    .foregroundStyle(palette.inkPrimary)
                if !searchQuery.isEmpty {
                    PlumeIconButton(
                        systemImage: "xmark.circle.fill",
                        size: 18,
                        iconSize: 11,
                        helpText: ActionItemsHubL10n.string("hub.search.clear", localeCode: localeCode),
                        accessibilityLabelText: ActionItemsHubL10n.string("hub.search.clear", localeCode: localeCode)
                    ) { searchQuery = "" }
                }
            }
            .padding(.horizontal, 9)
            .padding(.vertical, 5.5)
            .frame(minWidth: 205, maxWidth: 250)
            .background(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm + 2).fill(palette.surfaceCard))
            .overlay(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm + 2).strokeBorder(palette.borderSubtle, lineWidth: 1))

            HStack(spacing: 3) {
                ForEach(ActionItemFilter.allCases) { filter in
                    let isSelected = activeFilter == filter
                    Button {
                        PlumeMotion.perform(PlumeMotion.snappy, reduceMotion: reduceMotion) { activeFilter = filter }
                    } label: {
                        Text(filter.localizedTitle(localeCode: localeCode))
                            .plumeFont(PlumeTypography.caption)
                            .fontWeight(isSelected ? .semibold : .medium)
                            .foregroundStyle(isSelected ? palette.accentPrimary : palette.inkSecondary)
                            .lineLimit(1)
                            .padding(.horizontal, 8)
                            .padding(.vertical, 4)
                            .background(Capsule().fill(isSelected ? palette.accentPrimarySoft : Color.clear))
                            .overlay(Capsule().strokeBorder(isSelected ? palette.accentPrimary.opacity(0.32) : Color.clear, lineWidth: 0.75))
                    }
                    .buttonStyle(PlumePressButtonStyle())
                    .focusEffectDisabled()
                    .fixedSize(horizontal: true, vertical: false)
                }
            }
            .padding(2.5)
            .background(Capsule().fill(palette.surfaceSubtle))
            .overlay(Capsule().strokeBorder(palette.borderSubtle, lineWidth: 1))

            Spacer(minLength: 4)

            Menu {
                ForEach(ActionItemSort.allCases) { sort in
                    Button { activeSort = sort } label: {
                        if activeSort == sort {
                            Label(sort.localizedTitle(localeCode: localeCode), systemImage: "checkmark")
                        } else {
                            Text(sort.localizedTitle(localeCode: localeCode))
                        }
                    }
                }
            } label: {
                HStack(spacing: 4) {
                    Image(systemName: "arrow.up.arrow.down").font(.system(size: 10.5, weight: .medium))
                    Text(activeSort.localizedTitle(localeCode: localeCode))
                        .plumeFont(PlumeTypography.caption)
                        .fontWeight(.medium)
                        .lineLimit(1)
                }
                .foregroundStyle(palette.inkPrimary)
                .padding(.horizontal, 9)
                .padding(.vertical, 5)
                .background(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm).fill(palette.surfaceCard))
                .overlay(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm).strokeBorder(palette.borderSubtle, lineWidth: 1))
            }
            .menuStyle(.borderlessButton)
            .fixedSize(horizontal: true, vertical: false)
        }
    }

    // MARK: - Quick Add Bar

    private var quickAddBar: some View {
        let trimmed = quickAddTitle.trimmingCharacters(in: .whitespacesAndNewlines)
        let shape = PlumeMetrics.roundedShape(PlumeMetrics.radiusSm + 2)
        return HStack(spacing: PlumeMetrics.space2) {
            Image(systemName: "plus.circle.fill")
                .font(.system(size: 14, weight: .medium))
                .foregroundStyle(palette.accentPrimary)
            TextField(ActionItemsHubL10n.string("hub.quick_add.placeholder", localeCode: localeCode), text: $quickAddTitle)
                .textFieldStyle(.plain)
                .plumeFont(PlumeTypography.callout)
                .foregroundStyle(palette.inkPrimary)
                .onSubmit { submitQuickAdd() }
            Rectangle().fill(palette.borderSubtle).frame(width: 1, height: 16)
            TextField(ActionItemsHubL10n.string("hub.quick_add.due_placeholder", localeCode: localeCode), text: $quickAddDueHint)
                .textFieldStyle(.plain)
                .plumeFont(PlumeTypography.caption)
                .foregroundStyle(palette.inkSecondary)
                .frame(width: 135)
                .onSubmit { submitQuickAdd() }
            PlumeSubtlePillButton(
                title: ActionItemsHubL10n.string("hub.quick_add.submit", localeCode: localeCode),
                prominentTint: palette.accentPrimary,
                horizontalPadding: 10,
                isDisabled: trimmed.isEmpty
            ) { submitQuickAdd() }
            .fixedSize(horizontal: true, vertical: false)
        }
        .padding(.horizontal, 10)
        .padding(.vertical, 6.5)
        .background(shape.fill(palette.surfaceCard))
        .overlay(shape.strokeBorder(palette.borderSubtle, lineWidth: 1))
    }

    // MARK: - Entries List

    @ViewBuilder
    private var entriesContent: some View {
        if allEntries.isEmpty {
            emptyState(icon: "checkmark.seal", titleKey: "hub.empty.title", subtitleKey: "hub.empty.subtitle", resetButton: false)
        } else if displayedEntries.isEmpty {
            emptyState(icon: "line.3.horizontal.decrease.circle", titleKey: "hub.filtered_empty.title", subtitleKey: "hub.filtered_empty.subtitle", resetButton: true)
        } else {
            ScrollView {
                LazyVStack(alignment: .leading, spacing: PlumeMetrics.space3) {
                    if activeSort == .urgency {
                        ForEach(ActionItemBucket.allCases) { bucket in
                            let bucketItems = displayedEntries.filter { $0.bucket == bucket }
                            if !bucketItems.isEmpty {
                                bucketSection(bucket: bucket, items: bucketItems)
                            }
                        }
                    } else {
                        VStack(spacing: 6) {
                            ForEach(displayedEntries) { entry in entryRow(entry) }
                        }
                    }
                }
                .padding(.vertical, 2)
            }
        }
    }

    private func bucketSection(bucket: ActionItemBucket, items: [ActionHubEntry]) -> some View {
        let tint = bucketTint(for: bucket)
        return VStack(alignment: .leading, spacing: 6) {
            HStack(spacing: 6) {
                Image(systemName: bucket.systemImage).font(.system(size: 11, weight: .semibold)).foregroundStyle(tint)
                Text(bucket.localizedTitle(localeCode: localeCode)).plumeFont(PlumeTypography.caption).fontWeight(.semibold).foregroundStyle(palette.inkPrimary)
                Text("\(items.count)")
                    .font(.system(size: 10, weight: .semibold, design: .rounded).monospacedDigit())
                    .foregroundStyle(tint)
                    .padding(.horizontal, 6)
                    .padding(.vertical, 1.5)
                    .background(Capsule().fill(bucketSoftTint(for: bucket)))
                Spacer()
            }
            .padding(.horizontal, 2)

            VStack(spacing: 6) {
                ForEach(items) { entry in entryRow(entry) }
            }
        }
    }

    private func entryRow(_ entry: ActionHubEntry) -> some View {
        let isHovered = hoveredEntryId == entry.id
        let tint = bucketTint(for: entry.bucket)
        let shape = PlumeMetrics.roundedShape(PlumeMetrics.radiusMd)

        return HStack(alignment: .top, spacing: PlumeMetrics.space2 + 2) {
            Button {
                PlumeMotion.perform(PlumeMotion.snappy, reduceMotion: reduceMotion) { toggleEntry(entry) }
            } label: {
                Image(systemName: entry.task.isCompleted ? "checkmark.circle.fill" : "circle")
                    .font(.system(size: 15, weight: .medium))
                    .foregroundStyle(entry.task.isCompleted ? palette.accentSuccess : tint)
                    .frame(width: 20, height: 20)
                    .contentShape(Rectangle())
            }
            .buttonStyle(PlumePressButtonStyle(pressedScale: 0.92))
            .focusEffectDisabled()
            .accessibilityLabel("\(ActionItemsHubL10n.string("hub.action.toggle", localeCode: localeCode)): \(entry.task.title)")

            VStack(alignment: .leading, spacing: 5) {
                Text(entry.task.title)
                    .plumeFont(PlumeTypography.callout)
                    .fontWeight(.medium)
                    .strikethrough(entry.task.isCompleted, color: palette.inkTertiary)
                    .foregroundStyle(entry.task.isCompleted ? palette.inkTertiary : palette.inkPrimary)
                    .lineLimit(2)
                    .fixedSize(horizontal: false, vertical: true)
                    .frame(maxWidth: .infinity, alignment: .leading)

                HStack(spacing: 6) {
                    HStack(spacing: 3.5) {
                        Image(systemName: entry.bucket.systemImage).font(.system(size: 9.5, weight: .semibold))
                        Text(entry.task.dueHint ?? entry.bucket.localizedTitle(localeCode: localeCode)).font(.system(size: 10.5, weight: .semibold)).lineLimit(1)
                    }
                    .foregroundStyle(tint)
                    .padding(.horizontal, 6.5)
                    .padding(.vertical, 2)
                    .background(Capsule().fill(bucketSoftTint(for: entry.bucket)))
                    .fixedSize(horizontal: true, vertical: false)

                    HStack(spacing: 4) {
                        Image(systemName: entry.messageId == ActionItemsHubEngine.personalInboxMessageId ? "person.fill" : "envelope.fill")
                            .font(.system(size: 9.5))
                            .foregroundStyle(palette.inkTertiary)
                        Text("\(entry.messageSubject) · \(entry.senderDisplay)")
                            .plumeFont(PlumeTypography.caption)
                            .foregroundStyle(palette.inkSecondary)
                            .lineLimit(1)
                            .truncationMode(.tail)
                    }

                    if entry.task.exportedToReminders {
                        HStack(spacing: 3) {
                            Image(systemName: "bell.fill").font(.system(size: 9, weight: .semibold))
                            Text(ActionItemsHubL10n.string("hub.badge.in_reminders", localeCode: localeCode)).font(.system(size: 10, weight: .semibold)).lineLimit(1)
                        }
                        .foregroundStyle(palette.accentSuccess)
                        .padding(.horizontal, 6)
                        .padding(.vertical, 2)
                        .background(Capsule().fill(palette.accentSuccessSoft))
                        .fixedSize(horizontal: true, vertical: false)
                    }

                    if entry.isDemoEntry {
                        Text(ActionItemsHubL10n.string("hub.badge.demo", localeCode: localeCode))
                            .font(.system(size: 9.5, weight: .medium))
                            .foregroundStyle(palette.accentAi)
                            .padding(.horizontal, 5.5)
                            .padding(.vertical, 1.5)
                            .background(Capsule().fill(palette.accentAiSoft))
                            .fixedSize(horizontal: true, vertical: false)
                    }
                }
            }

            HStack(spacing: 5) {
                if entry.canOpenMessage {
                    PlumeSubtlePillButton(
                        title: ActionItemsHubL10n.string("hub.action.open_email", localeCode: localeCode),
                        systemImage: "arrow.up.right.square",
                        horizontalPadding: 8
                    ) {
                        store.openMessageInInbox(id: entry.messageId)
                        dismiss()
                    }
                    .fixedSize(horizontal: true, vertical: false)
                }

                PlumeIconButton(
                    systemImage: "xmark",
                    size: 22,
                    iconSize: 10,
                    helpText: ActionItemsHubL10n.string("hub.action.delete", localeCode: localeCode),
                    accessibilityLabelText: "\(ActionItemsHubL10n.string("hub.action.delete", localeCode: localeCode)): \(entry.task.title)"
                ) {
                    PlumeMotion.perform(PlumeMotion.snappy, reduceMotion: reduceMotion) { deleteEntry(entry) }
                }
                .opacity(isHovered ? 1.0 : 0.45)
            }
        }
        .padding(.horizontal, 11)
        .padding(.vertical, 8.5)
        .background(shape.fill(isHovered ? palette.surfaceHover : palette.surfaceCard))
        .overlay(shape.strokeBorder(palette.borderSubtle, lineWidth: 1))
        .onHover { hovering in hoveredEntryId = hovering ? entry.id : (hoveredEntryId == entry.id ? nil : hoveredEntryId) }
    }

    private func emptyState(icon: String, titleKey: String, subtitleKey: String, resetButton: Bool) -> some View {
        VStack(spacing: PlumeMetrics.space2 + 2) {
            Image(systemName: icon).font(.system(size: 28, weight: .light)).foregroundStyle(palette.inkTertiary)
            Text(ActionItemsHubL10n.string(titleKey, localeCode: localeCode)).plumeFont(PlumeTypography.cardTitle).foregroundStyle(palette.inkPrimary)
            Text(ActionItemsHubL10n.string(subtitleKey, localeCode: localeCode))
                .plumeFont(PlumeTypography.callout)
                .foregroundStyle(palette.inkSecondary)
                .multilineTextAlignment(.center)
                .frame(maxWidth: 360)
            if resetButton {
                PlumeSubtlePillButton(
                    title: ActionItemsHubL10n.string("hub.filtered_empty.reset", localeCode: localeCode),
                    prominentTint: palette.accentPrimary
                ) {
                    PlumeMotion.perform(PlumeMotion.snappy, reduceMotion: reduceMotion) {
                        searchQuery = ""
                        activeFilter = .open
                    }
                }
                .fixedSize(horizontal: true, vertical: false)
                .padding(.top, 2)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    // MARK: - Footer & Feedback

    private var footerBar: some View {
        HStack(spacing: PlumeMetrics.space2 + 2) {
            HStack(spacing: 5) {
                Image(systemName: "bell.badge.fill").font(.system(size: 11, weight: .medium)).foregroundStyle(palette.accentSuccess)
                Text(ActionItemsHubL10n.format("hub.footer.synced_count", localeCode: localeCode, Int64(summary.exportedCount)))
                    .plumeFont(PlumeTypography.caption)
                    .foregroundStyle(palette.inkSecondary)
                    .lineLimit(1)
            }

            Spacer(minLength: PlumeMetrics.space2)

            PlumeSubtlePillButton(
                title: ActionItemsHubL10n.string(justCopiedMarkdown ? "hub.footer.copied_markdown" : "hub.footer.copy_markdown", localeCode: localeCode),
                systemImage: justCopiedMarkdown ? "checkmark" : "doc.on.doc",
                prominentTint: justCopiedMarkdown ? palette.accentSuccess : nil,
                isDisabled: displayedEntries.isEmpty
            ) { copyMarkdownChecklist() }
            .fixedSize(horizontal: true, vertical: false)

            PlumeSubtlePillButton(
                title: ActionItemsHubL10n.string(isExporting ? "hub.footer.exporting_reminders" : "hub.footer.export_reminders", localeCode: localeCode),
                systemImage: "bell.badge",
                prominentTint: pendingExportEntries.isEmpty ? nil : palette.accentPrimary,
                isLoading: isExporting,
                isDisabled: pendingExportEntries.isEmpty
            ) { exportPendingToReminders() }
            .fixedSize(horizontal: true, vertical: false)
        }
        .padding(.horizontal, PlumeMetrics.space4)
        .padding(.vertical, PlumeMetrics.space2 + 2)
        .background(palette.canvasDetail)
    }

    private func feedbackBanner(_ result: RemindersExportResult) -> some View {
        let info = feedbackDisplay(for: result)
        let shape = PlumeMetrics.roundedShape(PlumeMetrics.radiusSm)
        return HStack(spacing: PlumeMetrics.space2) {
            Image(systemName: info.icon).font(.system(size: 11.5, weight: .semibold)).foregroundStyle(info.tint)
            Text(info.message).plumeFont(PlumeTypography.caption).foregroundStyle(palette.inkPrimary).lineLimit(2)
            Spacer(minLength: PlumeMetrics.space2)
            if info.showFallbackCopy {
                PlumeSubtlePillButton(
                    title: ActionItemsHubL10n.string("hub.reminders.fallback_copy", localeCode: localeCode),
                    systemImage: "doc.on.doc",
                    horizontalPadding: 8
                ) { copyMarkdownChecklist() }
                .fixedSize(horizontal: true, vertical: false)
            }
            PlumeIconButton(systemImage: "xmark", size: 18, iconSize: 9, accessibilityLabelText: store.l("action.close")) {
                PlumeMotion.perform(PlumeMotion.snappy, reduceMotion: reduceMotion) { exportFeedback = nil }
            }
        }
        .padding(.horizontal, 10)
        .padding(.vertical, 6)
        .background(shape.fill(info.softTint))
        .overlay(shape.strokeBorder(info.tint.opacity(0.24), lineWidth: 1))
    }

    // MARK: - Actions & Helpers

    private func reloadEntries() {
        allEntries = ActionItemsHubEngine.buildEntries(
            records: taskStore.allPersistedRecords(),
            messages: store.messages,
            includeDemoFallback: isDemoActive,
            localeCode: localeCode
        )
    }

    private func tasksSnapshot(for messageId: String) -> [EmailActionTask] {
        allEntries.filter { $0.messageId == messageId }.map(\.task)
    }

    private func toggleEntry(_ entry: ActionHubEntry) {
        if entry.isDemoEntry {
            allEntries = allEntries.map { current in
                guard current.id == entry.id else { return current }
                var updated = current
                updated.task.isCompleted.toggle()
                updated.bucket = ActionItemsHubEngine.bucket(for: updated.task)
                return updated
            }
            return
        }
        _ = taskStore.toggleCompleted(messageId: entry.messageId, taskId: entry.task.id, currentTasks: tasksSnapshot(for: entry.messageId))
        reloadEntries()
    }

    private func deleteEntry(_ entry: ActionHubEntry) {
        if entry.isDemoEntry {
            allEntries.removeAll { $0.id == entry.id }
            return
        }
        _ = taskStore.deleteTask(messageId: entry.messageId, taskId: entry.task.id, currentTasks: tasksSnapshot(for: entry.messageId))
        reloadEntries()
    }

    private func submitQuickAdd() {
        let trimmedTitle = quickAddTitle.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmedTitle.isEmpty else { return }

        let trimmedDue = quickAddDueHint.trimmingCharacters(in: .whitespacesAndNewlines)
        let explicitDue = trimmedDue.isEmpty ? nil : EmailActionTaskExtractor.extractDueInfo(from: trimmedDue)
        let dueHint = trimmedDue.isEmpty ? nil : (explicitDue?.hint ?? trimmedDue)

        PlumeMotion.perform(PlumeMotion.snappy, reduceMotion: reduceMotion) {
            let existing = tasksSnapshot(for: ActionItemsHubEngine.personalInboxMessageId)
            _ = taskStore.addTask(
                messageId: ActionItemsHubEngine.personalInboxMessageId,
                title: trimmedTitle,
                dueHint: dueHint,
                dueDateTs: explicitDue?.timestamp,
                currentTasks: existing
            )
            quickAddTitle = ""
            quickAddDueHint = ""
            reloadEntries()
        }
    }

    private func copyMarkdownChecklist() {
        let markdown = ActionItemsHubEngine.exportMarkdown(entries: displayedEntries, localeCode: localeCode)
        store.copyWithToast(value: markdown, label: ActionItemsHubL10n.string("hub.footer.toast_copied", localeCode: localeCode))
        copyResetTask?.cancel()
        PlumeMotion.perform(PlumeMotion.snappy, reduceMotion: reduceMotion) { justCopiedMarkdown = true }
        copyResetTask = Task { @MainActor in
            try? await Task.sleep(for: .seconds(2))
            guard !Task.isCancelled else { return }
            PlumeMotion.perform(PlumeMotion.snappy, reduceMotion: reduceMotion) { justCopiedMarkdown = false }
        }
    }

    private func exportPendingToReminders() {
        guard !isExporting else { return }
        let targets = pendingExportEntries
        guard !targets.isEmpty else {
            exportFeedback = .exported(count: 0)
            return
        }

        isExporting = true
        let bridge = AppleRemindersBridge()
        let demoMode = isDemoActive
        let grouped = Dictionary(grouping: targets, by: \.messageId)

        Task { @MainActor in
            var exportedTotal = 0
            var simulatedTotal = 0
            var terminalError: RemindersExportResult? = nil

            for (messageId, group) in grouped {
                guard let first = group.first else { continue }
                let tasksToExport = group.map(\.task)
                let result = await bridge.exportTasks(
                    tasksToExport,
                    subject: first.messageSubject,
                    senderDisplay: first.senderDisplay,
                    messageId: messageId,
                    accountId: first.accountId,
                    isDemoMode: demoMode
                )

                switch result {
                case .exported(let count):
                    exportedTotal += count
                    if count > 0 && !first.isDemoEntry {
                        _ = taskStore.markExported(messageId: messageId, taskIds: Set(tasksToExport.map(\.id)), currentTasks: tasksSnapshot(for: messageId))
                    }
                case .demoSimulated(let count):
                    simulatedTotal += count
                    let taskIds = Set(tasksToExport.map(\.id))
                    if first.isDemoEntry {
                        allEntries = allEntries.map { entry in
                            guard entry.messageId == messageId, taskIds.contains(entry.task.id) else { return entry }
                            var copy = entry
                            copy.task.exportedToReminders = true
                            return copy
                        }
                    } else {
                        _ = taskStore.markExported(messageId: messageId, taskIds: taskIds, currentTasks: tasksSnapshot(for: messageId))
                    }
                case .permissionDenied, .unavailable:
                    terminalError = result
                }

                if terminalError != nil { break }
            }

            if !isShowingDemoSamples || !demoMode {
                reloadEntries()
            }

            PlumeMotion.perform(PlumeMotion.snappy, reduceMotion: reduceMotion) {
                isExporting = false
                if let terminalError {
                    exportFeedback = terminalError
                } else if simulatedTotal > 0 {
                    exportFeedback = .demoSimulated(count: simulatedTotal)
                } else {
                    exportFeedback = .exported(count: exportedTotal)
                }
            }
        }
    }

    private func bucketTint(for bucket: ActionItemBucket) -> Color {
        switch bucket {
        case .overdue: palette.accentDanger
        case .dueToday: palette.accentWarning
        case .dueThisWeek: palette.accentPrimary
        case .noDueDate: palette.inkSecondary
        case .completed: palette.accentSuccess
        }
    }

    private func bucketSoftTint(for bucket: ActionItemBucket) -> Color {
        switch bucket {
        case .overdue: palette.accentDangerSoft
        case .dueToday: palette.accentWarningSoft
        case .dueThisWeek: palette.accentPrimarySoft
        case .noDueDate: palette.surfaceSubtle
        case .completed: palette.accentSuccessSoft
        }
    }

    private func feedbackDisplay(for result: RemindersExportResult) -> (icon: String, message: String, tint: Color, softTint: Color, showFallbackCopy: Bool) {
        switch result {
        case .exported(let count):
            if count == 0 {
                return ("checkmark.circle.fill", ActionItemsHubL10n.string("hub.reminders.none_pending", localeCode: localeCode), palette.accentPrimary, palette.accentPrimarySoft, false)
            }
            return ("checkmark.circle.fill", ActionItemsHubL10n.format("hub.reminders.exported", localeCode: localeCode, Int64(count)), palette.accentSuccess, palette.accentSuccessSoft, false)
        case .demoSimulated(let count):
            return ("sparkles", ActionItemsHubL10n.format("hub.reminders.demo_simulated", localeCode: localeCode, Int64(count)), palette.accentPrimary, palette.accentPrimarySoft, false)
        case .permissionDenied:
            return ("exclamationmark.triangle.fill", ActionItemsHubL10n.string("hub.reminders.permission_denied", localeCode: localeCode), palette.accentWarning, palette.accentWarningSoft, true)
        case .unavailable:
            return ("info.circle.fill", ActionItemsHubL10n.string("hub.reminders.unavailable", localeCode: localeCode), palette.accentWarning, palette.accentWarningSoft, true)
        }
    }
}
