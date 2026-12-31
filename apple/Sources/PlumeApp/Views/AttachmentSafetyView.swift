import PlumeModels
import SwiftUI

/// Compact shield pill badge for attachment risk levels.
struct AttachmentSafetyBadge: View {
    let level: AttachmentRiskLevel
    let localeCode: String
    var showWhenSafe: Bool = false

    @Environment(\.plumePalette) private var palette

    private var tint: Color {
        switch level {
        case .safe: palette.accentSuccess
        case .caution: palette.accentWarning
        case .highRisk: palette.accentDanger
        }
    }

    private var softBackground: Color {
        switch level {
        case .safe: palette.accentSuccessSoft
        case .caution: palette.accentWarningSoft
        case .highRisk: palette.accentDangerSoft
        }
    }

    var body: some View {
        if level != .safe || showWhenSafe {
            HStack(spacing: 4) {
                Image(systemName: level.systemImage)
                    .font(.system(size: 10, weight: .semibold))
                Text(level.localizedBadgeTitle(localeCode: localeCode))
                    .plumeFont(PlumeTypography.timestamp)
                    .fontWeight(.semibold)
            }
            .foregroundStyle(tint)
            .padding(.horizontal, 7)
            .padding(.vertical, 2.5)
            .background(Capsule().fill(softBackground))
            .overlay(
                Capsule()
                    .strokeBorder(tint.opacity(palette.isDark ? 0.34 : 0.22), lineWidth: 1)
            )
            .fixedSize(horizontal: true, vertical: false)
        }
    }
}

/// Offline attachment safety inspection banner shown in the Attachments Hub detail studio card.
struct AttachmentSafetyBannerView: View {
    let report: AttachmentSafetyReport
    let localeCode: String

    @Environment(\.plumePalette) private var palette

    private var accent: Color {
        switch report.level {
        case .safe: palette.accentSuccess
        case .caution: palette.accentWarning
        case .highRisk: palette.accentDanger
        }
    }

    private var titleText: String {
        switch report.level {
        case .safe:
            AttachmentSafetyL10n.string("attachment_safety.banner.safe_title", localeCode: localeCode)
        case .caution:
            AttachmentSafetyL10n.string("attachment_safety.banner.caution_title", localeCode: localeCode)
        case .highRisk:
            AttachmentSafetyL10n.string("attachment_safety.banner.high_risk_title", localeCode: localeCode)
        }
    }

    private var extensionText: String {
        if let ext = report.effectiveExtension, !ext.isEmpty {
            return ".\(ext)"
        }
        return AttachmentSafetyL10n.string("attachment_safety.banner.extension_none", localeCode: localeCode)
    }

    var body: some View {
        PlumeGlassCard(
            cornerRadius: PlumeMetrics.radiusMd,
            padding: EdgeInsets(top: 10, leading: 12, bottom: 10, trailing: 12),
            elevation: .flat,
            accentBarColor: accent,
            tint: report.level == .safe ? nil : accent
        ) {
            VStack(alignment: .leading, spacing: PlumeMetrics.space2) {
                HStack(alignment: .center, spacing: PlumeMetrics.space2) {
                    Image(systemName: report.level.systemImage)
                        .font(.system(size: 13, weight: .semibold))
                        .foregroundStyle(accent)

                    Text(titleText)
                        .plumeFont(PlumeTypography.caption)
                        .fontWeight(.semibold)
                        .foregroundStyle(palette.inkPrimary)
                        .lineLimit(2)

                    Spacer(minLength: PlumeMetrics.space2)

                    AttachmentSafetyBadge(
                        level: report.level,
                        localeCode: localeCode,
                        showWhenSafe: true
                    )
                }

                if report.findings.isEmpty {
                    Text(AttachmentSafetyL10n.string("attachment_safety.banner.safe_subtitle", localeCode: localeCode))
                        .plumeFont(PlumeTypography.timestamp)
                        .foregroundStyle(palette.inkSecondary)
                        .fixedSize(horizontal: false, vertical: true)
                } else {
                    VStack(alignment: .leading, spacing: 5) {
                        ForEach(report.findings) { finding in
                            HStack(alignment: .firstTextBaseline, spacing: 7) {
                                Circle()
                                    .fill(finding.level == .highRisk ? palette.accentDanger : palette.accentWarning)
                                    .frame(width: 4.5, height: 4.5)
                                    .offset(y: -1)
                                VStack(alignment: .leading, spacing: 1.5) {
                                    Text(finding.reason.localizedTitle(localeCode: localeCode))
                                        .plumeFont(PlumeTypography.caption)
                                        .fontWeight(.semibold)
                                        .foregroundStyle(palette.inkPrimary)
                                    Text(finding.reason.localizedExplanation(localeCode: localeCode))
                                        .plumeFont(PlumeTypography.timestamp)
                                        .foregroundStyle(palette.inkSecondary)
                                        .fixedSize(horizontal: false, vertical: true)
                                }
                            }
                        }
                    }
                    .padding(.leading, 2)
                }

                HStack(spacing: PlumeMetrics.space2) {
                    safetyMetaTag(
                        label: AttachmentSafetyL10n.string("attachment_safety.banner.extension_label", localeCode: localeCode),
                        value: extensionText
                    )
                    if !report.normalizedContentType.isEmpty {
                        safetyMetaTag(
                            label: AttachmentSafetyL10n.string("attachment_safety.banner.mime_label", localeCode: localeCode),
                            value: report.normalizedContentType
                        )
                    }
                    if report.reasons.contains(.bidiOverride) {
                        safetyMetaTag(
                            label: AttachmentSafetyL10n.string("attachment_safety.banner.sanitized_name_label", localeCode: localeCode),
                            value: report.sanitizedDisplayName
                        )
                    }
                }
            }
        }
    }

