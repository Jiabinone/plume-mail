import PlumeAppCore
import PlumeModels
import PlumeProductivityKit
import SwiftUI

/// Collapsible Plume Atelier drawer inside Recurring Emails Studio presenting scenario presets,
/// goal input, language/tone selectors, cadence fatigue alerts, and AI blueprint apply/undo actions.
struct RecurringAiStrategistDrawerView: View {
    @Binding var scenario: RecurringAiScenario
    @Binding var goalPrompt: String
    @Binding var targetLanguage: TranslationTargetLanguage
    @Binding var tone: RecurringAiTone
    let blueprint: RecurringAiBlueprint?
    let liveWarnings: [RecurringAiFatigueWarning]
    let isGenerating: Bool
    let errorMessage: String?
    let isAiEnabled: Bool
    let isDemoActive: Bool
    let canUndo: Bool
    let localeCode: String
    let onGenerate: (Bool) -> Void
    let onApplyCopy: (RecurringAiBlueprint) -> Void
    let onApplyAll: (RecurringAiBlueprint) -> Void
    let onUndo: () -> Void
    let onOpenMultilingual: () -> Void
    let onOpenAiSettings: () -> Void
    let onCollapse: () -> Void

    @Environment(\.plumePalette) private var palette
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private func s(_ key: String) -> String {
        RecurringAiStrategistL10n.string(key, localeCode: localeCode)
    }

    private func sf(_ key: String, _ args: CVarArg...) -> String {
        String(
            format: RecurringAiStrategistL10n.string(key, localeCode: localeCode),
            locale: Locale(identifier: localeCode),
            arguments: args
        )
    }

    var body: some View {
        PlumeGlassCard(
            cornerRadius: PlumeMetrics.radiusMd,
            padding: EdgeInsets(top: 12, leading: 14, bottom: 12, trailing: 14),
            elevation: .card,
            accentBarColor: palette.accentAi
        ) {
            VStack(alignment: .leading, spacing: PlumeMetrics.space2 + 2) {
                drawerHeader
                if !isAiEnabled && !isDemoActive {
                    aiDisabledBanner
                }
                scenarioChipsRow
                goalAndPickersRow
                if !liveWarnings.isEmpty {
                    healthAuditSection(liveWarnings)
                }
                if let errorMessage {
                    errorBanner(errorMessage)
                }
                if isGenerating {
                    loadingState
                } else if let blueprint {
                    blueprintPreviewCard(blueprint)
                } else {
                    emptyHintState
                }
            }
        }
    }

    private var drawerHeader: some View {
        HStack(spacing: PlumeMetrics.space2) {
            Image(systemName: "sparkles")
                .font(.system(size: 12.5, weight: .semibold))
                .foregroundStyle(palette.accentAi)

            VStack(alignment: .leading, spacing: 1) {
                HStack(spacing: 6) {
                    Text(s("rec_ai.drawer.title"))
                        .plumeFont(PlumeTypography.cardTitle)
                        .foregroundStyle(palette.inkPrimary)
                        .lineLimit(1)

                    if let blueprint {
                        if blueprint.isDemoFallback {
                            badgePill(s("rec_ai.drawer.badge_demo"), fg: palette.accentWarning, bg: palette.accentWarningSoft)
                        } else if blueprint.isFromCache {
                            badgePill(s("rec_ai.drawer.badge_cached"), fg: palette.accentPrimary, bg: palette.accentPrimarySoft)
                        }
                    }
                }
                Text(s("rec_ai.drawer.subtitle"))
                    .plumeFont(PlumeTypography.timestamp)
                    .foregroundStyle(palette.inkTertiary)
                    .lineLimit(1)
            }

            Spacer(minLength: PlumeMetrics.space2)

            if canUndo {
                Button(action: onUndo) {
                    Label(s("rec_ai.drawer.undo"), systemImage: "arrow.uturn.backward")
                        .lineLimit(1)
                        .fixedSize(horizontal: true, vertical: false)
                }
                .buttonStyle(SettingsActionButtonStyle(variant: .secondary, compact: true))
            }

            Button(action: onCollapse) {
                Image(systemName: "chevron.up")
                    .font(.system(size: 10.5, weight: .semibold))
                    .foregroundStyle(palette.inkSecondary)
                    .frame(width: 24, height: 24)
            }
            .buttonStyle(PlumePressButtonStyle(pressedScale: 0.94))
            .focusEffectDisabled()
            .help(s("rec_ai.drawer.collapse"))
        }
    }

