import PlumeModels

package struct VisibleMessageOrder: Equatable {
    let revision: Int
    package let ids: [String]

    func steppedMessageId(from currentId: String?, delta: Int) -> String? {
        guard let currentId, let index = ids.firstIndex(of: currentId) else { return ids.first }
        let distance = max(-index, min(ids.count - 1 - index, delta))
        return ids[index + distance]
    }
}

package extension AppStore {
    var visibleMessageOrder: VisibleMessageOrder? {
        guard let order = publishedMessageOrder, order.revision == messageOrderRevision else { return nil }
        return order
    }

    func renderedMessageOrder(
        rows: [MessageSummary],
        sections: [MessageDateSection<MessageSummary>]?
    ) -> VisibleMessageOrder {
        // 分组列表直接展开渲染用的区块，顺序包含置顶和每个日期内的行。
        let ids = sections?.flatMap { $0.items.map(\.id) } ?? rows.map(\.id)
        return VisibleMessageOrder(revision: messageOrderRevision, ids: ids)
    }

    func publishVisibleMessageOrder(_ order: VisibleMessageOrder) {
        guard order.revision == messageOrderRevision, messagesSelection == selection else { return }
        publishedMessageOrder = order
    }

    func clearVisibleMessageOrder() {
        publishedMessageOrder = nil
    }

    func navigationTarget(delta: Int) -> String? {
        guard messagesSelection == selection else { return nil }
        switch selection {
        case .smart(.scheduled), .smart(.tempMail), .smart(.subscriptions), .smart(.attachments):
            return nil
        default:
            break
        }

        if let visibleMessageOrder {
            return visibleMessageOrder.steppedMessageId(from: selectedMessageId, delta: delta)
        }
        // 刷新后的列表尚未发布新顺序时，保留选择，避免从原始列表选中隐藏行。
        guard publishedMessageOrder == nil else { return nil }
        switch selection {
        case .smart(.needsReply), .smart(.followUp), .smart(.sent), .smart(.snoozed),
             .smart(.drafts), .smart(.verificationCodes):
            return nil
        default:
            return MessageDateGroup.steppedMessageId(in: messages, currentId: selectedMessageId, delta: delta)
        }
    }
}
