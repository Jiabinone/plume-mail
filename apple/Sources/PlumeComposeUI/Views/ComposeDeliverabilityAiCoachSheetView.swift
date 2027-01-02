import AppKit
import PlumeAppCore
import PlumeClient
import PlumeComposeKit
import PlumeModels
import SwiftUI

/// `820×600` Plume Atelier sheet providing AI bilingual spam-trigger diagnosis,
/// 3 spam-safe rewrite variants with deterministic Before → After radar scores,
/// factual preservation guard, mother-tongue back-translation, and 1-click Apply/Undo.
package struct ComposeDeliverabilityAiCoachSheetView: View {
    @Bindable private var store: AppStore
    private let canUndoRewrite: Bool
    private let onApplyRewrite: (String, String) -> Void
    private let onUndoRewrite: () -> Void
    private let onLoadDemoSample: (() -> Void)?

    @Environment(\.dismiss) private var dismiss
    @Environment(\.openSettings) private var openSettings
    @Environment(\.plumePalette) private var palette
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    @State private var activeSubject: String
    @State private var activeEditableBody: String
    @State private var activeOriginalReport: ComposeDeliverabilityReport
    @State private var targetLanguage: DeliverabilityTargetLanguageOption = .auto
    @State private var selectedStyle: DeliverabilityRewriteStyle = .warmHuman
    @State private var coachReport: DeliverabilityCoachReport? = nil
    @State private var editedSubject: String = ""
    @State private var editedBody: String = ""
    @State private var isLoading: Bool = false
    @State private var isFromCache: Bool = false
    @State private var isBackTranslating: Bool = false
    @State private var findingsExpanded: Bool = true
    @State private var backTranslationExpanded: Bool = true
    @State private var errorMessage: String? = nil
    @State private var showCopiedFeedback: Bool = false
    @State private var shortLinkReplacementInput: String = ""
    @State private var replacedShortLinks: [String: String] = [:]

    package init(
        store: AppStore, subject: String, editableBody: String,
        originalReport: ComposeDeliverabilityReport, canUndoRewrite: Bool,
        onApplyRewrite: @escaping (String, String) -> Void, onUndoRewrite: @escaping () -> Void,
        onLoadDemoSample: (() -> Void)? = nil
    ) {
        self.store = store; self.canUndoRewrite = canUndoRewrite
        self.onApplyRewrite = onApplyRewrite; self.onUndoRewrite = onUndoRewrite
        self.onLoadDemoSample = onLoadDemoSample
        _activeSubject = State(initialValue: subject)
        _activeEditableBody = State(initialValue: editableBody)
        _activeOriginalReport = State(initialValue: originalReport)
    }

    private var locale: String { store.effectiveLocaleCode }
    private var isAiEnabled: Bool { store.settings.ai.enabled }
    private var isDemoActive: Bool { store.isDemoMode || store.launchDemoMode || CommandLine.arguments.contains("--demo") }
    private var isLocalEndpoint: Bool { store.settings.ai.isLocalEndpoint }
    private var endpointHost: String { store.settings.ai.endpointDisplayHost }
    private var isCloudBlockedByPrivacy: Bool { store.composeTranslateLocalOnly && isAiEnabled && !isLocalEndpoint }
    private var canRunAiOrDemo: Bool { (isAiEnabled && !isCloudBlockedByPrivacy) || (isDemoActive && !isCloudBlockedByPrivacy) }
    private var hasDraftContent: Bool {
        !activeSubject.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
            || !activeEditableBody.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
    }
    private var selectedVariant: DeliverabilityRewriteVariant? {
        coachReport?.variants.first(where: { $0.style == selectedStyle }) ?? coachReport?.variants.first
    }
    private var livePostReport: ComposeDeliverabilityReport {
        ComposeDeliverabilityEngine.analyze(subject: editedSubject, body: editedBody)
    }
    private var liveScoreDelta: Int { livePostReport.score - activeOriginalReport.score }
    private var activeShortLinks: [String] {
        ComposeDeliverabilityAiEngine.detectedShortLinks(in: "\(editedSubject)\n\(editedBody)")
    }
    private var liveFactChecks: [DeliverabilityFactCheckItem] {
        ComposeDeliverabilityAiEngine.verifyFactPreservation(
            originalSubject: activeSubject, originalBody: activeEditableBody,
            rewrittenSubject: editedSubject, rewrittenBody: editedBody,
            replacedShortLinks: replacedShortLinks
        )
    }

    private func l(_ key: String) -> String { ComposeDeliverabilityAiL10n.string(key, localeCode: locale) }
    private func lf(_ key: String, _ args: CVarArg...) -> String {
        ComposeDeliverabilityAiL10n.formatArgs(key, localeCode: locale, arguments: args)
    }

    package var body: some View {
        VStack(spacing: 0) {
            headerBar
            Divider().overlay(palette.borderSubtle)

            ScrollView(.vertical, showsIndicators: true) {
                VStack(alignment: .leading, spacing: PlumeMetrics.space3) {
                    if isCloudBlockedByPrivacy {
                        bannerCard(
                            icon: "lock.shield", tint: palette.accentWarning, softBg: palette.accentWarningSoft,
                            title: l("deliverability_ai.privacy.blocked_title"),
                            subtitle: l("deliverability_ai.privacy.blocked_subtitle")
                        )
                    } else if !isAiEnabled && !isDemoActive {
                        bannerCard(
                            icon: "sparkles.rectangle.stack", tint: palette.accentWarning, softBg: palette.accentWarningSoft,
                            title: l("deliverability_ai.disabled.title"),
                            subtitle: l("deliverability_ai.disabled.subtitle")
                        )
                    }
                    if let errorMessage, !errorMessage.isEmpty { errorBanner(errorMessage) }

                    if !hasDraftContent {
                        emptyDraftCard
                    } else if isLoading && coachReport == nil {
                        loadingCard
                    } else if let report = coachReport {
                        diagnosisStrip(report)
                        variantSelectorRow(report)
                        if let variant = selectedVariant { previewWorkspace(variant) }
                    }
                }
                .padding(PlumeMetrics.space4)
            }
            .background(palette.canvasDetail)

            SettingsFooterBar { footerContent }
        }
        .frame(width: 820, height: 600)
        .background(palette.canvasDetail)
        .task { await loadCoachReport(forceRefresh: false) }
        .onChange(of: targetLanguage) { _, _ in Task { await loadCoachReport(forceRefresh: false) } }
    }

    // MARK: - Header Bar

    private var headerBar: some View {
        HStack(spacing: PlumeMetrics.space2 + 2) {
            ZStack {
                PlumeMetrics.roundedShape(PlumeMetrics.radiusSm + 1).fill(palette.accentAiSoft)
                PlumeMetrics.roundedShape(PlumeMetrics.radiusSm + 1)
                    .strokeBorder(palette.accentAi.opacity(palette.isDark ? 0.36 : 0.24), lineWidth: 1)
                Image(systemName: "shield.lefthalf.filled").font(.system(size: 13.5, weight: .semibold)).foregroundStyle(palette.accentAi)
            }
            .frame(width: 30, height: 30)

            VStack(alignment: .leading, spacing: 2) {
                HStack(spacing: 6) {
                    Text(l("deliverability_ai.sheet.title")).plumeFont(PlumeTypography.cardTitle).foregroundStyle(palette.inkPrimary).lineLimit(1)
                    if hasDraftContent {
                        statusBadge(lf("deliverability_ai.sheet.original_score", Int64(activeOriginalReport.score)),
                                    fg: gradeColor(activeOriginalReport.grade), bg: gradeSoftBg(activeOriginalReport.grade))
                    }
                }
                Text(l("deliverability_ai.sheet.subtitle")).plumeFont(PlumeTypography.caption).foregroundStyle(palette.inkSecondary).lineLimit(1)
            }

            Spacer(minLength: PlumeMetrics.space2)

            Picker("", selection: $targetLanguage) {
                ForEach(DeliverabilityTargetLanguageOption.allCases) { opt in
                    Text(opt.displayName(localeCode: locale)).tag(opt)
                }
            }
            .labelsHidden().frame(width: 155).help(l("deliverability_ai.sheet.target_lang"))

            sourceBadge

            Button {
                Task { await loadCoachReport(forceRefresh: true) }
            } label: {
                HStack(spacing: 4) {
                    if isLoading { ProgressView().controlSize(.mini) }
                    else { Image(systemName: "sparkles").font(.system(size: 10.5, weight: .semibold)) }
                    Text(isLoading ? l("deliverability_ai.sheet.analyzing")
                         : (coachReport == nil ? l("deliverability_ai.sheet.analyze_button") : l("deliverability_ai.sheet.regenerate_button")))
                }
            }
            .buttonStyle(SettingsActionButtonStyle(variant: .primary, compact: true))
            .disabled(isLoading || !hasDraftContent)

            Button(l("deliverability_ai.sheet.done")) { dismiss() }
                .buttonStyle(SettingsActionButtonStyle(variant: .secondary, compact: true)).focusEffectDisabled()
        }
        .padding(.horizontal, PlumeMetrics.space4).padding(.vertical, PlumeMetrics.space3).background(palette.canvasList)
    }

    @ViewBuilder
    private var sourceBadge: some View {
        HStack(spacing: 4) {
            if isFromCache {
                statusBadge(l("deliverability_ai.badge.cached"), fg: palette.accentPrimary, bg: palette.accentPrimarySoft)
            }
            if isAiEnabled && !isCloudBlockedByPrivacy {
                let text = isLocalEndpoint ? lf("deliverability_ai.badge.local_ai", endpointHost) : lf("deliverability_ai.badge.cloud_ai", endpointHost)
                statusBadge(text, fg: isLocalEndpoint ? palette.accentSuccess : palette.accentPrimary,
                            bg: isLocalEndpoint ? palette.accentSuccessSoft : palette.accentPrimarySoft)
            } else if isDemoActive && !isCloudBlockedByPrivacy {
                statusBadge(l("deliverability_ai.badge.demo"), fg: palette.accentAi, bg: palette.accentAiSoft)
            } else {
                statusBadge(l("deliverability_ai.badge.heuristic"), fg: palette.accentWarning, bg: palette.accentWarningSoft)
            }
        }
    }

    // MARK: - Top Diagnosis Strip

    private func diagnosisStrip(_ report: DeliverabilityCoachReport) -> some View {
        let shape = PlumeMetrics.roundedShape(PlumeMetrics.radiusMd)
        let findingsLabel = report.findings.isEmpty ? l("deliverability_ai.diagnosis.zero_findings")
            : lf("deliverability_ai.diagnosis.findings_count", Int64(report.findings.count))
        let detectedLabel = DeliverabilityTargetLanguageOption(rawValue: report.detectedDraftLanguage)?
            .displayName(localeCode: locale) ?? report.detectedDraftLanguage

        return VStack(alignment: .leading, spacing: PlumeMetrics.space2) {
            HStack(spacing: PlumeMetrics.space2) {
                Button {
                    PlumeMotion.perform(PlumeMotion.snappy, reduceMotion: reduceMotion) { findingsExpanded.toggle() }
                } label: {
                    HStack(spacing: 6) {
                        Image(systemName: findingsExpanded ? "chevron.down" : "chevron.right")
                            .font(.system(size: 10, weight: .semibold)).foregroundStyle(palette.inkTertiary)
                        Image(systemName: "waveform.path.ecg").font(.system(size: 11.5, weight: .semibold)).foregroundStyle(palette.accentAi)
                        Text(l("deliverability_ai.diagnosis.title")).plumeFont(PlumeTypography.cardTitle).foregroundStyle(palette.inkPrimary)
                    }
                }
                .buttonStyle(.plain)

                statusBadge(lf("deliverability_ai.diagnosis.detected_lang", detectedLabel), fg: palette.inkSecondary, bg: palette.surfaceSubtle)
                statusBadge(findingsLabel, fg: report.findings.isEmpty ? palette.accentSuccess : palette.accentWarning,
                            bg: report.findings.isEmpty ? palette.accentSuccessSoft : palette.accentWarningSoft)
                Spacer(minLength: 0)
            }

            Text(report.overallDiagnosis).plumeFont(PlumeTypography.callout).foregroundStyle(palette.inkPrimary)
                .fixedSize(horizontal: false, vertical: true)

            if findingsExpanded && !report.findings.isEmpty {
                VStack(alignment: .leading, spacing: 6) {
                    ForEach(report.findings) { finding in findingRow(finding) }
                }
            }
        }
        .padding(PlumeMetrics.space3).background(shape.fill(palette.surfaceCard))
        .overlay(shape.strokeBorder(palette.borderSubtle, lineWidth: 1))
    }

    private func findingRow(_ finding: DeliverabilityAiFinding) -> some View {
        let shape = PlumeMetrics.roundedShape(PlumeMetrics.radiusSm)
        let accent: Color = switch finding.severity {
        case .critical: palette.accentDanger; case .warning: palette.accentWarning; case .info: palette.accentPrimary
        }
        let softBg: Color = switch finding.severity {
        case .critical: palette.accentDangerSoft; case .warning: palette.accentWarningSoft; case .info: palette.accentPrimarySoft
        }

        return HStack(alignment: .top, spacing: 8) {
            Circle().fill(accent).frame(width: 6, height: 6).padding(.top, 5)
            VStack(alignment: .leading, spacing: 3) {
                HStack(spacing: 6) {
                    Text(finding.riskySnippet).font(.system(size: 11, weight: .semibold, design: .monospaced))
                        .foregroundStyle(palette.inkPrimary).padding(.horizontal, 6).padding(.vertical, 1.5)
                        .background(PlumeMetrics.roundedShape(4).fill(palette.surfaceCardElevated)).lineLimit(1)
                    Text(finding.bilingualExplanation).plumeFont(PlumeTypography.caption).foregroundStyle(palette.inkPrimary)
                        .fixedSize(horizontal: false, vertical: true)
                }
                Text(lf("deliverability_ai.diagnosis.tip_prefix", finding.remediationTip))
                    .plumeFont(PlumeTypography.timestamp).foregroundStyle(palette.inkSecondary).fixedSize(horizontal: false, vertical: true)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading).padding(.horizontal, 9).padding(.vertical, 7)
        .background(shape.fill(softBg.opacity(palette.isDark ? 0.42 : 0.65)))
        .overlay(shape.strokeBorder(accent.opacity(0.24), lineWidth: 1))
    }

    // MARK: - 3-Style Variant Selector

    private func variantSelectorRow(_ report: DeliverabilityCoachReport) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(l("deliverability_ai.variants.section_title")).plumeFont(PlumeTypography.timestamp)
                .fontWeight(.semibold).foregroundStyle(palette.inkSecondary)
            HStack(spacing: PlumeMetrics.space2) {
                ForEach(report.variants) { variant in variantCardButton(variant) }
            }
        }
    }

    private func variantCardButton(_ variant: DeliverabilityRewriteVariant) -> some View {
        let isSelected = selectedStyle == variant.style
        let displayedReport = isSelected ? livePostReport : variant.postRewriteReport
        let displayedDelta = isSelected ? liveScoreDelta : variant.scoreDelta
        let shape = PlumeMetrics.roundedShape(PlumeMetrics.radiusSm + 1)
        let deltaLabel = lf("deliverability_ai.variants.delta_fmt",
                            Int64(activeOriginalReport.score), Int64(displayedReport.score),
                            displayedDelta >= 0 ? "+" : "", Int64(displayedDelta))
        let signalsText = displayedReport.signals.isEmpty
            ? l("deliverability_ai.variants.zero_signals")
            : lf("deliverability_ai.variants.remaining_signals", Int64(displayedReport.signals.count))

        return Button { selectVariant(variant) } label: {
            VStack(alignment: .leading, spacing: 5) {
                HStack(spacing: 5) {
                    Image(systemName: variant.style.systemImage).font(.system(size: 11, weight: .semibold))
                        .foregroundStyle(isSelected ? palette.accentAi : palette.inkSecondary)
                    Text(variant.style.localizedTitle(localeCode: locale)).plumeFont(PlumeTypography.caption)
                        .fontWeight(.semibold).foregroundStyle(palette.inkPrimary).lineLimit(1)
                    Spacer(minLength: 2)
                }
                HStack(spacing: 5) {
                    Text(deltaLabel).font(.system(size: 10.5, weight: .bold, design: .monospaced))
                        .foregroundStyle(gradeColor(displayedReport.grade)).padding(.horizontal, 6).padding(.vertical, 2)
                        .background(Capsule().fill(gradeSoftBg(displayedReport.grade))).lineLimit(1)
                    Text(signalsText).plumeFont(PlumeTypography.timestamp)
                        .foregroundStyle(displayedReport.signals.isEmpty ? palette.accentSuccess : palette.inkTertiary).lineLimit(1)
                }
            }
            .padding(.horizontal, 10).padding(.vertical, 8).frame(maxWidth: .infinity, alignment: .leading)
            .background(shape.fill(isSelected ? palette.accentAiSoft : palette.surfaceCard))
            .overlay(shape.strokeBorder(isSelected ? palette.accentAi.opacity(0.55) : palette.borderSubtle, lineWidth: isSelected ? 1.25 : 1))
            .contentShape(shape)
        }
        .buttonStyle(PlumePressButtonStyle(pressedScale: 0.98)).focusEffectDisabled()
    }

    // MARK: - Main Preview Workspace

    private func previewWorkspace(_ variant: DeliverabilityRewriteVariant) -> some View {
        let cardShape = PlumeMetrics.roundedShape(PlumeMetrics.radiusMd)
        let inputShape = PlumeMetrics.roundedShape(PlumeMetrics.radiusSm)

        return VStack(alignment: .leading, spacing: PlumeMetrics.space2 + 2) {
            Text(lf("deliverability_ai.preview.rationale_prefix", variant.rationale))
                .plumeFont(PlumeTypography.caption).foregroundStyle(palette.inkSecondary).fixedSize(horizontal: false, vertical: true)

            VStack(alignment: .leading, spacing: 6) {
                Text(l("deliverability_ai.preview.subject_label")).plumeFont(PlumeTypography.timestamp)
                    .fontWeight(.semibold).foregroundStyle(palette.inkSecondary)
                TextField("", text: $editedSubject).textFieldStyle(.plain).plumeFont(PlumeTypography.callout)
                    .fontWeight(.medium).foregroundStyle(palette.inkPrimary).padding(.horizontal, 9).padding(.vertical, 6)
                    .background(inputShape.fill(palette.surfaceSubtle)).overlay(inputShape.strokeBorder(palette.borderSubtle, lineWidth: 1))

                Text(l("deliverability_ai.preview.body_label")).plumeFont(PlumeTypography.timestamp)
                    .fontWeight(.semibold).foregroundStyle(palette.inkSecondary).padding(.top, 2)
                TextEditor(text: $editedBody).font(PlumeTypography.callout.font).scrollContentBackground(.hidden)
                    .foregroundStyle(palette.inkPrimary).padding(6).frame(minHeight: 138, maxHeight: 175)
                    .background(inputShape.fill(palette.surfaceSubtle)).overlay(inputShape.strokeBorder(palette.borderSubtle, lineWidth: 1))
            }
            .padding(PlumeMetrics.space3).background(cardShape.fill(palette.surfaceCard))
            .overlay(cardShape.strokeBorder(palette.borderSubtle, lineWidth: 1))

            if let firstShortLink = activeShortLinks.first {
                shortLinkRemediationBar(firstShortLink)
            }
            factPreservationCard
            backTranslationPanel(variant)
        }
    }

    private func shortLinkRemediationBar(_ shortLink: String) -> some View {
        let shape = PlumeMetrics.roundedShape(PlumeMetrics.radiusMd)
        let inputShape = PlumeMetrics.roundedShape(PlumeMetrics.radiusSm)
        let canonical = ComposeDeliverabilityAiEngine.normalizeCanonicalReplacementURL(shortLinkReplacementInput)

        return VStack(alignment: .leading, spacing: 6) {
            HStack(spacing: 6) {
                Image(systemName: "link.badge.plus").font(.system(size: 11.5, weight: .semibold)).foregroundStyle(palette.accentWarning)
                Text(l("deliverability_ai.shortlink.title")).plumeFont(PlumeTypography.caption).fontWeight(.semibold).foregroundStyle(palette.inkPrimary)
                Text(shortLink).font(.system(size: 10.5, weight: .medium, design: .monospaced))
                    .foregroundStyle(palette.accentWarning).padding(.horizontal, 6).padding(.vertical, 1.5)
                    .background(PlumeMetrics.roundedShape(4).fill(palette.surfaceCardElevated)).lineLimit(1)
                Spacer(minLength: 0)
            }
            Text(l("deliverability_ai.shortlink.subtitle")).plumeFont(PlumeTypography.timestamp).foregroundStyle(palette.inkSecondary)
            HStack(spacing: 6) {
                TextField(l("deliverability_ai.shortlink.placeholder"), text: $shortLinkReplacementInput)
                    .textFieldStyle(.plain).font(.system(size: 11.5, design: .monospaced)).foregroundStyle(palette.inkPrimary)
                    .padding(.horizontal, 8).padding(.vertical, 5)
                    .background(inputShape.fill(palette.surfaceCard)).overlay(inputShape.strokeBorder(palette.borderSubtle, lineWidth: 1))
                    .onSubmit { if let canonical { applyShortLinkReplacement(shortLink, canonical: canonical) } }
                Button(l("deliverability_ai.shortlink.apply")) {
                    if let canonical { applyShortLinkReplacement(shortLink, canonical: canonical) }
                }
                .buttonStyle(SettingsActionButtonStyle(variant: .primary, compact: true))
                .disabled(canonical == nil)
            }
        }
        .padding(PlumeMetrics.space3).background(shape.fill(palette.accentWarningSoft.opacity(palette.isDark ? 0.36 : 0.6)))
        .overlay(shape.strokeBorder(palette.accentWarning.opacity(0.32), lineWidth: 1))
    }

    private func applyShortLinkReplacement(_ shortLink: String, canonical: String) {
        editedSubject = ComposeDeliverabilityAiEngine.replacingShortLink(shortLink, with: canonical, in: editedSubject)
        editedBody = ComposeDeliverabilityAiEngine.replacingShortLink(shortLink, with: canonical, in: editedBody)
        replacedShortLinks[shortLink] = canonical
        shortLinkReplacementInput = ""
        if var report = coachReport, let idx = report.variants.firstIndex(where: { $0.style == selectedStyle }) {
            let postReport = ComposeDeliverabilityEngine.analyze(subject: editedSubject, body: editedBody)
            report.variants[idx].subject = editedSubject
            report.variants[idx].body = editedBody
            report.variants[idx].postRewriteReport = postReport
            report.variants[idx].scoreDelta = postReport.score - activeOriginalReport.score
            report.variants[idx].factChecks = ComposeDeliverabilityAiEngine.verifyFactPreservation(
                originalSubject: activeSubject, originalBody: activeEditableBody,
                rewrittenSubject: editedSubject, rewrittenBody: editedBody, replacedShortLinks: replacedShortLinks
            )
            coachReport = report
        }
    }

    private var factPreservationCard: some View {
        let shape = PlumeMetrics.roundedShape(PlumeMetrics.radiusMd)
        let checks = liveFactChecks
        let preservedCount = checks.filter(\.preserved).count
        let missingTokens = checks.filter { !$0.preserved }.map(\.token)

        return VStack(alignment: .leading, spacing: 6) {
            HStack(spacing: PlumeMetrics.space2) {
                Label(l("deliverability_ai.facts.title"), systemImage: "checkmark.shield")
                    .plumeFont(PlumeTypography.caption).fontWeight(.semibold).foregroundStyle(palette.inkPrimary)
                if checks.isEmpty {
                    statusBadge(l("deliverability_ai.facts.none"), fg: palette.inkSecondary, bg: palette.surfaceSubtle)
                } else if missingTokens.isEmpty {
                    statusBadge(lf("deliverability_ai.facts.all_pass", Int64(preservedCount), Int64(checks.count)),
                                fg: palette.accentSuccess, bg: palette.accentSuccessSoft)
                } else {
                    statusBadge(lf("deliverability_ai.facts.missing_warn", Int64(missingTokens.count),
                                   missingTokens.prefix(3).joined(separator: ", ")),
                                fg: palette.accentWarning, bg: palette.accentWarningSoft)
                }
                Spacer(minLength: 0)
            }

            if !checks.isEmpty {
                PlumeFlowLayout(horizontalSpacing: 5, verticalSpacing: 5) {
                    ForEach(checks) { item in
                        let chipShape = PlumeMetrics.roundedShape(PlumeMetrics.radiusXs + 1)
                        let fg = item.preserved ? palette.accentSuccess : palette.accentWarning
                        let bg = item.preserved ? palette.accentSuccessSoft : palette.accentWarningSoft
                        HStack(spacing: 4) {
                            Image(systemName: item.preserved ? "checkmark.circle.fill" : "exclamationmark.triangle.fill")
                                .font(.system(size: 10, weight: .semibold)).foregroundStyle(fg)
                            Image(systemName: item.kind.systemImage).font(.system(size: 9.5, weight: .medium)).foregroundStyle(palette.inkSecondary)
                            Text(item.token).font(.system(size: 10.5, weight: .medium, design: .monospaced))
                                .foregroundStyle(palette.inkPrimary).lineLimit(1)
                        }
                        .padding(.horizontal, 6.5).padding(.vertical, 3)
                        .background(chipShape.fill(bg.opacity(palette.isDark ? 0.45 : 0.72)))
                        .overlay(chipShape.strokeBorder(fg.opacity(0.28), lineWidth: 0.75))
                    }
                }
            }
        }
        .padding(PlumeMetrics.space3).background(shape.fill(palette.surfaceCard))
        .overlay(shape.strokeBorder(palette.borderSubtle, lineWidth: 1))
    }

    private func backTranslationPanel(_ variant: DeliverabilityRewriteVariant) -> some View {
        let shape = PlumeMetrics.roundedShape(PlumeMetrics.radiusMd)
        let uiLang = TranslationTargetLanguage.from(code: locale)
        let variantLang = TranslationTargetLanguage.from(code: variant.targetLanguageCode)

        return VStack(alignment: .leading, spacing: 7) {
            HStack(spacing: PlumeMetrics.space2) {
                Button {
                    PlumeMotion.perform(PlumeMotion.snappy, reduceMotion: reduceMotion) { backTranslationExpanded.toggle() }
                } label: {
                    HStack(spacing: 6) {
                        Image(systemName: backTranslationExpanded ? "chevron.down" : "chevron.right")
                            .font(.system(size: 10, weight: .semibold)).foregroundStyle(palette.inkTertiary)
                        Image(systemName: "arrow.triangle.2.circlepath").font(.system(size: 11.5, weight: .semibold)).foregroundStyle(palette.accentAi)
                        Text(l("deliverability_ai.back_translation.title")).plumeFont(PlumeTypography.caption)
                            .fontWeight(.semibold).foregroundStyle(palette.inkPrimary)
                    }
                }
                .buttonStyle(.plain)

                Spacer(minLength: 0)

                Button {
                    Task { await refreshBackTranslation(for: variant) }
                } label: {
                    HStack(spacing: 4) {
                        if isBackTranslating { ProgressView().controlSize(.mini) }
                        Text(isBackTranslating ? l("deliverability_ai.back_translation.refreshing")
                             : l("deliverability_ai.back_translation.refresh"))
                    }
                }
                .buttonStyle(SettingsActionButtonStyle(variant: .secondary, compact: true))
                .disabled(isBackTranslating || !canRunAiOrDemo)
            }

            if backTranslationExpanded {
                if let backBody = variant.backTranslationBody, !backBody.isEmpty {
                    if let backSubject = variant.backTranslationSubject, !backSubject.isEmpty {
                        Text(backSubject).plumeFont(PlumeTypography.caption).fontWeight(.semibold)
                            .foregroundStyle(palette.inkPrimary).textSelection(.enabled)
                    }
                    Text(backBody).plumeFont(PlumeTypography.caption).foregroundStyle(palette.inkSecondary)
                        .textSelection(.enabled).fixedSize(horizontal: false, vertical: true)
                } else if uiLang == variantLang {
                    Text(lf("deliverability_ai.back_translation.same_lang_note", uiLang.nativeName))
                        .plumeFont(PlumeTypography.timestamp).foregroundStyle(palette.inkTertiary)
                } else {
                    Text(l("deliverability_ai.back_translation.empty"))
                        .plumeFont(PlumeTypography.timestamp).foregroundStyle(palette.inkTertiary)
                }
            }
        }
        .padding(PlumeMetrics.space3).background(shape.fill(palette.surfaceSubtle.opacity(0.68)))
        .overlay(shape.strokeBorder(palette.borderSubtle, lineWidth: 1))
    }

    // MARK: - Banners, Empty State & Footer

    private func bannerCard(icon: String, tint: Color, softBg: Color, title: String, subtitle: String) -> some View {
        let shape = PlumeMetrics.roundedShape(PlumeMetrics.radiusMd)
        return HStack(spacing: PlumeMetrics.space3) {
            Image(systemName: icon).font(.system(size: 16, weight: .semibold)).foregroundStyle(tint)
            VStack(alignment: .leading, spacing: 2) {
                Text(title).plumeFont(PlumeTypography.callout).fontWeight(.semibold).foregroundStyle(palette.inkPrimary)
                Text(subtitle).plumeFont(PlumeTypography.caption).foregroundStyle(palette.inkSecondary).fixedSize(horizontal: false, vertical: true)
            }
            Spacer(minLength: PlumeMetrics.space2)
            Button(l("deliverability_ai.disabled.open_settings")) {
                store.selectedSettingsTab = .ai; dismiss(); openSettings()
            }
            .buttonStyle(SettingsActionButtonStyle(variant: .primary, compact: true))
        }
        .padding(PlumeMetrics.space3).background(shape.fill(softBg.opacity(0.65)))
        .overlay(shape.strokeBorder(tint.opacity(0.32), lineWidth: 1))
    }

    private var emptyDraftCard: some View {
        let shape = PlumeMetrics.roundedShape(PlumeMetrics.radiusMd)
        return VStack(spacing: PlumeMetrics.space2) {
            Image(systemName: "envelope.badge.shield.half.filled").font(.system(size: 24, weight: .medium)).foregroundStyle(palette.inkTertiary)
            Text(l("deliverability_ai.empty.title")).plumeFont(PlumeTypography.cardTitle).foregroundStyle(palette.inkPrimary)
            Text(l("deliverability_ai.empty.subtitle")).plumeFont(PlumeTypography.caption).foregroundStyle(palette.inkSecondary)
                .multilineTextAlignment(.center)
            if isDemoActive, let onLoadDemoSample {
                Button(l("deliverability_ai.empty.load_demo")) {
                    onLoadDemoSample(); syncDraftFromStoreAfterDemoLoad()
                }
                .buttonStyle(SettingsActionButtonStyle(variant: .primary, compact: true)).padding(.top, 4)
            }
        }
        .frame(maxWidth: .infinity).padding(PlumeMetrics.space6).background(shape.fill(palette.surfaceCard))
        .overlay(shape.strokeBorder(palette.borderSubtle, lineWidth: 1))
    }

    private var loadingCard: some View {
        HStack(spacing: 8) {
            ProgressView().controlSize(.small)
            Text(l("deliverability_ai.loading")).plumeFont(PlumeTypography.callout).foregroundStyle(palette.inkSecondary)
        }
        .frame(maxWidth: .infinity).padding(PlumeMetrics.space5)
        .background(PlumeMetrics.roundedShape(PlumeMetrics.radiusMd).fill(palette.surfaceCard))
    }

    private func errorBanner(_ message: String) -> some View {
        HStack(spacing: 8) {
            Image(systemName: "exclamationmark.triangle.fill").font(.system(size: 11.5)).foregroundStyle(palette.accentDanger)
            Text(message).plumeFont(PlumeTypography.caption).foregroundStyle(palette.accentDanger).lineLimit(2)
            Spacer()
        }
        .padding(.horizontal, 10).padding(.vertical, 7)
        .background(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm).fill(palette.accentDangerSoft))
    }

    private var footerContent: some View {
        let canApply = coachReport != nil && (!editedSubject.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
            || !editedBody.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)

        return HStack(spacing: PlumeMetrics.space2) {
            Image(systemName: "signature").font(.system(size: 11, weight: .semibold)).foregroundStyle(palette.accentAi)
            Text(l("deliverability_ai.footer.signature_note")).plumeFont(PlumeTypography.caption).foregroundStyle(palette.inkTertiary).lineLimit(1)
            Spacer(minLength: PlumeMetrics.space2)

            if canUndoRewrite {
                Button { onUndoRewrite(); dismiss() } label: {
                    HStack(spacing: 4) {
                        Image(systemName: "arrow.uturn.backward").font(.system(size: 10.5, weight: .semibold))
                        Text(l("deliverability_ai.action.undo"))
                    }
                }
                .buttonStyle(SettingsActionButtonStyle(variant: .secondary, compact: false))
            }
            if showCopiedFeedback {
                Label(l("deliverability_ai.action.copied"), systemImage: "checkmark.circle.fill")
                    .plumeFont(PlumeTypography.caption).foregroundStyle(palette.accentSuccess)
            }
            Button(l("deliverability_ai.action.copy")) { copyRewriteToPasteboard() }
                .buttonStyle(SettingsActionButtonStyle(variant: .secondary, compact: false)).disabled(!canApply)
            Button {
                guard canApply else { return }
                onApplyRewrite(editedSubject, editedBody); dismiss()
            } label: {
                HStack(spacing: 5) {
                    Image(systemName: "checkmark.circle.fill").font(.system(size: 11.5, weight: .semibold))
                    Text(l("deliverability_ai.action.apply"))
                }
            }
            .buttonStyle(SettingsActionButtonStyle(variant: .primary, compact: false)).disabled(!canApply)
        }
    }

    // MARK: - Helpers & Async AI Orchestration

    private func statusBadge(_ text: String, fg: Color, bg: Color) -> some View {
        Text(text).plumeFont(PlumeTypography.timestamp).fontWeight(.semibold).foregroundStyle(fg)
            .padding(.horizontal, 7.5).padding(.vertical, 2.5).background(Capsule(style: .continuous).fill(bg)).lineLimit(1)
    }

    private func gradeColor(_ grade: ComposeDeliverabilityGrade) -> Color {
        switch grade {
        case .empty: palette.inkSecondary; case .clean: palette.accentSuccess
        case .caution: palette.accentWarning; case .risky: palette.accentDanger
        }
    }

    private func gradeSoftBg(_ grade: ComposeDeliverabilityGrade) -> Color {
        switch grade {
        case .empty: palette.surfaceSubtle; case .clean: palette.accentSuccessSoft
        case .caution: palette.accentWarningSoft; case .risky: palette.accentDangerSoft
        }
    }

    private func syncDraftFromStoreAfterDemoLoad() {
        let split = ComposeSignatureHelper.splitBodyAndSignature(store.composeState.body, signature: store.activeComposeSignature)
        activeSubject = store.composeState.subject
        activeEditableBody = split.editableBody
        activeOriginalReport = ComposeDeliverabilityEngine.analyze(
            subject: activeSubject, body: store.composeState.body, signature: store.activeComposeSignature
        )
        Task { await loadCoachReport(forceRefresh: true) }
    }

    private func selectVariant(_ variant: DeliverabilityRewriteVariant) {
        PlumeMotion.perform(PlumeMotion.snappy, reduceMotion: reduceMotion) {
            selectedStyle = variant.style; editedSubject = variant.subject; editedBody = variant.body
            shortLinkReplacementInput = ""
        }
        autoBackTranslateIfNeeded(for: variant)
    }

    private func applyLoadedReport(_ report: DeliverabilityCoachReport, cached: Bool) {
        coachReport = report; isFromCache = cached; shortLinkReplacementInput = ""; replacedShortLinks = [:]
        if let current = report.variants.first(where: { $0.style == selectedStyle }) ?? report.variants.first {
            selectedStyle = current.style; editedSubject = current.subject; editedBody = current.body
            autoBackTranslateIfNeeded(for: current)
        }
    }

    private func autoBackTranslateIfNeeded(for variant: DeliverabilityRewriteVariant) {
        guard isAiEnabled && !isCloudBlockedByPrivacy,
              (variant.backTranslationBody ?? "").isEmpty,
              TranslationTargetLanguage.from(code: variant.targetLanguageCode) != TranslationTargetLanguage.from(code: locale) else {
            return
        }
        Task { await refreshBackTranslation(for: variant) }
    }

    private func resolveAnchorMessageId() -> String? {
        if let inReplyTo = store.composeState.inReplyTo?.trimmingCharacters(in: .whitespacesAndNewlines), !inReplyTo.isEmpty {
            if let matched = store.messages.first(where: { $0.messageIdHeader == inReplyTo || $0.id == inReplyTo }) { return matched.id }
            if let detailSummary = store.selectedDetail?.summary,
               detailSummary.messageIdHeader == inReplyTo || detailSummary.id == inReplyTo { return detailSummary.id }
        }
        if let selectedId = store.selectedMessageId,
           store.messages.contains(where: { $0.id == selectedId }) || store.selectedDetail?.summary.id == selectedId { return selectedId }
        return store.messages.first?.id
    }

    @MainActor
    private func loadCoachReport(forceRefresh: Bool) async {
        guard hasDraftContent else { coachReport = nil; isFromCache = false; return }
        errorMessage = nil; isLoading = true; defer { isLoading = false }

        if !isAiEnabled || isCloudBlockedByPrivacy {
            let report = (isDemoActive && !isCloudBlockedByPrivacy)
                ? ComposeDeliverabilityAiEngine.demoCoachReport(subject: activeSubject, editableBody: activeEditableBody, report: activeOriginalReport, targetLanguage: targetLanguage, uiLocale: locale)
                : ComposeDeliverabilityAiEngine.heuristicCoachReport(subject: activeSubject, editableBody: activeEditableBody, report: activeOriginalReport, targetLanguage: targetLanguage, uiLocale: locale)
            applyLoadedReport(report, cached: false); return
        }

        let cacheKey = ComposeDeliverabilityAiEngine.cacheKey(subject: activeSubject, editableBody: activeEditableBody, targetLanguage: targetLanguage, uiLocale: locale)
        if !forceRefresh, !isDemoActive, let cachedJson = try? await store.client.getTranslationCache(key: cacheKey),
           let cachedReport = ComposeDeliverabilityAiEngine.decodeCacheEnvelope(from: cachedJson) {
            applyLoadedReport(cachedReport, cached: true); return
        }

        do {
            let report: DeliverabilityCoachReport
            if let anchorId = resolveAnchorMessageId() {
                let prompt = ComposeDeliverabilityAiEngine.buildCoachPrompt(subject: activeSubject, editableBody: activeEditableBody, report: activeOriginalReport, targetLanguage: targetLanguage, uiLocale: locale)
                let reply = try await store.client.aiDraftReply(messageId: anchorId, instruction: prompt, outputLanguage: targetLanguage.translationTarget?.aiLanguageCode)
                report = ComposeDeliverabilityAiEngine.parseCoachResponse(reply.body, originalSubject: activeSubject, originalBody: activeEditableBody, originalReport: activeOriginalReport, targetLanguage: targetLanguage, uiLocale: locale)
            } else {
                report = try await runAnchorFreeTranslateCoach()
            }
            if !isDemoActive, let encoded = ComposeDeliverabilityAiEngine.encodeCacheEnvelope(report) {
                try? await store.client.setTranslationCache(key: cacheKey, contentJson: encoded)
            }
            applyLoadedReport(report, cached: false)
        } catch {
            if isDemoActive && AiBriefingHelper.isNotConfiguredError(error.localizedDescription) {
                applyLoadedReport(ComposeDeliverabilityAiEngine.demoCoachReport(subject: activeSubject, editableBody: activeEditableBody, report: activeOriginalReport, targetLanguage: targetLanguage, uiLocale: locale), cached: false); return
            }
            errorMessage = lf("deliverability_ai.error.prefix", error.localizedDescription)
            if coachReport == nil {
                applyLoadedReport(ComposeDeliverabilityAiEngine.heuristicCoachReport(subject: activeSubject, editableBody: activeEditableBody, report: activeOriginalReport, targetLanguage: targetLanguage, uiLocale: locale), cached: false)
            }
        }
    }

    @MainActor
    private func runAnchorFreeTranslateCoach() async throws -> DeliverabilityCoachReport {
        let base = ComposeDeliverabilityAiEngine.heuristicCoachReport(subject: activeSubject, editableBody: activeEditableBody, report: activeOriginalReport, targetLanguage: targetLanguage, uiLocale: locale)
        guard let target = targetLanguage.translationTarget, let primary = base.variants.first else {
            return DeliverabilityCoachReport(originalReport: base.originalReport, overallDiagnosis: base.overallDiagnosis, detectedDraftLanguage: base.detectedDraftLanguage, findings: base.findings, variants: base.variants, sourceMode: .ai)
        }
        let tr = try await store.client.aiTranslateText(subject: primary.subject, body: primary.body, targetLanguage: target.aiLanguageCode)
        let localizedVariants = base.variants.map { variant in
            let subj = tr.translatedSubject.trimmingCharacters(in: .whitespacesAndNewlines)
            let body = tr.translatedBody.trimmingCharacters(in: .whitespacesAndNewlines)
            return ComposeDeliverabilityAiEngine.buildScoredVariant(style: variant.style, subject: subj.isEmpty ? variant.subject : subj, body: body.isEmpty ? variant.body : body, rationale: variant.rationale, targetLanguageCode: target.rawValue, originalSubject: activeSubject, originalBody: activeEditableBody, originalReport: activeOriginalReport)
        }
        return DeliverabilityCoachReport(originalReport: base.originalReport, overallDiagnosis: base.overallDiagnosis, detectedDraftLanguage: base.detectedDraftLanguage, findings: base.findings, variants: localizedVariants, sourceMode: .ai)
    }

    @MainActor
    private func refreshBackTranslation(for variant: DeliverabilityRewriteVariant) async {
        guard !isBackTranslating, var report = coachReport else { return }
        errorMessage = nil; isBackTranslating = true; defer { isBackTranslating = false }

        let uiLang = TranslationTargetLanguage.from(code: locale)
        do {
            let backSubject: String
            let backBody: String
            if !isAiEnabled && isDemoActive {
                let demo = ComposeDeliverabilityAiEngine.demoCoachReport(
                    subject: activeSubject, editableBody: activeEditableBody, report: activeOriginalReport,
                    targetLanguage: DeliverabilityTargetLanguageOption(rawValue: variant.targetLanguageCode) ?? .auto, uiLocale: locale
                )
                let matched = demo.variants.first(where: { $0.style == variant.style })
                backSubject = matched?.backTranslationSubject ?? editedSubject
                backBody = matched?.backTranslationBody ?? editedBody
            } else {
                let tr = try await store.client.aiTranslateText(
                    subject: editedSubject, body: editedBody, targetLanguage: uiLang.aiLanguageCode
                )
                backSubject = tr.translatedSubject.isEmpty ? editedSubject : tr.translatedSubject
                backBody = tr.translatedBody.isEmpty ? editedBody : tr.translatedBody
            }
            if let idx = report.variants.firstIndex(where: { $0.id == variant.id }) {
                report.variants[idx].subject = editedSubject
                report.variants[idx].body = editedBody
                report.variants[idx].backTranslationSubject = backSubject
                report.variants[idx].backTranslationBody = backBody
                coachReport = report
            }
        } catch {
            errorMessage = lf("deliverability_ai.error.prefix", error.localizedDescription)
        }
    }

    private func copyRewriteToPasteboard() {
        let subj = editedSubject.trimmingCharacters(in: .whitespacesAndNewlines)
        let body = editedBody.trimmingCharacters(in: .whitespacesAndNewlines)
        let payload = subj.isEmpty ? body : (body.isEmpty ? subj : "\(subj)\n\n\(body)")
        guard !payload.isEmpty else { return }
        let pb = NSPasteboard.general; pb.clearContents(); pb.setString(payload, forType: .string)
        showCopiedFeedback = true
        Task {
            try? await Task.sleep(for: .seconds(2))
            if !Task.isCancelled { showCopiedFeedback = false }
        }
    }
}
