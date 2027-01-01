import Foundation
import PlumeModels

/// Self-contained English and Simplified Chinese localization dictionary for the
/// Compose Identity & Audience Guard banner and popover.
public enum ComposeIdentityMatcherL10n: Sendable {
    public static let enTable: [String: String] = [
        "compose.identity.banner.prompt": "Recipients include @%@ — switch From to %@?",
        "compose.identity.banner.match_one": "1 recipient at @%@ (%@)",
        "compose.identity.banner.match_many": "%lld recipients at @%@ (%@)",
        "compose.identity.banner.switch": "Switch",
        "compose.identity.banner.switch_help": "Switch From account to %@ <%@> and update signature",
        "compose.identity.banner.keep": "Keep",
        "compose.identity.banner.keep_help": "Keep current From account for these recipients",
        "compose.identity.audience.pill": "%lld internal · %lld external",
        "compose.identity.audience.pill_help": "Inspect internal and external recipient domains",
        "compose.identity.audience.popover.title": "Recipient Domain Breakdown",
        "compose.identity.audience.popover.internal": "Internal (@%@)",
        "compose.identity.audience.popover.external": "External Domains",
        "compose.identity.audience.popover.recipient_one": "1 recipient",
        "compose.identity.audience.popover.recipient_many": "%lld recipients",
        "compose.identity.audience.popover.warning": "External recipients will receive this message outside @%@.",
    ]

    public static let zhHansTable: [String: String] = [
        "compose.identity.banner.prompt": "收件人包含 @%@ — 是否切换发件身份为「%@」？",
        "compose.identity.banner.match_one": "1 位收件人属于 @%@（%@）",
        "compose.identity.banner.match_many": "%lld 位收件人属于 @%@（%@）",
        "compose.identity.banner.switch": "切换",
        "compose.identity.banner.switch_help": "将发件身份切换为 %@ <%@> 并自动更新签名",
        "compose.identity.banner.keep": "保留",
        "compose.identity.banner.keep_help": "对当前收件人保留现有发件账号",
        "compose.identity.audience.pill": "%lld 个内部 · %lld 个外部",
        "compose.identity.audience.pill_help": "查看内部与外部收件人域名分布",
        "compose.identity.audience.popover.title": "收件人域名分布",
        "compose.identity.audience.popover.internal": "内部域（@%@）",
        "compose.identity.audience.popover.external": "外部域名",
        "compose.identity.audience.popover.recipient_one": "1 位收件人",
        "compose.identity.audience.popover.recipient_many": "%lld 位收件人",
        "compose.identity.audience.popover.warning": "外部收件人将收到来自 @%@ 组织域以外的邮件。",
    ]

    public static var allKeys: Set<String> {
        Set(enTable.keys)
    }

    public static func string(_ key: String, localeCode: String) -> String {
        let isZh = AppLanguage.from(code: localeCode) == .zhHans
        if isZh, let zh = zhHansTable[key] {
            return zh
        }
        if let en = enTable[key] {
            return en
        }
        return key
    }

    public static func format(_ key: String, localeCode: String, _ args: CVarArg...) -> String {
        let template = string(key, localeCode: localeCode)
        return String(format: template, locale: Locale(identifier: localeCode), arguments: args)
    }

    public static func audiencePillLabel(_ audience: AudienceDomainBreakdown, localeCode: String) -> String {
        format(
            "compose.identity.audience.pill",
            localeCode: localeCode,
            Int64(audience.internalCount),
            Int64(audience.externalCount)
        )
    }

    public static func recipientCountLabel(_ count: Int, localeCode: String) -> String {
        if count == 1 {
            return string("compose.identity.audience.popover.recipient_one", localeCode: localeCode)
        }
        return format("compose.identity.audience.popover.recipient_many", localeCode: localeCode, Int64(count))
    }

    public static func matchDetailLabel(_ rec: IdentitySwitchRecommendation, localeCode: String) -> String {
        if rec.matchedRecipientCount == 1 {
            return format(
                "compose.identity.banner.match_one",
                localeCode: localeCode,
                rec.matchedDomain,
                rec.emailAddress
            )
        }
        return format(
            "compose.identity.banner.match_many",
            localeCode: localeCode,
            Int64(rec.matchedRecipientCount),
            rec.matchedDomain,
            rec.emailAddress
        )
    }
}
