import Foundation
import PlumeAppCore
import PlumeModels
import PlumeReaderKit
import SwiftUI

package struct SubscriptionHubScope {
    var searchQuery = ""
    var sort: SubscriptionSortOption = .recent
    var selectedAddresses: Set<String> = []
    private(set) var bulkSession: UUID?

    package init() {}

    var isSelecting: Bool { bulkSession != nil }

    mutating func toggleBulkSelection() {
        if isSelecting {
            endBulkSelection()
        } else {
            bulkSession = UUID()
        }
    }

    mutating func endBulkSelection() {
        bulkSession = nil
        selectedAddresses.removeAll()
    }

    mutating func retainSelection(in senders: [SubscriptionSenderSummary]) {
        guard isSelecting else { return }
        selectedAddresses.formIntersection(senders.map(\.senderAddr))
    }

    mutating func completeBulkAction(_ result: SubscriptionBulkActionResult, session: UUID) {
        // 异步操作返回时，用户可能已经离开并开启了新一轮多选。
        if bulkSession == session && result.failedCount == 0 && result.processedCount > 0 {
            selectedAddresses.removeAll()
        }
    }
}

package struct SubscriptionBulkReview {
    package struct Row: Identifiable {
        package let id: String
        package let identity: SubscriptionRowIdentity
        package let messageCount: UInt64

        fileprivate init(_ sender: SubscriptionSenderSummary) {
            id = sender.senderAddr
            identity = SubscriptionRowIdentity(sender)
            messageCount = sender.totalCount
        }
    }

    package let selectedSenders: [SubscriptionSenderSummary]
    package let visibleRows: [Row]
    package let hiddenRows: [Row]
    package let stats: SubscriptionBulkSelectionStats

    package init(
        senders: [SubscriptionSenderSummary],
        visibleSenders: [SubscriptionSenderSummary],
        selectedAddresses: Set<String>
    ) {
        let selected = senders.filter { selectedAddresses.contains($0.senderAddr) }
        let validAddresses = Set(selected.map(\.senderAddr))
        let visibleAddresses = Set(visibleSenders.map(\.senderAddr))

        selectedSenders = selected
        visibleRows = visibleSenders.filter { validAddresses.contains($0.senderAddr) }.map(Row.init)
        // 搜索和筛选只影响可见性，隐藏的勾选项仍在批量操作范围内。
        hiddenRows = selected.filter { !visibleAddresses.contains($0.senderAddr) }.map(Row.init)
        stats = SubscriptionHubFilterEngine.selectionStats(for: selected, selectedAddresses: validAddresses)
    }
}

struct SubscriptionBulkReviewView: View {
    let review: SubscriptionBulkReview
    let localeCode: String

    @Environment(\.plumePalette) private var palette

    var body: some View {
        ScrollView {
            LazyVStack(alignment: .leading, spacing: PlumeMetrics.space3) {
                VStack(alignment: .leading, spacing: PlumeMetrics.space1) {
                    Text(localized("subs_bulk.review.title"))
                        .plumeFont(PlumeTypography.cardTitle)
                        .foregroundStyle(palette.inkPrimary)
                        .accessibilityAddTraits(.isHeader)

                    if review.stats.selectedCount == 0 {
                        Text(localized("subs_bulk.review.empty"))
                            .plumeFont(PlumeTypography.callout)
                            .foregroundStyle(palette.inkSecondary)
                    } else {
                        Text("\(SubscriptionFilterCounts.description(for: review.stats.selectedCount, localeCode: localeCode)) · \(messageCount(review.stats.totalMessageCount))")
                            .plumeFont(PlumeTypography.callout)
                            .foregroundStyle(palette.inkSecondary)
                    }
                }
                .fixedSize(horizontal: false, vertical: true)

                if !review.visibleRows.isEmpty {
                    reviewRows(
                        review.visibleRows,
                        heading: review.hiddenRows.isEmpty ? nil : "subs_bulk.review.visible"
                    )
                }
                if !review.hiddenRows.isEmpty {
                    reviewRows(review.hiddenRows, heading: "subs_bulk.review.hidden")
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(PlumeMetrics.space5)
        }
    }

    private func reviewRows(_ rows: [SubscriptionBulkReview.Row], heading: String?) -> some View {
        Section {
            ForEach(rows) { row in
                VStack(alignment: .leading, spacing: PlumeMetrics.space1) {
                    Text(row.identity.title)
                        .plumeFont(PlumeTypography.callout)
                        .fontWeight(.semibold)
                        .foregroundStyle(palette.inkPrimary)
                    if let address = row.identity.secondaryAddress {
                        Text(address)
                            .plumeFont(PlumeTypography.caption)
                            .foregroundStyle(palette.inkSecondary)
                    }
                    Text(messageCount(row.messageCount))
                        .plumeFont(PlumeTypography.caption)
                        .foregroundStyle(palette.inkSecondary)
                }
                .fixedSize(horizontal: false, vertical: true)
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(PlumeMetrics.space3)
                .background(palette.surfaceSubtle, in: PlumeMetrics.roundedShape(PlumeMetrics.radiusSm))
                .accessibilityElement(children: .combine)
            }
        } header: {
            if let heading {
                Text(localized(heading))
                    .plumeFont(PlumeTypography.caption)
                    .fontWeight(.semibold)
                    .foregroundStyle(palette.inkSecondary)
                    .accessibilityAddTraits(.isHeader)
            }
        }
    }

    private func localized(_ key: String) -> String {
        SubscriptionBulkCleanupL10n.string(key, localeCode: localeCode)
    }

    private func messageCount(_ count: UInt64) -> String {
        SubscriptionBulkCleanupL10n.formatted(
            count == 1 ? "subs_bulk.review.message_count.one" : "subs_bulk.review.message_count",
            localeCode: localeCode,
            count
        )
    }
}
