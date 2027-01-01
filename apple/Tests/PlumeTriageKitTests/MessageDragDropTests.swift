import Foundation
import Testing
@testable import PlumeModels
@testable import PlumeTriageKit

@Suite(.serialized)
struct MessageDragDropTests {
    private func makeItem(
        id: String = "msg-1",
        accountId: String = "acct-personal",
        folderPath: String = "INBOX",
        subject: String = "Quarterly Review",
        senderLabel: String = "Alice",
        isStarred: Bool = false,
        needsReply: Bool = false,
        labelIds: [String] = []
    ) -> MessageDragItem {
        MessageDragItem(
            id: id,
            accountId: accountId,
            folderPath: folderPath,
            subject: subject,
            senderLabel: senderLabel,
            isStarred: isStarred,
            needsReply: needsReply,
            labelIds: labelIds
        )
    }

    @Test func payloadJSONRoundTripAndMalformedRejection() throws {
        let items = [
            makeItem(id: "m1", subject: "Design Spec", senderLabel: "Elena", labelIds: ["lbl-work"]),
            makeItem(id: "m2", accountId: "acct-work", folderPath: "Archive", isStarred: true, needsReply: true),
        ]
        let payload = MessageDragPayload(items: items)

        let json = try #require(payload.encodeJSON())
        let decoded = MessageDragPayload.decodeJSON(json)
        #expect(decoded == payload)
        #expect(decoded?.version == MessageDragPayload.currentVersion)
        #expect(decoded?.count == 2)
        #expect(MessageDragPayload.utTypeIdentifier == "app.plume.mail.message-drag-payload")

        // Legacy payload JSON without label_ids field still decodes cleanly
        let legacyJSON = """
        {"items":[{"account_id":"acct-1","folder_path":"INBOX","id":"m9","is_starred":false,"needs_reply":true,"sender_label":"Bob","subject":"Hi"}],"version":1}
        """
        let legacyDecoded = MessageDragPayload.decodeJSON(legacyJSON)
        #expect(legacyDecoded?.items.first?.id == "m9")
        #expect(legacyDecoded?.items.first?.labelIds == [])

        #expect(MessageDragPayload.decodeJSON("") == nil)
        #expect(MessageDragPayload.decodeJSON("   \n  ") == nil)
        #expect(MessageDragPayload.decodeJSON("{not-valid-json") == nil)
        #expect(MessageDragPayload.decodeJSON("{\"version\":99,\"items\":[]}") == nil)
    }

    @Test func messageSummaryInitializerCapturesFieldsAndLabels() {
        let summary = MessageSummary(
            id: "msg-42",
            accountId: "acct-work",
            folderPath: "Projects",
            uid: 42,
            threadId: "t-42",
            subject: "Sprint Demo",
            from: EmailAddress(name: "Nora Lin", address: "nora@example.com"),
            to: [EmailAddress(address: "team@example.com")],
            dateTs: 1_700_000_000,
            snippet: "See attached deck",
            isRead: false,
            isStarred: true,
            isDraft: false,
            hasAttachments: true,
            needsReply: true,
            labels: [MailLabel(id: "lbl-1", name: "Priority", color: "indigo")]
        )
        let item = MessageDragItem(message: summary)
        #expect(item.id == "msg-42")
        #expect(item.accountId == "acct-work")
        #expect(item.folderPath == "Projects")
        #expect(item.subject == "Sprint Demo")
        #expect(item.senderLabel == "Nora Lin")
        #expect(item.isStarred == true)
        #expect(item.needsReply == true)
        #expect(item.labelIds == ["lbl-1"])
    }

    @Test func previewTitleHandlesSingleMultiAndEmptyPayloads() {
        let single = MessageDragPayload(items: [
            makeItem(subject: "Launch Checklist", senderLabel: "Maya")
        ])
        #expect(single.previewTitle(localeCode: "en") == "Maya · Launch Checklist")
        #expect(single.previewTitle(localeCode: "zh-Hans") == "Maya · Launch Checklist")

        let noSubject = MessageDragPayload(items: [
            makeItem(subject: "  ", senderLabel: "Maya")
        ])
        #expect(noSubject.previewTitle(localeCode: "en") == "Maya · (No Subject)")
        #expect(noSubject.previewTitle(localeCode: "zh-Hans") == "Maya · （无主题）")

        let multi = MessageDragPayload(items: [
            makeItem(id: "m1"),
            makeItem(id: "m2"),
            makeItem(id: "m3"),
        ])
        #expect(multi.previewTitle(localeCode: "en") == "3 messages")
        #expect(multi.previewTitle(localeCode: "zh-CN") == "3 封邮件")

        let empty = MessageDragPayload(items: [])
        #expect(empty.previewTitle(localeCode: "en") == "No messages")
        #expect(empty.previewTitle(localeCode: "zh-Hans") == "无邮件")
    }

