import AppKit
import PlumeModels
import PlumeAppCore
import PlumeReaderKit
import PlumeTriageKit
import PlumeTriageUI
import SwiftUI

/// Dedicated reading-pane workbench displayed when 2 or more messages are selected,
/// offering sender breakdown & refinement, batch triage/snooze/label actions,
/// Markdown digest export, and an interactive selection list.
struct MultiSelectBatchWorkbenchView: View {
    @Bindable var store: AppStore
    let targets: [MessageSummary]

    @Environment(\.plumePalette) private var palette
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    @State private var showLabelPopover: Bool = false
    @State private var showVaultExportSheet: Bool = false
    @State private var copiedMarkdown: Bool = false
    @State private var copiedResetTask: Task<Void, Never>? = nil
    @State private var isSnoozingBatch: Bool = false
    @State private var hoveredSenderAddress: String? = nil

    private var localeCode: String {
        store.effectiveLocaleCode
    }

    private var summary: MultiSelectBatchSummary {
        MultiSelectBatchEngine.summarize(targets)
    }

    private var allInTrash: Bool {
        !targets.isEmpty && targets.allSatisfy { store.isMessageInTrash($0) }
    }

    private var allInTrashOrArchive: Bool {
        !targets.isEmpty && targets.allSatisfy {
            store.isMessageInTrash($0) || store.isMessageInArchive($0)
        }
    }

    private var shouldMarkRead: Bool {
        targets.contains { !$0.isRead }
    }

