import PlumeAppCore
import PlumeModels
import PlumeProductivityKit
import SwiftUI

extension SpotlightSettingsSectionView {
    private func sb(_ key: String) -> String {
        SpotlightAiBilingualL10n.string(key, localeCode: localeCode)
    }

    private func sbf(_ key: String, _ args: CVarArg...) -> String {
        let resolved = SpotlightIndexingL10n.resolvedLocaleCode(from: localeCode)
        let template = SpotlightAiBilingualL10n.string(key, localeCode: resolved)
        return String(format: template, locale: Locale(identifier: resolved), arguments: args)
    }

    var aiBilingualEnrichmentStrip: some View {
        let enrichedCount = spotlight.enrichedRecordCount
        let totalMessages = store.messages.count
        let activePack = spotlight.bilingualLanguagePack

        return HStack(alignment: .center, spacing: PlumeMetrics.space3) {
            ZStack {
                PlumeMetrics.roundedShape(PlumeMetrics.radiusSm)
                    .fill(palette.accentAiSoft)
                PlumeMetrics.roundedShape(PlumeMetrics.radiusSm)
                    .strokeBorder(palette.accentAi.opacity(palette.isDark ? 0.34 : 0.22), lineWidth: 1)
                Image(systemName: "sparkles")
                    .font(.system(size: 12.5, weight: .semibold))
                    .foregroundStyle(palette.accentAi)
            }
            .frame(width: 28, height: 28)

            VStack(alignment: .leading, spacing: 3) {
                HStack(spacing: 6) {
                    Text(sb("spotlight_ai.strip.title"))
                        .plumeFont(PlumeTypography.callout)
                        .fontWeight(.medium)
                        .foregroundStyle(palette.inkPrimary)

                    Text(activePack.shortBadge)
                        .plumeFont(PlumeTypography.keycap)
                        .foregroundStyle(palette.accentAi)
                        .padding(.horizontal, 6)
                        .padding(.vertical, 1.5)
                        .background(Capsule(style: .continuous).fill(palette.accentAiSoft))

                    if enrichedCount > 0 {
                        Text(sbf("spotlight_ai.strip.enriched_count", Int64(enrichedCount), Int64(max(enrichedCount, totalMessages))))
                            .plumeFont(PlumeTypography.badgeCount)
                            .foregroundStyle(palette.accentSuccess)
                            .padding(.horizontal, 6)
                            .padding(.vertical, 1.5)
                            .background(Capsule(style: .continuous).fill(palette.accentSuccessSoft))
                    } else {
                        Text(sb("spotlight_ai.strip.not_enriched"))
                            .plumeFont(PlumeTypography.caption)
                            .foregroundStyle(palette.inkTertiary)
                            .padding(.horizontal, 6)
                            .padding(.vertical, 1.5)
                            .background(Capsule(style: .continuous).fill(palette.surfaceSubtle))
                    }

                    if spotlight.preferences.privacySubjectAndSenderOnly {
                        HStack(spacing: 3) {
                            Image(systemName: "lock.shield.fill")
                                .font(.system(size: 9.5, weight: .semibold))
                            Text(sb("spotlight_ai.strip.privacy_badge"))
                                .plumeFont(PlumeTypography.caption)
                        }
                        .foregroundStyle(palette.accentPrimary)
                        .padding(.horizontal, 6)
                        .padding(.vertical, 1.5)
                        .background(Capsule(style: .continuous).fill(palette.accentPrimarySoft))
                    }
                }

                Text(sb("spotlight_ai.strip.subtitle"))
                    .plumeFont(PlumeTypography.caption)
                    .foregroundStyle(palette.inkTertiary)
                    .fixedSize(horizontal: false, vertical: true)
            }

            Spacer(minLength: PlumeMetrics.space2)

            Button {
                showAiBilingualStudio = true
            } label: {
                HStack(spacing: 5) {
                    Image(systemName: "sparkles")
                        .font(.system(size: 10.5, weight: .semibold))
                    Text(sb("spotlight_ai.strip.open_studio"))
                }
            }
            .buttonStyle(SettingsActionButtonStyle(variant: .secondary, compact: true))
            .disabled(!spotlight.preferences.isEnabled)
        }
    }

    var aiBilingualStudioSheet: some View {
        SpotlightAiBilingualStudioSheetView(
            store: store,
            spotlight: spotlight
        )
        .plumeThemeScope()
    }
}