    @Test func folderDropValidationHandlesSameCrossMixedAndNoOp() {
        let target = SidebarDropTarget.folder(accountId: "acct-personal", path: "Receipts", displayName: "Receipts")

        // Single same-account different folder -> accept
        let singleSame = MessageDragPayload(items: [makeItem(id: "m1", accountId: "acct-personal", folderPath: "INBOX")])
        #expect(MessageDragDropValidator.evaluate(payload: singleSame, target: target) == .accept(eligibleCount: 1, skippedCount: 0))

        // Multi same-account -> accept
        let multiSame = MessageDragPayload(items: [
            makeItem(id: "m1", accountId: "acct-personal", folderPath: "INBOX"),
            makeItem(id: "m2", accountId: "acct-personal", folderPath: "Archive"),
        ])
        #expect(MessageDragDropValidator.evaluate(payload: multiSame, target: target) == .accept(eligibleCount: 2, skippedCount: 0))

        // All cross-account -> reject crossAccountMismatch
        let crossOnly = MessageDragPayload(items: [
            makeItem(id: "m3", accountId: "acct-work", folderPath: "INBOX"),
        ])
        #expect(MessageDragDropValidator.evaluate(payload: crossOnly, target: target) == .reject(reason: .crossAccountMismatch))

        // Mixed accounts + already in target -> accept eligible subset with accurate skippedCount
        let mixed = MessageDragPayload(items: [
            makeItem(id: "m1", accountId: "acct-personal", folderPath: "INBOX"),
            makeItem(id: "m2", accountId: "acct-work", folderPath: "INBOX"),
            makeItem(id: "m3", accountId: "acct-personal", folderPath: "Receipts"),
        ])
        let (eligible, eligibility) = MessageDragDropValidator.eligibleItems(in: mixed, for: target)
        #expect(eligibility == .accept(eligibleCount: 1, skippedCount: 2))
        #expect(eligible.map(\.id) == ["m1"])

        // Same-folder no-op (including case-insensitive INBOX)
        let alreadyInReceipts = MessageDragPayload(items: [
            makeItem(id: "m1", accountId: "acct-personal", folderPath: "Receipts"),
        ])
        #expect(MessageDragDropValidator.evaluate(payload: alreadyInReceipts, target: target) == .reject(reason: .alreadyInTargetFolder))

        let inboxTarget = SidebarDropTarget.folder(accountId: "acct-personal", path: "INBOX", displayName: "Inbox")
        let alreadyInInbox = MessageDragPayload(items: [
            makeItem(id: "m1", accountId: "acct-personal", folderPath: "inbox"),
        ])
        #expect(MessageDragDropValidator.evaluate(payload: alreadyInInbox, target: inboxTarget) == .reject(reason: .alreadyInTargetFolder))
    }

    @Test func smartFolderMatrixCoversAllFourteenCases() {
        let fromArchiveUnstarred = MessageDragPayload(items: [
            makeItem(id: "m1", accountId: "acct-1", folderPath: "Archive", isStarred: false, needsReply: false),
        ])
        let fromInboxUnstarred = MessageDragPayload(items: [
            makeItem(id: "m2", accountId: "acct-1", folderPath: "INBOX", isStarred: false, needsReply: false),
        ])

        let expectedSupported: Set<SmartFolder> = [
            .unifiedInbox, .needsReply, .followUp, .starred, .archive, .trash,
        ]
        #expect(SmartFolder.allCases.count == 14)

        for sf in SmartFolder.allCases {
            let target = SidebarDropTarget.smart(sf)
            let payload = (sf == .archive) ? fromInboxUnstarred : fromArchiveUnstarred
            let result = MessageDragDropValidator.evaluate(payload: payload, target: target)
            if expectedSupported.contains(sf) {
                #expect(target.isDropSupported == true, "Expected \(sf) to support drop")
                #expect(result == .accept(eligibleCount: 1, skippedCount: 0), "Expected accept for \(sf)")
            } else {
                #expect(target.isDropSupported == false, "Expected \(sf) to reject drop support")
                #expect(result == .reject(reason: .unsupportedTarget), "Expected unsupportedTarget for \(sf)")
            }
            #expect(target.isDestructive == (sf == .trash))
        }
    }

