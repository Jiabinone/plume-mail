import PlumeAppCore
import PlumeClient
import PlumeModels
import PlumeProductivityKit
import SwiftUI

extension AiBenchmarkProbeResult {
    var asOutcome: AiBenchmarkProbeOutcome {
        AiBenchmarkProbeOutcome(
            ok: ok,
            error: error,
            isDemoSimulated: isDemoSimulated,
            protocolUsed: protocolUsed,
            modelUsed: modelUsed,
            reasoningEffort: reasoningEffort,
            ttftMs: ttftMs,
            totalLatencyMs: totalLatencyMs,
            outputChars: outputChars,
            charsPerSec: charsPerSec,
            translatedSubject: translatedSubject,
            translatedBody: translatedBody,
            glossaryTotal: glossaryTotal,
            glossaryMatched: glossaryMatched,
            glossaryScorePct: glossaryScorePct,
            matchedTerms: matchedTerms,
            missedTerms: missedTerms,
            factsTotal: factsTotal,
            factsPreserved: factsPreserved,
            factsScorePct: factsScorePct,
            missingFacts: missingFacts,
            overallScore: overallScore
        )
    }
}

/// Compact `Settings -> AI` card summarizing the latest AI Benchmark & Translation Fidelity
/// winner, TTFT, glossary adherence, and fact preservation, and launching the side-by-side Lab.
package struct AiBenchmarkSettingsCardView: View {
    @Bindable package var store: AppStore
    package let fetchedModels: [AiModelInfo]
    package let draftApiKey: String?
    package let onApplyWinner: () -> Void

    @Environment(\.plumePalette) private var palette
    @State private var snapshot: AiBenchmarkLastRunSnapshot? = nil
    @State private var showLabSheet: Bool = false
    @State private var isQuickRunning: Bool = false
    @State private var quickError: String? = nil

    package init(
        store: AppStore,
        fetchedModels: [AiModelInfo],
        draftApiKey: String? = nil,
        onApplyWinner: @escaping () -> Void = {}
    ) {
        self.store = store
        self.fetchedModels = fetchedModels
        self.draftApiKey = draftApiKey
        self.onApplyWinner = onApplyWinner
    }

    private var isDemoActive: Bool { store.isDemoMode || store.launchDemoMode }
    private var locale: String { store.effectiveLocaleCode }

    private func t(_ key: String) -> String {
        AiBenchmarkLabL10n.string(key, localeCode: locale)
    }

    private func tf(_ key: String, _ args: CVarArg...) -> String {
        String(format: t(key), locale: Locale(identifier: locale), arguments: args)
    }

    package var body: some View {
        SettingsSectionCard(
            title: t("card.title"),
            footer: t("card.footer"),
            headerAccessory: {
                headerBadges
            }
        ) {
            kpiGrid

            if let quickError {
                AiObservabilityNoticeBanner(text: quickError, isError: true)
            }

            SettingsRowDivider()

            HStack(spacing: PlumeMetrics.space2) {
                Button {
                    showLabSheet = true
                } label: {
                    HStack(spacing: 6) {
                        Image(systemName: "gauge.with.dots.needle.67percent")
                            .font(.system(size: 11.5, weight: .semibold))
                        Text(t("card.action.open_lab"))
                    }
                }
                .buttonStyle(SettingsActionButtonStyle(variant: .secondary, compact: true))
                .focusEffectDisabled()

                Button {
                    Task { await runQuickBenchmark() }
                } label: {
                    HStack(spacing: 5) {
                        if isQuickRunning {
                            ProgressView()
                                .controlSize(.small)
                            Text(t("card.action.running"))
                        } else {
                            Image(systemName: "bolt.horizontal.circle")
                                .font(.system(size: 11, weight: .semibold))
                            Text(t("card.action.quick_run"))
                        }
                    }
                }
                .buttonStyle(SettingsActionButtonStyle(variant: .secondary, compact: true))
                .focusEffectDisabled()
                .disabled(isQuickRunning)

                Spacer(minLength: 0)
            }
        }
        .task {
            if snapshot == nil {
                snapshot = AiBenchmarkSnapshotStore.load(isDemo: isDemoActive)
            }
        }
        .sheet(isPresented: $showLabSheet) {
            AiBenchmarkLabSheetView(
                store: store,
                fetchedModels: fetchedModels,
                draftApiKey: draftApiKey,
                onSnapshotUpdated: { updated in
                    snapshot = updated
                },
                onApplyWinner: onApplyWinner
            )
        }
    }

    private var headerBadges: some View {
        HStack(spacing: 6) {
            if snapshot?.isDemoSimulated == true {
                Text(t("card.badge.demo_sample"))
                    .plumeFont(PlumeTypography.keycap)
                    .foregroundStyle(palette.accentWarning)
                    .padding(.horizontal, 7)
                    .padding(.vertical, 2.5)
                    .background(Capsule().fill(palette.accentWarningSoft))
            }

            HStack(spacing: 4) {
                Circle()
                    .fill(snapshot != nil ? palette.accentSuccess : palette.inkTertiary)
                    .frame(width: 6, height: 6)
                Text(
                    snapshot.map { tf("card.badge.winner_score", Int64($0.winnerOverallScore)) }
                        ?? t("card.badge.ready")
                )
                .plumeFont(PlumeTypography.timestamp)
                .fontWeight(.medium)
            }
            .foregroundStyle(snapshot != nil ? palette.accentSuccess : palette.inkSecondary)
            .padding(.horizontal, 8)
            .padding(.vertical, 3)
            .background(Capsule().fill(snapshot != nil ? palette.accentSuccessSoft : palette.surfaceSubtle))
        }
    }

    private var kpiGrid: some View {
        let shape = PlumeMetrics.roundedShape(PlumeMetrics.radiusSm)
        return HStack(spacing: PlumeMetrics.space2) {
            kpiTile(
                title: t("card.kpi.winner"),
                value: snapshot.map {
                    AiBenchmarkLabEngine.formatProtocolLabel($0.winnerProtocol.rawValue, localeCode: locale)
                } ?? t("card.kpi.empty_value"),
                subtitle: snapshot.map {
                    "\($0.winnerModel) · \($0.winnerReasoningEffort.rawValue)"
                } ?? t("card.kpi.empty_sub"),
                accent: palette.accentAi,
                shape: shape
            )

            kpiTile(
                title: t("card.kpi.ttft"),
                value: snapshot.map {
                    AiBenchmarkLabEngine.formatLatency($0.winnerTtftMs)
                } ?? t("card.kpi.empty_value"),
                subtitle: snapshot.map {
                    tf("card.kpi.ttft_vs", AiBenchmarkLabEngine.formatLatency($0.runnerUpTtftMs))
                } ?? t("card.kpi.empty_sub"),
                accent: palette.accentPrimary,
                shape: shape
            )

            kpiTile(
                title: t("card.kpi.glossary"),
                value: snapshot.map { "\($0.winnerGlossaryPct)%" } ?? t("card.kpi.empty_value"),
                subtitle: snapshot.map {
                    tf("card.kpi.overall_sub", Int64($0.winnerOverallScore))
                } ?? t("card.kpi.empty_sub"),
                accent: palette.accentSuccess,
                shape: shape
            )

            kpiTile(
                title: t("card.kpi.facts"),
                value: snapshot.map { "\($0.winnerFactsPct)%" } ?? t("card.kpi.empty_value"),
                subtitle: snapshot.map {
                    tf("card.kpi.throughput_sub", AiBenchmarkLabEngine.formatThroughput($0.winnerCharsPerSec))
                } ?? t("card.kpi.empty_sub"),
                accent: palette.accentSuccess,
                shape: shape
            )
        }
    }

    private func kpiTile(
        title: String,
        value: String,
        subtitle: String,
        accent: Color,
        shape: RoundedRectangle
    ) -> some View {
        VStack(alignment: .leading, spacing: 3) {
            Text(title)
                .plumeFont(PlumeTypography.timestamp)
                .foregroundStyle(palette.inkTertiary)
                .lineLimit(1)

            Text(value)
                .plumeFont(PlumeTypography.callout)
                .fontWeight(.semibold)
                .foregroundStyle(palette.inkPrimary)
                .lineLimit(1)
                .truncationMode(.tail)

            Text(subtitle)
                .plumeFont(PlumeTypography.keycap)
                .foregroundStyle(accent)
                .lineLimit(1)
                .truncationMode(.middle)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.horizontal, 10)
        .padding(.vertical, 8)
        .background(shape.fill(palette.surfaceSubtle))
        .overlay(shape.strokeBorder(palette.borderSubtle, lineWidth: 1))
    }

    private func runQuickBenchmark() async {
        guard !isQuickRunning else { return }
        isQuickRunning = true
        quickError = nil
        defer { isQuickRunning = false }

        let fixture = AiBenchmarkLabEngine.fixture(for: .saasContractEnZh)
        let pair = AiBenchmarkLabEngine.defaultArmPair(from: store.settings.ai, fetchedModels: fetchedModels)

        do {
            let probeA = try await store.client.aiBenchmarkProbe(
                configOverride: store.settings.ai,
                apiKeyPlaintext: draftApiKey,
                protocolOverride: pair.armA.apiProtocol,
                modelOverride: pair.armA.model,
                reasoningEffortOverride: pair.armA.reasoningEffort,
                targetLanguage: fixture.targetLanguage,
                tone: pair.armA.tone,
                sampleSubject: fixture.subject,
                sampleBody: fixture.body,
                glossary: fixture.glossary,
                expectedFacts: fixture.expectedFacts
            )
            let probeB = try await store.client.aiBenchmarkProbe(
                configOverride: store.settings.ai,
                apiKeyPlaintext: draftApiKey,
                protocolOverride: pair.armB.apiProtocol,
                modelOverride: pair.armB.model,
                reasoningEffortOverride: pair.armB.reasoningEffort,
                targetLanguage: fixture.targetLanguage,
                tone: pair.armB.tone,
                sampleSubject: fixture.subject,
                sampleBody: fixture.body,
                glossary: fixture.glossary,
                expectedFacts: fixture.expectedFacts
            )
            let outcomeA = probeA.asOutcome
            let outcomeB = probeB.asOutcome
            let comparison = AiBenchmarkLabEngine.compare(
                armA: pair.armA,
                resultA: outcomeA,
                armB: pair.armB,
                resultB: outcomeB,
                localeCode: locale
            )
            if let nextSnapshot = AiBenchmarkLabEngine.buildSnapshot(
                suite: .saasContractEnZh,
                armA: pair.armA,
                resultA: outcomeA,
                armB: pair.armB,
                resultB: outcomeB,
                comparison: comparison
            ) {
                snapshot = nextSnapshot
                AiBenchmarkSnapshotStore.save(nextSnapshot, isDemo: isDemoActive)
            } else {
                quickError = outcomeA.error ?? outcomeB.error ?? t("rationale.both_failed")
            }
        } catch {
            quickError = tf("result.error.prefix", error.localizedDescription)
        }
    }
}

