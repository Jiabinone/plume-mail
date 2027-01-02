import PlumeAppCore
import PlumeModels
import PlumeTriageKit
import SwiftUI

package struct OutboxRecoveryAiDrawerView: View {
    package let localeCode: String
    package let isDemoActive: Bool
    package let isAiEnabled: Bool
    package let diagnosis: OutboxRecoveryAiDiagnosis?
    package let isLoading: Bool
    package let errorMessage: String?
    package let isActionBusy: Bool
    package let onRefresh: () -> Void
    package let onOpenStudio: () -> Void
    package let onCollapse: () -> Void
    package let onStepAction: (OutboxAiStepActionHint) -> Void

    @Environment(\.plumePalette) private var palette

    package init(
        localeCode: String,
        isDemoActive: Bool,
        isAiEnabled: Bool,
        diagnosis: OutboxRecoveryAiDiagnosis?,
        isLoading: Bool,
        errorMessage: String?,
        isActionBusy: Bool,
        onRefresh: @escaping () -> Void,
        onOpenStudio: @escaping () -> Void,
        onCollapse: @escaping () -> Void,
        onStepAction: @escaping (OutboxAiStepActionHint) -> Void
    ) {
        self.localeCode = localeCode
        self.isDemoActive = isDemoActive
        self.isAiEnabled = isAiEnabled
        self.diagnosis = diagnosis
        self.isLoading = isLoading
        self.errorMessage = errorMessage
        self.isActionBusy = isActionBusy
        self.onRefresh = onRefresh
        self.onOpenStudio = onOpenStudio
        self.onCollapse = onCollapse
        self.onStepAction = onStepAction
    }

    private func t(_ key: String) -> String {
        OutboxRecoveryAiL10n.string(key, localeCode: localeCode)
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
                infoBanner(
                    text: errorMessage,
                    icon: "exclamationmark.triangle.fill",
                    tint: palette.accentWarning,
                    background: palette.accentWarningSoft
                )
            }

            if isLoading && diagnosis == nil {
                HStack(spacing: PlumeMetrics.space2) {
                    ProgressView().controlSize(.small)
                    Text(t("outbox_ai.drawer.loading"))
                        .plumeFont(PlumeTypography.caption)
                        .foregroundStyle(palette.inkSecondary)
                }
                .padding(.vertical, 6)
            } else if let diagnosis {
                if diagnosis.isHeuristicFallback && !isDemoActive && !isAiEnabled {
                    infoBanner(
                        text: t("outbox_ai.drawer.ai_off_hint"),
                        icon: "sparkles",
                        tint: palette.accentAi,
                        background: palette.accentAiSoft
                    )
                }

                badgesRow(diagnosis)

                Text(diagnosis.headline)
                    .plumeFont(PlumeTypography.callout)
                    .fontWeight(.semibold)
                    .foregroundStyle(palette.inkPrimary)
                    .fixedSize(horizontal: false, vertical: true)

                Text(diagnosis.plainExplanation)
                    .plumeFont(PlumeTypography.caption)
                    .foregroundStyle(palette.inkSecondary)
                    .fixedSize(horizontal: false, vertical: true)

                if !diagnosis.bilingualProtocolGloss.isEmpty {
                    VStack(alignment: .leading, spacing: 3) {
                        Text(t("outbox_ai.drawer.protocol_gloss"))
                            .plumeFont(PlumeTypography.timestamp)
                            .fontWeight(.semibold)
                            .foregroundStyle(palette.accentAi)
                        Text(diagnosis.bilingualProtocolGloss)
                            .plumeFont(PlumeTypography.caption)
                            .foregroundStyle(palette.inkPrimary)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                    .padding(PlumeMetrics.space2)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .background(
                        PlumeMetrics.roundedShape(PlumeMetrics.radiusSm)
                            .fill(palette.surfaceCard.opacity(0.85))
                    )
                    .overlay(
                        PlumeMetrics.roundedShape(PlumeMetrics.radiusSm)
                            .strokeBorder(palette.borderSubtle, lineWidth: 1)
                    )
                }

                if !diagnosis.checklist.isEmpty {
                    VStack(alignment: .leading, spacing: 6) {
                        Text(t("outbox_ai.drawer.checklist_title"))
                            .plumeFont(PlumeTypography.timestamp)
                            .fontWeight(.semibold)
                            .foregroundStyle(palette.inkSecondary)

                        ForEach(diagnosis.checklist.prefix(4)) { step in
                            checklistRow(step)
                        }
                    }
                    .padding(.top, 2)
                }
            }
        }
        .padding(PlumeMetrics.space3)
        .background(shape.fill(palette.canvasList.opacity(0.68)))
        .overlay(shape.strokeBorder(palette.accentAi.opacity(0.24), lineWidth: 1))
    }

    private var drawerHeader: some View {
        HStack(spacing: PlumeMetrics.space2) {
            HStack(spacing: 6) {
                Image(systemName: "sparkles")
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundStyle(palette.accentAi)

                Text(t("outbox_ai.drawer.title"))
                    .plumeFont(PlumeTypography.callout)
                    .fontWeight(.semibold)
                    .foregroundStyle(palette.inkPrimary)
                    .lineLimit(1)

                if let diagnosis {
                    sourceBadge(diagnosis)
                }
            }
            .layoutPriority(1)

            Spacer(minLength: 4)

            HStack(spacing: 6) {
                Button(action: onRefresh) {
                    Image(systemName: "arrow.clockwise")
                        .font(.system(size: 11, weight: .semibold))
                }
                .buttonStyle(SettingsActionButtonStyle(variant: .secondary, compact: true))
                .help(t("outbox_ai.drawer.refresh_help"))
                .focusEffectDisabled()
                .disabled(isLoading)

                Button(action: onOpenStudio) {
                    Label(t("outbox_ai.drawer.open_studio"), systemImage: "wand.and.stars")
                        .lineLimit(1)
                }
                .buttonStyle(SettingsActionButtonStyle(variant: .primary, compact: true))
                .fixedSize(horizontal: true, vertical: false)
                .focusEffectDisabled()
                .disabled(diagnosis == nil)

                Button(action: onCollapse) {
                    HStack(spacing: 3) {
                        Text(t("outbox_ai.drawer.collapse"))
                        Image(systemName: "chevron.up")
                            .font(.system(size: 9.5, weight: .semibold))
                    }
                    .plumeFont(PlumeTypography.timestamp)
                    .foregroundStyle(palette.inkSecondary)
                }
                .buttonStyle(.plain)
                .fixedSize(horizontal: true, vertical: false)
                .focusEffectDisabled()
            }
        }
    }

    private func badgesRow(_ diagnosis: OutboxRecoveryAiDiagnosis) -> some View {
        let style = verdictStyle(diagnosis.verdict)
        return PlumeFlowLayout(horizontalSpacing: 6, verticalSpacing: 6) {
            HStack(spacing: 4) {
                Image(systemName: diagnosis.verdict.iconName)
                    .font(.system(size: 10, weight: .semibold))
                Text(diagnosis.verdict.localizedTitle(localeCode: localeCode))
                    .plumeFont(PlumeTypography.timestamp)
                    .fontWeight(.semibold)
            }
            .foregroundStyle(style.fg)
            .padding(.horizontal, 8)
            .padding(.vertical, 3)
            .background(Capsule().fill(style.bg))
            .fixedSize(horizontal: true, vertical: false)

            let sanitizeLabel = diagnosis.redactedCredentialCount > 0
                ? tf("outbox_ai.drawer.redacted_badge", Int64(diagnosis.redactedCredentialCount))
                : t("outbox_ai.drawer.clean_log_badge")
            pillBadge(
                sanitizeLabel,
                icon: "lock.shield",
                tint: diagnosis.redactedCredentialCount > 0 ? palette.accentAi : palette.inkSecondary,
                background: diagnosis.redactedCredentialCount > 0 ? palette.accentAiSoft : palette.surfaceSubtle
            )

            let fgText = diagnosis.factCheck.passed
                ? tf(
                    "outbox_ai.drawer.fact_guard.passed",
                    Int64(diagnosis.factCheck.verifiedAttempts),
                    Int64(diagnosis.factCheck.verifiedRecipientCount)
                )
                : tf(
                    "outbox_ai.drawer.fact_guard.clamped",
                    Int64(max(1, diagnosis.factCheck.notes.count))
                )
            pillBadge(
                fgText,
                icon: diagnosis.factCheck.passed ? "checkmark.seal.fill" : "exclamationmark.shield.fill",
                tint: diagnosis.factCheck.passed ? palette.accentSuccess : palette.accentWarning,
                background: diagnosis.factCheck.passed ? palette.accentSuccessSoft : palette.accentWarningSoft
            )
        }
    }

    private func checklistRow(_ step: OutboxAiChecklistStep) -> some View {
        HStack(alignment: .top, spacing: 8) {
            Text("\(step.order)")
                .font(.system(size: 10.5, weight: .bold))
                .foregroundStyle(palette.accentPrimary)
                .frame(width: 18, height: 18)
                .background(Circle().fill(palette.accentPrimarySoft))
                .padding(.top, 1)

            VStack(alignment: .leading, spacing: 2) {
                Text(step.title)
                    .plumeFont(PlumeTypography.caption)
                    .fontWeight(.semibold)
                    .foregroundStyle(palette.inkPrimary)
                Text(step.detail)
                    .plumeFont(PlumeTypography.timestamp)
                    .foregroundStyle(palette.inkSecondary)
                    .fixedSize(horizontal: false, vertical: true)
            }

            Spacer(minLength: 4)

            if let actionTitle = stepActionTitle(for: step.actionHint) {
                Button {
                    onStepAction(step.actionHint)
                } label: {
                    Text(actionTitle)
                        .plumeFont(PlumeTypography.timestamp)
                        .fontWeight(.medium)
                }
                .buttonStyle(SettingsActionButtonStyle(variant: .secondary, compact: true))
                .fixedSize(horizontal: true, vertical: false)
                .disabled(isActionBusy)
            }
        }
        .padding(.horizontal, 8)
        .padding(.vertical, 6)
        .background(
            PlumeMetrics.roundedShape(PlumeMetrics.radiusSm)
                .fill(palette.surfaceCard.opacity(0.65))
        )
    }

    private func stepActionTitle(for hint: OutboxAiStepActionHint) -> String? {
        switch hint {
        case .openAccountsSettings:
            return t("outbox_ai.drawer.step_action.accounts")
        case .restoreDraft:
            return t("outbox_ai.drawer.step_action.draft")
        case .retryNow:
            return t("outbox_ai.drawer.step_action.retry")
        case .none, .openStudio:
            return nil
        }
    }

    private func sourceBadge(_ diagnosis: OutboxRecoveryAiDiagnosis) -> some View {
        let key: String
        let fg: Color
        let bg: Color
        if diagnosis.isDemo {
            key = "outbox_ai.drawer.source.demo"
            fg = palette.accentAi
            bg = palette.accentAiSoft
        } else if diagnosis.fromCache {
            key = "outbox_ai.drawer.source.cache"
            fg = palette.inkSecondary
            bg = palette.surfaceSubtle
        } else if diagnosis.isHeuristicFallback {
            key = "outbox_ai.drawer.source.local"
            fg = palette.accentWarning
            bg = palette.accentWarningSoft
        } else {
            key = "outbox_ai.drawer.source.live"
            fg = palette.accentSuccess
            bg = palette.accentSuccessSoft
        }
        return pillBadge(t(key), icon: nil, tint: fg, background: bg)
    }

    private func verdictStyle(_ verdict: OutboxAiRecoveryVerdict) -> (fg: Color, bg: Color) {
        switch verdict {
        case .safeImmediateRetry:
            return (palette.accentSuccess, palette.accentSuccessSoft)
        case .fixCredentialsFirst, .verifyRecipientOrDns:
            return (palette.accentDanger, palette.accentDangerSoft)
        case .shrinkOrRewriteFirst:
            return (palette.accentWarning, palette.accentWarningSoft)
        }
    }

    private func pillBadge(_ text: String, icon: String?, tint: Color, background: Color) -> some View {
        HStack(spacing: 4) {
            if let icon {
                Image(systemName: icon)
                    .font(.system(size: 9.5, weight: .semibold))
            }
            Text(text)
                .plumeFont(PlumeTypography.timestamp)
                .fontWeight(.semibold)
        }
        .foregroundStyle(tint)
        .padding(.horizontal, 7.5)
        .padding(.vertical, 2.5)
        .background(Capsule().fill(background))
        .fixedSize(horizontal: true, vertical: false)
    }

    private func infoBanner(text: String, icon: String, tint: Color, background: Color) -> some View {
        let shape = PlumeMetrics.roundedShape(PlumeMetrics.radiusSm)
        return HStack(spacing: 6) {
            Image(systemName: icon)
                .font(.system(size: 11.5, weight: .semibold))
                .foregroundStyle(tint)
            Text(text)
                .plumeFont(PlumeTypography.caption)
                .foregroundStyle(palette.inkPrimary)
                .fixedSize(horizontal: false, vertical: true)
        }
        .padding(PlumeMetrics.space2)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(shape.fill(background))
    }
}
