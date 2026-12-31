import Foundation
import Testing
@testable import PlumeModels

@Test func screenerModelsCodableRoundTrip() throws {
    let summary = ScreenerSummary(
        pendingCount: 3,
        approvedPrimaryCount: 2,
        approvedFeedCount: 1,
        screenedOutCount: 4
    )
    #expect(summary.totalReviewedCount == 7)

    let candidate = ScreenerCandidate(
        senderAddress: "marcus.vance@pipelineboost.io",
        displayName: "Marcus Vance",
        domain: "pipelineboost.io",
        messageCount: 2,
        latestMessageId: "work:INBOX:211",
        latestSubject: "Quick question about outbound pipeline?",
        latestSnippet: "Open to a quick 15-min chat?",
        latestReceivedAt: 1_767_100_000
    )
    #expect(candidate.resolvedDisplayName == "Marcus Vance")
    #expect(candidate.avatarInitials == "MV")

    let pendingResult = ScreenerListPendingResult(candidates: [candidate], summary: summary)
    let encodedPending = try JSONEncoder().encode(pendingResult)
    let decodedPending = try JSONDecoder().decode(ScreenerListPendingResult.self, from: encodedPending)
    #expect(decodedPending == pendingResult)

    let record = ScreenerDecisionRecord(
        senderAddress: "marcus.vance@pipelineboost.io",
        displayName: "Marcus Vance",
        decision: .screenedOut,
        decidedAt: 1_767_100_500
    )
    let decideResult = ScreenerDecideResult(
        record: record,
        affectedMessages: 2,
        summary: ScreenerSummary(
            pendingCount: 2,
            approvedPrimaryCount: 2,
            approvedFeedCount: 1,
            screenedOutCount: 5
        )
    )
    let encodedDecide = try JSONEncoder().encode(decideResult)
    let decodedDecide = try JSONDecoder().decode(ScreenerDecideResult.self, from: encodedDecide)
    #expect(decodedDecide == decideResult)

    let resetResult = ScreenerResetResult(removed: true, summary: summary)
    let encodedReset = try JSONEncoder().encode(resetResult)
    let decodedReset = try JSONDecoder().decode(ScreenerResetResult.self, from: encodedReset)
    #expect(decodedReset == resetResult)
}

@Test func screenerCandidateFallbackDisplayNameAndInitials() {
    let nameless = ScreenerCandidate(
        senderAddress: "editor@craftingsystems.dev",
        displayName: "   ",
        domain: "craftingsystems.dev",
        messageCount: 1,
        latestMessageId: "gmail:INBOX:112",
        latestSubject: "Issue #48",
        latestSnippet: "Local-first SQLite",
        latestReceivedAt: 1_767_100_000
    )
    #expect(nameless.resolvedDisplayName == "editor")
    #expect(nameless.avatarInitials == "E")
}

@Test func screenerL10nEnAndZhParity() {
    let enKeys = Set(ScreenerL10n.enTable.keys)
    let zhKeys = Set(ScreenerL10n.zhHansTable.keys)
    #expect(enKeys == zhKeys)
    #expect(!enKeys.isEmpty)

    let placeholderRegex = try! NSRegularExpression(pattern: "%(?:lld|@|d|f|s)")
    for key in enKeys {
        let enVal = ScreenerL10n.enTable[key]!
        let zhVal = ScreenerL10n.zhHansTable[key]!
        #expect(!enVal.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
        #expect(!zhVal.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)

        let enMatches = placeholderRegex.matches(
            in: enVal,
            range: NSRange(enVal.startIndex..., in: enVal)
        ).map { String(enVal[Range($0.range, in: enVal)!]) }
        let zhMatches = placeholderRegex.matches(
            in: zhVal,
            range: NSRange(zhVal.startIndex..., in: zhVal)
        ).map { String(zhVal[Range($0.range, in: zhVal)!]) }
        #expect(enMatches == zhMatches, "Placeholder mismatch for key: \(key)")
    }
}
