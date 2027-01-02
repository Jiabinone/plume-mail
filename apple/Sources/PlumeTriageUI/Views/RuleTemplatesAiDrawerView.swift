import PlumeAppCore
import PlumeModels
import PlumeTriageKit
import SwiftUI

package struct RuleTemplatesAiDrawerView: View {
    package let localeCode: String
    package let isDemoActive: Bool
    package let isAiEnabled: Bool
    package let selectedTemplate: MailRuleTemplate
    package let plan: RuleTemplateAiLocalizedPlan?
    package let enabledConditionIds: Set<String>
    package let isLoading: Bool
    package let isInstalling: Bool
    package let errorMessage: String?
    package let installFeedback: String?
    package let onSelectTemplate: (MailRuleTemplate) -> Void
    package let onRefresh: () -> Void
    package let onOpenStudio: () -> Void
    package let onCollapse: () -> Void
    package let onInstallLocalized: () -> Void
    package let onOpenInEditor: () -> Void

    @Environment(\.plumePalette) private var palette

    private func t(_ key: String) -> String {
        RuleTemplatesAiL10n.string(key, localeCode: localeCode)
    }

    private func tf(_ key: String, _ args: CVarArg...) -> String {
        let template = t(key)
        return String(format: template, locale: Locale(identifier: localeCode), arguments: args)
    }

    package var body: some View {
        let shape = PlumeMetrics.roundedShape(PlumeMetrics.radiusMd)
        VStack(alignment: .leading, spacing: PlumeMetrics.space2 + 2) {
            drawerHeader

            if let errorMessage, !errorMessage.isEmpty {
                bannerStrip(
                    text: errorMessage,
                    icon: "exclamationmark.triangle.fill",
                    tint: palette.accentWarning,
                    background: palette.accentWarningSoft
                )
            }

            if let installFeedback, !installFeedback.isEmpty {
                bannerStrip(
                    text: installFeedback,
                    icon: "checkmark.circle.fill",
                    tint: palette.accentSuccess,
                    background: palette.accentSuccessSoft
                )
            }

            if isLoading && plan == nil {
                HStack(spacing: PlumeMetrics.space2) {
                    ProgressView().controlSize(.small)
                    Text(t("rules.ai_localizer.drawer.loading"))
                        .plumeFont(PlumeTypography.caption)
                        .foregroundStyle(palette.inkSecondary)
                }
                .padding(.vertical, 6)
            } else if let plan {
                if !plan.usedLiveAi && !isDemoActive && !isAiEnabled {
                    bannerStrip(
                        text: t("rules.ai_localizer.drawer.ai_off_hint"),
                        icon: "sparkles",
                        tint: palette.accentAi,
                        background: palette.accentAiSoft
                    )
                }

                templateSummaryRow(plan)
                kpiPillsRow(plan)
                expandedKeywordsPreview(plan)

                HStack(spacing: PlumeMetrics.space2) {
                    Button(action: onInstallLocalized) {
                        HStack(spacing: 5) {
                            if isInstalling {
                                ProgressView().controlSize(.mini).scaleEffect(0.75)
                            } else {
                                Image(systemName: "checkmark.seal.fill")
                                    .font(.system(size: 11, weight: .semibold))
                            }
                            Text(t(isInstalling ? "rules.ai_localizer.drawer.installing" : "rules.ai_localizer.drawer.install_localized"))
                        }
                    }
                    .buttonStyle(SettingsActionButtonStyle(variant: .primary, compact: true))
                    .focusEffectDisabled()
                    .disabled(isInstalling || isLoading)

                    Button(action: onOpenInEditor) {
                        Label(t("rules.ai_localizer.drawer.open_editor"), systemImage: "slider.horizontal.3")
                    }
                    .buttonStyle(SettingsActionButtonStyle(variant: .secondary, compact: true))
                    .focusEffectDisabled()
                    .disabled(isInstalling)

                    Spacer(minLength: 0)
                }
            }
        }
        .padding(PlumeMetrics.space3)
        .background(shape.fill(palette.canvasList.opacity(0.65)))
        .overlay(shape.strokeBorder(palette.accentAi.opacity(0.24), lineWidth: 1))
    }

    private var drawerHeader: some View {
        HStack(spacing: PlumeMetrics.space2) {
            Image(systemName: "sparkles")
                .font(.system(size: 12, weight: .semibold))
                .foregroundStyle(palette.accentAi)

            Text(t("rules.ai_localizer.drawer.title"))
                .plumeFont(PlumeTypography.callout)
                .fontWeight(.semibold)
                .foregroundStyle(palette.inkPrimary)
                .lineLimit(1)

            if let plan {
                sourceBadge(plan)
            }

            Spacer(minLength: PlumeMetrics.space2)

            Button(action: onRefresh) {
                Label(t("rules.ai_localizer.drawer.refresh"), systemImage: "arrow.clockwise")
            }
            .buttonStyle(SettingsActionButtonStyle(variant: .secondary, compact: true))
            .focusEffectDisabled()
            .disabled(isLoading)

            Button(action: onOpenStudio) {
                Label(t("rules.ai_localizer.drawer.open_studio"), systemImage: "wand.and.stars")
            }
            .buttonStyle(SettingsActionButtonStyle(variant: .primary, compact: true))
            .focusEffectDisabled()
            .disabled(plan == nil)

            Button(action: onCollapse) {
                HStack(spacing: 3) {
                    Text(t("rules.ai_localizer.drawer.collapse"))
                    Image(systemName: "chevron.up")
                        .font(.system(size: 9.5, weight: .semibold))
                }
                .plumeFont(PlumeTypography.timestamp)
                .foregroundStyle(palette.inkSecondary)
            }
            .buttonStyle(.plain)
            .focusEffectDisabled()
        }
    }

    private func templateSummaryRow(_ plan: RuleTemplateAiLocalizedPlan) -> some View {
        HStack(spacing: PlumeMetrics.space2) {
            Menu {
                ForEach(MailRuleTemplate.builtInTemplates()) { tpl in
                    Button {
                        onSelectTemplate(tpl)
                    } label: {
                        HStack {
                            Text(RuleTemplatesAndPortabilityL10n.string(tpl.titleKey, localeCode: localeCode))
                            if tpl.id == selectedTemplate.id {
                                Image(systemName: "checkmark")
                            }
                        }
                    }
                }
            } label: {
                HStack(spacing: 5) {
                    Image(systemName: selectedTemplate.icon)
                        .font(.system(size: 11, weight: .semibold))
                        .foregroundStyle(palette.accentPrimary)
                    Text(RuleTemplatesAndPortabilityL10n.string(selectedTemplate.titleKey, localeCode: localeCode))
                        .plumeFont(PlumeTypography.caption)
                        .fontWeight(.semibold)
                        .foregroundStyle(palette.inkPrimary)
                    Image(systemName: "chevron.up.chevron.down")
                        .font(.system(size: 9, weight: .semibold))
                        .foregroundStyle(palette.inkTertiary)
                }
                .padding(.horizontal, 8)
                .padding(.vertical, 4)
                .background(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm).fill(palette.surfaceSubtle))
                .overlay(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm).strokeBorder(palette.borderSubtle, lineWidth: 1))
            }
            .menuStyle(.borderlessButton)
            .fixedSize()

            Text(plan.ruleSummary)
                .plumeFont(PlumeTypography.caption)
                .foregroundStyle(palette.inkSecondary)
                .lineLimit(2)
        }
    }

    private func kpiPillsRow(_ plan: RuleTemplateAiLocalizedPlan) -> some View {
        let riskTint: (Color, Color) = switch plan.riskLevel {
        case .low: (palette.accentSuccess, palette.accentSuccessSoft)
        case .moderate: (palette.accentWarning, palette.accentWarningSoft)
        case .high: (palette.accentDanger, palette.accentDangerSoft)
        }
        let activeCount = enabledConditionIds.isEmpty
            ? plan.factCheck.validConditionCount
            : min(10, plan.conditionDiffs.filter { enabledConditionIds.contains($0.id) }.count)

        return PlumeFlowLayout(horizontalSpacing: 6, verticalSpacing: 6) {
            pillBadge(
                tf("rules.ai_localizer.drawer.coverage", Int64(plan.baseLanguageCount), Int64(plan.expandedLanguageCount)),
                tint: palette.accentAi,
                background: palette.accentAiSoft
            )
            pillBadge(
                tf("rules.ai_localizer.drawer.added_keywords", Int64(plan.addedConditionCount)),
                tint: palette.accentPrimary,
                background: palette.accentPrimarySoft
            )
            pillBadge(
                tf("rules.ai_localizer.drawer.hits_count", Int64(plan.matchSamples.count)),
                tint: palette.inkPrimary,
                background: palette.surfaceSubtle
            )
            if plan.potentialFalsePositiveCount > 0 {
                pillBadge(
                    tf("rules.ai_localizer.drawer.fp_count", Int64(plan.potentialFalsePositiveCount)),
                    tint: palette.accentWarning,
                    background: palette.accentWarningSoft
                )
            }
            pillBadge(
                plan.riskLevel.localizedLabel(localeCode: localeCode),
                tint: riskTint.0,
                background: riskTint.1
            )
            pillBadge(
                tf("rules.ai_localizer.badge.fact_guard", Int64(activeCount), Int64(plan.factCheck.validActionCount)),
                tint: palette.accentSuccess,
                background: palette.accentSuccessSoft
            )
        }
    }

    private func expandedKeywordsPreview(_ plan: RuleTemplateAiLocalizedPlan) -> some View {
        let added = plan.conditionDiffs.filter { !$0.isFromBaseTemplate }.prefix(6)
        return PlumeFlowLayout(horizontalSpacing: 5, verticalSpacing: 5) {
            ForEach(Array(added)) { diff in
                HStack(spacing: 4) {
                    Text(diff.languageCode)
                        .plumeFont(PlumeTypography.keycap)
                        .fontWeight(.bold)
                        .foregroundStyle(palette.accentAi)
                    Text(diff.value)
                        .plumeFont(PlumeTypography.timestamp)
                        .foregroundStyle(palette.inkPrimary)
                        .lineLimit(1)
                }
                .padding(.horizontal, 7)
                .padding(.vertical, 3)
                .background(PlumeMetrics.roundedShape(PlumeMetrics.radiusXs + 2).fill(palette.surfaceCard))
                .overlay(PlumeMetrics.roundedShape(PlumeMetrics.radiusXs + 2).strokeBorder(palette.borderSubtle, lineWidth: 1))
            }
        }
    }

    private func sourceBadge(_ plan: RuleTemplateAiLocalizedPlan) -> some View {
        let key: String
        let fg: Color
        let bg: Color
        if plan.isDemoData || isDemoActive {
            key = "rules.ai_localizer.badge.demo"
            fg = palette.accentAi
            bg = palette.accentAiSoft
        } else if plan.fromCache {
            key = "rules.ai_localizer.badge.cache"
            fg = palette.inkSecondary
            bg = palette.surfaceSubtle
        } else if plan.usedLiveAi {
            key = "rules.ai_localizer.badge.live"
            fg = palette.accentSuccess
            bg = palette.accentSuccessSoft
        } else {
            key = "rules.ai_localizer.badge.local"
            fg = palette.accentPrimary
            bg = palette.accentPrimarySoft
        }
        return pillBadge(t(key), tint: fg, background: bg)
    }

    private func bannerStrip(text: String, icon: String, tint: Color, background: Color) -> some View {
        let shape = PlumeMetrics.roundedShape(PlumeMetrics.radiusSm)
        return HStack(alignment: .top, spacing: 6) {
            Image(systemName: icon)
                .font(.system(size: 11.5, weight: .semibold))
                .foregroundStyle(tint)
                .padding(.top, 1)
            Text(text)
                .plumeFont(PlumeTypography.caption)
                .foregroundStyle(palette.inkPrimary)
                .fixedSize(horizontal: false, vertical: true)
            Spacer(minLength: 0)
        }
        .padding(.horizontal, PlumeMetrics.space2 + 2)
        .padding(.vertical, 6)
        .background(shape.fill(background))
    }

    private func pillBadge(_ text: String, tint: Color, background: Color) -> some View {
        Text(text)
            .plumeFont(PlumeTypography.timestamp)
            .fontWeight(.semibold)
            .foregroundStyle(tint)
            .padding(.horizontal, 7.5)
            .padding(.vertical, 2.5)
            .background(Capsule().fill(background))
            .fixedSize(horizontal: true, vertical: false)
    }
}
