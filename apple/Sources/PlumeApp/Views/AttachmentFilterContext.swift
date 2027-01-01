import Foundation
import PlumeAppCore
import PlumeModels
import SwiftUI

struct AttachmentFilterContext {
    enum Kind: Hashable {
        case query, account, category

        func title(localeCode: String) -> String {
            let isChinese = localeCode.hasPrefix("zh")
            switch self {
            case .query: return isChinese ? "关键词" : "Keyword"
            case .account: return isChinese ? "账户" : "Account"
            case .category: return isChinese ? "分类" : "Category"
            }
        }

        func removalTitle(localeCode: String) -> String {
            let isChinese = localeCode.hasPrefix("zh")
            switch self {
            case .query: return isChinese ? "清除关键词" : "Clear keyword"
            case .account: return isChinese ? "移除账户筛选" : "Remove account filter"
            case .category: return isChinese ? "移除分类筛选" : "Remove category filter"
            }
        }
    }

    struct Row: Identifiable {
        let kind: Kind
        let value: String

        var id: Kind { kind }
    }

    let rows: [Row]

    var allowsIndividualRemoval: Bool { rows.count > 1 }

    @MainActor
    init?(presentation: AttachmentEmptyPresentation, store: AppStore) {
        guard presentation == .noMatches else { return nil }

        var rows: [Row] = []
        let query = store.attachmentSearchQuery.trimmingCharacters(in: .whitespacesAndNewlines)
        if !query.isEmpty {
            rows.append(Row(kind: .query, value: query))
        }
        if let accountID = store.attachmentAccountFilter,
           let account = store.accounts.first(where: { $0.id == accountID }) {
            let name = account.displayName.trimmingCharacters(in: .whitespacesAndNewlines)
            rows.append(Row(kind: .account, value: name.isEmpty ? account.email.address : name))
        }
        if store.attachmentCategoryFilter != .all {
            rows.append(Row(
                kind: .category,
                value: store.attachmentCategoryFilter.localizedTitle(localeCode: store.effectiveLocaleCode)
            ))
        }
        guard !rows.isEmpty else { return nil }
        self.rows = rows
    }
}

extension AppStore {
    func removeAttachmentFilter(_ kind: AttachmentFilterContext.Kind) {
        // 使用原有筛选属性，让附件列表的任务按原路径刷新。
        switch kind {
        case .query: attachmentSearchQuery = ""
        case .account: attachmentAccountFilter = nil
        case .category: attachmentCategoryFilter = .all
        }
    }
}

struct AttachmentFilterContextView: View {
    let context: AttachmentFilterContext
    let localeCode: String
    let remove: (AttachmentFilterContext.Kind) -> Void

    @Environment(\.plumePalette) private var palette

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: PlumeMetrics.space3) {
                Label {
                    Text(localeCode.hasPrefix("zh") ? "当前筛选" : "Active Filters")
                        .plumeFont(PlumeTypography.cardTitle)
                        .foregroundStyle(palette.inkPrimary)
                } icon: {
                    Image(systemName: "slider.horizontal.3")
                        .foregroundStyle(palette.accentPrimary)
                }
                .accessibilityAddTraits(.isHeader)

                VStack(alignment: .leading, spacing: 0) {
                    ForEach(context.rows) { row in
                        if row.id != context.rows.first?.id {
                            Divider()
                        }
                        filterRow(row)
                    }
                }
                .background(PlumeMetrics.roundedShape(PlumeMetrics.radiusMd).fill(palette.surfaceCard))
                .overlay(
                    PlumeMetrics.roundedShape(PlumeMetrics.radiusMd)
                        .strokeBorder(palette.borderSubtle, lineWidth: 1)
                        .allowsHitTesting(false)
                )
            }
            .frame(maxWidth: 380, alignment: .leading)
            .padding(PlumeMetrics.space6)
            .frame(maxWidth: .infinity)
        }
        .defaultScrollAnchor(.center, for: .alignment)
        .scrollBounceBehavior(.basedOnSize)
    }

    private func filterRow(_ row: AttachmentFilterContext.Row) -> some View {
        HStack(alignment: .top, spacing: PlumeMetrics.space3) {
            VStack(alignment: .leading, spacing: 3) {
                Text(row.kind.title(localeCode: localeCode))
                    .plumeFont(PlumeTypography.caption)
                    .foregroundStyle(palette.inkSecondary)

                Text(row.value)
                    .plumeFont(PlumeTypography.callout)
                    .foregroundStyle(palette.inkPrimary)
                    .lineLimit(nil)
                    .fixedSize(horizontal: false, vertical: true)
                    .textSelection(.enabled)
            }
            .accessibilityElement(children: .combine)
            .frame(maxWidth: .infinity, alignment: .leading)

            if context.allowsIndividualRemoval {
                let actionTitle = row.kind.removalTitle(localeCode: localeCode)
                PlumeIconButton(
                    systemImage: "xmark",
                    size: 26,
                    iconSize: 10,
                    helpText: actionTitle,
                    accessibilityLabelText: actionTitle
                ) {
                    remove(row.kind)
                }
            }
        }
        .padding(.horizontal, PlumeMetrics.space4)
        .padding(.vertical, PlumeMetrics.space3)
    }
}
