import PlumeAppCore
import PlumeModels
import PlumeTriageKit
import SwiftUI

struct ScreenerAiVerdictBadgeView: View {
    let candidate: ScreenerCandidate
    let verdict: ScreenerAiSenderVerdict
    let isBusy: Bool
    let localeCode: String
    let onAcceptVerdict: (ScreenerDecision) -> Void
    let onPoliteDecline: (() -> Void)?

    @Environment(\.plumePalette) private var palette

    private func l(_ key: String) -> String {
        ScreenerAiGatekeeperL10n.string(key, localeCode: localeCode)
    }

    private func lf(_ key: String, _ args: CVarArg...) -> String {
        String(format: l(key), locale: Locale(identifier: localeCode), arguments: args)
    }

    private var intentColors: (fg: Color, bg: Color) {
        switch verdict.semanticIntent {
        case .highValueIntro:
            (palette.accentPrimary, palette.accentPrimarySoft)
        case .warmBusiness:
            (palette.accentAi, palette.accentAiSoft)
        case .coldSalesPitch:
            (palette.accentWarning, palette.accentWarningSoft)
        case .newsletterPromo:
            (palette.inkSecondary, palette.surfaceSubtle)
        case .billingOps:
            (palette.accentSuccess, palette.accentSuccessSoft)
        case .suspiciousSpoof:
            (palette.accentDanger, palette.accentDangerSoft)
        }
    }

    private var decisionColors: (fg: Color, bg: Color) {
        switch verdict.recommendedDecision {
        case .approvedPrimary:
            (palette.accentPrimary, palette.accentPrimarySoft)
        case .approvedFeed:
            (palette.inkPrimary, palette.surfaceSubtle)
        case .screenedOut:
            (palette.accentDanger, palette.accentDangerSoft)
        }
    }