// MARK: - Shared Benchmark Result Subviews

struct AiBenchmarkMetaPill: View {
    let text: String
    let tint: Color
    let bg: Color

    var body: some View {
        Text(text)
            .plumeFont(PlumeTypography.keycap)
            .fontWeight(.medium)
            .foregroundStyle(tint)
            .padding(.horizontal, 7)
            .padding(.vertical, 2.5)
            .background(Capsule().fill(bg))
    }
}

struct AiBenchmarkWinnerBanner: View {
    let comparison: AiBenchmarkComparisonSummary
    let isDemo: Bool
    let locale: String

    @Environment(\.plumePalette) private var palette

    private func t(_ key: String) -> String {
        AiBenchmarkLabL10n.string(key, localeCode: locale)
    }

    var body: some View {
        let shape = PlumeMetrics.roundedShape(PlumeMetrics.radiusSm)
        let titleKey: String = switch comparison.winner {
        case .armA: "result.winner.arm_a"
        case .armB: "result.winner.arm_b"
        case .tie: "result.winner.tie"
        }
        return HStack(spacing: PlumeMetrics.space2) {
            Image(systemName: comparison.winner == .tie ? "equal.circle.fill" : "trophy.fill")
                .font(.system(size: 14, weight: .semibold))
                .foregroundStyle(palette.accentSuccess)
            VStack(alignment: .leading, spacing: 1.5) {
                Text(t(titleKey))
                    .plumeFont(PlumeTypography.callout)
                    .fontWeight(.semibold)
                    .foregroundStyle(palette.inkPrimary)
                Text(comparison.rationale)
                    .plumeFont(PlumeTypography.caption)
                    .foregroundStyle(palette.inkSecondary)
            }
            Spacer(minLength: 0)
            AiBenchmarkMetaPill(
                text: isDemo ? t("result.badge.demo") : t("result.badge.live"),
                tint: isDemo ? palette.accentWarning : palette.accentSuccess,
                bg: isDemo ? palette.accentWarningSoft : palette.accentSuccessSoft
            )
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 9)
        .background(shape.fill(palette.accentSuccessSoft.opacity(0.65)))
        .overlay(shape.strokeBorder(palette.accentSuccess.opacity(0.32), lineWidth: 1))
    }
}

