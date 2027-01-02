import AppKit
import PlumeAppCore
import PlumeComposeKit
import PlumeModels
import SwiftUI

/// Compact AI Bilingual Cover-Note & Passcode Handover card embedded inside `ComposePdfEncryptPopoverView`.
struct ComposePdfEncryptAiDrawerView: View {
    let localeCode: String
    let report: PdfEncryptAiHandoverReport?
    @Binding var targetLanguage: PdfEncryptTargetLanguage
    let isAuditing: Bool
    let canInsertIntoDraft: Bool
    let onRunAudit: () -> Void
    let onOpenStudio: () -> Void
    let onInsertCoverNote: ((String) -> Void)?

    @Environment(\.plumePalette) private var palette
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    @State private var feedbackKind: FeedbackKind? = nil
    @State private var feedbackTask: Task<Void, Never>? = nil

    private enum FeedbackKind {
        case inserted
        case copied
    }

    private func l(_ key: String) -> String {
        ComposePdfEncryptAiL10n.string(key, localeCode: localeCode)
    }

    var body: some View {
        let cardShape = PlumeMetrics.roundedShape(PlumeMetrics.radiusMd)
        VStack(alignment: .leading, spacing: PlumeMetrics.space2) {
            headerRow
            summaryRow
            if let report {
                coverPreviewCard(report)
            }
            controlsRow
        }
        .padding(PlumeMetrics.space3)
        .background(cardShape.fill(palette.surfaceCard))
        .overlay(
            cardShape.strokeBorder(
                palette.accentAi.opacity(palette.isDark ? 0.34 : 0.24),
                lineWidth: 1
            )
        )
        .onDisappear {
            feedbackTask?.cancel()
            feedbackTask = nil
        }
    }

    private var headerRow: some View {
        HStack(spacing: 6) {
            Image(systemName: "sparkles")
                .font(.system(size: 11, weight: .semibold))
                .foregroundStyle(palette.accentAi)

            Text(l("pdf_ai.drawer.title"))
                .plumeFont(PlumeTypography.caption)
                .fontWeight(.semibold)
                .foregroundStyle(palette.inkPrimary)
                .lineLimit(1)

            Text(l("pdf_ai.drawer.badge"))
                .font(.system(size: 9.5, weight: .semibold))
                .foregroundStyle(palette.accentAi)
                .padding(.horizontal, 5.5)
                .padding(.vertical, 1.5)
                .background(Capsule().fill(palette.accentAiSoft))

            Spacer(minLength: 4)

            if let report {
                let leakPassed = report.zeroLeakCheck.passed
                HStack(spacing: 3) {
                    Image(systemName: leakPassed ? "checkmark.shield.fill" : "exclamationmark.shield.fill")
                        .font(.system(size: 9.5, weight: .semibold))
                    Text(l(leakPassed ? "pdf_ai.guard.verified" : "pdf_ai.guard.sanitized"))
                        .font(.system(size: 9.5, weight: .semibold))
                        .lineLimit(1)
                }
                .foregroundStyle(leakPassed ? palette.accentSuccess : palette.accentWarning)
                .padding(.horizontal, 6)
                .padding(.vertical, 2)
                .background(Capsule().fill(leakPassed ? palette.accentSuccessSoft : palette.accentWarningSoft))
                .fixedSize()
            }
        }
    }

    @ViewBuilder
    private var summaryRow: some View {
        if let report {
            HStack(spacing: 6) {
                HStack(spacing: 4) {
                    Image(systemName: report.sensitivityTier.sfSymbol)
                        .font(.system(size: 9.5, weight: .semibold))
                    Text(report.sensitivityTier.localizedTitle(localeCode: localeCode))
                        .font(.system(size: 10, weight: .semibold))
                }
                .foregroundStyle(palette.accentPrimary)
                .padding(.horizontal, 6)
                .padding(.vertical, 2)
                .background(Capsule().fill(palette.accentPrimarySoft))

                Text(
                    ComposePdfEncryptAiL10n.format(
                        "pdf_ai.drawer.risk_score_fmt",
                        localeCode: localeCode,
                        Int64(report.riskScore)
                    )
                )
                .font(.system(size: 10, weight: .medium))
                .foregroundStyle(palette.inkSecondary)

                Spacer(minLength: 2)

                Text(
                    l(
                        report.recommendedAllowPrinting
                            ? "pdf_ai.drawer.perm_open_summary"
                            : "pdf_ai.drawer.perm_locked_summary"
                    )
                )
                .font(.system(size: 10, weight: .medium))
                .foregroundStyle(palette.inkTertiary)
                .lineLimit(1)
            }
        } else {
            Text(l("pdf_ai.drawer.subtitle_prompt"))
                .plumeFont(PlumeTypography.timestamp)
                .foregroundStyle(palette.inkSecondary)
                .fixedSize(horizontal: false, vertical: true)
        }
    }

