import AppKit
import PlumeAppCore
import PlumeClient
import PlumeModels
import PlumeProductivityKit
import SwiftUI

/// Full Atelier studio sheet for inspecting cross-timezone landing windows,
/// bilingual back-translation verification, Fact Guard preservation, and live streaming last-mile rewrites.
package struct ScheduledOutboxAiStudioSheetView: View {
    @Bindable package var store: AppStore
    package let item: OutboxItem
    package let payload: ScheduledOutboxPayloadSnapshot
    package let report: ScheduledPreflightReport
    package let onPullBackToCompose: @MainActor (ScheduledOutboxPayloadSnapshot, String, String) async -> Void

    @Environment(\.dismiss) private var dismiss
    @Environment(\.openSettings) private var openSettings
    @Environment(\.plumePalette) private var palette
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    @State private var selectedGoal: ScheduledRewriteGoal
    @State private var targetLanguage: TranslationTargetLanguage
    @State private var rewriteResult: ScheduledRewriteResult? = nil
    @State private var streamingSubject: String = ""
    @State private var streamingBody: String = ""
    @State private var isStreamingRewrite: Bool = false
    @State private var isBackTranslating: Bool = false
    @State private var isPullingToCompose: Bool = false
    @State private var errorMessage: String? = nil
    @State private var activeStreamId: String? = nil
    @State private var rewriteTask: Task<Void, Never>? = nil
    @State private var backTranslateTask: Task<Void, Never>? = nil

    package init(
        store: AppStore, item: OutboxItem, payload: ScheduledOutboxPayloadSnapshot,
        report: ScheduledPreflightReport,
        onPullBackToCompose: @escaping @MainActor (ScheduledOutboxPayloadSnapshot, String, String) async -> Void
    ) {
        self.store = store
        self.item = item
        self.payload = payload
        self.report = report
        self.onPullBackToCompose = onPullBackToCompose
        let defaultGoal: ScheduledRewriteGoal = report.findings.contains(where: { $0.kind == .relativeDateDrift })
            ? .fixDateAndClarity : .warmDiplomatic
        _selectedGoal = State(initialValue: defaultGoal)
        _targetLanguage = State(initialValue: report.preferredRecipientLanguage ?? report.detectedLanguage)
    }

    private var localeCode: String { store.effectiveLocaleCode }
    private var uiLanguage: TranslationTargetLanguage { TranslationTargetLanguage.from(code: localeCode) }
    private var isAiLive: Bool { store.settings.ai.enabled }
    private var isDemoActive: Bool {
        store.isDemoMode || store.launchDemoMode || CommandLine.arguments.contains("--demo")
    }

    private func t(_ key: String) -> String { ScheduledOutboxAiL10n.string(key, localeCode: localeCode) }
    private func tf(_ key: String, _ args: CVarArg...) -> String {
        let lang = ScheduledOutboxAiL10n.resolvedLocale(from: localeCode)
        return String(format: t(key), locale: Locale(identifier: lang == "zh" ? "zh_Hans" : "en"), arguments: args)
    }

    private var activeSubjectForPull: String {
        if let r = rewriteResult, !r.revisedSubject.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty { return r.revisedSubject }
        let s = streamingSubject.trimmingCharacters(in: .whitespacesAndNewlines)
        return s.isEmpty ? payload.subject : s
    }

    private var activeBodyForPull: String {
        if let r = rewriteResult, !r.revisedBody.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty { return r.revisedBody }
        let b = streamingBody.trimmingCharacters(in: .whitespacesAndNewlines)
        return b.isEmpty ? payload.textBody : b
    }

    package var body: some View {
        VStack(spacing: 0) {
            headerBar
            Divider().overlay(palette.borderSubtle)
            contextStrip
            Divider().overlay(palette.borderSubtle)
            ScrollView {
                VStack(alignment: .leading, spacing: PlumeMetrics.space4) {
                    if !isAiLive && !isDemoActive { aiDisabledBanner }
                    diagnosticsAndTimingRow
                    bilingualRewriteStudioSection
                }
                .padding(PlumeMetrics.space4)
            }
            Divider().overlay(palette.borderSubtle)
            footerBar
        }
        .frame(width: 780, height: 620)
        .background(palette.canvasDetail)
        .onAppear {
            TranslationGlossaryStore.shared.configureForDemoIfNeeded(isDemo: isDemoActive, localeCode: localeCode)
            seedInitialPreviewIfAppropriate()
        }
        .onDisappear { cancelActiveOperations() }
    }

    // MARK: - Header & Context

    private var headerBar: some View {
        HStack(spacing: PlumeMetrics.space3) {
            ZStack {
                PlumeMetrics.roundedShape(PlumeMetrics.radiusSm + 1).fill(palette.accentAiSoft)
                PlumeMetrics.roundedShape(PlumeMetrics.radiusSm + 1)
                    .strokeBorder(palette.accentAi.opacity(palette.isDark ? 0.36 : 0.22), lineWidth: 1)
                Image(systemName: "sparkles.rectangle.stack")
                    .font(.system(size: 14, weight: .semibold)).foregroundStyle(palette.accentAi)
            }.frame(width: 32, height: 32)

            VStack(alignment: .leading, spacing: 2) {
                HStack(spacing: 6) {
                    Text(t("sched_outbox_ai.studio.title")).plumeFont(PlumeTypography.cardTitle).foregroundStyle(palette.inkPrimary).lineLimit(1)
                    statusBadges
                }
                Text(t("sched_outbox_ai.studio.subtitle")).plumeFont(PlumeTypography.caption).foregroundStyle(palette.inkSecondary).lineLimit(1)
            }

            Spacer(minLength: PlumeMetrics.space2)

            Button {
                let md = ScheduledOutboxAiEngine.exportMarkdown(item: item, payload: payload, report: report, rewrite: rewriteResult, localeCode: localeCode)
                store.copyWithToast(value: md, label: t("sched_outbox_ai.studio.brief_copied"))
            } label: {
                Label(t("sched_outbox_ai.studio.copy_brief"), systemImage: "doc.on.doc")
            }
            .buttonStyle(SettingsActionButtonStyle(variant: .secondary, compact: true))

            Button(t("sched_outbox_ai.studio.close")) { dismiss() }
                .buttonStyle(SettingsActionButtonStyle(variant: .secondary, compact: true))
                .keyboardShortcut(.escape, modifiers: [])
        }
        .padding(.horizontal, PlumeMetrics.space4).padding(.vertical, PlumeMetrics.space3)
        .background(palette.canvasDetail)
    }

    private var statusBadges: some View {
        HStack(spacing: 5) {
            if isStreamingRewrite {
                pillBadge(t("sched_outbox_ai.studio.badge.streaming"), tint: palette.accentAi, soft: palette.accentAiSoft)
            } else if let rewriteResult {
                if rewriteResult.isFromCache {
                    pillBadge(t("sched_outbox_ai.studio.badge.cached"), tint: palette.inkSecondary, soft: palette.surfaceSubtle)
                }
                pillBadge(t(rewriteResult.isDemoFallback ? "sched_outbox_ai.studio.badge.demo" : "sched_outbox_ai.studio.badge.live"),
                          tint: rewriteResult.isDemoFallback ? palette.accentPrimary : palette.accentAi,
                          soft: rewriteResult.isDemoFallback ? palette.accentPrimarySoft : palette.accentAiSoft)
            }
            let glossaryCount = TranslationGlossaryStore.shared.enabledCount
            if glossaryCount > 0 {
                pillBadge(tf("sched_outbox_ai.studio.glossary_badge", Int64(glossaryCount)), tint: palette.accentPrimary, soft: palette.accentPrimarySoft)
            }
        }
    }

    private var contextStrip: some View {
        let schedLabel = payload.sendAtTs != nil
            ? tf("sched_outbox_ai.studio.scheduled_at", report.senderScheduledLabel)
            : t("sched_outbox_ai.studio.unscheduled")
        let attachLabel = payload.attachmentNames.isEmpty
            ? t("sched_outbox_ai.studio.attachments_none")
            : tf("sched_outbox_ai.studio.attachments_count", Int64(payload.attachmentNames.count))

        return HStack(spacing: 8) {
            Text(payload.subject.isEmpty ? store.l("common.no_subject") : payload.subject)
                .plumeFont(PlumeTypography.callout).fontWeight(.semibold).foregroundStyle(palette.inkPrimary).lineLimit(1)
            pillBadge(report.verdict.localizedTitle(localeCode: localeCode), tint: verdictTint(report.verdict), soft: verdictSoftTint(report.verdict))
            Spacer(minLength: 6)
            Text(attachLabel).plumeFont(PlumeTypography.timestamp).foregroundStyle(palette.inkSecondary)
            Text("·").foregroundStyle(palette.inkTertiary)
            Text(schedLabel).plumeFont(PlumeTypography.timestamp).foregroundStyle(palette.inkSecondary).lineLimit(1)
        }
        .padding(.horizontal, PlumeMetrics.space4).padding(.vertical, 8)
        .background(palette.canvasList.opacity(0.65))
    }

    private var aiDisabledBanner: some View {
        PlumeGlassCard(cornerRadius: PlumeMetrics.radiusMd, padding: EdgeInsets(top: 10, leading: 14, bottom: 10, trailing: 14), elevation: .flat, accentBarColor: palette.accentAi) {
            HStack(spacing: PlumeMetrics.space3) {
                Image(systemName: "sparkles").font(.system(size: 14, weight: .semibold)).foregroundStyle(palette.accentAi)
                VStack(alignment: .leading, spacing: 2) {
                    Text(t("sched_outbox_ai.studio.ai_disabled_title")).plumeFont(PlumeTypography.callout).fontWeight(.semibold).foregroundStyle(palette.inkPrimary)
                    Text(t("sched_outbox_ai.studio.ai_disabled_desc")).plumeFont(PlumeTypography.caption).foregroundStyle(palette.inkSecondary).fixedSize(horizontal: false, vertical: true)
                }
                Spacer(minLength: 8)
                Button(t("sched_outbox_ai.studio.open_ai_settings")) {
                    store.selectedSettingsTab = .ai; dismiss(); openSettings()
                }.buttonStyle(SettingsActionButtonStyle(variant: .primary, compact: true))
            }
        }
    }

    // MARK: - Diagnostics & Timing Section

    private var diagnosticsAndTimingRow: some View {
        HStack(alignment: .top, spacing: PlumeMetrics.space3) {
            SettingsSectionCard(title: t("sched_outbox_ai.studio.section.diagnostics")) {
                if report.findings.isEmpty {
                    HStack(spacing: 6) {
                        Image(systemName: "checkmark.circle.fill").foregroundStyle(palette.accentSuccess)
                        Text(t("sched_outbox_ai.card.clean_pass")).plumeFont(PlumeTypography.caption).foregroundStyle(palette.inkSecondary)
                    }
                } else {
                    VStack(alignment: .leading, spacing: 8) { ForEach(report.findings) { diagnosticItemRow($0) } }
                }
            }.frame(maxWidth: .infinity, alignment: .topLeading)

            SettingsSectionCard(title: t("sched_outbox_ai.studio.section.timing")) {
                VStack(alignment: .leading, spacing: 8) { ForEach(report.timingRecommendations) { timingSlotRow($0) } }
            }.frame(maxWidth: .infinity, alignment: .topLeading)
        }
    }

    private func diagnosticItemRow(_ finding: ScheduledRiskFinding) -> some View {
        HStack(alignment: .top, spacing: 7) {
            Image(systemName: finding.kind.systemImage).font(.system(size: 11.5, weight: .semibold))
                .foregroundStyle(severityTint(finding.severity)).padding(.top, 1.5)
            VStack(alignment: .leading, spacing: 2) {
                Text(finding.title).plumeFont(PlumeTypography.caption).fontWeight(.semibold).foregroundStyle(palette.inkPrimary)
                Text(finding.detail).plumeFont(PlumeTypography.timestamp).foregroundStyle(palette.inkSecondary).fixedSize(horizontal: false, vertical: true)
            }
            Spacer(minLength: 0)
        }
        .padding(8).background(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm).fill(palette.surfaceSubtle))
    }

    private func timingSlotRow(_ slot: ScheduledTimingRecommendation) -> some View {
        VStack(alignment: .leading, spacing: 3) {
            HStack(spacing: 6) {
                Text(slot.label).plumeFont(PlumeTypography.caption).fontWeight(.semibold).foregroundStyle(palette.inkPrimary)
                if slot.isRecommended {
                    pillBadge(t("sched_outbox_ai.timing.recommended_badge"), tint: palette.accentSuccess, soft: palette.accentSuccessSoft)
                }
                Spacer(minLength: 0)
            }
            HStack(spacing: 8) {
                Text("\(t("sched_outbox_ai.timing.sender_time")): \(slot.senderLocalLabel)").plumeFont(PlumeTypography.timestamp).foregroundStyle(palette.inkSecondary)
                Text("·").foregroundStyle(palette.inkTertiary)
                Text("\(t("sched_outbox_ai.timing.recipient_time")): \(slot.recipientLocalLabel)").plumeFont(PlumeTypography.timestamp).foregroundStyle(palette.accentPrimary)
            }.lineLimit(1)
            Text(slot.rationale).plumeFont(PlumeTypography.timestamp).foregroundStyle(palette.inkTertiary).fixedSize(horizontal: false, vertical: true)
        }
        .padding(8).frame(maxWidth: .infinity, alignment: .leading)
        .background(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm).fill(palette.surfaceSubtle))
        .overlay(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm).strokeBorder(slot.isRecommended ? palette.accentSuccess.opacity(0.32) : palette.borderSubtle, lineWidth: 0.75))
    }

    // MARK: - Bilingual Verification & Last-Mile Rewrite Lab

    private var bilingualRewriteStudioSection: some View {
        SettingsSectionCard(title: t("sched_outbox_ai.studio.section.rewrite")) {
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 6) { ForEach(ScheduledRewriteGoal.allCases) { goalChip($0) } }
            }

            HStack(spacing: PlumeMetrics.space3) {
                HStack(spacing: 6) {
                    Text(t("sched_outbox_ai.studio.target_language")).plumeFont(PlumeTypography.caption).foregroundStyle(palette.inkSecondary)
                    Picker("", selection: $targetLanguage) {
                        ForEach(TranslationTargetLanguage.allCases) { Text($0.nativeName).tag($0) }
                    }.labelsHidden().pickerStyle(.menu).controlSize(.small)
                }
                Spacer(minLength: 8)
                Button { triggerBackTranslationOnly() } label: {
                    HStack(spacing: 5) {
                        if isBackTranslating { ProgressView().controlSize(.mini).scaleEffect(0.75) }
                        else { Image(systemName: "arrow.left.arrow.right").font(.system(size: 10.5, weight: .semibold)) }
                        Text(t(isBackTranslating ? "sched_outbox_ai.studio.back_translating" : "sched_outbox_ai.studio.run_back_translation"))
                    }
                }
                .buttonStyle(SettingsActionButtonStyle(variant: .secondary, compact: true))
                .disabled(isBackTranslating || isStreamingRewrite || (!isAiLive && !isDemoActive))

                Button { triggerLastMileRewrite(forceRefresh: rewriteResult != nil) } label: {
                    HStack(spacing: 5) {
                        if isStreamingRewrite { ProgressView().controlSize(.mini).scaleEffect(0.75) }
                        else { Image(systemName: "sparkles").font(.system(size: 10.5, weight: .semibold)) }
                        Text(t(isStreamingRewrite ? "sched_outbox_ai.studio.rewriting" : (rewriteResult == nil ? "sched_outbox_ai.studio.run_rewrite" : "sched_outbox_ai.studio.rerun_rewrite")))
                    }
                }
                .buttonStyle(SettingsActionButtonStyle(variant: .primary, compact: true))
                .disabled(isStreamingRewrite || (!isAiLive && !isDemoActive))
            }

            if let errorMessage {
                HStack(spacing: 6) {
                    Image(systemName: "exclamationmark.triangle.fill").font(.system(size: 11.5))
                    Text(errorMessage).plumeFont(PlumeTypography.caption).fixedSize(horizontal: false, vertical: true)
                }
                .foregroundStyle(palette.accentDanger).padding(.horizontal, 10).padding(.vertical, 6)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm).fill(palette.accentDangerSoft))
            }

            sideBySideComparisonPanes

            if let rewriteResult {
                SettingsRowDivider()
                factGuardSection(rewriteResult.factGuard)
                if !rewriteResult.culturalNote.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                    culturalNoteBanner(rewriteResult.culturalNote)
                }
            }
        }
    }

    private func goalChip(_ goal: ScheduledRewriteGoal) -> some View {
        let active = selectedGoal == goal
        return Button { PlumeMotion.perform(PlumeMotion.snappy, reduceMotion: reduceMotion) { selectedGoal = goal } } label: {
            HStack(spacing: 5) {
                Image(systemName: goal.systemImage).font(.system(size: 10.5, weight: .semibold))
                Text(goal.localizedTitle(localeCode: localeCode)).plumeFont(PlumeTypography.caption).fontWeight(active ? .semibold : .medium).lineLimit(1)
            }
            .foregroundStyle(active ? palette.accentAi : palette.inkSecondary)
            .padding(.horizontal, 10).padding(.vertical, 5.5)
            .background(Capsule().fill(active ? palette.accentAiSoft : palette.surfaceSubtle))
            .overlay(Capsule().strokeBorder(active ? palette.accentAi.opacity(0.45) : palette.borderSubtle, lineWidth: 0.75))
        }
        .buttonStyle(.plain).focusEffectDisabled().help(goal.localizedSubtitle(localeCode: localeCode))
    }

    private var sideBySideComparisonPanes: some View {
        let leftTitle = (isStreamingRewrite || rewriteResult != nil) ? t("sched_outbox_ai.studio.revised_pane") : t("sched_outbox_ai.studio.original_pane")
        let leftSubject = isStreamingRewrite ? (streamingSubject.isEmpty ? payload.subject : streamingSubject) : (rewriteResult?.revisedSubject ?? payload.subject)
        let leftBody = isStreamingRewrite
            ? (streamingBody.isEmpty ? t("sched_outbox_ai.studio.rewriting") : streamingBody)
            : (rewriteResult?.revisedBody ?? (payload.textBody.isEmpty ? t("sched_outbox_ai.studio.no_body_placeholder") : payload.textBody))
        let rightSubject = rewriteResult?.backTranslatedSubject ?? ""
        let rightBody = rewriteResult?.backTranslatedBody ?? ""

        return HStack(alignment: .top, spacing: PlumeMetrics.space3) {
            draftPane(
                title: leftTitle,
                badge: isStreamingRewrite ? targetLanguage.nativeName : (rewriteResult?.targetLanguage.nativeName ?? report.detectedLanguage.nativeName),
                subject: leftSubject, body: leftBody,
                accent: (isStreamingRewrite || rewriteResult != nil) ? palette.accentPrimary : palette.inkSecondary
            )
            draftPane(
                title: t("sched_outbox_ai.studio.back_translation_pane"),
                badge: rewriteResult?.backTranslationLanguage.nativeName ?? uiLanguage.nativeName,
                subject: rightSubject,
                body: isBackTranslating ? t("sched_outbox_ai.studio.back_translating") : (rightBody.isEmpty ? t("sched_outbox_ai.studio.no_body_placeholder") : rightBody),
                accent: palette.accentAi
            )
        }
    }

    private func draftPane(title: String, badge: String, subject: String, body: String, accent: Color) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack(spacing: 6) {
                Text(title).plumeFont(PlumeTypography.caption).fontWeight(.semibold).foregroundStyle(palette.inkPrimary)
                Spacer(minLength: 4)
                pillBadge(badge, tint: accent, soft: accent.opacity(palette.isDark ? 0.18 : 0.11))
            }
            VStack(alignment: .leading, spacing: 6) {
                if !subject.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                    Text("\(t("sched_outbox_ai.studio.subject_label")): \(subject)")
                        .plumeFont(PlumeTypography.caption).fontWeight(.semibold).foregroundStyle(palette.inkPrimary)
                        .textSelection(.enabled).lineLimit(2)
                    Rectangle().fill(palette.borderSubtle).frame(height: 1)
                }
                ScrollView {
                    Text(body).plumeFont(PlumeTypography.callout).foregroundStyle(palette.inkPrimary)
                        .textSelection(.enabled).frame(maxWidth: .infinity, alignment: .leading)
                }.frame(minHeight: 132, maxHeight: 170)
            }
            .padding(10).background(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm).fill(palette.surfaceSubtle))
            .overlay(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm).strokeBorder(palette.borderSubtle, lineWidth: 1))
        }.frame(maxWidth: .infinity, alignment: .leading)
    }

    private func factGuardSection(_ factGuard: ScheduledFactGuardReport) -> some View {
        let statusTint = factGuard.items.isEmpty ? palette.inkSecondary : (factGuard.allPreserved ? palette.accentSuccess : palette.accentWarning)
        return VStack(alignment: .leading, spacing: 6) {
            HStack(spacing: 6) {
                Image(systemName: factGuard.items.isEmpty ? "checkmark.shield" : (factGuard.allPreserved ? "checkmark.shield.fill" : "exclamationmark.shield.fill"))
                    .font(.system(size: 12, weight: .semibold)).foregroundStyle(statusTint)
                Text(t("sched_outbox_ai.studio.fact_guard.title")).plumeFont(PlumeTypography.caption).fontWeight(.semibold).foregroundStyle(palette.inkPrimary)
                Spacer(minLength: 4)
                Text(factGuard.items.isEmpty ? t("sched_outbox_ai.studio.fact_guard.empty")
                    : (factGuard.allPreserved ? t("sched_outbox_ai.studio.fact_guard.all_ok") : tf("sched_outbox_ai.studio.fact_guard.warning", Int64(factGuard.missingCount))))
                    .plumeFont(PlumeTypography.timestamp).foregroundStyle(statusTint)
            }
            if !factGuard.items.isEmpty {
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 6) {
                        ForEach(factGuard.items) { item in
                            let tint = item.preservedInRewrite ? palette.accentSuccess : palette.accentWarning
                            HStack(spacing: 4) {
                                Image(systemName: item.preservedInRewrite ? "checkmark.circle.fill" : "exclamationmark.triangle.fill").font(.system(size: 10, weight: .semibold))
                                Text("\(item.category): \(item.token)").plumeFont(PlumeTypography.timestamp).lineLimit(1)
                            }
                            .foregroundStyle(tint).padding(.horizontal, 8).padding(.vertical, 3.5)
                            .background(Capsule().fill(tint.opacity(palette.isDark ? 0.16 : 0.10)))
                        }
                    }
                }
            }
        }
    }

    private func culturalNoteBanner(_ note: String) -> some View {
        HStack(alignment: .top, spacing: 8) {
            Image(systemName: "globe.asia.australia.fill").font(.system(size: 12, weight: .semibold)).foregroundStyle(palette.accentAi).padding(.top, 2)
            VStack(alignment: .leading, spacing: 2) {
                Text(t("sched_outbox_ai.studio.cultural_note.title")).plumeFont(PlumeTypography.timestamp).fontWeight(.semibold).foregroundStyle(palette.accentAi)
                Text(note).plumeFont(PlumeTypography.caption).foregroundStyle(palette.inkSecondary).fixedSize(horizontal: false, vertical: true)
            }
            Spacer(minLength: 0)
        }.padding(9).background(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm).fill(palette.accentAiSoft))
    }

    // MARK: - Footer

    private var footerBar: some View {
        SettingsFooterBar {
            Button {
                store.copyWithToast(value: "\(activeSubjectForPull)\n\n\(activeBodyForPull)", label: t("sched_outbox_ai.studio.toast_draft_copied"))
            } label: {
                Label(t("sched_outbox_ai.studio.action.copy_draft"), systemImage: "doc.on.clipboard")
            }
            .buttonStyle(SettingsActionButtonStyle(variant: .secondary))
            .disabled(activeBodyForPull.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)

            Spacer(minLength: 8)
            Button(t("sched_outbox_ai.studio.close")) { dismiss() }.buttonStyle(SettingsActionButtonStyle(variant: .secondary))
            Button {
                Task {
                    isPullingToCompose = true; defer { isPullingToCompose = false }
                    await onPullBackToCompose(payload, activeSubjectForPull, activeBodyForPull)
                    dismiss()
                }
            } label: {
                HStack(spacing: 6) {
                    if isPullingToCompose { ProgressView().controlSize(.mini).scaleEffect(0.75) }
                    else { Image(systemName: "arrow.uturn.backward.circle.fill").font(.system(size: 12, weight: .semibold)) }
                    Text(t(isPullingToCompose ? "sched_outbox_ai.studio.action.pulling" : "sched_outbox_ai.studio.action.pull_to_compose"))
                }
            }
            .buttonStyle(SettingsActionButtonStyle(variant: .primary))
            .disabled(isPullingToCompose || isStreamingRewrite)
        }
    }

    // MARK: - AI Execution & Cache

    private func seedInitialPreviewIfAppropriate() {
        if isDemoActive && !isAiLive {
            rewriteResult = ScheduledOutboxAiEngine.demoRewriteResult(
                payload: payload, goal: selectedGoal, targetLanguage: targetLanguage,
                backTranslationLanguage: uiLanguage, glossary: TranslationGlossaryStore.shared.enabledEntries, localeCode: localeCode
            )
        } else if isAiLive {
            triggerBackTranslationOnly()
        }
    }

    private func triggerBackTranslationOnly() {
        backTranslateTask?.cancel(); errorMessage = nil
        let srcSubject = rewriteResult?.revisedSubject ?? payload.subject
        let srcBody = rewriteResult?.revisedBody ?? payload.textBody
        guard !srcBody.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else { return }

        if isDemoActive && !isAiLive {
            rewriteResult = ScheduledOutboxAiEngine.demoRewriteResult(
                payload: payload, goal: selectedGoal, targetLanguage: targetLanguage,
                backTranslationLanguage: uiLanguage, glossary: TranslationGlossaryStore.shared.enabledEntries, localeCode: localeCode
            )
            return
        }

        isBackTranslating = true
        let glossary = TranslationGlossaryStore.shared.enabledEntries
        let rpcGlossary = TranslationGlossaryStore.shared.rpcGlossaryParams
        let goalSnap = selectedGoal; let targetSnap = targetLanguage; let backSnap = uiLanguage; let localeSnap = localeCode

        backTranslateTask = Task { @MainActor in
            defer { isBackTranslating = false }
            do {
                let tr = try await store.client.aiTranslateText(
                    subject: srcSubject, body: srcBody, targetLanguage: backSnap.aiLanguageCode,
                    tone: goalSnap.translationTone.rawValue, glossary: rpcGlossary
                )
                guard !Task.isCancelled else { return }
                let fg = ScheduledOutboxAiEngine.verifyFactGuard(
                    originalSubject: payload.subject, originalBody: payload.textBody,
                    revisedSubject: srcSubject, revisedBody: srcBody,
                    backTranslatedSubject: tr.translatedSubject, backTranslatedBody: tr.translatedBody,
                    glossary: glossary, localeCode: localeSnap
                )
                rewriteResult = ScheduledRewriteResult(
                    goal: goalSnap, targetLanguage: targetSnap, revisedSubject: srcSubject, revisedBody: srcBody,
                    backTranslationLanguage: backSnap,
                    backTranslatedSubject: tr.translatedSubject.isEmpty ? srcSubject : tr.translatedSubject,
                    backTranslatedBody: tr.translatedBody.isEmpty ? srcBody : tr.translatedBody,
                    culturalNote: rewriteResult?.culturalNote ?? "", factGuard: fg, isFromCache: false, isDemoFallback: false
                )
            } catch {
                guard !Task.isCancelled else { return }
                errorMessage = error.localizedDescription
            }
        }
    }

    private func triggerLastMileRewrite(forceRefresh: Bool) {
        cancelActiveOperations(); errorMessage = nil
        let glossary = TranslationGlossaryStore.shared.enabledEntries
        let glossaryFp = TranslationGlossaryStore.shared.glossaryFingerprint
        let rpcGlossary = TranslationGlossaryStore.shared.rpcGlossaryParams
        let goalSnap = selectedGoal; let targetSnap = targetLanguage; let backSnap = uiLanguage; let localeSnap = localeCode

        if !isAiLive && isDemoActive {
            rewriteResult = ScheduledOutboxAiEngine.demoRewriteResult(
                payload: payload, goal: goalSnap, targetLanguage: targetSnap,
                backTranslationLanguage: backSnap, glossary: glossary, localeCode: localeSnap
            )
            return
        }

        let cacheKey = ScheduledOutboxAiEngine.cacheKey(
            outboxId: item.id, goal: goalSnap, targetLanguage: targetSnap, backLanguage: backSnap,
            subject: payload.subject, body: payload.textBody, glossaryFingerprint: glossaryFp
        )
        isStreamingRewrite = true; streamingSubject = payload.subject; streamingBody = ""

        rewriteTask = Task { @MainActor in
            defer { isStreamingRewrite = false; activeStreamId = nil }
            if !forceRefresh,
               let cachedJson = try? await store.client.getTranslationCache(key: cacheKey),
               let cached = ScheduledOutboxAiEngine.decodeCache(
                   json: cachedJson, originalSubject: payload.subject, originalBody: payload.textBody,
                   glossary: glossary, localeCode: localeSnap
               ) {
                rewriteResult = cached; return
            }

            do {
                let revisedSubject: String; let revisedBody: String
                if goalSnap == .localizeRecipientLanguage {
                    let tr = try await store.client.aiTranslateText(
                        subject: payload.subject, body: payload.textBody, targetLanguage: targetSnap.aiLanguageCode,
                        tone: goalSnap.translationTone.rawValue, glossary: rpcGlossary
                    )
                    guard !Task.isCancelled else { return }
                    revisedSubject = tr.translatedSubject.isEmpty ? payload.subject : tr.translatedSubject
                    revisedBody = tr.translatedBody.isEmpty ? payload.textBody : tr.translatedBody
                } else {
                    let sourceBody = goalSnap == .fixDateAndClarity
                        ? ScheduledOutboxAiEngine.anchorRelativeDates(
                            in: payload.textBody, sendAtTs: payload.sendAtTs,
                            recipientTimeZoneId: report.inferredRecipientTimeZoneId, localeCode: localeSnap
                        )
                        : payload.textBody
                    let streamed = try await runStreamingPolish(subject: payload.subject, body: sourceBody, style: goalSnap.composePolishStyle)
                    guard !Task.isCancelled else { return }
                    revisedSubject = streamed.subject; revisedBody = streamed.body
                }

                let backSubj: String; let backBody: String
                if targetSnap == backSnap && report.detectedLanguage == backSnap && goalSnap != .localizeRecipientLanguage {
                    backSubj = revisedSubject; backBody = revisedBody
                } else if let bt = try? await store.client.aiTranslateText(
                    subject: revisedSubject, body: revisedBody, targetLanguage: backSnap.aiLanguageCode,
                    tone: goalSnap.translationTone.rawValue, glossary: rpcGlossary
                ) {
                    backSubj = bt.translatedSubject.isEmpty ? revisedSubject : bt.translatedSubject
                    backBody = bt.translatedBody.isEmpty ? revisedBody : bt.translatedBody
                } else {
                    backSubj = revisedSubject; backBody = revisedBody
                }

                guard !Task.isCancelled else { return }
                let fg = ScheduledOutboxAiEngine.verifyFactGuard(
                    originalSubject: payload.subject, originalBody: payload.textBody,
                    revisedSubject: revisedSubject, revisedBody: revisedBody,
                    backTranslatedSubject: backSubj, backTranslatedBody: backBody,
                    glossary: glossary, localeCode: localeSnap
                )
                let finalResult = ScheduledRewriteResult(
                    goal: goalSnap, targetLanguage: targetSnap, revisedSubject: revisedSubject, revisedBody: revisedBody,
                    backTranslationLanguage: backSnap, backTranslatedSubject: backSubj, backTranslatedBody: backBody,
                    culturalNote: "", factGuard: fg, isFromCache: false, isDemoFallback: false
                )
                rewriteResult = finalResult
                if let encoded = ScheduledOutboxAiEngine.encodeCache(result: finalResult, isDemo: isDemoActive) {
                    try? await store.client.setTranslationCache(key: cacheKey, contentJson: encoded)
                }
            } catch {
                guard !Task.isCancelled else { return }
                errorMessage = error.localizedDescription
            }
        }
    }

    private func runStreamingPolish(subject: String, body: String, style: ComposePolishStyle) async throws -> (subject: String, body: String) {
        let streamId = UUID().uuidString
        activeStreamId = streamId
        let includeSubject = !subject.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
        let events = await store.client.subscribeEvents()

        let streamTask = Task { @MainActor () throws -> (String, String) in
            var rawBuffer = ""
            for await event in events {
                if Task.isCancelled { throw CancellationError() }
                switch event {
                case .aiStreamDelta(let sid, _, let kind, let delta) where sid == streamId && kind == "polish_text":
                    rawBuffer.append(delta)
                    let parsed = ComposePolishStreamParser.parse(rawBuffer, includeSubject: includeSubject)
                    if let s = parsed.subject, !s.isEmpty { streamingSubject = s }
                    if !parsed.body.isEmpty { streamingBody = parsed.body }
                case .aiStreamCompleted(let sid, _, let kind, _, let draftResult) where sid == streamId && kind == "polish_text":
                    if let draftResult {
                        let s = draftResult.subject.trimmingCharacters(in: .whitespacesAndNewlines)
                        let b = draftResult.body.trimmingCharacters(in: .whitespacesAndNewlines)
                        return (s.isEmpty ? subject : s, b.isEmpty ? body : b)
                    }
                    let parsed = ComposePolishStreamParser.parse(rawBuffer, includeSubject: includeSubject)
                    return (parsed.subject ?? subject, parsed.body.isEmpty ? body : parsed.body)
                case .aiStreamError(let sid, _, let kind, let err, let canceled) where sid == streamId && kind == "polish_text":
                    if canceled { throw CancellationError() }
                    throw NSError(domain: "ScheduledOutboxAi", code: 1, userInfo: [NSLocalizedDescriptionKey: err])
                default: break
                }
            }
            return (subject, body)
        }

        do {
            let res = try await store.client.aiPolishTextStream(
                subject: includeSubject ? subject : "", body: body,
                style: style, includeSubject: includeSubject, streamId: streamId
            )
            if res.streamId != streamId { activeStreamId = res.streamId }
            return try await streamTask.value
        } catch {
            streamTask.cancel(); throw error
        }
    }

    private func cancelActiveOperations() {
        rewriteTask?.cancel(); rewriteTask = nil
        backTranslateTask?.cancel(); backTranslateTask = nil
        if let sid = activeStreamId {
            activeStreamId = nil
            Task { [client = store.client] in _ = try? await client.aiCancelStream(streamId: sid) }
        }
    }

    private func pillBadge(_ text: String, tint: Color, soft: Color) -> some View {
        Text(text).font(.system(size: 10, weight: .semibold)).foregroundStyle(tint)
            .padding(.horizontal, 7).padding(.vertical, 2).background(Capsule().fill(soft)).fixedSize()
    }

    private func verdictTint(_ v: ScheduledPreflightVerdict) -> Color {
        switch v { case .ready: palette.accentSuccess; case .timingCaution: palette.accentWarning; case .reviewBeforeSend: palette.accentDanger }
    }

    private func verdictSoftTint(_ v: ScheduledPreflightVerdict) -> Color {
        switch v { case .ready: palette.accentSuccessSoft; case .timingCaution: palette.accentWarningSoft; case .reviewBeforeSend: palette.accentDangerSoft }
    }

    private func severityTint(_ s: ScheduledRiskSeverity) -> Color {
        switch s { case .danger: palette.accentDanger; case .warning: palette.accentWarning; case .info: palette.accentAi }
    }
}
