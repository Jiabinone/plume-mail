import PlumeAppCore
import PlumeComposeKit
import PlumeModels
import SwiftUI

// MARK: - Local Pronoun & Etiquette Risk Banner Card

/// Displays deterministic local greeting/closing audit, detected recipient/domain hints,
/// and pronoun-register warnings with bilingual cultural tips.
package struct ComposeHonorificDiagnosticBannerCard: View {
    package let diagnostic: ComposeHonorificDiagnostic
    package let culture: ComposeEtiquetteCulture
    package let localeCode: String

    @Environment(\.plumePalette) private var palette

    package init(
        diagnostic: ComposeHonorificDiagnostic,
        culture: ComposeEtiquetteCulture,
        localeCode: String
    ) {
        self.diagnostic = diagnostic
        self.culture = culture
        self.localeCode = localeCode
    }

    private func l(_ key: String) -> String {
        ComposeHonorificsL10n.string(key, localeCode: localeCode)
    }

    private func lf(_ key: String, _ args: CVarArg...) -> String {
        ComposeHonorificsL10n.formatArgs(key, localeCode: localeCode, arguments: args)
    }

    private var scoreTint: Color {
        if diagnostic.score >= 85 { return palette.accentSuccess }
        if diagnostic.score >= 65 { return palette.accentWarning }
        return palette.accentDanger
    }

    package var body: some View {
        PlumeGlassCard(
            cornerRadius: PlumeMetrics.radiusMd,
            padding: EdgeInsets(
                top: PlumeMetrics.space3,
                leading: PlumeMetrics.space3,
                bottom: PlumeMetrics.space3,
                trailing: PlumeMetrics.space3
            ),
            elevation: .card,
            accentBarColor: diagnostic.issues.isEmpty ? palette.accentSuccess : palette.accentWarning
        ) {
            VStack(alignment: .leading, spacing: PlumeMetrics.space2 + 2) {
                HStack(spacing: PlumeMetrics.space2) {
                    Image(systemName: diagnostic.issues.isEmpty ? "checkmark.seal.fill" : "exclamationmark.triangle.fill")
                        .font(.system(size: 13, weight: .semibold))
                        .foregroundStyle(scoreTint)
                    Text(l("honorifics.diag.title"))
                        .plumeFont(PlumeTypography.cardTitle)
                        .foregroundStyle(palette.inkPrimary)

                    Spacer(minLength: PlumeMetrics.space2)

                    Text(lf("honorifics.diag.score_fmt", Int64(diagnostic.score)))
                        .plumeFont(PlumeTypography.timestamp)
                        .fontWeight(.semibold)
                        .foregroundStyle(scoreTint)
                        .padding(.horizontal, 8)
                        .padding(.vertical, 3)
                        .background(Capsule().fill(scoreTint.opacity(palette.isDark ? 0.18 : 0.12)))
                }

                PlumeFlowLayout(horizontalSpacing: 6, verticalSpacing: 6) {
                    statusChip(
                        text: l(diagnostic.hasGreeting ? "honorifics.diag.greeting_ok" : "honorifics.diag.greeting_missing"),
                        ok: diagnostic.hasGreeting
                    )
                    statusChip(
                        text: l(diagnostic.hasClosing ? "honorifics.diag.closing_ok" : "honorifics.diag.closing_missing"),
                        ok: diagnostic.hasClosing
                    )
                    if !diagnostic.detectedRecipientName.isEmpty {
                        infoChip(
                            icon: "person.text.rectangle",
                            text: lf("honorifics.diag.recipient_fmt", diagnostic.detectedRecipientName)
                        )
                    }
                    if !diagnostic.detectedDomainHint.isEmpty {
                        infoChip(
                            icon: "globe",
                            text: lf("honorifics.diag.domain_fmt", diagnostic.detectedDomainHint)
                        )
                    }
                }

                Text(diagnostic.pronounRegisterSummary)
                    .plumeFont(PlumeTypography.caption)
                    .foregroundStyle(palette.inkSecondary)
                    .fixedSize(horizontal: false, vertical: true)

                if !diagnostic.issues.isEmpty {
                    VStack(alignment: .leading, spacing: PlumeMetrics.space2) {
                        ForEach(diagnostic.issues) { issue in
                            issueRow(issue)
                        }
                    }
                }
            }
        }
    }

    private func statusChip(text: String, ok: Bool) -> some View {
        let fg = ok ? palette.accentSuccess : palette.accentWarning
        let bg = ok ? palette.accentSuccessSoft : palette.accentWarningSoft
        return Label(text, systemImage: ok ? "checkmark.circle" : "exclamationmark.circle")
            .plumeFont(PlumeTypography.timestamp)
            .fontWeight(.medium)
            .foregroundStyle(fg)
            .padding(.horizontal, 8)
            .padding(.vertical, 3)
            .background(Capsule().fill(bg))
    }

    private func infoChip(icon: String, text: String) -> some View {
        Label(text, systemImage: icon)
            .plumeFont(PlumeTypography.timestamp)
            .foregroundStyle(palette.inkSecondary)
            .padding(.horizontal, 8)
            .padding(.vertical, 3)
            .background(Capsule().fill(palette.surfaceSubtle))
    }

    private func issueRow(_ issue: ComposeHonorificIssue) -> some View {
        let tint: Color = switch issue.severity {
        case .warning: palette.accentDanger
        case .caution: palette.accentWarning
        case .info: palette.accentPrimary
        }
        return VStack(alignment: .leading, spacing: 3) {
            HStack(spacing: 6) {
                Circle()
                    .fill(tint)
                    .frame(width: 6, height: 6)
                Text(issue.title)
                    .plumeFont(PlumeTypography.caption)
                    .fontWeight(.semibold)
                    .foregroundStyle(palette.inkPrimary)
            }
            Text(issue.detail)
                .plumeFont(PlumeTypography.timestamp)
                .foregroundStyle(palette.inkSecondary)
                .fixedSize(horizontal: false, vertical: true)
            Text("\(l("honorifics.diag.tip_label")): \(issue.bilingualTip)")
                .plumeFont(PlumeTypography.timestamp)
                .foregroundStyle(palette.accentPrimary)
                .fixedSize(horizontal: false, vertical: true)
        }
        .padding(.horizontal, PlumeMetrics.space2 + 2)
        .padding(.vertical, PlumeMetrics.space2)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm).fill(palette.surfaceSubtle))
        .overlay(
            PlumeMetrics.roundedShape(PlumeMetrics.radiusSm)
                .strokeBorder(tint.opacity(0.24), lineWidth: 1)
        )
    }
}

