import PlumeAppCore
import PlumeComposeKit
import PlumeModels
import SwiftUI

/// Sleek inline Atelier command bar shown when `/ai ...` is active or `{{placeholders}}` need smart auto-fill.
package struct ComposeSlashAiDrawerView: View {
    package let query: ComposeSlashAiQuery
    package let detectedTargetLanguage: TranslationTargetLanguage
    package let unresolvedVariableCount: Int
    package let isAiAutofilling: Bool
    package let localeCode: String
    package let onSelectQuickIntent: (ComposeSlashAiQuickIntent) -> Void
    package let onAutoFillVariables: () -> Void
    package let onOpenExpander: () -> Void
    package let onDismiss: () -> Void

    @Environment(\.plumePalette) private var palette
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    package init(
        query: ComposeSlashAiQuery,
        detectedTargetLanguage: TranslationTargetLanguage,
        unresolvedVariableCount: Int,
        isAiAutofilling: Bool,
        localeCode: String,
        onSelectQuickIntent: @escaping (ComposeSlashAiQuickIntent) -> Void,
        onAutoFillVariables: @escaping () -> Void,
        onOpenExpander: @escaping () -> Void,
        onDismiss: @escaping () -> Void
    ) {
        self.query = query
        self.detectedTargetLanguage = detectedTargetLanguage
        self.unresolvedVariableCount = unresolvedVariableCount
        self.isAiAutofilling = isAiAutofilling
        self.localeCode = localeCode
        self.onSelectQuickIntent = onSelectQuickIntent
        self.onAutoFillVariables = onAutoFillVariables
        self.onOpenExpander = onOpenExpander
        self.onDismiss = onDismiss
    }

    private func l(_ key: String) -> String {
        ComposeSlashAiL10n.string(key, localeCode: localeCode)
    }

    private func lf(_ key: String, _ args: CVarArg...) -> String {
        let template = ComposeSlashAiL10n.string(key, localeCode: localeCode)
        return String(format: template, locale: Locale(identifier: localeCode), arguments: args)
    }

    package var body: some View {
        let cardShape = PlumeMetrics.roundedShape(PlumeMetrics.radiusMd)
        let intents = ComposeSlashAiEngine.quickIntents(localeCode: localeCode)

        VStack(alignment: .leading, spacing: PlumeMetrics.space2) {
            headerRow
            if query.intentText.isEmpty {
                VStack(alignment: .leading, spacing: 6) {
                    Text(l("compose.slash.ai.drawer.hint"))
                        .plumeFont(PlumeTypography.caption)
                        .foregroundStyle(palette.inkSecondary)

                    ScrollView(.horizontal, showsIndicators: false) {
                        HStack(spacing: 6) {
                            ForEach(intents) { intent in
                                quickIntentChip(intent)
                            }
                        }
                    }
                }
            } else {
                HStack(spacing: 6) {
                    Text(l("compose.slash.ai.drawer.intent_label"))
                        .plumeFont(PlumeTypography.caption)
                        .foregroundStyle(palette.inkSecondary)
                    Text(query.intentText)
                        .plumeFont(PlumeTypography.caption)
                        .fontWeight(.medium)
                        .foregroundStyle(palette.inkPrimary)
                        .lineLimit(2)
                        .padding(.horizontal, 8)
                        .padding(.vertical, 3.5)
                        .background(
                            PlumeMetrics.roundedShape(PlumeMetrics.radiusSm)
                                .fill(palette.surfaceSubtle)
                        )
                    Spacer(minLength: 0)
                }
            }

            actionRow
        }
        .padding(.horizontal, PlumeMetrics.space3)
        .padding(.vertical, PlumeMetrics.space2 + 2)
        .background(cardShape.fill(palette.surfaceCard))
        .overlay(
            cardShape.strokeBorder(
                palette.accentAi.opacity(palette.isDark ? 0.42 : 0.30),
                lineWidth: 1
            )
        )
        .plumeShadow(palette.shadowContact)
    }

    private var headerRow: some View {
        HStack(spacing: PlumeMetrics.space2) {
            Image(systemName: "sparkles")
                .font(.system(size: 11, weight: .semibold))
                .foregroundStyle(palette.accentAi)

            Text(l("compose.slash.ai.drawer.title"))
                .plumeFont(PlumeTypography.sectionHeader)
                .foregroundStyle(palette.inkPrimary)
                .lineLimit(1)

            Text(l("compose.slash.ai.drawer.badge"))
                .plumeFont(PlumeTypography.keycap)
                .foregroundStyle(palette.accentAi)
                .padding(.horizontal, 6)
                .padding(.vertical, 2)
                .background(
                    PlumeMetrics.roundedShape(PlumeMetrics.radiusXs)
                        .fill(palette.accentAiSoft)
                )

            Text(lf("compose.slash.ai.drawer.target_fmt", detectedTargetLanguage.nativeName))
                .plumeFont(PlumeTypography.timestamp)
                .fontWeight(.medium)
                .foregroundStyle(palette.accentPrimary)
                .padding(.horizontal, 7)
                .padding(.vertical, 2)
                .background(Capsule().fill(palette.accentPrimarySoft))

            if unresolvedVariableCount > 0 {
                Text(lf("compose.slash.ai.drawer.vars_fmt", Int64(unresolvedVariableCount)))
                    .plumeFont(PlumeTypography.timestamp)
                    .fontWeight(.medium)
                    .foregroundStyle(palette.accentWarning)
                    .padding(.horizontal, 7)
                    .padding(.vertical, 2)
                    .background(Capsule().fill(palette.accentWarningSoft))
            }

            Spacer(minLength: PlumeMetrics.space1)

            Button {
                PlumeMotion.perform(PlumeMotion.snappy, reduceMotion: reduceMotion) {
                    onDismiss()
                }
            } label: {
                Text(l("compose.slash.ai.drawer.dismiss"))
                    .plumeFont(PlumeTypography.caption)
                    .foregroundStyle(palette.inkSecondary)
            }
            .buttonStyle(.plain)
            .focusEffectDisabled()
        }
    }

    private func quickIntentChip(_ intent: ComposeSlashAiQuickIntent) -> some View {
        let chipShape = PlumeMetrics.roundedShape(PlumeMetrics.radiusSm)
        return Button {
            onSelectQuickIntent(intent)
        } label: {
            HStack(spacing: 5) {
                Image(systemName: intent.sfSymbol)
                    .font(.system(size: 10, weight: .semibold))
                    .foregroundStyle(palette.accentAi)
                Text(intent.label)
                    .plumeFont(PlumeTypography.caption)
                    .fontWeight(.medium)
                    .foregroundStyle(palette.inkPrimary)
                    .lineLimit(1)
            }
            .padding(.horizontal, 8)
            .padding(.vertical, 4.5)
            .background(chipShape.fill(palette.surfaceSubtle))
            .overlay(chipShape.strokeBorder(palette.borderSubtle, lineWidth: 1))
            .contentShape(chipShape)
        }
        .buttonStyle(PlumePressButtonStyle(pressedScale: 0.97))
        .focusEffectDisabled()
        .help(intent.prompt)
    }

    private var actionRow: some View {
        let btnShape = PlumeMetrics.roundedShape(PlumeMetrics.radiusSm)
        return HStack(spacing: PlumeMetrics.space2) {
            if unresolvedVariableCount > 0 {
                Button {
                    onAutoFillVariables()
                } label: {
                    HStack(spacing: 5) {
                        if isAiAutofilling {
                            ProgressView().controlSize(.mini)
                        } else {
                            Image(systemName: "curlybraces")
                                .font(.system(size: 10.5, weight: .semibold))
                        }
                        Text(isAiAutofilling
                             ? l("compose.slash.ai.drawer.autofilling")
                             : l("compose.slash.ai.drawer.autofill_btn"))
                            .plumeFont(PlumeTypography.caption)
                            .fontWeight(.semibold)
                    }
                    .foregroundStyle(palette.accentPrimary)
                    .padding(.horizontal, 10)
                    .padding(.vertical, 5)
                    .background(btnShape.fill(palette.accentPrimarySoft))
                    .overlay(btnShape.strokeBorder(palette.accentPrimary.opacity(0.28), lineWidth: 1))
                }
                .buttonStyle(PlumePressButtonStyle(pressedScale: 0.97))
                .focusEffectDisabled()
                .disabled(isAiAutofilling)
            }

            Spacer(minLength: 0)

            Button {
                onOpenExpander()
            } label: {
                HStack(spacing: 5) {
                    Image(systemName: "wand.and.sparkles")
                        .font(.system(size: 10.5, weight: .semibold))
                    Text(l("compose.slash.ai.drawer.open_studio"))
                        .plumeFont(PlumeTypography.caption)
                        .fontWeight(.semibold)
                }
                .foregroundStyle(palette.inkOnAccent)
                .padding(.horizontal, 11)
                .padding(.vertical, 5.5)
                .background(btnShape.fill(palette.accentAi))
            }
            .buttonStyle(PlumePressButtonStyle(pressedScale: 0.97))
            .focusEffectDisabled()
            .help(l("compose.slash.ai.drawer.open_studio_help"))
        }
    }
}
