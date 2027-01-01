import Foundation
import Testing
@testable import PlumeModels
@testable import PlumeComposeKit

@Test func composeFooterDensityTierExposesExpectedCasesAndLabelVisibility() {
    #expect(ComposeFooterDensityTier.allCases == [
        .regular,
        .compactSecondary,
        .compactAllSecondary,
    ])

    #expect(ComposeFooterDensityTier.regular.showsTemplatesLabel)
    #expect(ComposeFooterDensityTier.regular.showsPolishLabel)
    #expect(ComposeFooterDensityTier.regular.showsTranslateLabel)
    #expect(ComposeFooterDensityTier.regular.showsScheduleLabel)

    #expect(!ComposeFooterDensityTier.compactSecondary.showsTemplatesLabel)
    #expect(!ComposeFooterDensityTier.compactSecondary.showsPolishLabel)
    #expect(!ComposeFooterDensityTier.compactSecondary.showsTranslateLabel)
    #expect(ComposeFooterDensityTier.compactSecondary.showsScheduleLabel)

    #expect(!ComposeFooterDensityTier.compactAllSecondary.showsTemplatesLabel)
    #expect(!ComposeFooterDensityTier.compactAllSecondary.showsPolishLabel)
    #expect(!ComposeFooterDensityTier.compactAllSecondary.showsTranslateLabel)
    #expect(!ComposeFooterDensityTier.compactAllSecondary.showsScheduleLabel)
}

@Test func compactFooterMovesSecondaryToolsIntoPopover() {
    #expect(!ComposeFooterDensityTier.regular.usesOverflowPopover)
    #expect(!ComposeFooterDensityTier.compactSecondary.usesOverflowPopover)
    #expect(ComposeFooterDensityTier.compactAllSecondary.usesOverflowPopover)
}

@Test func composeFooterDensityTierSpacingAndSpacerMonotonicallyTighten() {
    let regular = ComposeFooterDensityTier.regular
    let compactSecondary = ComposeFooterDensityTier.compactSecondary
    let compactAllSecondary = ComposeFooterDensityTier.compactAllSecondary

    #expect(regular.itemSpacing == 6)
    #expect(compactSecondary.itemSpacing == 5)
    #expect(compactAllSecondary.itemSpacing == 4)
    #expect(regular.itemSpacing > compactSecondary.itemSpacing)
    #expect(compactSecondary.itemSpacing > compactAllSecondary.itemSpacing)

    #expect(regular.spacerMinLength == 10)
    #expect(compactSecondary.spacerMinLength == 6)
    #expect(compactAllSecondary.spacerMinLength == 4)
    #expect(regular.spacerMinLength > compactSecondary.spacerMinLength)
    #expect(compactSecondary.spacerMinLength > compactAllSecondary.spacerMinLength)
}

@Test func composeFooterRecommendedTierTracksWidthThresholdsWithoutOverlays() {
    #expect(
        ComposeFooterDensityTier.recommendedTier(
            availableWidth: 900,
            hasFollowUpPicker: false,
            hasSchedulePicker: false,
            isStreaming: false
        ) == .regular
    )
    #expect(
        ComposeFooterDensityTier.recommendedTier(
            availableWidth: 860,
            hasFollowUpPicker: false,
            hasSchedulePicker: false,
            isStreaming: false
        ) == .regular
    )
    #expect(
        ComposeFooterDensityTier.recommendedTier(
            availableWidth: 720,
            hasFollowUpPicker: false,
            hasSchedulePicker: false,
            isStreaming: false
        ) == .regular
    )
    #expect(
        ComposeFooterDensityTier.recommendedTier(
            availableWidth: 660,
            hasFollowUpPicker: false,
            hasSchedulePicker: false,
            isStreaming: false
        ) == .compactSecondary
    )
    #expect(
        ComposeFooterDensityTier.recommendedTier(
            availableWidth: 580,
            hasFollowUpPicker: false,
            hasSchedulePicker: false,
            isStreaming: false
        ) == .compactAllSecondary
    )
}

