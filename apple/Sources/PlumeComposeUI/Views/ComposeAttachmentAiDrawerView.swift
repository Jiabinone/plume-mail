import PlumeAppCore
import PlumeComposeKit
import PlumeModels
import SwiftUI

/// Compact inline AI pre-send audit strip shown inside `ComposeAttachmentBudgetBarView`.
package struct ComposeAttachmentAiDrawerView: View {
    package let auditReport: ComposeAttachmentAiAuditReport
    package let attachments: [ComposeAttachment]
    package let localeCode: String
    package let canInsertCoverNote: Bool
    package let onInsertQuickManifest: () -> Void
    package let onOpenStudio: () -> Void
    package let onDismiss: () -> Void

    @Environment(\.plumePalette) private var palette
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    package init(
        auditReport: ComposeAttachmentAiAuditReport,
        attachments: [ComposeAttachment],
        localeCode: String,
        canInsertCoverNote: Bool,
        onInsertQuickManifest: @escaping () -> Void,
        onOpenStudio: @escaping () -> Void,
        onDismiss: @escaping () -> Void
    ) {
        self.auditReport = auditReport
        self.attachments = attachments
        self.localeCode = localeCode
        self.canInsertCoverNote = canInsertCoverNote
        self.onInsertQuickManifest = onInsertQuickManifest
        self.onOpenStudio = onOpenStudio
        self.onDismiss = onDismiss
    }

    private func l(_ key: String) -> String {
        ComposeAttachmentAiAuditorL10n.string(key, localeCode: localeCode)
    }

    private func lf(_ key: String, _ args: CVarArg...) -> String {
        let template = ComposeAttachmentAiAuditorL10n.string(key, localeCode: localeCode)
        return String(format: template, locale: Locale(identifier: localeCode), arguments: args)
    }

    private var statusColor: Color {
        switch auditReport.status {
        case .ready: return palette.accentSuccess
        case .polishRecommended: return palette.accentWarning
        case .actionRequired: return palette.accentDanger
        }
    }

    private var statusSoftBg: Color {
        switch auditReport.status {
        case .ready: return palette.accentSuccessSoft
        case .polishRecommended: return palette.accentWarningSoft
        case .actionRequired: return palette.accentDangerSoft
        }
    }

    package var body: some View {
        let cardShape = PlumeMetrics.roundedShape(PlumeMetrics.radiusMd)
        let targetLang = TranslationTargetLanguage.from(code: auditReport.recommendedTargetLanguage)

        VStack(alignment: .leading, spacing: PlumeMetrics.space2) {
            headerRow(targetLang: targetLang)

            if auditReport.findings.isEmpty {
                HStack(spacing: 6) {
                    Image(systemName: "checkmark.shield.fill")
                        .font(.system(size: 11, weight: .semibold))
                        .foregroundStyle(palette.accentSuccess)
                    Text(l("attach_ai.drawer.healthy_note"))
                        .plumeFont(PlumeTypography.caption)
                        .foregroundStyle(palette.inkSecondary)
                        .fixedSize(horizontal: false, vertical: true)
                    Spacer(minLength: 0)
                }
            } else {
                VStack(alignment: .leading, spacing: 5) {
                    ForEach(auditReport.findings.prefix(3)) { finding in
                        findingRow(finding)
                    }
                    if auditReport.findings.count > 3 {
                        Text(lf("attach_ai.drawer.more_findings_fmt", Int64(auditReport.findings.count - 3)))
                            .plumeFont(PlumeTypography.timestamp)
                            .foregroundStyle(palette.accentAi)
                            .padding(.leading, 4)
                    }
                }
            }

            actionRow
        }
        .padding(.horizontal, PlumeMetrics.space3)
        .padding(.vertical, PlumeMetrics.space2 + 2)
        .background(cardShape.fill(palette.surfaceCard))
        .overlay(
            cardShape.strokeBorder(
                palette.accentAi.opacity(palette.isDark ? 0.38 : 0.26),
                lineWidth: 1
            )
        )
        .plumeShadow(palette.shadowContact)
    }

    private func headerRow(targetLang: TranslationTargetLanguage) -> some View {
        HStack(spacing: PlumeMetrics.space2) {
            Image(systemName: "sparkles")
                .font(.system(size: 11, weight: .semibold))
                .foregroundStyle(palette.accentAi)

            Text(l("attach_ai.drawer.title"))
                .plumeFont(PlumeTypography.sectionHeader)
                .foregroundStyle(palette.inkPrimary)
                .lineLimit(1)

            Text(l("attach_ai.drawer.badge"))
                .plumeFont(PlumeTypography.keycap)
                .foregroundStyle(palette.accentAi)
                .padding(.horizontal, 6)
                .padding(.vertical, 2)
                .background(PlumeMetrics.roundedShape(PlumeMetrics.radiusXs).fill(palette.accentAiSoft))

            Text("\(lf("attach_ai.drawer.score_fmt", Int64(auditReport.readinessScore))) · \(auditReport.statusBadge)")
                .plumeFont(PlumeTypography.timestamp)
                .fontWeight(.semibold)
                .foregroundStyle(statusColor)
                .padding(.horizontal, 7)
                .padding(.vertical, 2)
                .background(Capsule().fill(statusSoftBg))

            Text(lf("attach_ai.drawer.target_fmt", targetLang.nativeName))
                .plumeFont(PlumeTypography.timestamp)
                .fontWeight(.medium)
                .foregroundStyle(palette.accentPrimary)
                .padding(.horizontal, 7)
                .padding(.vertical, 2)
                .background(Capsule().fill(palette.accentPrimarySoft))

            Spacer(minLength: PlumeMetrics.space1)

            Button {
                PlumeMotion.perform(PlumeMotion.snappy, reduceMotion: reduceMotion) {
                    onDismiss()
                }
            } label: {
                Text(l("attach_ai.drawer.dismiss"))
                    .plumeFont(PlumeTypography.caption)
                    .foregroundStyle(palette.inkSecondary)
            }
            .buttonStyle(.plain)
            .focusEffectDisabled()
        }
    }

    private func findingRow(_ finding: ComposeAttachmentAiFinding) -> some View {
        let sevColor: Color = switch finding.severity {
        case .high: palette.accentDanger
        case .medium: palette.accentWarning
        case .info: palette.accentPrimary
        }
        let sevBg: Color = switch finding.severity {
        case .high: palette.accentDangerSoft
        case .medium: palette.accentWarningSoft
        case .info: palette.accentPrimarySoft
        }
        let rowShape = PlumeMetrics.roundedShape(PlumeMetrics.radiusSm)

        return HStack(alignment: .top, spacing: 8) {
            Image(systemName: finding.kind.sfSymbol)
                .font(.system(size: 10.5, weight: .semibold))
                .foregroundStyle(sevColor)
                .padding(.top, 2)

            VStack(alignment: .leading, spacing: 2) {
                HStack(spacing: 6) {
                    Text(finding.title)
                        .plumeFont(PlumeTypography.caption)
                        .fontWeight(.semibold)
                        .foregroundStyle(palette.inkPrimary)
                        .lineLimit(1)

                    Text(finding.severity.localizedTitle(localeCode: localeCode))
                        .font(.system(size: 9.5, weight: .semibold))
                        .foregroundStyle(sevColor)
                        .padding(.horizontal, 5)
                        .padding(.vertical, 1)
                        .background(Capsule().fill(sevBg))
                }

                Text(finding.suggestedFix)
                    .plumeFont(PlumeTypography.timestamp)
                    .foregroundStyle(palette.inkSecondary)
                    .lineLimit(2)
            }
            Spacer(minLength: 0)
        }
        .padding(.horizontal, 8)
        .padding(.vertical, 5)
        .background(rowShape.fill(palette.surfaceSubtle))
    }

    private var actionRow: some View {
        let btnShape = PlumeMetrics.roundedShape(PlumeMetrics.radiusSm)
        return HStack(spacing: PlumeMetrics.space2) {
            if canInsertCoverNote && !attachments.filter({ $0.error == nil }).isEmpty {
                Button {
                    onInsertQuickManifest()
                } label: {
                    HStack(spacing: 5) {
                        Image(systemName: "text.insert")
                            .font(.system(size: 10.5, weight: .semibold))
                        Text(l("attach_ai.drawer.quick_insert"))
                            .plumeFont(PlumeTypography.caption)
                            .fontWeight(.semibold)
                    }
                    .foregroundStyle(palette.accentPrimary)
                    .padding(.horizontal, 10)
                    .padding(.vertical, 5)
                    .background(btnShape.fill(palette.accentPrimarySoft))
                    .overlay(btnShape.strokeBorder(palette.accentPrimary.opacity(0.28), lineWidth: 1))
                }
                .buttonStyle(PlumePressButtonStyle(pressedScale: 0.97))
                .focusEffectDisabled()
            }

            Spacer(minLength: 0)

            Button {
                onOpenStudio()
            } label: {
                HStack(spacing: 5) {
                    Image(systemName: "wand.and.sparkles")
                        .font(.system(size: 10.5, weight: .semibold))
                    Text(l("attach_ai.drawer.open_studio"))
                        .plumeFont(PlumeTypography.caption)
                        .fontWeight(.semibold)
                }
                .foregroundStyle(palette.inkOnAccent)
                .padding(.horizontal, 11)
                .padding(.vertical, 5.5)
                .background(btnShape.fill(palette.accentAi))
            }
            .buttonStyle(PlumePressButtonStyle(pressedScale: 0.97))
            .focusEffectDisabled()
            .help(l("attach_ai.drawer.open_studio_help"))
        }
    }
}
