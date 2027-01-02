import Foundation
import PlumeModels

public enum AiAutopilotBudgetHealthLevel: String, Sendable, Equatable {
    case healthy
    case caution
    case capped
}

public enum AiAutopilotStudioEngine: Sendable {
    public static let dailyCallCapPresets: [UInt32] = [20, 40, 80, 150]
    public static let dailyTokenCapPresets: [UInt64] = [60_000, 120_000, 300_000, 1_000_000]

    public static func callUsageRatio(for budget: AiAutopilotBudgetSnapshot) -> Double {
        guard budget.dailyCallCap > 0 else { return 1.0 }
        return min(1.0, max(0.0, Double(budget.callsToday) / Double(budget.dailyCallCap)))
    }

    public static func tokenUsageRatio(for budget: AiAutopilotBudgetSnapshot) -> Double {
        guard budget.dailyTokenCap > 0 else { return 1.0 }
        return min(1.0, max(0.0, Double(budget.tokensToday) / Double(budget.dailyTokenCap)))
    }

    public static func budgetHealthLevel(for budget: AiAutopilotBudgetSnapshot) -> AiAutopilotBudgetHealthLevel {
        if budget.budgetExhausted {
            return .capped
        }
        let peak = max(callUsageRatio(for: budget), tokenUsageRatio(for: budget))
        if peak >= 1.0 {
            return .capped
        }
        if peak >= 0.75 {
            return .caution
        }
        return .healthy
    }

    public static func budgetHealthLabel(
        for level: AiAutopilotBudgetHealthLevel,
        localeCode: String
    ) -> String {
        switch level {
        case .healthy:
            return AiAutopilotStudioL10n.string("budget.health.healthy", localeCode: localeCode)
        case .caution:
            return AiAutopilotStudioL10n.string("budget.health.caution", localeCode: localeCode)
        case .capped:
            return AiAutopilotStudioL10n.string("budget.health.capped", localeCode: localeCode)
        }
    }

    public static func statusPillLabel(
        config: AiAutopilotConfig,
        budget: AiAutopilotBudgetSnapshot,
        localeCode: String
    ) -> String {
        if budget.budgetExhausted {
            return AiAutopilotStudioL10n.string("status.budget_capped", localeCode: localeCode)
        }
        if config.enabled {
            return AiAutopilotStudioL10n.string("status.active", localeCode: localeCode)
        }
        return AiAutopilotStudioL10n.string("status.standby", localeCode: localeCode)
    }

    public static func formatPercent(_ ratio: Double) -> String {
        let clamped = Int((min(1.0, max(0.0, ratio)) * 100.0).rounded())
        return "\(clamped)%"
    }

    public static func formatCompactTokens(_ tokens: UInt64) -> String {
        if tokens >= 1_000_000 {
            let value = Double(tokens) / 1_000_000.0
            return String(format: "%.1fM", value)
        }
        if tokens >= 1_000 {
            let value = Double(tokens) / 1_000.0
            if tokens % 1_000 == 0 {
                return "\(tokens / 1_000)K"
            }
            return String(format: "%.1fK", value)
        }
        return "\(tokens)"
    }

    public static func normalizeExcludedDomain(_ raw: String) -> String? {
        var cleaned = raw.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        if cleaned.hasPrefix("https://") {
            cleaned = String(cleaned.dropFirst(8))
        } else if cleaned.hasPrefix("http://") {
            cleaned = String(cleaned.dropFirst(7))
        }
        if let atIdx = cleaned.lastIndex(of: "@") {
            cleaned = String(cleaned[cleaned.index(after: atIdx)...])
        }
        if let slashIdx = cleaned.firstIndex(of: "/") {
            cleaned = String(cleaned[..<slashIdx])
        }
        if let colonIdx = cleaned.firstIndex(of: ":") {
            cleaned = String(cleaned[..<colonIdx])
        }
        while cleaned.hasPrefix("*.") {
            cleaned = String(cleaned.dropFirst(2))
        }
        while cleaned.hasPrefix(".") {
            cleaned = String(cleaned.dropFirst(1))
        }
        while cleaned.hasSuffix(".") {
            cleaned = String(cleaned.dropLast(1))
        }
        cleaned = cleaned.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !cleaned.isEmpty,
              cleaned.count <= 253,
              cleaned.contains("."),
              !cleaned.contains(".."),
              cleaned.rangeOfCharacter(from: .whitespacesAndNewlines) == nil
        else {
            return nil
        }
        return cleaned
    }

