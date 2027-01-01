import Foundation
import PlumeTriageKit

struct OtpRowPresentation {
    let isEmphasized: Bool
    let label: String
    let accessibilityValue: String

    init(dateTs: Int64, isRead: Bool, now: Date, localeCode: String) {
        let freshness = OtpVaultEngine.classify(dateTs: dateTs, isRead: isRead, now: now)
        isEmphasized = freshness == .fresh

        // 这里描述邮件的新旧程度，服务端验证码有效期可能不同。
        let key: String
        switch freshness {
        case .fresh: key = "otp.vault.row.new"
        case .recent: key = "otp.vault.row.recent"
        case .expired: key = "otp.vault.row.older"
        }
        label = OtpVaultL10n.string(key, localeCode: localeCode)
        accessibilityValue = OtpVaultL10n.string(key + ".accessibility", localeCode: localeCode)
    }
}