    private func coverPreviewCard(_ report: PdfEncryptAiHandoverReport) -> some View {
        let previewShape = PlumeMetrics.roundedShape(PlumeMetrics.radiusSm)
        return VStack(alignment: .leading, spacing: 5) {
            HStack(spacing: 6) {
                Text(l("pdf_ai.drawer.cover_preview"))
                    .font(.system(size: 10, weight: .semibold))
                    .foregroundStyle(palette.inkSecondary)
                Text("· \(report.targetLanguage.nativeName)")
                    .font(.system(size: 10, weight: .medium))
                    .foregroundStyle(palette.accentPrimary)
                Spacer(minLength: 0)
            }

            Text(report.coverNoteTarget)
                .plumeFont(PlumeTypography.timestamp)
                .foregroundStyle(palette.inkPrimary)
                .lineLimit(2)
                .fixedSize(horizontal: false, vertical: true)

            HStack(spacing: 6) {
                if canInsertIntoDraft, let onInsertCoverNote {
                    Button {
                        onInsertCoverNote(report.coverNoteTarget)
                        triggerFeedback(.inserted)
                    } label: {
                        HStack(spacing: 3.5) {
                            Image(systemName: feedbackKind == .inserted ? "checkmark" : "text.insert")
                                .font(.system(size: 9.5, weight: .semibold))
                            Text(l(feedbackKind == .inserted ? "pdf_ai.drawer.inserted" : "pdf_ai.drawer.insert_draft"))
                                .font(.system(size: 10, weight: .semibold))
                        }
                        .foregroundStyle(feedbackKind == .inserted ? palette.accentSuccess : palette.accentPrimary)
                        .padding(.horizontal, 7)
                        .padding(.vertical, 3)
                        .background(
                            Capsule().fill(
                                feedbackKind == .inserted ? palette.accentSuccessSoft : palette.accentPrimarySoft
                            )
                        )
                    }
                    .buttonStyle(PlumePressButtonStyle(pressedScale: 0.96))
                    .focusEffectDisabled()
                }

                Button {
                    NSPasteboard.general.clearContents()
                    NSPasteboard.general.setString(report.coverNoteTarget, forType: .string)
                    triggerFeedback(.copied)
                } label: {
                    HStack(spacing: 3.5) {
                        Image(systemName: feedbackKind == .copied ? "checkmark" : "doc.on.doc")
                            .font(.system(size: 9.5, weight: .semibold))
                        Text(l(feedbackKind == .copied ? "pdf_ai.drawer.copied" : "pdf_ai.drawer.copy_cover"))
                            .font(.system(size: 10, weight: .medium))
                    }
                    .foregroundStyle(feedbackKind == .copied ? palette.accentSuccess : palette.inkSecondary)
                    .padding(.horizontal, 7)
                    .padding(.vertical, 3)
                    .background(Capsule().fill(palette.surfaceSubtle))
                }
                .buttonStyle(PlumePressButtonStyle(pressedScale: 0.96))
                .focusEffectDisabled()

                Spacer(minLength: 0)
            }
        }
        .padding(7.5)
        .background(previewShape.fill(palette.surfaceSubtle))
        .overlay(previewShape.strokeBorder(palette.borderSubtle, lineWidth: 0.75))
    }

    private var controlsRow: some View {
        HStack(spacing: 6) {
            Picker("", selection: $targetLanguage) {
                ForEach(PdfEncryptTargetLanguage.allCases) { lang in
                    Text(lang.nativeName).tag(lang)
                }
            }
            .labelsHidden()
            .controlSize(.small)
            .frame(width: 92)

            Button {
                PlumeMotion.perform(PlumeMotion.snappy, reduceMotion: reduceMotion) {
                    onRunAudit()
                }
            } label: {
                HStack(spacing: 4) {
                    if isAuditing {
                        ProgressView()
                            .controlSize(.mini)
                            .scaleEffect(0.68)
                    } else {
                        Image(systemName: "sparkles")
                            .font(.system(size: 9.5, weight: .semibold))
                    }
                    Text(l(isAuditing ? "pdf_ai.drawer.generating" : "pdf_ai.drawer.generate"))
                        .font(.system(size: 10.5, weight: .semibold))
                        .lineLimit(1)
                }
                .foregroundStyle(palette.accentAi)
                .padding(.horizontal, 8)
                .padding(.vertical, 4.5)
                .background(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm).fill(palette.accentAiSoft))
                .overlay(
                    PlumeMetrics.roundedShape(PlumeMetrics.radiusSm)
                        .strokeBorder(palette.accentAi.opacity(0.28), lineWidth: 0.75)
                )
            }
            .buttonStyle(PlumePressButtonStyle(pressedScale: 0.96))
            .focusEffectDisabled()
            .disabled(isAuditing)

            Spacer(minLength: 2)

            Button {
                onOpenStudio()
            } label: {
                HStack(spacing: 4) {
                    Image(systemName: "rectangle.expand.vertical")
                        .font(.system(size: 9.5, weight: .semibold))
                    Text(l("pdf_ai.drawer.open_studio"))
                        .font(.system(size: 10.5, weight: .semibold))
                        .lineLimit(1)
                }
                .foregroundStyle(palette.accentPrimary)
                .padding(.horizontal, 8)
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

    private func triggerFeedback(_ kind: FeedbackKind) {
        feedbackKind = kind
        feedbackTask?.cancel()
        feedbackTask = Task {
            try? await Task.sleep(for: .seconds(2))
            if !Task.isCancelled {
                feedbackKind = nil
            }
        }
    }
}