    private var shouldStar: Bool {
        targets.contains { !$0.isStarred }
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: PlumeMetrics.space4) {
                headerAndKpiCard
                MultiSelectAiBatchCardView(store: store, targets: targets)
                if !summary.topSenders.isEmpty {
                    sendersRefinementCard
                }
                batchActionsCard
                selectedMessagesCard
            }
            .frame(maxWidth: 740, alignment: .leading)
            .padding(PlumeMetrics.space6)
            .frame(maxWidth: .infinity, alignment: .top)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(palette.canvasDetail)
        .onDisappear {
            copiedResetTask?.cancel()
            copiedResetTask = nil
        }
        .sheet(isPresented: $showVaultExportSheet) {
            KnowledgeVaultExportSheetView(store: store, initialMessages: targets)
        }
    }

    // MARK: - Header & KPI Strip

    private var headerAndKpiCard: some View {
        PlumeGlassCard(
            cornerRadius: PlumeMetrics.radiusMd,
            padding: EdgeInsets(
                top: PlumeMetrics.space4,
                leading: PlumeMetrics.space4,
                bottom: PlumeMetrics.space4,
                trailing: PlumeMetrics.space4
            ),
            elevation: .card
        ) {
            VStack(alignment: .leading, spacing: PlumeMetrics.space3) {
                HStack(alignment: .top, spacing: PlumeMetrics.space3) {
                    ZStack {
                        PlumeMetrics.roundedShape(PlumeMetrics.radiusSm)
                            .fill(palette.accentPrimarySoft)
                            .frame(width: 40, height: 40)
                        Image(systemName: "tray.2.fill")
                            .font(.system(size: 17, weight: .semibold))
                            .foregroundStyle(palette.accentPrimary)
                    }

                    VStack(alignment: .leading, spacing: 3) {
                        Text(lformat("batch.workbench.title", Int64(summary.totalCount)))
                            .plumeFont(PlumeTypography.windowTitle)
                            .foregroundStyle(palette.inkPrimary)
                        Text(l("batch.workbench.subtitle"))
                            .plumeFont(PlumeTypography.callout)
                            .foregroundStyle(palette.inkSecondary)
                            .fixedSize(horizontal: false, vertical: true)
                    }

                    Spacer(minLength: PlumeMetrics.space2)

                    HStack(spacing: PlumeMetrics.space2) {
                        if summary.unreadCount > 0 && summary.unreadCount < summary.totalCount {
                            PlumeSubtlePillButton(
                                title: l("batch.workbench.quick.only_unread"),
                                systemImage: "envelope.badge"
                            ) {
                                applyRefinedSelection(MultiSelectBatchEngine.filteringUnread(in: targets))
                            }
                        }

                        if summary.starredCount > 0 && summary.starredCount < summary.totalCount {
                            PlumeSubtlePillButton(
                                title: l("batch.workbench.quick.only_starred"),
                                systemImage: "star.fill",
                                prominentTint: palette.accentStar
                            ) {
                                applyRefinedSelection(MultiSelectBatchEngine.filteringStarred(in: targets))
                            }
                        }

                        PlumeSubtlePillButton(
                            title: l("batch.workbench.quick.clear"),
                            systemImage: "xmark"
                        ) {
                            store.selectSingleMessage(nil)
                        }
                    }
                }

                Rectangle()
                    .fill(palette.borderSubtle)
                    .frame(height: 1)

                PlumeFlowLayout(horizontalSpacing: 8, verticalSpacing: 6) {
                    if summary.unreadCount > 0 {
                        kpiPill(
                            text: lformat("batch.workbench.kpi.unread", Int64(summary.unreadCount)),
                            systemImage: "envelope.badge.fill",
                            tint: palette.accentPrimary
                        )
                    } else {
                        kpiPill(
                            text: l("batch.workbench.kpi.all_read"),
                            systemImage: "envelope.open",
                            tint: palette.accentSuccess
                        )
                    }

                    if summary.starredCount > 0 {
                        kpiPill(
                            text: lformat("batch.workbench.kpi.starred", Int64(summary.starredCount)),
                            systemImage: "star.fill",
                            tint: palette.accentStar
                        )
                    }

                    if summary.attachmentCount > 0 {
                        kpiPill(
                            text: lformat("batch.workbench.kpi.attachments", Int64(summary.attachmentCount)),
                            systemImage: "paperclip",
                            tint: palette.inkSecondary
                        )
                    }

                    if summary.distinctAccountCount > 1 {
                        kpiPill(
                            text: lformat("batch.workbench.kpi.accounts", Int64(summary.distinctAccountCount)),
                            systemImage: "person.2",
                            tint: palette.inkSecondary
                        )
                    }

                    if let spanText = formattedDateSpan {
                        kpiPill(
                            text: spanText,
                            systemImage: "calendar",
                            tint: palette.inkSecondary
                        )
                    }
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
    }

    // MARK: - Top Senders Refinement Strip

    private var sendersRefinementCard: some View {
        PlumeGlassCard(
            cornerRadius: PlumeMetrics.radiusMd,
            padding: EdgeInsets(
                top: PlumeMetrics.space3 + 2,
                leading: PlumeMetrics.space4,
                bottom: PlumeMetrics.space3 + 2,
                trailing: PlumeMetrics.space4
            ),
            elevation: .flat
        ) {
            VStack(alignment: .leading, spacing: PlumeMetrics.space2 + 2) {
                HStack(alignment: .firstTextBaseline, spacing: PlumeMetrics.space2) {
                    Text(l("batch.workbench.senders.title"))
                        .plumeFont(PlumeTypography.cardTitle)
                        .foregroundStyle(palette.inkPrimary)
                    Spacer(minLength: PlumeMetrics.space2)
                    Text(l("batch.workbench.senders.subtitle"))
                        .plumeFont(PlumeTypography.caption)
                        .foregroundStyle(palette.inkTertiary)
                        .lineLimit(1)
                }

                PlumeFlowLayout(horizontalSpacing: 6, verticalSpacing: 6) {
                    ForEach(summary.topSenders) { group in
                        senderChip(group)
                    }
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
    }

    @ViewBuilder
    private func senderChip(_ group: MultiSelectSenderGroup) -> some View {
        let isHovered = hoveredSenderAddress == group.normalizedAddress
        let canNarrowToSender = group.count < targets.count

        HStack(spacing: 0) {
            Button {
                applyRefinedSelection(
                    MultiSelectBatchEngine.filteringBySender(group.normalizedAddress, in: targets)
                )
            } label: {
                HStack(spacing: 5) {
                    if group.unreadCount > 0 {
                        Circle()
                            .fill(palette.accentPrimary)
                            .frame(width: 5.5, height: 5.5)
                    }
                    Text(
                        lformat(
                            "batch.workbench.senders.chip_count",
                            group.displayName,
                            Int64(group.count)
                        )
                    )
                    .plumeFont(PlumeTypography.caption)
                    .fontWeight(.medium)
                    .foregroundStyle(palette.inkPrimary)
                    .lineLimit(1)
                }
                .padding(.leading, 9)
                .padding(.trailing, 6)
                .padding(.vertical, 4.5)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .disabled(!canNarrowToSender)
            .help(lformat("batch.workbench.senders.keep_help", group.displayName))

            Rectangle()
                .fill(palette.borderSubtle)
                .frame(width: 1, height: 14)

            Button {
                applyRefinedSelection(
                    MultiSelectBatchEngine.excludingSender(group.normalizedAddress, in: targets)
                )
            } label: {
                Image(systemName: "xmark")
                    .font(.system(size: 9.5, weight: .semibold))
                    .foregroundStyle(palette.inkTertiary)
                    .frame(width: 22, height: 22)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .help(lformat("batch.workbench.senders.exclude_help", group.displayName))
            .accessibilityLabel(lformat("batch.workbench.senders.exclude_help", group.displayName))
        }
        .background(
            Capsule().fill(isHovered ? palette.surfaceHover : palette.surfaceSubtle)
        )
        .overlay(
            Capsule().strokeBorder(
                isHovered ? palette.borderStrong : palette.borderSubtle,
                lineWidth: 1
            )
        )
        .animation(PlumeMotion.adaptive(PlumeMotion.hover, reduceMotion: reduceMotion), value: isHovered)
        .onHover { hovering in
            hoveredSenderAddress = hovering ? group.normalizedAddress : nil
        }
    }

    // MARK: - Batch Action Grid

    private var batchActionsCard: some View {
        let columns = [
            GridItem(.adaptive(minimum: 148, maximum: 220), spacing: PlumeMetrics.space2)
        ]

        return PlumeGlassCard(
            cornerRadius: PlumeMetrics.radiusMd,
            padding: EdgeInsets(
                top: PlumeMetrics.space3 + 2,
                leading: PlumeMetrics.space4,
                bottom: PlumeMetrics.space3 + 2,
                trailing: PlumeMetrics.space4
            ),
            elevation: .flat
        ) {
            VStack(alignment: .leading, spacing: PlumeMetrics.space2 + 2) {
                Text(l("batch.workbench.actions.title"))
                    .plumeFont(PlumeTypography.cardTitle)
                    .foregroundStyle(palette.inkPrimary)

                LazyVGrid(columns: columns, alignment: .leading, spacing: PlumeMetrics.space2) {
                    batchActionButton(
                        title: l(shouldMarkRead ? "batch.workbench.action.mark_read" : "batch.workbench.action.mark_unread"),
                        systemImage: shouldMarkRead ? "envelope.open" : "envelope.badge"
                    ) {
                        let snapshot = targets
                        let markRead = shouldMarkRead
                        Task { await store.setMessagesRead(snapshot, isRead: markRead) }
                    }

                    batchActionButton(
                        title: l(shouldStar ? "batch.workbench.action.star" : "batch.workbench.action.unstar"),
                        systemImage: shouldStar ? "star" : "star.slash",
                        tint: shouldStar ? palette.accentStar : nil
                    ) {
                        let snapshot = targets
                        Task { await store.toggleStar(snapshot) }
                    }

                    batchActionButton(
                        title: l(allInTrashOrArchive ? "batch.workbench.action.move_to_inbox" : "batch.workbench.action.archive"),
                        systemImage: allInTrashOrArchive ? "tray.and.arrow.down" : "archivebox"
                    ) {
                        let snapshot = targets
                        let restoreToInbox = allInTrashOrArchive
                        Task {
                            if restoreToInbox {
                                await store.moveMessagesToInbox(snapshot)
                            } else {
                                await store.archiveMessages(snapshot)
                            }
                        }
                    }

                    batchSnoozeMenu

                    batchActionButton(
                        title: l("batch.workbench.action.labels"),
                        systemImage: "tag",
                        isActive: showLabelPopover
                    ) {
                        showLabelPopover.toggle()
                    }
                    .popover(isPresented: $showLabelPopover, arrowEdge: .bottom) {
                        LabelPickerPopover(
                            store: store,
                            messageIds: targets.map(\.id),
                            currentLabelIds: [],
                            isBulkMode: true,
                            onDismiss: { showLabelPopover = false }
                        )
                    }

                    batchActionButton(
                        title: l(copiedMarkdown ? "batch.workbench.action.copied_md" : "batch.workbench.action.copy_md"),
                        systemImage: copiedMarkdown ? "checkmark" : "doc.on.doc",
                        tint: copiedMarkdown ? palette.accentSuccess : nil,
                        isActive: copiedMarkdown
                    ) {
                        copyMarkdownDigest()
                    }

                    batchActionButton(
                        title: KnowledgeVaultL10n.string("vault.entry.batch_button", localeCode: localeCode),
                        systemImage: "books.vertical",
                        tint: palette.accentPrimary
                    ) {
                        showVaultExportSheet = true
                    }
                    .help(KnowledgeVaultL10n.string("vault.entry.batch_help", localeCode: localeCode))

                    batchActionButton(
                        title: l(allInTrash ? "batch.workbench.action.delete_permanently" : "batch.workbench.action.delete"),
                        systemImage: "trash",
                        tint: palette.accentDanger
                    ) {
                        let snapshot = targets
                        Task { await store.deleteMessages(snapshot) }
                    }
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
    }

    private var batchSnoozeMenu: some View {
        Menu {
            ForEach(MultiSelectSnoozePreset.allCases) { preset in
                Button {
                    let snapshot = targets
                    let untilDate = MultiSelectBatchEngine.snoozeDate(for: preset)
                    Task { await snoozeBatch(snapshot, until: untilDate) }
                } label: {
                    Label(preset.localizedTitle(localeCode: localeCode), systemImage: preset.systemImage)
                }
            }
        } label: {
            batchActionTileLabel(
                title: l("batch.workbench.action.snooze"),
                systemImage: "clock.badge.questionmark",
                tint: palette.accentAi,
                isLoading: isSnoozingBatch,
                hasDisclosure: true
            )
        }
        .menuStyle(.borderlessButton)
        .buttonStyle(PlumePressButtonStyle())
        .disabled(isSnoozingBatch || targets.isEmpty)
    }

    private func batchActionButton(
        title: String,
        systemImage: String,
        tint: Color? = nil,
        isActive: Bool = false,
        action: @escaping () -> Void
    ) -> some View {
        Button(action: action) {
            batchActionTileLabel(
                title: title,
                systemImage: systemImage,
                tint: tint,
                isActive: isActive
            )
        }
        .buttonStyle(PlumePressButtonStyle())
        .disabled(targets.isEmpty)
    }

    private func batchActionTileLabel(
        title: String,
        systemImage: String,
        tint: Color? = nil,
        isActive: Bool = false,
        isLoading: Bool = false,
        hasDisclosure: Bool = false
    ) -> some View {
        let iconColor = tint ?? (isActive ? palette.accentPrimary : palette.inkSecondary)
        let fillColor: Color = if isActive, let activeColor = tint ?? Optional(palette.accentPrimary) {
            activeColor.opacity(palette.isDark ? 0.18 : 0.11)
        } else {
            palette.surfaceSubtle
        }
        let strokeColor: Color = if isActive, let activeColor = tint ?? Optional(palette.accentPrimary) {
            activeColor.opacity(palette.isDark ? 0.40 : 0.28)
        } else {
            palette.borderSubtle
        }

        return HStack(spacing: 8) {
            if isLoading {
                ProgressView()
                    .controlSize(.mini)
                    .scaleEffect(0.75)
                    .frame(width: 14, height: 14)
            } else {
                Image(systemName: systemImage)
                    .font(.system(size: 12.5, weight: .semibold))
                    .foregroundStyle(iconColor)
                    .frame(width: 16)
            }

            Text(title)
                .plumeFont(PlumeTypography.caption)
                .fontWeight(.medium)
                .foregroundStyle(tint == palette.accentDanger ? palette.accentDanger : palette.inkPrimary)
                .lineLimit(1)

            Spacer(minLength: 4)

            if hasDisclosure {
                Image(systemName: "chevron.down")
                    .font(.system(size: 9.5, weight: .semibold))
                    .foregroundStyle(palette.inkTertiary)
            }
        }
        .padding(.horizontal, 11)
        .padding(.vertical, 8)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(
            PlumeMetrics.roundedShape(PlumeMetrics.radiusSm)
                .fill(fillColor)
        )
        .overlay(
            PlumeMetrics.roundedShape(PlumeMetrics.radiusSm)
                .strokeBorder(strokeColor, lineWidth: 1)
        )
        .contentShape(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm))
    }

    // MARK: - Selected Messages Compact Preview

    private var selectedMessagesCard: some View {
        PlumeGlassCard(
            cornerRadius: PlumeMetrics.radiusMd,
            padding: EdgeInsets(
                top: PlumeMetrics.space3 + 2,
                leading: PlumeMetrics.space4,
                bottom: PlumeMetrics.space3 + 2,
                trailing: PlumeMetrics.space4
            ),
            elevation: .flat
        ) {
            VStack(alignment: .leading, spacing: PlumeMetrics.space2) {
                Text(lformat("batch.workbench.preview.title", Int64(targets.count)))
                    .plumeFont(PlumeTypography.cardTitle)
                    .foregroundStyle(palette.inkPrimary)

                LazyVStack(spacing: 0) {
                    ForEach(Array(targets.enumerated()), id: \.element.id) { index, msg in
                        selectedMessageRow(msg)
                        if index < targets.count - 1 {
                            Rectangle()
                                .fill(palette.borderSubtle)
                                .frame(height: 1)
                        }
                    }
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
    }

    private func selectedMessageRow(_ msg: MessageSummary) -> some View {
        let subjectText = msg.subject.trimmingCharacters(in: .whitespacesAndNewlines)
        let resolvedSubject = subjectText.isEmpty ? l("batch.workbench.preview.no_subject") : subjectText
        let relativeDate = PlumeRelativeTimeFormatter.string(
            for: Date(timeIntervalSince1970: TimeInterval(msg.dateTs)),
            localeCode: localeCode
        )

        return HStack(spacing: PlumeMetrics.space2 + 2) {
            Circle()
                .fill(msg.isRead ? Color.clear : palette.accentPrimary)
                .frame(width: 6, height: 6)

            VStack(alignment: .leading, spacing: 2) {
                HStack(spacing: 6) {
                    Text(msg.from.displayLabel)
                        .plumeFont(msg.isRead ? PlumeTypography.rowSenderRead : PlumeTypography.rowSenderUnread)
                        .foregroundStyle(palette.inkPrimary)
                        .lineLimit(1)

                    if msg.isStarred {
                        Image(systemName: "star.fill")
                            .font(.system(size: 10))
                            .foregroundStyle(palette.accentStar)
                    }

                    if msg.hasAttachments {
                        Image(systemName: "paperclip")
                            .font(.system(size: 10))
                            .foregroundStyle(palette.inkTertiary)
                    }

                    Spacer(minLength: 4)

                    Text(relativeDate)
                        .plumeFont(PlumeTypography.timestamp)
                        .foregroundStyle(palette.inkTertiary)
                }

                Text(resolvedSubject)
                    .plumeFont(msg.isRead ? PlumeTypography.rowSubjectRead : PlumeTypography.rowSubjectUnread)
                    .foregroundStyle(msg.isRead ? palette.inkSecondary : palette.inkPrimary)
                    .lineLimit(1)
            }

            PlumeIconButton(
                systemImage: "xmark",
                size: 22,
                iconSize: 10,
                helpText: l("batch.workbench.preview.remove_help"),
                accessibilityLabelText: l("batch.workbench.preview.remove_help")
            ) {
                let remaining = targets.filter { $0.id != msg.id }
                applyRefinedSelection(remaining)
            }
        }
        .padding(.vertical, 7)
    }

    // MARK: - Helpers

    private func kpiPill(text: String, systemImage: String, tint: Color) -> some View {
        HStack(spacing: 5) {
            Image(systemName: systemImage)
                .font(.system(size: 10.5, weight: .semibold))
                .foregroundStyle(tint)
            Text(text)
                .plumeFont(PlumeTypography.caption)
                .fontWeight(.medium)
                .foregroundStyle(palette.inkPrimary)
                .lineLimit(1)
        }
        .padding(.horizontal, 8.5)
        .padding(.vertical, 4)
        .background(Capsule().fill(palette.surfaceSubtle))
        .overlay(Capsule().strokeBorder(palette.borderSubtle, lineWidth: 1))
    }

    private var formattedDateSpan: String? {
        guard let earliest = summary.earliestDateTs, let latest = summary.latestDateTs else {
            return nil
        }
        let style = Date.FormatStyle(date: .abbreviated, time: .omitted, locale: store.effectiveLocale)
        let startStr = Date(timeIntervalSince1970: TimeInterval(earliest)).formatted(style)
        let endStr = Date(timeIntervalSince1970: TimeInterval(latest)).formatted(style)
        if startStr == endStr {
            return startStr
        }
        return lformat("batch.workbench.kpi.date_span", startStr, endStr)
    }

    private func applyRefinedSelection(_ remaining: [MessageSummary]) {
        PlumeMotion.perform(PlumeMotion.snappy, reduceMotion: reduceMotion) {
            if remaining.isEmpty {
                store.selectSingleMessage(nil)
            } else if remaining.count == 1, let only = remaining.first {
                store.selectSingleMessage(only.id)
            } else {
                store.selectedMessageIds = Set(remaining.map(\.id))
            }
        }
    }

    private func copyMarkdownDigest() {
        let markdown = MultiSelectBatchEngine.buildMarkdownDigest(
            messages: targets,
            localeCode: localeCode
        )
        let pasteboard = NSPasteboard.general
        pasteboard.clearContents()
        pasteboard.setString(markdown, forType: .string)

        copiedResetTask?.cancel()
        PlumeMotion.perform(PlumeMotion.snappy, reduceMotion: reduceMotion) {
            copiedMarkdown = true
        }
        copiedResetTask = Task { @MainActor in
            try? await Task.sleep(for: .seconds(2))
            guard !Task.isCancelled else { return }
            PlumeMotion.perform(PlumeMotion.snappy, reduceMotion: reduceMotion) {
                copiedMarkdown = false
            }
        }
    }

    private func snoozeBatch(_ targetsSnapshot: [MessageSummary], until targetDate: Date) async {
        guard !targetsSnapshot.isEmpty, !isSnoozingBatch else { return }
        isSnoozingBatch = true
        defer { isSnoozingBatch = false }

        for msg in targetsSnapshot {
            await store.snoozeMessage(msg, until: targetDate)
        }
        store.showActionToast(
            lformat("batch.workbench.toast.snoozed", Int64(targetsSnapshot.count))
        )
    }

    private func l(_ key: String) -> String {
        MultiSelectBatchL10n.string(key, localeCode: localeCode)
    }

    private func lformat(_ key: String, _ arguments: CVarArg...) -> String {
        let template = MultiSelectBatchL10n.string(key, localeCode: localeCode)
        return String(format: template, locale: Locale(identifier: localeCode), arguments: arguments)
    }
}
