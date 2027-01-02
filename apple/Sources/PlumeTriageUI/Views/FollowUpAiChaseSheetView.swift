import AppKit
import PlumeAppCore
import PlumeClient
import PlumeModels
import PlumeTriageKit
import SwiftUI

/// Atelier studio sheet for Follow-Up AI Cross-Language Chase & Context Review:
/// blocker diagnosis, 5 outreach strategies, culturally-calibrated draft editing,
/// natural mother-tongue back-translation, and deterministic factual preservation checks.
package struct FollowUpAiChaseSheetView: View {
    @Bindable package var store: AppStore
    package let message: MessageSummary
    package let senderHint: FollowUpSenderHint?
    package let onOpenComposeDraft: (_ subject: String, _ body: String, _ targetLanguage: TranslationTargetLanguage?) -> Void
    package let onFallbackNudge: () -> Void
    package let onExtendDays: (Int) -> Void
    package let onDone: () -> Void

    @Environment(\.dismiss) private var dismiss
    @Environment(\.plumePalette) private var palette
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    @State private var selectedStrategy: FollowUpChaseStrategy = .gentleCheckIn
    @State private var selectedLanguage: FollowUpChaseLanguage = .auto
    @State private var analysis: FollowUpChaseAnalysis? = nil
    @State private var editedSubject: String = ""
    @State private var editedBody: String = ""
    @State private var hydratedDetail: MessageDetail? = nil
    @State private var isLoading: Bool = false
    @State private var errorMessage: String? = nil
    @State private var isAiDisabledError: Bool = false
    @State private var transientToast: String? = nil
    @State private var toastTask: Task<Void, Never>? = nil
    @State private var activeTask: Task<Void, Never>? = nil

    package init(
        store: AppStore,
        message: MessageSummary,
        senderHint: FollowUpSenderHint? = nil,
        onOpenComposeDraft: @escaping (_ subject: String, _ body: String, _ targetLanguage: TranslationTargetLanguage?) -> Void,
        onFallbackNudge: @escaping () -> Void,
        onExtendDays: @escaping (Int) -> Void,
        onDone: @escaping () -> Void
    ) {
        self.store = store
        self.message = message
        self.senderHint = senderHint
        self.onOpenComposeDraft = onOpenComposeDraft
        self.onFallbackNudge = onFallbackNudge
        self.onExtendDays = onExtendDays
        self.onDone = onDone
    }

    private var localeCode: String { store.effectiveLocaleCode }
    private var isAiLive: Bool { store.settings.ai.enabled }
    private var isDemoActive: Bool { store.isDemoMode || store.launchDemoMode }

    private var ownAddresses: Set<String> {
        Set(store.accounts.map { $0.email.address.trimmingCharacters(in: .whitespacesAndNewlines).lowercased() })
    }

    private var recipient: EmailAddress {
        FollowUpAiChaseEngine.resolveRecipient(for: message, ownAddresses: ownAddresses)
    }

    private var sourceText: String {
        let detailBody = hydratedDetail?.textBody.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        return "\(message.subject)\n\(detailBody.isEmpty ? message.snippet : detailBody)"
    }

    private var detectedLanguage: FollowUpChaseLanguage {
        analysis?.detectedRecipientLanguage ?? FollowUpAiChaseEngine.detectRecipientLanguage(
            subject: message.subject,
            snippet: message.snippet,
            body: hydratedDetail?.textBody ?? "",
            senderHint: senderHint
        )
    }

    private var effectiveTargetLanguage: FollowUpChaseLanguage {
        FollowUpAiChaseEngine.resolveTargetLanguage(
            requested: selectedLanguage,
            detected: detectedLanguage,
            senderHint: senderHint
        )
    }

    private var liveFactualChecks: [FollowUpFactualToken] {
        FollowUpAiChaseEngine.verifyFactualPreservation(
            source: sourceText,
            draft: "\(editedSubject)\n\(editedBody)"
        )
    }

    private func l(_ key: String) -> String { FollowUpAiChaseL10n.string(key, localeCode: localeCode) }

    private func lf(_ key: String, _ args: CVarArg...) -> String {
        String(format: l(key), locale: Locale(identifier: localeCode), arguments: args)
    }

    package var body: some View {
        VStack(spacing: 0) {
            headerBar
            Rectangle().fill(palette.borderSubtle).frame(height: 1)
            VStack(alignment: .leading, spacing: PlumeMetrics.space3) {
                diagnosisStrip
                strategySelectorBar
                mainStudioBody
            }
            .padding(PlumeMetrics.space4)
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
            .background(palette.canvasDetail)
            Rectangle().fill(palette.borderSubtle).frame(height: 1)
            footerBar
        }
        .frame(width: 780, height: 580)
        .background(palette.canvasDetail)
        .task { await hydrateAndLoad() }
        .onDisappear {
            activeTask?.cancel()
            toastTask?.cancel()
        }
    }

    // MARK: - Header

    private var headerBar: some View {
        HStack(spacing: PlumeMetrics.space3) {
            ZStack {
                PlumeMetrics.roundedShape(PlumeMetrics.radiusSm + 1)
                    .fill(palette.accentAiSoft)
                    .overlay(
                        PlumeMetrics.roundedShape(PlumeMetrics.radiusSm + 1)
                            .strokeBorder(palette.accentAi.opacity(palette.isDark ? 0.36 : 0.24), lineWidth: 1)
                    )
                Image(systemName: "sparkles").font(.system(size: 13, weight: .semibold)).foregroundStyle(palette.accentAi)
            }
            .frame(width: 30, height: 30)

            VStack(alignment: .leading, spacing: 2) {
                HStack(spacing: 6) {
                    Text(l("chase.studio.title")).plumeFont(PlumeTypography.cardTitle).foregroundStyle(palette.inkPrimary).lineLimit(1)
                    if let analysis { statusSourceBadge(for: analysis) }
                    if senderHint?.hasContent == true {
                        pillBadge(text: l("chase.sender_hint.badge"), fg: palette.accentPrimary, bg: palette.accentPrimarySoft)
                    }
                }
                HStack(spacing: 6) {
                    Text("\(l("chase.recipient.label")): \(recipient.displayLabel)")
                        .plumeFont(PlumeTypography.timestamp).foregroundStyle(palette.inkSecondary).lineLimit(1)
                    Text("·").foregroundStyle(palette.inkTertiary)
                    Text(message.subject)
                        .plumeFont(PlumeTypography.timestamp).foregroundStyle(palette.inkTertiary).lineLimit(1).truncationMode(.tail)
                }
            }
            .layoutPriority(0)

            Spacer(minLength: PlumeMetrics.space2)
            languagePickerMenu

            PlumeIconButton(
                systemImage: "arrow.clockwise",
                isDisabled: isLoading,
                size: 26,
                iconSize: 11.5,
                helpText: l("chase.refresh_help"),
                accessibilityLabelText: l("chase.refresh")
            ) { triggerLoad(forceRefresh: true) }

            PlumeIconButton(
                systemImage: "xmark",
                size: 26,
                iconSize: 11,
                helpText: l("chase.close"),
                accessibilityLabelText: l("chase.close")
            ) { dismiss() }
        }
        .padding(.horizontal, PlumeMetrics.space4)
        .padding(.vertical, PlumeMetrics.space3)
        .background(palette.surfaceCard)
    }

    private var languagePickerMenu: some View {
        Menu {
            ForEach(FollowUpChaseLanguage.allCases) { lang in
                Button {
                    guard selectedLanguage != lang else { return }
                    selectedLanguage = lang
                    triggerLoad(forceRefresh: false)
                } label: {
                    HStack {
                        Text(lang.localizedTitle(localeCode: localeCode))
                        if selectedLanguage == lang { Image(systemName: "checkmark") }
                    }
                }
            }
        } label: {
            HStack(spacing: 5) {
                Image(systemName: "globe").font(.system(size: 11, weight: .semibold)).foregroundStyle(palette.accentPrimary)
                Text(selectedLanguage == .auto ? "\(effectiveTargetLanguage.shortCodeBadge) · \(l("chase.lang.auto"))" : selectedLanguage.nativeName)
                    .font(.system(size: 11.5, weight: .medium)).foregroundStyle(palette.inkPrimary).lineLimit(1)
                Image(systemName: "chevron.down").font(.system(size: 9, weight: .semibold)).foregroundStyle(palette.inkTertiary)
            }
            .padding(.horizontal, 9).padding(.vertical, 5)
            .background(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm).fill(palette.surfaceSubtle))
            .overlay(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm).strokeBorder(palette.borderSubtle, lineWidth: 1))
        }
        .menuStyle(.borderlessButton)
        .fixedSize(horizontal: true, vertical: false)
        .help(l("chase.language.label"))
    }

    @ViewBuilder
    private func statusSourceBadge(for analysis: FollowUpChaseAnalysis) -> some View {
        if analysis.isDemoFallback {
            pillBadge(text: l("chase.demo_badge"), fg: palette.accentAi, bg: palette.accentAiSoft)
        } else if analysis.fromCache {
            pillBadge(text: l("chase.cached_badge"), fg: palette.inkSecondary, bg: palette.surfaceSubtle)
        } else if analysis.latencyMs > 0 {
            pillBadge(text: lf("chase.live_badge", Int64(analysis.latencyMs)), fg: palette.accentSuccess, bg: palette.accentSuccessSoft)
        }
    }

    // MARK: - Diagnosis & Strategy Strip

    @ViewBuilder
    private var diagnosisStrip: some View {
        if let analysis {
            PlumeGlassCard(
                cornerRadius: PlumeMetrics.radiusMd,
                padding: EdgeInsets(top: 10, leading: 12, bottom: 10, trailing: 12),
                elevation: .flat,
                accentBarColor: riskColor(for: analysis.stallRisk),
                borderColor: palette.borderSubtle
            ) {
                VStack(alignment: .leading, spacing: 6) {
                    HStack(spacing: 8) {
                        riskBadge(for: analysis.stallRisk)
                        pillBadge(text: lf("chase.detected_lang", analysis.detectedRecipientLanguage.nativeName), fg: palette.inkSecondary, bg: palette.surfaceSubtle)
                        pillBadge(text: lf("chase.diagnosis.recommended", analysis.recommendedStrategy.localizedTitle(localeCode: localeCode)), fg: palette.accentAi, bg: palette.accentAiSoft)

                        if analysis.recommendedStrategy != selectedStrategy {
                            Button {
                                PlumeMotion.perform(PlumeMotion.snappy, reduceMotion: reduceMotion) { selectedStrategy = analysis.recommendedStrategy }
                                triggerLoad(forceRefresh: false)
                            } label: {
                                Text(l("chase.diagnosis.apply_recommended"))
                                    .font(.system(size: 10.5, weight: .semibold)).foregroundStyle(palette.accentPrimary)
                                    .padding(.horizontal, 7).padding(.vertical, 2.5)
                                    .background(Capsule().fill(palette.accentPrimarySoft))
                            }
                            .buttonStyle(PlumePressButtonStyle())
                            .focusEffectDisabled()
                        }
                        Spacer(minLength: 0)
                    }

                    HStack(alignment: .top, spacing: PlumeMetrics.space4) {
                        diagnosisItem(icon: "hourglass.bottomhalf.filled", title: l("chase.diagnosis.waiting_on"), text: analysis.waitingOnSummary, tint: palette.accentPrimary)
                        diagnosisItem(icon: "exclamationmark.bubble", title: l("chase.diagnosis.likely_blocker"), text: analysis.likelyBlocker, tint: riskColor(for: analysis.stallRisk))
                    }
                }
            }
        }
    }

    private func diagnosisItem(icon: String, title: String, text: String, tint: Color) -> some View {
        HStack(alignment: .top, spacing: 6) {
            Image(systemName: icon).font(.system(size: 11, weight: .semibold)).foregroundStyle(tint).padding(.top, 2)
            VStack(alignment: .leading, spacing: 2) {
                Text(title).font(.system(size: 10.5, weight: .semibold)).foregroundStyle(palette.inkTertiary)
                Text(text).font(.system(size: 12)).foregroundStyle(palette.inkPrimary).lineLimit(2).fixedSize(horizontal: false, vertical: true)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private var strategySelectorBar: some View {
        HStack(spacing: 5) {
            ForEach(FollowUpChaseStrategy.allCases) { strategy in
                let isSelected = selectedStrategy == strategy
                Button {
                    guard selectedStrategy != strategy else { return }
                    PlumeMotion.perform(PlumeMotion.snappy, reduceMotion: reduceMotion) { selectedStrategy = strategy }
                    triggerLoad(forceRefresh: false)
                } label: {
                    HStack(spacing: 5) {
                        Image(systemName: strategy.systemImage).font(.system(size: 10.5, weight: .semibold))
                        Text(strategy.localizedTitle(localeCode: localeCode)).font(.system(size: 11, weight: isSelected ? .semibold : .medium)).lineLimit(1)
                    }
                    .foregroundStyle(isSelected ? palette.inkPrimary : palette.inkSecondary)
                    .frame(maxWidth: .infinity)
                    .padding(.horizontal, 8).padding(.vertical, 6)
                    .background(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm).fill(isSelected ? palette.surfaceCardElevated : palette.surfaceSubtle))
                    .overlay(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm).strokeBorder(isSelected ? palette.accentAi.opacity(palette.isDark ? 0.55 : 0.42) : palette.borderSubtle, lineWidth: 1))
                }
                .buttonStyle(PlumePressButtonStyle())
                .focusEffectDisabled()
                .help(strategy.localizedDescription(localeCode: localeCode))
            }
        }
    }

    // MARK: - Main Studio Body

    @ViewBuilder
    private var mainStudioBody: some View {
        if isLoading && analysis == nil {
            loadingCard
        } else if let errorMessage {
            errorBanner(message: errorMessage, isDisabledState: isAiDisabledError)
        } else if analysis != nil {
            HStack(alignment: .top, spacing: PlumeMetrics.space3) {
                targetDraftPane
                backTranslationAndVerificationPane
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .opacity(isLoading ? 0.65 : 1.0)
            .overlay(alignment: .topTrailing) {
                if isLoading { ProgressView().controlSize(.small).padding(8) }
            }
        } else {
            loadingCard
        }
    }

    private var loadingCard: some View {
        PlumeGlassCard(elevation: .flat) {
            VStack(spacing: PlumeMetrics.space3) {
                ProgressView().controlSize(.regular)
                Text(l("chase.loading.title")).plumeFont(PlumeTypography.cardTitle).foregroundStyle(palette.inkPrimary)
                Text(l("chase.loading.subtitle")).plumeFont(PlumeTypography.caption).foregroundStyle(palette.inkSecondary).multilineTextAlignment(.center)
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
    }

    private func errorBanner(message: String, isDisabledState: Bool) -> some View {
        PlumeGlassCard(elevation: .flat, accentBarColor: isDisabledState ? palette.accentWarning : palette.accentDanger) {
            VStack(alignment: .leading, spacing: PlumeMetrics.space3) {
                HStack(spacing: 8) {
                    Image(systemName: isDisabledState ? "sparkles.slash" : "exclamationmark.triangle.fill")
                        .font(.system(size: 16, weight: .semibold))
                        .foregroundStyle(isDisabledState ? palette.accentWarning : palette.accentDanger)
                    Text(message).plumeFont(PlumeTypography.cardTitle).foregroundStyle(palette.inkPrimary)
                }
                if isDisabledState {
                    Text(l("chase.error.ai_disabled_detail")).plumeFont(PlumeTypography.callout).foregroundStyle(palette.inkSecondary)
                }
                HStack(spacing: PlumeMetrics.space2) {
                    PlumeSubtlePillButton(title: l("chase.action.retry"), systemImage: "arrow.clockwise") { triggerLoad(forceRefresh: true) }
                    PlumeSubtlePillButton(title: l("chase.action.fallback_nudge"), systemImage: "paperplane.fill", prominentTint: palette.accentPrimary) {
                        dismiss()
                        onFallbackNudge()
                    }
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        }
    }

    // MARK: - Bilingual Panes

    private var targetDraftPane: some View {
        PlumeGlassCard(
            cornerRadius: PlumeMetrics.radiusMd,
            padding: EdgeInsets(top: 10, leading: 12, bottom: 10, trailing: 12),
            elevation: .card
        ) {
            VStack(alignment: .leading, spacing: 8) {
                HStack(spacing: 6) {
                    Text(l("chase.pane.target_title")).plumeFont(PlumeTypography.sectionHeader).foregroundStyle(palette.inkPrimary)
                    pillBadge(text: effectiveTargetLanguage.nativeName, fg: palette.accentPrimary, bg: palette.accentPrimarySoft)
                    Spacer()
                    Text(l("chase.pane.target_editable")).font(.system(size: 10, weight: .medium)).foregroundStyle(palette.inkTertiary)
                }
                VStack(alignment: .leading, spacing: 3) {
                    Text(l("chase.pane.target_subject")).font(.system(size: 10, weight: .semibold)).foregroundStyle(palette.inkTertiary)
                    TextField("", text: $editedSubject)
                        .textFieldStyle(.plain)
                        .font(.system(size: 12.5, weight: .medium))
                        .foregroundStyle(palette.inkPrimary)
                        .padding(.horizontal, 8).padding(.vertical, 6)
                        .background(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm).fill(palette.surfaceSubtle))
                        .overlay(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm).strokeBorder(palette.borderSubtle, lineWidth: 1))
                }
                VStack(alignment: .leading, spacing: 3) {
                    Text(l("chase.pane.target_body")).font(.system(size: 10, weight: .semibold)).foregroundStyle(palette.inkTertiary)
                    TextEditor(text: $editedBody)
                        .font(.system(size: 12.5))
                        .foregroundStyle(palette.inkPrimary)
                        .scrollContentBackground(.hidden)
                        .padding(6)
                        .background(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm).fill(palette.surfaceSubtle))
                        .overlay(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm).strokeBorder(palette.borderSubtle, lineWidth: 1))
                }
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    private var backTranslationAndVerificationPane: some View {
        PlumeGlassCard(
            cornerRadius: PlumeMetrics.radiusMd,
            padding: EdgeInsets(top: 10, leading: 12, bottom: 10, trailing: 12),
            elevation: .flat
        ) {
            ScrollView {
                VStack(alignment: .leading, spacing: 10) {
                    Text(l("chase.pane.back_translation_title")).plumeFont(PlumeTypography.sectionHeader).foregroundStyle(palette.inkPrimary)

                    if let analysis {
                        VStack(alignment: .leading, spacing: 4) {
                            Text("\(l("chase.pane.back_subject")): \(analysis.backTranslationSubject)")
                                .font(.system(size: 11.5, weight: .semibold)).foregroundStyle(palette.inkSecondary).textSelection(.enabled)
                            Text(analysis.backTranslationBody)
                                .font(.system(size: 12)).lineSpacing(2.5).foregroundStyle(palette.inkPrimary).textSelection(.enabled)
                                .padding(8).frame(maxWidth: .infinity, alignment: .leading)
                                .background(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm).fill(palette.surfaceSubtle))
                        }
                        if !analysis.culturalNotes.isEmpty {
                            VStack(alignment: .leading, spacing: 4) {
                                Text(l("chase.pane.cultural_notes")).font(.system(size: 10.5, weight: .semibold)).foregroundStyle(palette.inkTertiary)
                                ForEach(Array(analysis.culturalNotes.enumerated()), id: \.offset) { _, note in
                                    HStack(alignment: .top, spacing: 5) {
                                        Image(systemName: "lightbulb.min").font(.system(size: 10, weight: .semibold)).foregroundStyle(palette.accentAi).padding(.top, 2)
                                        Text(note).font(.system(size: 11.5)).foregroundStyle(palette.inkSecondary).fixedSize(horizontal: false, vertical: true)
                                    }
                                }
                            }
                        }
                    }

                    factualVerificationSection
                }
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    private var factualVerificationSection: some View {
        let tokens = liveFactualChecks
        let missingCount = tokens.filter { !$0.preserved }.count

        return VStack(alignment: .leading, spacing: 5) {
            HStack(spacing: 6) {
                Text(l("chase.pane.factual_checks")).font(.system(size: 10.5, weight: .semibold)).foregroundStyle(palette.inkTertiary)
                if !tokens.isEmpty {
                    pillBadge(
                        text: missingCount == 0 ? lf("chase.pane.factual_all_ok", Int64(tokens.count)) : lf("chase.pane.factual_needs_check", Int64(missingCount)),
                        fg: missingCount == 0 ? palette.accentSuccess : palette.accentWarning,
                        bg: missingCount == 0 ? palette.accentSuccessSoft : palette.accentWarningSoft
                    )
                }
            }
            if tokens.isEmpty {
                Text(l("chase.pane.factual_none")).font(.system(size: 11)).foregroundStyle(palette.inkTertiary)
            } else {
                PlumeFlowLayout(horizontalSpacing: 5, verticalSpacing: 5) {
                    ForEach(tokens) { token in
                        let fg = token.preserved ? palette.accentSuccess : palette.accentWarning
                        let bg = token.preserved ? palette.accentSuccessSoft : palette.accentWarningSoft
                        HStack(spacing: 4) {
                            Image(systemName: token.preserved ? "checkmark.circle.fill" : "exclamationmark.triangle.fill").font(.system(size: 9.5, weight: .semibold))
                            Text("\(token.kind.localizedTitle(localeCode: localeCode)): \(token.value)").font(.system(size: 10.5, weight: .medium, design: .monospaced)).lineLimit(1)
                        }
                        .foregroundStyle(fg)
                        .padding(.horizontal, 6.5).padding(.vertical, 3)
                        .background(Capsule().fill(bg))
                        .help(token.preserved ? l("chase.factual.preserved") : l("chase.factual.missing"))
                    }
                }
            }
        }
    }

    // MARK: - Footer

    private var footerBar: some View {
        HStack(spacing: PlumeMetrics.space2) {
            PlumeSubtlePillButton(title: l("chase.action.extend_2d"), systemImage: "clock") {
                onExtendDays(2)
                showTransientToast(lf("chase.toast.extended", 2))
            }
            PlumeSubtlePillButton(title: l("chase.action.extend_1w"), systemImage: "calendar") {
                onExtendDays(7)
                showTransientToast(lf("chase.toast.extended", 7))
            }
            PlumeSubtlePillButton(title: l("chase.action.done"), systemImage: "checkmark.circle") {
                onDone()
                dismiss()
            }
            if let transientToast {
                pillBadge(text: transientToast, fg: palette.accentSuccess, bg: palette.accentSuccessSoft).transition(.opacity)
            }
            Spacer(minLength: PlumeMetrics.space2)
            PlumeSubtlePillButton(title: l("chase.action.copy"), systemImage: "doc.on.doc", isDisabled: editedBody.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty) {
                copyDraftToPasteboard()
            }
            PlumeSubtlePillButton(title: l("chase.action.open_compose"), systemImage: "paperplane.fill", prominentTint: palette.accentPrimary, isDisabled: editedBody.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty) {
                onOpenComposeDraft(editedSubject, editedBody, effectiveTargetLanguage.translationTargetLanguage)
                dismiss()
            }
        }
        .padding(.horizontal, PlumeMetrics.space4)
        .padding(.vertical, PlumeMetrics.space3)
        .background(palette.surfaceCard)
    }

    // MARK: - Helpers & Async Pipeline

    private func riskColor(for risk: FollowUpStallRisk) -> Color {
        switch risk {
        case .low: palette.accentSuccess
        case .medium: palette.accentWarning
        case .high: palette.accentDanger
        }
    }

    private func riskBadge(for risk: FollowUpStallRisk) -> some View {
        let bg: Color = switch risk {
        case .low: palette.accentSuccessSoft
        case .medium: palette.accentWarningSoft
        case .high: palette.accentDangerSoft
        }
        return HStack(spacing: 4) {
            Image(systemName: risk.systemImage).font(.system(size: 10, weight: .semibold))
            Text(risk.localizedTitle(localeCode: localeCode)).font(.system(size: 10.5, weight: .semibold))
        }
        .foregroundStyle(riskColor(for: risk))
        .padding(.horizontal, 7).padding(.vertical, 3)
        .background(Capsule().fill(bg))
    }

    private func pillBadge(text: String, fg: Color, bg: Color) -> some View {
        Text(text)
            .font(.system(size: 10.5, weight: .semibold)).foregroundStyle(fg).lineLimit(1)
            .padding(.horizontal, 7).padding(.vertical, 3)
            .background(Capsule().fill(bg))
            .fixedSize(horizontal: true, vertical: false)
    }

    private func hydrateAndLoad() async {
        if let selected = store.selectedDetail, selected.summary.id == message.id {
            hydratedDetail = selected
        } else if let fetched = try? await store.client.readMessage(id: message.id, allowRemote: false) {
            hydratedDetail = fetched
        }
        await loadAnalysis(forceRefresh: false)
    }

    private func triggerLoad(forceRefresh: Bool) {
        activeTask?.cancel()
        activeTask = Task { await loadAnalysis(forceRefresh: forceRefresh) }
    }

    private func loadAnalysis(forceRefresh: Bool) async {
        errorMessage = nil
        isAiDisabledError = false

        let resolvedTarget = effectiveTargetLanguage
        let cacheKey = FollowUpAiChaseEngine.cacheKey(
            messageId: message.id, strategy: selectedStrategy, targetLang: resolvedTarget, uiLocale: localeCode
        )

        if !forceRefresh,
           let cachedJson = try? await store.client.getTranslationCache(key: cacheKey),
           let cached = FollowUpAiChaseEngine.decodeCache(cachedJson) {
            applyAnalysis(cached)
            return
        }

        isLoading = true
        defer { isLoading = false }

        if isAiLive {
            let startedAt = Date()
            let instruction = FollowUpAiChaseEngine.buildPromptInstruction(
                message: message, detail: hydratedDetail, strategy: selectedStrategy,
                targetLanguage: resolvedTarget, detectedLanguage: detectedLanguage,
                uiLocaleCode: localeCode, senderHint: senderHint, ownAddresses: ownAddresses
            )
            do {
                let outputLang = resolvedTarget.translationTargetLanguage?.aiLanguageCode ?? resolvedTarget.rawValue
                let result = try await store.client.aiDraftReply(
                    messageId: message.id, instruction: instruction, outputLanguage: outputLang
                )
                guard !Task.isCancelled else { return }
                let elapsedMs = max(1, Int(Date().timeIntervalSince(startedAt) * 1000.0))
                let parsed = FollowUpAiChaseEngine.parseResponse(
                    rawText: result.body, sourceText: sourceText, message: message,
                    requestedStrategy: selectedStrategy, targetLanguage: resolvedTarget,
                    detectedLanguage: detectedLanguage, uiLocaleCode: localeCode, latencyMs: elapsedMs
                )
                applyAnalysis(parsed)
                if let encoded = FollowUpAiChaseEngine.encodeCache(parsed) {
                    try? await store.client.setTranslationCache(key: cacheKey, contentJson: encoded)
                }
            } catch {
                guard !Task.isCancelled else { return }
                errorMessage = lf("chase.error.generic", error.localizedDescription)
            }
        } else if isDemoActive {
            let demo = FollowUpAiChaseEngine.demoAnalysis(
                message: message, detail: hydratedDetail, strategy: selectedStrategy,
                requestedLanguage: selectedLanguage, uiLocaleCode: localeCode,
                senderHint: senderHint, ownAddresses: ownAddresses
            )
            guard !Task.isCancelled else { return }
            applyAnalysis(demo)
            if let encoded = FollowUpAiChaseEngine.encodeCache(demo) {
                try? await store.client.setTranslationCache(key: cacheKey, contentJson: encoded)
            }
        } else {
            isAiDisabledError = true
            errorMessage = l("chase.error.ai_disabled")
        }
    }

    private func applyAnalysis(_ result: FollowUpChaseAnalysis) {
        analysis = result
        editedSubject = result.targetSubject
        editedBody = result.targetBody
    }

    private func copyDraftToPasteboard() {
        let trimmedBody = editedBody.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmedBody.isEmpty else { return }
        NSPasteboard.general.clearContents()
        NSPasteboard.general.setString(trimmedBody, forType: .string)
        showTransientToast(l("chase.toast.copied"))
    }

    private func showTransientToast(_ text: String) {
        toastTask?.cancel()
        PlumeMotion.perform(PlumeMotion.snappy, reduceMotion: reduceMotion) { transientToast = text }
        toastTask = Task {
            try? await Task.sleep(for: .seconds(2.2))
            guard !Task.isCancelled else { return }
            PlumeMotion.perform(PlumeMotion.snappy, reduceMotion: reduceMotion) { transientToast = nil }
        }
    }
}
