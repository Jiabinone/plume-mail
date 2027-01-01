import Foundation
import PlumeAppCore
import PlumeModels
import PlumeTriageKit
import SwiftUI

/// 固定预览范围。确认时使用实时列表核对整批草稿。
struct DraftCleanupReview: Identifiable {
    let id = UUID()
    let targets: [MessageSummary]
    let hiddenCount: Int

    private let filter: DraftsTriageFilter
    private let searchText: String
    private let unreadOnly: Bool
    private let remoteSearch: Bool

    init(
        messages: [MessageSummary],
        filter: DraftsTriageFilter,
        folders: [FolderInfo] = [],
        searchText: String = "",
        unreadOnly: Bool = false,
        remoteSearch: Bool = false,
        now: Date = .now
    ) {
        self.filter = filter
        self.searchText = searchText
        self.unreadOnly = unreadOnly
        self.remoteSearch = remoteSearch
        let drafts = messages.filter { Self.isEligibleDraft($0, folders: folders) }
        targets = DraftsTriageEngine.filterAndSort(
            drafts, filter: .stale, sort: .newestEdited, now: now
        )
        let visible = DraftsTriageEngine.filterAndSort(
            targets, filter: filter, sort: .newestEdited, now: now
        )
        hiddenCount = targets.count - visible.count
    }

    static func isEligibleDraft(_ message: MessageSummary, folders: [FolderInfo]) -> Bool {
        // 搜索结果也可能包含已移入废纸篓、仍保留草稿标记的邮件。
        let path = message.folderPath.lowercased()
        let trashNames = ["trash", "deleted", "bin", "已删除", "废纸篓"]
        guard !trashNames.contains(where: { path.contains($0) }),
              !folders.contains(where: {
                  $0.accountId == message.accountId && $0.path == message.folderPath && $0.specialUse == .trash
              }) else { return false }
        return MessageSidebarRouter.destination(for: message, folders: folders) == .smart(.drafts)
    }

    func scopeDescription(localeCode: String) -> String {
        DraftsTriageL10n.format(
            targets.count == 1 ? "drafts.cleanup.scope.one" : "drafts.cleanup.scope",
            localeCode: localeCode, Int64(targets.count)
        )
    }

    func confirmedTargets(in current: Self?) -> [MessageSummary]? {
        guard let current, !targets.isEmpty,
              targets == current.targets,
              filter == current.filter,
              searchText == current.searchText,
              unreadOnly == current.unreadOnly,
              remoteSearch == current.remoteSearch
        else { return nil }

        return current.targets
    }
}

struct DraftCleanupReviewSheet: View {
    let review: DraftCleanupReview
    let canConfirm: Bool
    let localeCode: String
    let onCancel: () -> Void
    let onConfirm: () -> Void
    @Environment(\.plumePalette) private var palette

    var body: some View {
        VStack(spacing: 0) {
            HStack(spacing: 12) {
                Image(systemName: "doc.text.magnifyingglass")
                    .font(.system(size: 20, weight: .medium))
                    .foregroundStyle(palette.accentPrimary)
                    .frame(width: 40, height: 40)
                    .background(palette.accentPrimarySoft, in: PlumeMetrics.roundedShape(PlumeMetrics.radiusMd))
                    .accessibilityHidden(true)
                VStack(alignment: .leading, spacing: 4) {
                    Text(l("drafts.cleanup.title"))
                        .font(.title2.weight(.semibold))
                        .foregroundStyle(palette.inkPrimary)
                        .accessibilityAddTraits(.isHeader)
                    Text(review.scopeDescription(localeCode: localeCode))
                        .foregroundStyle(palette.inkSecondary)
                    if review.hiddenCount > 0 {
                        Label(
                            DraftsTriageL10n.format(
                                "drafts.cleanup.hidden", localeCode: localeCode, Int64(review.hiddenCount)
                            ),
                            systemImage: "line.3.horizontal.decrease.circle"
                        )
                        .foregroundStyle(palette.inkPrimary)
                    }
                }
            }
            .fixedSize(horizontal: false, vertical: true)
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.horizontal, 20)
            .padding(.vertical, 16)

            Divider()

            ViewThatFits(in: .vertical) {
                if review.targets.count <= 4 {
                    VStack(alignment: .leading, spacing: 0) { rows }
                        .fixedSize(horizontal: false, vertical: true)
                }
                ScrollView {
                    LazyVStack(alignment: .leading, spacing: 0) { rows }
                }
            }
            .frame(maxHeight: 288)
            .padding(.horizontal, 20)

            Divider()

            VStack(alignment: .leading, spacing: 12) {
                if !canConfirm {
                    Label(l("drafts.cleanup.changed"), systemImage: "exclamationmark.circle")
                        .font(.callout)
                }

                HStack {
                    Spacer()
                    Button(role: .cancel, action: onCancel) {
                        Text(L10n.string("action.cancel", localeCode: localeCode))
                    }
                    .buttonStyle(SettingsActionButtonStyle(variant: .secondary))
                    .keyboardShortcut(.cancelAction)

                    Button(role: .destructive, action: onConfirm) {
                        Label(l("drafts.cleanup.confirm"), systemImage: "trash")
                    }
                    .buttonStyle(SettingsActionButtonStyle(variant: .destructive))
                    .disabled(!canConfirm)
                }
            }
            .padding(.horizontal, 20)
            .padding(.vertical, 14)
        }
        .frame(width: 500)
        .background(palette.canvasDetail)
    }

    private var rows: some View {
        ForEach(review.targets) { draft in
            if draft.id != review.targets.first?.id { Divider() }
            row(draft)
        }
    }

    private func row(_ draft: MessageSummary) -> some View {
        let subject = DraftsTriageEngine.isMissingSubject(draft.subject)
            ? L10n.string("common.no_subject", localeCode: localeCode)
            : draft.subject
        let recipients = draft.to.isEmpty
            ? l("drafts.reader.no_to")
            : draft.to.map(\.address).joined(separator: ", ")
        let modified = Date(timeIntervalSince1970: TimeInterval(draft.dateTs))
            .formatted(Date.FormatStyle(date: .abbreviated, time: .shortened)
                .locale(Locale(identifier: localeCode)))

        return VStack(alignment: .leading, spacing: 4) {
            Text(verbatim: subject)
                .font(.body.weight(.semibold))
                .foregroundStyle(palette.inkPrimary)
            Text(DraftsTriageL10n.format("drafts.cleanup.recipients", localeCode: localeCode, recipients))
                .foregroundStyle(palette.inkSecondary)
            Text(DraftsTriageL10n.format("drafts.cleanup.modified", localeCode: localeCode, modified))
                .plumeFont(PlumeTypography.caption)
                .foregroundStyle(palette.inkSecondary)
        }
        .fixedSize(horizontal: false, vertical: true)
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.vertical, 10)
        .accessibilityElement(children: .combine)
    }

    private func l(_ key: String) -> String {
        DraftsTriageL10n.string(key, localeCode: localeCode)
    }
}
