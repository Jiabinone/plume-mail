import PlumeAppCore
import PlumeComposeKit
import PlumeModels
import SwiftUI

/// Compact inline Vision OCR & AI Leak Guard card embedded inside `ComposeImagePrivacyPopoverView`.
struct ComposeImageOcrAiDrawerView: View {
    let localeCode: String
    let imageCount: Int
    let scanResult: ComposeImageOcrScanResult?
    let auditReport: ComposeImageOcrAuditReport?
    let isScanning: Bool
    let isAuditing: Bool
    let onRunGuard: () -> Void
    let onOpenStudio: () -> Void

    @Environment(\.plumePalette) private var palette
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private func l(_ key: String) -> String {
        ComposeImageOcrAiL10n.string(key, localeCode: localeCode)
    }

    private func lf(_ key: String, _ args: CVarArg...) -> String {
        let template = ComposeImageOcrAiL10n.string(key, localeCode: localeCode)
        return String(format: template, locale: Locale(identifier: localeCode), arguments: args)
    }

    private var activeSeverity: ComposeImageLeakSeverity {
        auditReport?.verdict ?? scanResult?.highestSeverity ?? .safe
    }

    private var activeFindings: [ComposeImageVisualLeakFinding] {
        auditReport?.findings ?? scanResult?.localFindings ?? []
    }

    private var severityColor: Color {
        switch activeSeverity {
        case .safe: return palette.accentSuccess
        case .caution: return palette.accentWarning
        case .highRisk: return palette.accentDanger
        }
    }

    private var severitySoftBg: Color {
        switch activeSeverity {
        case .safe: return palette.accentSuccessSoft
        case .caution: return palette.accentWarningSoft
        case .highRisk: return palette.accentDangerSoft
        }
    }

    var body: some View {
        let cardShape = PlumeMetrics.roundedShape(PlumeMetrics.radiusMd)
        VStack(alignment: .leading, spacing: PlumeMetrics.space2) {
            headerRow
            summaryRow
            if let topFinding = activeFindings.first {
                topFindingPreview(topFinding)
            }
            actionRow
        }
        .padding(PlumeMetrics.space3)
        .background(cardShape.fill(palette.surfaceCard))
        .overlay(
            cardShape.strokeBorder(
                activeFindings.isEmpty
                    ? palette.accentAi.opacity(palette.isDark ? 0.34 : 0.24)
                    : severityColor.opacity(palette.isDark ? 0.44 : 0.32),
                lineWidth: 1
            )
        )
    }

    private var headerRow: some View {
        HStack(spacing: 6) {
            Image(systemName: "doc.viewfinder")
                .font(.system(size: 11.5, weight: .semibold))
                .foregroundStyle(palette.accentAi)

            Text(l("ocr_ai.drawer.title"))
                .plumeFont(PlumeTypography.caption)
                .fontWeight(.semibold)
                .foregroundStyle(palette.inkPrimary)
                .lineLimit(1)

            Text(l("ocr_ai.drawer.badge"))
                .font(.system(size: 9.5, weight: .semibold))
                .foregroundStyle(palette.accentAi)
                .padding(.horizontal, 5.5)
                .padding(.vertical, 1.5)
                .background(Capsule().fill(palette.accentAiSoft))

            if scanResult?.isDemoFixture == true {
                Text(l("ocr_ai.drawer.demo_tag"))
                    .font(.system(size: 9.5, weight: .medium))
                    .foregroundStyle(palette.accentPrimary)
                    .padding(.horizontal, 5.5)
                    .padding(.vertical, 1.5)
                    .background(Capsule().fill(palette.accentPrimarySoft))
            }

            Spacer(minLength: 4)

            if scanResult != nil || auditReport != nil {
                HStack(spacing: 3) {
                    Image(systemName: activeSeverity.sfSymbol)
                        .font(.system(size: 9.5, weight: .semibold))
                    Text(activeSeverity.localizedTitle(localeCode: localeCode))
                        .font(.system(size: 10, weight: .semibold))
                }
                .foregroundStyle(severityColor)
                .padding(.horizontal, 6.5)
                .padding(.vertical, 2)
                .background(Capsule().fill(severitySoftBg))
                .fixedSize()
            }
        }
    }

