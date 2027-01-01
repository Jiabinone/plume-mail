import PlumeModels

struct ReaderSecurityContext {
    let shieldTitle: String
    let riskTitle: String?
    let policyTitle: String?

    init(report: MessageSecurityReport, localeCode: String) {
        shieldTitle = L10n.string("security.policy.shield.title", localeCode: localeCode)

        switch report.riskLevel {
        case .high:
            riskTitle = L10n.string("security.banner.high_title", localeCode: localeCode)
        case .caution:
            riskTitle = L10n.string("security.banner.caution_title", localeCode: localeCode)
        case .none:
            riskTitle = nil
        }

        // 域名信任策略与此邮件的风险评估独立，两者同时存在时都要读出。
        if let policy = report.appliedPolicy {
            let level = policy.localizedTitle(localeCode: localeCode)
            if let domain = report.policyDomain, !domain.isEmpty {
                policyTitle = L10n.format("security.policy.badge.applied", localeCode: localeCode, level, domain)
            } else {
                policyTitle = level
            }
        } else {
            policyTitle = nil
        }
    }

    var shieldValue: String {
        [riskTitle, policyTitle].compactMap { $0 }.joined(separator: " · ")
    }

    var shieldHelp: String {
        [shieldTitle, riskTitle, policyTitle].compactMap { $0 }.joined(separator: "\n")
    }

    // 只有状态徽标已明确展示同一项失败时才去重。缺失和软失败都不能代替报告的风险。
    static func isShownByAuthentication(_ kind: SecuritySignalKind, auth: EmailAuthResults) -> Bool {
        switch kind {
        case .dmarcFail: auth.dmarc == .fail
        case .dkimFail: auth.dkim == .fail
        case .spfFail: auth.spf == .fail
        default: false
        }
    }

    static func reason(_ kind: SecuritySignalKind, localeCode: String) -> String {
        let zh = localeCode.hasPrefix("zh")
        switch kind {
        case .spfFail: return zh ? "SPF 验证失败" : "SPF verification failed"
        case .dkimFail: return zh ? "DKIM 验证失败" : "DKIM verification failed"
        case .dmarcFail: return zh ? "DMARC 验证失败" : "DMARC verification failed"
        case .displayNameSpoof: return zh ? "显示名称可能冒充他人" : "The sender name may be impersonating someone"
        case .replyToMismatch: return zh ? "回复地址与发件域名不同" : "Replies go to a different domain"
        case .punycodeOrHomograph: return zh ? "域名含编码或形似字符" : "A domain uses Punycode or lookalike characters"
        case .mismatchedLinks: return zh ? "链接文字与目标地址不符" : "Link text and destination do not match"
        case .domainPolicySuspicious: return zh ? "本地策略标记发件域名可疑" : "Local policy marks this domain as suspicious"
        case .domainPolicyBlocked: return zh ? "本地策略已屏蔽发件域名" : "Local policy blocks this domain"
        }
    }
}