// MARK: - Etiquette Tier Package Card

/// Atelier card displaying one curated cultural salutation/opener/closing/sign-off tier,
/// its honorific system badge, bilingual gloss, cultural rationale, and apply/copy actions.
package struct ComposeHonorificPackageCardView: View {
    package let item: ComposeHonorificPackage
    package let isCopied: Bool
    package let localeCode: String
    package let onApplyOpeningAndClosing: () -> Void
    package let onCopyCard: () -> Void

    @Environment(\.plumePalette) private var palette

    package init(
        package item: ComposeHonorificPackage,
        isCopied: Bool,
        localeCode: String,
        onApplyOpeningAndClosing: @escaping () -> Void,
        onCopyCard: @escaping () -> Void
    ) {
        self.item = item
        self.isCopied = isCopied
        self.localeCode = localeCode
        self.onApplyOpeningAndClosing = onApplyOpeningAndClosing
        self.onCopyCard = onCopyCard
    }

    private func l(_ key: String) -> String {
        ComposeHonorificsL10n.string(key, localeCode: localeCode)
    }

    private var tierAccent: Color {
        switch item.tier {
        case .ceremonialFormal: palette.accentAi
        case .standardBusiness: palette.accentPrimary
        case .warmProfessional: palette.accentSuccess
        }
    }

    package var body: some View {
        PlumeGlassCard(
            cornerRadius: PlumeMetrics.radiusMd,
            padding: EdgeInsets(
                top: PlumeMetrics.space3,
                leading: PlumeMetrics.space3,
                bottom: PlumeMetrics.space3,
                trailing: PlumeMetrics.space3
            ),
            elevation: .card,
            accentBarColor: tierAccent
        ) {
            VStack(alignment: .leading, spacing: PlumeMetrics.space2 + 2) {
                HStack(spacing: PlumeMetrics.space2) {
                    Image(systemName: item.tier.sfSymbol)
                        .font(.system(size: 13, weight: .semibold))
                        .foregroundStyle(tierAccent)
                    VStack(alignment: .leading, spacing: 1) {
                        Text(item.tier.localizedTitle(localeCode: localeCode))
                            .plumeFont(PlumeTypography.cardTitle)
                            .foregroundStyle(palette.inkPrimary)
                        Text(item.tier.localizedSubtitle(localeCode: localeCode))
                            .plumeFont(PlumeTypography.timestamp)
                            .foregroundStyle(palette.inkSecondary)
                    }
                    Spacer(minLength: PlumeMetrics.space2)
                    Text(item.honorificSystemBadge)
                        .plumeFont(PlumeTypography.timestamp)
                        .fontWeight(.semibold)
                        .foregroundStyle(tierAccent)
                        .padding(.horizontal, 8)
                        .padding(.vertical, 3)
                        .background(Capsule().fill(tierAccent.opacity(palette.isDark ? 0.18 : 0.11)))
                }

                VStack(alignment: .leading, spacing: 6) {
                    snippetRow(label: l("honorifics.card.salutation"), value: item.salutation)
                    snippetRow(label: l("honorifics.card.opener"), value: item.culturalOpener)
                    Divider().overlay(palette.borderSubtle.opacity(0.65))
                    snippetRow(label: l("honorifics.card.closing"), value: item.closingLine)
                    snippetRow(label: l("honorifics.card.signoff"), value: item.signOff)
                }
                .padding(PlumeMetrics.space2 + 2)
                .background(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm).fill(palette.surfaceSubtle))

                VStack(alignment: .leading, spacing: 4) {
                    HStack(spacing: 5) {
                        Image(systemName: "arrow.triangle.2.circlepath")
                            .font(.system(size: 10, weight: .semibold))
                            .foregroundStyle(palette.accentPrimary)
                        Text(l("honorifics.card.back_translation"))
                            .plumeFont(PlumeTypography.timestamp)
                            .fontWeight(.semibold)
                            .foregroundStyle(palette.inkPrimary)
                    }
                    Text(item.bilingualBackTranslation)
                        .plumeFont(PlumeTypography.caption)
                        .foregroundStyle(palette.inkSecondary)
                        .textSelection(.enabled)
                        .fixedSize(horizontal: false, vertical: true)
                }
                .padding(.horizontal, PlumeMetrics.space2 + 2)
                .padding(.vertical, PlumeMetrics.space2)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(
                    PlumeMetrics.roundedShape(PlumeMetrics.radiusSm)
                        .fill(palette.accentPrimarySoft.opacity(palette.isDark ? 0.45 : 0.65))
                )

                HStack(alignment: .center, spacing: PlumeMetrics.space2) {
                    Text("\(l("honorifics.card.rationale")): \(item.culturalRationale)")
                        .plumeFont(PlumeTypography.timestamp)
                        .foregroundStyle(palette.inkSecondary)
                        .fixedSize(horizontal: false, vertical: true)
                    Spacer(minLength: PlumeMetrics.space2)
                }

                HStack(spacing: PlumeMetrics.space2) {
                    Button(action: onApplyOpeningAndClosing) {
                        Label(l("honorifics.card.apply_opening_closing"), systemImage: "text.insert")
                    }
                    .buttonStyle(SettingsActionButtonStyle(variant: .primary, compact: true))
                    .focusEffectDisabled()

                    Button(action: onCopyCard) {
                        HStack(spacing: 4) {
                            Image(systemName: isCopied ? "checkmark" : "doc.on.doc")
                                .font(.system(size: 10.5, weight: .semibold))
                            Text(l(isCopied ? "honorifics.card.copied" : "honorifics.card.copy"))
                        }
                    }
                    .buttonStyle(SettingsActionButtonStyle(variant: .secondary, compact: true))
                    .focusEffectDisabled()

                    Spacer()
                }
            }
        }
    }

    private func snippetRow(label: String, value: String) -> some View {
        HStack(alignment: .top, spacing: PlumeMetrics.space2) {
            Text(label)
                .plumeFont(PlumeTypography.timestamp)
                .fontWeight(.semibold)
                .foregroundStyle(palette.inkTertiary)
                .frame(width: 86, alignment: .leading)
            Text(value)
                .plumeFont(PlumeTypography.callout)
                .foregroundStyle(palette.inkPrimary)
                .textSelection(.enabled)
                .fixedSize(horizontal: false, vertical: true)
                .frame(maxWidth: .infinity, alignment: .leading)
        }
    }
}

