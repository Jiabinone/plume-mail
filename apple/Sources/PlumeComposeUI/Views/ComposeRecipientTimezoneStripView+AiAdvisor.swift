import Foundation
import PlumeAppCore
import PlumeClient
import PlumeComposeKit
import PlumeModels
import SwiftUI

extension ComposeRecipientTimezoneStripView {
    var effectiveDemoMode: Bool {
        isDemoMode || CommandLine.arguments.contains("--demo")
    }

    func resolvedAdvisory(for eval: RecipientTimezoneEvaluation) -> ComposeTimezoneAiAdvisory {
        let baseline = ComposeTimezoneAiEngine.buildHeuristicAdvisory(
            evaluation: eval,
            subject: composeSubject,
            body: composeBody,
            preferredLanguage: aiState.preferredLanguage,
            tone: aiState.tone,
            placement: aiState.placement,
            referenceDate: nowTick,
            userLocaleCode: localeCode
        )

        if let cached = aiState.advisory,
           cached.tone == aiState.tone,
           cached.placement == aiState.placement,
           cached.effectiveTargetLanguage == baseline.effectiveTargetLanguage,
           cached.culturalNotes.count == baseline.culturalNotes.count,
           !cached.isOfflineHeuristic {
            return cached
        }
        return baseline
    }

    // MARK: - Trigger Button & Containers

    @ViewBuilder
    func aiEtiquetteTriggerButton(_ eval: RecipientTimezoneEvaluation) -> some View {
        let pillShape = PlumeMetrics.roundedShape(PlumeMetrics.radiusPill)
        let hasImpact = eval.entries.contains(where: \.needsHint)
        let isActive = showAiEtiquetteDrawer
        let fg: Color = (isActive || hasImpact) ? palette.accentAi : palette.inkSecondary
        let bg: Color = isActive ? palette.accentAiSoft : (hasImpact ? palette.accentAiSoft.opacity(0.65) : palette.surfaceSubtle)
        let border: Color = (isActive || hasImpact)
            ? palette.accentAi.opacity(palette.isDark ? 0.42 : 0.30)
            : palette.borderStrong.opacity(palette.isDark ? 0.68 : 0.55)

        Button {
            let nextOpen = !showAiEtiquetteDrawer
            PlumeMotion.perform(PlumeMotion.snappy, reduceMotion: reduceMotion) {
                showAiEtiquetteDrawer = nextOpen
            }
            if nextOpen {
                Task {
                    await runAiEtiquetteAdvisor(eval: eval, forceRefresh: false)
                }
            }
        } label: {
            HStack(spacing: 4) {
                Image(systemName: "sparkles")
                    .font(.system(size: 10, weight: .semibold))
                    .foregroundStyle(palette.accentAi)

                Text(ComposeTimezoneAiL10n.string("tz_ai.trigger.label", localeCode: localeCode))
                    .plumeFont(PlumeTypography.caption)
                    .fontWeight(.semibold)
                    .foregroundStyle(fg)
                    .lineLimit(1)

                Image(systemName: showAiEtiquetteDrawer ? "chevron.up" : "chevron.down")
                    .font(.system(size: 8.5, weight: .semibold))
                    .foregroundStyle(palette.inkTertiary)
            }
            .padding(.horizontal, 7.5)
            .padding(.vertical, 3.5)
            .background(pillShape.fill(bg))
            .overlay(pillShape.strokeBorder(border, lineWidth: 1))
            .contentShape(pillShape)
        }
        .buttonStyle(PlumePressButtonStyle(pressedScale: 0.96))
        .focusEffectDisabled()
        .fixedSize()
        .help(ComposeTimezoneAiL10n.string("tz_ai.trigger.help", localeCode: localeCode))
    }

