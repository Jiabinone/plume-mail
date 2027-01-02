import PlumeAppCore
import PlumeComposeKit
import PlumeModels
import SwiftUI

extension ComposeDeliverabilityPopoverView {
    func aiCoachStripSection(onOpenAiCoach: @escaping () -> Void) -> some View {
        let isRiskHighlighted = report.grade != .clean && report.grade != .empty
        let shape = PlumeMetrics.roundedShape(PlumeMetrics.radiusSm + 1)
        let uiLangName = AppLanguage.from(code: localeCode) == .zhHans ? "中文" : "English"
        let subtitle = isRiskHighlighted
            ? ComposeDeliverabilityAiL10n.format(
                "deliverability_ai.popover.cta_subtitle_risky",
                localeCode: localeCode,
                uiLangName
            )
            : ComposeDeliverabilityAiL10n.string(
                "deliverability_ai.popover.cta_subtitle_clean",
                localeCode: localeCode
            )
        let buttonTitle = ComposeDeliverabilityAiL10n.string(
            isRiskHighlighted
                ? "deliverability_ai.popover.cta_button_risky"
                : "deliverability_ai.popover.cta_button_clean",
            localeCode: localeCode
        )

        return VStack(alignment: .leading, spacing: 7) {
            HStack(spacing: 6) {
                Image(systemName: "sparkles")
                    .font(.system(size: 11, weight: .semibold))
                    .foregroundStyle(isRiskHighlighted ? palette.accentAi : palette.accentPrimary)
                Text(ComposeDeliverabilityAiL10n.string("deliverability_ai.popover.cta_title", localeCode: localeCode))
                    .plumeFont(PlumeTypography.caption)
                    .fontWeight(.semibold)
                    .foregroundStyle(palette.inkPrimary)
                Spacer(minLength: 0)
            }

            Text(subtitle)
                .plumeFont(PlumeTypography.timestamp)
                .foregroundStyle(palette.inkSecondary)
                .fixedSize(horizontal: false, vertical: true)

            Button {
                PlumeMotion.perform(PlumeMotion.snappy, reduceMotion: reduceMotion) {
                    onOpenAiCoach()
                }
            } label: {
                HStack(spacing: 5) {
                    Image(systemName: "wand.and.sparkles")
                        .font(.system(size: 10.5, weight: .semibold))
                    Text(buttonTitle)
                        .plumeFont(PlumeTypography.caption)
                        .fontWeight(.semibold)
                        .lineLimit(1)
                }
                .foregroundStyle(isRiskHighlighted ? palette.inkOnAccent : palette.accentAi)
                .frame(maxWidth: .infinity)
                .padding(.horizontal, 10)
                .padding(.vertical, 6)
                .background(
                    shape.fill(isRiskHighlighted ? palette.accentAi : palette.accentAiSoft)
                )
                .overlay(
                    shape.strokeBorder(
                        isRiskHighlighted
                            ? Color.clear
                            : palette.accentAi.opacity(palette.isDark ? 0.34 : 0.24),
                        lineWidth: 1
                    )
                )
                .contentShape(shape)
            }
            .buttonStyle(PlumePressButtonStyle(pressedScale: 0.98))
            .focusEffectDisabled()
        }
        .padding(.horizontal, 10)
        .padding(.vertical, 8.5)
        .background(
            shape.fill(isRiskHighlighted ? palette.accentAiSoft : palette.surfaceSubtle)
        )
        .overlay(
            shape.strokeBorder(
                isRiskHighlighted
                    ? palette.accentAi.opacity(palette.isDark ? 0.34 : 0.24)
                    : palette.borderSubtle,
                lineWidth: 1
            )
        )
    }
}