    @Test func smartFolderDuplicateAndFolderProtectionFiltersCorrectly() {
        // Unified Inbox rejects messages already in INBOX, skips INBOX messages in mixed selection
        let inboxMixed = MessageDragPayload(items: [
            makeItem(id: "m1", folderPath: "INBOX"),
            makeItem(id: "m2", folderPath: "Archive"),
        ])
        #expect(
            MessageDragDropValidator.evaluate(payload: inboxMixed, target: .smart(.unifiedInbox))
                == .accept(eligibleCount: 1, skippedCount: 1)
        )
        #expect(
            MessageDragDropValidator.evaluate(
                payload: MessageDragPayload(items: [makeItem(id: "m1", folderPath: "inbox")]),
                target: .smart(.unifiedInbox)
            ) == .reject(reason: .alreadyInTargetFolder)
        )

        // Archive rejects messages already in Archive
        #expect(
            MessageDragDropValidator.evaluate(
                payload: MessageDragPayload(items: [makeItem(id: "m1", folderPath: "Archive")]),
                target: .smart(.archive)
            ) == .reject(reason: .alreadyInTargetFolder)
        )

        // Starred filters already-starred messages and rejects if all starred
        let starMixed = MessageDragPayload(items: [
            makeItem(id: "m1", isStarred: true),
            makeItem(id: "m2", isStarred: false),
        ])
        let (starEligible, starRes) = MessageDragDropValidator.eligibleItems(in: starMixed, for: .smart(.starred))
        #expect(starRes == .accept(eligibleCount: 1, skippedCount: 1))
        #expect(starEligible.map(\.id) == ["m2"])

        let allStarred = MessageDragPayload(items: [makeItem(id: "m1", isStarred: true)])
        #expect(MessageDragDropValidator.evaluate(payload: allStarred, target: .smart(.starred)) == .reject(reason: .alreadyApplied))

        // Needs Reply filters already-marked messages and rejects if all marked
        let replyMixed = MessageDragPayload(items: [
            makeItem(id: "m1", needsReply: true),
            makeItem(id: "m2", needsReply: false),
        ])
        let (replyEligible, replyRes) = MessageDragDropValidator.eligibleItems(in: replyMixed, for: .smart(.needsReply))
        #expect(replyRes == .accept(eligibleCount: 1, skippedCount: 1))
        #expect(replyEligible.map(\.id) == ["m2"])

        let allNeedsReply = MessageDragPayload(items: [makeItem(id: "m1", needsReply: true)])
        #expect(MessageDragDropValidator.evaluate(payload: allNeedsReply, target: .smart(.needsReply)) == .reject(reason: .alreadyApplied))
    }

    @Test func labelDropAndEmptyPayloadEdgeCases() {
        let labelTarget = SidebarDropTarget.label(id: "lbl-finance", name: "Finance")

        let mixedLabels = MessageDragPayload(items: [
            makeItem(id: "m1", labelIds: ["lbl-finance"]),
            makeItem(id: "m2", labelIds: ["lbl-travel"]),
            makeItem(id: "m2", labelIds: ["lbl-travel"]), // duplicate id is deduplicated
        ])
        let (eligible, res) = MessageDragDropValidator.eligibleItems(in: mixedLabels, for: labelTarget)
        #expect(res == .accept(eligibleCount: 1, skippedCount: 1))
        #expect(eligible.map(\.id) == ["m2"])

        let allLabeled = MessageDragPayload(items: [
            makeItem(id: "m1", labelIds: ["lbl-finance"]),
        ])
        #expect(MessageDragDropValidator.evaluate(payload: allLabeled, target: labelTarget) == .reject(reason: .alreadyApplied))

        // Empty payload
        let empty = MessageDragPayload(items: [])
        #expect(MessageDragDropValidator.evaluate(payload: empty, target: labelTarget) == .reject(reason: .emptyPayload))
        #expect(MessageDragDropValidator.evaluate(payload: empty, target: .smart(.sent)) == .reject(reason: .unsupportedTarget))

        // Empty label id
        let invalidLabel = SidebarDropTarget.label(id: " ", name: "Blank")
        #expect(invalidLabel.isDropSupported == false)
        #expect(MessageDragDropValidator.evaluate(payload: mixedLabels, target: invalidLabel) == .reject(reason: .unsupportedTarget))
    }

    @Test func l10nHasCompleteEnZhParityAndMatchingPlaceholders() throws {
        let en = MessageDragDropL10n.en
        let zh = MessageDragDropL10n.zhHans

        #expect(!en.isEmpty)
        #expect(Set(en.keys) == Set(zh.keys))

        let placeholderRegex = try NSRegularExpression(pattern: "%(?:\\d+\\$)?(?:lld|ld|d|@|f)")
        for key in en.keys.sorted() {
            let enVal = en[key] ?? ""
            let zhVal = zh[key] ?? ""
            #expect(!enVal.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty, "Empty en for \(key)")
            #expect(!zhVal.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty, "Empty zh-Hans for \(key)")

            let enMatches = placeholderRegex.matches(in: enVal, range: NSRange(enVal.startIndex..., in: enVal))
                .map { (enVal as NSString).substring(with: $0.range) }
            let zhMatches = placeholderRegex.matches(in: zhVal, range: NSRange(zhVal.startIndex..., in: zhVal))
                .map { (zhVal as NSString).substring(with: $0.range) }
            #expect(enMatches == zhMatches, "Placeholder mismatch for \(key): \(enMatches) vs \(zhMatches)")
        }

        #expect(MessageDragDropL10n.resolvedLocaleCode(from: "zh-CN") == "zh-Hans")
        #expect(MessageDragDropL10n.resolvedLocaleCode(from: "zh_Hans") == "zh-Hans")
        #expect(MessageDragDropL10n.resolvedLocaleCode(from: "en-US") == "en")
    }
}