    private var aiDisabledBanner: some View {
        HStack(spacing: 8) {
            Image(systemName: "info.circle.fill")
                .font(.system(size: 11))
                .foregroundStyle(palette.accentAi)
            Text(s("rec_ai.drawer.ai_disabled_banner"))
                .plumeFont(PlumeTypography.timestamp)
                .foregroundStyle(palette.inkSecondary)
                .fixedSize(horizontal: false, vertical: true)
            Spacer(minLength: 4)
            Button(s("rec_ai.drawer.open_ai_settings"), action: onOpenAiSettings)
                .buttonStyle(SettingsActionButtonStyle(variant: .secondary, compact: true))
        }
        .padding(.horizontal, 10)
        .padding(.vertical, 6)
        .background(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm).fill(palette.accentAiSoft.opacity(0.6)))
    }

    private var scenarioChipsRow: some View {
        VStack(alignment: .leading, spacing: 5) {
            Text(s("rec_ai.drawer.scenario_label"))
                .plumeFont(PlumeTypography.timestamp)
                .fontWeight(.semibold)
                .foregroundStyle(palette.inkSecondary)

            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 6) {
                    ForEach(RecurringAiScenario.allCases) { item in
                        let selected = scenario == item
                        Button {
                            PlumeMotion.perform(PlumeMotion.snappy, reduceMotion: reduceMotion) {
                                scenario = item
                            }
                        } label: {
                            HStack(spacing: 5) {
                                Image(systemName: item.systemImage)
                                    .font(.system(size: 10.5, weight: .semibold))
                                Text(item.localizedTitle(localeCode: localeCode))
                                    .plumeFont(PlumeTypography.caption)
                                    .fontWeight(selected ? .semibold : .medium)
                                    .lineLimit(1)
                            }
                            .foregroundStyle(selected ? palette.accentAi : palette.inkSecondary)
                            .padding(.horizontal, 9)
                            .padding(.vertical, 5)
                            .background(Capsule().fill(selected ? palette.accentAiSoft : palette.surfaceSubtle))
                            .overlay(
                                Capsule().strokeBorder(
                                    selected ? palette.accentAi.opacity(palette.isDark ? 0.42 : 0.28) : palette.borderSubtle,
                                    lineWidth: 1
                                )
                            )
                        }
                        .buttonStyle(.plain)
                        .help(item.localizedSubtitle(localeCode: localeCode))
                    }
                }
            }
        }
    }

    private var goalAndPickersRow: some View {
        VStack(alignment: .leading, spacing: 6) {
            TextField(s("rec_ai.drawer.goal_placeholder"), text: $goalPrompt)
                .textFieldStyle(.roundedBorder)
                .font(.system(size: 12))

            HStack(spacing: 8) {
                Picker(s("rec_ai.drawer.lang_label"), selection: $targetLanguage) {
                    ForEach(TranslationTargetLanguage.allCases) { lang in
                        Text(lang.nativeName).tag(lang)
                    }
                }
                .labelsHidden()
                .controlSize(.small)
                .frame(width: 118)

                Picker(s("rec_ai.drawer.tone_label"), selection: $tone) {
                    ForEach(RecurringAiTone.allCases) { item in
                        Text(item.localizedTitle(localeCode: localeCode)).tag(item)
                    }
                }
                .labelsHidden()
                .controlSize(.small)
                .frame(width: 118)

                Spacer(minLength: 4)

                Button {
                    onGenerate(blueprint != nil)
                } label: {
                    Label(
                        s(blueprint == nil ? "rec_ai.drawer.generate" : "rec_ai.drawer.regenerate"),
                        systemImage: "sparkles"
                    )
                    .lineLimit(1)
                    .fixedSize(horizontal: true, vertical: false)
                }
                .buttonStyle(SettingsActionButtonStyle(variant: .primary, compact: true))
                .disabled(isGenerating)
            }
        }
    }

    private func healthAuditSection(_ warnings: [RecurringAiFatigueWarning]) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(s("rec_ai.drawer.health_title"))
                .plumeFont(PlumeTypography.timestamp)
                .fontWeight(.semibold)
                .foregroundStyle(palette.inkSecondary)

            ForEach(warnings.prefix(3)) { warning in
                let tint = warning.severity == .caution ? palette.accentWarning : palette.accentPrimary
                let soft = warning.severity == .caution ? palette.accentWarningSoft : palette.accentPrimarySoft
                HStack(alignment: .top, spacing: 6) {
                    Image(systemName: warning.severity == .caution ? "exclamationmark.triangle.fill" : "info.circle.fill")
                        .font(.system(size: 10.5))
                        .foregroundStyle(tint)
                        .padding(.top, 1.5)
                    VStack(alignment: .leading, spacing: 1) {
                        Text(warning.title)
                            .plumeFont(PlumeTypography.caption)
                            .fontWeight(.semibold)
                            .foregroundStyle(palette.inkPrimary)
                        Text(warning.detail)
                            .plumeFont(PlumeTypography.timestamp)
                            .foregroundStyle(palette.inkSecondary)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                }
                .padding(.horizontal, 8)
                .padding(.vertical, 5)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(PlumeMetrics.roundedShape(PlumeMetrics.radiusXs).fill(soft.opacity(0.75)))
            }
        }
    }

    private func blueprintPreviewCard(_ blueprint: RecurringAiBlueprint) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 6) {
                Text(s("rec_ai.drawer.preview_title"))
                    .plumeFont(PlumeTypography.timestamp)
                    .fontWeight(.semibold)
                    .foregroundStyle(palette.inkSecondary)
                Spacer(minLength: 4)
                badgePill(
                    sf("rec_ai.drawer.recommended_cadence", blueprint.cadenceAdvice.summaryLabel(localeCode: localeCode)),
                    fg: palette.accentSuccess,
                    bg: palette.accentSuccessSoft
                )
            }

            VStack(alignment: .leading, spacing: 4) {
                Text(blueprint.title)
                    .plumeFont(PlumeTypography.callout)
                    .fontWeight(.semibold)
                    .foregroundStyle(palette.inkPrimary)
                    .lineLimit(1)
                Text(blueprint.subject)
                    .plumeFont(PlumeTypography.caption)
                    .fontWeight(.medium)
                    .foregroundStyle(palette.accentPrimary)
                    .lineLimit(2)
                Text(blueprint.textBody)
                    .plumeFont(PlumeTypography.caption)
                    .foregroundStyle(palette.inkSecondary)
                    .lineLimit(5)
                    .fixedSize(horizontal: false, vertical: true)
                Text(blueprint.cadenceAdvice.rationale)
                    .plumeFont(PlumeTypography.timestamp)
                    .foregroundStyle(palette.inkTertiary)
                    .fixedSize(horizontal: false, vertical: true)
                    .padding(.top, 2)
            }
            .padding(10)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm).fill(palette.surfaceSubtle))
            .overlay(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm).strokeBorder(palette.borderSubtle, lineWidth: 0.75))

            if !blueprint.detectedPlaceholders.isEmpty {
                HStack(spacing: 5) {
                    Text(s("rec_ai.drawer.tokens_label"))
                        .plumeFont(PlumeTypography.timestamp)
                        .foregroundStyle(palette.inkTertiary)
                    PlumeFlowLayout(horizontalSpacing: 4, verticalSpacing: 4) {
                        ForEach(blueprint.detectedPlaceholders, id: \.self) { token in
                            Text(token)
                                .font(.system(size: 10, weight: .medium, design: .monospaced))
                                .foregroundStyle(palette.accentAi)
                                .padding(.horizontal, 6)
                                .padding(.vertical, 2)
                                .background(Capsule().fill(palette.accentAiSoft))
                        }
                    }
                }
            }

            HStack(spacing: 6) {
                Button { onApplyCopy(blueprint) } label: {
                    Label(s("rec_ai.drawer.apply_copy"), systemImage: "doc.on.doc")
                        .lineLimit(1)
                        .fixedSize(horizontal: true, vertical: false)
                }
                .buttonStyle(SettingsActionButtonStyle(variant: .secondary, compact: true))

                Button { onApplyAll(blueprint) } label: {
                    Label(s("rec_ai.drawer.apply_all"), systemImage: "checkmark.circle.fill")
                        .lineLimit(1)
                        .fixedSize(horizontal: true, vertical: false)
                }
                .buttonStyle(SettingsActionButtonStyle(variant: .primary, compact: true))

                Spacer(minLength: 4)

                Button(action: onOpenMultilingual) {
                    Label(s("rec_ai.drawer.open_multilingual"), systemImage: "globe")
                        .lineLimit(1)
                        .fixedSize(horizontal: true, vertical: false)
                }
                .buttonStyle(SettingsActionButtonStyle(variant: .secondary, compact: true))
            }
        }
    }

    private var loadingState: some View {
        HStack(spacing: 8) {
            ProgressView().controlSize(.small)
            Text(s("rec_ai.drawer.generating"))
                .plumeFont(PlumeTypography.caption)
                .foregroundStyle(palette.inkSecondary)
        }
        .padding(.vertical, 8)
    }

    private var emptyHintState: some View {
        Text(s("rec_ai.drawer.empty_hint"))
            .plumeFont(PlumeTypography.caption)
            .foregroundStyle(palette.inkTertiary)
            .padding(.vertical, 4)
    }

    private func errorBanner(_ message: String) -> some View {
        HStack(spacing: 6) {
            Image(systemName: "exclamationmark.triangle.fill")
                .font(.system(size: 11))
            Text(message)
                .plumeFont(PlumeTypography.caption)
                .fixedSize(horizontal: false, vertical: true)
        }
        .foregroundStyle(palette.accentDanger)
        .padding(8)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm).fill(palette.accentDangerSoft))
    }

    private func badgePill(_ text: String, fg: Color, bg: Color) -> some View {
        Text(text)
            .font(.system(size: 10, weight: .semibold))
            .foregroundStyle(fg)
            .padding(.horizontal, 7)
            .padding(.vertical, 2)
            .background(Capsule().fill(bg))
            .lineLimit(1)
            .fixedSize(horizontal: true, vertical: false)
    }
}
