import Foundation

enum OtpListPreview {
    static func shouldShow(snippet: String, otpCode: String?, isOtpView: Bool) -> Bool {
        guard !snippet.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else { return false }
        guard isOtpView,
              let otpCode,
              !otpCode.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else { return true }

        // 允许验证码紧邻中文说明，同时排除嵌在更长编号里的匹配。
        let escapedCode = NSRegularExpression.escapedPattern(for: otpCode)
        let pattern = #"(?<![A-Za-z\p{Nd}_])\#(escapedCode)(?![A-Za-z\p{Nd}_])"#
        return snippet.range(of: pattern, options: .regularExpression) == nil
    }
}
