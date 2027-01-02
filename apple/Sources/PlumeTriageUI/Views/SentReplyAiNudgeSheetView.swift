import AppKit
import PlumeAppCore
import PlumeClient
import PlumeModels
import PlumeTriageKit
import SwiftUI

/// Full Atelier studio sheet for Sent Reply Radar AI Ghosting Risk Audit &
/// 3-Angle Cross-Language Re-Engagement with Back-Translation and Fact Guard verification.
package struct SentReplyAiNudgeSheetView: View {
    @Bindable package var store: AppStore
    package let sentMessages: [MessageSummary]
    package let threadCounts: [String: Int]
    package let initialMessage: MessageSummary?
    package let initialPortfolioReport: SentReplyPortfolioReport?
    package let preferredLanguageResolver: ((String) -> String?)?
    package let onOpenDraft: (SentNudgeDraft) -> Void
    package let onTrack3Days: (MessageSummary) -> Void

    @Environment(\.dismiss) private var dismiss
    @Environment(\.plumePalette) private var palette
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    @State private var selectedMessageId: String? = nil
    @State private var selectedAngle: SentFollowUpAngle = .gentleValueAdd
    @State private var selectedTargetLanguage: SentReplyTargetLanguage = .auto
    @State private var selectedTone: SentReplyToneOption = .natural

    @State private var portfolioReport: SentReplyPortfolioReport? = nil
    @State private var nudgeResult: SentBilingualNudgeResult? = nil
    @State private var editedSubject: String = ""
    @State private var editedBody: String = ""
    @State private var backTranslatedSubject: String = ""
    @State private var backTranslatedBody: String = ""

    @State private var hydratedBodiesById: [String: String] = [:]
    @State private var isLoading: Bool = false
    @State private var isSyncingBackTranslation: Bool = false
    @State private var statusBanner: String? = nil
    @State private var transientToast: String? = nil

    @State private var loadTask: Task<Void, Never>? = nil
    @State private var backTranslateTask: Task<Void, Never>? = nil
    @State private var toastTask: Task<Void, Never>? = nil

    package init(
        store: AppStore,
        sentMessages: [MessageSummary],
        threadCounts: [String: Int],
        initialMessage: MessageSummary? = nil,
        initialPortfolioReport: SentReplyPortfolioReport? = nil,
        preferredLanguageResolver: ((String) -> String?)? = nil,
        onOpenDraft: @escaping (SentNudgeDraft) -> Void,
        onTrack3Days: @escaping (MessageSummary) -> Void
    ) {
        self.store = store
        self.sentMessages = sentMessages
        self.threadCounts = threadCounts
        self.initialMessage = initialMessage
        self.initialPortfolioReport = initialPortfolioReport
        self.preferredLanguageResolver = preferredLanguageResolver
        self.onOpenDraft = onOpenDraft
        self.onTrack3Days = onTrack3Days
    }

    private var localeCode: String { store.effectiveLocaleCode }
    private var isDemoActive: Bool { store.isDemoMode || store.launchDemoMode || CommandLine.arguments.contains("--demo") }
    private var isAiLive: Bool { !isDemoActive && store.settings.ai.enabled }
    private var ownAddresses: Set<String> {
        Set(store.accounts.map { $0.email.address.trimmingCharacters(in: .whitespacesAndNewlines).lowercased() })
    }

    private var candidateMessages: [MessageSummary] {
        let unanswered = sentMessages.filter {
            SentReplyRadarEngine.classify($0, threadCount: SentReplyRadarEngine.resolvedThreadCount(for: $0, threadCounts: threadCounts)) != .replied
        }
        return (unanswered.isEmpty ? sentMessages : unanswered).sorted {
            $0.dateTs != $1.dateTs ? $0.dateTs < $1.dateTs : $0.id < $1.id
        }
    }

    private var selectedMessage: MessageSummary? {
        if let selectedMessageId, let match = candidateMessages.first(where: { $0.id == selectedMessageId }) { return match }
        if let initialMessage, let match = candidateMessages.first(where: { $0.id == initialMessage.id }) { return match }
        if let topId = portfolioReport?.assessments.first?.messageId, let match = candidateMessages.first(where: { $0.id == topId }) { return match }
        return candidateMessages.first
    }

    private var selectedAssessment: SentReplyRiskAssessment? {
        guard let msg = selectedMessage else { return nil }
        return portfolioReport?.assessments.first(where: { $0.messageId == msg.id })
    }

    private var detectedLanguage: TranslationTargetLanguage {
        if let raw = selectedAssessment?.detectedLanguageCode { return TranslationTargetLanguage.from(code: raw) }
        guard let msg = selectedMessage else { return .en }
        let recipient = SentReplyAiStrategistEngine.resolveRecipient(for: msg, ownAddresses: ownAddresses)
        return SentReplyAiStrategistEngine.detectRecipientLanguage(
            subject: msg.subject,
            bodyOrSnippet: hydratedBodiesById[msg.id] ?? msg.snippet,
            recipientAddress: recipient.address,
            preferredLanguageHint: preferredLanguageResolver?(recipient.address)
        )
    }

    private var effectiveTargetLanguage: TranslationTargetLanguage {
        SentReplyAiStrategistEngine.resolveTargetLanguage(requested: selectedTargetLanguage, detected: detectedLanguage)
    }

    private var liveFactGuard: SentFactGuardReport {
        guard let msg = selectedMessage else { return .cleanEmpty }
        return SentReplyAiStrategistEngine.verifyFactGuard(
            sourceText: "\(msg.subject)\n\(hydratedBodiesById[msg.id] ?? msg.snippet)",
            generatedText: "\(editedSubject)\n\(editedBody)",
            glossary: TranslationGlossaryStore.shared.enabledEntries,
            localeCode: localeCode
        )
    }

    private func l(_ key: String) -> String { SentReplyAiStrategistL10n.string(key, localeCode: localeCode) }
    private func lf(_ key: String, _ args: CVarArg...) -> String {
        String(format: l(key), locale: Locale(identifier: SentReplyAiStrategistL10n.resolvedLocaleCode(from: localeCode)), arguments: args)
    }

    package var body: some View {
        VStack(spacing: 0) {
            headerBar
            Rectangle().fill(palette.borderSubtle).frame(height: 1)
            if candidateMessages.isEmpty {
                emptyStateView
            } else {
                VStack(alignment: .leading, spacing: PlumeMetrics.space3) {
                    messageSelectorAndDiagnosisCard
                    controlsRow
                    if let statusBanner { bannerNotice(statusBanner) }
                    bilingualEditorSplit
                }
                .padding(PlumeMetrics.space4)
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
                .background(palette.canvasDetail)
            }
            Rectangle().fill(palette.borderSubtle).frame(height: 1)
            footerBar
        }
        .frame(width: 780, height: 610)
        .background(palette.canvasDetail)
        .task { await bootstrapStudio() }
        .onDisappear { loadTask?.cancel(); backTranslateTask?.cancel(); toastTask?.cancel() }
    }

    // MARK: - Header

    private var headerBar: some View {
        HStack(spacing: PlumeMetrics.space3) {
            ZStack {
                PlumeMetrics.roundedShape(PlumeMetrics.radiusSm + 1)
                    .fill(palette.accentAiSoft)
                    .overlay(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm + 1).strokeBorder(palette.accentAi.opacity(palette.isDark ? 0.36 : 0.24), lineWidth: 1))
                Image(systemName: "sparkles").font(.system(size: 13, weight: .semibold)).foregroundStyle(palette.accentAi)
            }
            .frame(width: 30, height: 30)

            VStack(alignment: .leading, spacing: 2) {
                HStack(spacing: 6) {
                    Text(l("sent_ai.studio.title")).plumeFont(PlumeTypography.cardTitle).foregroundStyle(palette.inkPrimary).lineLimit(1)
                    if let nudgeResult { modeSourcePill(for: nudgeResult) }
                }
                Text(l("sent_ai.studio.subtitle")).plumeFont(PlumeTypography.timestamp).foregroundStyle(palette.inkSecondary).lineLimit(1)
            }

            Spacer(minLength: PlumeMetrics.space2)

            PlumeSubtlePillButton(title: l("sent_ai.studio.copy_markdown"), systemImage: "doc.plaintext", isDisabled: selectedMessage == nil) {
                copyMarkdownBriefing()
            }
            PlumeIconButton(systemImage: "arrow.clockwise", isDisabled: isLoading || selectedMessage == nil, size: 26, iconSize: 11.5, helpText: l("sent_ai.studio.refresh_help"), accessibilityLabelText: l("sent_ai.studio.refresh_help")) {
                triggerNudgeLoad(forceRefresh: true)
            }
            PlumeIconButton(systemImage: "xmark", size: 26, iconSize: 11, helpText: l("sent_ai.studio.close"), accessibilityLabelText: l("sent_ai.studio.close")) {
                dismiss()
            }
        }
        .padding(.horizontal, PlumeMetrics.space4)
        .padding(.vertical, PlumeMetrics.space3)
        .background(palette.surfaceCard)
    }

    @ViewBuilder
    private func modeSourcePill(for result: SentBilingualNudgeResult) -> some View {
        if result.isDemo {
            pillBadge(l("sent_ai.drawer.demo_badge"), fg: palette.accentAi, bg: palette.accentAiSoft)
        } else if result.fromCache {
            pillBadge(l("sent_ai.drawer.cached_badge"), fg: palette.inkSecondary, bg: palette.surfaceSubtle)
        } else if result.usedLiveAi {
            pillBadge(l("sent_ai.drawer.live_badge"), fg: palette.accentSuccess, bg: palette.accentSuccessSoft)
        } else {
            pillBadge(l("sent_ai.drawer.local_badge"), fg: palette.accentWarning, bg: palette.accentWarningSoft)
        }
    }

    // MARK: - Stalled Thread Selector & Diagnosis Card

    @ViewBuilder
    private var messageSelectorAndDiagnosisCard: some View {
        if let msg = selectedMessage {
            let assessment = selectedAssessment
            let riskLevel = assessment?.riskLevel ?? .medium
            let riskColors = riskStyle(riskLevel)
            let recipient = SentReplyAiStrategistEngine.resolveRecipient(for: msg, ownAddresses: ownAddresses)

            PlumeGlassCard(cornerRadius: PlumeMetrics.radiusMd, padding: EdgeInsets(top: 10, leading: 12, bottom: 10, trailing: 12), elevation: .flat, accentBarColor: riskColors.fg, borderColor: palette.borderSubtle) {
                VStack(alignment: .leading, spacing: 7) {
                    HStack(spacing: 8) {
                        Menu {
                            ForEach(candidateMessages) { candidate in
                                Button {
                                    guard selectedMessage?.id != candidate.id else { return }
                                    selectedMessageId = candidate.id
                                    if let matchedAngle = portfolioReport?.assessments.first(where: { $0.messageId == candidate.id })?.recommendedAngle {
                                        selectedAngle = matchedAngle
                                    }
                                    triggerNudgeLoad(forceRefresh: false)
                                } label: {
                                    let rec = SentReplyAiStrategistEngine.resolveRecipient(for: candidate, ownAddresses: ownAddresses)
                                    HStack {
                                        Text("\(rec.displayLabel) — \(candidate.subject)")
                                        if candidate.id == msg.id { Image(systemName: "checkmark") }
                                    }
                                }
                            }
                        } label: {
                            HStack(spacing: 6) {
                                Text(l("sent_ai.studio.message_picker")).font(.system(size: 10.5, weight: .semibold)).foregroundStyle(palette.inkTertiary)
                                Text("\(recipient.displayLabel) · \(msg.subject)").font(.system(size: 12, weight: .semibold)).foregroundStyle(palette.inkPrimary).lineLimit(1).truncationMode(.tail)
                                Image(systemName: "chevron.down").font(.system(size: 9, weight: .semibold)).foregroundStyle(palette.inkTertiary)
                            }
                            .padding(.horizontal, 8).padding(.vertical, 4)
                            .background(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm).fill(palette.surfaceSubtle))
                            .overlay(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm).strokeBorder(palette.borderSubtle, lineWidth: 1))
                        }
                        .menuStyle(.borderlessButton)

                        Spacer(minLength: 4)
                        riskBadge(riskLevel)
                        if let assessment {
                            let waitText = assessment.hoursWaiting >= 48
                                ? lf("sent_ai.drawer.wait_days", Int64(max(1, assessment.hoursWaiting / 24)))
                                : lf("sent_ai.drawer.wait_hours", Int64(max(1, assessment.hoursWaiting)))
                            pillBadge(waitText, fg: palette.inkSecondary, bg: palette.surfaceSubtle)
                        }
                    }

                    PlumeFlowLayout(horizontalSpacing: 5, verticalSpacing: 4) {
                        if let assessment {
                            pillBadge(assessment.stallCause.localizedTitle(localeCode: localeCode), fg: riskColors.fg, bg: riskColors.bg)
                        }
                        pillBadge(lf("sent_ai.studio.detected_lang", detectedLanguage.nativeName), fg: palette.accentPrimary, bg: palette.accentPrimarySoft)
                        if let hint = assessment?.preferredHintLanguageCode, !hint.isEmpty {
                            pillBadge(lf("sent_ai.studio.hint_lang", TranslationTargetLanguage.from(code: hint).nativeName), fg: palette.accentAi, bg: palette.accentAiSoft)
                        }
                        if let assessment {
                            ForEach(assessment.structuralSignals) { pillBadge($0.label, fg: palette.inkSecondary, bg: palette.surfaceSubtle) }
                            if assessment.recommendedAngle != selectedAngle {
                                Button {
                                    PlumeMotion.perform(PlumeMotion.snappy, reduceMotion: reduceMotion) { selectedAngle = assessment.recommendedAngle }
                                    triggerNudgeLoad(forceRefresh: false)
                                } label: {
                                    HStack(spacing: 4) {
                                        Text(lf("sent_ai.studio.recommended_angle", assessment.recommendedAngle.localizedTitle(localeCode: localeCode)))
                                        Text("· \(l("sent_ai.studio.apply_angle"))").fontWeight(.bold)
                                    }
                                    .font(.system(size: 10, weight: .semibold)).foregroundStyle(palette.accentAi)
                                    .padding(.horizontal, 7).padding(.vertical, 2.5).background(Capsule().fill(palette.accentAiSoft))
                                }
                                .buttonStyle(PlumePressButtonStyle()).focusEffectDisabled()
                            }
                        }
                    }

                    if let explanation = assessment?.bilingualExplanation, !explanation.isEmpty {
                        Text(explanation).font(.system(size: 11.5)).foregroundStyle(palette.inkSecondary).lineLimit(2).fixedSize(horizontal: false, vertical: true)
                    }
                }
            }
        }
    }

    // MARK: - 3-Angle & Language / Tone Controls

    private var controlsRow: some View {
        VStack(alignment: .leading, spacing: 7) {
            HStack(spacing: 6) {
                ForEach(SentFollowUpAngle.allCases) { angle in
                    let isSelected = selectedAngle == angle
                    Button {
                        guard selectedAngle != angle else { return }
                        PlumeMotion.perform(PlumeMotion.snappy, reduceMotion: reduceMotion) { selectedAngle = angle }
                        triggerNudgeLoad(forceRefresh: false)
                    } label: {
                        HStack(spacing: 5) {
                            Image(systemName: angle.systemImage).font(.system(size: 10.5, weight: .semibold))
                            Text(angle.localizedTitle(localeCode: localeCode)).font(.system(size: 11, weight: isSelected ? .semibold : .medium)).lineLimit(1)
                        }
                        .foregroundStyle(isSelected ? palette.inkPrimary : palette.inkSecondary)
                        .frame(maxWidth: .infinity).padding(.horizontal, 8).padding(.vertical, 6)
                        .background(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm).fill(isSelected ? palette.surfaceCardElevated : palette.surfaceSubtle))
                        .overlay(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm).strokeBorder(isSelected ? palette.accentAi.opacity(palette.isDark ? 0.55 : 0.42) : palette.borderSubtle, lineWidth: 1))
                    }
                    .buttonStyle(PlumePressButtonStyle()).focusEffectDisabled().help(angle.localizedSubtitle(localeCode: localeCode))
                }
            }

            HStack(spacing: 8) {
                languageMenu
                toneMenu
                let glossaryCount = TranslationGlossaryStore.shared.enabledCount
                if glossaryCount > 0 {
                    pillBadge(lf("sent_ai.studio.glossary_active", Int64(glossaryCount)), fg: palette.accentPrimary, bg: palette.accentPrimarySoft)
                }
                Spacer(minLength: 4)
                if let window = nudgeResult?.recommendedSendWindow, !window.isEmpty {
                    Text(lf("sent_ai.studio.recommended_window", window)).font(.system(size: 10.5, weight: .medium)).foregroundStyle(palette.inkTertiary).lineLimit(1)
                }
            }
        }
    }

    private var languageMenu: some View {
        Menu {
            ForEach(SentReplyTargetLanguage.allCases) { lang in
                Button {
                    guard selectedTargetLanguage != lang else { return }
                    selectedTargetLanguage = lang
                    triggerNudgeLoad(forceRefresh: false)
                } label: {
                    HStack {
                        Text(lang.localizedTitle(localeCode: localeCode))
                        if selectedTargetLanguage == lang { Image(systemName: "checkmark") }
                    }
                }
            }
        } label: {
            HStack(spacing: 5) {
                Image(systemName: "globe").font(.system(size: 10.5, weight: .semibold)).foregroundStyle(palette.accentPrimary)
                Text(selectedTargetLanguage == .auto ? "\(effectiveTargetLanguage.nativeName) · \(l("sent_ai.lang.auto"))" : selectedTargetLanguage.nativeName)
                    .font(.system(size: 11, weight: .medium)).foregroundStyle(palette.inkPrimary).lineLimit(1)
                Image(systemName: "chevron.down").font(.system(size: 8.5, weight: .semibold)).foregroundStyle(palette.inkTertiary)
            }
            .padding(.horizontal, 8).padding(.vertical, 4.5)
            .background(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm).fill(palette.surfaceSubtle))
            .overlay(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm).strokeBorder(palette.borderSubtle, lineWidth: 1))
        }
        .menuStyle(.borderlessButton).fixedSize(horizontal: true, vertical: false).help(l("sent_ai.studio.target_lang"))
    }

    private var toneMenu: some View {
        Menu {
            ForEach(SentReplyToneOption.allCases) { tone in
                Button {
                    guard selectedTone != tone else { return }
                    selectedTone = tone
                    triggerNudgeLoad(forceRefresh: false)
                } label: {
                    HStack {
                        Text(tone.localizedTitle(localeCode: localeCode))
                        if selectedTone == tone { Image(systemName: "checkmark") }
                    }
                }
            }
        } label: {
            HStack(spacing: 5) {
                Image(systemName: selectedTone.systemImage).font(.system(size: 10.5, weight: .semibold)).foregroundStyle(palette.accentAi)
                Text("\(l("sent_ai.studio.tone")): \(selectedTone.localizedTitle(localeCode: localeCode))")
                    .font(.system(size: 11, weight: .medium)).foregroundStyle(palette.inkPrimary).lineLimit(1)
                Image(systemName: "chevron.down").font(.system(size: 8.5, weight: .semibold)).foregroundStyle(palette.inkTertiary)
            }
            .padding(.horizontal, 8).padding(.vertical, 4.5)
            .background(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm).fill(palette.surfaceSubtle))
            .overlay(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm).strokeBorder(palette.borderSubtle, lineWidth: 1))
        }
        .menuStyle(.borderlessButton).fixedSize(horizontal: true, vertical: false)
    }

    // MARK: - Side-by-Side Target Draft & Back-Translation Verification

    @ViewBuilder
    private var bilingualEditorSplit: some View {
        if isLoading && nudgeResult == nil {
            PlumeGlassCard(elevation: .flat) {
                VStack(spacing: PlumeMetrics.space2) {
                    ProgressView().controlSize(.regular)
                    Text(l("sent_ai.studio.loading_draft")).plumeFont(PlumeTypography.caption).foregroundStyle(palette.inkSecondary)
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            }
        } else {
            HStack(alignment: .top, spacing: PlumeMetrics.space3) {
                targetDraftPane
                backTranslationPane
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .opacity(isLoading ? 0.68 : 1.0)
            .overlay(alignment: .topTrailing) { if isLoading { ProgressView().controlSize(.small).padding(8) } }
        }
    }

    private var targetDraftPane: some View {
        PlumeGlassCard(cornerRadius: PlumeMetrics.radiusMd, padding: EdgeInsets(top: 10, leading: 12, bottom: 10, trailing: 12), elevation: .card) {
            VStack(alignment: .leading, spacing: 8) {
                HStack(spacing: 6) {
                    Text(l("sent_ai.studio.target_pane")).plumeFont(PlumeTypography.sectionHeader).foregroundStyle(palette.inkPrimary)
                    pillBadge(effectiveTargetLanguage.nativeName, fg: palette.accentPrimary, bg: palette.accentPrimarySoft)
                    Spacer()
                    Text(l("sent_ai.studio.target_editable")).font(.system(size: 10, weight: .medium)).foregroundStyle(palette.inkTertiary)
                }
                VStack(alignment: .leading, spacing: 3) {
                    Text(l("sent_ai.studio.subject_label")).font(.system(size: 10, weight: .semibold)).foregroundStyle(palette.inkTertiary)
                    TextField("", text: $editedSubject)
                        .textFieldStyle(.plain).font(.system(size: 12, weight: .medium)).foregroundStyle(palette.inkPrimary)
                        .padding(.horizontal, 8).padding(.vertical, 5)
                        .background(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm).fill(palette.surfaceSubtle))
                        .overlay(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm).strokeBorder(palette.borderSubtle, lineWidth: 1))
                }
                VStack(alignment: .leading, spacing: 3) {
                    Text(l("sent_ai.studio.body_label")).font(.system(size: 10, weight: .semibold)).foregroundStyle(palette.inkTertiary)
                    TextEditor(text: $editedBody)
                        .font(.system(size: 12)).foregroundStyle(palette.inkPrimary).scrollContentBackground(.hidden).padding(6)
                        .background(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm).fill(palette.surfaceSubtle))
                        .overlay(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm).strokeBorder(palette.borderSubtle, lineWidth: 1))
                }
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    private var backTranslationPane: some View {
        PlumeGlassCard(cornerRadius: PlumeMetrics.radiusMd, padding: EdgeInsets(top: 10, leading: 12, bottom: 10, trailing: 12), elevation: .flat) {
            ScrollView {
                VStack(alignment: .leading, spacing: 9) {
                    HStack(spacing: 6) {
                        Text(l("sent_ai.studio.back_pane")).plumeFont(PlumeTypography.sectionHeader).foregroundStyle(palette.inkPrimary)
                        Spacer(minLength: 4)
                        PlumeSubtlePillButton(
                            title: l("sent_ai.studio.sync_back"), systemImage: "arrow.triangle.2.circlepath",
                            horizontalPadding: 7, isLoading: isSyncingBackTranslation,
                            isDisabled: editedBody.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
                        ) { syncBackTranslation() }
                    }
                    Text(l("sent_ai.studio.back_hint")).font(.system(size: 10.5)).foregroundStyle(palette.inkTertiary)

                    VStack(alignment: .leading, spacing: 4) {
                        Text("\(l("sent_ai.studio.subject_label")): \(backTranslatedSubject)")
                            .font(.system(size: 11.5, weight: .semibold)).foregroundStyle(palette.inkSecondary).textSelection(.enabled)
                        Text(backTranslatedBody)
                            .font(.system(size: 11.5)).lineSpacing(2.5).foregroundStyle(palette.inkPrimary).textSelection(.enabled)
                            .padding(8).frame(maxWidth: .infinity, alignment: .leading)
                            .background(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm).fill(palette.surfaceSubtle))
                    }

                    if let etiquette = nudgeResult?.culturalEtiquetteNote, !etiquette.isEmpty {
                        VStack(alignment: .leading, spacing: 4) {
                            HStack(spacing: 4) {
                                Image(systemName: "lightbulb.min.fill").font(.system(size: 10, weight: .semibold)).foregroundStyle(palette.accentAi)
                                Text(l("sent_ai.studio.etiquette_title")).font(.system(size: 10.5, weight: .semibold)).foregroundStyle(palette.inkTertiary)
                            }
                            Text(etiquette).font(.system(size: 11.5)).foregroundStyle(palette.inkSecondary).fixedSize(horizontal: false, vertical: true)
                        }
                        .padding(8).frame(maxWidth: .infinity, alignment: .leading)
                        .background(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm).fill(palette.accentAiSoft.opacity(palette.isDark ? 0.45 : 0.6)))
                    }
                    factGuardSection
                }
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    private var factGuardSection: some View {
        let guardReport = liveFactGuard
        let allTokens = guardReport.preservedTokens + guardReport.missingTokens

        return VStack(alignment: .leading, spacing: 5) {
            HStack(spacing: 6) {
                Text(l("sent_ai.studio.fact_guard_title")).font(.system(size: 10.5, weight: .semibold)).foregroundStyle(palette.inkTertiary)
                pillBadge(guardReport.summaryText, fg: guardReport.isClean ? palette.accentSuccess : palette.accentWarning, bg: guardReport.isClean ? palette.accentSuccessSoft : palette.accentWarningSoft)
            }
            if !allTokens.isEmpty {
                PlumeFlowLayout(horizontalSpacing: 5, verticalSpacing: 4) {
                    ForEach(allTokens) { token in
                        let fg = token.preserved ? palette.accentSuccess : palette.accentWarning
                        let bg = token.preserved ? palette.accentSuccessSoft : palette.accentWarningSoft
                        HStack(spacing: 3.5) {
                            Image(systemName: token.preserved ? "checkmark.circle.fill" : "exclamationmark.triangle.fill").font(.system(size: 9, weight: .semibold))
                            Text("\(token.kind.localizedTitle(localeCode: localeCode)): \(token.value)").font(.system(size: 10, weight: .medium, design: .monospaced)).lineLimit(1)
                        }
                        .foregroundStyle(fg).padding(.horizontal, 6).padding(.vertical, 2.5).background(Capsule().fill(bg))
                        .help(token.preserved ? l("sent_ai.studio.fact_guard_preserved") : l("sent_ai.studio.fact_guard_missing"))
                    }
                }
            }
        }
    }

    // MARK: - Footer & Empty State

    private var emptyStateView: some View {
        VStack(spacing: PlumeMetrics.space3) {
            Image(systemName: "checkmark.circle").font(.system(size: 28, weight: .medium)).foregroundStyle(palette.accentSuccess)
            Text(l("sent_ai.studio.no_unanswered")).plumeFont(PlumeTypography.cardTitle).foregroundStyle(palette.inkSecondary)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity).background(palette.canvasDetail)
    }

    private var footerBar: some View {
        HStack(spacing: PlumeMetrics.space2) {
            if let msg = selectedMessage {
                PlumeSubtlePillButton(title: l("sent_ai.action.track_3d"), systemImage: "bell.badge") {
                    onTrack3Days(msg)
                    showToast(l("sent_ai.toast.tracked_3d"))
                }
            }
            if let transientToast {
                pillBadge(transientToast, fg: palette.accentSuccess, bg: palette.accentSuccessSoft).transition(.opacity)
            }
            Spacer(minLength: PlumeMetrics.space2)
            PlumeSubtlePillButton(title: l("sent_ai.action.copy_bilingual"), systemImage: "doc.on.doc", isDisabled: editedBody.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty) {
                copyBilingualNudge()
            }
            PlumeSubtlePillButton(
                title: l("sent_ai.action.open_compose"), systemImage: "paperplane.fill", prominentTint: palette.accentPrimary,
                isDisabled: selectedMessage == nil || editedBody.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
            ) {
                guard let msg = selectedMessage else { return }
                let recipient = SentReplyAiStrategistEngine.resolveRecipient(for: msg, ownAddresses: ownAddresses)
                onOpenDraft(SentNudgeDraft(
                    subject: editedSubject.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ? msg.subject : editedSubject,
                    body: editedBody, recipientAddress: recipient.address, recipientDisplayName: recipient.displayLabel, inReplyTo: msg.messageIdHeader
                ))
                dismiss()
            }
        }
        .padding(.horizontal, PlumeMetrics.space4).padding(.vertical, PlumeMetrics.space3).background(palette.surfaceCard)
    }

    // MARK: - Async Live AI + SQLite Cache Pipeline

    private func bootstrapStudio() async {
        store.configureTranslationGlossaryForCurrentMode()
        if let initialPortfolioReport {
            portfolioReport = initialPortfolioReport
        } else if isDemoActive {
            portfolioReport = SentReplyAiStrategistEngine.demoPortfolioReport(
                messages: sentMessages, threadCounts: threadCounts, localeCode: localeCode, glossaryCount: TranslationGlossaryStore.shared.enabledCount
            )
        } else {
            var hints: [String: String] = [:]
            if let preferredLanguageResolver {
                for msg in sentMessages {
                    let rec = SentReplyAiStrategistEngine.resolveRecipient(for: msg, ownAddresses: ownAddresses)
                    if let hint = preferredLanguageResolver(rec.address) {
                        hints[rec.address.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()] = hint
                    }
                }
            }
            portfolioReport = SentReplyAiStrategistEngine.analyzePortfolioLocally(
                messages: sentMessages, threadCounts: threadCounts, preferredLanguagesByAddress: hints,
                localeCode: localeCode, glossaryCount: TranslationGlossaryStore.shared.enabledCount, isDemo: false
            )
        }

        if let initialMessage, candidateMessages.contains(where: { $0.id == initialMessage.id }) {
            selectedMessageId = initialMessage.id
        } else {
            selectedMessageId = portfolioReport?.assessments.first?.messageId ?? candidateMessages.first?.id
        }
        if let recommended = selectedAssessment?.recommendedAngle { selectedAngle = recommended }
        await loadNudge(forceRefresh: false)
    }

    private func triggerNudgeLoad(forceRefresh: Bool) {
        loadTask?.cancel()
        loadTask = Task { @MainActor in await loadNudge(forceRefresh: forceRefresh) }
    }

    @MainActor
    private func loadNudge(forceRefresh: Bool) async {
        guard let msg = selectedMessage else { return }
        statusBanner = nil
        store.configureTranslationGlossaryForCurrentMode()
        let glossaryEntries = TranslationGlossaryStore.shared.enabledEntries
        let glossaryFp = TranslationGlossaryStore.shared.glossaryFingerprint
        let targetLang = effectiveTargetLanguage
        let uiLang = TranslationTargetLanguage.from(code: localeCode)

        let cacheKey = SentReplyAiStrategistEngine.cacheKey(parts: [
            "nudge", msg.id, selectedAngle.rawValue, selectedTone.rawValue,
            targetLang.rawValue, SentReplyAiStrategistL10n.resolvedLocaleCode(from: localeCode), glossaryFp
        ])

        if !forceRefresh, !isDemoActive,
           let cachedJson = try? await store.client.getTranslationCache(key: cacheKey),
           var cached = SentReplyAiStrategistEngine.decodeCache(cachedJson, as: SentBilingualNudgeResult.self) {
            guard !Task.isCancelled else { return }
            cached.fromCache = true
            applyNudge(cached)
            return
        }

        isLoading = true
        defer { isLoading = false }

        if hydratedBodiesById[msg.id] == nil {
            if let selected = store.selectedDetail, selected.summary.id == msg.id {
                hydratedBodiesById[msg.id] = selected.textBody
            } else if let detail = try? await store.client.readMessage(id: msg.id, allowRemote: false) {
                hydratedBodiesById[msg.id] = detail.textBody
            }
        }
        guard !Task.isCancelled else { return }

        let bodyText = hydratedBodiesById[msg.id] ?? ""
        let sourceText = "\(msg.subject)\n\(bodyText.isEmpty ? msg.snippet : bodyText)"

        if isAiLive {
            let startedAt = Date()
            let prompt = SentReplyAiStrategistEngine.buildNudgePrompt(
                message: msg, bodyText: bodyText, angle: selectedAngle, tone: selectedTone,
                targetLanguage: targetLang, glossary: glossaryEntries, uiLocale: localeCode
            )
            do {
                let draftRes = try await store.client.aiDraftReply(messageId: msg.id, instruction: prompt, outputLanguage: targetLang.aiLanguageCode)
                guard !Task.isCancelled else { return }
                let elapsedMs = max(1, Int(Date().timeIntervalSince(startedAt) * 1000.0))
                var parsed = SentReplyAiStrategistEngine.parseNudgeResponse(
                    rawText: draftRes.body, message: msg, sourceText: sourceText, angle: selectedAngle, tone: selectedTone,
                    detectedLanguage: detectedLanguage, targetLanguage: targetLang, glossary: glossaryEntries, uiLocale: localeCode, latencyMs: elapsedMs
                )
                if targetLang != uiLang && (parsed.backTranslationBody.isEmpty || parsed.backTranslationBody == parsed.targetBody) {
                    let glossaryParams = SentReplyAiStrategistEngine.buildGlossaryParams(from: glossaryEntries)
                    if let tr = try? await store.client.aiTranslateText(
                        subject: parsed.targetSubject, body: parsed.targetBody, targetLanguage: uiLang.aiLanguageCode,
                        tone: selectedTone.aiTranslationTone, glossary: glossaryParams
                    ), !Task.isCancelled {
                        parsed = SentBilingualNudgeResult(
                            messageId: parsed.messageId, angle: parsed.angle, tone: parsed.tone,
                            detectedRecipientLanguage: parsed.detectedRecipientLanguage, resolvedTargetLanguage: parsed.resolvedTargetLanguage,
                            targetSubject: parsed.targetSubject, targetBody: parsed.targetBody,
                            backTranslationSubject: tr.translatedSubject.isEmpty ? parsed.targetSubject : tr.translatedSubject,
                            backTranslationBody: tr.translatedBody.isEmpty ? parsed.backTranslationBody : tr.translatedBody,
                            culturalEtiquetteNote: parsed.culturalEtiquetteNote, recommendedSendWindow: parsed.recommendedSendWindow,
                            factGuard: parsed.factGuard, glossaryAppliedCount: parsed.glossaryAppliedCount,
                            usedLiveAi: parsed.usedLiveAi, fromCache: false, isDemo: false, latencyMs: parsed.latencyMs
                        )
                    }
                }
                applyNudge(parsed)
                if let encoded = SentReplyAiStrategistEngine.encodeCache(parsed, isDemo: false, usedLiveAi: parsed.usedLiveAi) {
                    try? await store.client.setTranslationCache(key: cacheKey, contentJson: encoded)
                }
                return
            } catch {
                guard !Task.isCancelled else { return }
                statusBanner = lf("sent_ai.studio.error_prefix", error.localizedDescription)
            }
        } else if !isDemoActive {
            statusBanner = l("sent_ai.studio.error_ai_disabled")
        }

        applyNudge(SentReplyAiStrategistEngine.demoNudgeResult(
            for: msg, bodyText: bodyText, angle: selectedAngle, tone: selectedTone,
            targetLanguage: targetLang, detectedLanguage: detectedLanguage, glossary: glossaryEntries,
            localeCode: localeCode, isDemo: isDemoActive
        ))
    }

    private func syncBackTranslation() {
        backTranslateTask?.cancel()
        let subjectSnap = editedSubject, bodySnap = editedBody, toneSnap = selectedTone
        let uiLang = TranslationTargetLanguage.from(code: localeCode)

        backTranslateTask = Task { @MainActor in
            isSyncingBackTranslation = true
            defer { isSyncingBackTranslation = false }
            store.configureTranslationGlossaryForCurrentMode()
            let glossaryParams = SentReplyAiStrategistEngine.buildGlossaryParams(from: TranslationGlossaryStore.shared.enabledEntries)

            if isAiLive,
               let tr = try? await store.client.aiTranslateText(
                   subject: subjectSnap, body: bodySnap, targetLanguage: uiLang.aiLanguageCode,
                   tone: toneSnap.aiTranslationTone, glossary: glossaryParams
               ), !Task.isCancelled {
                backTranslatedSubject = tr.translatedSubject.isEmpty ? subjectSnap : tr.translatedSubject
                backTranslatedBody = tr.translatedBody.isEmpty ? bodySnap : tr.translatedBody
                showToast(l("sent_ai.toast.back_synced"))
                return
            }
            if let msg = selectedMessage {
                let local = SentReplyAiStrategistEngine.demoNudgeResult(
                    for: msg, bodyText: hydratedBodiesById[msg.id] ?? "", angle: selectedAngle, tone: toneSnap,
                    targetLanguage: effectiveTargetLanguage, detectedLanguage: detectedLanguage,
                    glossary: TranslationGlossaryStore.shared.enabledEntries, localeCode: localeCode, isDemo: isDemoActive
                )
                backTranslatedSubject = subjectSnap
                backTranslatedBody = bodySnap == local.targetBody ? local.backTranslationBody : "\(local.backTranslationBody)\n[\(bodySnap)]"
                showToast(l("sent_ai.toast.back_synced"))
            }
        }
    }

    private func applyNudge(_ result: SentBilingualNudgeResult) {
        nudgeResult = result
        editedSubject = result.targetSubject
        editedBody = result.targetBody
        backTranslatedSubject = result.backTranslationSubject
        backTranslatedBody = result.backTranslationBody
    }

    private func copyBilingualNudge() {
        let combined = "\(l("sent_ai.studio.subject_label")): \(editedSubject)\n\n\(editedBody)\n\n---\n\(l("sent_ai.studio.back_pane")) (\(backTranslatedSubject)):\n\(backTranslatedBody)"
        NSPasteboard.general.clearContents(); NSPasteboard.general.setString(combined, forType: .string)
        showToast(l("sent_ai.toast.copied_nudge"))
    }

    private func copyMarkdownBriefing() {
        let md = SentReplyAiStrategistEngine.exportMarkdown(report: portfolioReport, nudge: nudgeResult, localeCode: localeCode)
        NSPasteboard.general.clearContents(); NSPasteboard.general.setString(md, forType: .string)
        showToast(l("sent_ai.toast.copied_markdown"))
    }

    private func showToast(_ text: String) {
        toastTask?.cancel()
        PlumeMotion.perform(PlumeMotion.snappy, reduceMotion: reduceMotion) { transientToast = text }
        toastTask = Task {
            try? await Task.sleep(for: .seconds(2.2))
            guard !Task.isCancelled else { return }
            PlumeMotion.perform(PlumeMotion.snappy, reduceMotion: reduceMotion) { transientToast = nil }
        }
    }

    private func bannerNotice(_ text: String) -> some View {
        HStack(spacing: 6) {
            Image(systemName: "info.circle.fill").font(.system(size: 11, weight: .semibold)).foregroundStyle(palette.accentWarning)
            Text(text).font(.system(size: 11)).foregroundStyle(palette.inkSecondary).lineLimit(1).truncationMode(.tail)
            Spacer(minLength: 0)
        }
        .padding(.horizontal, 9).padding(.vertical, 5)
        .background(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm).fill(palette.accentWarningSoft))
    }

    private func riskBadge(_ level: SentGhostingRiskLevel) -> some View {
        let colors = riskStyle(level)
        return HStack(spacing: 4) {
            Image(systemName: level.systemImage).font(.system(size: 10, weight: .semibold))
            Text(level.localizedTitle(localeCode: localeCode)).font(.system(size: 10.5, weight: .semibold))
        }
        .foregroundStyle(colors.fg).padding(.horizontal, 7).padding(.vertical, 3).background(Capsule().fill(colors.bg))
    }

    private func riskStyle(_ level: SentGhostingRiskLevel) -> (fg: Color, bg: Color) {
        switch level {
        case .critical: (palette.accentDanger, palette.accentDangerSoft)
        case .high: (palette.accentWarning, palette.accentWarningSoft)
        case .medium: (palette.accentPrimary, palette.accentPrimarySoft)
        case .low: (palette.accentSuccess, palette.accentSuccessSoft)
        }
    }

    private func pillBadge(_ text: String, fg: Color, bg: Color) -> some View {
        Text(text).font(.system(size: 10, weight: .semibold)).foregroundStyle(fg).lineLimit(1)
            .padding(.horizontal, 7).padding(.vertical, 2.5).background(Capsule().fill(bg)).fixedSize(horizontal: true, vertical: false)
    }
}
