import PlumeAppCore
import PlumeAttachmentsKit
import PlumeModels
import SwiftUI

/// Compact inline AI Forensics & Cross-Language Sender Verification drawer mounted directly
/// beneath `AttachmentSafetyBannerView` inside `AttachmentsHubDetailView`.
package struct AttachmentSafetyAiDrawerView: View {
    package let item: IndexedAttachmentItem
    package let safetyReport: AttachmentSafetyReport
    package let aiReport: AttachmentSafetyAiReport?
    package let isLoading: Bool
    package let errorMessage: String?
    package let localeCode: String
    package let isDemoActive: Bool
    package let isAiLive: Bool
    package let onRunForensics: () -> Void
    package let onOpenStudio: (AttachmentSafetyAiStudioTab) -> Void

    @Environment(\.plumePalette) private var palette

    package init(
        item: IndexedAttachmentItem,
        safetyReport: AttachmentSafetyReport,
        aiReport: AttachmentSafetyAiReport?,
        isLoading: Bool,
        errorMessage: String?,
        localeCode: String,
        isDemoActive: Bool,
        isAiLive: Bool,
        onRunForensics: @escaping () -> Void,
        onOpenStudio: @escaping (AttachmentSafetyAiStudioTab) -> Void
    ) {
        self.item = item
        self.safetyReport = safetyReport
        self.aiReport = aiReport
        self.isLoading = isLoading
        self.errorMessage = errorMessage
        self.localeCode = localeCode
        self.isDemoActive = isDemoActive
        self.isAiLive = isAiLive
        self.onRunForensics = onRunForensics
        self.onOpenStudio = onOpenStudio
    }

    package var body: some View {
        let accent = resolvedAccentColor
        PlumeGlassCard(
            cornerRadius: PlumeMetrics.radiusMd,
            padding: EdgeInsets(top: 10, leading: 12, bottom: 10, trailing: 12),
            elevation: .flat,
            accentBarColor: aiReport != nil || safetyReport.level != .safe ? accent : nil,
            tint: safetyReport.level == .safe && aiReport == nil ? nil : accent
        ) {
            VStack(alignment: .leading, spacing: PlumeMetrics.space2) {
                headerBar

                if isLoading {
                    loadingRow
                } else if let errorMessage, aiReport == nil {
                    errorRow(errorMessage)
                } else if let aiReport {
                    completedContent(aiReport)
                } else {
                    uninitiatedPromptRow
                }
            }
        }
    }

    private var headerBar: some View {
        HStack(spacing: 6) {
            Image(systemName: "shield.lefthalf.filled")
                .font(.system(size: 11.5, weight: .semibold))
                .foregroundStyle(resolvedAccentColor)
            Text(l("safety_ai.drawer.title"))
                .plumeFont(PlumeTypography.caption)
                .fontWeight(.semibold)
                .foregroundStyle(palette.inkPrimary)

            Spacer(minLength: 4)

            if let aiReport {
                sourcePill(usedLiveAi: aiReport.usedLiveAi)
                PlumeIconButton(
                    systemImage: "arrow.clockwise",
                    size: 20,
                    iconSize: 9.5,
                    helpText: l("safety_ai.drawer.rerun"),
                    accessibilityLabelText: l("safety_ai.drawer.rerun"),
                    action: onRunForensics
                )
                .disabled(isLoading)
            }
        }
    }

    private var uninitiatedPromptRow: some View {
        VStack(alignment: .leading, spacing: PlumeMetrics.space2) {
            Text(l(safetyReport.level == .safe ? "safety_ai.drawer.cta_hint_safe" : "safety_ai.drawer.cta_hint_risk"))
                .plumeFont(PlumeTypography.timestamp)
                .foregroundStyle(palette.inkSecondary)
                .fixedSize(horizontal: false, vertical: true)

            AttachmentFlowLayout(horizontalSpacing: PlumeMetrics.space2, verticalSpacing: PlumeMetrics.space1 + 2) {
                Button(action: onRunForensics) {
                    HStack(spacing: 5) {
                        Image(systemName: safetyReport.level == .safe ? "checkmark.shield" : "sparkles")
                            .font(.system(size: 11, weight: .semibold))
                        Text(l(ctaKey))
                            .plumeFont(PlumeTypography.caption)
                            .fontWeight(.semibold)
                    }
                    .foregroundStyle(safetyReport.level == .safe ? palette.accentPrimary : palette.inkOnAccent)
                    .padding(.horizontal, 11)
                    .padding(.vertical, 5.5)
                    .background(ctaBackground)
                    .overlay(ctaBorder)
                }
                .buttonStyle(PlumePressButtonStyle())
                .focusEffectDisabled()
                .fixedSize(horizontal: true, vertical: false)

                Button { onOpenStudio(.verification) } label: {
                    HStack(spacing: 4.5) {
                        Image(systemName: "character.book.closed")
                            .font(.system(size: 10.5, weight: .medium))
                        Text(l("safety_ai.drawer.verify_sender"))
                            .plumeFont(PlumeTypography.caption)
                            .fontWeight(.medium)
                    }
                    .foregroundStyle(palette.inkPrimary)
                    .padding(.horizontal, 9)
                    .padding(.vertical, 5.5)
                    .background(Capsule().fill(palette.surfaceSubtle))
                    .overlay(Capsule().strokeBorder(palette.borderSubtle, lineWidth: 1))
                }
                .buttonStyle(PlumePressButtonStyle())
                .focusEffectDisabled()
                .fixedSize(horizontal: true, vertical: false)
            }
        }
    }

    private var loadingRow: some View {
        HStack(spacing: 8) {
            ProgressView().controlSize(.small).scaleEffect(0.78)
            Text(l("safety_ai.drawer.analyzing"))
                .plumeFont(PlumeTypography.caption)
                .foregroundStyle(palette.inkSecondary)
        }
        .padding(.vertical, 3)
    }

    private func errorRow(_ message: String) -> some View {
        HStack(spacing: 8) {
            Text(lf("safety_ai.drawer.error_prefix", message))
                .plumeFont(PlumeTypography.timestamp)
                .foregroundStyle(palette.accentDanger)
                .lineLimit(2)
            Spacer(minLength: 4)
            Button(l("safety_ai.drawer.retry"), action: onRunForensics)
                .plumeFont(PlumeTypography.caption)
                .fontWeight(.semibold)
                .foregroundStyle(palette.accentPrimary)
                .buttonStyle(.plain)
        }
    }

    private func completedContent(_ report: AttachmentSafetyAiReport) -> some View {
        let (fg, bg) = verdictColors(report.verdict)
        let topSteps = Array(report.safeHandlingChecklist.prefix(2))
        return VStack(alignment: .leading, spacing: PlumeMetrics.space2) {
            HStack(spacing: 6) {
                HStack(spacing: 4) {
                    Image(systemName: report.verdict.sfSymbolName)
                        .font(.system(size: 10.5, weight: .semibold))
                    Text(l(report.verdict.l10nKey))
                        .plumeFont(PlumeTypography.timestamp)
                        .fontWeight(.semibold)
                }
                .foregroundStyle(fg)
                .padding(.horizontal, 8)
                .padding(.vertical, 3)
                .background(Capsule().fill(bg))

                Text(lf("safety_ai.drawer.confidence", Int64(report.confidenceScore)))
                    .plumeFont(PlumeTypography.timestamp)
                    .fontWeight(.medium)
                    .foregroundStyle(palette.inkSecondary)
                    .monospacedDigit()
            }

            Text(report.plainLanguageSummary)
                .plumeFont(PlumeTypography.caption)
                .foregroundStyle(palette.inkPrimary)
                .lineLimit(3)
                .fixedSize(horizontal: false, vertical: true)

            if !topSteps.isEmpty {
                VStack(alignment: .leading, spacing: 3) {
                    Text(l("safety_ai.drawer.top_steps"))
                        .plumeFont(PlumeTypography.timestamp)
                        .fontWeight(.semibold)
                        .foregroundStyle(palette.inkTertiary)
                    ForEach(topSteps) { step in
                        HStack(alignment: .top, spacing: 5) {
                            Image(systemName: step.isRecommended ? "checkmark.shield.fill" : "circle.fill")
                                .font(.system(size: step.isRecommended ? 10 : 5, weight: .semibold))
                                .foregroundStyle(step.isRecommended ? fg : palette.inkTertiary)
                                .padding(.top, step.isRecommended ? 2 : 5)
                            Text("\(step.title) — \(step.detail)")
                                .plumeFont(PlumeTypography.timestamp)
                                .foregroundStyle(palette.inkSecondary)
                                .lineLimit(2)
                        }
                    }
                }
                .padding(.top, 2)
            }

            AttachmentFlowLayout(horizontalSpacing: PlumeMetrics.space2, verticalSpacing: PlumeMetrics.space1 + 2) {
                Button { onOpenStudio(.forensics) } label: {
                    HStack(spacing: 5) {
                        Image(systemName: "sparkles")
                            .font(.system(size: 10.5, weight: .semibold))
                        Text(l("safety_ai.drawer.open_studio"))
                            .plumeFont(PlumeTypography.caption)
                            .fontWeight(.semibold)
                    }
                    .foregroundStyle(palette.accentAi)
                    .padding(.horizontal, 10)
                    .padding(.vertical, 5)
                    .background(Capsule().fill(palette.accentAiSoft))
                    .overlay(Capsule().strokeBorder(palette.accentAi.opacity(palette.isDark ? 0.35 : 0.22), lineWidth: 1))
                }
                .buttonStyle(PlumePressButtonStyle())
                .focusEffectDisabled()
                .fixedSize(horizontal: true, vertical: false)

                Button { onOpenStudio(.verification) } label: {
                    HStack(spacing: 4) {
                        Image(systemName: "character.book.closed")
                            .font(.system(size: 10.5, weight: .medium))
                        Text(l("safety_ai.drawer.verify_sender"))
                            .plumeFont(PlumeTypography.caption)
                            .fontWeight(.medium)
                    }
                    .foregroundStyle(palette.inkPrimary)
                    .padding(.horizontal, 9)
                    .padding(.vertical, 5)
                    .background(Capsule().fill(palette.surfaceSubtle))
                    .overlay(Capsule().strokeBorder(palette.borderSubtle, lineWidth: 1))
                }
                .buttonStyle(PlumePressButtonStyle())
                .focusEffectDisabled()
                .fixedSize(horizontal: true, vertical: false)
            }
        }
    }

    @ViewBuilder
    private func sourcePill(usedLiveAi: Bool) -> some View {
        let (title, fg, bg): (String, Color, Color) = if usedLiveAi {
            (l("safety_ai.drawer.badge_live"), palette.accentAi, palette.accentAiSoft)
        } else if isDemoActive && !isAiLive {
            (l("safety_ai.drawer.badge_demo"), palette.accentPrimary, palette.accentPrimarySoft)
        } else {
            (l("safety_ai.drawer.badge_local"), palette.accentWarning, palette.accentWarningSoft)
        }
        Text(title)
            .plumeFont(PlumeTypography.timestamp)
            .fontWeight(.semibold)
            .foregroundStyle(fg)
            .padding(.horizontal, 7)
            .padding(.vertical, 2)
            .background(Capsule().fill(bg))
            .fixedSize(horizontal: true, vertical: false)
    }

    private var ctaKey: String {
        switch safetyReport.level {
        case .highRisk: "safety_ai.drawer.cta_high_risk"
        case .caution: "safety_ai.drawer.cta_caution"
        case .safe: "safety_ai.drawer.cta_safe"
        }
    }

    @ViewBuilder
    private var ctaBackground: some View {
        switch safetyReport.level {
        case .highRisk:
            Capsule().fill(LinearGradient(colors: [palette.accentDanger, palette.accentWarning], startPoint: .leading, endPoint: .trailing))
        case .caution:
            Capsule().fill(LinearGradient(colors: [palette.accentWarning, palette.accentAi], startPoint: .leading, endPoint: .trailing))
        case .safe:
            Capsule().fill(palette.accentPrimarySoft)
        }
    }

    @ViewBuilder
    private var ctaBorder: some View {
        if safetyReport.level == .safe {
            Capsule().strokeBorder(palette.accentPrimary.opacity(palette.isDark ? 0.34 : 0.22), lineWidth: 1)
        } else {
            Capsule().strokeBorder(Color.white.opacity(0.18), lineWidth: 1)
        }
    }

    private var resolvedAccentColor: Color {
        if let verdict = aiReport?.verdict {
            return verdictColors(verdict).0
        }
        switch safetyReport.level {
        case .highRisk: return palette.accentDanger
        case .caution: return palette.accentWarning
        case .safe: return palette.accentSuccess
        }
    }

    private func verdictColors(_ verdict: AttachmentForensicVerdict) -> (Color, Color) {
        switch verdict.semanticTone {
        case .success: (palette.accentSuccess, palette.accentSuccessSoft)
        case .primary: (palette.accentPrimary, palette.accentPrimarySoft)
        case .warning: (palette.accentWarning, palette.accentWarningSoft)
        case .danger: (palette.accentDanger, palette.accentDangerSoft)
        }
    }

    private func l(_ key: String) -> String { AttachmentSafetyAiL10n.string(key, localeCode: localeCode) }
    private func lf(_ key: String, _ args: CVarArg...) -> String {
        String(format: AttachmentSafetyAiL10n.string(key, localeCode: localeCode), locale: Locale(identifier: localeCode), arguments: args)
    }
}
