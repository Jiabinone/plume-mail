import Foundation
import PlumeClient
import PlumeModels

extension AppStore {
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
            screenerSummary = result.summary
            screenerCandidates.removeAll { $0.senderAddress == result.record.senderAddress }
            screenerDecisions.removeAll { $0.senderAddress == result.record.senderAddress }
            screenerDecisions.insert(result.record, at: 0)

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
}
