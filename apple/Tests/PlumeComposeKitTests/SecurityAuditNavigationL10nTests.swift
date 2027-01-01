import Foundation
import Testing
@testable import PlumeModels
@testable import PlumeComposeKit

@Test func securityAuditOpenMessageKeysExistInEnAndZh() {
    let requiredKeys = [
        "security.audit.action.open_message",
        "security.audit.action.open_message_help",
    ]

    for key in requiredKeys {
        let enValue = SecurityAuditL10n.string(key, localeCode: "en")
        let zhValue = SecurityAuditL10n.string(key, localeCode: "zh-Hans")
        #expect(enValue != key)
        #expect(zhValue != key)
        #expect(!enValue.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
        #expect(!zhValue.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
        #expect(enValue != zhValue)
    }

    #expect(SecurityAuditL10n.string("security.audit.action.open_message", localeCode: "en") == "Open")
    #expect(SecurityAuditL10n.string("security.audit.action.open_message", localeCode: "zh-Hans") == "查看邮件")
}

@Test func securityAuditL10nHasExactEnAndZhKeyParity() {
    let enKeys = Set(SecurityAuditL10n.enTable.keys)
    let zhKeys = Set(SecurityAuditL10n.zhHansTable.keys)
    #expect(enKeys == zhKeys)
    #expect(enKeys.contains("security.audit.action.open_message"))
    #expect(enKeys.contains("security.audit.action.open_message_help"))

    for key in enKeys {
        let en = SecurityAuditL10n.enTable[key] ?? ""
        let zh = SecurityAuditL10n.zhHansTable[key] ?? ""
        #expect(!en.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
        #expect(!zh.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
    }
}

@Test func composeEffectiveTemplatesDemoParityBehavior() {
    let emptyNonDemoEn = ComposeSnippetEngine.effectiveTemplates(
        base: [],
        isDemoMode: false,
        localeCode: "en"
    )
    #expect(emptyNonDemoEn.isEmpty)

    let emptyDemoEn = ComposeSnippetEngine.effectiveTemplates(
        base: [],
        isDemoMode: true,
        localeCode: "en"
    )
    let emptyDemoZh = ComposeSnippetEngine.effectiveTemplates(
        base: [],
        isDemoMode: true,
        localeCode: "zh-Hans"
    )
    #expect(!emptyDemoEn.isEmpty)
    #expect(emptyDemoEn.count == emptyDemoZh.count)

    let userTemplate = ReplyTemplate(
        id: "user-tpl-1",
        title: "Custom Intro",
        shortcut: "intro",
        body: "Custom intro body",
        usageCount: 1,
        createdAtTs: 1_700_000_000,
        updatedAtTs: 1_700_000_000
    )
    let merged = ComposeSnippetEngine.effectiveTemplates(
        base: [userTemplate],
        isDemoMode: true,
        localeCode: "en"
    )
    let userIds = Set([userTemplate].map(\.id))
    let editableCount = merged.filter { userIds.contains($0.id) }.count
    let demoOnlyCount = merged.filter { !userIds.contains($0.id) }.count
    #expect(editableCount == 1)
    #expect(demoOnlyCount >= 1)
    #expect(merged.filter { $0.shortcut == "intro" }.count == 1)
}
