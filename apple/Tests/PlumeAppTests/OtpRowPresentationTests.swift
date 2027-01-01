import Foundation
import Testing
@testable import PlumeApp

struct OtpRowPresentationTests {
    private let now = Date(timeIntervalSince1970: 2_000_000)

    @Test func onlyFreshUnreadItemsUseTheAccent() {
        let fresh = row(age: 900, isRead: false)
        let earlier = row(age: 901, isRead: false)
        let read = row(age: 900, isRead: true)

        #expect(fresh.isEmphasized)
        #expect(fresh.label == "New")
        #expect(!earlier.isEmphasized)
        #expect(earlier.label == "Recent")
        #expect(!read.isEmphasized)
        #expect(read.label == "Recent")
    }

    @Test func olderMailDescribesArrivalWithoutClaimingExpiry() {
        let lastRecent = row(age: 3600, isRead: false)
        let olderUnread = row(age: 3601, isRead: false)
        let olderRead = row(age: 901, isRead: true)

        #expect(lastRecent.label == "Recent")
        #expect(olderUnread.label == "Older")
        #expect(olderRead.label == "Older")
        #expect(!olderUnread.isEmphasized)
        #expect(!olderRead.isEmphasized)
        #expect(olderRead.accessibilityValue == "Older verification email")
    }

    @Test func localizesVisibleAndSpokenFreshness() {
        let fresh = row(age: 60, isRead: false, localeCode: "zh-Hans")
        let recent = row(age: 60, isRead: true, localeCode: "zh-Hans")
        let older = row(age: 7200, isRead: false, localeCode: "zh-Hans")

        #expect(fresh.label == "新到")
        #expect(fresh.accessibilityValue == "新收到的验证码邮件")
        #expect(recent.label == "近期")
        #expect(recent.accessibilityValue == "近期收到的验证码邮件")
        #expect(older.label == "较早")
        #expect(older.accessibilityValue == "较早收到的验证码邮件")
    }

    private func row(age: Int64, isRead: Bool, localeCode: String = "en") -> OtpRowPresentation {
        OtpRowPresentation(
            dateTs: Int64(now.timeIntervalSince1970) - age,
            isRead: isRead,
            now: now,
            localeCode: localeCode
        )
    }
}
