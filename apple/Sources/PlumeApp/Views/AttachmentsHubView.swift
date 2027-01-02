import AppKit
import PlumeModels
import PlumeAppCore
import PlumeAttachmentsUI
import PlumeReaderUI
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
    @State var showAiCrossDocStudio: Bool = false
    @State var showAiSemanticFinderStudio: Bool = false
    @State var showAiBilingualPackStudio: Bool = false

    private func displayedHeaderCount(visibleCount: Int) -> Int64 {
        if store.hasActiveAttachmentFilters {
            return Int64(visibleCount)
        }
        return max(Int64(visibleCount), Int64(store.smartCounts.attachments))
    }

    var body: some View {
        let visibleAttachments = store.combinedVisibleAttachments()
        let presentation = store.attachmentEmptyPresentation(visibleAttachments: visibleAttachments)

        VStack(spacing: 0) {
            hubHeader(visibleCount: visibleAttachments.count)

            Rectangle()
                .fill(palette.borderSubtle)
                .frame(height: 1)

            switch presentation {
            case .loading where visibleAttachments.isEmpty:
                ProgressView()
                    .controlSize(.regular)
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
            case .emptyCatalog:
                AttachmentsHubEmptyState(
                    icon: "paperclip",
                    title: store.l("attachments.empty_list.title"),
                    subtitle: store.l("attachments.empty_list.subtitle")
                )
            case .noMatches:
                noMatchingAttachments
            case .loading, .chooseAttachment, .selected:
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
        .sheet(isPresented: $showAiCrossDocStudio) {
            aiCrossDocStudioSheet
        }
        .sheet(isPresented: $showAiSemanticFinderStudio) {
            aiSemanticFinderStudioSheet
        }
        .sheet(isPresented: $showAiBilingualPackStudio) {
            aiBilingualPackStudioSheet
        }
    }

    private var noMatchingAttachments: some View {
        VStack(spacing: 0) {
            AttachmentsHubEmptyState(
                icon: "line.3.horizontal.decrease.circle",
                title: store.l("attachments.empty_filter.title"),
                subtitle: store.l("attachments.empty_filter.subtitle")
            )
            .fixedSize(horizontal: false, vertical: true)

            Button(AttachmentEmptyPresentation.clearFiltersTitle(localeCode: store.effectiveLocaleCode)) {
                store.clearAttachmentFilters()
            }
            .buttonStyle(SettingsActionButtonStyle(variant: .primary))
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    private func hubHeader(visibleCount: Int) -> some View {
        let scope = AttachmentSearchScope(
            includeIndexedContent: store.includeAttachmentContentSearch,
            localeCode: store.effectiveLocaleCode
        )
        return VStack(alignment: .leading, spacing: PlumeMetrics.space2 + 2) {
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
                    Text(store.lf("attachments.header.count", displayedHeaderCount(visibleCount: visibleCount)))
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
                        text: $store.attachmentSearchQuery,
                        prompt: Text(scope.prompt)
                    )
                    .textFieldStyle(.plain)
                    .plumeFont(PlumeTypography.caption)
                    .foregroundStyle(palette.inkPrimary)
                    .frame(minWidth: 0, maxWidth: .infinity)
                    .accessibilityHint(Text(scope.help))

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
                .help(scope.help)

                AttachmentContentSearchToggleChip(store: store)
            }

            // Wrapping tool actions — avoids competing with the search field width
            AttachmentFlowLayout(horizontalSpacing: 6, verticalSpacing: 6) {
                AttachmentIndexContentsButton(store: store)
                expenseLedgerButton
                versionDiffButton
                aiCrossDocButton
                aiSemanticFinderButton
                aiBilingualPackButton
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
        let allAccounts = store.l("attachments.filter.all_accounts")
        let selected = store.accounts.first { $0.id == store.attachmentAccountFilter }
        let selectedLabel = selected.map { AttachmentSearchScope.AccountLabel(account: $0, accounts: store.accounts) }

        return Menu {
            Button {
                store.attachmentAccountFilter = nil
            } label: {
                if store.attachmentAccountFilter == nil {
                    Label(allAccounts, systemImage: "checkmark")
                } else {
                    Text(allAccounts)
                }
            }
            Divider()
            ForEach(store.accounts) { account in
                let label = AttachmentSearchScope.AccountLabel(account: account, accounts: store.accounts)
                Button {
                    store.attachmentAccountFilter = account.id
                } label: {
                    if store.attachmentAccountFilter == account.id {
                        Label(label.full, systemImage: "checkmark")
                    } else {
                        Text(label.full)
                    }
                }
            }
        } label: {
            HStack(spacing: 4) {
                if let selected {
                    Circle()
                        .fill(selected.color.swiftUIColor)
                        .frame(width: 6, height: 6)
                }
                Text(selectedLabel?.compact ?? allAccounts)
                    .plumeFont(PlumeTypography.caption)
                    .fontWeight(.medium)
                    .lineLimit(1)
                    .truncationMode(.middle)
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
        .help(selectedLabel?.full ?? allAccounts)
        .accessibilityLabel(Text(AttachmentContentIndexL10n.string(
            "attachment_index.search.account", localeCode: store.effectiveLocaleCode
        )))
        .accessibilityValue(Text(selectedLabel?.full ?? allAccounts))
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
                        .accessibilityHidden(true)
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
        .accessibilityAddTraits(isActive ? .isSelected : [])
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
                        .help(safetyReport.sanitizedDisplayName)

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

                AttachmentRowMetadataView(
                    presentation: AttachmentRowPresentation(item: item, locale: store.effectiveLocale),
                    accountColor: accountColor
                )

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
