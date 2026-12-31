import Foundation
import Testing
@testable import PlumeModels

@Test func storageSpaceHogsReportDecodesRustSnakeCasePayload() throws {
    let rawJson = """
    {
      "top_messages": [
        {
          "message_id": "msg-1",
          "account_id": "work",
          "subject": "Q4 Design Deck",
          "from_address": "design@acme.io",
          "from_name": "Design Team",
          "date_ts": 1760000300,
          "body_bytes": 32768,
          "attachment_bytes": 4200000,
          "attachment_count": 2,
          "total_bytes": 4232768
        },
        {
          "message_id": "msg-2",
          "account_id": "work",
          "subject": "Build Logs",
          "from_address": "ci@acme.io",
          "from_name": null,
          "date_ts": 1760000200,
          "body_bytes": 512000,
          "attachment_bytes": 0,
          "attachment_count": 0,
          "total_bytes": 512000
        }
      ],
      "top_senders": [
        {
          "sender_address": "design@acme.io",
          "sender_name": "Design Team",
          "message_count": 3,
          "attachment_count": 5,
          "total_bytes": 6200000
        },
        {
          "sender_address": "ci@acme.io",
          "sender_name": null,
          "message_count": 12,
          "attachment_count": 0,
          "total_bytes": 512000
        }
      ],
      "total_reclaimable_bytes": 4744768
    }
    """

    let report = try JSONDecoder().decode(StorageSpaceHogsReport.self, from: Data(rawJson.utf8))
    #expect(!report.isEmpty)
    #expect(report.topMessages.count == 2)
    #expect(report.topSenders.count == 2)
    #expect(report.totalReclaimableBytes == 4_744_768)
    #expect(report.maxMessageBytes == 4_232_768)
    #expect(report.maxSenderBytes == 6_200_000)

    #expect(report.topMessages[0].displaySender == "Design Team")
    #expect(report.topMessages[0].hasAttachments)
    #expect(report.topMessages[1].displaySender == "ci@acme.io")
    #expect(!report.topMessages[1].hasAttachments)

    #expect(report.topSenders[0].displayName == "Design Team")
    #expect(report.topSenders[1].displayName == "ci@acme.io")
}

@Test func evictMessageCacheResultDecodesAndSumsTotal() throws {
    let rawJson = """
    {
      "evicted_messages": 2,
      "reclaimed_body_bytes": 40960,
      "reclaimed_attachment_bytes": 1048576
    }
    """

    let result = try JSONDecoder().decode(EvictMessageCacheResult.self, from: Data(rawJson.utf8))
    #expect(result.evictedMessages == 2)
    #expect(result.reclaimedBodyBytes == 40_960)
    #expect(result.reclaimedAttachmentBytes == 1_048_576)
    #expect(result.totalReclaimedBytes == 1_089_536)
}

@Test func storageSpaceHogsRatioAndByteFormattingHelpers() {
    #expect(StorageSpaceHogsReport.ratio(for: 0, maxBytes: 100) == 0.0)
    #expect(StorageSpaceHogsReport.ratio(for: 50, maxBytes: 0) == 0.0)
    #expect(StorageSpaceHogsReport.ratio(for: 25, maxBytes: 100) == 0.25)
    #expect(StorageSpaceHogsReport.ratio(for: 100, maxBytes: 100) == 1.0)
    #expect(StorageSpaceHogsReport.ratio(for: 250, maxBytes: 100) == 1.0)

    let formattedEn = StorageSpaceHogsReport.formattedBytes(4_200_000, localeCode: "en")
    let formattedZh = StorageSpaceHogsReport.formattedBytes(4_200_000, localeCode: "zh-Hans")
    #expect(!formattedEn.isEmpty)
    #expect(!formattedZh.isEmpty)
}

@Test func storageSpaceHogsL10nEnAndZhParity() {
    let enKeys = Set(StorageSpaceHogsL10n.enTable.keys)
    let zhKeys = Set(StorageSpaceHogsL10n.zhHansTable.keys)
    #expect(enKeys == zhKeys)
    #expect(!enKeys.isEmpty)

    for key in enKeys {
        let en = StorageSpaceHogsL10n.string(key, localeCode: "en")
        let zh = StorageSpaceHogsL10n.string(key, localeCode: "zh-Hans")
        #expect(!en.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
        #expect(!zh.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
    }

    for tab in StorageSpaceHogsTab.allCases {
        #expect(!tab.label(localeCode: "en").isEmpty)
        #expect(!tab.label(localeCode: "zh-Hans").isEmpty)
    }

    #expect(StorageSpaceHogsL10n.attachmentBadge(count: 1, localeCode: "en").contains("1"))
    #expect(StorageSpaceHogsL10n.attachmentBadge(count: 3, localeCode: "zh-Hans").contains("3"))
    #expect(StorageSpaceHogsL10n.senderMeta(messageCount: 2, attachmentCount: 1, localeCode: "en").contains("·"))
    #expect(!StorageSpaceHogsL10n.senderMeta(messageCount: 2, attachmentCount: 0, localeCode: "zh-Hans").contains("·"))
}
