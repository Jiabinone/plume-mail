import Foundation
import Testing
@testable import PlumeModels

@Test func retentionPolicyCodableRoundTripAllScopes() throws {
    let scopes: [RetentionScope] = [
        .otp,
        .promotions,
        .newsletters,
        .notifications,
        .senderDomain(domain: "alerts.example.com"),
    ]

    for scope in scopes {
        let policy = RetentionPolicy(
            id: "pol-\(scope.kind.rawValue)",
            name: "Policy \(scope.kind.rawValue)",
            enabled: true,
            scope: scope,
            olderThanDays: 14,
            onlyIfRead: true,
            excludeStarred: true,
            excludePinned: true,
            excludeVip: true,
            action: .archive,
            lastRunTs: 1_767_200_000,
            lastMatchedCount: 5,
            createdAtTs: 1_767_100_000,
            updatedAtTs: 1_767_200_000
        )

        let data = try JSONEncoder().encode(policy)
        let decoded = try JSONDecoder().decode(RetentionPolicy.self, from: data)
        #expect(decoded == policy)
    }

    // Verify exact snake_case wire format matching Rust serde(tag = "kind", rename_all = "snake_case")
    let rawJson = """
    {
      "policies": [
        {
          "id": "demo-retention-domain",
          "name": "Store Deals",
          "enabled": true,
          "scope": { "kind": "sender_domain", "domain": "store.example" },
          "older_than_days": 7,
          "only_if_read": true,
          "exclude_starred": true,
          "exclude_pinned": true,
          "exclude_vip": true,
          "action": "trash",
          "last_run_ts": 1767200000,
          "last_matched_count": 3,
          "created_at_ts": 1767100000,
          "updated_at_ts": 1767200000
        }
      ]
    }
    """
    let list = try JSONDecoder().decode(RetentionListResult.self, from: Data(rawJson.utf8))
    #expect(list.policies.count == 1)
    #expect(list.policies[0].scope == .senderDomain(domain: "store.example"))
    #expect(list.policies[0].action == .trash)
}

@Test func retentionRunResultAndDeleteResultCodable() throws {
    let run = RetentionRunResult(
        policyId: "demo-retention-otp",
        affectedCount: 4,
        action: .trash,
        ranAtTs: 1_767_200_500
    )
    let encodedRun = try JSONEncoder().encode(run)
    let decodedRun = try JSONDecoder().decode(RetentionRunResult.self, from: encodedRun)
    #expect(decodedRun == run)

    let del = RetentionDeleteResult(deleted: true)
    let encodedDel = try JSONEncoder().encode(del)
    let decodedDel = try JSONDecoder().decode(RetentionDeleteResult.self, from: encodedDel)
    #expect(decodedDel == del)
}

@Test func retentionDomainNormalizationAndDaysClampingAndPresets() {
    #expect(RetentionPolicy.clampDays(0) == 1)
    #expect(RetentionPolicy.clampDays(1) == 1)
    #expect(RetentionPolicy.clampDays(30) == 30)
    #expect(RetentionPolicy.clampDays(999) == 365)

    #expect(RetentionPolicy.normalizeDomain("  @Alerts.GitHub.COM ") == "alerts.github.com")
    #expect(RetentionPolicy.normalizeDomain("*.promo.example.org") == "promo.example.org")
    #expect(RetentionPolicy.normalizeDomain("user@Sub.Domain.io") == "sub.domain.io")
    #expect(RetentionPolicy.normalizeDomain("") == nil)
    #expect(RetentionPolicy.normalizeDomain("localhost") == nil)
    #expect(RetentionPolicy.normalizeDomain("bad..domain.com") == nil)

    let enPresets = RetentionPolicy.presets(localeCode: "en")
    #expect(enPresets.count == 4)
    for preset in enPresets {
        #expect(preset.excludeStarred)
        #expect(preset.excludePinned)
        #expect(preset.excludeVip)
        #expect(preset.isValidDraft)
    }
    #expect(enPresets[0].scope == .otp)
    #expect(enPresets[0].onlyIfRead == false)
    #expect(enPresets[0].action == .trash)
}

@Test func retentionL10nEnAndZhParity() {
    let enKeys = Set(RetentionL10n.enTable.keys)
    let zhKeys = Set(RetentionL10n.zhHansTable.keys)
    #expect(enKeys == zhKeys)
    #expect(!enKeys.isEmpty)

    let placeholderRegex = try! NSRegularExpression(pattern: "%(?:[0-9]+\\$)?(?:lld|@|d|f|s)")
    let normalizeSpec: (String) -> String = { raw in
        raw.replacingOccurrences(of: #"^[0-9]+\$"#, with: "", options: .regularExpression)
    }

    for key in enKeys {
        let enVal = RetentionL10n.enTable[key]!
        let zhVal = RetentionL10n.zhHansTable[key]!
        #expect(!enVal.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
        #expect(!zhVal.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)

        let enMatches = placeholderRegex.matches(
            in: enVal,
            range: NSRange(enVal.startIndex..., in: enVal)
        ).map { normalizeSpec(String(enVal[Range($0.range, in: enVal)!]).replacingOccurrences(of: "%", with: "")) }.sorted()
        let zhMatches = placeholderRegex.matches(
            in: zhVal,
            range: NSRange(zhVal.startIndex..., in: zhVal)
        ).map { normalizeSpec(String(zhVal[Range($0.range, in: zhVal)!]).replacingOccurrences(of: "%", with: "")) }.sorted()
        #expect(enMatches == zhMatches, "Placeholder mismatch for key: \(key)")
    }
}

@Test func demoRetentionPoliciesMapToLocalizedDisplayNamesWhilePreservingCustomTitles() {
    let otpDemo = RetentionPolicy(
        id: "demo-retention-otp",
        name: "Expired OTP & Verification Codes",
        scope: .otp,
        olderThanDays: 1,
        action: .trash
    )
    #expect(otpDemo.localizedDisplayName(localeCode: "zh-Hans") == RetentionL10n.string("retention.preset.otp.name", localeCode: "zh-Hans"))
    #expect(otpDemo.localizedDisplayName(localeCode: "en") == "Expired OTP & Verification Codes")

    let promoDemo = RetentionPolicy(
        id: "demo-retention-promotions",
        name: "Read Promotions",
        scope: .promotions,
        olderThanDays: 7,
        action: .archive
    )
    #expect(promoDemo.localizedDisplayName(localeCode: "zh-Hans") == RetentionL10n.string("retention.preset.promotions.name", localeCode: "zh-Hans"))

    let newsletterDemo = RetentionPolicy(
        id: "demo-retention-newsletters",
        name: "Read Newsletters",
        scope: .newsletters,
        olderThanDays: 14,
        action: .archive
    )
    #expect(newsletterDemo.localizedDisplayName(localeCode: "zh-Hans") == RetentionL10n.string("retention.preset.newsletters.name", localeCode: "zh-Hans"))

    // Custom renamed demo policy preserves user title
    let renamedDemo = RetentionPolicy(
        id: "demo-retention-otp",
        name: "My Custom OTP Cleanup",
        scope: .otp,
        olderThanDays: 1,
        action: .trash
    )
    #expect(renamedDemo.localizedDisplayName(localeCode: "zh-Hans") == "My Custom OTP Cleanup")
}
