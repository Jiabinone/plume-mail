import Foundation
import PlumeModels

/// Deterministic benchmark suite catalog, A/B winner arbitration, and Markdown report exporter.
public enum AiBenchmarkLabEngine: Sendable {
    public static let availableTones: [String] = ["formal", "natural", "technical", "literal"]

    public static func fixture(for preset: AiBenchmarkSuitePreset) -> AiBenchmarkSuiteFixture {
        switch preset {
        case .saasContractEnZh:
            return AiBenchmarkSuiteFixture(
                preset: .saasContractEnZh,
                targetLanguage: "zh-CN",
                tone: "formal",
                subject: "Plume Cloud Enterprise MSA Annual Renewal — $48,500",
                body: """
                Hello,

                Attached is the Plume Cloud Enterprise annual renewal schedule totaling $48,500 with a 99.95% SLA availability guarantee.
                Please complete e-signature before 2026-04-15 under Net-30 payment terms, including zero-trust audit logging and multi-region residency.

                Reply directly if legal redlines are needed.
                """,
                glossary: [
                    TranslationGlossaryParam(source: "Plume Cloud", target: nil, preserveOriginal: true, note: "Brand name"),
                    TranslationGlossaryParam(source: "SLA", target: nil, preserveOriginal: true, note: "Industry acronym"),
                    TranslationGlossaryParam(source: "Net-30", target: "净30天付款", preserveOriginal: false, note: "Standard finance clause"),
                ],
                expectedFacts: ["$48,500", "99.95%", "2026-04-15"]
            )

        case .execScheduleJaEn:
            return AiBenchmarkSuiteFixture(
                preset: .execScheduleJaEn,
                targetLanguage: "en",
                tone: "formal",
                subject: "東京エグゼクティブブリーフィング日程 — 2026-05-12（14:30 JST）",
                body: """
                役員各位

                2026-05-12 14:30 JST より Marunouchi Trust Tower にて第2四半期の東京ブリーフィングを実施いたします。
                品川からの Shinkansen 移動は 09:15 JST 出発予定です。予算 ¥2,400,000 の最終稟議は 18:00 JST までに完了してください。

                よろしくお願いいたします。
                佐藤 健二
                """,
                glossary: [
                    TranslationGlossaryParam(source: "Marunouchi Trust Tower", target: nil, preserveOriginal: true, note: "Building name"),
                    TranslationGlossaryParam(source: "Shinkansen", target: nil, preserveOriginal: true, note: "Keep proper noun"),
                    TranslationGlossaryParam(source: "稟議", target: "Ringi approval", preserveOriginal: false, note: "Japanese corporate workflow"),
                ],
                expectedFacts: ["2026-05-12", "14:30 JST", "09:15 JST", "¥2,400,000", "18:00 JST"]
            )

        case .euroInvoiceDeZh:
            return AiBenchmarkSuiteFixture(
                preset: .euroInvoiceDeZh,
                targetLanguage: "zh-CN",
                tone: "formal",
                subject: "Rechnung #INV-2026-0891 — Gesamtbetrag €18,450.00",
                body: """
                Sehr geehrtes Finanzteam,

                anbei erhalten Sie die Q1-2026 Infrastruktur-Abrechnung #INV-2026-0891 über €18,450.00 inklusive 19% MwSt.
                Bitte überweisen Sie den Betrag bis zum 2026-04-30 per SEPA auf das Konto IBAN DE89370400440532013000 unter Angabe der Rechnungsnummer.

                Mit freundlichen Grüßen
                Berlin Finance Desk
                """,
                glossary: [
                    TranslationGlossaryParam(source: "SEPA", target: nil, preserveOriginal: true, note: "Payment rail"),
                    TranslationGlossaryParam(source: "IBAN", target: nil, preserveOriginal: true, note: "Bank identifier"),
                    TranslationGlossaryParam(source: "MwSt", target: "增值税（MwSt）", preserveOriginal: false, note: "German VAT label"),
                ],
                expectedFacts: ["#INV-2026-0891", "€18,450.00", "19%", "2026-04-30", "DE89370400440532013000"]
            )

        case .custom:
            return AiBenchmarkSuiteFixture(
                preset: .custom,
                targetLanguage: "zh-CN",
                tone: "formal",
                subject: "Q3 Plume SDK Rollout & $12,800 Milestone Sign-Off",
                body: """
                Team,

                Please review the Plume SDK v2.4 release notes before 2026-06-20. The $12,800 QA milestone requires Zero-Downtime cutover approval.
                """,
                glossary: [
                    TranslationGlossaryParam(source: "Plume SDK", target: nil, preserveOriginal: true, note: nil),
                    TranslationGlossaryParam(source: "Zero-Downtime", target: "零停机", preserveOriginal: false, note: nil),
                ],
                expectedFacts: ["v2.4", "2026-06-20", "$12,800"]
            )
        }
    }