    @discardableResult
    public static func addExcludedDomain(_ raw: String, to config: inout AiAutopilotConfig) -> Bool {
        guard let normalized = normalizeExcludedDomain(raw) else { return false }
        let exists = config.excludedSenderDomains.contains { existing in
            normalizeExcludedDomain(existing) == normalized
        }
        guard !exists else { return false }
        config.excludedSenderDomains.append(normalized)
        return true
    }

    public static func removeExcludedDomain(_ domain: String, from config: inout AiAutopilotConfig) {
        let target = normalizeExcludedDomain(domain) ?? domain.lowercased()
        config.excludedSenderDomains.removeAll { item in
            (normalizeExcludedDomain(item) ?? item.lowercased()) == target
        }
    }

    public static func candidateStatusLabel(
        _ status: AiAutopilotCandidateStatus,
        localeCode: String
    ) -> String {
        AiAutopilotStudioL10n.string("candidate.status.\(status.rawValue)", localeCode: localeCode)
    }

    public static func runOutcomeLabel(_ outcome: String, localeCode: String) -> String {
        let key = "run.outcome.\(outcome)"
        let resolved = AiAutopilotStudioL10n.string(key, localeCode: localeCode)
        return resolved == key ? outcome : resolved
    }

    public static func runActionLabel(_ action: String, localeCode: String) -> String {
        let key = "run.action.\(action)"
        let resolved = AiAutopilotStudioL10n.string(key, localeCode: localeCode)
        return resolved == key ? action : resolved
    }

    public static func formatRelativeTime(
        timestampTs: Int64,
        nowTs: Int64 = Int64(Date().timeIntervalSince1970),
        localeCode: String
    ) -> String {
        let delta = max(0, nowTs - timestampTs)
        if delta < 15 {
            return AiAutopilotStudioL10n.string("time.just_now", localeCode: localeCode)
        }
        if delta < 60 {
            return String(
                format: AiAutopilotStudioL10n.string("time.secs_ago", localeCode: localeCode),
                locale: Locale(identifier: localeCode),
                delta
            )
        }
        if delta < 3600 {
            return String(
                format: AiAutopilotStudioL10n.string("time.mins_ago", localeCode: localeCode),
                locale: Locale(identifier: localeCode),
                delta / 60
            )
        }
        return String(
            format: AiAutopilotStudioL10n.string("time.hours_ago", localeCode: localeCode),
            locale: Locale(identifier: localeCode),
            delta / 3600
        )
    }

    public static func demoFixtureBudget(for config: AiAutopilotConfig) -> AiAutopilotBudgetSnapshot {
        let callCap = config.effectiveDailyCallCap
        let tokenCap = config.effectiveDailyTokenCap
        let calls: UInt32 = 12
        let tokens: UInt64 = 28_400
        return AiAutopilotBudgetSnapshot(
            callsToday: calls,
            dailyCallCap: callCap,
            tokensToday: tokens,
            dailyTokenCap: tokenCap,
            budgetExhausted: calls >= callCap || tokens >= tokenCap,
            remainingCalls: callCap > calls ? callCap - calls : 0,
            remainingTokens: tokenCap > tokens ? tokenCap - tokens : 0
        )
    }