// MARK: - Full Honorific-Harmonized Draft Card

/// Displays the full-body honorific rewrite with Fact-Guard verification,
/// bilingual back-translation, and one-click apply/copy controls.
package struct ComposeHonorificFullDraftCardView: View {
    package let harmonizedBody: String
    package let backTranslation: String
    package let factGuard: ComposeHonorificFactGuard
    package let isCopied: Bool
    package let localeCode: String
    package let onApplyFullDraft: () -> Void
    package let onCopyFullDraft: () -> Void

    @Environment(\.plumePalette) private var palette

    package init(
        harmonizedBody: String,
        backTranslation: String,
        factGuard: ComposeHonorificFactGuard,
        isCopied: Bool,
        localeCode: String,
        onApplyFullDraft: @escaping () -> Void,
        onCopyFullDraft: @escaping () -> Void
    ) {
        self.harmonizedBody = harmonizedBody
        self.backTranslation = backTranslation
        self.factGuard = factGuard
        self.isCopied = isCopied
        self.localeCode = localeCode
        self.onApplyFullDraft = onApplyFullDraft
        self.onCopyFullDraft = onCopyFullDraft
    }

    private func l(_ key: String) -> String {
        ComposeHonorificsL10n.string(key, localeCode: localeCode)
    }

    private func lf(_ key: String, _ args: CVarArg...) -> String {
        ComposeHonorificsL10n.formatArgs(key, localeCode: localeCode, arguments: args)
    }

    package var body: some View {
        let guardTint = factGuard.isClean ? palette.accentSuccess : palette.accentWarning
        let guardText: String = if factGuard.isClean {
            factGuard.totalFactCount > 0
                ? lf("honorifics.full.fact_clean", Int64(factGuard.preservedFactCount))
                : l("honorifics.full.fact_clean_zero")
        } else {
            lf("honorifics.full.fact_missing_fmt", Int64(factGuard.missingFacts.count))
        }

        PlumeGlassCard(
            cornerRadius: PlumeMetrics.radiusMd,
            padding: EdgeInsets(
                top: PlumeMetrics.space3,
                leading: PlumeMetrics.space3,
                bottom: PlumeMetrics.space3,
                trailing: PlumeMetrics.space3
            ),
            elevation: .card,
            accentBarColor: palette.accentAi
        ) {
            VStack(alignment: .leading, spacing: PlumeMetrics.space2 + 2) {
                HStack(spacing: PlumeMetrics.space2) {
                    Image(systemName: "wand.and.stars")
                        .font(.system(size: 13, weight: .semibold))
                        .foregroundStyle(palette.accentAi)
                    VStack(alignment: .leading, spacing: 1) {
                        Text(l("honorifics.full.title"))
                            .plumeFont(PlumeTypography.cardTitle)
                            .foregroundStyle(palette.inkPrimary)
                        Text(l("honorifics.full.subtitle"))
                            .plumeFont(PlumeTypography.timestamp)
                            .foregroundStyle(palette.inkSecondary)
                    }
                    Spacer(minLength: PlumeMetrics.space2)
                    Label(guardText, systemImage: factGuard.isClean ? "checkmark.shield" : "exclamationmark.triangle")
                        .plumeFont(PlumeTypography.timestamp)
                        .fontWeight(.semibold)
                        .foregroundStyle(guardTint)
                        .padding(.horizontal, 8)
                        .padding(.vertical, 3)
                        .background(Capsule().fill(guardTint.opacity(palette.isDark ? 0.18 : 0.12)))
                }

                if !factGuard.missingFacts.isEmpty {
                    Text(lf("honorifics.full.missing_list_fmt", factGuard.missingFacts.joined(separator: ", ")))
                        .plumeFont(PlumeTypography.timestamp)
                        .foregroundStyle(palette.accentWarning)
                }

                Text(harmonizedBody)
                    .plumeFont(PlumeTypography.callout)
                    .foregroundStyle(palette.inkPrimary)
                    .textSelection(.enabled)
                    .fixedSize(horizontal: false, vertical: true)
                    .padding(PlumeMetrics.space3)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .background(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm).fill(palette.surfaceSubtle))

                if !backTranslation.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                    Text(backTranslation)
                        .plumeFont(PlumeTypography.timestamp)
                        .foregroundStyle(palette.inkSecondary)
                        .textSelection(.enabled)
                        .fixedSize(horizontal: false, vertical: true)
                }

                HStack(spacing: PlumeMetrics.space2) {
                    Button(action: onApplyFullDraft) {
                        Label(l("honorifics.full.apply_full"), systemImage: "checkmark.circle.fill")
                    }
                    .buttonStyle(SettingsActionButtonStyle(variant: .primary, compact: true))
                    .focusEffectDisabled()

                    Button(action: onCopyFullDraft) {
                        HStack(spacing: 4) {
                            Image(systemName: isCopied ? "checkmark" : "doc.on.doc")
                                .font(.system(size: 10.5, weight: .semibold))
                            Text(l(isCopied ? "honorifics.card.copied" : "honorifics.full.copy"))
                        }
                    }
                    .buttonStyle(SettingsActionButtonStyle(variant: .secondary, compact: true))
                    .focusEffectDisabled()

                    Spacer()
                }
            }
        }
    }
}
