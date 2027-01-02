import PlumeAppCore
import PlumeModels
import PlumePrivacyKit
import SwiftUI

/// Collapsible Plume Atelier drawer displaying the Zero-Raw-Secret AI Blast-Radius Audit,
/// overall exposure verdict, 7-language switcher, P0/placeholder filter pills, and batch dismissal.
struct CredentialLeakAiAuditDrawerView: View {
    let report: CredentialLeakAiAuditReport?
    let findings: [CredentialLeakFinding]
    @Binding var auditFilter: CredentialLeakAuditFilter
    @Binding var targetLanguage: TranslationTargetLanguage
    let isLoading: Bool
    let errorMessage: String?
    let isAiEnabled: Bool
    let isDemoMode: Bool
    let localeCode: String
    let onChangeLanguage: (TranslationTargetLanguage) -> Void
    let onRefresh: () -> Void
    let onCopyMarkdown: () -> Void
    let onDismissPlaceholders: () -> Void
    let onOpenAiSettings: () -> Void
    let onCollapse: () -> Void

    @Environment(\.plumePalette) private var palette
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private func l(_ key: String) -> String {
        CredentialLeakAiL10n.string(key, localeCode: localeCode)
    }

    private func lf(_ key: String, _ args: CVarArg...) -> String {
        CredentialLeakAiL10n.formatArgs(key, localeCode: localeCode, arguments: args)
    }

    private var activePlaceholderCount: Int {
        guard let report else { return 0 }
        let placeholderFps = Set(report.placeholderFingerprints.map { $0.lowercased() })
        return findings.filter { $0.status == .active && placeholderFps.contains($0.fingerprint.lowercased()) }.count
    }

    var body: some View {
        PlumeGlassCard(
            cornerRadius: PlumeMetrics.radiusMd,
            padding: EdgeInsets(top: 10, leading: 12, bottom: 10, trailing: 12),
            elevation: .card,
            accentBarColor: palette.accentAi,
            tint: palette.accentAi
        ) {
            VStack(alignment: .leading, spacing: 8) {
                headerRow

                if !isAiEnabled && !isDemoMode {
                    aiOffBanner
                }

                if isLoading && report == nil {
                    HStack(spacing: 8) {
                        ProgressView().controlSize(.small)
                        Text(l("cred_ai.drawer.loading"))
                            .plumeFont(PlumeTypography.caption)
                            .foregroundStyle(palette.inkSecondary)
                    }
                    .padding(.vertical, 3)
                } else if let errorMessage, !errorMessage.isEmpty {
                    errorBanner(errorMessage)
                }

                if let report {
                    VStack(alignment: .leading, spacing: 3) {
                        Text(report.headline)
                            .plumeFont(PlumeTypography.caption)
                            .fontWeight(.semibold)
                            .foregroundStyle(palette.inkPrimary)
                            .fixedSize(horizontal: false, vertical: true)
                        Text(report.summary)
                            .plumeFont(PlumeTypography.timestamp)
                            .foregroundStyle(palette.inkSecondary)
                            .fixedSize(horizontal: false, vertical: true)
                    }

                    footerControls(report)
                } else if !isLoading {
                    Text(l("cred_ai.drawer.empty_prompt"))
                        .plumeFont(PlumeTypography.timestamp)
                        .foregroundStyle(palette.inkTertiary)
                }
            }
        }
    }