struct AiBenchmarkMetricsComparisonCard: View {
    let resultA: AiBenchmarkProbeOutcome
    let resultB: AiBenchmarkProbeOutcome
    let locale: String

    @Environment(\.plumePalette) private var palette

    private func t(_ key: String) -> String {
        AiBenchmarkLabL10n.string(key, localeCode: locale)
    }

    var body: some View {
        let shape = PlumeMetrics.roundedShape(PlumeMetrics.radiusMd)
        return VStack(spacing: 8) {
            metricBarRow(
                label: t("result.metric.overall"),
                valueA: "\(resultA.overallScore)/100",
                valueB: "\(resultB.overallScore)/100",
                fracA: Double(resultA.overallScore) / 100.0,
                fracB: Double(resultB.overallScore) / 100.0,
                aBetter: resultA.overallScore >= resultB.overallScore
            )
            metricBarRow(
                label: t("result.metric.ttft"),
                valueA: AiBenchmarkLabEngine.formatLatency(resultA.ttftMs),
                valueB: AiBenchmarkLabEngine.formatLatency(resultB.ttftMs),
                fracA: normalizedLowerBetter(resultA.ttftMs, other: resultB.ttftMs),
                fracB: normalizedLowerBetter(resultB.ttftMs, other: resultA.ttftMs),
                aBetter: resultA.ttftMs <= resultB.ttftMs
            )
            metricBarRow(
                label: t("result.metric.total"),
                valueA: AiBenchmarkLabEngine.formatLatency(resultA.totalLatencyMs),
                valueB: AiBenchmarkLabEngine.formatLatency(resultB.totalLatencyMs),
                fracA: normalizedLowerBetter(resultA.totalLatencyMs, other: resultB.totalLatencyMs),
                fracB: normalizedLowerBetter(resultB.totalLatencyMs, other: resultA.totalLatencyMs),
                aBetter: resultA.totalLatencyMs <= resultB.totalLatencyMs
            )
            metricBarRow(
                label: t("result.metric.throughput"),
                valueA: "\(AiBenchmarkLabEngine.formatThroughput(resultA.charsPerSec)) ch/s",
                valueB: "\(AiBenchmarkLabEngine.formatThroughput(resultB.charsPerSec)) ch/s",
                fracA: normalizedHigherBetter(resultA.charsPerSec, other: resultB.charsPerSec),
                fracB: normalizedHigherBetter(resultB.charsPerSec, other: resultA.charsPerSec),
                aBetter: resultA.charsPerSec >= resultB.charsPerSec
            )
            metricBarRow(
                label: t("result.metric.glossary"),
                valueA: "\(resultA.glossaryScorePct)% (\(resultA.glossaryMatched)/\(resultA.glossaryTotal))",
                valueB: "\(resultB.glossaryScorePct)% (\(resultB.glossaryMatched)/\(resultB.glossaryTotal))",
                fracA: Double(resultA.glossaryScorePct) / 100.0,
                fracB: Double(resultB.glossaryScorePct) / 100.0,
                aBetter: resultA.glossaryScorePct >= resultB.glossaryScorePct
            )
            metricBarRow(
                label: t("result.metric.facts"),
                valueA: "\(resultA.factsScorePct)% (\(resultA.factsPreserved)/\(resultA.factsTotal))",
                valueB: "\(resultB.factsScorePct)% (\(resultB.factsPreserved)/\(resultB.factsTotal))",
                fracA: Double(resultA.factsScorePct) / 100.0,
                fracB: Double(resultB.factsScorePct) / 100.0,
                aBetter: resultA.factsScorePct >= resultB.factsScorePct
            )
        }
        .padding(12)
        .background(shape.fill(palette.surfaceCard))
        .overlay(shape.strokeBorder(palette.borderSubtle, lineWidth: 1))
    }