    @ViewBuilder
    func aiEtiquetteDrawerContainer(_ eval: RecipientTimezoneEvaluation) -> some View {
        if showAiEtiquetteDrawer {
            let advisory = resolvedAdvisory(for: eval)
            ComposeTimezoneAiDrawerView(
                advisory: advisory,
                localeCode: localeCode,
                isRunning: aiState.isRunning,
                preferredLanguage: $aiState.preferredLanguage,
                tone: $aiState.tone,
                placement: $aiState.placement,
                showSecondaryBilingual: $aiState.showSecondaryBilingual,
                canInsertToDraft: onInsertCourtesyNote != nil,
                onRefresh: {
                    Task {
                        await runAiEtiquetteAdvisor(eval: eval, forceRefresh: true)
                    }
                },
                onOpenStudio: {
                    showAiEtiquetteStudio = true
                    Task {
                        await runAiEtiquetteAdvisor(eval: eval, forceRefresh: false)
                    }
                },
                onScheduleWindow: { option in
                    applyRecommendedWindow(option)
                },
                onInsertNote: { text, targetPlacement in
                    insertCourtesyNoteIntoDraft(text, placement: targetPlacement)
                },
                onCollapse: {
                    showAiEtiquetteDrawer = false
                }
            )
            .transition(PlumeMotion.revealTransition(edge: .top, reduceMotion: reduceMotion))
            .onChange(of: aiState.preferredLanguage) { _, _ in
                Task { await runAiEtiquetteAdvisor(eval: eval, forceRefresh: false) }
            }
            .onChange(of: aiState.tone) { _, _ in
                Task { await runAiEtiquetteAdvisor(eval: eval, forceRefresh: false) }
            }
            .onChange(of: aiState.placement) { _, _ in
                Task { await runAiEtiquetteAdvisor(eval: eval, forceRefresh: false) }
            }
        }
    }

    @ViewBuilder
    func aiEtiquetteStudioSheet(_ eval: RecipientTimezoneEvaluation) -> some View {
        let advisory = resolvedAdvisory(for: eval)
        ComposeTimezoneAiStudioSheetView(
            store: store,
            evaluation: eval,
            advisory: advisory,
            localeCode: localeCode,
            isDemoActive: effectiveDemoMode,
            isRunning: aiState.isRunning,
            preferredLanguage: $aiState.preferredLanguage,
            tone: $aiState.tone,
            placement: $aiState.placement,
            onRefreshAi: {
                Task {
                    await runAiEtiquetteAdvisor(eval: eval, forceRefresh: true)
                }
            },
            onApplyDemoRegions: {
                tzStore.applyDemoSeedOverrides(now: nowTick)
                onApplyDemoRecipients?(ComposeTimezoneAiEngine.makeDemoRecipientsLine(localeCode: localeCode))
                storeRevision += 1
            },
            onScheduleWindow: { option in
                applyRecommendedWindow(option)
            },
            onInsertDraft: { text, targetPlacement in
                insertCourtesyNoteIntoDraft(text, placement: targetPlacement)
            }
        )
        .plumeThemeScope()
        .onChange(of: aiState.preferredLanguage) { _, _ in
            Task { await runAiEtiquetteAdvisor(eval: eval, forceRefresh: false) }
        }
        .onChange(of: aiState.tone) { _, _ in
            Task { await runAiEtiquetteAdvisor(eval: eval, forceRefresh: false) }
        }
        .onChange(of: aiState.placement) { _, _ in
            Task { await runAiEtiquetteAdvisor(eval: eval, forceRefresh: false) }
        }
    }

    // MARK: - Actions & Live AI Orchestration

    func applyRecommendedWindow(_ option: ComposeTimezoneWindowOption) {
        guard !option.isImmediate else { return }
        onScheduleAt(option.targetDate)
    }

    func insertCourtesyNoteIntoDraft(_ text: String, placement: ComposeTimezonePlacement) {
        let cleaned = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !cleaned.isEmpty else { return }
        onInsertCourtesyNote?(cleaned, placement)
    }