    public static func demoFixtureDryRun(
        for aiConfig: AiConfig
    ) -> AiAutopilotDryRunResult {
        let cfg = aiConfig.autopilot
        let target = aiConfig.targetLanguage.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
            ? "zh-CN"
            : aiConfig.targetLanguage
        let budget = demoFixtureBudget(for: cfg)
        let candidates: [AiAutopilotCandidateItem] = [
            AiAutopilotCandidateItem(
                messageId: "demo-ap-ja-01",
                subject: "【至急確認】Q2 ロボティクス部品調達契約書の最終条項について",
                senderAddress: "procurement@kuroda-robotics.jp",
                senderDomain: "kuroda-robotics.jp",
                detectedLanguage: "ja",
                targetLanguage: target,
                status: budget.budgetExhausted ? .skippedBudgetCap : .eligibleTranslate,
                estimatedTokens: budget.budgetExhausted ? 0 : 1_480,
                reason: "Unread foreign message (ja -> \(target)) ready for cache warm-up"
            ),
            AiAutopilotCandidateItem(
                messageId: "demo-ap-de-02",
                subject: "Sicherheitsupdate: ISO-27001 Audit-Checkliste für Rechenzentrum Berlin",
                senderAddress: "security@rheinwerk-cloud.de",
                senderDomain: "rheinwerk-cloud.de",
                detectedLanguage: "de",
                targetLanguage: target,
                status: budget.budgetExhausted ? .skippedBudgetCap : .eligibleTranslate,
                estimatedTokens: budget.budgetExhausted ? 0 : 1_120,
                reason: "Unread foreign message (de -> \(target)) ready for cache warm-up"
            ),
            AiAutopilotCandidateItem(
                messageId: "demo-ap-fr-03",
                subject: "Renouvellement annuel — Contrat Atelier Lumière Paris 2027",
                senderAddress: "comptes@lumiere-atelier.fr",
                senderDomain: "lumiere-atelier.fr",
                detectedLanguage: "fr",
                targetLanguage: target,
                status: .skippedCached,
                estimatedTokens: 0,
                reason: "Translation already cached in SQLite ai_cache"
            ),
            AiAutopilotCandidateItem(
                messageId: "demo-ap-en-04",
                subject: "Privileged & Confidential: Board Equity Transfer Addendum",
                senderAddress: "counsel@legal.internal",
                senderDomain: "legal.internal",
                detectedLanguage: "en",
                targetLanguage: target,
                status: .skippedExcludedDomain,
                estimatedTokens: 0,
                reason: "Excluded privacy domain (legal.internal)"
            ),
        ]
        let eligible = candidates.filter { $0.status.isEligible }
        return AiAutopilotDryRunResult(
            budget: budget,
            candidates: candidates,
            eligibleCount: UInt32(eligible.count),
            estimatedTotalTokens: eligible.reduce(0) { $0 + $1.estimatedTokens },
            isDemo: true
        )
    }

    public static func demoFixtureStatus(
        for aiConfig: AiConfig,
        nowTs: Int64 = Int64(Date().timeIntervalSince1970)
    ) -> AiAutopilotStatusResult {
        let cfg = aiConfig.autopilot
        let target = aiConfig.targetLanguage.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
            ? "zh-CN"
            : aiConfig.targetLanguage
        let dryRun = demoFixtureDryRun(for: aiConfig)
        return AiAutopilotStatusResult(
            config: cfg,
            budget: dryRun.budget,
            pendingCandidateCount: dryRun.eligibleCount,
            warmedToday: 1,
            skippedPrivacyToday: 1,
            lastRunTs: nowTs - 240,
            recentRuns: [
                AiAutopilotRunEntry(
                    id: "demo-ap-run-01",
                    timestampTs: nowTs - 240,
                    messageId: "demo-ap-fr-03",
                    subject: "Renouvellement annuel — Contrat Atelier Lumière Paris 2027",
                    senderDomain: "lumiere-atelier.fr",
                    detectedLanguage: "fr",
                    targetLanguage: target,
                    action: "pretranslate",
                    outcome: "warmed",
                    tokensUsed: 940,
                    latencyMs: 620,
                    reason: "Pre-translated French renewal notice into ai_cache"
                ),
                AiAutopilotRunEntry(
                    id: "demo-ap-run-02",
                    timestampTs: nowTs - 540,
                    messageId: "demo-ap-en-04",
                    subject: "Privileged & Confidential: Board Equity Transfer Addendum",
                    senderDomain: "legal.internal",
                    detectedLanguage: "en",
                    targetLanguage: target,
                    action: "skip",
                    outcome: "skipped",
                    tokensUsed: 0,
                    latencyMs: 2,
                    reason: "Protected by excluded privacy domain (legal.internal)"
                ),
                AiAutopilotRunEntry(
                    id: "demo-ap-run-03",
                    timestampTs: nowTs - 1_180,
                    messageId: "demo-ap-ja-01",
                    subject: "【至急確認】Q2 ロボティクス部品調達契約書の最終条項について",
                    senderDomain: "kuroda-robotics.jp",
                    detectedLanguage: "ja",
                    targetLanguage: target,
                    action: "classify",
                    outcome: "classified",
                    tokensUsed: 310,
                    latencyMs: 390,
                    reason: "Classified as Primary (direct supplier contract)"
                ),
            ],
            isDemo: true
        )
    }

