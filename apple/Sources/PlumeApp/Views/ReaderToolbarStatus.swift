import PlumeModels

struct ReaderToolbarStatus {
    let name: String
    let value: String
    let help: String
    let showsStatusIndicator: Bool

    init(_ message: MessageSummary, isDraft: Bool, isExpanded: Bool, localeCode: String) {
        func localized(_ key: String) -> String {
            L10n.string(key, localeCode: localeCode)
        }

        let isChinese = localeCode == "zh-Hans"
        let operation = localized(isExpanded ? "subscriptions.ai_digest.collapse" : "subscriptions.ai_digest.expand")
        let actions = localized("compose.more_actions")
        name = isChinese ? operation + actions : "\(operation) \(actions.lowercased())"
        let visibility = isChinese
            ? (isExpanded ? "已展开" : "已收起")
            : (isExpanded ? "Expanded" : "Collapsed")

        // 展开后各按钮会显示自身状态，汇总只覆盖当前被收起的第二行。
        let statuses = isExpanded ? [] : Self.hiddenStatuses(message, isDraft: isDraft, localeCode: localeCode)
        let summary = statuses.joined(separator: isChinese ? "、" : ", ")
        showsStatusIndicator = !statuses.isEmpty
        value = statuses.isEmpty ? visibility : visibility + (isChinese ? "。" : ". ") + summary
        help = statuses.isEmpty ? name : "\(name)\n\(summary)"
    }

    private static func hiddenStatuses(_ message: MessageSummary, isDraft: Bool, localeCode: String) -> [String] {
        func localized(_ key: String) -> String {
            L10n.string(key, localeCode: localeCode)
        }

        var statuses: [String] = []
        if !isDraft, message.snoozeUntilTs != nil { statuses.append(localized("badge.snoozed")) }
        if !isDraft, message.followUpAtTs != nil { statuses.append(localized("badge.follow_up")) }
        if message.isPinned { statuses.append(localized("date_group.pinned")) }
        if !isDraft {
            if message.needsReply { statuses.append(localized("badge.needs_reply")) }
            if message.isMuted { statuses.append(localized("badge.muted")) }
            if message.category != .primary { statuses.append(message.category.localizedTitle(localeCode: localeCode)) }
        }
        if !message.labels.isEmpty {
            let title = localized("labels.picker.title")
            let names = message.labels.map(\.name)
            statuses.append(localeCode == "zh-Hans"
                ? "\(title)（\(names.joined(separator: "、"))）"
                : "\(title) (\(names.joined(separator: ", ")))")
        }
        return statuses
    }
}
