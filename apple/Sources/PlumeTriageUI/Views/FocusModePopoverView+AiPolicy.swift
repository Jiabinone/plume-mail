import PlumeAppCore
import PlumeClient
import PlumeModels
import PlumeTriageKit
import SwiftUI

extension FocusModePopoverView {
    var isAiDemoMode: Bool {
        store.isDemoMode || store.launchDemoMode || CommandLine.arguments.contains("--demo")
    }

    var currentVipEmails: Set<String> {
        var result: Set<String> = []
        for (addr, pref) in store.senderPreferencesByAddress where pref.isVip == true {
            result.insert(SenderPreference.normalizedAddress(addr))
        }
        for msg in store.messages where msg.isVip {
            result.insert(SenderPreference.normalizedAddress(msg.from.address))
        }
        return result
    }

    var quickSimulationPreview: FocusBreakthroughSimulationReport {
        let targetLang = TranslationTargetLanguage.from(code: localeCode)
        if isAiDemoMode {
            let liveScan = FocusPolicyAiEngine.localHeuristicSimulation(
                messages: store.messages,
                blueprint: aiActiveBlueprint,
                currentConfig: controller.config,
                vipEmails: currentVipEmails,
                targetLanguage: targetLang,
                localeCode: localeCode
            )
            if liveScan.edgeCaseRiskCount > 0 {
                return liveScan
            }
            return FocusPolicyAiEngine.demoSimulationReport(
                localeCode: localeCode,
                targetLanguage: targetLang,
                existingMessages: store.messages
            )
        }
        return FocusPolicyAiEngine.localHeuristicSimulation(
            messages: store.messages,
            blueprint: aiActiveBlueprint,
            currentConfig: controller.config,
            vipEmails: currentVipEmails,
            targetLanguage: targetLang,
            localeCode: localeCode
        )
    }

    var aiPolicyArchitectEntryStrip: some View {
        FocusPolicyAiEntryStripCard(
            controller: controller,
            store: store,
            localeCode: localeCode,
            isDemoMode: isAiDemoMode,
            quickSimulation: quickSimulationPreview,
            showQuickDrawer: $showAiQuickDrawer,
            activeBlueprint: $aiActiveBlueprint,
            undoSnapshot: $aiUndoSnapshot,
            onApplyBlueprint: { blueprint, label in
                applyAiPolicyBlueprint(blueprint, label: label)
            },
            onRevertBlueprint: {
                revertAiPolicyBlueprint()
            },
            onOpenStudio: { tab in
                aiStudioInitialTab = tab
                showAiPolicyStudio = true
            }
        )
    }

    var aiPolicyStudioSheet: some View {
        FocusPolicyAiStudioSheetView(
            controller: controller,
            store: store,
            localeCode: localeCode,
            initialTab: aiStudioInitialTab,
            activeBlueprint: $aiActiveBlueprint,
            undoSnapshot: $aiUndoSnapshot,
            onApplyBlueprint: { blueprint, label in
                applyAiPolicyBlueprint(blueprint, label: label)
            },
            onRevertBlueprint: {
                revertAiPolicyBlueprint()
            },
            onOpenMessage: { messageId in
                showAiPolicyStudio = false
                onOpenMessage(messageId)
            }
        )
    }

    func applyAiPolicyBlueprint(_ blueprint: FocusAiPolicyBlueprint, label: String) {
        aiUndoSnapshot = FocusConfigSnapshot(
            previousConfig: controller.config,
            previousPreset: controller.activeSession?.preset,
            capturedAt: Date(),
            label: label
        )
        controller.config = blueprint.asFocusModeConfig()
        aiActiveBlueprint = blueprint
        store.showActionToast(
            FocusPolicyAiL10n.string("focus_policy_ai.architect.toast_applied", localeCode: localeCode)
        )
    }

