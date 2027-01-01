import PlumeModels
import Testing
@testable import PlumeApp

@Suite struct SearchChipPresentationTests {
    @Test(arguments: [SearchFilterChip.Kind.from, .to])
    func longAddressKeepsItsBeginningAndDomain(kind: SearchFilterChip.Kind) {
        let address = "project-release-coordination-northamerica@example.test"
        let chip = SearchFilterChip(kind: kind, value: address, occurrenceIndex: 1)
        let presentation = SearchChipPresentation(chip: chip, localeCode: "en")

        #expect(presentation.visibleLabel.contains("project-release-"))
        #expect(presentation.visibleLabel.hasSuffix("…@example.test"))
        #expect(presentation.fullLabel == chip.localizedLabel(localeCode: "en"))
        #expect(presentation.editLabel == "Edit filter: \(presentation.fullLabel)")
        #expect(presentation.removeLabel == "Remove filter: \(presentation.fullLabel)")
        #expect(presentation.editorValue == address)
    }

    @Test func longAccountNameKeepsItsEndsWithoutExposingTheToken() {
        let chip = SearchFilterChip(kind: .account, value: "account-internal-137")
        let name = "North America release coordination workspace"
        let presentation = SearchChipPresentation(chip: chip, localeCode: "en", accountDisplayName: name)

        #expect(presentation.visibleLabel == "Account: North America re…ation workspace")
        #expect(presentation.fullLabel == "Account: \(name)")
        #expect(presentation.removeLabel == "Remove filter: Account: \(name)")
        #expect(presentation.editorValue == name)
    }

    @Test(arguments: [nil, "  "] as [String?])
    func unresolvedAccountFallsBackToLocalizedName(name: String?) {
        let chip = SearchFilterChip(kind: .account, value: "account-internal-137")
        let presentation = SearchChipPresentation(chip: chip, localeCode: "zh-Hans", accountDisplayName: name)

        #expect(presentation.visibleLabel == "账户: 未知账户")
        #expect(presentation.fullLabel == presentation.visibleLabel)
        #expect(presentation.editLabel == "编辑筛选：账户: 未知账户")
        #expect(presentation.removeLabel == "移除筛选：账户: 未知账户")
        #expect(presentation.editorValue.isEmpty)
    }

    @Test func localizedRemoveDescribesTheSpecificFilter() {
        let address = "contact@example.test"
        let sender = SearchChipPresentation(chip: .init(kind: .from, value: address), localeCode: "zh-Hans")
        let recipient = SearchChipPresentation(chip: .init(kind: .to, value: address), localeCode: "zh-Hans")

        #expect(sender.visibleLabel == "发件人: \(address)")
        #expect(sender.removeLabel == "移除筛选：发件人: \(address)")
        #expect(recipient.removeLabel == "移除筛选：收件人: \(address)")
    }

    @Test(arguments: [
        SearchFilterChip(kind: .after, value: "2026-12-01"),
        SearchFilterChip(kind: .readState, value: "read"),
        SearchFilterChip(kind: .starred, value: "true"),
    ])
    func shortFiltersKeepTheirFullLabels(chip: SearchFilterChip) {
        let presentation = SearchChipPresentation(chip: chip, localeCode: "en")

        #expect(presentation.visibleLabel == chip.localizedLabel(localeCode: "en"))
        #expect(presentation.fullLabel == presentation.visibleLabel)
    }
}