    private func metricBarRow(
        label: String,
        valueA: String,
        valueB: String,
        fracA: Double,
        fracB: Double,
        aBetter: Bool
    ) -> some View {
        HStack(spacing: PlumeMetrics.space2) {
            Text(label)
                .plumeFont(PlumeTypography.caption)
                .foregroundStyle(palette.inkSecondary)
                .frame(width: 112, alignment: .leading)

            Text(valueA)
                .font(.system(size: 11, weight: aBetter ? .semibold : .regular, design: .monospaced))
                .foregroundStyle(aBetter ? palette.accentAi : palette.inkPrimary)
                .frame(width: 96, alignment: .trailing)

            dualBar(frac: fracA, color: palette.accentAi)
            dualBar(frac: fracB, color: palette.accentPrimary)

            Text(valueB)
                .font(.system(size: 11, weight: !aBetter ? .semibold : .regular, design: .monospaced))
                .foregroundStyle(!aBetter ? palette.accentPrimary : palette.inkPrimary)
                .frame(width: 96, alignment: .leading)
        }
    }

    private func dualBar(frac: Double, color: Color) -> some View {
        let clamped = max(0.05, min(1.0, frac))
        return GeometryReader { geo in
            ZStack(alignment: .leading) {
                Capsule().fill(palette.surfaceSubtle)
                Capsule()
                    .fill(color.opacity(0.85))
                    .frame(width: max(6, geo.size.width * clamped))
            }
        }
        .frame(height: 6)
    }