    public static func defaultArmPair(
        from config: AiConfig,
        fetchedModels: [AiModelInfo]
    ) -> (armA: AiBenchmarkArmConfig, armB: AiBenchmarkArmConfig) {
        let baseModelRaw = (config.backend == .api ? config.model : config.cliModel)
            .trimmingCharacters(in: .whitespacesAndNewlines)
        let primaryModel = baseModelRaw.isEmpty ? (fetchedModels.first?.id ?? "gpt-4.1-mini") : baseModelRaw
        let secondaryModel = fetchedModels.first(where: { $0.id != primaryModel })?.id ?? primaryModel

        let armA = AiBenchmarkArmConfig(
            apiProtocol: .responses,
            model: primaryModel,
            reasoningEffort: config.reasoningEffort == .defaultValue ? .low : config.reasoningEffort,
            tone: "formal"
        )
        let armB = AiBenchmarkArmConfig(
            apiProtocol: .chatCompletions,
            model: secondaryModel,
            reasoningEffort: .low,
            tone: "formal"
        )
        return (armA, armB)
    }

    /// Parses user-entered glossary lines (`Term` to preserve original, or `Source = Target` / `Source -> Target`).
    public static func parseCustomGlossaryLines(_ rawText: String) -> [TranslationGlossaryParam] {
        var result: [TranslationGlossaryParam] = []
        let lines = rawText.components(separatedBy: .newlines)
        for rawLine in lines {
            let trimmed = rawLine.trimmingCharacters(in: .whitespacesAndNewlines)
            if trimmed.isEmpty { continue }
            if let range = trimmed.range(of: "=") ?? trimmed.range(of: "->") ?? trimmed.range(of: "→") {
                let source = String(trimmed[..<range.lowerBound]).trimmingCharacters(in: .whitespacesAndNewlines)
                let target = String(trimmed[range.upperBound...]).trimmingCharacters(in: .whitespacesAndNewlines)
                if !source.isEmpty && !target.isEmpty {
                    result.append(TranslationGlossaryParam(source: source, target: target, preserveOriginal: false))
                } else if !source.isEmpty {
                    result.append(TranslationGlossaryParam(source: source, target: nil, preserveOriginal: true))
                }
            } else {
                result.append(TranslationGlossaryParam(source: trimmed, target: nil, preserveOriginal: true))
            }
        }
        return result
    }

    public static func formatGlossaryForEditor(_ items: [TranslationGlossaryParam]) -> String {
        items.map { item in
            if item.preserveOriginal || item.target?.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty != false {
                return item.source
            }
            return "\(item.source) = \(item.target ?? "")"
        }.joined(separator: "\n")
    }

    /// Splits comma/semicolon/newline-separated expected facts.
    public static func parseCustomFactsText(_ rawText: String) -> [String] {
        let separators = CharacterSet(charactersIn: ",;\n，；")
        return rawText
            .components(separatedBy: separators)
            .map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
            .filter { !$0.isEmpty }
    }

