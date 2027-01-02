import AppKit
import PlumeAppCore
import PlumeClient
import PlumeModels
import PlumeProductivityKit
import SwiftUI

/// 820×620 Side-by-Side AI Provider & Translation Fidelity Live Benchmark Lab sheet.
package struct AiBenchmarkLabSheetView: View {
    @Bindable package var store: AppStore
    package let fetchedModels: [AiModelInfo]
    package let draftApiKey: String?
    package let onSnapshotUpdated: (AiBenchmarkLastRunSnapshot) -> Void
    package let onApplyWinner: () -> Void

    @Environment(\.dismiss) private var dismiss
    @Environment(\.plumePalette) private var palette
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    @State private var selectedSuite: AiBenchmarkSuitePreset = .saasContractEnZh
    @State private var customTargetLanguage: TranslationTargetLanguage = .zhHans
    @State private var customSubject: String = ""
    @State private var customBody: String = ""
    @State private var customGlossaryText: String = ""
    @State private var customFactsText: String = ""

    @State private var armA: AiBenchmarkArmConfig = AiBenchmarkArmConfig()
    @State private var armB: AiBenchmarkArmConfig = AiBenchmarkArmConfig(apiProtocol: .chatCompletions)
    @State private var didInitializeArms: Bool = false

    @State private var runningPhase: RunningPhase = .idle
    @State private var resultA: AiBenchmarkProbeOutcome? = nil
    @State private var resultB: AiBenchmarkProbeOutcome? = nil
    @State private var comparison: AiBenchmarkComparisonSummary? = nil
    @State private var statusNotice: String? = nil
    @State private var errorNotice: String? = nil

    private enum RunningPhase: Equatable {
        case idle
        case probingA
        case probingB

        var isRunning: Bool { self != .idle }
    }

    package init(
        store: AppStore,
        fetchedModels: [AiModelInfo],
        draftApiKey: String? = nil,
        onSnapshotUpdated: @escaping (AiBenchmarkLastRunSnapshot) -> Void = { _ in },
        onApplyWinner: @escaping () -> Void = {}
    ) {
        self.store = store
        self.fetchedModels = fetchedModels
        self.draftApiKey = draftApiKey
        self.onSnapshotUpdated = onSnapshotUpdated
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

    private var activeFixture: AiBenchmarkSuiteFixture {
        if selectedSuite == .custom {
            return AiBenchmarkSuiteFixture(
                preset: .custom,
                targetLanguage: customTargetLanguage.aiLanguageCode,
                tone: armA.tone,
                subject: customSubject,
                body: customBody,
                glossary: AiBenchmarkLabEngine.parseCustomGlossaryLines(customGlossaryText),
                expectedFacts: AiBenchmarkLabEngine.parseCustomFactsText(customFactsText)
            )
        }
        return AiBenchmarkLabEngine.fixture(for: selectedSuite)
    }

    private var canApplyWinner: Bool {
        guard let resultA, let resultB else { return false }
        return resultA.ok || resultB.ok
    }

    package var body: some View {
        VStack(spacing: 0) {
            headerBar
            Rectangle().fill(palette.borderSubtle).frame(height: 1)

            ScrollView {
                VStack(alignment: .leading, spacing: PlumeMetrics.space3) {
                    if isDemoActive && !store.settings.ai.enabled {
                        demoInfoBanner
                    }
                    if let errorNotice {
                        AiObservabilityNoticeBanner(text: errorNotice, isError: true)
                    } else if let statusNotice {
                        AiObservabilityNoticeBanner(text: statusNotice, isError: false)
                    }

                    suiteSelectorSection
                    armsConfigurationSection
                    resultsSection
                }
                .padding(PlumeMetrics.space4)
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)

            SettingsFooterBar {
                footerBarContent
            }
        }
        .frame(width: 820, height: 620)
        .background(palette.canvasDetail)
        .onAppear {
            initializeDefaultsIfNeeded()
        }
    }

    // MARK: - Header

    private var headerBar: some View {
        HStack(spacing: PlumeMetrics.space3) {
            ZStack {
                PlumeMetrics.roundedShape(PlumeMetrics.radiusSm + 1)
                    .fill(palette.accentAiSoft)
                PlumeMetrics.roundedShape(PlumeMetrics.radiusSm + 1)
                    .strokeBorder(palette.accentAi.opacity(palette.isDark ? 0.36 : 0.22), lineWidth: 1)
                Image(systemName: "gauge.with.dots.needle.67percent")
                    .font(.system(size: 14, weight: .semibold))
                    .foregroundStyle(palette.accentAi)
            }
            .frame(width: 30, height: 30)

            VStack(alignment: .leading, spacing: 2) {
                Text(t("sheet.title"))
                    .plumeFont(PlumeTypography.cardTitle)
                    .foregroundStyle(palette.inkPrimary)
                Text(t("sheet.subtitle"))
                    .plumeFont(PlumeTypography.caption)
                    .foregroundStyle(palette.inkSecondary)
                    .lineLimit(1)
            }

            Spacer(minLength: PlumeMetrics.space2)

            Button {
                swapArms()
            } label: {
                HStack(spacing: 4) {
                    Image(systemName: "arrow.left.arrow.right")
                        .font(.system(size: 10.5, weight: .semibold))
                    Text(t("arm.action.swap"))
                }
            }
            .buttonStyle(SettingsActionButtonStyle(variant: .secondary, compact: true))
            .focusEffectDisabled()
            .disabled(runningPhase.isRunning)

            Button(t("sheet.done")) {
                dismiss()
            }
            .buttonStyle(SettingsActionButtonStyle(variant: .secondary, compact: true))
            .focusEffectDisabled()
            .keyboardShortcut(.escape, modifiers: [])
        }
        .padding(.horizontal, PlumeMetrics.space4)
        .padding(.vertical, PlumeMetrics.space3)
        .background(palette.canvasList)
    }

    private var demoInfoBanner: some View {
        let shape = PlumeMetrics.roundedShape(PlumeMetrics.radiusSm)
        return HStack(spacing: PlumeMetrics.space2) {
            Image(systemName: "sparkles")
                .font(.system(size: 12, weight: .semibold))
                .foregroundStyle(palette.accentWarning)
            Text(t("sheet.demo_banner"))
                .plumeFont(PlumeTypography.caption)
                .foregroundStyle(palette.inkSecondary)
                .fixedSize(horizontal: false, vertical: true)
        }
        .padding(.horizontal, 11)
        .padding(.vertical, 8)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(shape.fill(palette.accentWarningSoft.opacity(0.65)))
        .overlay(shape.strokeBorder(palette.accentWarning.opacity(0.28), lineWidth: 1))
    }

    // MARK: - Suite Selector

    private var suiteSelectorSection: some View {
        VStack(alignment: .leading, spacing: PlumeMetrics.space2) {
            HStack {
                Text(t("suite.section_title"))
                    .plumeFont(PlumeTypography.sectionHeader)
                    .foregroundStyle(palette.inkSecondary)
                Spacer()
                let fx = activeFixture
                HStack(spacing: 6) {
                    AiBenchmarkMetaPill(
                        text: tf("suite.fixture.glossary_count", Int64(fx.glossary.count)),
                        tint: palette.accentAi,
                        bg: palette.accentAiSoft
                    )
                    AiBenchmarkMetaPill(
                        text: tf("suite.fixture.facts_count", Int64(fx.expectedFacts.count)),
                        tint: palette.accentPrimary,
                        bg: palette.accentPrimary.opacity(palette.isDark ? 0.18 : 0.10)
                    )
                }
            }

            HStack(spacing: PlumeMetrics.space2) {
                ForEach(AiBenchmarkSuitePreset.allCases) { preset in
                    suitePresetCard(preset)
                }
            }

            if selectedSuite == .custom {
                customSuiteEditor
            } else {
                fixturePreviewBar
            }
        }
    }

    private func suitePresetCard(_ preset: AiBenchmarkSuitePreset) -> some View {
        let isSelected = selectedSuite == preset
        let shape = PlumeMetrics.roundedShape(PlumeMetrics.radiusSm)
        return Button {
            withAnimation(PlumeMotion.adaptive(PlumeMotion.snappy, reduceMotion: reduceMotion)) {
                selectedSuite = preset
                statusNotice = nil
                errorNotice = nil
            }
        } label: {
            VStack(alignment: .leading, spacing: 4) {
                HStack(spacing: 5) {
                    Image(systemName: preset.sfSymbol)
                        .font(.system(size: 11, weight: .semibold))
                        .foregroundStyle(isSelected ? palette.accentAi : palette.inkSecondary)
                    Spacer(minLength: 0)
                    Text(preset.languagePairBadge)
                        .plumeFont(PlumeTypography.keycap)
                        .foregroundStyle(isSelected ? palette.accentAi : palette.inkTertiary)
                        .padding(.horizontal, 5)
                        .padding(.vertical, 1.5)
                        .background(Capsule().fill(isSelected ? palette.accentAiSoft : palette.surfaceSubtle))
                }

                Text(preset.localizedTitle(localeCode: locale))
                    .plumeFont(PlumeTypography.caption)
                    .fontWeight(.semibold)
                    .foregroundStyle(palette.inkPrimary)
                    .lineLimit(1)

                Text(preset.localizedSubtitle(localeCode: locale))
                    .plumeFont(PlumeTypography.keycap)
                    .foregroundStyle(palette.inkTertiary)
                    .lineLimit(1)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.horizontal, 9)
            .padding(.vertical, 8)
            .background(shape.fill(isSelected ? palette.surfaceCard : palette.surfaceSubtle.opacity(0.75)))
            .overlay(
                shape.strokeBorder(
                    isSelected ? palette.accentAi.opacity(0.55) : palette.borderSubtle,
                    lineWidth: isSelected ? 1.25 : 1
                )
            )
        }
        .buttonStyle(PlumePressButtonStyle(pressedScale: 0.985))
        .focusEffectDisabled()
    }

    private var fixturePreviewBar: some View {
        let fx = activeFixture
        let shape = PlumeMetrics.roundedShape(PlumeMetrics.radiusSm)
        return VStack(alignment: .leading, spacing: 4) {
            Text(fx.subject)
                .plumeFont(PlumeTypography.caption)
                .fontWeight(.semibold)
                .foregroundStyle(palette.inkPrimary)
                .lineLimit(1)
            Text(fx.body.replacingOccurrences(of: "\n", with: " "))
                .plumeFont(PlumeTypography.timestamp)
                .foregroundStyle(palette.inkSecondary)
                .lineLimit(2)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.horizontal, 10)
        .padding(.vertical, 7)
        .background(shape.fill(palette.surfaceSubtle))
        .overlay(shape.strokeBorder(palette.borderSubtle, lineWidth: 1))
    }

    private var customSuiteEditor: some View {
        let shape = PlumeMetrics.roundedShape(PlumeMetrics.radiusSm)
        return VStack(alignment: .leading, spacing: PlumeMetrics.space2) {
            HStack(spacing: PlumeMetrics.space2) {
                VStack(alignment: .leading, spacing: 3) {
                    Text(t("suite.custom.subject"))
                        .plumeFont(PlumeTypography.keycap)
                        .foregroundStyle(palette.inkTertiary)
                    SettingsInputField(placeholder: t("suite.custom.subject"), text: $customSubject)
                }

                VStack(alignment: .leading, spacing: 3) {
                    Text(t("suite.custom.target_lang"))
                        .plumeFont(PlumeTypography.keycap)
                        .foregroundStyle(palette.inkTertiary)
                    Picker("", selection: $customTargetLanguage) {
                        ForEach(TranslationTargetLanguage.allCases) { lang in
                            Text(lang.nativeName).tag(lang)
                        }
                    }
                    .labelsHidden()
                    .frame(width: 145)
                }
            }

            HStack(alignment: .top, spacing: PlumeMetrics.space2) {
                VStack(alignment: .leading, spacing: 3) {
                    Text(t("suite.custom.body"))
                        .plumeFont(PlumeTypography.keycap)
                        .foregroundStyle(palette.inkTertiary)
                    TextEditor(text: $customBody)
                        .font(.system(size: 11.5))
                        .scrollContentBackground(.hidden)
                        .padding(6)
                        .frame(height: 62)
                        .background(shape.fill(palette.surfaceCard))
                        .overlay(shape.strokeBorder(palette.borderSubtle, lineWidth: 1))
                }
                .frame(maxWidth: .infinity)

                VStack(alignment: .leading, spacing: 3) {
                    Text(t("suite.custom.glossary"))
                        .plumeFont(PlumeTypography.keycap)
                        .foregroundStyle(palette.inkTertiary)
                    TextEditor(text: $customGlossaryText)
                        .font(.system(size: 11, design: .monospaced))
                        .scrollContentBackground(.hidden)
                        .padding(6)
                        .frame(height: 62)
                        .background(shape.fill(palette.surfaceCard))
                        .overlay(shape.strokeBorder(palette.borderSubtle, lineWidth: 1))
                }
                .frame(width: 240)
            }

            VStack(alignment: .leading, spacing: 3) {
                Text(t("suite.custom.facts"))
                    .plumeFont(PlumeTypography.keycap)
                    .foregroundStyle(palette.inkTertiary)
                SettingsInputField(placeholder: "$12,800, 2026-06-20, v2.4", text: $customFactsText)
            }
        }
        .padding(10)
        .background(shape.fill(palette.surfaceSubtle))
        .overlay(shape.strokeBorder(palette.borderSubtle, lineWidth: 1))
    }

    // MARK: - Arm A vs Arm B Configuration

    private var armsConfigurationSection: some View {
        VStack(spacing: PlumeMetrics.space2) {
            HStack(alignment: .top, spacing: PlumeMetrics.space3) {
                armConfigCard(
                    title: t("arm.a.title"),
                    accent: palette.accentAi,
                    arm: $armA,
                    isWinner: comparison?.winner == .armA
                )
                armConfigCard(
                    title: t("arm.b.title"),
                    accent: palette.accentPrimary,
                    arm: $armB,
                    isWinner: comparison?.winner == .armB
                )
            }

            HStack {
                Spacer()
                Button {
                    Task { await runAbBenchmark() }
                } label: {
                    HStack(spacing: 6) {
                        if runningPhase.isRunning {
                            ProgressView()
                                .controlSize(.small)
                            Text(runningPhase == .probingA ? t("arm.action.running_a") : t("arm.action.running_b"))
                        } else {
                            Image(systemName: "play.fill")
                                .font(.system(size: 10.5, weight: .semibold))
                            Text(t("arm.action.run_ab"))
                        }
                    }
                }
                .buttonStyle(SettingsActionButtonStyle(variant: .primary))
                .focusEffectDisabled()
                .disabled(runningPhase.isRunning || activeFixture.body.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                Spacer()
            }
        }
    }

    private func armConfigCard(
        title: String,
        accent: Color,
        arm: Binding<AiBenchmarkArmConfig>,
        isWinner: Bool
    ) -> some View {
        let shape = PlumeMetrics.roundedShape(PlumeMetrics.radiusMd)
        return VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 6) {
                Circle()
                    .fill(accent)
                    .frame(width: 8, height: 8)
                Text(title)
                    .plumeFont(PlumeTypography.callout)
                    .fontWeight(.semibold)
                    .foregroundStyle(palette.inkPrimary)
                Spacer()
                if isWinner {
                    AiBenchmarkMetaPill(
                        text: t("result.badge.winner"),
                        tint: palette.accentSuccess,
                        bg: palette.accentSuccessSoft
                    )
                }
            }

            HStack(spacing: PlumeMetrics.space2) {
                Text(t("arm.field.protocol"))
                    .plumeFont(PlumeTypography.caption)
                    .foregroundStyle(palette.inkSecondary)
                    .frame(width: 68, alignment: .leading)
                Picker("", selection: arm.apiProtocol) {
                    ForEach(OpenAiProtocol.allCases) { proto in
                        Text(proto.localizedTitle(localeCode: locale)).tag(proto)
                    }
                }
                .labelsHidden()
                .frame(maxWidth: .infinity)
            }

            HStack(spacing: PlumeMetrics.space2) {
                Text(t("arm.field.model"))
                    .plumeFont(PlumeTypography.caption)
                    .foregroundStyle(palette.inkSecondary)
                    .frame(width: 68, alignment: .leading)
                HStack(spacing: 4) {
                    SettingsInputField(placeholder: t("arm.field.model_placeholder"), text: arm.model)
                    if !fetchedModels.isEmpty {
                        Menu {
                            ForEach(fetchedModels) { model in
                                Button(model.id) {
                                    arm.model.wrappedValue = model.id
                                }
                            }
                        } label: {
                            Image(systemName: "chevron.down.circle")
                                .font(.system(size: 13))
                                .foregroundStyle(palette.inkSecondary)
                        }
                        .menuStyle(.borderlessButton)
                        .fixedSize()
                    }
                }
            }

            HStack(spacing: PlumeMetrics.space2) {
                Text(t("arm.field.reasoning"))
                    .plumeFont(PlumeTypography.caption)
                    .foregroundStyle(palette.inkSecondary)
                    .frame(width: 68, alignment: .leading)
                Picker("", selection: arm.reasoningEffort) {
                    ForEach(ReasoningEffort.allCases) { effort in
                        Text(effort.localizedTitle(localeCode: locale)).tag(effort)
                    }
                }
                .labelsHidden()
                .frame(maxWidth: .infinity)

                Picker("", selection: arm.tone) {
                    ForEach(AiBenchmarkLabEngine.availableTones, id: \.self) { tone in
                        Text(t("arm.tone.\(tone)")).tag(tone)
                    }
                }
                .labelsHidden()
                .frame(width: 108)
            }
        }
        .padding(11)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(shape.fill(palette.surfaceCard))
        .overlay(
            shape.strokeBorder(
                isWinner ? palette.accentSuccess.opacity(0.55) : palette.borderSubtle,
                lineWidth: isWinner ? 1.25 : 1
            )
        )
    }

    // MARK: - Results & Visual Comparison

    @ViewBuilder
    private var resultsSection: some View {
        if let resultA, let resultB, let comparison {
            AiBenchmarkWinnerBanner(
                comparison: comparison,
                isDemo: resultA.isDemoSimulated || resultB.isDemoSimulated,
                locale: locale
            )
            AiBenchmarkMetricsComparisonCard(resultA: resultA, resultB: resultB, locale: locale)
            HStack(alignment: .top, spacing: PlumeMetrics.space3) {
                AiBenchmarkArmOutputCard(
                    title: t("arm.a.title"),
                    accent: palette.accentAi,
                    result: resultA,
                    isWinner: comparison.winner == .armA,
                    locale: locale
                )
                AiBenchmarkArmOutputCard(
                    title: t("arm.b.title"),
                    accent: palette.accentPrimary,
                    result: resultB,
                    isWinner: comparison.winner == .armB,
                    locale: locale
                )
            }
        } else {
            let shape = PlumeMetrics.roundedShape(PlumeMetrics.radiusMd)
            VStack(spacing: 6) {
                Image(systemName: "chart.bar.doc.horizontal")
                    .font(.system(size: 22))
                    .foregroundStyle(palette.inkTertiary)
                Text(t("result.empty.title"))
                    .plumeFont(PlumeTypography.callout)
                    .fontWeight(.semibold)
                    .foregroundStyle(palette.inkPrimary)
                Text(t("result.empty.subtitle"))
                    .plumeFont(PlumeTypography.caption)
                    .foregroundStyle(palette.inkSecondary)
                    .multilineTextAlignment(.center)
                    .frame(maxWidth: 480)
            }
            .frame(maxWidth: .infinity)
            .padding(.vertical, 26)
            .padding(.horizontal, 16)
            .background(shape.fill(palette.surfaceSubtle))
            .overlay(shape.strokeBorder(palette.borderSubtle, lineWidth: 1))
        }
    }

    // MARK: - Footer

    @ViewBuilder
    private var footerBarContent: some View {
        if runningPhase.isRunning {
            ProgressView().controlSize(.small)
            Text(t("footer.status.probing"))
                .plumeFont(PlumeTypography.caption)
                .foregroundStyle(palette.inkSecondary)
        } else {
            Text(t("footer.status.ready"))
                .plumeFont(PlumeTypography.caption)
                .foregroundStyle(palette.inkTertiary)
                .lineLimit(1)
                .truncationMode(.tail)
        }

        Spacer(minLength: PlumeMetrics.space2)

        Button {
            copyMarkdownReport()
        } label: {
            HStack(spacing: 5) {
                Image(systemName: "doc.on.doc")
                    .font(.system(size: 11, weight: .medium))
                Text(t("footer.copy_report"))
            }
        }
        .buttonStyle(SettingsActionButtonStyle(variant: .secondary))
        .focusEffectDisabled()
        .disabled(resultA == nil || resultB == nil || comparison == nil)

        Button {
            applyWinningArm()
        } label: {
            HStack(spacing: 5) {
                Image(systemName: "checkmark.seal.fill")
                    .font(.system(size: 11, weight: .semibold))
                Text(t("footer.apply_winner"))
            }
        }
        .buttonStyle(SettingsActionButtonStyle(variant: .primary))
        .focusEffectDisabled()
        .disabled(!canApplyWinner)
    }

    // MARK: - Actions

    private func initializeDefaultsIfNeeded() {
        guard !didInitializeArms else { return }
        didInitializeArms = true
        let pair = AiBenchmarkLabEngine.defaultArmPair(from: store.settings.ai, fetchedModels: fetchedModels)
        armA = pair.armA
        armB = pair.armB
        let customFixture = AiBenchmarkLabEngine.fixture(for: .custom)
        customTargetLanguage = TranslationTargetLanguage.from(code: customFixture.targetLanguage)
        customSubject = customFixture.subject
        customBody = customFixture.body
        customGlossaryText = AiBenchmarkLabEngine.formatGlossaryForEditor(customFixture.glossary)
        customFactsText = customFixture.expectedFacts.joined(separator: ", ")
    }

    private func swapArms() {
        withAnimation(PlumeMotion.adaptive(PlumeMotion.snappy, reduceMotion: reduceMotion)) {
            let tmp = armA
            armA = armB
            armB = tmp
            let tmpRes = resultA
            resultA = resultB
            resultB = tmpRes
            if let rA = resultA, let rB = resultB {
                comparison = AiBenchmarkLabEngine.compare(
                    armA: armA,
                    resultA: rA,
                    armB: armB,
                    resultB: rB,
                    localeCode: locale
                )
            }
        }
    }

    private func runAbBenchmark() async {
        guard !runningPhase.isRunning else { return }
        statusNotice = nil
        errorNotice = nil
        let fixture = activeFixture

        runningPhase = .probingA
        defer { runningPhase = .idle }

        do {
            let probeA = try await store.client.aiBenchmarkProbe(
                configOverride: store.settings.ai,
                apiKeyPlaintext: draftApiKey,
                protocolOverride: armA.apiProtocol,
                modelOverride: armA.model,
                reasoningEffortOverride: armA.reasoningEffort,
                targetLanguage: fixture.targetLanguage,
                tone: armA.tone,
                sampleSubject: fixture.subject,
                sampleBody: fixture.body,
                glossary: fixture.glossary,
                expectedFacts: fixture.expectedFacts
            )
            let outcomeA = probeA.asOutcome
            resultA = outcomeA

            runningPhase = .probingB
            let probeB = try await store.client.aiBenchmarkProbe(
                configOverride: store.settings.ai,
                apiKeyPlaintext: draftApiKey,
                protocolOverride: armB.apiProtocol,
                modelOverride: armB.model,
                reasoningEffortOverride: armB.reasoningEffort,
                targetLanguage: fixture.targetLanguage,
                tone: armB.tone,
                sampleSubject: fixture.subject,
                sampleBody: fixture.body,
                glossary: fixture.glossary,
                expectedFacts: fixture.expectedFacts
            )
            let outcomeB = probeB.asOutcome
            resultB = outcomeB

            let summary = AiBenchmarkLabEngine.compare(
                armA: armA,
                resultA: outcomeA,
                armB: armB,
                resultB: outcomeB,
                localeCode: locale
            )
            comparison = summary

            if let snapshot = AiBenchmarkLabEngine.buildSnapshot(
                suite: selectedSuite,
                armA: armA,
                resultA: outcomeA,
                armB: armB,
                resultB: outcomeB,
                comparison: summary
            ) {
                AiBenchmarkSnapshotStore.save(snapshot, isDemo: isDemoActive)
                onSnapshotUpdated(snapshot)
            }
        } catch {
            errorNotice = tf("result.error.prefix", error.localizedDescription)
        }
    }

    private func applyWinningArm() {
        guard let comparison else { return }
        let winningArm = comparison.winner == .armB ? armB : armA
        let trimmedModel = winningArm.model.trimmingCharacters(in: .whitespacesAndNewlines)

        store.settings.ai.apiProtocol = winningArm.apiProtocol
        if !trimmedModel.isEmpty {
            if store.settings.ai.backend == .api {
                store.settings.ai.model = trimmedModel
            } else {
                store.settings.ai.cliModel = trimmedModel
            }
        }
        store.settings.ai.reasoningEffort = winningArm.reasoningEffort
        onApplyWinner()

        let protoLabel = AiBenchmarkLabEngine.formatProtocolLabel(winningArm.apiProtocol.rawValue, localeCode: locale)
        let modelDisplay = trimmedModel.isEmpty ? store.settings.ai.model : trimmedModel
        statusNotice = tf("footer.applied_notice", protoLabel, modelDisplay, winningArm.reasoningEffort.rawValue)
        errorNotice = nil
    }

    private func copyMarkdownReport() {
        guard let resultA, let resultB, let comparison else { return }
        let report = AiBenchmarkLabEngine.exportMarkdownReport(
            suite: selectedSuite,
            subject: activeFixture.subject,
            armA: armA,
            resultA: resultA,
            armB: armB,
            resultB: resultB,
            comparison: comparison,
            localeCode: locale
        )
        NSPasteboard.general.clearContents()
        NSPasteboard.general.setString(report, forType: .string)
        statusNotice = t("footer.copied_notice")
        errorNotice = nil
    }
}