    private var decisionVerdictLabel: String {
        let key: String = switch verdict.recommendedDecision {
        case .approvedPrimary: "screener_ai.verdict.inbox"
        case .approvedFeed: "screener_ai.verdict.feed"
        case .screenedOut: "screener_ai.verdict.block"
        }
        return lf(key, Int64(verdict.confidence))
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack(spacing: 6) {
                HStack(spacing: 4) {
                    Image(systemName: verdict.semanticIntent.systemImage)
                        .font(.system(size: 9.5, weight: .semibold))
                    Text(verdict.semanticIntent.localizedTitle(localeCode: localeCode))
                        .plumeFont(PlumeTypography.badgeCount)
                        .lineLimit(1)
                }
                .foregroundStyle(intentColors.fg)
                .padding(.horizontal, 7)
                .padding(.vertical, 2.5)
                .background(Capsule().fill(intentColors.bg))
                .fixedSize(horizontal: true, vertical: false)

                Text(verdict.detectedLanguage.nativeName)
                    .font(.system(size: 10, weight: .medium))
                    .foregroundStyle(palette.inkSecondary)
                    .padding(.horizontal, 6)
                    .padding(.vertical, 2)
                    .background(Capsule().fill(palette.surfaceCard))
                    .overlay(Capsule().strokeBorder(palette.borderSubtle, lineWidth: 1))
                    .fixedSize(horizontal: true, vertical: false)

                Spacer(minLength: 6)

                HStack(spacing: 4) {
                    Image(systemName: verdict.recommendedDecision.systemImage)
                        .font(.system(size: 9.5, weight: .semibold))
                    Text(decisionVerdictLabel)
                        .plumeFont(PlumeTypography.badgeCount)
                        .lineLimit(1)
                }
                .foregroundStyle(decisionColors.fg)
                .padding(.horizontal, 7)
                .padding(.vertical, 2.5)
                .background(Capsule().fill(decisionColors.bg))
                .fixedSize(horizontal: true, vertical: false)

                Button {
                    onAcceptVerdict(verdict.recommendedDecision)
                } label: {
                    Text(l("screener_ai.verdict.accept"))
                        .plumeFont(PlumeTypography.badgeCount)
                        .foregroundStyle(palette.accentAi)
                        .padding(.horizontal, 8)
                        .padding(.vertical, 2.5)
                        .background(Capsule().fill(palette.accentAiSoft))
                        .overlay(
                            Capsule().strokeBorder(
                                palette.accentAi.opacity(palette.isDark ? 0.36 : 0.24),
                                lineWidth: 1
                            )
                        )
                }
                .buttonStyle(PlumePressButtonStyle())
                .focusEffectDisabled()
                .fixedSize(horizontal: true, vertical: false)
                .disabled(isBusy)
            }

            if let translatedSubject = verdict.translatedSubject, !translatedSubject.isEmpty {
                HStack(alignment: .firstTextBaseline, spacing: 6) {
                    Text(l("screener_ai.verdict.tl_prefix"))
                        .font(.system(size: 9.5, weight: .bold))
                        .foregroundStyle(palette.accentAi)
                        .padding(.horizontal, 5)
                        .padding(.vertical, 1)
                        .background(
                            PlumeMetrics.roundedShape(PlumeMetrics.radiusXs)
                                .fill(palette.accentAiSoft)
                        )
                    Text(translatedSubject)
                        .plumeFont(PlumeTypography.caption)
                        .fontWeight(.semibold)
                        .foregroundStyle(palette.inkPrimary)
                        .lineLimit(2)
                }
            }

            HStack(alignment: .top, spacing: 5) {
                Text(l("screener_ai.verdict.core_ask_label"))
                    .plumeFont(PlumeTypography.caption)
                    .fontWeight(.semibold)
                    .foregroundStyle(palette.inkSecondary)
                Text(verdict.coreAsk)
                    .plumeFont(PlumeTypography.caption)
                    .foregroundStyle(palette.inkPrimary)
                    .lineLimit(2)
            }

            HStack(alignment: .center, spacing: 6) {
                Image(systemName: verdict.semanticIntent == .suspiciousSpoof ? "exclamationmark.shield" : "sparkles")
                    .font(.system(size: 10, weight: .medium))
                    .foregroundStyle(verdict.semanticIntent == .suspiciousSpoof ? palette.accentDanger : palette.inkTertiary)
                Text(verdict.rationale)
                    .plumeFont(PlumeTypography.caption)
                    .foregroundStyle(palette.inkSecondary)
                    .lineLimit(2)

                Spacer(minLength: 6)

                if verdict.semanticIntent.supportsPoliteDecline, let onPoliteDecline {
                    Button(action: onPoliteDecline) {
                        HStack(spacing: 4) {
                            Image(systemName: "text.bubble.fill")
                                .font(.system(size: 9.5, weight: .semibold))
                            Text(l("screener_ai.verdict.polite_decline"))
                                .plumeFont(PlumeTypography.badgeCount)
                                .lineLimit(1)
                        }
                        .foregroundStyle(palette.accentPrimary)
                        .padding(.horizontal, 8)
                        .padding(.vertical, 3)
                        .background(Capsule().fill(palette.accentPrimarySoft))
                        .overlay(
                            Capsule().strokeBorder(
                                palette.accentPrimary.opacity(palette.isDark ? 0.34 : 0.22),
                                lineWidth: 1
                            )
                        )
                    }
                    .buttonStyle(PlumePressButtonStyle())
                    .focusEffectDisabled()
                    .fixedSize(horizontal: true, vertical: false)
                    .disabled(isBusy)
                }
            }
        }
        .padding(.horizontal, 10)
        .padding(.vertical, 8)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(
            PlumeMetrics.roundedShape(PlumeMetrics.radiusSm)
                .fill(palette.accentAiSoft.opacity(palette.isDark ? 0.26 : 0.42))
        )
        .overlay(
            PlumeMetrics.roundedShape(PlumeMetrics.radiusSm)
                .strokeBorder(palette.accentAi.opacity(palette.isDark ? 0.28 : 0.16), lineWidth: 1)
        )
    }
}