    @ViewBuilder
    private var summaryRow: some View {
        if isScanning {
            HStack(spacing: 6) {
                ProgressView()
                    .controlSize(.mini)
                    .scaleEffect(0.75)
                Text(l("ocr_ai.drawer.scanning"))
                    .plumeFont(PlumeTypography.timestamp)
                    .foregroundStyle(palette.inkSecondary)
            }
        } else if let auditReport {
            VStack(alignment: .leading, spacing: 2) {
                Text(auditReport.executiveSummary)
                    .plumeFont(PlumeTypography.timestamp)
                    .foregroundStyle(palette.inkSecondary)
                    .lineLimit(2)
                if !auditReport.redactionChecklist.isEmpty {
                    Text(lf("ocr_ai.drawer.ai_ready", Int64(auditReport.redactionChecklist.count)))
                        .font(.system(size: 10, weight: .medium))
                        .foregroundStyle(palette.accentAi)
                }
            }
        } else if let scanResult {
            if scanResult.lines.isEmpty {
                Text(lf("ocr_ai.drawer.no_text", Int64(max(1, imageCount))))
                    .plumeFont(PlumeTypography.timestamp)
                    .foregroundStyle(palette.inkTertiary)
            } else if activeFindings.isEmpty {
                Text(lf("ocr_ai.drawer.lines_clean", Int64(scanResult.lines.count)))
                    .plumeFont(PlumeTypography.timestamp)
                    .foregroundStyle(palette.accentSuccess)
            } else {
                Text(lf("ocr_ai.drawer.lines_summary", Int64(scanResult.lines.count), Int64(activeFindings.count)))
                    .plumeFont(PlumeTypography.timestamp)
                    .fontWeight(.medium)
                    .foregroundStyle(severityColor)
            }
        }
    }

    private func topFindingPreview(_ finding: ComposeImageVisualLeakFinding) -> some View {
        let previewShape = PlumeMetrics.roundedShape(PlumeMetrics.radiusSm)
        return HStack(spacing: 6) {
            Image(systemName: finding.category.sfSymbol)
                .font(.system(size: 10, weight: .semibold))
                .foregroundStyle(severityColor)

            Text(finding.category.localizedTitle(localeCode: localeCode))
                .font(.system(size: 10, weight: .semibold))
                .foregroundStyle(severityColor)
                .fixedSize()

            Text(finding.matchedSnippet)
                .font(.system(size: 10.5, design: .monospaced))
                .foregroundStyle(palette.inkPrimary)
                .lineLimit(1)
                .truncationMode(.middle)

            Spacer(minLength: 0)
        }
        .padding(.horizontal, 7)
        .padding(.vertical, 4)
        .background(previewShape.fill(severitySoftBg.opacity(0.65)))
    }

    private var actionRow: some View {
        HStack(spacing: PlumeMetrics.space2) {
            Button {
                PlumeMotion.perform(PlumeMotion.snappy, reduceMotion: reduceMotion) {
                    onRunGuard()
                }
            } label: {
                HStack(spacing: 4) {
                    if isAuditing {
                        ProgressView()
                            .controlSize(.mini)
                            .scaleEffect(0.70)
                    } else {
                        Image(systemName: "sparkles")
                            .font(.system(size: 10, weight: .semibold))
                    }
                    Text(isAuditing ? l("ocr_ai.drawer.running_ai") : l("ocr_ai.drawer.run_guard"))
                        .plumeFont(PlumeTypography.timestamp)
                        .fontWeight(.semibold)
                }
                .foregroundStyle(palette.accentAi)
                .padding(.horizontal, 8.5)
                .padding(.vertical, 4.5)
                .background(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm).fill(palette.accentAiSoft))
                .overlay(
                    PlumeMetrics.roundedShape(PlumeMetrics.radiusSm)
                        .strokeBorder(palette.accentAi.opacity(0.28), lineWidth: 0.75)
                )
            }
            .buttonStyle(PlumePressButtonStyle(pressedScale: 0.96))
            .focusEffectDisabled()
            .disabled(isScanning || isAuditing)

            Spacer(minLength: 0)

            Button {
                onOpenStudio()
            } label: {
                HStack(spacing: 4) {
                    Image(systemName: "rectangle.expand.vertical")
                        .font(.system(size: 10, weight: .semibold))
                    Text(l("ocr_ai.drawer.open_studio"))
                        .plumeFont(PlumeTypography.timestamp)
                        .fontWeight(.semibold)
                }
                .foregroundStyle(palette.accentPrimary)
                .padding(.horizontal, 8.5)
                .padding(.vertical, 4.5)
                .background(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm).fill(palette.accentPrimarySoft))
                .overlay(
                    PlumeMetrics.roundedShape(PlumeMetrics.radiusSm)
                        .strokeBorder(palette.accentPrimary.opacity(0.28), lineWidth: 0.75)
                )
            }
            .buttonStyle(PlumePressButtonStyle(pressedScale: 0.96))
            .focusEffectDisabled()
        }
    }
}