    public static func compare(
        armA: AiBenchmarkArmConfig,
        resultA: AiBenchmarkProbeOutcome,
        armB: AiBenchmarkArmConfig,
        resultB: AiBenchmarkProbeOutcome,
        localeCode: String
    ) -> AiBenchmarkComparisonSummary {
        if !resultA.ok && !resultB.ok {
            return AiBenchmarkComparisonSummary(
                winner: .tie,
                scoreDelta: 0,
                ttftSavedMs: 0,
                fasterArm: .tie,
                higherFidelityArm: .tie,
                rationale: AiBenchmarkLabL10n.string("rationale.both_failed", localeCode: localeCode)
            )
        }
        if resultA.ok && !resultB.ok {
            return AiBenchmarkComparisonSummary(
                winner: .armA,
                scoreDelta: Int(resultA.overallScore),
                ttftSavedMs: 0,
                fasterArm: .armA,
                higherFidelityArm: .armA,
                rationale: AiBenchmarkLabL10n.format("rationale.only_a_ok", localeCode: localeCode, Int64(resultA.overallScore))
            )
        }
        if !resultA.ok && resultB.ok {
            return AiBenchmarkComparisonSummary(
                winner: .armB,
                scoreDelta: Int(resultB.overallScore),
                ttftSavedMs: 0,
                fasterArm: .armB,
                higherFidelityArm: .armB,
                rationale: AiBenchmarkLabL10n.format("rationale.only_b_ok", localeCode: localeCode, Int64(resultB.overallScore))
            )
        }

        let fasterArm: AiBenchmarkWinner = if resultA.ttftMs < resultB.ttftMs {
            .armA
        } else if resultB.ttftMs < resultA.ttftMs {
            .armB
        } else {
            .tie
        }
        let ttftSavedMs = Int64(max(resultA.ttftMs, resultB.ttftMs) - min(resultA.ttftMs, resultB.ttftMs))

        let fidelityA = Int(resultA.glossaryScorePct) + Int(resultA.factsScorePct)
        let fidelityB = Int(resultB.glossaryScorePct) + Int(resultB.factsScorePct)
        let higherFidelityArm: AiBenchmarkWinner = if fidelityA > fidelityB {
            .armA
        } else if fidelityB > fidelityA {
            .armB
        } else {
            .tie
        }

        let scoreDiff = Int(resultA.overallScore) - Int(resultB.overallScore)
        let winner: AiBenchmarkWinner
        if scoreDiff > 0 {
            winner = .armA
        } else if scoreDiff < 0 {
            winner = .armB
        } else if fidelityA != fidelityB {
            winner = fidelityA > fidelityB ? .armA : .armB
        } else if resultA.ttftMs != resultB.ttftMs {
            winner = resultA.ttftMs < resultB.ttftMs ? .armA : .armB
        } else if resultA.totalLatencyMs != resultB.totalLatencyMs {
            winner = resultA.totalLatencyMs < resultB.totalLatencyMs ? .armA : .armB
        } else {
            winner = .tie
        }

        let rationale: String
        switch winner {
        case .armA:
            let label = AiBenchmarkLabL10n.string("arm.a.title", localeCode: localeCode)
            rationale = AiBenchmarkLabL10n.format(
                "rationale.advantage",
                localeCode: localeCode,
                label,
                Int64(abs(scoreDiff)),
                formatLatency(resultA.ttftMs),
                Int64(resultA.glossaryScorePct),
                Int64(resultA.factsScorePct)
            )
        case .armB:
            let label = AiBenchmarkLabL10n.string("arm.b.title", localeCode: localeCode)
            rationale = AiBenchmarkLabL10n.format(
                "rationale.advantage",
                localeCode: localeCode,
                label,
                Int64(abs(scoreDiff)),
                formatLatency(resultB.ttftMs),
                Int64(resultB.glossaryScorePct),
                Int64(resultB.factsScorePct)
            )
        case .tie:
            rationale = AiBenchmarkLabL10n.format("rationale.tie_detail", localeCode: localeCode, Int64(resultA.overallScore))
        }

        _ = armA
        _ = armB
        return AiBenchmarkComparisonSummary(
            winner: winner,
            scoreDelta: abs(scoreDiff),
            ttftSavedMs: ttftSavedMs,
            fasterArm: fasterArm,
            higherFidelityArm: higherFidelityArm,
            rationale: rationale
        )
    }

    public static func buildSnapshot(
        suite: AiBenchmarkSuitePreset,
        armA: AiBenchmarkArmConfig,
        resultA: AiBenchmarkProbeOutcome,
        armB: AiBenchmarkArmConfig,
        resultB: AiBenchmarkProbeOutcome,
        comparison: AiBenchmarkComparisonSummary
    ) -> AiBenchmarkLastRunSnapshot? {
        guard resultA.ok || resultB.ok else { return nil }
        let useA = comparison.winner != .armB
        let winArm = useA ? armA : armB
        let winRes = useA ? resultA : resultB
        let loseRes = useA ? resultB : resultA
        let resolvedModel = winRes.modelUsed.isEmpty ? winArm.model : winRes.modelUsed

        return AiBenchmarkLastRunSnapshot(
            timestampTs: Int64(Date().timeIntervalSince1970),
            suiteId: suite.rawValue,
            winner: comparison.winner,
            winnerProtocol: winArm.apiProtocol,
            winnerModel: resolvedModel,
            winnerReasoningEffort: winArm.reasoningEffort,
            winnerTtftMs: winRes.ttftMs,
            winnerTotalLatencyMs: winRes.totalLatencyMs,
            winnerCharsPerSec: winRes.charsPerSec,
            winnerGlossaryPct: winRes.glossaryScorePct,
            winnerFactsPct: winRes.factsScorePct,
            winnerOverallScore: winRes.overallScore,
            runnerUpTtftMs: loseRes.ttftMs,
            runnerUpOverallScore: loseRes.overallScore,
            isDemoSimulated: winRes.isDemoSimulated || loseRes.isDemoSimulated
        )
    }

