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
}