    private var headerRow: some View {
        HStack(spacing: 7) {
            Image(systemName: "sparkles")
                .font(.system(size: 11.5, weight: .semibold))
                .foregroundStyle(palette.accentAi)
                .frame(width: 22, height: 22)
                .background(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm).fill(palette.accentAiSoft))

            Text(l("cred_ai.drawer.title"))
                .plumeFont(PlumeTypography.cardTitle)
                .foregroundStyle(palette.inkPrimary)
                .lineLimit(1)

            if let report {
                riskBadge(report.overallRisk)
                zeroSecretPill(report.redactedTokenCount)
                sourceBadge(report)
            }

            Spacer(minLength: 6)

            languageMenu

            if report != nil {
                Button(action: onCopyMarkdown) {
                    Label(l("cred_ai.drawer.copy_md"), systemImage: "doc.on.doc")
                        .lineLimit(1)
                }
                .buttonStyle(SettingsActionButtonStyle(variant: .secondary, compact: true))
                .fixedSize(horizontal: true, vertical: false)
            }

            PlumeIconButton(
                systemImage: "arrow.clockwise",
                isDisabled: isLoading,
                size: 24,
                iconSize: 11,
                helpText: l("cred_ai.drawer.refresh_help"),
                accessibilityLabelText: l("cred_ai.drawer.refresh_help"),
                action: onRefresh
            )

            PlumeIconButton(
                systemImage: "chevron.up",
                size: 24,
                iconSize: 11,
                helpText: l("cred_ai.drawer.collapse_help"),
                accessibilityLabelText: l("cred_ai.drawer.collapse_help"),
                action: onCollapse
            )
        }
    }

    private var languageMenu: some View {
        Menu {
            ForEach(TranslationTargetLanguage.allCases) { lang in
                Button {
                    targetLanguage = lang
                    onChangeLanguage(lang)
                } label: {
                    if targetLanguage == lang {
                        Label(lang.nativeName, systemImage: "checkmark")
                    } else {
                        Text(lang.nativeName)
                    }
                }
            }
        } label: {
            HStack(spacing: 4) {
                Image(systemName: "globe").font(.system(size: 10, weight: .semibold))
                Text(targetLanguage.nativeName).plumeFont(PlumeTypography.timestamp).fontWeight(.medium).lineLimit(1)
            }
            .foregroundStyle(palette.inkPrimary)
            .padding(.horizontal, 7)
            .padding(.vertical, 3.5)
            .background(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm).fill(palette.surfaceSubtle))
            .overlay(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm).strokeBorder(palette.borderSubtle, lineWidth: 1))
        }
        .menuStyle(.borderlessButton)
        .fixedSize(horizontal: true, vertical: false)
    }

    private func footerControls(_ report: CredentialLeakAiAuditReport) -> some View {
        HStack(spacing: 6) {
            ForEach(CredentialLeakAuditFilter.allCases) { filter in
                let isSelected = auditFilter == filter
                let countSuffix: String = switch filter {
                case .all: ""
                case .p0Only: " (\(report.p0Count))"
                case .placeholdersOnly: " (\(report.placeholderCount))"
                }
                Button {
                    PlumeMotion.perform(PlumeMotion.snappy, reduceMotion: reduceMotion) {
                        auditFilter = filter
                    }
                } label: {
                    Text(filter.localizedTitle(localeCode: localeCode) + countSuffix)
                        .plumeFont(PlumeTypography.timestamp)
                        .fontWeight(isSelected ? .semibold : .medium)
                        .monospacedDigit()
                        .foregroundStyle(isSelected ? palette.accentAi : palette.inkSecondary)
                        .padding(.horizontal, 8)
                        .padding(.vertical, 3)
                        .background(
                            Capsule().fill(isSelected ? palette.accentAiSoft : palette.surfaceSubtle)
                                .overlay(
                                    Capsule().strokeBorder(
                                        isSelected ? palette.accentAi.opacity(0.35) : palette.borderSubtle,
                                        lineWidth: 1
                                    )
                                )
                        )
                }
                .buttonStyle(PlumePressButtonStyle(pressedScale: 0.97))
                .fixedSize(horizontal: true, vertical: false)
            }

            Spacer(minLength: 6)

            Text(lf("cred_ai.drawer.stat_review", Int64(report.needsVerificationCount)))
                .plumeFont(PlumeTypography.timestamp)
                .foregroundStyle(palette.inkTertiary)
                .monospacedDigit()

            if activePlaceholderCount > 0 {
                Button(action: onDismissPlaceholders) {
                    Label(
                        lf("cred_ai.drawer.dismiss_placeholders", Int64(activePlaceholderCount)),
                        systemImage: "wand.and.stars"
                    )
                }
                .buttonStyle(SettingsActionButtonStyle(variant: .secondary, compact: true))
                .fixedSize(horizontal: true, vertical: false)
            }
        }
    }

    private var aiOffBanner: some View {
        HStack(spacing: 8) {
            Image(systemName: "info.circle.fill")
                .font(.system(size: 11.5, weight: .semibold))
                .foregroundStyle(palette.accentAi)
            VStack(alignment: .leading, spacing: 1) {
                Text(l("cred_ai.drawer.ai_off_title"))
                    .plumeFont(PlumeTypography.caption)
                    .fontWeight(.semibold)
                    .foregroundStyle(palette.inkPrimary)
                Text(l("cred_ai.drawer.ai_off_desc"))
                    .plumeFont(PlumeTypography.timestamp)
                    .foregroundStyle(palette.inkSecondary)
                    .lineLimit(2)
            }
            Spacer(minLength: 6)
            Button(l("cred_ai.drawer.open_settings"), action: onOpenAiSettings)
                .buttonStyle(SettingsActionButtonStyle(variant: .secondary, compact: true))
                .fixedSize(horizontal: true, vertical: false)
        }
        .padding(7)
        .background(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm).fill(palette.accentAiSoft.opacity(0.65)))
    }

    private func errorBanner(_ message: String) -> some View {
        HStack(spacing: 8) {
            Image(systemName: "exclamationmark.triangle.fill")
                .font(.system(size: 11.5, weight: .semibold))
                .foregroundStyle(palette.accentDanger)
            Text(message)
                .plumeFont(PlumeTypography.timestamp)
                .foregroundStyle(palette.accentDanger)
                .lineLimit(2)
            Spacer()
            Button(l("cred_ai.drawer.retry"), action: onRefresh)
                .buttonStyle(SettingsActionButtonStyle(variant: .secondary, compact: true))
                .fixedSize(horizontal: true, vertical: false)
        }
        .padding(7)
        .background(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm).fill(palette.accentDangerSoft))
    }

    private func zeroSecretPill(_ redactedCount: Int) -> some View {
        HStack(spacing: 4) {
            Image(systemName: "lock.shield.fill").font(.system(size: 9.5, weight: .semibold))
            Text(lf("cred_ai.drawer.zero_secret_pill", Int64(redactedCount))).lineLimit(1)
        }
        .font(.system(size: 10, weight: .semibold))
        .monospacedDigit()
        .foregroundStyle(palette.accentSuccess)
        .padding(.horizontal, 7)
        .padding(.vertical, 2.5)
        .background(Capsule().fill(palette.accentSuccessSoft))
        .fixedSize(horizontal: true, vertical: false)
    }

    private func riskBadge(_ risk: CredentialLeakOverallRisk) -> some View {
        let colors: (fg: Color, bg: Color) = switch risk {
        case .criticalExposure: (palette.accentDanger, palette.accentDangerSoft)
        case .elevatedRisk: (palette.accentWarning, palette.accentWarningSoft)
        case .mostlyNoise: (palette.accentPrimary, palette.accentPrimarySoft)
        case .clean: (palette.accentSuccess, palette.accentSuccessSoft)
        }
        return pill(risk.localizedTitle(localeCode: localeCode), fg: colors.fg, bg: colors.bg)
    }

    private func sourceBadge(_ report: CredentialLeakAiAuditReport) -> some View {
        if report.fromCache {
            return pill(l("cred_ai.drawer.badge_cached"), fg: palette.accentSuccess, bg: palette.accentSuccessSoft)
        } else if report.isDemoFallback {
            return pill(l("cred_ai.drawer.badge_demo"), fg: palette.accentPrimary, bg: palette.accentPrimarySoft)
        } else if report.isHeuristicFallback || !isAiEnabled {
            return pill(
                l(isAiEnabled ? "cred_ai.drawer.badge_heuristic" : "cred_ai.drawer.badge_ai_off"),
                fg: palette.inkSecondary,
                bg: palette.surfaceSubtle
            )
        } else {
            return pill(l("cred_ai.drawer.badge_live"), fg: palette.accentAi, bg: palette.accentAiSoft)
        }
    }

    private func pill(_ text: String, fg: Color, bg: Color) -> some View {
        Text(text)
            .font(.system(size: 10, weight: .semibold))
            .lineLimit(1)
            .foregroundStyle(fg)
            .padding(.horizontal, 7)
            .padding(.vertical, 2.5)
            .background(Capsule().fill(bg))
            .fixedSize(horizontal: true, vertical: false)
    }
}