    public static func simulateDemoRunNow(
        currentStatus: AiAutopilotStatusResult,
        currentDryRun: AiAutopilotDryRunResult,
        maxItems: UInt8,
        nowTs: Int64 = Int64(Date().timeIntervalSince1970)
    ) -> (AiAutopilotRunNowResult, AiAutopilotDryRunResult) {
        var budget = currentStatus.budget
        var warmed: UInt32 = 0
        var classified: UInt32 = 0
        var processed: UInt32 = 0
        var skipped: UInt32 = 0
        var capped = budget.budgetExhausted
        var newEntries: [AiAutopilotRunEntry] = []
        var updatedCandidates: [AiAutopilotCandidateItem] = []

        for item in currentDryRun.candidates {
            guard item.status.isEligible else {
                skipped += 1
                updatedCandidates.append(item)
                continue
            }
            if processed >= UInt32(max(1, maxItems)) {
                updatedCandidates.append(item)
                continue
            }
            if budget.budgetExhausted {
                capped = true
                updatedCandidates.append(
                    AiAutopilotCandidateItem(
                        messageId: item.messageId,
                        subject: item.subject,
                        senderAddress: item.senderAddress,
                        senderDomain: item.senderDomain,
                        detectedLanguage: item.detectedLanguage,
                        targetLanguage: item.targetLanguage,
                        status: .skippedBudgetCap,
                        estimatedTokens: 0,
                        reason: "Daily AI call or token cap reached"
                    )
                )
                continue
            }

            let isTranslate = item.status == .eligibleTranslate
            let tokens = item.estimatedTokens
            budget.callsToday += 1
            budget.tokensToday += tokens
            budget.remainingCalls = budget.dailyCallCap > budget.callsToday ? budget.dailyCallCap - budget.callsToday : 0
            budget.remainingTokens = budget.dailyTokenCap > budget.tokensToday ? budget.dailyTokenCap - budget.tokensToday : 0
            budget.budgetExhausted = budget.callsToday >= budget.dailyCallCap || budget.tokensToday >= budget.dailyTokenCap

            let entry = AiAutopilotRunEntry(
                id: "demo-local-\(UUID().uuidString.prefix(8))",
                timestampTs: nowTs,
                messageId: item.messageId,
                subject: item.subject,
                senderDomain: item.senderDomain,
                detectedLanguage: item.detectedLanguage,
                targetLanguage: item.targetLanguage,
                action: isTranslate ? "pretranslate" : "classify",
                outcome: isTranslate ? "warmed" : "classified",
                tokensUsed: tokens,
                latencyMs: isTranslate ? 540 : 320,
                reason: isTranslate
                    ? "Demo pre-translated (\(item.detectedLanguage) -> \(item.targetLanguage)) into ai_cache"
                    : "Demo smart triage updated message category to Primary"
            )
            newEntries.append(entry)
            processed += 1
            if isTranslate { warmed += 1 } else { classified += 1 }

            updatedCandidates.append(
                AiAutopilotCandidateItem(
                    messageId: item.messageId,
                    subject: item.subject,
                    senderAddress: item.senderAddress,
                    senderDomain: item.senderDomain,
                    detectedLanguage: item.detectedLanguage,
                    targetLanguage: item.targetLanguage,
                    status: .skippedCached,
                    estimatedTokens: 0,
                    reason: "Translation already cached in SQLite ai_cache"
                )
            )
        }

        let remainingEligible = updatedCandidates.filter { $0.status.isEligible }
        let nextDryRun = AiAutopilotDryRunResult(
            budget: budget,
            candidates: updatedCandidates,
            eligibleCount: UInt32(remainingEligible.count),
            estimatedTotalTokens: remainingEligible.reduce(0) { $0 + $1.estimatedTokens },
            isDemo: true
        )
        var mergedRuns = newEntries + currentStatus.recentRuns
        if mergedRuns.count > 40 {
            mergedRuns = Array(mergedRuns.prefix(40))
        }
        let nextStatus = AiAutopilotStatusResult(
            config: currentStatus.config,
            budget: budget,
            pendingCandidateCount: nextDryRun.eligibleCount,
            warmedToday: currentStatus.warmedToday + warmed,
            skippedPrivacyToday: currentStatus.skippedPrivacyToday,
            lastRunTs: nowTs,
            recentRuns: mergedRuns,
            isDemo: true
        )
        let runResult = AiAutopilotRunNowResult(
            processedCount: processed,
            warmedCount: warmed,
            classifiedCount: classified,
            skippedCount: skipped,
            budgetCapped: capped || budget.budgetExhausted,
            entries: newEntries,
            status: nextStatus
        )
        return (runResult, nextDryRun)
    }
}
