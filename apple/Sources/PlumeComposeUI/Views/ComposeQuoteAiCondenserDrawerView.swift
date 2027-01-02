import PlumeAppCore
import PlumeComposeKit
import PlumeModels
import SwiftUI

/// Compact AI Context Condenser drawer embedded inside `ComposeQuoteCleanerPopoverView` (380pt).
package struct ComposeQuoteAiCondenserDrawerView: View {
    package let profile: ComposeQuoteChainProfile
    @Binding package var selectedMode: ComposeQuoteAiMode
    package let localeCode: String
    package let isDemoActive: Bool
    package let onLoadDemoMultilingual: () -> Void
    package let onOpenStudio: () -> Void

    @Environment(\.plumePalette) private var palette
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private let gridColumns = [
        GridItem(.flexible(), spacing: 5),
        GridItem(.flexible(), spacing: 5),
    ]

    package init(
        profile: ComposeQuoteChainProfile,
        selectedMode: Binding<ComposeQuoteAiMode>,
        localeCode: String,
        isDemoActive: Bool,
        onLoadDemoMultilingual: @escaping () -> Void,
        onOpenStudio: @escaping () -> Void
    ) {
        self.profile = profile
        self._selectedMode = selectedMode
        self.localeCode = localeCode
        self.isDemoActive = isDemoActive
        self.onLoadDemoMultilingual = onLoadDemoMultilingual
        self.onOpenStudio = onOpenStudio
    }

    private func l(_ key: String) -> String {
        ComposeQuoteAiL10n.string(key, localeCode: localeCode)
    }

    private func lf(_ key: String, _ args: CVarArg...) -> String {
        ComposeQuoteAiL10n.formatArgs(key, localeCode: localeCode, arguments: args)
    }

    package var body: some View {
        let shape = PlumeMetrics.roundedShape(PlumeMetrics.radiusSm + 1)

        VStack(alignment: .leading, spacing: 7) {
            headerRow
            modeGrid
            if profile.hasQuoteBoundary {
                telemetryRow
            } else {
                Text(l("quote_ai.drawer.no_quote_hint"))
                    .plumeFont(PlumeTypography.timestamp)
                    .foregroundStyle(palette.inkSecondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
            actionRow
        }
        .padding(.horizontal, 10)
        .padding(.vertical, 8.5)
        .background(shape.fill(palette.accentAiSoft.opacity(palette.isDark ? 0.32 : 0.45)))
        .overlay(shape.strokeBorder(palette.accentAi.opacity(0.24), lineWidth: 1))
    }

    private var headerRow: some View {
        HStack(spacing: 5) {
            Image(systemName: "sparkles")
                .font(.system(size: 11, weight: .semibold))
                .foregroundStyle(palette.accentAi)

            Text(l("quote_ai.drawer.title"))
                .plumeFont(PlumeTypography.caption)
                .fontWeight(.semibold)
                .foregroundStyle(palette.inkPrimary)
                .lineLimit(1)

            if profile.hasQuoteBoundary && !profile.detectedLanguages.isEmpty {
                HStack(spacing: 3) {
                    ForEach(profile.detectedLanguages.prefix(3), id: \.self) { lang in
                        Text(lang)
                            .font(.system(size: 9.5, weight: .bold, design: .monospaced))
                            .foregroundStyle(palette.accentPrimary)
                            .padding(.horizontal, 4.5)
                            .padding(.vertical, 1)
                            .background(Capsule().fill(palette.accentPrimarySoft))
                    }
                }
            }

            Spacer(minLength: 4)

            if profile.hasQuoteBoundary && profile.estimatedReductionPercent > 0 {
                Text(lf("quote_ai.drawer.est_savings_fmt", Int64(profile.estimatedReductionPercent)))
                    .font(.system(size: 10, weight: .semibold).monospacedDigit())
                    .foregroundStyle(palette.accentSuccess)
                    .padding(.horizontal, 6)
                    .padding(.vertical, 2)
                    .background(Capsule().fill(palette.accentSuccessSoft))
                    .lineLimit(1)
            } else if profile.isMultilingual {
                Text(l("quote_ai.drawer.multilingual_badge"))
                    .font(.system(size: 9.5, weight: .semibold))
                    .foregroundStyle(palette.accentAi)
                    .padding(.horizontal, 6)
                    .padding(.vertical, 2)
                    .background(Capsule().fill(palette.accentAiSoft))
            }
        }
    }

    private var modeGrid: some View {
        LazyVGrid(columns: gridColumns, spacing: 5) {
            ForEach(ComposeQuoteAiMode.allCases) { mode in
                let isSelected = selectedMode == mode
                let chipShape = PlumeMetrics.roundedShape(PlumeMetrics.radiusXs + 1)
                Button {
                    PlumeMotion.perform(PlumeMotion.snappy, reduceMotion: reduceMotion) {
                        selectedMode = mode
                    }
                } label: {
                    HStack(spacing: 4) {
                        Image(systemName: mode.systemImage)
                            .font(.system(size: 9.5, weight: .semibold))
                        Text(mode.localizedShortTitle(localeCode: localeCode))
                            .plumeFont(PlumeTypography.timestamp)
                            .fontWeight(isSelected ? .semibold : .medium)
                            .lineLimit(1)
                        Spacer(minLength: 0)
                    }
                    .foregroundStyle(isSelected ? palette.accentAi : palette.inkSecondary)
                    .padding(.horizontal, 7)
                    .padding(.vertical, 4)
                    .background(chipShape.fill(isSelected ? palette.surfaceCard : palette.surfaceSubtle))
                    .overlay(
                        chipShape.strokeBorder(
                            isSelected ? palette.accentAi.opacity(0.45) : palette.borderSubtle,
                            lineWidth: 1
                        )
                    )
                    .contentShape(chipShape)
                }
                .buttonStyle(PlumePressButtonStyle(pressedScale: 0.97))
                .focusEffectDisabled()
                .help(mode.localizedSubtitle(localeCode: localeCode))
            }
        }
    }

    private var telemetryRow: some View {
        HStack(spacing: 8) {
            Label(
                lf("quote_ai.drawer.facts_fmt", Int64(profile.extractedFacts.count)),
                systemImage: "number.square"
            )
            .plumeFont(PlumeTypography.timestamp)
            .foregroundStyle(palette.inkSecondary)

            if profile.maxQuoteDepth > 0 {
                Label(
                    lf("quote_ai.drawer.depth_fmt", Int64(profile.maxQuoteDepth)),
                    systemImage: "text.alignright"
                )
                .plumeFont(PlumeTypography.timestamp)
                .foregroundStyle(palette.inkSecondary)
            }

            if profile.hasLegalDisclaimer {
                Text(l("quote_ai.drawer.disclaimer_tag"))
                    .font(.system(size: 9.5, weight: .medium))
                    .foregroundStyle(palette.accentWarning)
                    .padding(.horizontal, 5)
                    .padding(.vertical, 1)
                    .background(Capsule().fill(palette.accentWarningSoft))
                    .lineLimit(1)
            }

            Spacer(minLength: 0)
        }
    }

    @ViewBuilder
    private var actionRow: some View {
        let buttonShape = PlumeMetrics.roundedShape(PlumeMetrics.radiusSm)
        if profile.hasQuoteBoundary {
            Button {
                onOpenStudio()
            } label: {
                HStack(spacing: 5) {
                    Image(systemName: "wand.and.sparkles")
                        .font(.system(size: 10.5, weight: .semibold))
                    Text(l("quote_ai.drawer.open_studio"))
                        .plumeFont(PlumeTypography.caption)
                        .fontWeight(.semibold)
                        .lineLimit(1)
                }
                .foregroundStyle(palette.inkOnAccent)
                .frame(maxWidth: .infinity)
                .padding(.horizontal, 10)
                .padding(.vertical, 6)
                .background(buttonShape.fill(palette.accentAi))
                .contentShape(buttonShape)
            }
            .buttonStyle(PlumePressButtonStyle(pressedScale: 0.98))
            .focusEffectDisabled()
            .help(l("quote_ai.drawer.open_studio_help"))
        } else if isDemoActive {
            Button {
                PlumeMotion.perform(PlumeMotion.snappy, reduceMotion: reduceMotion) {
                    onLoadDemoMultilingual()
                }
            } label: {
                HStack(spacing: 5) {
                    Image(systemName: "globe")
                        .font(.system(size: 10.5, weight: .semibold))
                    Text(l("quote_ai.drawer.load_demo_multilingual"))
                        .plumeFont(PlumeTypography.caption)
                        .fontWeight(.semibold)
                        .lineLimit(1)
                }
                .foregroundStyle(palette.accentAi)
                .frame(maxWidth: .infinity)
                .padding(.horizontal, 10)
                .padding(.vertical, 5.5)
                .background(buttonShape.fill(palette.surfaceCard))
                .overlay(buttonShape.strokeBorder(palette.accentAi.opacity(0.35), lineWidth: 1))
                .contentShape(buttonShape)
            }
            .buttonStyle(PlumePressButtonStyle(pressedScale: 0.98))
            .focusEffectDisabled()
        }
    }
}
