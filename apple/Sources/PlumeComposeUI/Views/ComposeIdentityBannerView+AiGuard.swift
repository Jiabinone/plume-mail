import PlumeAppCore
import PlumeComposeKit
import PlumeModels
import SwiftUI

extension ComposeIdentityBannerView {
    var effectiveDemoMode: Bool {
        isDemoMode || CommandLine.arguments.contains("--demo")
    }

    var localAuditReport: ComposeAudienceAuditReport {
        ComposeIdentityAiEngine.auditLocally(
            evaluation: evaluation,
            subject: subject,
            body: bodyText,
            localeCode: localeCode,
            isDemoFallback: effectiveDemoMode
        )
    }

    @ViewBuilder
    func aiGuardTriggerButton(audit: ComposeAudienceAuditReport, compactOnWarningBanner: Bool) -> some View {
        let pillShape = PlumeMetrics.roundedShape(PlumeMetrics.radiusSm)
        let isRisky = audit.riskLevel != .safe
        let fg: Color = isRisky ? palette.accentAi : palette.inkSecondary
        let bg: Color = isRisky
            ? palette.accentAiSoft
            : palette.surfaceCard
        let border: Color = isRisky
            ? palette.accentAi.opacity(palette.isDark ? 0.38 : 0.28)
            : palette.borderSubtle

        Button {
            PlumeMotion.perform(PlumeMotion.snappy, reduceMotion: reduceMotion) {
                showAiDrawer.toggle()
            }
        } label: {
            HStack(spacing: 4) {
                Image(systemName: "sparkles")
                    .font(.system(size: 10, weight: .semibold))
                    .foregroundStyle(palette.accentAi)

                Text(
                    isRisky
                        ? String(
                            format: ComposeIdentityAiL10n.string("identity_ai.trigger.score_fmt", localeCode: localeCode),
                            locale: Locale(identifier: AppLanguage.from(code: localeCode) == .zhHans ? "zh_Hans" : "en"),
                            Int64(audit.safetyScore)
                        )
                        : ComposeIdentityAiL10n.string("identity_ai.trigger.label", localeCode: localeCode)
                )
                .plumeFont(PlumeTypography.caption)
                .fontWeight(.semibold)
                .foregroundStyle(fg)
                .lineLimit(1)

                Image(systemName: showAiDrawer ? "chevron.up" : "chevron.down")
                    .font(.system(size: 8.5, weight: .semibold))
                    .foregroundStyle(palette.inkTertiary)
            }
            .padding(.horizontal, 8)
            .padding(.vertical, 4)
            .background(pillShape.fill(bg))
            .overlay(pillShape.strokeBorder(border, lineWidth: 1))
            .contentShape(pillShape)
        }
        .buttonStyle(PlumePressButtonStyle(pressedScale: 0.96))
        .fixedSize()
        .help(ComposeIdentityAiL10n.string("identity_ai.trigger.help", localeCode: localeCode))
    }

    @ViewBuilder
    func aiGuardDrawerSection(audit: ComposeAudienceAuditReport) -> some View {
        if showAiDrawer {
            ComposeIdentityAiDrawerView(
                audit: audit,
                localeCode: localeCode,
                isDemoActive: effectiveDemoMode,
                onSwitchAccount: { newAccountId in
                    onSwitchAccount(newAccountId)
                },
                onOpenStudio: {
                    showAiGuardSheet = true
                },
                onCollapse: {
                    showAiDrawer = false
                }
            )
            .padding(.top, 4)
            .transition(PlumeMotion.revealTransition(edge: .top, reduceMotion: reduceMotion))
        }
    }

    @ViewBuilder
    func aiGuardSheetContent(audit: ComposeAudienceAuditReport) -> some View {
        ComposeIdentityAiGuardSheetView(
            store: store,
            evaluation: evaluation,
            initialAudit: audit,
            accounts: accounts,
            to: to,
            cc: cc,
            bcc: bcc,
            subject: subject,
            bodyText: bodyText,
            localeCode: localeCode,
            isDemoMode: effectiveDemoMode,
            onSwitchAccount: onSwitchAccount,
            onReplaceBody: onReplaceBody,
            onPrependNote: onPrependNote
        )
        .plumeThemeScope()
    }
}
