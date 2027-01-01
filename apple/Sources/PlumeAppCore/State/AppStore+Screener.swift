import Foundation
import PlumeClient
import PlumeModels
import PlumeTriageKit

package extension AppStore {
    func loadScreenerPending(limit: Int = 50) async {
        guard isConnected else { return }
        isLoadingScreener = true
        screenerError = nil
        defer { isLoadingScreener = false }
        do {
            let result = try await client.listScreenerPending(limit: limit)
            screenerCandidates = result.candidates
            screenerSummary = result.summary
        } catch {
            screenerError = error.localizedDescription
        }
    }

    func loadScreenerDecisions(limit: Int = 100) async {
        guard isConnected else { return }
        isLoadingScreener = true
        screenerError = nil
        defer { isLoadingScreener = false }
        do {
            let result = try await client.listScreenerDecisions(limit: limit)
            screenerDecisions = result.decisions
            screenerSummary = result.summary
        } catch {
            screenerError = error.localizedDescription
        }
    }

    func openScreenerSheet() async {
        screenerActiveTab = screenerPendingCount > 0 ? .pending : .reviewed
        screenerFeedback = nil
        screenerError = nil
        showScreenerSheet = true
        await loadScreenerPending()
        await loadScreenerDecisions()
    }

    func applyScreenerDecision(
        senderAddress: String,
        displayName: String,
        decision: ScreenerDecision
    ) async {
        guard isConnected, !busyScreenerSenders.contains(senderAddress) else { return }
        busyScreenerSenders.insert(senderAddress)
        screenerError = nil
        defer { busyScreenerSenders.remove(senderAddress) }

        do {
            let result = try await client.decideScreener(
                senderAddress: senderAddress,
                displayName: displayName,
                decision: decision
            )
            applyScreenerDecisionResult(result)

            let label = result.record.resolvedDisplayName
            let feedbackKey: String = switch decision {
            case .approvedPrimary: "screener.feedback.primary"
            case .approvedFeed: "screener.feedback.feed"
            case .screenedOut: "screener.feedback.screened_out"
            }
            screenerFeedback = ScreenerL10n.format(feedbackKey, localeCode: effectiveLocaleCode, label)

            if result.affectedMessages > 0 {
                await loadMessages()
            }
        } catch {
            screenerError = error.localizedDescription
        }
    }

    func applyScreenerBatchDecision(
        candidates: [ScreenerCandidate],
        decision: ScreenerDecision,
        scopeLabel: String
    ) async {
        guard isConnected else { return }

        var seen: Set<String> = []
        let targets = candidates.filter { candidate in
            let addr = candidate.senderAddress
            guard !addr.isEmpty,
                  !busyScreenerSenders.contains(addr),
                  seen.insert(addr).inserted
            else {
                return false
            }
            return true
        }
        guard !targets.isEmpty else { return }

        let targetAddresses = targets.map(\.senderAddress)
        busyScreenerSenders.formUnion(targetAddresses)
        screenerError = nil
        defer { busyScreenerSenders.subtract(targetAddresses) }

        var succeededCount = 0
        var failedCount = 0
        var totalAffectedMessages: UInt64 = 0
        var firstErrorMessage: String? = nil

        for candidate in targets {
            do {
                let result = try await client.decideScreener(
                    senderAddress: candidate.senderAddress,
                    displayName: candidate.resolvedDisplayName,
                    decision: decision
                )
                applyScreenerDecisionResult(result)
                succeededCount += 1
                totalAffectedMessages &+= result.affectedMessages
            } catch {
                failedCount += 1
                if firstErrorMessage == nil {
                    firstErrorMessage = error.localizedDescription
                }
            }
        }

        let resolvedScope = scopeLabel.trimmingCharacters(in: .whitespacesAndNewlines)
        let displayScope = resolvedScope.isEmpty ? "Screener" : resolvedScope

        if failedCount > 0 {
            if succeededCount > 0 {
                screenerFeedback = nil
                screenerError = ScreenerBatchL10n.format(
                    "screener2.batch.feedback.partial",
                    localeCode: effectiveLocaleCode,
                    Int64(succeededCount),
                    Int64(failedCount),
                    displayScope
                )
            } else {
                screenerError = firstErrorMessage
            }
        } else if succeededCount > 0 {
            let feedbackKey: String = switch decision {
            case .approvedPrimary: "screener2.batch.feedback.primary"
            case .approvedFeed: "screener2.batch.feedback.feed"
            case .screenedOut: "screener2.batch.feedback.screened_out"
            }
            screenerFeedback = ScreenerBatchL10n.format(
                feedbackKey,
                localeCode: effectiveLocaleCode,
                Int64(succeededCount),
                displayScope
            )
        }

        if totalAffectedMessages > 0 {
            await loadMessages()
        }
    }

    func resetScreenerDecision(senderAddress: String) async {
        guard isConnected, !busyScreenerSenders.contains(senderAddress) else { return }
        busyScreenerSenders.insert(senderAddress)
        screenerError = nil
        defer { busyScreenerSenders.remove(senderAddress) }

        do {
            let result = try await client.resetScreenerDecision(senderAddress: senderAddress)
            screenerSummary = result.summary
            screenerDecisions.removeAll { $0.senderAddress == senderAddress }
            screenerFeedback = ScreenerL10n.format(
                "screener.feedback.reset",
                localeCode: effectiveLocaleCode,
                senderAddress
            )
            await loadScreenerPending()
        } catch {
            screenerError = error.localizedDescription
        }
    }

    private func applyScreenerDecisionResult(_ result: ScreenerDecideResult) {
        screenerSummary = result.summary
        screenerCandidates.removeAll { $0.senderAddress == result.record.senderAddress }
        screenerDecisions.removeAll { $0.senderAddress == result.record.senderAddress }
        screenerDecisions.insert(result.record, at: 0)
    }
}
