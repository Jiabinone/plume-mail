import PlumeAppCore
import PlumeModels
import PlumeProductivityKit
import SwiftUI

extension CalendarInviteCardView {
    var aiMeetingPrepButton: some View {
        let shape = PlumeMetrics.roundedShape(PlumeMetrics.radiusSm)
        let localeCode = store.effectiveLocaleCode
        return Button {
            showAiMeetingPrep = true
        } label: {
            HStack(spacing: 5) {
                Image(systemName: "sparkles")
                    .font(.system(size: 11, weight: .semibold))
                    .foregroundStyle(palette.accentAi)
                Text(AiMeetingPrepL10n.string("meeting_prep.entry.button", localeCode: localeCode))
                    .plumeFont(PlumeTypography.caption)
                    .fontWeight(.semibold)
                    .foregroundStyle(palette.accentAi)
                    .lineLimit(1)
            }
            .padding(.horizontal, 9)
            .padding(.vertical, 5.5)
            .background(shape.fill(palette.accentAiSoft))
            .overlay(
                shape.strokeBorder(
                    palette.accentAi.opacity(palette.isDark ? 0.36 : 0.24),
                    lineWidth: 1
                )
            )
        }
        .buttonStyle(PlumePressButtonStyle(pressedScale: 0.96))
        .focusEffectDisabled()
        .fixedSize()
        .help(AiMeetingPrepL10n.string("meeting_prep.entry.help", localeCode: localeCode))
    }

    func aiMeetingPrepSheetContent() -> some View {
        let input = AiMeetingPrepInput(
            detail: detail,
            invite: invite,
            conflictAssessment: conflictAssessment,
            localeCode: store.effectiveLocaleCode
        )
        return AiMeetingPrepSheetView(
            store: store,
            input: input,
            sourceDetail: detail
        )
    }
}
