import AppKit
import PlumeModels
import QuickLookUI
import SwiftUI

private struct AttachmentFilterTaskKey: Equatable {
    let isConnected: Bool
    let category: AttachmentCategory
    let accountId: String?
    let searchQuery: String
}

struct AttachmentsHubListView: View {
    @Bindable var store: AppStore
    @Environment(\.plumePalette) private var palette
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.accessibilityReduceTransparency) private var reduceTransparency

    private var hasActiveFilter: Bool {
        store.attachmentCategoryFilter != .all
            || store.attachmentAccountFilter != nil
            || !store.attachmentSearchQuery.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
    }

    private var displayedHeaderCount: Int64 {
        if hasActiveFilter {
            return Int64(store.indexedAttachments.count)
        }
        return max(Int64(store.indexedAttachments.count), Int64(store.smartCounts.attachments))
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

            if store.isLoadingAttachments && store.indexedAttachments.isEmpty {
                VStack(spacing: PlumeMetrics.space3) {
                    ProgressView()
                        .controlSize(.regular)
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            } else if store.indexedAttachments.isEmpty {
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
                    ForEach(store.indexedAttachments) { item in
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
                searchQuery: store.attachmentSearchQuery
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

                Spacer(minLength: PlumeMetrics.space2)

                if store.accounts.count > 1 || store.attachmentAccountFilter != nil {
                    accountFilterMenu
                }
            }

            // Compact search capsule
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
            .padding(.horizontal, 10)
            .padding(.vertical, 6)
            .background(
                Capsule().fill(palette.surfaceSubtle)
            )
            .overlay(
                Capsule().strokeBorder(palette.borderSubtle, lineWidth: 1)
            )

            // Wrapping category pills — zero horizontal right-edge clipping
            AttachmentFlowLayout(horizontalSpacing: 6, verticalSpacing: 6) {
                ForEach(AttachmentCategory.filterCases) { category in
                    categoryPill(category)
                }
            }
        }
        .padding(PlumeMetrics.space3)
        .background(reduceTransparency ? palette.canvasList : palette.canvasList.opacity(0.95))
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
        .fixedSize(horizontal: true, vertical: false)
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
                Text(item.filename)
                    .plumeFont(PlumeTypography.callout)
                    .fontWeight(.semibold)
                    .foregroundStyle(palette.inkPrimary)
                    .lineLimit(1)
                    .truncationMode(.middle)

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

                    Text(item.formattedSize)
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

struct AttachmentsHubDetailView: View {
    @Bindable var store: AppStore
    @Environment(\.plumePalette) private var palette

    private var selectedItem: IndexedAttachmentItem? {
        guard let id = store.selectedAttachmentId else { return nil }
        return store.indexedAttachments.first(where: { $0.id == id })
    }

    var body: some View {
        Group {
            if let item = selectedItem {
                ScrollView {
                    VStack(alignment: .leading, spacing: PlumeMetrics.space4) {
                        attachmentStudioCard(item)
                        sourceEmailCard(item)
                    }
                    .padding(PlumeMetrics.space5)
                }
                .background(palette.canvasDetail)
            } else {
                AttachmentsHubEmptyState(
                    icon: "paperclip",
                    title: store.l("attachments.empty_detail.title"),
                    subtitle: store.l("attachments.empty_detail.subtitle")
                )
            }
        }
        .background(palette.canvasDetail)
        .sheet(item: $store.quickLookSession) { session in
            AttachmentQuickLookSheet(session: session, store: store)
        }
    }

    private func attachmentStudioCard(_ item: IndexedAttachmentItem) -> some View {
        let isBusy = store.busyAttachmentIds.contains(item.id)
        let tint = categoryTint(item.category)
        let softBg = categorySoftBackground(item.category)
        let account = store.accounts.first(where: { $0.id == item.accountId })

        return PlumeGlassCard(
            cornerRadius: PlumeMetrics.radiusLg,
            padding: EdgeInsets(
                top: PlumeMetrics.space5,
                leading: PlumeMetrics.space5,
                bottom: PlumeMetrics.space5,
                trailing: PlumeMetrics.space5
            ),
            elevation: .card
        ) {
            VStack(alignment: .leading, spacing: PlumeMetrics.space4) {
                HStack(alignment: .center, spacing: PlumeMetrics.space3) {
                    ZStack {
                        PlumeMetrics.roundedShape(PlumeMetrics.radiusMd)
                            .fill(softBg)
                        PlumeMetrics.roundedShape(PlumeMetrics.radiusMd)
                            .strokeBorder(tint.opacity(palette.isDark ? 0.30 : 0.18), lineWidth: 1)
                        Image(systemName: item.iconSystemName)
                            .font(.system(size: 20, weight: .semibold))
                            .foregroundStyle(tint)
                    }
                    .frame(width: 48, height: 48)

                    VStack(alignment: .leading, spacing: 5) {
                        Text(item.filename)
                            .plumeFont(PlumeTypography.cardTitle)
                            .foregroundStyle(palette.inkPrimary)
                            .textSelection(.enabled)
                            .lineLimit(2)

                        HStack(spacing: PlumeMetrics.space2) {
                            Text(item.category.localizedTitle(localeCode: store.effectiveLocaleCode))
                                .plumeFont(PlumeTypography.timestamp)
                                .fontWeight(.semibold)
                                .foregroundStyle(tint)
                                .padding(.horizontal, 7)
                                .padding(.vertical, 2.5)
                                .background(Capsule().fill(softBg))
                                .fixedSize(horizontal: true, vertical: false)

                            if let account {
                                HStack(spacing: 5) {
                                    Circle()
                                        .fill(account.color.swiftUIColor)
                                        .frame(width: 6.5, height: 6.5)
                                    Text(account.displayName)
                                        .plumeFont(PlumeTypography.timestamp)
                                        .fontWeight(.medium)
                                        .foregroundStyle(palette.inkSecondary)
                                }
                                .padding(.horizontal, 8)
                                .padding(.vertical, 2.5)
                                .background(Capsule().fill(palette.surfaceSubtle))
                                .overlay(Capsule().strokeBorder(palette.borderSubtle, lineWidth: 1))
                                .fixedSize(horizontal: true, vertical: false)
                            }
                        }
                    }

                    Spacer(minLength: PlumeMetrics.space2)
                }

                // 3 Crisp Metadata Pills
                HStack(spacing: PlumeMetrics.space3) {
                    metadataPill(
                        label: store.l("attachments.stat.size"),
                        value: item.formattedSize,
                        monospaced: true
                    )
                    metadataPill(
                        label: store.l("attachments.stat.type"),
                        value: item.contentType,
                        monospaced: false
                    )
                    metadataPill(
                        label: store.l("attachments.stat.category"),
                        value: item.category.localizedTitle(localeCode: store.effectiveLocaleCode),
                        monospaced: false
                    )
                }

                Rectangle()
                    .fill(palette.borderSubtle)
                    .frame(height: 1)

                // Wrapping Action Bar — zero clipping on narrow detail widths
                AttachmentFlowLayout(horizontalSpacing: PlumeMetrics.space2, verticalSpacing: PlumeMetrics.space2) {
                    Button {
                        Task { await store.quickLookAttachment(item) }
                    } label: {
                        HStack(spacing: 6) {
                            if isBusy {
                                ProgressView()
                                    .controlSize(.small)
                                    .scaleEffect(0.75)
                                    .frame(width: 12, height: 12)
                                Text(store.l("attachments.action.preparing"))
                            } else {
                                Image(systemName: "eye")
                                    .font(.system(size: 11.5, weight: .semibold))
                                Text(store.l("attachments.action.quicklook"))
                            }
                        }
                        .plumeFont(PlumeTypography.callout)
                        .fontWeight(.semibold)
                        .foregroundStyle(palette.inkOnAccent)
                        .padding(.horizontal, PlumeMetrics.space3 + 2)
                        .padding(.vertical, 7)
                        .background(
                            PlumeMetrics.roundedShape(PlumeMetrics.radiusSm + 2)
                                .fill(palette.accentPrimary)
                        )
                    }
                    .buttonStyle(PlumePressButtonStyle())
                    .focusEffectDisabled()
                    .fixedSize(horizontal: true, vertical: false)
                    .disabled(isBusy)

                    Button {
                        Task { await store.saveAttachmentCopy(item) }
                    } label: {
                        HStack(spacing: 5) {
                            Image(systemName: "square.and.arrow.down")
                                .font(.system(size: 11.5, weight: .semibold))
                            Text(store.l("attachments.action.save_copy"))
                        }
                        .plumeFont(PlumeTypography.callout)
                        .fontWeight(.medium)
                        .foregroundStyle(palette.inkPrimary)
                        .padding(.horizontal, PlumeMetrics.space3)
                        .padding(.vertical, 7)
                        .background(
                            PlumeMetrics.roundedShape(PlumeMetrics.radiusSm + 2)
                                .fill(palette.surfaceSubtle)
                        )
                        .overlay(
                            PlumeMetrics.roundedShape(PlumeMetrics.radiusSm + 2)
                                .strokeBorder(palette.borderSubtle, lineWidth: 1)
                        )
                    }
                    .buttonStyle(PlumePressButtonStyle())
                    .focusEffectDisabled()
                    .fixedSize(horizontal: true, vertical: false)
                    .disabled(isBusy)

                    Button {
                        Task { await store.revealAttachmentInFinder(item) }
                    } label: {
                        HStack(spacing: 5) {
                            Image(systemName: "folder")
                                .font(.system(size: 11.5, weight: .medium))
                            Text(store.l("attachments.action.reveal_finder"))
                        }
                        .plumeFont(PlumeTypography.callout)
                        .fontWeight(.medium)
                        .foregroundStyle(palette.inkPrimary)
                        .padding(.horizontal, PlumeMetrics.space3)
                        .padding(.vertical, 7)
                        .background(
                            PlumeMetrics.roundedShape(PlumeMetrics.radiusSm + 2)
                                .fill(palette.surfaceSubtle)
                        )
                        .overlay(
                            PlumeMetrics.roundedShape(PlumeMetrics.radiusSm + 2)
                                .strokeBorder(palette.borderSubtle, lineWidth: 1)
                        )
                    }
                    .buttonStyle(PlumePressButtonStyle())
                    .focusEffectDisabled()
                    .fixedSize(horizontal: true, vertical: false)
                    .disabled(isBusy)

                    Button {
                        Task { await store.openSourceMessage(for: item) }
                    } label: {
                        HStack(spacing: 5) {
                            Image(systemName: "arrow.up.right")
                                .font(.system(size: 11, weight: .semibold))
                            Text(store.l("attachments.action.open_source"))
                        }
                        .plumeFont(PlumeTypography.callout)
                        .fontWeight(.medium)
                        .foregroundStyle(palette.inkSecondary)
                        .padding(.horizontal, PlumeMetrics.space3)
                        .padding(.vertical, 7)
                        .background(
                            PlumeMetrics.roundedShape(PlumeMetrics.radiusSm + 2)
                                .fill(Color.clear)
                        )
                        .overlay(
                            PlumeMetrics.roundedShape(PlumeMetrics.radiusSm + 2)
                                .strokeBorder(palette.borderSubtle, lineWidth: 1)
                        )
                    }
                    .buttonStyle(PlumePressButtonStyle())
                    .focusEffectDisabled()
                    .fixedSize(horizontal: true, vertical: false)
                }
            }
        }
    }

    private func sourceEmailCard(_ item: IndexedAttachmentItem) -> some View {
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
            VStack(alignment: .leading, spacing: PlumeMetrics.space2 + 2) {
                HStack(spacing: PlumeMetrics.space2) {
                    Text(store.l("attachments.source_email.section"))
                        .plumeFont(PlumeTypography.sectionHeader)
                        .foregroundStyle(palette.inkTertiary)

                    Spacer()

                    Text(
                        item.messageDate.formatted(
                            Date.FormatStyle(date: .abbreviated, time: .shortened, locale: store.effectiveLocale)
                        )
                    )
                    .plumeFont(PlumeTypography.timestamp)
                    .foregroundStyle(palette.inkTertiary)
                }

                HStack(alignment: .center, spacing: PlumeMetrics.space3) {
                    VStack(alignment: .leading, spacing: 3) {
                        Text(item.subject.isEmpty ? store.l("common.no_subject") : item.subject)
                            .plumeFont(PlumeTypography.callout)
                            .fontWeight(.semibold)
                            .foregroundStyle(palette.inkPrimary)
                            .lineLimit(2)

                        HStack(spacing: 5) {
                            Text(item.displaySender)
                                .plumeFont(PlumeTypography.caption)
                                .fontWeight(.medium)
                                .foregroundStyle(palette.inkSecondary)
                                .lineLimit(1)
                            if !item.senderAddr.isEmpty && item.senderAddr != item.displaySender {
                                Text("<\(item.senderAddr)>")
                                    .plumeFont(PlumeTypography.timestamp)
                                    .foregroundStyle(palette.inkTertiary)
                                    .lineLimit(1)
                                    .truncationMode(.middle)
                            }
                        }
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)

                    Button {
                        Task { await store.openSourceMessage(for: item) }
                    } label: {
                        HStack(spacing: 4) {
                            Text(store.l("attachments.source_email.open"))
                                .plumeFont(PlumeTypography.caption)
                                .fontWeight(.semibold)
                            Image(systemName: "arrow.right")
                                .font(.system(size: 10, weight: .semibold))
                        }
                        .foregroundStyle(palette.accentPrimary)
                        .padding(.horizontal, 10)
                        .padding(.vertical, 6)
                        .background(
                            PlumeMetrics.roundedShape(PlumeMetrics.radiusSm + 2)
                                .fill(palette.accentPrimarySoft)
                        )
                    }
                    .buttonStyle(PlumePressButtonStyle())
                    .focusEffectDisabled()
                    .fixedSize(horizontal: true, vertical: false)
                }
            }
        }
    }

    private func metadataPill(label: String, value: String, monospaced: Bool) -> some View {
        VStack(alignment: .leading, spacing: 3) {
            Text(label)
                .plumeFont(PlumeTypography.timestamp)
                .foregroundStyle(palette.inkTertiary)
                .lineLimit(1)
            Group {
                if monospaced {
                    Text(value)
                        .font(.system(size: 13.5, weight: .semibold, design: .rounded))
                        .monospacedDigit()
                } else {
                    Text(value)
                        .plumeFont(PlumeTypography.callout)
                        .fontWeight(.semibold)
                }
            }
            .foregroundStyle(palette.inkPrimary)
            .lineLimit(1)
            .truncationMode(.middle)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.horizontal, PlumeMetrics.space3)
        .padding(.vertical, PlumeMetrics.space2 + 2)
        .background(
            PlumeMetrics.roundedShape(PlumeMetrics.radiusSm + 2)
                .fill(palette.surfaceSubtle)
        )
        .overlay(
            PlumeMetrics.roundedShape(PlumeMetrics.radiusSm + 2)
                .strokeBorder(palette.borderSubtle, lineWidth: 1)
        )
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

    private func categorySoftBackground(_ category: AttachmentCategory) -> Color {
        switch category {
        case .pdfInvoice: palette.accentDangerSoft
        case .images: palette.accentOtpSoft
        case .documents: palette.accentPrimarySoft
        case .archives: palette.accentWarningSoft
        case .all, .other: palette.surfaceSubtle
        }
    }
}

private struct AttachmentsHubEmptyState: View {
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
private struct AttachmentFlowLayout: Layout {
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

// MARK: - Native Embedded QuickLook Preview Sheet

/// Embeds Apple's `QLPreviewView` so QuickLook renders PDFs, images, text, Markdown,
/// Office documents, and archives reliably inside macOS SwiftUI `NavigationSplitView`.
private struct EmbeddedQLPreviewView: NSViewRepresentable {
    let url: URL

    func makeNSView(context: Context) -> QLPreviewView {
        let view = QLPreviewView(frame: .zero, style: .normal) ?? QLPreviewView()
        view.autostarts = true
        view.shouldCloseWithWindow = true
        view.previewItem = url as NSURL
        return view
    }

    func updateNSView(_ nsView: QLPreviewView, context: Context) {
        if (nsView.previewItem?.previewItemURL) != url {
            nsView.previewItem = url as NSURL
            nsView.refreshPreviewItem()
        }
    }

    static func dismantleNSView(_ nsView: QLPreviewView, coordinator: ()) {
        nsView.close()
    }
}

private struct AttachmentQuickLookSheet: View {
    let session: AttachmentQuickLookSession
    @Bindable var store: AppStore
    @Environment(\.dismiss) private var dismiss
    @Environment(\.plumePalette) private var palette

    var body: some View {
        VStack(spacing: 0) {
            HStack(spacing: PlumeMetrics.space3) {
                ZStack {
                    PlumeMetrics.roundedShape(PlumeMetrics.radiusSm)
                        .fill(palette.accentPrimarySoft)
                    Image(systemName: session.item.category.systemImage)
                        .font(.system(size: 13, weight: .semibold))
                        .foregroundStyle(palette.accentPrimary)
                }
                .frame(width: 28, height: 28)

                VStack(alignment: .leading, spacing: 2) {
                    Text(session.item.filename)
                        .plumeFont(PlumeTypography.callout)
                        .fontWeight(.semibold)
                        .foregroundStyle(palette.inkPrimary)
                        .lineLimit(1)
                    Text(
                        "\(session.item.category.localizedTitle(localeCode: store.effectiveLocaleCode)) · \(ByteCountFormatter.string(fromByteCount: Int64(session.item.sizeBytes), countStyle: .file))"
                    )
                    .plumeFont(PlumeTypography.timestamp)
                    .foregroundStyle(palette.inkSecondary)
                    .lineLimit(1)
                }

                Spacer(minLength: PlumeMetrics.space2)

                HStack(spacing: PlumeMetrics.space2) {
                    Button {
                        NSWorkspace.shared.open(session.fileURL)
                    } label: {
                        HStack(spacing: 5) {
                            Image(systemName: "arrow.up.forward.app")
                                .font(.system(size: 11, weight: .medium))
                            Text(store.l("attachments.action.open_external"))
                                .plumeFont(PlumeTypography.caption)
                                .fontWeight(.medium)
                        }
                        .foregroundStyle(palette.inkPrimary)
                        .padding(.horizontal, 10)
                        .padding(.vertical, 5.5)
                        .background(
                            PlumeMetrics.roundedShape(PlumeMetrics.radiusSm)
                                .fill(palette.surfaceSubtle)
                        )
                        .overlay(
                            PlumeMetrics.roundedShape(PlumeMetrics.radiusSm)
                                .strokeBorder(palette.borderSubtle, lineWidth: 1)
                        )
                    }
                    .buttonStyle(PlumePressButtonStyle())
                    .focusEffectDisabled()

                    Button {
                        NSWorkspace.shared.activateFileViewerSelecting([session.fileURL])
                    } label: {
                        HStack(spacing: 5) {
                            Image(systemName: "folder")
                                .font(.system(size: 11, weight: .medium))
                            Text(store.l("attachments.action.reveal_finder"))
                                .plumeFont(PlumeTypography.caption)
                                .fontWeight(.medium)
                        }
                        .foregroundStyle(palette.inkPrimary)
                        .padding(.horizontal, 10)
                        .padding(.vertical, 5.5)
                        .background(
                            PlumeMetrics.roundedShape(PlumeMetrics.radiusSm)
                                .fill(palette.surfaceSubtle)
                        )
                        .overlay(
                            PlumeMetrics.roundedShape(PlumeMetrics.radiusSm)
                                .strokeBorder(palette.borderSubtle, lineWidth: 1)
                        )
                    }
                    .buttonStyle(PlumePressButtonStyle())
                    .focusEffectDisabled()

                    PlumeIconButton(
                        systemImage: "xmark",
                        size: 26,
                        iconSize: 11,
                        helpText: store.l("action.close"),
                        accessibilityLabelText: store.l("action.close")
                    ) {
                        store.quickLookSession = nil
                        dismiss()
                    }
                }
            }
            .padding(.horizontal, PlumeMetrics.space4)
            .padding(.vertical, PlumeMetrics.space3)
            .background(palette.canvasDetail)

            Rectangle()
                .fill(palette.borderSubtle)
                .frame(height: 1)

            EmbeddedQLPreviewView(url: session.fileURL)
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .clipShape(PlumeMetrics.roundedShape(PlumeMetrics.radiusMd))
                .overlay(
                    PlumeMetrics.roundedShape(PlumeMetrics.radiusMd)
                        .strokeBorder(palette.borderSubtle, lineWidth: 1)
                )
                .plumeShadow(palette.shadowContact)
                .padding(PlumeMetrics.space4)
                .background(palette.canvasList)

            Rectangle()
                .fill(palette.borderSubtle)
                .frame(height: 1)

            HStack(spacing: PlumeMetrics.space3) {
                HStack(spacing: 6) {
                    Image(systemName: "envelope")
                        .font(.system(size: 11, weight: .medium))
                        .foregroundStyle(palette.inkSecondary)
                    Text("\(session.item.displaySender) · \(session.item.subject)")
                        .plumeFont(PlumeTypography.caption)
                        .foregroundStyle(palette.inkSecondary)
                        .lineLimit(1)
                }

                Spacer(minLength: PlumeMetrics.space2)

                Button {
                    Task { await store.saveAttachmentCopy(session.item) }
                } label: {
                    HStack(spacing: 5) {
                        Image(systemName: "square.and.arrow.down")
                            .font(.system(size: 11, weight: .medium))
                        Text(store.l("attachments.action.save_copy"))
                            .plumeFont(PlumeTypography.caption)
                            .fontWeight(.medium)
                    }
                    .foregroundStyle(palette.inkPrimary)
                    .padding(.horizontal, 10)
                    .padding(.vertical, 5)
                    .background(
                        PlumeMetrics.roundedShape(PlumeMetrics.radiusSm)
                            .fill(palette.surfaceSubtle)
                    )
                    .overlay(
                        PlumeMetrics.roundedShape(PlumeMetrics.radiusSm)
                            .strokeBorder(palette.borderSubtle, lineWidth: 1)
                    )
                }
                .buttonStyle(PlumePressButtonStyle())
                .focusEffectDisabled()

                Button {
                    let target = session.item
                    store.quickLookSession = nil
                    dismiss()
                    Task { await store.openSourceMessage(for: target) }
                } label: {
                    HStack(spacing: 5) {
                        Image(systemName: "arrow.up.right")
                            .font(.system(size: 10.5, weight: .semibold))
                        Text(store.l("attachments.action.open_source"))
                            .plumeFont(PlumeTypography.caption)
                            .fontWeight(.semibold)
                    }
                    .foregroundStyle(palette.inkOnAccent)
                    .padding(.horizontal, 11)
                    .padding(.vertical, 5.5)
                    .background(
                        PlumeMetrics.roundedShape(PlumeMetrics.radiusSm)
                            .fill(palette.accentPrimary)
                    )
                }
                .buttonStyle(PlumePressButtonStyle())
                .focusEffectDisabled()
            }
            .padding(.horizontal, PlumeMetrics.space4)
            .padding(.vertical, PlumeMetrics.space3 - 2)
            .background(palette.canvasDetail)
        }
        .frame(width: 760, height: 600)
        .background(palette.canvasDetail)
        .onExitCommand {
            store.quickLookSession = nil
            dismiss()
        }
    }
}
