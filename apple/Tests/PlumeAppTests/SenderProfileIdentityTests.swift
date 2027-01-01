import PlumeModels
import Testing
@testable import PlumeApp

struct SenderProfileIdentityTests {
    @Test(arguments: ["en", "zh-Hans"])
    func namedSendersWithTheSameNameKeepDistinctAddresses(_ localeCode: String) {
        let first = SenderProfileIdentity(
            sender: EmailAddress(name: "Alex Chen", address: "alex@example.com"),
            localeCode: localeCode
        )
        let second = SenderProfileIdentity(
            sender: EmailAddress(name: "Alex Chen", address: "alex@example.org"),
            localeCode: localeCode
        )

        #expect(first.accessibilityLabel == "Alex Chen, alex@example.com")
        #expect(second.accessibilityLabel == "Alex Chen, alex@example.org")
    }

    @Test(arguments: ["en", "zh-Hans"])
    func emptyNamesAndNamesMatchingTheAddressReadTheAddressOnce(_ localeCode: String) {
        let address = "alex@example.com"
        let names: [String?] = [nil, " \n", address, " ALEX@example.com "]
        for name in names {
            let identity = SenderProfileIdentity(sender: EmailAddress(name: name, address: address), localeCode: localeCode)
            #expect(identity.accessibilityLabel == address)
            #expect(identity.hoverHelp.hasSuffix("\n\(address)"))
        }
    }

    @Test(arguments: ["en", "zh-Hans"])
    func longIdentityAndLocalizedPurposeAreAvailableInTheTooltip(_ localeCode: String) {
        let address = "customer.support.notifications+weekly-report@subdivision.example.com"
        let identity = SenderProfileIdentity(
            sender: EmailAddress(name: "Acme Customer Support", address: address),
            localeCode: localeCode
        )
        let purpose = localeCode == "en" ? "View sender profile & history" : "查看发件人速览与往来记录"

        #expect(identity.accessibilityLabel == "Acme Customer Support, \(address)")
        #expect(identity.actionHint == purpose)
        #expect(identity.fullIdentity == "Acme Customer Support <\(address)>")
        #expect(identity.hoverHelp == "\(purpose)\nAcme Customer Support <\(address)>")
    }
}
