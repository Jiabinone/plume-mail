import AppKit
import PlumeAppCore
import PlumeClient
import PlumeComposeKit
import PlumeModels
import SwiftUI

/// Compact Compose footer toolbar trigger for the Multi-Recipient Dual-Language & Split-Audience AI Studio.
/// Live-detects recipient languages from `To` / `Cc` / `Bcc` and highlights mixed-language audiences with a subtle badge.
package struct ComposeDualLanguageAudienceButtonView: View {
    @Bindable package var store: AppStore
    package var isMarkdown: Bool
    package var compact: Bool = false
    package let onDraftMutated: () -> Void

    @Environment(\.plumePalette) private var palette
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var showStudioSheet: Bool = false

    package init(
        store: AppStore,
        isMarkdown: Bool,
        compact: Bool = false,
        onDraftMutated: @escaping () -> Void
    ) {
        self.store = store
        self.isMarkdown = isMarkdown
        self.compact = compact
        self.onDraftMutated = onDraftMutated
    }

    private var localeCode: String { store.effectiveLocaleCode }

    private var defaultPrimaryLanguage: TranslationTargetLanguage {
        AppLanguage.from(code: localeCode) == .zhHans ? .zhHans : .en
    }

    private var detection: ComposeAudienceDetectionSummary {
        ComposeDualLanguageAudienceEngine.detectAudience(
            to: store.composeState.to,
            cc: store.composeState.cc,
            bcc: store.composeState.bcc,
            defaultPrimary: defaultPrimaryLanguage,
            localeCode: localeCode
        )
    }

    private func l(_ key: String) -> String {
        ComposeDualLanguageAudienceL10n.string(key, localeCode: localeCode)
    }

    private func lf(_ key: String, _ args: CVarArg...) -> String {
        ComposeDualLanguageAudienceL10n.formatArgs(key, localeCode: localeCode, arguments: args)
    }

    package var body: some View {
        let pillShape = PlumeMetrics.roundedShape(PlumeMetrics.radiusSm + 1)
        let isMixed = detection.isMixedAudience
        let langCount = detection.languageCount
        let isHighlighted = showStudioSheet || isMixed

        Button {
            PlumeMotion.perform(PlumeMotion.snappy, reduceMotion: reduceMotion) {
                showStudioSheet = true
            }
        } label: {
            HStack(spacing: 4) {
                Image(systemName: "globe")
                    .font(.system(size: 12, weight: .medium))

                if !compact && !isMixed {
                    Text(l("dual_lang.toolbar.label"))
                        .plumeFont(PlumeTypography.caption)
                        .fontWeight(.medium)
                        .lineLimit(1)
                }

                if isMixed {
                    let badgeText = compact
                        ? "\(langCount)"
                        : lf("dual_lang.toolbar.badge_fmt", Int64(langCount))
                    Text(badgeText)
                        .plumeFont(PlumeTypography.badgeCount)
                        .foregroundStyle(showStudioSheet ? palette.accentPrimary : palette.accentAi)
                        .padding(.horizontal, 5)
                        .padding(.vertical, 0.5)
                        .background(
                            Capsule().fill(
                                (showStudioSheet ? palette.accentPrimary : palette.accentAi)
                                    .opacity(palette.isDark ? 0.22 : 0.14)
                            )
                        )
                        .lineLimit(1)
                }
            }
            .foregroundStyle(
                showStudioSheet
                    ? palette.accentPrimary
                    : (isMixed ? palette.accentAi : palette.inkSecondary)
            )
            .padding(.horizontal, isMixed ? (compact ? 6 : 7.5) : (compact ? 7 : 8.5))
            .padding(.vertical, 6)
            .background(
                pillShape.fill(
                    showStudioSheet
                        ? palette.accentPrimarySoft
                        : (isMixed ? palette.accentAiSoft : palette.surfaceSubtle)
                )
            )
            .overlay(
                pillShape.strokeBorder(
                    isHighlighted
                        ? (showStudioSheet ? palette.accentPrimary : palette.accentAi).opacity(0.32)
                        : palette.borderStrong.opacity(0.72),
                    lineWidth: 1
                )
            )
            .contentShape(pillShape)
        }
        .buttonStyle(PlumePressButtonStyle())
        .focusEffectDisabled()
        .fixedSize()
        .help(l("dual_lang.toolbar.help"))
        .accessibilityLabel(l("dual_lang.toolbar.accessibility"))
        .sheet(isPresented: $showStudioSheet) {
            ComposeDualLanguageAudienceStudioSheetView(
                store: store,
                isMarkdown: isMarkdown,
                onDraftMutated: onDraftMutated
            )
        }
    }
}
