import PlumeAppCore
import PlumeModels
import PlumeTriageKit
import SwiftUI

/// Compact inline AI Catch-Up briefing drawer embedded inside `FocusHeldTriageSectionView`.
package struct FocusCatchUpAiDrawerView: View {
    package let brief: FocusAiCatchUpBrief?
    package let isLoading: Bool
    package let errorMessage: String?
    package let targetLanguage: TranslationTargetLanguage
    package let isAiEnabled: Bool
    package let isDemoMode: Bool
    package let localeCode: String
    package let onSelectTargetLanguage: (TranslationTargetLanguage) -> Void
    package let onRefresh: () -> Void
    package let onOpenStudio: () -> Void
    package let onOpenAiSettings: () -> Void

    @Environment(\.plumePalette) private var palette

    package init(
        brief: FocusAiCatchUpBrief?,
        isLoading: Bool,
        errorMessage: String?,
        targetLanguage: TranslationTargetLanguage,
        isAiEnabled: Bool,
        isDemoMode: Bool,
        localeCode: String,
        onSelectTargetLanguage: @escaping (TranslationTargetLanguage) -> Void,
        onRefresh: @escaping () -> Void,
        onOpenStudio: @escaping () -> Void,
        onOpenAiSettings: @escaping () -> Void
    ) {
        self.brief = brief
        self.isLoading = isLoading
        self.errorMessage = errorMessage
        self.targetLanguage = targetLanguage
        self.isAiEnabled = isAiEnabled
        self.isDemoMode = isDemoMode
        self.localeCode = localeCode
        self.onSelectTargetLanguage = onSelectTargetLanguage
        self.onRefresh = onRefresh
        self.onOpenStudio = onOpenStudio
        self.onOpenAiSettings = onOpenAiSettings
    }

    private func lc(_ key: String) -> String {
        FocusCatchUpAiL10n.string(key, localeCode: localeCode)
    }

    package var body: some View {
        let shape = PlumeMetrics.roundedShape(PlumeMetrics.radiusMd)
        VStack(alignment: .leading, spacing: PlumeMetrics.space2) {
            headerRow

            if isLoading && brief == nil {
                loadingRow
            } else if let brief {
                briefContent(brief)
            }

            if let errorMessage, !errorMessage.isEmpty {
                errorRow(errorMessage)
            }

            if !isAiEnabled && !isDemoMode {
                aiDisabledRow
            }

            PlumeSubtlePillButton(
                title: lc("catchup_ai.drawer.open_studio"),
                systemImage: "sparkles.rectangle.stack",
                prominentTint: palette.accentAi,
                isDisabled: isLoading && brief == nil
            ) {
                onOpenStudio()
            }
        }
        .padding(PlumeMetrics.space2 + 2)
        .background(
            shape.fill(palette.accentAiSoft.opacity(palette.isDark ? 0.36 : 0.48))
        )
        .overlay(
            shape.strokeBorder(palette.accentAi.opacity(palette.isDark ? 0.34 : 0.22), lineWidth: 1)
        )
    }

    // MARK: - Subviews

    private var headerRow: some View {
        HStack(spacing: 6) {
            Image(systemName: "sparkles")
                .font(.system(size: 11, weight: .semibold))
                .foregroundStyle(palette.accentAi)

            Text(lc("catchup_ai.drawer.title"))
                .plumeFont(PlumeTypography.caption)
                .fontWeight(.semibold)
                .foregroundStyle(palette.inkPrimary)
                .lineLimit(1)

            if let brief {
                if brief.isDemo {
                    statusTag(lc("catchup_ai.drawer.demo_badge"), tint: palette.accentAi)
                } else if brief.isHeuristicFallback {
                    statusTag(lc("catchup_ai.drawer.heuristic_badge"), tint: palette.accentWarning)
                }
                if brief.glossaryAppliedCount > 0 {
                    statusTag(
                        FocusCatchUpAiL10n.format(
                            "catchup_ai.drawer.glossary_badge",
                            localeCode: localeCode,
                            Int64(brief.glossaryAppliedCount)
                        ),
                        tint: palette.accentPrimary
                    )
                }
            }

            Spacer(minLength: 4)

            languageMenu

            PlumeIconButton(
                systemImage: "arrow.clockwise",
                isDisabled: isLoading,
                size: 22,
                iconSize: 10,
                helpText: lc("catchup_ai.drawer.refresh_help"),
                accessibilityLabelText: lc("catchup_ai.drawer.refresh_help"),
                action: onRefresh
            )
        }
    }

    private var languageMenu: some View {
        Menu {
            ForEach(TranslationTargetLanguage.allCases) { lang in
                Button {
                    guard targetLanguage != lang else { return }
                    onSelectTargetLanguage(lang)
                } label: {
                    HStack {
                        Text(lang.nativeName)
                        if targetLanguage == lang {
                            Image(systemName: "checkmark")
                        }
                    }
                }
            }
        } label: {
            HStack(spacing: 3) {
                Image(systemName: "globe")
                    .font(.system(size: 9.5, weight: .semibold))
                    .foregroundStyle(palette.accentPrimary)
                Text(targetLanguage.nativeName)
                    .font(.system(size: 10, weight: .medium))
                    .foregroundStyle(palette.inkPrimary)
                    .lineLimit(1)
            }
            .padding(.horizontal, 6)
            .padding(.vertical, 2.5)
            .background(Capsule().fill(palette.surfaceCardElevated))
            .overlay(Capsule().strokeBorder(palette.borderSubtle, lineWidth: 0.8))
        }
        .menuStyle(.borderlessButton)
        .fixedSize(horizontal: true, vertical: false)
    }

    private var loadingRow: some View {
        HStack(spacing: PlumeMetrics.space2) {
            ProgressView()
                .controlSize(.mini)
                .scaleEffect(0.75)
            Text(lc("catchup_ai.drawer.loading"))
                .plumeFont(PlumeTypography.caption)
                .foregroundStyle(palette.inkSecondary)
                .lineLimit(1)
        }
        .padding(.vertical, 4)
    }

    private func briefContent(_ brief: FocusAiCatchUpBrief) -> some View {
        VStack(alignment: .leading, spacing: 5) {
            HStack(spacing: 5) {
                Text(brief.headline)
                    .plumeFont(PlumeTypography.callout)
                    .fontWeight(.semibold)
                    .foregroundStyle(palette.inkPrimary)
                    .fixedSize(horizontal: false, vertical: true)
                if isLoading {
                    ProgressView()
                        .controlSize(.mini)
                        .scaleEffect(0.7)
                }
            }

            Text(brief.executiveSummary)
                .plumeFont(PlumeTypography.caption)
                .foregroundStyle(palette.inkSecondary)
                .lineLimit(3)
                .fixedSize(horizontal: false, vertical: true)

            HStack(spacing: 5) {
                bucketPill(
                    bucket: .interruptNow,
                    count: brief.count(for: .interruptNow),
                    fg: palette.accentDanger,
                    bg: palette.accentDangerSoft
                )
                bucketPill(
                    bucket: .replyLater,
                    count: brief.count(for: .replyLater),
                    fg: palette.accentWarning,
                    bg: palette.accentWarningSoft
                )
                bucketPill(
                    bucket: .safeArchive,
                    count: brief.count(for: .safeArchive),
                    fg: palette.accentSuccess,
                    bg: palette.accentSuccessSoft
                )
            }
            .padding(.top, 1)
        }
    }

    private func bucketPill(
        bucket: FocusAiTriageBucket,
        count: Int,
        fg: Color,
        bg: Color
    ) -> some View {
        HStack(spacing: 4) {
            Image(systemName: bucket.systemImage)
                .font(.system(size: 9, weight: .semibold))
            Text(lc("catchup_ai.bucket.short.\(bucket.rawValue)"))
                .font(.system(size: 10, weight: .semibold))
                .lineLimit(1)
            Text("\(count)")
                .font(.system(size: 10, weight: .bold).monospacedDigit())
        }
        .foregroundStyle(fg)
        .frame(maxWidth: .infinity)
        .padding(.horizontal, 6)
        .padding(.vertical, 3.5)
        .background(Capsule().fill(bg))
    }

    private func statusTag(_ text: String, tint: Color) -> some View {
        Text(text)
            .font(.system(size: 9.5, weight: .semibold))
            .foregroundStyle(tint)
            .padding(.horizontal, 5)
            .padding(.vertical, 1.5)
            .background(Capsule().fill(palette.surfaceCardElevated))
            .lineLimit(1)
    }

    private func errorRow(_ message: String) -> some View {
        HStack(spacing: 5) {
            Image(systemName: "exclamationmark.triangle.fill")
                .font(.system(size: 9.5, weight: .semibold))
                .foregroundStyle(palette.accentWarning)
            Text(message)
                .font(.system(size: 10.5))
                .foregroundStyle(palette.inkSecondary)
                .lineLimit(2)
        }
    }

    private var aiDisabledRow: some View {
        HStack(spacing: 6) {
            Text(lc("catchup_ai.drawer.ai_disabled_hint"))
                .font(.system(size: 10.5))
                .foregroundStyle(palette.inkSecondary)
                .lineLimit(2)
            Spacer(minLength: 4)
            Button(lc("catchup_ai.drawer.open_settings")) {
                onOpenAiSettings()
            }
            .buttonStyle(PlumePressButtonStyle())
            .font(.system(size: 10.5, weight: .semibold))
            .foregroundStyle(palette.accentPrimary)
        }
    }
}
