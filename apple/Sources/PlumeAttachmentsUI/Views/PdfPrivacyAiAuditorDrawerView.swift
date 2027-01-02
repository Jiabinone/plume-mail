import PlumeAppCore
import PlumeAttachmentsKit
import PlumeModels
import SwiftUI

/// Collapsible 320pt trailing Atelier drawer inside `PdfPrivacyInspectorSheetView` hosting
/// AI Privacy Risk Diagnostics (verdict, risk score, one-click Apply/Undo policy, findings)
/// and Bilingual Hidden-Note & Metadata Translation.
package struct PdfPrivacyAiAuditorDrawerView: View {
    @Bindable package var store: AppStore
    package let report: PdfPrivacyInspectionReport
    package let scrubOptions: PdfScrubOptions
    package let scrubResult: PdfScrubResult?
    @Binding package var activeTab: PdfAiDrawerTab
    @Binding package var targetLanguage: TranslationTargetLanguage
    package let auditReport: PdfAiAuditReport?
    package let bilingualTranslation: PdfAiBilingualTranslation?
    package let isRunningAudit: Bool
    package let isRunningTranslation: Bool
    package let errorMessage: String?
    package let canUndoPolicy: Bool
    package let onRefresh: () -> Void
    package let onRunAudit: () -> Void
    package let onRunTranslation: () -> Void
    package let onApplyPolicy: (PdfAiRecommendedPolicy) -> Void
    package let onUndoPolicy: () -> Void
    package let onCopyBilingualSegment: (PdfAiTranslatedSegment) -> Void
    package let onCopyMarkdown: () -> Void
    package let onOpenClearanceStudio: () -> Void
    package let onClose: () -> Void
    package let onOpenAiSettings: () -> Void

    @Environment(\.plumePalette) private var palette

    private var localeCode: String { store.effectiveLocaleCode }
    private var isDemoActive: Bool { store.isDemoMode || store.launchDemoMode || report.isDemoSample }
    private var isAiLive: Bool { store.settings.ai.enabled }
    private var isBusy: Bool { activeTab == .audit ? isRunningAudit : isRunningTranslation }

    package var body: some View {
        VStack(spacing: 0) {
            topHeaderBar
            Divider().overlay(palette.borderSubtle)
            modeSwitcherBar
            Divider().overlay(palette.borderSubtle)

            if !isDemoActive && !isAiLive {
                aiDisabledBanner
                Divider().overlay(palette.borderSubtle)
            }

            Group {
                switch activeTab {
                case .audit:
                    auditTabContent
                case .bilingual:
                    bilingualTabContent
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)

            Divider().overlay(palette.borderSubtle)
            drawerFooterBar
        }
        .background(palette.canvasList)
    }

    // MARK: - Header & Mode Switcher

    private var topHeaderBar: some View {
        HStack(spacing: 6) {
            Image(systemName: "sparkles")
                .font(.system(size: 11.5, weight: .semibold))
                .foregroundStyle(palette.accentAi)
            Text(l("pdf_ai.drawer.title"))
                .plumeFont(PlumeTypography.caption)
                .fontWeight(.semibold)
                .foregroundStyle(palette.inkPrimary)
                .lineLimit(1)

            Spacer(minLength: 4)

            Picker("", selection: $targetLanguage) {
                ForEach(TranslationTargetLanguage.allCases) { lang in
                    Text(lang.nativeName).tag(lang)
                }
            }
            .labelsHidden()
            .controlSize(.small)
            .frame(width: 88)
            .help(l("pdf_ai.drawer.language_label"))

            PlumeIconButton(
                systemImage: "arrow.clockwise",
                size: 22,
                iconSize: 10,
                helpText: l("pdf_ai.drawer.refresh_help"),
                accessibilityLabelText: l("pdf_ai.drawer.refresh_help"),
                action: onRefresh
            )
            .disabled(isBusy)

            PlumeIconButton(
                systemImage: "xmark",
                size: 22,
                iconSize: 10,
                helpText: l("pdf_ai.drawer.close_help"),
                accessibilityLabelText: l("pdf_ai.drawer.close_help"),
                action: onClose
            )
        }
        .padding(.horizontal, PlumeMetrics.space3)
        .padding(.vertical, 8)
        .background(palette.surfaceCard)
    }

    private var modeSwitcherBar: some View {
        HStack(spacing: 6) {
            HStack(spacing: 2) {
                ForEach(PdfAiDrawerTab.allCases) { tab in
                    let isSelected = activeTab == tab
                    Button { activeTab = tab } label: {
                        HStack(spacing: 4) {
                            Image(systemName: tab.sfSymbolName)
                                .font(.system(size: 10, weight: .semibold))
                            Text(l(tab.l10nKey))
                                .plumeFont(PlumeTypography.timestamp)
                                .fontWeight(isSelected ? .semibold : .medium)
                                .lineLimit(1)
                        }
                        .foregroundStyle(isSelected ? palette.inkPrimary : palette.inkSecondary)
                        .padding(.horizontal, 8)
                        .padding(.vertical, 4.5)
                        .background(
                            PlumeMetrics.roundedShape(PlumeMetrics.radiusXs + 1)
                                .fill(isSelected ? palette.surfaceCardElevated : Color.clear)
                        )
                    }
                    .buttonStyle(.plain)
                }
            }
            .padding(2)
            .background(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm).fill(palette.surfaceSubtle))
            .overlay(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm).strokeBorder(palette.borderSubtle, lineWidth: 1))

            Spacer(minLength: 4)
            activeStatusPill
        }
        .padding(.horizontal, PlumeMetrics.space3)
        .padding(.vertical, 7)
    }

    @ViewBuilder
    private var activeStatusPill: some View {
        if activeTab == .audit, let audit = auditReport {
            if audit.fromCache {
                statusPill(l("pdf_ai.badge.cached"), fg: palette.accentSuccess, bg: palette.accentSuccessSoft)
            } else if audit.isDemo || isDemoActive {
                statusPill(l("pdf_ai.badge.demo"), fg: palette.accentPrimary, bg: palette.accentPrimarySoft)
            } else if audit.isHeuristic {
                statusPill(l("pdf_ai.badge.local"), fg: palette.accentWarning, bg: palette.accentWarningSoft)
            } else {
                statusPill(l("pdf_ai.badge.live"), fg: palette.accentAi, bg: palette.accentAiSoft)
            }
        } else if activeTab == .bilingual, let tr = bilingualTranslation {
            if tr.fromCache {
                statusPill(l("pdf_ai.badge.cached"), fg: palette.accentSuccess, bg: palette.accentSuccessSoft)
            } else if tr.isDemo || isDemoActive {
                statusPill(l("pdf_ai.badge.demo"), fg: palette.accentPrimary, bg: palette.accentPrimarySoft)
            } else {
                statusPill(l("pdf_ai.badge.live"), fg: palette.accentAi, bg: palette.accentAiSoft)
            }
        }
    }

    private var aiDisabledBanner: some View {
        VStack(alignment: .leading, spacing: 5) {
            HStack(alignment: .top, spacing: 6) {
                Image(systemName: "cpu")
                    .font(.system(size: 11, weight: .semibold))
                    .foregroundStyle(palette.accentWarning)
                    .padding(.top, 1)
                Text(l("pdf_ai.ai_disabled.banner"))
                    .plumeFont(PlumeTypography.timestamp)
                    .foregroundStyle(palette.inkPrimary)
                    .fixedSize(horizontal: false, vertical: true)
            }
            Button(l("pdf_ai.ai_disabled.open_settings"), action: onOpenAiSettings)
                .plumeFont(PlumeTypography.timestamp)
                .fontWeight(.semibold)
                .foregroundStyle(palette.accentPrimary)
                .buttonStyle(.plain)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.horizontal, PlumeMetrics.space3)
        .padding(.vertical, 7)
        .background(palette.accentWarningSoft)
    }

    // MARK: - Audit Tab

    @ViewBuilder
    private var auditTabContent: some View {
        if isRunningAudit {
            loadingPane(l("pdf_ai.audit.loading"))
        } else if let errorMessage {
            errorPane(errorMessage, retryAction: onRunAudit)
        } else if let audit = auditReport {
            ScrollView {
                VStack(alignment: .leading, spacing: PlumeMetrics.space3) {
                    scoreAndVerdictCard(audit)
                    executiveSummaryCard(audit)
                    recommendedPolicyCard(audit.recommendedPolicy)
                    findingsSection(audit.findings)
                }
                .padding(PlumeMetrics.space3)
            }
        } else {
            emptyActionPane(
                icon: "shield.lefthalf.filled",
                message: l("pdf_ai.audit.empty"),
                buttonTitle: l("pdf_ai.audit.run_now"),
                action: onRunAudit
            )
        }
    }

    private func scoreAndVerdictCard(_ audit: PdfAiAuditReport) -> some View {
        let (fg, bg) = verdictColors(audit.verdict)
        return VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 6) {
                HStack(spacing: 4) {
                    Image(systemName: audit.verdict.sfSymbolName)
                        .font(.system(size: 10.5, weight: .semibold))
                    Text(l(audit.verdict.l10nKey))
                        .font(.system(size: 10.5, weight: .semibold))
                        .lineLimit(1)
                }
                .foregroundStyle(fg)
                .padding(.horizontal, 8)
                .padding(.vertical, 3)
                .background(Capsule().fill(bg))

                Spacer(minLength: 4)

                Text(lf("pdf_ai.audit.score_value", Int64(audit.riskScore)))
                    .font(.system(size: 13, weight: .bold, design: .monospaced))
                    .foregroundStyle(fg)
                    .monospacedDigit()
            }

            VStack(alignment: .leading, spacing: 3) {
                GeometryReader { proxy in
                    let fraction = CGFloat(max(0, min(100, audit.riskScore))) / 100.0
                    ZStack(alignment: .leading) {
                        Capsule().fill(palette.surfaceSubtle)
                        Capsule()
                            .fill(fg)
                            .frame(width: max(6, proxy.size.width * fraction))
                    }
                }
                .frame(height: 5)

                Text(l("pdf_ai.audit.score_label"))
                    .font(.system(size: 9.5, weight: .medium))
                    .foregroundStyle(palette.inkTertiary)
            }
        }
        .padding(PlumeMetrics.space3)
        .background(PlumeMetrics.roundedShape(PlumeMetrics.radiusMd).fill(palette.surfaceCard))
        .overlay(PlumeMetrics.roundedShape(PlumeMetrics.radiusMd).strokeBorder(palette.borderSubtle, lineWidth: 1))
    }

    private func executiveSummaryCard(_ audit: PdfAiAuditReport) -> some View {
        VStack(alignment: .leading, spacing: 5) {
            Text(l("pdf_ai.audit.summary_heading"))
                .plumeFont(PlumeTypography.sectionHeader)
                .foregroundStyle(palette.inkTertiary)
                .textCase(.uppercase)
            Text(audit.executiveSummary)
                .plumeFont(PlumeTypography.caption)
                .foregroundStyle(palette.inkPrimary)
                .fixedSize(horizontal: false, vertical: true)
                .textSelection(.enabled)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(PlumeMetrics.space3)
        .background(PlumeMetrics.roundedShape(PlumeMetrics.radiusMd).fill(palette.surfaceCard))
        .overlay(PlumeMetrics.roundedShape(PlumeMetrics.radiusMd).strokeBorder(palette.borderSubtle, lineWidth: 1))
    }

    private func recommendedPolicyCard(_ policy: PdfAiRecommendedPolicy) -> some View {
        let alreadyMatches = policy.matches(scrubOptions)
        return VStack(alignment: .leading, spacing: 7) {
            HStack(spacing: 6) {
                Image(systemName: "wand.and.stars")
                    .font(.system(size: 11, weight: .semibold))
                    .foregroundStyle(palette.accentAi)
                Text(l("pdf_ai.audit.policy_heading"))
                    .plumeFont(PlumeTypography.sectionHeader)
                    .foregroundStyle(palette.inkTertiary)
                    .textCase(.uppercase)
                Spacer()
            }

            Text(policy.rationale)
                .plumeFont(PlumeTypography.timestamp)
                .foregroundStyle(palette.inkSecondary)
                .fixedSize(horizontal: false, vertical: true)

            HStack(spacing: 6) {
                Button { onApplyPolicy(policy) } label: {
                    HStack(spacing: 4) {
                        Image(systemName: alreadyMatches ? "checkmark.circle.fill" : "slider.horizontal.3")
                            .font(.system(size: 10.5, weight: .semibold))
                        Text(l(alreadyMatches ? "pdf_ai.audit.policy_applied" : "pdf_ai.audit.apply_policy"))
                            .plumeFont(PlumeTypography.timestamp)
                            .fontWeight(.semibold)
                    }
                    .foregroundStyle(alreadyMatches ? palette.accentSuccess : palette.inkOnAccent)
                    .padding(.horizontal, 10)
                    .padding(.vertical, 5)
                    .background(
                        PlumeMetrics.roundedShape(PlumeMetrics.radiusSm)
                            .fill(alreadyMatches ? palette.accentSuccessSoft : palette.accentAi)
                    )
                }
                .buttonStyle(PlumePressButtonStyle())
                .focusEffectDisabled()
                .disabled(alreadyMatches || report.isEncrypted)

                if canUndoPolicy {
                    Button(action: onUndoPolicy) {
                        Text(l("pdf_ai.audit.undo_policy"))
                            .plumeFont(PlumeTypography.timestamp)
                            .fontWeight(.medium)
                            .foregroundStyle(palette.inkSecondary)
                            .padding(.horizontal, 8)
                            .padding(.vertical, 5)
                            .background(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm).fill(palette.surfaceSubtle))
                            .overlay(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm).strokeBorder(palette.borderSubtle, lineWidth: 1))
                    }
                    .buttonStyle(PlumePressButtonStyle())
                    .focusEffectDisabled()
                }
                Spacer()
            }
        }
        .padding(PlumeMetrics.space3)
        .background(PlumeMetrics.roundedShape(PlumeMetrics.radiusMd).fill(palette.accentAiSoft.opacity(palette.isDark ? 0.35 : 0.55)))
        .overlay(PlumeMetrics.roundedShape(PlumeMetrics.radiusMd).strokeBorder(palette.accentAi.opacity(0.24), lineWidth: 1))
    }

    private func findingsSection(_ findings: [PdfAiExposureFinding]) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(lf("pdf_ai.audit.findings_heading", Int64(findings.count)))
                .plumeFont(PlumeTypography.sectionHeader)
                .foregroundStyle(palette.inkTertiary)
                .textCase(.uppercase)

            if findings.isEmpty {
                HStack(spacing: 6) {
                    Image(systemName: "checkmark.seal.fill").foregroundStyle(palette.accentSuccess)
                    Text(l("pdf_ai.audit.findings_empty"))
                        .plumeFont(PlumeTypography.timestamp)
                        .foregroundStyle(palette.inkSecondary)
                }
                .padding(PlumeMetrics.space3)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm).fill(palette.surfaceCard))
            } else {
                ForEach(findings) { finding in
                    findingCard(finding)
                }
            }
        }
    }

    private func findingCard(_ finding: PdfAiExposureFinding) -> some View {
        let (fg, bg) = severityColors(finding.severity)
        return VStack(alignment: .leading, spacing: 4) {
            HStack(spacing: 5) {
                Image(systemName: finding.category.sfSymbolName)
                    .font(.system(size: 10.5, weight: .semibold))
                    .foregroundStyle(fg)
                Text(finding.sourceRef)
                    .font(.system(size: 10, weight: .semibold, design: .monospaced))
                    .foregroundStyle(palette.inkSecondary)
                    .lineLimit(1)
                if let page = finding.pageIndex {
                    Text(lf("pdf_ai.audit.page_tag", Int64(page + 1)))
                        .font(.system(size: 9.5, weight: .semibold))
                        .foregroundStyle(palette.accentPrimary)
                        .padding(.horizontal, 5)
                        .padding(.vertical, 1)
                        .background(Capsule().fill(palette.accentPrimarySoft))
                }
                Spacer(minLength: 4)
                Circle().fill(fg).frame(width: 7, height: 7)
            }

            Text(finding.title)
                .plumeFont(PlumeTypography.caption)
                .fontWeight(.semibold)
                .foregroundStyle(palette.inkPrimary)
                .fixedSize(horizontal: false, vertical: true)

            Text(finding.explanation)
                .plumeFont(PlumeTypography.timestamp)
                .foregroundStyle(palette.inkSecondary)
                .fixedSize(horizontal: false, vertical: true)

            Text(finding.remediationHint)
                .font(.system(size: 10, weight: .medium))
                .foregroundStyle(fg)
                .padding(.horizontal, 6)
                .padding(.vertical, 2)
                .background(PlumeMetrics.roundedShape(PlumeMetrics.radiusXs).fill(bg.opacity(0.65)))
        }
        .padding(9)
        .background(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm + 1).fill(palette.surfaceCard))
        .overlay(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm + 1).strokeBorder(palette.borderSubtle, lineWidth: 1))
    }

    // MARK: - Bilingual Tab

    @ViewBuilder
    private var bilingualTabContent: some View {
        if isRunningTranslation {
            loadingPane(l("pdf_ai.bilingual.loading"))
        } else if let errorMessage {
            errorPane(errorMessage, retryAction: onRunTranslation)
        } else if let tr = bilingualTranslation {
            ScrollView {
                VStack(alignment: .leading, spacing: PlumeMetrics.space3) {
                    HStack(spacing: 6) {
                        Text(tr.summaryNote)
                            .plumeFont(PlumeTypography.timestamp)
                            .foregroundStyle(palette.inkSecondary)
                            .fixedSize(horizontal: false, vertical: true)
                        Spacer()
                        if tr.glossaryTermCount > 0 {
                            statusPill(
                                lf("pdf_ai.bilingual.glossary_badge", Int64(tr.glossaryTermCount)),
                                fg: palette.accentPrimary,
                                bg: palette.accentPrimarySoft
                            )
                        }
                    }

                    if tr.segments.isEmpty {
                        Text(l("pdf_ai.bilingual.none_found"))
                            .plumeFont(PlumeTypography.caption)
                            .foregroundStyle(palette.inkSecondary)
                            .padding(PlumeMetrics.space3)
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .background(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm).fill(palette.surfaceCard))
                    } else {
                        ForEach(tr.segments) { seg in
                            bilingualSegmentCard(seg, targetLang: tr.targetLanguage)
                        }
                    }
                }
                .padding(PlumeMetrics.space3)
            }
        } else {
            emptyActionPane(
                icon: "character.book.closed",
                message: l("pdf_ai.bilingual.empty"),
                buttonTitle: l("pdf_ai.bilingual.run_now"),
                action: onRunTranslation
            )
        }
    }

    private func bilingualSegmentCard(_ seg: PdfAiTranslatedSegment, targetLang: TranslationTargetLanguage) -> some View {
        let (fg, _) = severityColors(seg.severity)
        return VStack(alignment: .leading, spacing: 6) {
            HStack(spacing: 6) {
                Circle().fill(fg).frame(width: 6.5, height: 6.5)
                Text(seg.label)
                    .font(.system(size: 10.5, weight: .semibold, design: .monospaced))
                    .foregroundStyle(palette.inkPrimary)
                    .lineLimit(1)
                if let page = seg.pageIndex {
                    Text(lf("pdf_ai.audit.page_tag", Int64(page + 1)))
                        .font(.system(size: 9.5, weight: .semibold))
                        .foregroundStyle(palette.accentPrimary)
                        .padding(.horizontal, 5)
                        .padding(.vertical, 1)
                        .background(Capsule().fill(palette.accentPrimarySoft))
                }
                Spacer(minLength: 4)
                PlumeIconButton(
                    systemImage: "doc.on.doc",
                    size: 20,
                    iconSize: 9.5,
                    helpText: l("pdf_ai.bilingual.copy_segment"),
                    accessibilityLabelText: l("pdf_ai.bilingual.copy_segment")
                ) {
                    onCopyBilingualSegment(seg)
                }
            }

            VStack(alignment: .leading, spacing: 2) {
                Text(l("pdf_ai.bilingual.original_label"))
                    .font(.system(size: 9.5, weight: .semibold))
                    .foregroundStyle(palette.inkTertiary)
                Text(seg.originalText)
                    .plumeFont(PlumeTypography.timestamp)
                    .foregroundStyle(palette.inkSecondary)
                    .fixedSize(horizontal: false, vertical: true)
                    .textSelection(.enabled)
            }

            Divider().overlay(palette.borderSubtle)

            VStack(alignment: .leading, spacing: 2) {
                Text(lf("pdf_ai.bilingual.translated_label", targetLang.nativeName))
                    .font(.system(size: 9.5, weight: .semibold))
                    .foregroundStyle(palette.accentAi)
                Text(seg.translatedText)
                    .plumeFont(PlumeTypography.caption)
                    .foregroundStyle(palette.inkPrimary)
                    .fixedSize(horizontal: false, vertical: true)
                    .textSelection(.enabled)
            }
        }
        .padding(9)
        .background(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm + 1).fill(palette.surfaceCard))
        .overlay(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm + 1).strokeBorder(palette.borderSubtle, lineWidth: 1))
    }

    // MARK: - Footer & Helpers

    private var drawerFooterBar: some View {
        HStack(spacing: 6) {
            Button(action: onCopyMarkdown) {
                HStack(spacing: 4) {
                    Image(systemName: "doc.on.doc").font(.system(size: 10.5, weight: .semibold))
                    Text(l("pdf_ai.footer.copy_markdown"))
                        .plumeFont(PlumeTypography.timestamp)
                        .fontWeight(.medium)
                        .lineLimit(1)
                }
                .foregroundStyle(palette.inkPrimary)
                .padding(.horizontal, 9)
                .padding(.vertical, 6)
                .background(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm).fill(palette.surfaceSubtle))
                .overlay(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm).strokeBorder(palette.borderSubtle, lineWidth: 1))
            }
            .buttonStyle(PlumePressButtonStyle())
            .focusEffectDisabled()
            .disabled(auditReport == nil && bilingualTranslation == nil)

            Spacer(minLength: 4)

            Button(action: onOpenClearanceStudio) {
                HStack(spacing: 4) {
                    Image(systemName: "envelope.badge.shield.half.filled").font(.system(size: 10.5, weight: .semibold))
                    Text(l("pdf_ai.footer.clearance_studio"))
                        .plumeFont(PlumeTypography.timestamp)
                        .fontWeight(.semibold)
                        .lineLimit(1)
                }
                .foregroundStyle(palette.inkOnAccent)
                .padding(.horizontal, 10)
                .padding(.vertical, 6)
                .background(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm).fill(palette.accentAi))
            }
            .buttonStyle(PlumePressButtonStyle())
            .focusEffectDisabled()
        }
        .padding(.horizontal, PlumeMetrics.space3)
        .padding(.vertical, 8)
        .background(palette.surfaceCard)
    }

    private func loadingPane(_ message: String) -> some View {
        VStack(spacing: PlumeMetrics.space3) {
            Spacer()
            ProgressView().controlSize(.regular)
            Text(message).plumeFont(PlumeTypography.caption).foregroundStyle(palette.inkSecondary)
                .multilineTextAlignment(.center)
            Spacer()
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .padding(PlumeMetrics.space4)
    }

    private func errorPane(_ message: String, retryAction: @escaping () -> Void) -> some View {
        VStack(spacing: PlumeMetrics.space3) {
            Spacer()
            Image(systemName: "exclamationmark.triangle.fill").font(.system(size: 22)).foregroundStyle(palette.accentDanger)
            Text(message).plumeFont(PlumeTypography.timestamp).foregroundStyle(palette.inkSecondary)
                .multilineTextAlignment(.center)
            Button(l("pdf_ai.audit.retry"), action: retryAction)
                .buttonStyle(SettingsActionButtonStyle(variant: .primary, compact: true))
            Spacer()
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .padding(PlumeMetrics.space4)
    }

    private func emptyActionPane(icon: String, message: String, buttonTitle: String, action: @escaping () -> Void) -> some View {
        VStack(spacing: PlumeMetrics.space3) {
            Spacer()
            Image(systemName: icon).font(.system(size: 24)).foregroundStyle(palette.accentAi)
            Text(message).plumeFont(PlumeTypography.timestamp).foregroundStyle(palette.inkSecondary)
                .multilineTextAlignment(.center)
            Button(buttonTitle, action: action)
                .buttonStyle(SettingsActionButtonStyle(variant: .primary, compact: true))
            Spacer()
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .padding(PlumeMetrics.space4)
    }

    private func statusPill(_ text: String, fg: Color, bg: Color) -> some View {
        Text(text)
            .font(.system(size: 9.5, weight: .semibold))
            .foregroundStyle(fg)
            .padding(.horizontal, 7)
            .padding(.vertical, 2)
            .background(Capsule().fill(bg))
            .lineLimit(1)
    }

    private func verdictColors(_ verdict: PdfAiClearanceVerdict) -> (Color, Color) {
        switch verdict {
        case .safeToShare: (palette.accentSuccess, palette.accentSuccessSoft)
        case .scrubRecommended: (palette.accentWarning, palette.accentWarningSoft)
        case .doNotShareUnscrubbed: (palette.accentDanger, palette.accentDangerSoft)
        }
    }

    private func severityColors(_ severity: PdfRiskSeverity) -> (Color, Color) {
        switch severity {
        case .clean: (palette.accentSuccess, palette.accentSuccessSoft)
        case .low: (palette.accentPrimary, palette.accentPrimarySoft)
        case .medium: (palette.accentWarning, palette.accentWarningSoft)
        case .high: (palette.accentDanger, palette.accentDangerSoft)
        }
    }

    private func l(_ key: String) -> String { PdfPrivacyAiL10n.string(key, localeCode: localeCode) }
    private func lf(_ key: String, _ args: CVarArg...) -> String {
        String(format: PdfPrivacyAiL10n.string(key, localeCode: localeCode), locale: Locale(identifier: localeCode), arguments: args)
    }
}