@Test func composeFooterRecommendedTierRespondsToHorizontalPressureOverlays() {
    // At 660pt default QA width, any secondary overlay drops to .compactAllSecondary
    #expect(
        ComposeFooterDensityTier.recommendedTier(
            availableWidth: 660,
            hasFollowUpPicker: true,
            hasSchedulePicker: false,
            isStreaming: false
        ) == .compactAllSecondary
    )
    #expect(
        ComposeFooterDensityTier.recommendedTier(
            availableWidth: 660,
            hasFollowUpPicker: false,
            hasSchedulePicker: true,
            isStreaming: false
        ) == .compactAllSecondary
    )
    #expect(
        ComposeFooterDensityTier.recommendedTier(
            availableWidth: 660,
            hasFollowUpPicker: false,
            hasSchedulePicker: false,
            isStreaming: true
        ) == .compactAllSecondary
    )

    // At 720pt default size, follow-up steps down once while schedule/streaming require max compaction
    #expect(
        ComposeFooterDensityTier.recommendedTier(
            availableWidth: 720,
            hasFollowUpPicker: true,
            hasSchedulePicker: false,
            isStreaming: false
        ) == .compactSecondary
    )
    #expect(
        ComposeFooterDensityTier.recommendedTier(
            availableWidth: 720,
            hasFollowUpPicker: false,
            hasSchedulePicker: true,
            isStreaming: false
        ) == .compactAllSecondary
    )
    #expect(
        ComposeFooterDensityTier.recommendedTier(
            availableWidth: 720,
            hasFollowUpPicker: false,
            hasSchedulePicker: false,
            isStreaming: true
        ) == .compactAllSecondary
    )

    // At 900pt wide width, follow-up keeps .regular while combined overlays step down progressively
    #expect(
        ComposeFooterDensityTier.recommendedTier(
            availableWidth: 900,
            hasFollowUpPicker: true,
            hasSchedulePicker: false,
            isStreaming: false
        ) == .regular
    )
    #expect(
        ComposeFooterDensityTier.recommendedTier(
            availableWidth: 900,
            hasFollowUpPicker: false,
            hasSchedulePicker: true,
            isStreaming: false
        ) == .compactSecondary
    )
    #expect(
        ComposeFooterDensityTier.recommendedTier(
            availableWidth: 900,
            hasFollowUpPicker: false,
            hasSchedulePicker: true,
            isStreaming: true
        ) == .compactAllSecondary
    )
}

@Test func composeFooterRecommendedTierHandlesEdgeWidthsAndMonotonicity() {
    #expect(
        ComposeFooterDensityTier.recommendedTier(
            availableWidth: 0,
            hasFollowUpPicker: false,
            hasSchedulePicker: false,
            isStreaming: false
        ) == .compactAllSecondary
    )
    #expect(
        ComposeFooterDensityTier.recommendedTier(
            availableWidth: -120,
            hasFollowUpPicker: false,
            hasSchedulePicker: false,
            isStreaming: false
        ) == .compactAllSecondary
    )
    #expect(
        ComposeFooterDensityTier.recommendedTier(
            availableWidth: .nan,
            hasFollowUpPicker: false,
            hasSchedulePicker: false,
            isStreaming: false
        ) == .compactAllSecondary
    )
    #expect(
        ComposeFooterDensityTier.recommendedTier(
            availableWidth: .infinity,
            hasFollowUpPicker: true,
            hasSchedulePicker: true,
            isStreaming: true
        ) == .regular
    )

    let rank: (ComposeFooterDensityTier) -> Int = { tier in
        switch tier {
        case .compactAllSecondary: 0
        case .compactSecondary: 1
        case .regular: 2
        }
    }

    let widths: [Double] = [480, 580, 620, 660, 700, 720, 860, 900, 1100]
    for followUp in [false, true] {
        for schedule in [false, true] {
            for streaming in [false, true] {
                var previousRank = 0
                for width in widths {
                    let current = ComposeFooterDensityTier.recommendedTier(
                        availableWidth: width,
                        hasFollowUpPicker: followUp,
                        hasSchedulePicker: schedule,
                        isStreaming: streaming
                    )
                    let currentRank = rank(current)
                    #expect(currentRank >= previousRank)
                    previousRank = currentRank
                }
            }
        }
    }
}