    func revertAiPolicyBlueprint() {
        guard let snapshot = aiUndoSnapshot else { return }
        controller.config = snapshot.previousConfig
        aiUndoSnapshot = nil
        store.showActionToast(
            FocusPolicyAiL10n.string("focus_policy_ai.architect.toast_reverted", localeCode: localeCode)
        )
    }
}

/// Compact entry strip rendered inside the 368px `FocusModePopoverView` with live breakthrough risk indicator,
/// collapsible `FocusPolicyAiDrawerView`, and direct "Open AI Studio" launcher.
private struct FocusPolicyAiEntryStripCard: View {
    @Bindable var controller: FocusModeController
    @Bindable var store: AppStore
    let localeCode: String
    let isDemoMode: Bool
    let quickSimulation: FocusBreakthroughSimulationReport
    @Binding var showQuickDrawer: Bool
    @Binding var activeBlueprint: FocusAiPolicyBlueprint?
    @Binding var undoSnapshot: FocusConfigSnapshot?
    let onApplyBlueprint: (FocusAiPolicyBlueprint, String) -> Void
    let onRevertBlueprint: () -> Void
    let onOpenStudio: (FocusPolicyAiStudioTab) -> Void

    @Environment(\.plumePalette) private var palette
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private func t(_ key: String) -> String {
        FocusPolicyAiL10n.string(key, localeCode: localeCode)
    }

    private func tf(_ key: String, _ args: CVarArg...) -> String {
        let pattern = t(key)
        let resolved = FocusPolicyAiL10n.resolvedLocaleCode(from: localeCode)
        return String(format: pattern, locale: Locale(identifier: resolved), arguments: args)
    }

