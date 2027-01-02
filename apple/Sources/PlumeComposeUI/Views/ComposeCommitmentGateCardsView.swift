import PlumeAppCore
import PlumeComposeKit
import PlumeModels
import SwiftUI

/// Atelier frosted card displaying an individual commitment risk finding, Original -> Safer diff,
/// bilingual rationale, collapsible native back-translation, and a per-clause fix toggle.
package struct CommitmentRiskFindingCardView: View {
    package let finding: CommitmentRiskFinding
    package let isSelected: Bool
    package let localeCode: String
    package let onToggle: () -> Void

    @Environment(\.plumePalette) private var palette
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var showBackTranslation: Bool = true

    package init(
        finding: CommitmentRiskFinding,
        isSelected: Bool,
        localeCode: String,
        onToggle: @escaping () -> Void
    ) {
        self.finding = finding
        self.isSelected = isSelected
        self.localeCode = localeCode
        self.onToggle = onToggle
    }

    private func l(_ key: String) -> String {
        ComposeCommitmentGateL10n.string(key, localeCode: localeCode)
    }

    private var severityTint: Color {
        switch finding.severity {
        case .high: palette.accentDanger
        case .medium: palette.accentWarning
        case .low: palette.accentPrimary
        }
    }

    private var severitySoft: Color {
        switch finding.severity {
        case .high: palette.accentDangerSoft
        case .medium: palette.accentWarningSoft
        case .low: palette.accentPrimarySoft
        }
    }

    private var isFactMismatch: Bool {
        finding.category == .factMismatch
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
            accentBarColor: severityTint,
            borderColor: isSelected ? severityTint.opacity(0.32) : palette.borderSubtle
        ) {
            VStack(alignment: .leading, spacing: PlumeMetrics.space2) {
                headerRow
                Text(finding.bilingualRiskExplanation)
                    .plumeFont(PlumeTypography.caption)
                    .foregroundStyle(palette.inkSecondary)
                    .fixedSize(horizontal: false, vertical: true)

                diffStrip

                if isFactMismatch {
                    HStack(spacing: 6) {
                        Image(systemName: "info.circle")
                            .font(.system(size: 11, weight: .semibold))
                            .foregroundStyle(palette.accentWarning)
                        Text(l("commit_gate.finding.manual_note"))
                            .plumeFont(PlumeTypography.timestamp)
                            .foregroundStyle(palette.inkSecondary)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                    .padding(.horizontal, 8)
                    .padding(.vertical, 5)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .background(
                        PlumeMetrics.roundedShape(PlumeMetrics.radiusSm)
                            .fill(palette.accentWarningSoft.opacity(0.6))
                    )
                }

                backTranslationBlock
            }
        }
    }

    private var headerRow: some View {
        HStack(spacing: PlumeMetrics.space2) {
            Label(finding.category.localizedTitle(localeCode: localeCode), systemImage: finding.category.sfSymbol)
                .plumeFont(PlumeTypography.timestamp)
                .fontWeight(.semibold)
                .foregroundStyle(palette.inkSecondary)
                .padding(.horizontal, 7)
                .padding(.vertical, 2.5)
                .background(Capsule().fill(palette.surfaceSubtle))

            Text(finding.severity.localizedTitle(localeCode: localeCode))
                .plumeFont(PlumeTypography.timestamp)
                .fontWeight(.semibold)
                .foregroundStyle(severityTint)
                .padding(.horizontal, 7)
                .padding(.vertical, 2.5)
                .background(Capsule().fill(severitySoft))

            Text(finding.isFromAi ? l("commit_gate.finding.source_ai") : l("commit_gate.finding.source_local"))
                .plumeFont(PlumeTypography.timestamp)
                .foregroundStyle(finding.isFromAi ? palette.accentAi : palette.inkTertiary)
                .padding(.horizontal, 6)
                .padding(.vertical, 2)
                .background(
                    Capsule().fill(finding.isFromAi ? palette.accentAiSoft : palette.surfaceSubtle)
                )

            Text(finding.riskTitle)
                .plumeFont(PlumeTypography.callout)
                .fontWeight(.semibold)
                .foregroundStyle(palette.inkPrimary)
                .lineLimit(1)

            Spacer(minLength: PlumeMetrics.space2)

            Toggle(
                l("commit_gate.finding.include_fix"),
                isOn: Binding(
                    get: { isSelected },
                    set: { _ in onToggle() }
                )
            )
            .toggleStyle(.switch)
            .controlSize(.small)
            .plumeFont(PlumeTypography.caption)
            .foregroundStyle(palette.inkPrimary)
            .fixedSize()
        }
    }

    private var diffStrip: some View {
        HStack(alignment: .top, spacing: PlumeMetrics.space2) {
            VStack(alignment: .leading, spacing: 3) {
                Text(l("commit_gate.finding.original_label"))
                    .plumeFont(PlumeTypography.timestamp)
                    .fontWeight(.semibold)
                    .foregroundStyle(palette.accentDanger)
                Text(finding.originalQuote)
                    .plumeFont(PlumeTypography.caption)
                    .strikethrough(!isFactMismatch, color: palette.accentDanger.opacity(0.65))
                    .foregroundStyle(palette.inkPrimary)
                    .textSelection(.enabled)
                    .fixedSize(horizontal: false, vertical: true)
            }
            .padding(8)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(
                PlumeMetrics.roundedShape(PlumeMetrics.radiusSm)
                    .fill(palette.accentDangerSoft.opacity(0.55))
            )
            .overlay(
                PlumeMetrics.roundedShape(PlumeMetrics.radiusSm)
                    .strokeBorder(palette.accentDanger.opacity(0.22), lineWidth: 1)
            )

            Image(systemName: "arrow.right")
                .font(.system(size: 11, weight: .semibold))
                .foregroundStyle(palette.inkTertiary)
                .padding(.top, 18)

            VStack(alignment: .leading, spacing: 3) {
                Text(l("commit_gate.finding.safer_label"))
                    .plumeFont(PlumeTypography.timestamp)
                    .fontWeight(.semibold)
                    .foregroundStyle(palette.accentSuccess)
                Text(finding.saferReplacement)
                    .plumeFont(PlumeTypography.caption)
                    .fontWeight(.medium)
                    .foregroundStyle(palette.inkPrimary)
                    .textSelection(.enabled)
                    .fixedSize(horizontal: false, vertical: true)
            }
            .padding(8)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(
                PlumeMetrics.roundedShape(PlumeMetrics.radiusSm)
                    .fill(palette.accentSuccessSoft.opacity(0.62))
            )
            .overlay(
                PlumeMetrics.roundedShape(PlumeMetrics.radiusSm)
                    .strokeBorder(palette.accentSuccess.opacity(0.24), lineWidth: 1)
            )
        }
    }

    private var backTranslationBlock: some View {
        VStack(alignment: .leading, spacing: 4) {
            Button {
                PlumeMotion.perform(PlumeMotion.snappy, reduceMotion: reduceMotion) {
                    showBackTranslation.toggle()
                }
            } label: {
                HStack(spacing: 5) {
                    Image(systemName: "arrow.triangle.2.circlepath")
                        .font(.system(size: 10, weight: .semibold))
                    Text(l("commit_gate.finding.backtrans_label"))
                        .plumeFont(PlumeTypography.timestamp)
                        .fontWeight(.semibold)
                    Spacer()
                    Text(showBackTranslation ? l("commit_gate.finding.backtrans_hide") : l("commit_gate.finding.backtrans_show"))
                        .plumeFont(PlumeTypography.timestamp)
                        .foregroundStyle(palette.inkTertiary)
                }
                .foregroundStyle(palette.accentPrimary)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)

            if showBackTranslation {
                Text(finding.backTranslation)
                    .plumeFont(PlumeTypography.caption)
                    .foregroundStyle(palette.inkSecondary)
                    .textSelection(.enabled)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        .padding(.horizontal, 9)
        .padding(.vertical, 6)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(
            PlumeMetrics.roundedShape(PlumeMetrics.radiusSm)
                .fill(palette.surfaceSubtle)
        )
    }
}

/// Preview card showing the conditioned safe draft, bilingual back-translation summary,
/// non-binding caveat footer toggle, and one-click Apply / Copy actions.
package struct CommitmentSafeDraftPreviewCardView: View {
    package let previewDraftBody: String
    package let fullSafeDraftBody: String
    package let backTranslationSummary: String
    package let caveatFooter: CommitmentCaveatFooter?
    @Binding package var includeCaveatFooter: Bool
    package let selectedFixCount: Int
    package let copiedFeedback: Bool
    package let localeCode: String
    package let onApplySelected: () -> Void
    package let onApplyFullSafeDraft: () -> Void
    package let onCopySafeDraft: () -> Void

    @Environment(\.plumePalette) private var palette

    package init(
        previewDraftBody: String,
        fullSafeDraftBody: String,
        backTranslationSummary: String,
        caveatFooter: CommitmentCaveatFooter?,
        includeCaveatFooter: Binding<Bool>,
        selectedFixCount: Int,
        copiedFeedback: Bool,
        localeCode: String,
        onApplySelected: @escaping () -> Void,
        onApplyFullSafeDraft: @escaping () -> Void,
        onCopySafeDraft: @escaping () -> Void
    ) {
        self.previewDraftBody = previewDraftBody
        self.fullSafeDraftBody = fullSafeDraftBody
        self.backTranslationSummary = backTranslationSummary
        self.caveatFooter = caveatFooter
        self._includeCaveatFooter = includeCaveatFooter
        self.selectedFixCount = selectedFixCount
        self.copiedFeedback = copiedFeedback
        self.localeCode = localeCode
        self.onApplySelected = onApplySelected
        self.onApplyFullSafeDraft = onApplyFullSafeDraft
        self.onCopySafeDraft = onCopySafeDraft
    }

    private func l(_ key: String) -> String {
        ComposeCommitmentGateL10n.string(key, localeCode: localeCode)
    }

    private func lf(_ key: String, _ args: CVarArg...) -> String {
        ComposeCommitmentGateL10n.formatArgs(key, localeCode: localeCode, arguments: args)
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
            accentBarColor: palette.accentAi,
            borderColor: palette.accentAi.opacity(0.28)
        ) {
            VStack(alignment: .leading, spacing: PlumeMetrics.space3) {
                HStack(spacing: PlumeMetrics.space2) {
                    Image(systemName: "doc.text.magnifyingglass")
                        .font(.system(size: 12, weight: .semibold))
                        .foregroundStyle(palette.accentAi)
                    Text(l("commit_gate.preview.heading"))
                        .plumeFont(PlumeTypography.cardTitle)
                        .foregroundStyle(palette.inkPrimary)
                    Spacer()
                    Button {
                        onCopySafeDraft()
                    } label: {
                        Label(
                            copiedFeedback ? l("commit_gate.preview.copied") : l("commit_gate.preview.copy"),
                            systemImage: copiedFeedback ? "checkmark" : "doc.on.doc"
                        )
                    }
                    .buttonStyle(SettingsActionButtonStyle(variant: .secondary, compact: true))
                    .disabled(previewDraftBody.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                }

                HStack(alignment: .top, spacing: PlumeMetrics.space3) {
                    VStack(alignment: .leading, spacing: 4) {
                        Text(l("commit_gate.preview.heading"))
                            .plumeFont(PlumeTypography.timestamp)
                            .fontWeight(.semibold)
                            .foregroundStyle(palette.inkTertiary)
                        Text(previewDraftBody)
                            .plumeFont(PlumeTypography.body)
                            .foregroundStyle(palette.inkPrimary)
                            .textSelection(.enabled)
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .padding(10)
                            .background(
                                PlumeMetrics.roundedShape(PlumeMetrics.radiusSm)
                                    .fill(palette.canvasList)
                            )
                            .overlay(
                                PlumeMetrics.roundedShape(PlumeMetrics.radiusSm)
                                    .strokeBorder(palette.borderSubtle, lineWidth: 1)
                            )
                    }
                    .frame(maxWidth: .infinity, alignment: .topLeading)

                    if !backTranslationSummary.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                        VStack(alignment: .leading, spacing: 4) {
                            Text(l("commit_gate.preview.backtrans_heading"))
                                .plumeFont(PlumeTypography.timestamp)
                                .fontWeight(.semibold)
                                .foregroundStyle(palette.accentPrimary)
                            Text(backTranslationSummary)
                                .plumeFont(PlumeTypography.caption)
                                .foregroundStyle(palette.inkSecondary)
                                .textSelection(.enabled)
                                .frame(maxWidth: .infinity, alignment: .leading)
                                .padding(10)
                                .background(
                                    PlumeMetrics.roundedShape(PlumeMetrics.radiusSm)
                                        .fill(palette.accentPrimarySoft.opacity(0.45))
                                )
                                .overlay(
                                    PlumeMetrics.roundedShape(PlumeMetrics.radiusSm)
                                        .strokeBorder(palette.accentPrimary.opacity(0.20), lineWidth: 1)
                                )
                        }
                        .frame(maxWidth: .infinity, alignment: .topLeading)
                    }
                }

                if let caveat = caveatFooter {
                    VStack(alignment: .leading, spacing: 6) {
                        Toggle(l("commit_gate.preview.caveat_toggle"), isOn: $includeCaveatFooter)
                            .toggleStyle(.checkbox)
                            .plumeFont(PlumeTypography.caption)
                            .fontWeight(.medium)
                            .foregroundStyle(palette.inkPrimary)

                        if includeCaveatFooter {
                            VStack(alignment: .leading, spacing: 3) {
                                Text(caveat.targetLanguageText)
                                    .plumeFont(PlumeTypography.caption)
                                    .foregroundStyle(palette.inkPrimary)
                                Text("\(l("commit_gate.preview.caveat_backtrans_label")): \(caveat.nativeBackTranslation)")
                                    .plumeFont(PlumeTypography.timestamp)
                                    .foregroundStyle(palette.inkSecondary)
                            }
                            .padding(8)
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .background(
                                PlumeMetrics.roundedShape(PlumeMetrics.radiusSm)
                                    .fill(palette.surfaceSubtle)
                            )
                        }
                    }
                }

                HStack(spacing: PlumeMetrics.space2) {
                    Spacer()
                    Button(
                        selectedFixCount == 0 && includeCaveatFooter
                            ? l("commit_gate.preview.apply_selected_caveat")
                            : lf("commit_gate.preview.apply_selected_fmt", Int64(selectedFixCount))
                    ) {
                        onApplySelected()
                    }
                    .buttonStyle(SettingsActionButtonStyle(variant: .secondary, compact: true))
                    .disabled(selectedFixCount == 0 && !includeCaveatFooter)

                    Button(l("commit_gate.preview.apply_full")) {
                        onApplyFullSafeDraft()
                    }
                    .buttonStyle(SettingsActionButtonStyle(variant: .primary, compact: true))
                    .disabled(fullSafeDraftBody.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                }
            }
        }
    }
}