    private func safetyMetaTag(label: String, value: String) -> some View {
        HStack(spacing: 4) {
            Text(label)
                .plumeFont(PlumeTypography.timestamp)
                .foregroundStyle(palette.inkTertiary)
            Text(value)
                .font(.system(size: 10.5, weight: .medium, design: .monospaced))
                .foregroundStyle(palette.inkSecondary)
                .lineLimit(1)
                .truncationMode(.middle)
        }
        .padding(.horizontal, 7)
        .padding(.vertical, 3)
        .background(
            PlumeMetrics.roundedShape(PlumeMetrics.radiusXs + 1)
                .fill(palette.surfaceSubtle)
        )
        .overlay(
            PlumeMetrics.roundedShape(PlumeMetrics.radiusXs + 1)
                .strokeBorder(palette.borderSubtle, lineWidth: 1)
        )
    }
}

/// Pending high-risk attachment open/preview request awaiting explicit user confirmation.
struct AttachmentRiskConfirmationRequest: Identifiable {
    let id = UUID()
    let report: AttachmentSafetyReport
    let onConfirm: () -> Void

    func formattedAlertMessage(localeCode: String) -> String {
        let extText: String = if let ext = report.effectiveExtension, !ext.isEmpty {
            ".\(ext)"
        } else {
            AttachmentSafetyL10n.string("attachment_safety.banner.extension_none", localeCode: localeCode)
        }
        let reasonLines = report.findings.map { finding in
            "• \(finding.reason.localizedTitle(localeCode: localeCode)) — \(finding.reason.localizedExplanation(localeCode: localeCode))"
        }.joined(separator: "\n")

        return AttachmentSafetyL10n.format(
            "attachment_safety.alert.message",
            localeCode: localeCode,
            report.sanitizedDisplayName,
            extText,
            reasonLines
        )
    }
}

private struct AttachmentRiskAlertModifier: ViewModifier {
    @Binding var request: AttachmentRiskConfirmationRequest?
    let localeCode: String

    func body(content: Content) -> some View {
        content.alert(
            AttachmentSafetyL10n.string("attachment_safety.alert.title", localeCode: localeCode),
            isPresented: Binding(
                get: { request != nil },
                set: { isPresented in
                    if !isPresented {
                        request = nil
                    }
                }
            ),
            presenting: request
        ) { item in
            Button(
                AttachmentSafetyL10n.string("attachment_safety.alert.cancel", localeCode: localeCode),
                role: .cancel
            ) {
                request = nil
            }
            Button(
                AttachmentSafetyL10n.string("attachment_safety.alert.open_anyway", localeCode: localeCode),
                role: .destructive
            ) {
                let confirm = item.onConfirm
                request = nil
                confirm()
            }
        } message: { item in
            Text(item.formattedAlertMessage(localeCode: localeCode))
        }
    }
}

extension View {
    func attachmentRiskConfirmationAlert(
        request: Binding<AttachmentRiskConfirmationRequest?>,
        localeCode: String
    ) -> some View {
        modifier(AttachmentRiskAlertModifier(request: request, localeCode: localeCode))
    }
}