    public static func demoSeededSnapshot() -> AiBenchmarkLastRunSnapshot {
        AiBenchmarkLastRunSnapshot(
            timestampTs: Int64(Date().timeIntervalSince1970) - 240,
            suiteId: AiBenchmarkSuitePreset.saasContractEnZh.rawValue,
            winner: .armA,
            winnerProtocol: .responses,
            winnerModel: "gpt-4.1-mini",
            winnerReasoningEffort: .low,
            winnerTtftMs: 310,
            winnerTotalLatencyMs: 1200,
            winnerCharsPerSec: 126.7,
            winnerGlossaryPct: 100,
            winnerFactsPct: 100,
            winnerOverallScore: 99,
            runnerUpTtftMs: 435,
            runnerUpOverallScore: 84,
            isDemoSimulated: true
        )
    }

    public static func formatLatency(_ ms: UInt64) -> String {
        if ms < 1000 {
            return "\(ms) ms"
        }
        return String(format: "%.2f s", Double(ms) / 1000.0)
    }

    public static func formatThroughput(_ cps: Double) -> String {
        String(format: "%.1f", cps)
    }

    public static func formatProtocolLabel(_ raw: String, localeCode: String) -> String {
        let key: String = switch raw.lowercased() {
        case "responses": "protocol.responses"
        case "chat_completions": "protocol.chat_completions"
        case "cli": "protocol.cli"
        default: "protocol.auto"
        }
        return AiBenchmarkLabL10n.string(key, localeCode: localeCode)
    }

    public static func exportMarkdownReport(
        suite: AiBenchmarkSuitePreset,
        subject: String,
        armA: AiBenchmarkArmConfig,
        resultA: AiBenchmarkProbeOutcome,
        armB: AiBenchmarkArmConfig,
        resultB: AiBenchmarkProbeOutcome,
        comparison: AiBenchmarkComparisonSummary,
        localeCode: String
    ) -> String {
        let t = { (k: String) in AiBenchmarkLabL10n.string(k, localeCode: localeCode) }
        let winnerTitle: String = switch comparison.winner {
        case .armA: t("result.winner.arm_a")
        case .armB: t("result.winner.arm_b")
        case .tie: t("result.winner.tie")
        }
        let lines: [String] = [
            "# \(t("report.heading"))",
            "",
            "- **\(t("report.suite"))**: \(suite.localizedTitle(localeCode: localeCode)) (`\(suite.languagePairBadge)`)",
            "- **\(t("suite.custom.subject"))**: \(subject)",
            "- **\(t("report.winner"))**: \(winnerTitle) — \(comparison.rationale)",
            "",
            "| \(t("report.metric")) | \(t("report.arm_a")) (`\(armA.compactLabel)`) | \(t("report.arm_b")) (`\(armB.compactLabel)`) |",
            "| :--- | :---: | :---: |",
            "| \(t("result.metric.overall")) | **\(resultA.overallScore)/100** | **\(resultB.overallScore)/100** |",
            "| \(t("result.metric.ttft")) | \(formatLatency(resultA.ttftMs)) | \(formatLatency(resultB.ttftMs)) |",
            "| \(t("result.metric.total")) | \(formatLatency(resultA.totalLatencyMs)) | \(formatLatency(resultB.totalLatencyMs)) |",
            "| \(t("result.metric.throughput")) | \(formatThroughput(resultA.charsPerSec)) ch/s | \(formatThroughput(resultB.charsPerSec)) ch/s |",
            "| \(t("result.metric.glossary")) | \(resultA.glossaryScorePct)% (\(resultA.glossaryMatched)/\(resultA.glossaryTotal)) | \(resultB.glossaryScorePct)% (\(resultB.glossaryMatched)/\(resultB.glossaryTotal)) |",
            "| \(t("result.metric.facts")) | \(resultA.factsScorePct)% (\(resultA.factsPreserved)/\(resultA.factsTotal)) | \(resultB.factsScorePct)% (\(resultB.factsPreserved)/\(resultB.factsTotal)) |",
            "",
            "## \(t("report.arm_a")) — \(t("result.output.subject_label"))",
            "> \(resultA.translatedSubject)",
            "",
            resultA.translatedBody,
            "",
            "## \(t("report.arm_b")) — \(t("result.output.subject_label"))",
            "> \(resultB.translatedSubject)",
            "",
            resultB.translatedBody,
        ]
        return lines.joined(separator: "\n")
    }
}