    private func normalizedLowerBetter(_ value: UInt64, other: UInt64) -> Double {
        let ceiling = max(1.0, Double(max(value, other)))
        let inverted = 1.0 - (Double(value) / (ceiling * 1.15))
        return max(0.15, min(1.0, inverted))
    }

    private func normalizedHigherBetter(_ value: Double, other: Double) -> Double {
        let ceiling = max(1.0, max(value, other))
        return max(0.12, min(1.0, value / ceiling))
    }
}

struct AiBenchmarkArmOutputCard: View {
    let title: String
    let accent: Color
    let result: AiBenchmarkProbeOutcome
    let isWinner: Bool
    let locale: String

    @Environment(\.plumePalette) private var palette

    private func t(_ key: String) -> String {
        AiBenchmarkLabL10n.string(key, localeCode: locale)
    }

    private func tf(_ key: String, _ args: CVarArg...) -> String {
        String(format: t(key), locale: Locale(identifier: locale), arguments: args)
    }

    var body: some View {
        let shape = PlumeMetrics.roundedShape(PlumeMetrics.radiusMd)
        return VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 6) {
                Circle().fill(accent).frame(width: 7, height: 7)
                Text(title)
                    .plumeFont(PlumeTypography.caption)
                    .fontWeight(.semibold)
                    .foregroundStyle(palette.inkPrimary)
                Text("\(AiBenchmarkLabEngine.formatProtocolLabel(result.protocolUsed, localeCode: locale)) · \(result.modelUsed)")
                    .plumeFont(PlumeTypography.keycap)
                    .foregroundStyle(palette.inkTertiary)
                    .lineLimit(1)
                    .truncationMode(.middle)
                Spacer()
                AiBenchmarkMetaPill(
                    text: "\(result.overallScore)/100",
                    tint: isWinner ? palette.accentSuccess : palette.inkSecondary,
                    bg: isWinner ? palette.accentSuccessSoft : palette.surfaceSubtle
                )
            }

