import Foundation
import Testing
@testable import PlumeModels
@testable import PlumePrivacyKit

@Test func duplicateScanReportDecodesRustSnakeCasePayload() throws {
    let rawJson = """
    {
      "total_groups": 2,
      "total_redundant_copies": 2,
      "total_reclaimable_bytes": 4700,
      "groups": [
        {
          "dedup_key": "mid:<newsletter-102@designweekly.io>",
          "subject": "Interface Craft #148",
          "from_addr": "digest@designweekly.io",
          "date_ts": 1760000100,
          "keep_copy": {
            "message_id": "gmail:INBOX:102",
            "account_id": "gmail",
            "folder_path": "INBOX",
            "subject": "Interface Craft #148",
            "from_addr": "digest@designweekly.io",
            "date_ts": 1760000100,
            "raw_size": 3200,
            "is_starred": false,
            "is_read": false,
            "is_canonical_keep": true
          },
          "redundant_copies": [
            {
              "message_id": "gmail:Archive:1102",
              "account_id": "gmail",
              "folder_path": "Archive",
              "subject": "Interface Craft #148",
              "from_addr": "digest@designweekly.io",
              "date_ts": 1760000100,
              "raw_size": 3200,
              "is_starred": false,
              "is_read": true,
              "is_canonical_keep": false
            }
          ],
          "reclaimable_bytes": 3200
        },
        {
          "dedup_key": "mid:<promo-104@navicat.com.cn>",
          "subject": "Navicat Promo",
          "from_addr": "offers@marketing.navicat.com.cn",
          "date_ts": 1760000200,
          "keep_copy": {
            "message_id": "gmail:INBOX:104",
            "account_id": "gmail",
            "folder_path": "INBOX",
            "subject": "Navicat Promo",
            "from_addr": "offers@marketing.navicat.com.cn",
            "date_ts": 1760000200,
            "raw_size": 1500,
            "is_starred": false,
            "is_read": false,
            "is_canonical_keep": true
          },
          "redundant_copies": [
            {
              "message_id": "gmail:Archive:1104",
              "account_id": "gmail",
              "folder_path": "Archive",
              "subject": "Navicat Promo",
              "from_addr": "offers@marketing.navicat.com.cn",
              "date_ts": 1760000200,
              "raw_size": 1500,
              "is_starred": false,
              "is_read": true,
              "is_canonical_keep": false
            }
          ],
          "reclaimable_bytes": 1500
        }
      ]
    }
    """

    let report = try JSONDecoder().decode(DuplicateScanReport.self, from: Data(rawJson.utf8))
    #expect(!report.isEmpty)
    #expect(report.totalGroups == 2)
    #expect(report.totalRedundantCopies == 2)
    #expect(report.totalReclaimableBytes == 4700)
    #expect(report.groups.count == 2)
    #expect(report.groups[0].keepCopy.isCanonicalKeep)
    #expect(report.groups[0].keepCopy.folderPath == "INBOX")
    #expect(report.groups[0].totalCopyCount == 2)
    #expect(!report.groups[0].redundantCopies[0].isCanonicalKeep)
    #expect(report.allRedundantMessageIds == ["gmail:Archive:1102", "gmail:Archive:1104"])

    let formattedEn = DuplicateScanReport.formattedBytes(report.totalReclaimableBytes, localeCode: "en")
    let formattedZh = DuplicateScanReport.formattedBytes(report.totalReclaimableBytes, localeCode: "zh-Hans")
    #expect(!formattedEn.isEmpty)
    #expect(!formattedZh.isEmpty)
}

@Test func duplicateCleanupResultDecodesSnakeCasePayload() throws {
    let rawJson = """
    {
      "removed_count": 2,
      "skipped_last_copy_count": 1,
      "reclaimed_bytes": 4700
    }
    """

    let result = try JSONDecoder().decode(DuplicateCleanupResult.self, from: Data(rawJson.utf8))
    #expect(result.removedCount == 2)
    #expect(result.skippedLastCopyCount == 1)
    #expect(result.reclaimedBytes == 4700)
}

@Test func duplicateCleanerL10nEnAndZhParity() throws {
    let enKeys = Set(DuplicateCleanerL10n.enTable.keys)
    let zhKeys = Set(DuplicateCleanerL10n.zhHansTable.keys)
    #expect(enKeys == zhKeys)
    #expect(!enKeys.isEmpty)

    let placeholderRegex = try NSRegularExpression(pattern: "%(?:\\d+\\$)?(?:lld|ld|d|@|f)")

    func extractPlaceholders(_ text: String) -> [String] {
        let range = NSRange(text.startIndex..<text.endIndex, in: text)
        return placeholderRegex.matches(in: text, range: range).compactMap { match in
            Range(match.range, in: text).map { String(text[$0]) }
        }.sorted()
    }

    for key in enKeys {
        let en = DuplicateCleanerL10n.string(key, localeCode: "en")
        let zh = DuplicateCleanerL10n.string(key, localeCode: "zh-Hans")
        #expect(!en.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
        #expect(!zh.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
        #expect(extractPlaceholders(en) == extractPlaceholders(zh))
    }
}
