import Testing
@testable import PlumeApp

struct OtpListPreviewTests {
    @Test(arguments: [
        "042817",
        "Your code is (042817).",
        "验证码：042817，有效期五分钟。",
        "验证码042817有效期五分钟。"
    ])
    func hidesTheCompleteCodeInTheVerificationList(snippet: String) {
        #expect(!OtpListPreview.shouldShow(snippet: snippet, otpCode: "042817", isOtpView: true))
    }

    @Test(arguments: [
        "Open the app to approve the request.",
        "Code: 42817.",
        "IDs: 9042817, 0428170.",
        "Ticket A042817B.",
        "编号：９042817。",
        "Code: 042 817."
    ])
    func keepsPreviewsWithoutTheExactCode(snippet: String) {
        #expect(OtpListPreview.shouldShow(snippet: snippet, otpCode: "042817", isOtpView: true))
    }

    @Test func findsAnExactCodeAfterAnUnrelatedLongerNumber() {
        #expect(!OtpListPreview.shouldShow(
            snippet: "Reference: 9042817. Code: 042817.",
            otpCode: "042817",
            isOtpView: true
        ))
    }

    @Test func matchesAnAlphanumericCodeAsAWholeToken() {
        #expect(!OtpListPreview.shouldShow(snippet: "Code: AB12XZ.", otpCode: "AB12XZ", isOtpView: true))
        #expect(OtpListPreview.shouldShow(snippet: "Ticket: AB12XYZ.", otpCode: "AB12XY", isOtpView: true))
    }

    @Test func keepsPreviewsWithoutACopyableCodeOrOutsideTheVerificationList() {
        let snippet = "Code: 042817."
        #expect(OtpListPreview.shouldShow(snippet: snippet, otpCode: nil, isOtpView: true))
        #expect(OtpListPreview.shouldShow(snippet: snippet, otpCode: "", isOtpView: true))
        #expect(OtpListPreview.shouldShow(snippet: snippet, otpCode: " ", isOtpView: true))
        #expect(OtpListPreview.shouldShow(snippet: snippet, otpCode: "042817", isOtpView: false))
    }

    @Test func omitsBlankPreviewsInEitherList() {
        #expect(!OtpListPreview.shouldShow(snippet: " \n", otpCode: "042817", isOtpView: true))
        #expect(!OtpListPreview.shouldShow(snippet: " \n", otpCode: nil, isOtpView: false))
    }
}
