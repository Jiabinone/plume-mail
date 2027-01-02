import PlumeAppCore
import PlumeModels
import PlumeProductivityKit
import SwiftUI

/// Dedicated Atelier preview card rendering side-by-side bilingual panes,
/// factual preservation guard checks, cultural etiquette guidance, and apply actions.
package struct OutOfOfficeAiPreviewCardView: View {
    package let result: OutOfOfficeAiDraftResult
    package let isFromCache: Bool
    package let localeCode: String
    package let onApplyBilingual: () -> Void
    package let onApplyPrimaryOnly: () -> Void
    package let onCopyCombined: () -> Void

    @Environment(\.plumePalette) private var palette

    package init(
        result: OutOfOfficeAiDraftResult,
        isFromCache: Bool,
        localeCode: String,
        onApplyBilingual: @escaping () -> Void,
        onApplyPrimaryOnly: @escaping () -> Void,
        onCopyCombined: @escaping () -> Void
    ) {
        self.result = result
        self.isFromCache = isFromCache
        self.localeCode = localeCode
        self.onApplyBilingual = onApplyBilingual
        self.onApplyPrimaryOnly = onApplyPrimaryOnly
        self.onCopyCombined = onCopyCombined
    }

    private func t(_ key: String) -> String {
        OutOfOfficeAiL10n.string(key, localeCode: localeCode)
    }

    private func tf(_ key: String, _ args: CVarArg...) -> String {
        let isZh = localeCode.lowercased().hasPrefix("zh")
        return String(format: t(key), locale: Locale(identifier: isZh ? "zh_Hans" : "en"), arguments: args)
    }

    package var body: some View {
        SettingsSectionCard(
            title: t("ooo.ai.section.preview"),
            headerAccessory: { statusBadges }
        ) {
            subjectPrefixStrip

            if result.hasSecondaryPane, let secLang = result.secondaryLanguage, let secBody = result.secondaryBody {
                HStack(alignment: .top, spacing: PlumeMetrics.space3) {
                    languagePane(
                        roleLabel: t("ooo.ai.preview.primary_pane"),
                        language: result.primaryLanguage,
                        text: result.primaryBody,
                        accent: palette.accentPrimary
                    )
                    languagePane(
                        roleLabel: t("ooo.ai.preview.secondary_pane"),
                        language: secLang,
                        text: secBody,
                        accent: palette.accentAi
                    )
                }
            } else {
                languagePane(
                    roleLabel: t("ooo.ai.preview.primary_pane"),
                    language: result.primaryLanguage,
                    text: result.primaryBody,
                    accent: palette.accentPrimary
                )
            }

            SettingsRowDivider()
            factualGuardSection

            if !result.etiquetteNote.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                etiquetteBanner
            }

            SettingsRowDivider()
            actionBar
        }
    }

    private var statusBadges: some View {
        HStack(spacing: 6) {
            if isFromCache {
                badgePill(t("ooo.ai.badge.cached"), tint: palette.inkSecondary, soft: palette.surfaceSubtle)
            }
            if result.isDemoFallback {
                badgePill(t("ooo.ai.badge.demo"), tint: palette.accentAi, soft: palette.accentAiSoft)
            } else {
                badgePill(t("ooo.ai.badge.live"), tint: palette.accentPrimary, soft: palette.accentPrimarySoft)
            }
        }
    }

    private func badgePill(_ text: String, tint: Color, soft: Color) -> some View {
        Text(text)
            .plumeFont(PlumeTypography.timestamp)
            .fontWeight(.semibold)
            .foregroundStyle(tint)
            .padding(.horizontal, 8)
            .padding(.vertical, 3)
            .background(Capsule().fill(soft))
            .overlay(Capsule().strokeBorder(tint.opacity(palette.isDark ? 0.34 : 0.22), lineWidth: 1))
    }

    private var subjectPrefixStrip: some View {
        HStack(spacing: PlumeMetrics.space2) {
            Text(t("ooo.ai.preview.subject_prefix"))
                .plumeFont(PlumeTypography.timestamp)
                .fontWeight(.semibold)
                .foregroundStyle(palette.inkSecondary)
            Text(result.combinedSubjectPrefix)
                .plumeFont(PlumeTypography.callout)
                .fontWeight(.medium)
                .foregroundStyle(palette.inkPrimary)
                .textSelection(.enabled)
                .lineLimit(2)
            Spacer(minLength: 0)
        }
        .padding(.horizontal, PlumeMetrics.space3)
        .padding(.vertical, PlumeMetrics.space2)
        .background(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm).fill(palette.surfaceSubtle))
        .overlay(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm).strokeBorder(palette.borderSubtle, lineWidth: 1))
    }

    private func languagePane(
        roleLabel: String,
        language: OutOfOfficeAiLanguage,
        text: String,
        accent: Color
    ) -> some View {
        VStack(alignment: .leading, spacing: PlumeMetrics.space2) {
            HStack(spacing: 6) {
                Text(language.badgeCode)
                    .plumeFont(PlumeTypography.keycap)
                    .fontWeight(.bold)
                    .foregroundStyle(accent)
                    .padding(.horizontal, 6)
                    .padding(.vertical, 2)
                    .background(Capsule().fill(accent.opacity(palette.isDark ? 0.18 : 0.11)))
                Text("\(roleLabel) · \(language.nativeName)")
                    .plumeFont(PlumeTypography.caption)
                    .fontWeight(.semibold)
                    .foregroundStyle(palette.inkPrimary)
                    .lineLimit(1)
                Spacer(minLength: 4)
                Text(tf("ooo.ai.preview.chars_count", Int64(text.count)))
                    .plumeFont(PlumeTypography.timestamp)
                    .foregroundStyle(palette.inkTertiary)
            }

            ScrollView {
                Text(text)
                    .plumeFont(PlumeTypography.callout)
                    .foregroundStyle(palette.inkPrimary)
                    .textSelection(.enabled)
                    .frame(maxWidth: .infinity, alignment: .leading)
            }
            .frame(minHeight: 112, maxHeight: 156)
            .padding(PlumeMetrics.space2 + 2)
            .background(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm).fill(palette.surfaceSubtle))
            .overlay(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm).strokeBorder(palette.borderSubtle, lineWidth: 1))
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private var factualGuardSection: some View {
        let hasSecondary = result.hasSecondaryPane
        let allOk = result.allFactsPreserved
        let statusTint = result.factChecks.isEmpty
            ? palette.inkSecondary
            : (allOk ? palette.accentSuccess : palette.accentWarning)

        return VStack(alignment: .leading, spacing: PlumeMetrics.space2) {
            HStack(spacing: 6) {
                Image(systemName: result.factChecks.isEmpty
                    ? "checkmark.shield"
                    : (allOk ? "checkmark.shield.fill" : "exclamationmark.shield.fill"))
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundStyle(statusTint)
                Text(t("ooo.ai.preview.facts_title"))
                    .plumeFont(PlumeTypography.caption)
                    .fontWeight(.semibold)
                    .foregroundStyle(palette.inkPrimary)
                Spacer(minLength: 4)
                Text(result.factChecks.isEmpty
                    ? t("ooo.ai.preview.facts_empty")
                    : (allOk ? t("ooo.ai.preview.facts_all_ok") : t("ooo.ai.preview.facts_warning")))
                    .plumeFont(PlumeTypography.timestamp)
                    .foregroundStyle(statusTint)
                    .lineLimit(1)
            }

            if !result.factChecks.isEmpty {
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 6) {
                        ForEach(result.factChecks) { item in
                            let preserved = item.isFullyPreserved(hasSecondary: hasSecondary)
                            let pillTint = preserved ? palette.accentSuccess : palette.accentWarning
                            HStack(spacing: 5) {
                                Image(systemName: preserved ? "checkmark.circle.fill" : "exclamationmark.triangle.fill")
                                    .font(.system(size: 10, weight: .semibold))
                                Text("\(item.label): \(item.token)")
                                    .plumeFont(PlumeTypography.timestamp)
                                    .fontWeight(.medium)
                                    .lineLimit(1)
                            }
                            .foregroundStyle(pillTint)
                            .padding(.horizontal, 8)
                            .padding(.vertical, 4)
                            .background(Capsule().fill(pillTint.opacity(palette.isDark ? 0.16 : 0.10)))
                            .overlay(Capsule().strokeBorder(pillTint.opacity(palette.isDark ? 0.30 : 0.22), lineWidth: 1))
                        }
                    }
                }
            }
        }
    }

    private var etiquetteBanner: some View {
        HStack(alignment: .top, spacing: PlumeMetrics.space2) {
            Image(systemName: "globe.asia.australia.fill")
                .font(.system(size: 12, weight: .semibold))
                .foregroundStyle(palette.accentAi)
                .padding(.top, 2)
            VStack(alignment: .leading, spacing: 2) {
                Text(t("ooo.ai.preview.etiquette_title"))
                    .plumeFont(PlumeTypography.timestamp)
                    .fontWeight(.semibold)
                    .foregroundStyle(palette.accentAi)
                Text(result.etiquetteNote)
                    .plumeFont(PlumeTypography.caption)
                    .foregroundStyle(palette.inkSecondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
            Spacer(minLength: 0)
        }
        .padding(PlumeMetrics.space2 + 2)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm).fill(palette.accentAiSoft))
        .overlay(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm).strokeBorder(palette.accentAi.opacity(palette.isDark ? 0.30 : 0.20), lineWidth: 1))
    }

    private var actionBar: some View {
        HStack(spacing: PlumeMetrics.space2) {
            Button {
                onApplyBilingual()
            } label: {
                HStack(spacing: 5) {
                    Image(systemName: "checkmark.circle")
                        .font(.system(size: 11, weight: .semibold))
                    Text(t("ooo.ai.action.apply_bilingual"))
                }
            }
            .buttonStyle(SettingsActionButtonStyle(variant: .primary, compact: true))

            if result.hasSecondaryPane {
                Button(t("ooo.ai.action.apply_primary")) {
                    onApplyPrimaryOnly()
                }
                .buttonStyle(SettingsActionButtonStyle(variant: .secondary, compact: true))
            }

            Spacer(minLength: 0)

            Button {
                onCopyCombined()
            } label: {
                HStack(spacing: 4) {
                    Image(systemName: "doc.on.doc")
                        .font(.system(size: 10.5, weight: .semibold))
                    Text(t("ooo.ai.action.copy_combined"))
                }
            }
            .buttonStyle(SettingsActionButtonStyle(variant: .secondary, compact: true))
        }
    }
}
