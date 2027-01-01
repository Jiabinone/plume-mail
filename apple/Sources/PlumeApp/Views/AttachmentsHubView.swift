import AppKit
import PlumeModels
import PlumeAttachmentsKit
import PlumeReaderKit
import SwiftUI

private struct AttachmentFilterTaskKey: Equatable {
    let isConnected: Bool
    let category: AttachmentCategory
    let accountId: String?
    let searchQuery: String
    let includeContentSearch: Bool
}

struct AttachmentsHubListView: View {
    @Bindable var store: AppStore
    @Environment(\.plumePalette) private var palette
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.accessibilityReduceTransparency) private var reduceTransparency
    @State private var showExpenseLedger: Bool = false
    @State private var showVersionDiff: Bool = false

    private var visibleAttachments: [IndexedAttachmentItem] {
        store.combinedVisibleAttachments()
    }

    private var hasActiveFilter: Bool {
        store.attachmentCategoryFilter != .all
            || store.attachmentAccountFilter != nil
            || !store.attachmentSearchQuery.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
    }

    private var displayedHeaderCount: Int64 {
        if hasActiveFilter {
            return Int64(visibleAttachments.count)
        }
        return max(Int64(visibleAttachments.count), Int64(store.smartCounts.attachments))
    }

    private var selectedAccountDisplayName: String {
        guard let aid = store.attachmentAccountFilter,
              let acct = store.accounts.first(where: { $0.id == aid }) else {
            return store.l("attachments.filter.all_accounts")
        }
        return acct.displayName
    }

    var body: some View {
        VStack(spacing: 0) {
            hubHeader

            Rectangle()
                .fill(palette.borderSubtle)
                .frame(height: 1)

            if store.isLoadingAttachments && visibleAttachments.isEmpty {
                VStack(spacing: PlumeMetrics.space3) {
                    ProgressView()
                        .controlSize(.regular)
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            } else if visibleAttachments.isEmpty {
                AttachmentsHubEmptyState(
                    icon: hasActiveFilter ? "line.3.horizontal.decrease.circle" : "paperclip",
                    title: hasActiveFilter
                        ? store.l("attachments.empty_filter.title")
                        : store.l("attachments.empty_list.title"),
                    subtitle: hasActiveFilter
                        ? store.l("attachments.empty_filter.subtitle")
                        : store.l("attachments.empty_list.subtitle")
                )
            } else {
                List(selection: $store.selectedAttachmentId) {
                    ForEach(visibleAttachments) { item in
                        AttachmentRowView(
                            item: item,
                            isSelected: store.selectedAttachmentId == item.id,
                            store: store
                        )
                        .tag(item.id)
                        .listRowInsets(EdgeInsets(top: 3, leading: 8, bottom: 3, trailing: 8))
                        .listRowSeparator(.hidden)
                        .listRowBackground(palette.canvasList)
                    }
                }
                .listStyle(.plain)
                .scrollContentBackground(.hidden)
                .background(palette.canvasList)
            }
        }
        .background(palette.canvasList)
        .navigationTitle(SmartFolder.attachments.localizedTitle(localeCode: store.effectiveLocaleCode))
        .task(
            id: AttachmentFilterTaskKey(
                isConnected: store.isConnected,
                category: store.attachmentCategoryFilter,
                accountId: store.attachmentAccountFilter,
                searchQuery: store.attachmentSearchQuery,
                includeContentSearch: store.includeAttachmentContentSearch
            )
        ) {
            guard store.isConnected else { return }
            let generation = store.beginAttachmentsLoadCycle()
            let trimmed = store.attachmentSearchQuery.trimmingCharacters(in: .whitespacesAndNewlines)
            if !trimmed.isEmpty {
                try? await Task.sleep(for: .milliseconds(160))
                guard !Task.isCancelled else { return }
            }
            await store.loadAttachments(expectedGeneration: generation)
            guard !Task.isCancelled else { return }
            if trimmed.isEmpty {
                store.cacheBaseAttachmentCatalog(store.indexedAttachments)
            } else if store.includeAttachmentContentSearch {
                await store.refreshBaseAttachmentCatalogIfNeeded()
                let merged = store.combinedVisibleAttachments()
                if let sel = store.selectedAttachmentId, !merged.contains(where: { $0.id == sel }) {
                    store.selectedAttachmentId = merged.first?.id
                } else if store.selectedAttachmentId == nil {
                    store.selectedAttachmentId = merged.first?.id
                }
            }
        }
        .sheet(isPresented: $showExpenseLedger) {
            ReceiptExpenseLedgerSheetView(store: store)
        }
        .sheet(isPresented: $showVersionDiff) {
            AttachmentVersionDiffSheetView(store: store)
        }
    }

    private var hubHeader: some View {
        VStack(alignment: .leading, spacing: PlumeMetrics.space2 + 2) {
            HStack(spacing: PlumeMetrics.space2) {
                ZStack {
                    PlumeMetrics.roundedShape(PlumeMetrics.radiusSm)
                        .fill(palette.accentPrimarySoft)
                    Image(systemName: "paperclip")
                        .font(.system(size: 12, weight: .semibold))
                        .foregroundStyle(palette.accentPrimary)
                }
                .frame(width: 26, height: 26)

                VStack(alignment: .leading, spacing: 1) {
                    Text(SmartFolder.attachments.localizedTitle(localeCode: store.effectiveLocaleCode))
                        .plumeFont(PlumeTypography.callout)
                        .fontWeight(.semibold)
                        .foregroundStyle(palette.inkPrimary)
                        .lineLimit(1)
                    Text(store.lf("attachments.header.count", displayedHeaderCount))
                        .plumeFont(PlumeTypography.timestamp)
                        .foregroundStyle(palette.inkTertiary)
                }
                .layoutPriority(1)

                Spacer(minLength: PlumeMetrics.space2)

                if store.accounts.count > 1 || store.attachmentAccountFilter != nil {
                    accountFilterMenu
                }
            }

            // Compact search capsule + Content toggle
            HStack(spacing: PlumeMetrics.space2) {
                HStack(spacing: PlumeMetrics.space2) {
                    Image(systemName: "magnifyingglass")
                        .font(.system(size: 11.5, weight: .medium))
                        .foregroundStyle(store.attachmentSearchQuery.isEmpty ? palette.inkTertiary : palette.accentPrimary)

                    TextField(
                        store.l("attachments.search.placeholder"),
                        text: $store.attachmentSearchQuery
                    )
                    .textFieldStyle(.plain)
                    .plumeFont(PlumeTypography.caption)
                    .foregroundStyle(palette.inkPrimary)
                    .frame(minWidth: 0, maxWidth: .infinity)

                    if !store.attachmentSearchQuery.isEmpty {
                        Button {
                            store.attachmentSearchQuery = ""
                        } label: {
                            Image(systemName: "xmark.circle.fill")
                                .font(.system(size: 12))
                                .foregroundStyle(palette.inkTertiary)
                        }
                        .buttonStyle(.plain)
                        .focusEffectDisabled()
                        .help(store.l("list.search.clear"))
                        .accessibilityLabel(store.l("list.search.clear"))
                    }
                }
                .frame(minWidth: 0, maxWidth: .infinity)
                .padding(.horizontal, 10)
                .padding(.vertical, 6)
                .background(
                    Capsule().fill(palette.surfaceSubtle)
                )
                .overlay(
                    Capsule().strokeBorder(palette.borderSubtle, lineWidth: 1)
                )

                AttachmentContentSearchToggleChip(store: store)
            }

            // Wrapping tool actions — avoids competing with the search field width
            AttachmentFlowLayout(horizontalSpacing: 6, verticalSpacing: 6) {
                AttachmentIndexContentsButton(store: store)
                expenseLedgerButton
                versionDiffButton
            }

            // Wrapping category pills — zero horizontal right-edge clipping
            AttachmentFlowLayout(horizontalSpacing: 6, verticalSpacing: 6) {
                ForEach(AttachmentCategory.filterCases) { category in
                    categoryPill(category)
                }
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(PlumeMetrics.space3)
        .background(reduceTransparency ? palette.canvasList : palette.canvasList.opacity(0.95))
    }

    private var expenseLedgerButton: some View {
        Button {
            showExpenseLedger = true
        } label: {
            HStack(spacing: 5) {
                Image(systemName: "doc.text.magnifyingglass")
                    .font(.system(size: 10.5, weight: .semibold))
                    .foregroundStyle(palette.accentPrimary)
                Text(ReceiptExpenseLedgerL10n.string("ledger.hub.open_button", localeCode: store.effectiveLocaleCode))
                    .plumeFont(PlumeTypography.caption)
                    .fontWeight(.semibold)
                    .foregroundStyle(palette.inkPrimary)
                    .lineLimit(1)
            }
            .padding(.horizontal, 9)
            .padding(.vertical, 4.5)
            .background(Capsule().fill(palette.accentPrimarySoft))
            .overlay(
                Capsule().strokeBorder(
                    palette.accentPrimary.opacity(palette.isDark ? 0.34 : 0.22),
                    lineWidth: 1
                )
            )
        }
        .buttonStyle(PlumePressButtonStyle())
        .focusEffectDisabled()
        .fixedSize(horizontal: true, vertical: false)
        .help(ReceiptExpenseLedgerL10n.string("ledger.hub.open_help", localeCode: store.effectiveLocaleCode))
    }

    private var versionDiffButton: some View {
        Button {
            showVersionDiff = true
        } label: {
            HStack(spacing: 4) {
                Image(systemName: "arrow.left.arrow.right.square")
                    .font(.system(size: 10.5, weight: .semibold))
                    .foregroundStyle(palette.accentPrimary)
                Text(AttachmentVersionDiffL10n.string("diff.hub.open_button", localeCode: store.effectiveLocaleCode))
                    .plumeFont(PlumeTypography.caption)
                    .fontWeight(.semibold)
                    .foregroundStyle(palette.inkPrimary)
                    .lineLimit(1)
            }
            .padding(.horizontal, 8)
            .padding(.vertical, 4.5)
            .background(Capsule().fill(palette.surfaceSubtle))
            .overlay(
                Capsule().strokeBorder(palette.borderSubtle, lineWidth: 1)
            )
        }
        .buttonStyle(PlumePressButtonStyle())
        .focusEffectDisabled()
        .fixedSize(horizontal: true, vertical: false)
        .help(AttachmentVersionDiffL10n.string("diff.hub.open_help", localeCode: store.effectiveLocaleCode))
    }

    private var accountFilterMenu: some View {
        Menu {
            Button {
                store.attachmentAccountFilter = nil
            } label: {
                if store.attachmentAccountFilter == nil {
                    Label(store.l("attachments.filter.all_accounts"), systemImage: "checkmark")
                } else {
                    Text(store.l("attachments.filter.all_accounts"))
                }
            }
            Divider()
            ForEach(store.accounts) { acct in
                Button {
                    store.attachmentAccountFilter = acct.id
                } label: {
                    if store.attachmentAccountFilter == acct.id {
                        Label(acct.displayName, systemImage: "checkmark")
                    } else {
                        Text(acct.displayName)
                    }
                }
            }
        } label: {
            HStack(spacing: 4) {
                if let aid = store.attachmentAccountFilter,
                   let acct = store.accounts.first(where: { $0.id == aid }) {
                    Circle()
                        .fill(acct.color.swiftUIColor)
                        .frame(width: 6, height: 6)
                }
                Text(selectedAccountDisplayName)
                    .plumeFont(PlumeTypography.caption)
                    .fontWeight(.medium)
                    .lineLimit(1)
                    .truncationMode(.tail)
                Image(systemName: "chevron.down")
                    .font(.system(size: 8.5, weight: .semibold))
            }
            .foregroundStyle(store.attachmentAccountFilter == nil ? palette.inkSecondary : palette.inkPrimary)
            .padding(.horizontal, 8)
            .padding(.vertical, 4.5)
            .background(
                Capsule().fill(store.attachmentAccountFilter == nil ? palette.surfaceSubtle : palette.surfaceSelection)
            )
            .overlay(
                Capsule().strokeBorder(
                    store.attachmentAccountFilter == nil ? palette.borderSubtle : palette.surfaceSelectionBorder,
                    lineWidth: 1
                )
            )
        }
        .menuStyle(.borderlessButton)
        .menuIndicator(.hidden)
        .focusEffectDisabled()
        .frame(maxWidth: 160, alignment: .trailing)
    }

    @ViewBuilder
    private func categoryPill(_ category: AttachmentCategory) -> some View {
        let isActive = store.attachmentCategoryFilter == category
        Button {
            PlumeMotion.perform(PlumeMotion.snappy, reduceMotion: reduceMotion) {
                store.attachmentCategoryFilter = category
            }
        } label: {
            HStack(spacing: 4) {
                if category != .all {
                    Image(systemName: category.systemImage)
                        .font(.system(size: 9.5, weight: .semibold))
                        .foregroundStyle(isActive ? categoryTint(category) : palette.inkTertiary)
                }
                Text(category.localizedTitle(localeCode: store.effectiveLocaleCode))
                    .plumeFont(PlumeTypography.caption)
                    .fontWeight(isActive ? .semibold : .medium)
            }
            .foregroundStyle(isActive ? palette.inkPrimary : palette.inkSecondary)
            .padding(.horizontal, 9)
            .padding(.vertical, 4.5)
            .background(
                Capsule().fill(isActive ? palette.surfaceSelection : palette.surfaceSubtle)
            )
            .overlay(
                Capsule().strokeBorder(
                    isActive ? palette.surfaceSelectionBorder : palette.borderSubtle,
                    lineWidth: 1
                )
            )
        }
        .buttonStyle(PlumePressButtonStyle())
        .focusEffectDisabled()
        .fixedSize(horizontal: true, vertical: false)
    }

    private func categoryTint(_ category: AttachmentCategory) -> Color {
        switch category {
        case .pdfInvoice: palette.accentDanger
        case .images: palette.accentOtp
        case .documents: palette.accentPrimary
        case .archives: palette.accentWarning
        case .all, .other: palette.inkSecondary
        }
    }
}

private struct AttachmentRowView: View {
    let item: IndexedAttachmentItem
    let isSelected: Bool
    let store: AppStore

    @Environment(\.plumePalette) private var palette
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var isHovered: Bool = false

    private var accountColor: Color {
        store.accounts.first(where: { $0.id == item.accountId })?.color.swiftUIColor ?? palette.accentPrimary
    }

    private var badgeTint: Color {
        switch item.category {
        case .pdfInvoice: palette.accentDanger
        case .images: palette.accentOtp
        case .documents: palette.accentPrimary
        case .archives: palette.accentWarning
        case .all, .other: palette.inkSecondary
        }
    }

    private var badgeBackground: Color {
        switch item.category {
        case .pdfInvoice: palette.accentDangerSoft
        case .images: palette.accentOtpSoft
        case .documents: palette.accentPrimarySoft
        case .archives: palette.accentWarningSoft
        case .all, .other: palette.surfaceSubtle
        }
    }

    var body: some View {
        let shape = PlumeMetrics.roundedShape(PlumeMetrics.radiusMd)
        let safetyReport = AttachmentSafetyAnalyzer.assess(
            filename: item.filename,
            contentType: item.contentType,
            sizeBytes: item.sizeBytes
        )
        HStack(alignment: .top, spacing: PlumeMetrics.space2 + 2) {
            ZStack {
                PlumeMetrics.roundedShape(PlumeMetrics.radiusSm + 2)
                    .fill(badgeBackground)
                Image(systemName: item.iconSystemName)
                    .font(.system(size: 13.5, weight: .semibold))
                    .foregroundStyle(badgeTint)
            }
            .frame(width: 32, height: 32)
            .padding(.top, 1)

            VStack(alignment: .leading, spacing: 3.5) {
                HStack(spacing: 5) {
                    Text(safetyReport.sanitizedDisplayName)
                        .plumeFont(PlumeTypography.callout)
                        .fontWeight(.semibold)
                        .foregroundStyle(palette.inkPrimary)
                        .lineLimit(1)
                        .truncationMode(.middle)

                    if safetyReport.level != .safe {
                        AttachmentSafetyBadge(
                            level: safetyReport.level,
                            localeCode: store.effectiveLocaleCode
                        )
                        .layoutPriority(1)
                    }
                }

                if !item.subject.isEmpty {
                    Text(item.subject)
                        .plumeFont(PlumeTypography.caption)
                        .foregroundStyle(palette.inkSecondary)
                        .lineLimit(1)
                }

                HStack(spacing: 5) {
                    Circle()
                        .fill(accountColor)
                        .frame(width: 6, height: 6)

                    Text(item.displaySender)
                        .plumeFont(PlumeTypography.timestamp)
                        .foregroundStyle(palette.inkTertiary)
                        .lineLimit(1)

                    Text("·")
                        .plumeFont(PlumeTypography.timestamp)
                        .foregroundStyle(palette.inkTertiary)

                    Text(AttachmentSizeFormatter.format(bytes: item.sizeBytes, locale: store.effectiveLocale))
                        .plumeFont(PlumeTypography.timestamp)
                        .foregroundStyle(palette.inkSecondary)
                        .monospacedDigit()
                        .fixedSize(horizontal: true, vertical: false)

                    Spacer(minLength: 4)

                    Text(
                        item.messageDate.formatted(
                            Date.FormatStyle(date: .abbreviated, time: .omitted, locale: store.effectiveLocale)
                        )
                    )
                    .plumeFont(PlumeTypography.timestamp)
                    .foregroundStyle(palette.inkTertiary)
                    .fixedSize(horizontal: true, vertical: false)
                }

                if let contentMatch = store.matchedContentSnippet(
                    for: item.id,
                    query: store.attachmentSearchQuery
                ) {
                    AttachmentContentSnippetView(
                        match: contentMatch,
                        localeCode: store.effectiveLocaleCode
                    )
                    .padding(.top, 2)
                }
            }
        }
        .padding(.horizontal, PlumeMetrics.space3)
        .padding(.vertical, PlumeMetrics.space2 + 2)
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
    }
}

struct AttachmentsHubEmptyState: View {
    let icon: String
    let title: String
    let subtitle: String

    @Environment(\.plumePalette) private var palette

    var body: some View {
        VStack(spacing: PlumeMetrics.space3) {
            ZStack {
                Circle()
                    .fill(palette.accentPrimarySoft)
                    .frame(width: 56, height: 56)
                Circle()
                    .strokeBorder(palette.accentPrimary.opacity(palette.isDark ? 0.30 : 0.18), lineWidth: 1)
                    .frame(width: 56, height: 56)
                Image(systemName: icon)
                    .font(.system(size: 22, weight: .medium))
                    .foregroundStyle(palette.accentPrimary)
            }

            VStack(spacing: 4) {
                Text(title)
                    .plumeFont(PlumeTypography.cardTitle)
                    .foregroundStyle(palette.inkPrimary)
                Text(subtitle)
                    .plumeFont(PlumeTypography.callout)
                    .foregroundStyle(palette.inkSecondary)
                    .multilineTextAlignment(.center)
                    .frame(maxWidth: 300)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .padding(PlumeMetrics.space6)
    }
}

/// Wrapping left-aligned horizontal flow layout for category pills and detail actions without right-edge clipping.
struct AttachmentFlowLayout: Layout {
    var horizontalSpacing: CGFloat = 6
    var verticalSpacing: CGFloat = 6

    func sizeThatFits(
        proposal: ProposedViewSize,
        subviews: Subviews,
        cache: inout ()
    ) -> CGSize {
        let maxWidth = proposal.width ?? .infinity
        var currentX: CGFloat = 0
        var currentY: CGFloat = 0
        var lineHeight: CGFloat = 0
        var maxUsedWidth: CGFloat = 0

        for subview in subviews {
            let size = subview.sizeThatFits(.unspecified)
            if currentX > 0 && currentX + size.width > maxWidth {
                currentX = 0
                currentY += lineHeight + verticalSpacing
                lineHeight = 0
            }
            maxUsedWidth = max(maxUsedWidth, currentX + size.width)
            currentX += size.width + horizontalSpacing
            lineHeight = max(lineHeight, size.height)
        }

        return CGSize(
            width: proposal.width ?? maxUsedWidth,
            height: subviews.isEmpty ? 0 : currentY + lineHeight
        )
    }

    func placeSubviews(
        in bounds: CGRect,
        proposal: ProposedViewSize,
        subviews: Subviews,
        cache: inout ()
    ) {
        var currentX = bounds.minX
        var currentY = bounds.minY
        var lineHeight: CGFloat = 0

        for subview in subviews {
            let size = subview.sizeThatFits(.unspecified)
            if currentX > bounds.minX && currentX + size.width > bounds.maxX {
                currentX = bounds.minX
                currentY += lineHeight + verticalSpacing
                lineHeight = 0
            }
            subview.place(
                at: CGPoint(x: currentX, y: currentY),
                proposal: ProposedViewSize(width: min(size.width, bounds.width), height: size.height)
            )
            currentX += size.width + horizontalSpacing
            lineHeight = max(lineHeight, size.height)
        }
    }
}