    var body: some View {
        let shape = PlumeMetrics.roundedShape(PlumeMetrics.radiusMd)
        VStack(alignment: .leading, spacing: PlumeMetrics.space2) {
            HStack(spacing: 6) {
                Image(systemName: "sparkles")
                    .font(.system(size: 11.5, weight: .semibold))
                    .foregroundStyle(palette.accentAi)

                Text(t("focus_policy_ai.entry.title"))
                    .plumeFont(PlumeTypography.callout)
                    .fontWeight(.semibold)
                    .foregroundStyle(palette.inkPrimary)
                    .lineLimit(1)

                Spacer(minLength: 4)

                if quickSimulation.edgeCaseRiskCount > 0 {
                    Button {
                        onOpenStudio(.simulator)
                    } label: {
                        HStack(spacing: 3) {
                            Image(systemName: "exclamationmark.triangle.fill")
                                .font(.system(size: 9, weight: .semibold))
                            Text(tf("focus_policy_ai.entry.risk_pill", Int64(quickSimulation.edgeCaseRiskCount)))
                                .font(.system(size: 10, weight: .semibold))
                                .monospacedDigit()
                        }
                        .foregroundStyle(palette.accentWarning)
                        .padding(.horizontal, 6)
                        .padding(.vertical, 2)
                        .background(Capsule().fill(palette.accentWarningSoft))
                        .overlay(
                            Capsule().strokeBorder(palette.accentWarning.opacity(0.35), lineWidth: 0.75)
                        )
                    }
                    .buttonStyle(PlumePressButtonStyle())
                    .focusEffectDisabled()
                } else {
                    Text(t("focus_policy_ai.entry.safe_pill"))
                        .font(.system(size: 10, weight: .semibold))
                        .foregroundStyle(palette.accentSuccess)
                        .padding(.horizontal, 6)
                        .padding(.vertical, 2)
                        .background(Capsule().fill(palette.accentSuccessSoft))
                }
            }

            Text(t("focus_policy_ai.entry.subtitle"))
                .plumeFont(PlumeTypography.timestamp)
                .foregroundStyle(palette.inkSecondary)
                .lineLimit(2)
                .fixedSize(horizontal: false, vertical: true)

            HStack(spacing: 6) {
                Button {
                    PlumeMotion.perform(PlumeMotion.snappy, reduceMotion: reduceMotion) {
                        showQuickDrawer.toggle()
                    }
                } label: {
                    HStack(spacing: 4) {
                        Image(systemName: showQuickDrawer ? "chevron.up" : "bolt.fill")
                            .font(.system(size: 9.5, weight: .semibold))
                        Text(t(showQuickDrawer ? "focus_policy_ai.entry.hide_drawer" : "focus_policy_ai.entry.quick_drawer"))
                            .plumeFont(PlumeTypography.timestamp)
                            .fontWeight(.semibold)
                            .lineLimit(1)
                    }
                    .foregroundStyle(showQuickDrawer ? palette.accentAi : palette.inkPrimary)
                    .padding(.horizontal, 8)
                    .padding(.vertical, 5)
                    .background(
                        PlumeMetrics.roundedShape(PlumeMetrics.radiusSm)
                            .fill(palette.surfaceCard)
                    )
                    .overlay(
                        PlumeMetrics.roundedShape(PlumeMetrics.radiusSm)
                            .strokeBorder(
                                showQuickDrawer ? palette.accentAi.opacity(0.45) : palette.borderSubtle,
                                lineWidth: 0.85
                            )
                    )
                }
                .buttonStyle(PlumePressButtonStyle())
                .focusEffectDisabled()

                if undoSnapshot != nil {
                    Button {
                        PlumeMotion.perform(PlumeMotion.snappy, reduceMotion: reduceMotion) {
                            onRevertBlueprint()
                        }
                    } label: {
                        HStack(spacing: 3) {
                            Image(systemName: "arrow.uturn.backward")
                                .font(.system(size: 9.5, weight: .semibold))
                            Text(t("focus_policy_ai.drawer.undo"))
                                .plumeFont(PlumeTypography.timestamp)
                                .fontWeight(.semibold)
                                .lineLimit(1)
                        }
                        .foregroundStyle(palette.accentWarning)
                        .padding(.horizontal, 7)
                        .padding(.vertical, 5)
                        .background(
                            PlumeMetrics.roundedShape(PlumeMetrics.radiusSm)
                                .fill(palette.accentWarningSoft)
                        )
                    }
                    .buttonStyle(PlumePressButtonStyle())
                    .focusEffectDisabled()
                }

                Spacer(minLength: 2)

                Button {
                    onOpenStudio(.architect)
                } label: {
                    HStack(spacing: 4) {
                        Image(systemName: "wand.and.stars")
                            .font(.system(size: 10, weight: .semibold))
                        Text(t("focus_policy_ai.entry.open_studio"))
                            .plumeFont(PlumeTypography.timestamp)
                            .fontWeight(.semibold)
                            .lineLimit(1)
                    }
                    .foregroundStyle(palette.inkOnAccent)
                    .padding(.horizontal, 9)
                    .padding(.vertical, 5)
                    .background(
                        PlumeMetrics.roundedShape(PlumeMetrics.radiusSm)
                            .fill(palette.accentAi)
                    )
                }
                .buttonStyle(PlumePressButtonStyle())
                .focusEffectDisabled()
            }

            if showQuickDrawer {
                FocusPolicyAiDrawerView(
                    controller: controller,
                    store: store,
                    localeCode: localeCode,
                    isDemoMode: isDemoMode,
                    quickSimulation: quickSimulation,
                    activeBlueprint: $activeBlueprint,
                    undoSnapshot: $undoSnapshot,
                    onApplyBlueprint: onApplyBlueprint,
                    onRevertBlueprint: onRevertBlueprint,
                    onOpenStudio: onOpenStudio
                )
                .transition(PlumeMotion.revealTransition(edge: .top, reduceMotion: reduceMotion))
            }
        }
        .padding(.horizontal, PlumeMetrics.space3)
        .padding(.vertical, PlumeMetrics.space2 + 2)
        .background(
            shape.fill(palette.accentAiSoft.opacity(palette.isDark ? 0.34 : 0.50))
        )
        .overlay(
            shape.strokeBorder(
                palette.accentAi.opacity(palette.isDark ? 0.38 : 0.26),
                lineWidth: 1
            )
        )
    }
}