            if !result.ok {
                Text(tf("result.error.prefix", result.error ?? "Unknown error"))
                    .plumeFont(PlumeTypography.caption)
                    .foregroundStyle(palette.accentDanger)
                    .textSelection(.enabled)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(8)
                    .background(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm).fill(palette.accentDangerSoft))
            } else {
                VStack(alignment: .leading, spacing: 3) {
                    Text(t("result.output.subject_label"))
                        .plumeFont(PlumeTypography.keycap)
                        .foregroundStyle(palette.inkTertiary)
                    Text(result.translatedSubject)
                        .plumeFont(PlumeTypography.caption)
                        .fontWeight(.semibold)
                        .foregroundStyle(palette.inkPrimary)
                        .textSelection(.enabled)
                }

                VStack(alignment: .leading, spacing: 3) {
                    Text(t("result.output.body_label"))
                        .plumeFont(PlumeTypography.keycap)
                        .foregroundStyle(palette.inkTertiary)
                    Text(result.translatedBody)
                        .plumeFont(PlumeTypography.caption)
                        .foregroundStyle(palette.inkSecondary)
                        .textSelection(.enabled)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .padding(8)
                        .background(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm).fill(palette.surfaceSubtle))
                }

                if !result.matchedTerms.isEmpty || !result.missedTerms.isEmpty {
                    ScrollView(.horizontal, showsIndicators: false) {
                        HStack(spacing: 5) {
                            ForEach(result.matchedTerms, id: \.self) { term in
                                termPill(text: term, matched: true)
                            }
                            ForEach(result.missedTerms, id: \.self) { term in
                                termPill(text: term, matched: false)
                            }
                        }
                    }
                }

                HStack(spacing: 5) {
                    Image(systemName: result.missingFacts.isEmpty ? "checkmark.shield.fill" : "exclamationmark.triangle.fill")
                        .font(.system(size: 11, weight: .semibold))
                        .foregroundStyle(result.missingFacts.isEmpty ? palette.accentSuccess : palette.accentDanger)
                    Text(
                        result.missingFacts.isEmpty
                            ? tf("result.pills.facts_ok", Int64(result.factsTotal))
                            : tf("result.pills.facts_missing", result.missingFacts.joined(separator: ", "))
                    )
                    .plumeFont(PlumeTypography.keycap)
                    .foregroundStyle(result.missingFacts.isEmpty ? palette.accentSuccess : palette.accentDanger)
                    .lineLimit(2)
                }
            }
        }
        .padding(11)
        .frame(maxWidth: .infinity, alignment: .topLeading)
        .background(shape.fill(palette.surfaceCard))
        .overlay(shape.strokeBorder(palette.borderSubtle, lineWidth: 1))
    }

    private func termPill(text: String, matched: Bool) -> some View {
        HStack(spacing: 3) {
            Image(systemName: matched ? "checkmark.circle.fill" : "xmark.circle.fill")
                .font(.system(size: 9.5, weight: .semibold))
            Text(text)
                .plumeFont(PlumeTypography.keycap)
                .lineLimit(1)
        }
        .foregroundStyle(matched ? palette.accentSuccess : palette.accentDanger)
        .padding(.horizontal, 6.5)
        .padding(.vertical, 2.5)
        .background(Capsule().fill(matched ? palette.accentSuccessSoft : palette.accentDangerSoft))
    }
}
