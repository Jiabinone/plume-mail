import Testing
import PlumeModels

@Suite struct OutboxFailurePresentationTests {
    @Test func summaryFitsCompactEnglishAndChineseCopy() {
        #expect(OutboxRecoveryL10n.failureSummary(count: 1, localeCode: "en") == "1 failed")
        #expect(OutboxRecoveryL10n.failureSummary(count: 4, localeCode: "en") == "4 failed")
        #expect(OutboxRecoveryL10n.failureSummary(count: 1, localeCode: "zh-Hans") == "1 封失败")
        #expect(OutboxRecoveryL10n.failureSummary(count: 4, localeCode: "zh-Hans") == "4 封失败")
    }

    @Test func technicalDetailsTrimEdgesAndPreserveLongMultilineErrors() {
        let longError = (1...80).map { "server detail \($0)" }.joined(separator: "\n")
        #expect(OutboxRecoveryL10n.technicalDetails(from: " \n\(longError) \n") == longError)
    }

    @Test func technicalDetailsAreAbsentForMissingOrWhitespaceErrors() {
        #expect(OutboxRecoveryL10n.technicalDetails(from: nil) == nil)
        #expect(OutboxRecoveryL10n.technicalDetails(from: " \n\t ") == nil)
    }
}
