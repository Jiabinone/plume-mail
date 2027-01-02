#if canImport(AppKit)
import AppKit
#endif
import PlumeAppCore
import PlumeClient
import PlumeModels
import PlumePrivacyKit
import SwiftUI

/// 780×580 Atelier studio presenting AI-assisted cross-language phishing & BEC forensic
/// dissection, plain-language technical signal explanations, copyable out-of-band verification
/// scripts, and one-click domain trust policy actions.
package struct AiSecurityForensicSheetView: View {
    @Bindable package var store: AppStore
    package let detail: MessageDetail
    package let onApplyDomainPolicy: (String, DomainTrustLevel) async -> Void

    @Environment(\.dismiss) private var dismiss
    @Environment(\.openSettings) private var openSettings
    @Environment(\.plumePalette) private var palette
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    @State private var report: AiSecurityForensicReport? = nil
    @State private var isLoading: Bool = false
    @State private var errorMessage: String? = nil
    @State private var isApplyingPolicy: Bool = false
    @State private var activePolicyOverride: DomainTrustLevel? = nil
    @State private var copiedScript: Bool = false
    @State private var copiedMarkdown: Bool = false
    @State private var feedbackMessage: String? = nil
    @State private var feedbackResetTask: Task<Void, Never>? = nil

    private var localeCode: String { store.effectiveLocaleCode }
    private var isDemoActive: Bool {
        store.isDemoMode || store.launchDemoMode || CommandLine.arguments.contains("--demo")
    }
    private var isAiLive: Bool { store.settings.ai.enabled }

    private var targetDomain: String? {
        if let policyDomain = detail.security.policyDomain, !policyDomain.isEmpty { return policyDomain }
        return DomainTrustPolicyHelper.extractSenderDomain(from: detail.summary.from.address)
            .flatMap { DomainTrustPolicyHelper.normalizeDomainInput($0) }
    }

    private var currentPolicy: DomainTrustLevel? {
        activePolicyOverride ?? detail.security.appliedPolicy
    }

    package init(
        store: AppStore,
        detail: MessageDetail,
        onApplyDomainPolicy: @escaping (String, DomainTrustLevel) async -> Void
    ) {
        self.store = store
        self.detail = detail
        self.onApplyDomainPolicy = onApplyDomainPolicy
    }

    package var body: some View {
        VStack(spacing: 0) {
            headerBar
            Rectangle().fill(palette.borderSubtle).frame(height: 1)
            contentBody.frame(maxWidth: .infinity, maxHeight: .infinity)
            Rectangle().fill(palette.borderSubtle).frame(height: 1)
            footerBar
        }
        .frame(width: 780, height: 580)
        .background(palette.canvasDetail)
        .onExitCommand { dismiss() }
        .task(id: detail.summary.id) { await runAudit(forceRefresh: false) }
        .onDisappear {
            feedbackResetTask?.cancel()
            feedbackResetTask = nil
        }
    }

    // MARK: - Header

    private var headerBar: some View {
        HStack(spacing: PlumeMetrics.space3) {
            ZStack {
                PlumeMetrics.roundedShape(PlumeMetrics.radiusSm + 1).fill(palette.accentAiSoft)
                PlumeMetrics.roundedShape(PlumeMetrics.radiusSm + 1)
                    .strokeBorder(palette.accentAi.opacity(palette.isDark ? 0.36 : 0.22), lineWidth: 1)
                Image(systemName: "shield.lefthalf.filled")
                    .font(.system(size: 14, weight: .semibold))
                    .foregroundStyle(palette.accentAi)
            }
            .frame(width: 34, height: 34)

            VStack(alignment: .leading, spacing: 2) {
                HStack(spacing: 6) {
                    Text(l("ai_sec.sheet.title"))
                        .plumeFont(PlumeTypography.cardTitle)
                        .foregroundStyle(palette.inkPrimary)
                        .lineLimit(1)

                    if isAiLive {
                        badgePill(l("ai_sec.badge.live"), fg: palette.accentAi, bg: palette.accentAiSoft)
                    } else if isDemoActive {
                        badgePill(l("ai_sec.badge.demo"), fg: palette.accentPrimary, bg: palette.accentPrimarySoft)
                    } else {
                        badgePill(l("ai_sec.badge.ai_off"), fg: palette.inkSecondary, bg: palette.surfaceSubtle)
                    }

                    if let report {
                        if report.fromCache {
                            badgePill(l("ai_sec.badge.cached"), fg: palette.accentSuccess, bg: palette.accentSuccessSoft)
                        }
                        if !report.detectedLanguage.isEmpty {
                            badgePill(lf("ai_sec.badge.lang_detected", report.detectedLanguage), fg: palette.inkSecondary, bg: palette.surfaceSubtle)
                        }
                    }
                }

                Text("\(detail.summary.from.displayLabel) <\(detail.summary.from.address)> · \(detail.summary.subject)")
                    .plumeFont(PlumeTypography.timestamp)
                    .foregroundStyle(palette.inkSecondary)
                    .lineLimit(1)
                    .truncationMode(.middle)
            }

            Spacer(minLength: PlumeMetrics.space2)

            if isAiLive || isDemoActive {
                PlumeIconButton(
                    systemImage: "arrow.clockwise",
                    isDisabled: isLoading,
                    size: 28,
                    iconSize: 12,
                    helpText: l("ai_sec.sheet.refresh_help"),
                    accessibilityLabelText: l("ai_sec.sheet.refresh")
                ) { Task { await runAudit(forceRefresh: true) } }
            }

            Button { dismiss() } label: {
                Text(l("ai_sec.sheet.close"))
                    .plumeFont(PlumeTypography.caption)
                    .fontWeight(.medium)
                    .foregroundStyle(palette.inkPrimary)
                    .lineLimit(1)
                    .fixedSize(horizontal: true, vertical: false)
                    .padding(.horizontal, 12)
                    .padding(.vertical, 5)
                    .background(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm).fill(palette.surfaceCard))
                    .overlay(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm).strokeBorder(palette.borderSubtle, lineWidth: 1))
            }
            .buttonStyle(PlumePressButtonStyle())
            .keyboardShortcut(.escape, modifiers: [])
            .accessibilityLabel(l("ai_sec.a11y.close"))
        }
        .padding(.horizontal, PlumeMetrics.space4)
        .padding(.vertical, PlumeMetrics.space3)
        .background(palette.canvasDetail)
    }

    // MARK: - Body

    @ViewBuilder
    private var contentBody: some View {
        if isLoading && report == nil {
            VStack(spacing: 12) {
                ProgressView().controlSize(.regular)
                Text(l("ai_sec.loading.title"))
                    .plumeFont(PlumeTypography.cardTitle)
                    .foregroundStyle(palette.inkPrimary)
                Text(l("ai_sec.loading.subtitle"))
                    .plumeFont(PlumeTypography.caption)
                    .foregroundStyle(palette.inkSecondary)
                    .multilineTextAlignment(.center)
                    .frame(maxWidth: 440)
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        } else if let report {
            ScrollView {
                VStack(alignment: .leading, spacing: PlumeMetrics.space4) {
                    if !isAiLive && !isDemoActive {
                        statusBanner(
                            icon: "sparkles",
                            tint: palette.accentAi,
                            bg: palette.accentAiSoft,
                            title: l("ai_sec.ai_off.title"),
                            bodyText: l("ai_sec.ai_off.body"),
                            actionIcon: "gearshape",
                            actionTitle: l("ai_sec.ai_off.open_settings"),
                            actionDisabled: false
                        ) {
                            store.selectedSettingsTab = .ai
                            dismiss()
                            openSettings()
                        }
                    } else if let errorMessage {
                        statusBanner(
                            icon: "exclamationmark.triangle.fill",
                            tint: palette.accentDanger,
                            bg: palette.accentDangerSoft,
                            title: l("ai_sec.error.title"),
                            bodyText: errorMessage,
                            actionIcon: "arrow.clockwise",
                            actionTitle: l("ai_sec.error.retry"),
                            actionDisabled: isLoading
                        ) { Task { await runAudit(forceRefresh: true) } }
                    }

                    verdictHeroCard(report)
                    evidenceQuotesSection(report.evidenceQuotes)
                    technicalSignalsSection(report.technicalExplanations)
                    playbookAndScriptSection(report)
                }
                .padding(PlumeMetrics.space4)
            }
        }
    }

    private func statusBanner(
        icon: String,
        tint: Color,
        bg: Color,
        title: String,
        bodyText: String,
        actionIcon: String,
        actionTitle: String,
        actionDisabled: Bool,
        action: @escaping () -> Void
    ) -> some View {
        HStack(spacing: 12) {
            Image(systemName: icon).font(.system(size: 14, weight: .semibold)).foregroundStyle(tint)
            VStack(alignment: .leading, spacing: 2) {
                Text(title).plumeFont(PlumeTypography.caption).fontWeight(.semibold).foregroundStyle(palette.inkPrimary)
                Text(bodyText).plumeFont(PlumeTypography.timestamp).foregroundStyle(palette.inkSecondary).fixedSize(horizontal: false, vertical: true)
            }
            Spacer(minLength: 8)
            Button(action: action) {
                Label(actionTitle, systemImage: actionIcon).lineLimit(1)
            }
            .buttonStyle(SettingsActionButtonStyle(variant: .secondary, compact: true))
            .fixedSize(horizontal: true, vertical: false)
            .disabled(actionDisabled)
        }
        .padding(12)
        .background(PlumeMetrics.roundedShape(PlumeMetrics.radiusMd).fill(bg))
        .overlay(PlumeMetrics.roundedShape(PlumeMetrics.radiusMd).strokeBorder(tint.opacity(0.26), lineWidth: 1))
    }

    // MARK: - Verdict Hero Card

    private func verdictHeroCard(_ report: AiSecurityForensicReport) -> some View {
        let fg = verdictColor(report.verdict)
        let bg = verdictSoftBackground(report.verdict)
        let fraction = min(1.0, max(0.0, Double(report.riskScore) / 100.0))

        return PlumeGlassCard(
            cornerRadius: PlumeMetrics.radiusMd,
            padding: EdgeInsets(top: 14, leading: 16, bottom: 14, trailing: 16),
            elevation: .card,
            accentBarColor: fg,
            tint: fg
        ) {
            HStack(alignment: .center, spacing: 16) {
                VStack(spacing: 4) {
                    ZStack {
                        Circle().stroke(palette.borderSubtle, lineWidth: 5.5)
                        Circle()
                            .trim(from: 0, to: fraction)
                            .stroke(fg, style: StrokeStyle(lineWidth: 5.5, lineCap: .round))
                            .rotationEffect(.degrees(-90))
                        Text("\(report.riskScore)")
                            .font(.system(size: 19, weight: .bold, design: .rounded))
                            .monospacedDigit()
                            .foregroundStyle(fg)
                    }
                    .frame(width: 58, height: 58)
                    Text(l("ai_sec.score.label"))
                        .plumeFont(PlumeTypography.timestamp)
                        .foregroundStyle(palette.inkTertiary)
                }

                VStack(alignment: .leading, spacing: 6) {
                    HStack(spacing: 8) {
                        HStack(spacing: 5) {
                            Image(systemName: report.verdict.symbolName).font(.system(size: 11, weight: .semibold))
                            Text(report.verdict.localizedTitle(localeCode: localeCode))
                                .plumeFont(PlumeTypography.timestamp)
                                .fontWeight(.semibold)
                        }
                        .foregroundStyle(fg)
                        .padding(.horizontal, 8)
                        .padding(.vertical, 3)
                        .background(Capsule().fill(bg))
                        .overlay(Capsule().strokeBorder(fg.opacity(0.28), lineWidth: 1))

                        if isLoading { ProgressView().controlSize(.small) }
                    }

                    Text(report.headline)
                        .plumeFont(PlumeTypography.cardTitle)
                        .foregroundStyle(palette.inkPrimary)
                        .fixedSize(horizontal: false, vertical: true)

                    Text(report.executiveSummary)
                        .plumeFont(PlumeTypography.callout)
                        .foregroundStyle(palette.inkSecondary)
                        .textSelection(.enabled)
                        .fixedSize(horizontal: false, vertical: true)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            }
        }
    }

    // MARK: - Quoted Evidence & Cross-Language Dissection

    private func evidenceQuotesSection(_ quotes: [AiForensicEvidenceQuote]) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            sectionHeader(l("ai_sec.section.evidence"), count: quotes.count)
            if quotes.isEmpty {
                emptySectionCard(l("ai_sec.section.evidence_empty"))
            } else {
                VStack(spacing: 10) {
                    ForEach(quotes) { item in evidenceQuoteCard(item) }
                }
            }
        }
    }

    private func evidenceQuoteCard(_ item: AiForensicEvidenceQuote) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 4) {
                Image(systemName: item.tactic.symbolName).font(.system(size: 10.5, weight: .semibold))
                Text(item.tactic.localizedTitle(localeCode: localeCode))
                    .plumeFont(PlumeTypography.timestamp)
                    .fontWeight(.semibold)
            }
            .foregroundStyle(palette.accentDanger)
            .padding(.horizontal, 8)
            .padding(.vertical, 3)
            .background(Capsule().fill(palette.accentDangerSoft))
            .overlay(Capsule().strokeBorder(palette.accentDanger.opacity(0.24), lineWidth: 1))

            quoteBlock(
                label: l("ai_sec.evidence.original"),
                text: item.originalQuote,
                labelColor: palette.inkTertiary,
                bg: palette.surfaceSubtle,
                monospaced: true
            )

            if item.translatedQuote != item.originalQuote && !item.translatedQuote.isEmpty {
                quoteBlock(
                    label: l("ai_sec.evidence.translated"),
                    text: item.translatedQuote,
                    labelColor: palette.accentPrimary,
                    bg: palette.accentPrimarySoft,
                    monospaced: false
                )
            }

            if !item.explanation.isEmpty {
                Text(item.explanation)
                    .plumeFont(PlumeTypography.caption)
                    .foregroundStyle(palette.inkSecondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        .padding(12)
        .background(PlumeMetrics.roundedShape(PlumeMetrics.radiusMd).fill(palette.surfaceCard))
        .overlay(PlumeMetrics.roundedShape(PlumeMetrics.radiusMd).strokeBorder(palette.borderSubtle, lineWidth: 1))
    }

    private func quoteBlock(label: String, text: String, labelColor: Color, bg: Color, monospaced: Bool) -> some View {
        VStack(alignment: .leading, spacing: 3) {
            Text(label).plumeFont(PlumeTypography.timestamp).fontWeight(.semibold).foregroundStyle(labelColor)
            Text(text)
                .font(monospaced ? .system(size: 11.5, design: .monospaced) : .system(size: 13))
                .foregroundStyle(palette.inkPrimary)
                .textSelection(.enabled)
                .fixedSize(horizontal: false, vertical: true)
        }
        .padding(9)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm).fill(bg))
    }

    // MARK: - Technical Signal Plain-Language Section

    private func technicalSignalsSection(_ signals: [AiTechnicalSignalExplanation]) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            sectionHeader(l("ai_sec.section.technical"), count: signals.count)
            if signals.isEmpty {
                emptySectionCard(l("ai_sec.section.technical_empty"))
            } else {
                VStack(spacing: 8) {
                    ForEach(signals) { signal in
                        let sevFg = severityColor(signal.severity)
                        let sevBg = severitySoftBackground(signal.severity)
                        HStack(alignment: .top, spacing: 10) {
                            Circle().fill(sevFg).frame(width: 7, height: 7).padding(.top, 5)
                            VStack(alignment: .leading, spacing: 3) {
                                HStack(spacing: 6) {
                                    Text(signal.signalLabel)
                                        .plumeFont(PlumeTypography.caption)
                                        .fontWeight(.semibold)
                                        .foregroundStyle(palette.inkPrimary)
                                    badgePill(severityLabel(signal.severity), fg: sevFg, bg: sevBg)
                                }
                                Text(signal.plainExplanation)
                                    .plumeFont(PlumeTypography.caption)
                                    .foregroundStyle(palette.inkSecondary)
                                    .textSelection(.enabled)
                                    .fixedSize(horizontal: false, vertical: true)
                            }
                            Spacer(minLength: 0)
                        }
                        .padding(11)
                        .background(PlumeMetrics.roundedShape(PlumeMetrics.radiusMd).fill(palette.surfaceCard))
                        .overlay(PlumeMetrics.roundedShape(PlumeMetrics.radiusMd).strokeBorder(palette.borderSubtle, lineWidth: 1))
                    }
                }
            }
        }
    }

    // MARK: - Defensive Playbook & Out-of-Band Script

    private func playbookAndScriptSection(_ report: AiSecurityForensicReport) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            if !report.verificationChecklist.isEmpty {
                sectionHeader(l("ai_sec.section.checklist"), count: report.verificationChecklist.count)
                VStack(alignment: .leading, spacing: 8) {
                    ForEach(Array(report.verificationChecklist.enumerated()), id: \.offset) { idx, step in
                        HStack(alignment: .top, spacing: 8) {
                            Text("\(idx + 1).")
                                .font(.system(size: 11.5, weight: .bold, design: .rounded))
                                .monospacedDigit()
                                .foregroundStyle(palette.accentPrimary)
                                .frame(width: 18, alignment: .trailing)
                            Text(step)
                                .plumeFont(PlumeTypography.caption)
                                .foregroundStyle(palette.inkPrimary)
                                .textSelection(.enabled)
                                .fixedSize(horizontal: false, vertical: true)
                        }
                    }
                }
                .padding(12)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(PlumeMetrics.roundedShape(PlumeMetrics.radiusMd).fill(palette.surfaceCard))
                .overlay(PlumeMetrics.roundedShape(PlumeMetrics.radiusMd).strokeBorder(palette.borderSubtle, lineWidth: 1))
            }

            if !report.outOfBandScript.isEmpty {
                VStack(alignment: .leading, spacing: 8) {
                    HStack {
                        Text(l("ai_sec.section.oob_script"))
                            .plumeFont(PlumeTypography.sectionHeader)
                            .foregroundStyle(palette.inkSecondary)
                        Spacer()
                        Button { copyOutOfBandScript(report.outOfBandScript) } label: {
                            Label(
                                copiedScript ? l("ai_sec.action.copied_script") : l("ai_sec.action.copy_script"),
                                systemImage: copiedScript ? "checkmark" : "doc.on.doc"
                            ).lineLimit(1)
                        }
                        .buttonStyle(SettingsActionButtonStyle(variant: .secondary, compact: true))
                        .fixedSize(horizontal: true, vertical: false)
                    }

                    Text(report.outOfBandScript)
                        .plumeFont(PlumeTypography.callout)
                        .foregroundStyle(palette.inkPrimary)
                        .textSelection(.enabled)
                        .fixedSize(horizontal: false, vertical: true)
                        .padding(11)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .background(PlumeMetrics.roundedShape(PlumeMetrics.radiusMd).fill(palette.surfaceSubtle))
                        .overlay(PlumeMetrics.roundedShape(PlumeMetrics.radiusMd).strokeBorder(palette.borderSubtle, lineWidth: 1))
                }
            }
        }
    }

    // MARK: - Footer Bar

    private var footerBar: some View {
        HStack(spacing: PlumeMetrics.space2) {
            if let feedbackMessage {
                HStack(spacing: 5) {
                    Image(systemName: "checkmark.circle.fill").font(.system(size: 11))
                    Text(feedbackMessage).plumeFont(PlumeTypography.timestamp).lineLimit(1).truncationMode(.middle)
                }
                .foregroundStyle(palette.accentSuccess)
            } else {
                HStack(spacing: 5) {
                    Image(systemName: "lock.shield").font(.system(size: 11, weight: .semibold)).foregroundStyle(palette.inkTertiary)
                    Text(l("ai_sec.footer.safety_note")).plumeFont(PlumeTypography.timestamp).foregroundStyle(palette.inkTertiary).lineLimit(1).truncationMode(.tail)
                }
            }

            Spacer(minLength: 8)

            if let report {
                Button { copyMarkdownReport(report) } label: {
                    Label(
                        copiedMarkdown ? l("ai_sec.action.copied_markdown") : l("ai_sec.action.copy_markdown"),
                        systemImage: copiedMarkdown ? "checkmark" : "doc.on.doc"
                    ).lineLimit(1)
                }
                .buttonStyle(SettingsActionButtonStyle(variant: .secondary, compact: true))
                .fixedSize(horizontal: true, vertical: false)
            }

            if let domain = targetDomain {
                policyActionButton(title: l("ai_sec.action.trust"), level: .trusted, domain: domain)
                policyActionButton(title: l("ai_sec.action.suspicious"), level: .suspicious, domain: domain)
                policyActionButton(title: l("ai_sec.action.block"), level: .blocked, domain: domain)
            }
        }
        .padding(.horizontal, PlumeMetrics.space4)
        .padding(.vertical, 10)
        .background(palette.canvasDetail)
    }

    private func policyActionButton(title: String, level: DomainTrustLevel, domain: String) -> some View {
        let isActive = currentPolicy == level
        let fg = policyColor(level)
        let bg = isActive ? policySoftBackground(level) : palette.surfaceCard
        return Button { Task { await applyDomainPolicy(domain: domain, level: level) } } label: {
            HStack(spacing: 4) {
                Image(systemName: level.symbolName).font(.system(size: 10, weight: .semibold))
                Text(title).plumeFont(PlumeTypography.timestamp).fontWeight(.semibold).lineLimit(1)
            }
            .foregroundStyle(isActive ? fg : palette.inkPrimary)
            .padding(.horizontal, 9)
            .padding(.vertical, 5)
            .background(PlumeMetrics.roundedShape(PlumeMetrics.radiusXs).fill(bg))
            .overlay(PlumeMetrics.roundedShape(PlumeMetrics.radiusXs).strokeBorder(isActive ? fg.opacity(0.45) : palette.borderSubtle, lineWidth: 1))
        }
        .buttonStyle(PlumePressButtonStyle())
        .focusEffectDisabled()
        .disabled(isApplyingPolicy)
        .fixedSize(horizontal: true, vertical: false)
    }

    // MARK: - Actions & AI Data Pipeline

    private func runAudit(forceRefresh: Bool) async {
        errorMessage = nil
        let cacheKey = AiSecurityForensicEngine.cacheKey(messageId: detail.summary.id, localeCode: localeCode)

        if !forceRefresh,
           let cachedJson = try? await store.client.getTranslationCache(key: cacheKey),
           let cached = AiSecurityForensicEngine.decodeCache(cachedJson),
           !(isAiLive && cached.isDemoFallback)
        {
            report = cached
            return
        }

        if isAiLive {
            isLoading = true
            defer { isLoading = false }
            do {
                let prompt = AiSecurityForensicEngine.buildForensicPrompt(detail: detail, localeCode: localeCode)
                let outputLang = AiSecurityForensicEngine.normalizedUiLocale(localeCode)
                let result = try await store.client.aiDraftReply(
                    messageId: detail.summary.id,
                    instruction: prompt,
                    outputLanguage: outputLang
                )
                let parsed = AiSecurityForensicEngine.parseForensicResponse(
                    rawText: result.body,
                    detail: detail,
                    localeCode: localeCode
                )
                PlumeMotion.perform(PlumeMotion.snappy, reduceMotion: reduceMotion) { report = parsed }
                if let encoded = AiSecurityForensicEngine.encodeCache(parsed) {
                    try? await store.client.setTranslationCache(key: cacheKey, contentJson: encoded)
                }
            } catch {
                errorMessage = lf("ai_sec.error.generic", error.localizedDescription)
                if report == nil {
                    report = AiSecurityForensicEngine.baselineFallbackReport(detail: detail, localeCode: localeCode)
                }
            }
        } else if isDemoActive {
            let demo = AiSecurityForensicEngine.demoReport(for: detail, localeCode: localeCode)
            report = demo
            if let encoded = AiSecurityForensicEngine.encodeCache(demo) {
                try? await store.client.setTranslationCache(key: cacheKey, contentJson: encoded)
            }
        } else {
            report = AiSecurityForensicEngine.baselineFallbackReport(detail: detail, localeCode: localeCode)
        }
    }

    private func applyDomainPolicy(domain: String, level: DomainTrustLevel) async {
        isApplyingPolicy = true
        defer { isApplyingPolicy = false }
        await onApplyDomainPolicy(domain, level)
        activePolicyOverride = level
        let msg = lf("ai_sec.toast.policy_applied", level.localizedTitle(localeCode: localeCode), domain)
        showFeedback(msg)
        store.showActionToast(msg)
    }

    private func copyOutOfBandScript(_ script: String) {
        copyString(script)
        copiedScript = true
        copiedMarkdown = false
        let msg = l("ai_sec.action.copied_script")
        showFeedback(msg)
        store.showActionToast(msg)
    }

    private func copyMarkdownReport(_ report: AiSecurityForensicReport) {
        copyString(AiSecurityForensicEngine.formatMarkdownReport(report: report, detail: detail, localeCode: localeCode))
        copiedMarkdown = true
        copiedScript = false
        let msg = l("ai_sec.action.copied_markdown")
        showFeedback(msg)
        store.showActionToast(msg)
    }

    private func copyString(_ value: String) {
        #if canImport(AppKit)
        let pb = NSPasteboard.general
        pb.clearContents()
        pb.setString(value, forType: .string)
        #endif
    }

    private func showFeedback(_ message: String) {
        feedbackMessage = message
        feedbackResetTask?.cancel()
        feedbackResetTask = Task {
            try? await Task.sleep(for: .seconds(2.4))
            guard !Task.isCancelled else { return }
            feedbackMessage = nil
            copiedScript = false
            copiedMarkdown = false
        }
    }

    // MARK: - Styling Helpers

    private func sectionHeader(_ title: String, count: Int) -> some View {
        HStack(spacing: 6) {
            Text(title).plumeFont(PlumeTypography.sectionHeader).foregroundStyle(palette.inkSecondary)
            Text("\(count)")
                .font(.system(size: 10, weight: .semibold, design: .rounded))
                .monospacedDigit()
                .foregroundStyle(palette.inkTertiary)
                .padding(.horizontal, 6)
                .padding(.vertical, 1.5)
                .background(Capsule().fill(palette.surfaceSubtle))
        }
    }

    private func emptySectionCard(_ message: String) -> some View {
        Text(message)
            .plumeFont(PlumeTypography.caption)
            .foregroundStyle(palette.inkSecondary)
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(12)
            .background(PlumeMetrics.roundedShape(PlumeMetrics.radiusMd).fill(palette.surfaceCard))
            .overlay(PlumeMetrics.roundedShape(PlumeMetrics.radiusMd).strokeBorder(palette.borderSubtle, lineWidth: 1))
    }

    private func badgePill(_ text: String, fg: Color, bg: Color) -> some View {
        Text(text)
            .font(.system(size: 10, weight: .semibold))
            .foregroundStyle(fg)
            .lineLimit(1)
            .fixedSize(horizontal: true, vertical: false)
            .padding(.horizontal, 7)
            .padding(.vertical, 2)
            .background(Capsule().fill(bg))
    }

    private func verdictColor(_ verdict: AiForensicVerdict) -> Color {
        switch verdict {
        case .safe: palette.accentSuccess
        case .caution: palette.accentWarning
        case .likelyPhishing, .highRiskBec: palette.accentDanger
        }
    }

    private func verdictSoftBackground(_ verdict: AiForensicVerdict) -> Color {
        switch verdict {
        case .safe: palette.accentSuccessSoft
        case .caution: palette.accentWarningSoft
        case .likelyPhishing, .highRiskBec: palette.accentDangerSoft
        }
    }

    private func severityColor(_ severity: SecurityRiskLevel) -> Color {
        switch severity {
        case .none: palette.accentSuccess
        case .caution: palette.accentWarning
        case .high: palette.accentDanger
        }
    }

    private func severitySoftBackground(_ severity: SecurityRiskLevel) -> Color {
        switch severity {
        case .none: palette.accentSuccessSoft
        case .caution: palette.accentWarningSoft
        case .high: palette.accentDangerSoft
        }
    }

    private func severityLabel(_ severity: SecurityRiskLevel) -> String {
        switch severity {
        case .none: l("ai_sec.severity.none")
        case .caution: l("ai_sec.severity.caution")
        case .high: l("ai_sec.severity.high")
        }
    }

    private func policyColor(_ level: DomainTrustLevel) -> Color {
        switch level {
        case .trusted: palette.accentSuccess
        case .suspicious: palette.accentWarning
        case .blocked: palette.accentDanger
        }
    }

    private func policySoftBackground(_ level: DomainTrustLevel) -> Color {
        switch level {
        case .trusted: palette.accentSuccessSoft
        case .suspicious: palette.accentWarningSoft
        case .blocked: palette.accentDangerSoft
        }
    }

    private func l(_ key: String) -> String {
        AiSecurityForensicL10n.string(key, localeCode: localeCode)
    }

    private func lf(_ key: String, _ args: CVarArg...) -> String {
        String(format: l(key), locale: Locale(identifier: localeCode), arguments: args)
    }
}