    @MainActor
    func runAiEtiquetteAdvisor(eval: RecipientTimezoneEvaluation, forceRefresh: Bool) async {
        let baseline = ComposeTimezoneAiEngine.buildHeuristicAdvisory(
            evaluation: eval,
            subject: composeSubject,
            body: composeBody,
            preferredLanguage: aiState.preferredLanguage,
            tone: aiState.tone,
            placement: aiState.placement,
            referenceDate: nowTick,
            userLocaleCode: localeCode
        )
        aiState.advisory = baseline
        aiState.errorMessage = nil

        guard let store else { return }
        let isAiEnabled = store.settings.ai.enabled
        let isLocalEndpoint = store.settings.ai.isLocalEndpoint
        let isCloudBlocked = store.composeTranslateLocalOnly && isAiEnabled && !isLocalEndpoint
        guard isAiEnabled, !isCloudBlocked, !eval.entries.isEmpty else { return }

        let key = ComposeTimezoneAiEngine.cacheKey(
            evaluation: eval,
            targetLanguage: baseline.effectiveTargetLanguage,
            tone: aiState.tone,
            placement: aiState.placement,
            subject: composeSubject,
            body: composeBody,
            userLocaleCode: localeCode
        )

        if !forceRefresh,
           let cachedJson = try? await store.client.getTranslationCache(key: key),
           let data = cachedJson.data(using: .utf8),
           let decoded = try? JSONDecoder().decode(ComposeTimezoneAiAdvisory.self, from: data) {
            aiState.advisory = decoded
            return
        }

        aiState.isRunning = true
        defer { aiState.isRunning = false }

        let glossary = ComposeTimezoneAiEngine.buildTranslationGlossary(from: eval, referenceDate: nowTick)
        let subjectHint = composeSubject.trimmingCharacters(in: .whitespacesAndNewlines)
        let bodyContext = subjectHint.isEmpty
            ? baseline.courtesyNoteBackTranslation
            : "Email Subject Context: \(subjectHint)\n\nCourtesy Note to Polish & Localize:\n\(baseline.courtesyNoteBackTranslation)"

        do {
            let translated = try await store.client.aiTranslateText(
                subject: subjectHint.isEmpty ? "Cross-Timezone Courtesy Note" : subjectHint,
                body: bodyContext,
                targetLanguage: baseline.effectiveTargetLanguage.aiLanguageCode,
                tone: aiState.tone.aiToneInstruction,
                glossary: glossary
            )

            let polishedTarget = translated.translatedBody.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !polishedTarget.isEmpty else { return }

            let userLangCode = AppLanguage.from(code: localeCode) == .zhHans ? "zh-CN" : "en"
            var backTranslated = polishedTarget
            if baseline.effectiveTargetLanguage.aiLanguageCode != userLangCode {
                if let bt = try? await store.client.aiTranslateText(
                    subject: "",
                    body: polishedTarget,
                    targetLanguage: userLangCode,
                    tone: "accurate literal verification",
                    glossary: glossary
                ) {
                    let trimmedBt = bt.translatedBody.trimmingCharacters(in: .whitespacesAndNewlines)
                    if !trimmedBt.isEmpty {
                        backTranslated = trimmedBt
                    }
                }
            } else {
                backTranslated = baseline.courtesyNoteBackTranslation
            }

            let guardReport = ComposeTimezoneAiEngine.evaluateFactGuard(
                anchors: baseline.factGuard.requiredAnchors,
                against: [polishedTarget, backTranslated]
            )

            var upgraded = baseline
            upgraded.courtesyNoteTarget = polishedTarget
            upgraded.courtesyNoteBackTranslation = backTranslated
            upgraded.factGuard = guardReport
            upgraded.isOfflineHeuristic = false
            upgraded.generatedAt = Date()

            aiState.advisory = upgraded

            if let encodedData = try? JSONEncoder().encode(upgraded),
               let encodedJson = String(data: encodedData, encoding: .utf8) {
                try? await store.client.setTranslationCache(key: key, contentJson: encodedJson)
            }
        } catch {
            aiState.errorMessage = error.localizedDescription
        }
    }
}
