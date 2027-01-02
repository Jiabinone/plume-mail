import AppKit
import PlumeAppCore
import PlumeClient
import PlumeModels
import PlumeTriageKit
import SwiftUI

/// Full two-pane 820×600 Atelier Studio Sheet for Snoozed Queue Wake-Up Audit
/// and Bilingual Re-Entry / Cross-Language Reply drafting.
package struct SnoozedAiReentrySheetView: View {
    @Bindable package var store: AppStore
    package let snoozedMessages: [MessageSummary]
    package let initialSelectedMessageId: String?
    package let onOpenComposeDraft: (
        _ message: MessageSummary,
        _ subject: String,
        _ body: String,
        _ targetLanguage: TranslationTargetLanguage?,
        _ wakeAfterOpen: Bool
    ) -> Void
    package let onWakeNow: (MessageSummary) -> Void
    package let onApplySuggestedWake: (MessageSummary, Date) -> Void

    @Environment(\.dismiss) private var dismiss
    @Environment(\.plumePalette) private var palette
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    @State private var auditResult: SnoozedAiQueueAuditResult? = nil
    @State private var isAuditing: Bool = false
    @State private var verdictFilter: SnoozedWakeVerdict? = nil
    @State private var selectedMessageId: String? = nil

    @State private var briefBilingualMode: Bool = true
    @State private var selectedTargetLanguage: TranslationTargetLanguage = .en
    @State private var selectedIntent: SnoozedReentryIntent = .pickBackUp
    @State private var selectedTone: SnoozedReentryTone = .warm

    @State private var draftResult: SnoozedAiReentryDraftResult? = nil
    @State private var editedSubject: String = ""
    @State private var editedBody: String = ""
    @State private var backTranslatedSubject: String = ""
    @State private var backTranslatedBody: String = ""

    @State private var isGeneratingDraft: Bool = false
    @State private var isSyncingBackTranslation: Bool = false
    @State private var bodiesById: [String: String] = [:]
    @State private var transientToast: String? = nil

    @State private var auditTask: Task<Void, Never>? = nil
    @State private var draftTask: Task<Void, Never>? = nil
    @State private var backTranslateTask: Task<Void, Never>? = nil
    @State private var toastTask: Task<Void, Never>? = nil

    package init(
        store: AppStore,
        snoozedMessages: [MessageSummary],
        initialSelectedMessageId: String? = nil,
        onOpenComposeDraft: @escaping (
            _ message: MessageSummary,
            _ subject: String,
            _ body: String,
            _ targetLanguage: TranslationTargetLanguage?,
            _ wakeAfterOpen: Bool
        ) -> Void,
        onWakeNow: @escaping (MessageSummary) -> Void,
        onApplySuggestedWake: @escaping (MessageSummary, Date) -> Void
    ) {
        self.store = store
        self.snoozedMessages = snoozedMessages
        self.initialSelectedMessageId = initialSelectedMessageId
        self.onOpenComposeDraft = onOpenComposeDraft
        self.onWakeNow = onWakeNow
        self.onApplySuggestedWake = onApplySuggestedWake
    }

    private var localeCode: String { store.effectiveLocaleCode }
    private var isDemoActive: Bool { store.isDemoMode || store.launchDemoMode || CommandLine.arguments.contains("--demo") }
    private var isAiLive: Bool { !isDemoActive && store.settings.ai.enabled }

    private func l(_ key: String) -> String { SnoozedAiReentryL10n.string(key, localeCode: localeCode) }
    private func lf(_ key: String, _ args: CVarArg...) -> String {
        let resolved = SnoozedAiReentryL10n.resolvedLocaleCode(from: localeCode)
        return String(format: l(key), locale: Locale(identifier: resolved), arguments: args)
    }

    private var selectedMessage: MessageSummary? {
        if let selectedMessageId, let match = snoozedMessages.first(where: { $0.id == selectedMessageId }) { return match }
        if let firstId = auditResult?.items.first?.messageId, let match = snoozedMessages.first(where: { $0.id == firstId }) { return match }
        return snoozedMessages.first
    }

    private var selectedAuditItem: SnoozedAiAuditItem? {
        guard let msg = selectedMessage else { return nil }
        return auditResult?.items.first(where: { $0.messageId == msg.id })
    }

    private var filteredAuditItems: [SnoozedAiAuditItem] {
        let all = auditResult?.items ?? []
        guard let verdictFilter else { return all }
        return all.filter { $0.verdict == verdictFilter }
    }

    private var liveFactGuard: SnoozedAiFactGuardReport {
        guard let msg = selectedMessage else { return .cleanEmpty }
        return SnoozedAiReentryEngine.verifyFactGuard(
            sourceText: "\(msg.subject)\n\(bodiesById[msg.id] ?? msg.snippet)",
            briefAndReplyText: "\(editedSubject)\n\(editedBody)\n\((draftResult?.keyFacts ?? []).joined(separator: " "))"
        )
    }

    package var body: some View {
        VStack(spacing: 0) {
            headerBar
            Rectangle().fill(palette.borderSubtle).frame(height: 1)
            HStack(spacing: 0) {
                leftAuditPane.frame(width: 318)
                Rectangle().fill(palette.borderSubtle).frame(width: 1)
                rightReentryPane.frame(maxWidth: .infinity, maxHeight: .infinity)
            }
            .background(palette.canvasDetail)
            Rectangle().fill(palette.borderSubtle).frame(height: 1)
            footerBar
        }
        .frame(width: 820, height: 600)
        .background(palette.canvasDetail)
        .task {
            selectedMessageId = initialSelectedMessageId ?? snoozedMessages.first?.id
            triggerAudit(forceRefresh: false)
        }
        .onDisappear {
            auditTask?.cancel(); draftTask?.cancel(); backTranslateTask?.cancel(); toastTask?.cancel()
        }
    }

    // MARK: - Header

    private var headerBar: some View {
        HStack(spacing: PlumeMetrics.space3) {
            ZStack {
                PlumeMetrics.roundedShape(PlumeMetrics.radiusSm + 1).fill(palette.accentAiSoft)
                    .overlay(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm + 1).strokeBorder(palette.accentAi.opacity(palette.isDark ? 0.36 : 0.24), lineWidth: 1))
                Image(systemName: "sparkles").font(.system(size: 13, weight: .semibold)).foregroundStyle(palette.accentAi)
            }
            .frame(width: 30, height: 30)

            VStack(alignment: .leading, spacing: 2) {
                HStack(spacing: 6) {
                    Text(l("snoozed_ai.studio.title")).plumeFont(PlumeTypography.cardTitle).foregroundStyle(palette.inkPrimary).lineLimit(1)
                    if let auditResult {
                        let badgeText = auditResult.isDemo ? l("snoozed_ai.drawer.demo_badge") : (auditResult.usedLiveAi ? l("snoozed_ai.drawer.live_badge") : l("snoozed_ai.drawer.local_badge"))
                        pillBadge(badgeText, fg: palette.accentAi, bg: palette.accentAiSoft)
                    }
                }
                Text(l("snoozed_ai.studio.subtitle")).plumeFont(PlumeTypography.timestamp).foregroundStyle(palette.inkSecondary).lineLimit(1)
            }

            Spacer(minLength: PlumeMetrics.space2)

            PlumeIconButton(systemImage: "arrow.clockwise", isDisabled: isAuditing || isGeneratingDraft, size: 26, iconSize: 11.5, helpText: l("snoozed_ai.studio.refresh_help"), accessibilityLabelText: l("snoozed_ai.studio.refresh_help")) {
                triggerAudit(forceRefresh: true)
            }
            PlumeIconButton(systemImage: "xmark", size: 26, iconSize: 11, helpText: l("snoozed_ai.studio.close"), accessibilityLabelText: l("snoozed_ai.studio.close")) {
                dismiss()
            }
        }
        .padding(.horizontal, PlumeMetrics.space4)
        .padding(.vertical, PlumeMetrics.space3)
        .background(palette.surfaceCard)
    }

    // MARK: - Left Pane: Queue Wake-Up Audit

    private var leftAuditPane: some View {
        VStack(alignment: .leading, spacing: PlumeMetrics.space2) {
            HStack(spacing: 6) {
                Text(l("snoozed_ai.studio.left_title")).plumeFont(PlumeTypography.sectionHeader).foregroundStyle(palette.inkSecondary)
                Spacer(minLength: 4)
                if isAuditing { ProgressView().controlSize(.small).scaleEffect(0.75) }
            }

            verdictFilterBar

            if let auditResult, auditResult.driftRiskCount > 0 {
                HStack(spacing: 6) {
                    Image(systemName: "exclamationmark.triangle.fill").font(.system(size: 11, weight: .semibold)).foregroundStyle(palette.accentWarning)
                    Text(lf("snoozed_ai.studio.drift_alert", Int64(auditResult.driftRiskCount)))
                        .font(.system(size: 11, weight: .medium)).foregroundStyle(palette.inkPrimary)
                        .fixedSize(horizontal: false, vertical: true)
                }
                .padding(.horizontal, 8).padding(.vertical, 6)
                .background(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm).fill(palette.accentWarningSoft))
            }

            ScrollView {
                LazyVStack(spacing: 6) {
                    if isAuditing && auditResult == nil {
                        Text(l("snoozed_ai.studio.loading_audit")).plumeFont(PlumeTypography.caption).foregroundStyle(palette.inkSecondary).frame(maxWidth: .infinity, alignment: .leading).padding(.top, PlumeMetrics.space4)
                    } else if filteredAuditItems.isEmpty {
                        Text(l("snoozed_ai.studio.no_items")).plumeFont(PlumeTypography.caption).foregroundStyle(palette.inkTertiary).frame(maxWidth: .infinity, alignment: .leading).padding(.top, PlumeMetrics.space4)
                    } else {
                        ForEach(filteredAuditItems) { item in auditRowCard(item) }
                    }
                }
            }
        }
        .padding(PlumeMetrics.space3)
        .background(palette.canvasList.opacity(0.6))
    }

    private var verdictFilterBar: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 4) {
                filterChip(title: l("snoozed_ai.studio.filter_all"), count: auditResult?.items.count ?? snoozedMessages.count, isActive: verdictFilter == nil, tint: palette.inkPrimary) {
                    verdictFilter = nil
                }
                ForEach(SnoozedWakeVerdict.allCases) { verdict in
                    let colors = verdictStyle(verdict)
                    filterChip(title: verdict.localizedTitle(localeCode: localeCode), count: auditResult?.count(for: verdict) ?? 0, isActive: verdictFilter == verdict, tint: colors.fg) {
                        verdictFilter = verdictFilter == verdict ? nil : verdict
                    }
                }
            }
        }
    }

    private func filterChip(title: String, count: Int, isActive: Bool, tint: Color, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            HStack(spacing: 4) {
                Text(title).font(.system(size: 10.5, weight: isActive ? .semibold : .medium)).lineLimit(1)
                Text("\(count)").font(.system(size: 9.5, weight: .semibold, design: .rounded)).monospacedDigit()
            }
            .foregroundStyle(isActive ? tint : palette.inkSecondary)
            .padding(.horizontal, 7).padding(.vertical, 3.5)
            .background(Capsule().fill(isActive ? tint.opacity(palette.isDark ? 0.20 : 0.12) : palette.surfaceCard))
            .overlay(Capsule().strokeBorder(isActive ? tint.opacity(0.35) : palette.borderSubtle, lineWidth: 1))
        }
        .buttonStyle(PlumePressButtonStyle()).focusEffectDisabled().fixedSize(horizontal: true, vertical: false)
    }

    private func auditRowCard(_ item: SnoozedAiAuditItem) -> some View {
        let isSelected = selectedMessage?.id == item.messageId
        let colors = verdictStyle(item.verdict)
        let shape = PlumeMetrics.roundedShape(PlumeMetrics.radiusSm + 2)
        let currentLabel = SnoozedAiReentryEngine.formatWakeTimestamp(item.currentWakeTs, localeCode: localeCode)
        let suggestedLabel = SnoozedAiReentryEngine.formatWakeTimestamp(item.suggestedWakeTs, localeCode: localeCode)

        return VStack(alignment: .leading, spacing: 5) {
            HStack(spacing: 5) {
                HStack(spacing: 3.5) {
                    Image(systemName: item.verdict.systemImage).font(.system(size: 9.5, weight: .semibold))
                    Text(item.verdict.localizedTitle(localeCode: localeCode)).font(.system(size: 10, weight: .semibold)).lineLimit(1)
                }
                .foregroundStyle(colors.fg).padding(.horizontal, 6).padding(.vertical, 2)
                .background(Capsule().fill(colors.bg)).fixedSize(horizontal: true, vertical: false)

                Text(SnoozedAiReentryEngine.languageShortTag(item.detectedLanguage))
                    .font(.system(size: 9, weight: .bold, design: .monospaced)).foregroundStyle(palette.inkSecondary)
                    .padding(.horizontal, 5).padding(.vertical, 2)
                    .background(PlumeMetrics.roundedShape(3).fill(palette.surfaceSubtle))

                if let deadline = item.embeddedDeadlineLabel {
                    Text("\(l("snoozed_ai.studio.deadline_label")): \(deadline)")
                        .font(.system(size: 9.5, weight: .semibold)).foregroundStyle(colors.fg).lineLimit(1)
                }
                Spacer(minLength: 2)
                Text(lf("snoozed_ai.studio.confidence", Int64((item.confidenceScore * 100).rounded())))
                    .font(.system(size: 9.5, design: .rounded)).monospacedDigit().foregroundStyle(palette.inkTertiary)
            }

            Text(item.subject).plumeFont(PlumeTypography.rowSubjectUnread).foregroundStyle(palette.inkPrimary).lineLimit(1)
            Text(item.senderDisplay).plumeFont(PlumeTypography.timestamp).foregroundStyle(palette.inkSecondary).lineLimit(1)
            Text(item.rationaleTranslated).plumeFont(PlumeTypography.caption).foregroundStyle(palette.inkSecondary).lineLimit(2).fixedSize(horizontal: false, vertical: true)

            HStack(spacing: 5) {
                Text("\(l("snoozed_ai.studio.current_wake")): \(currentLabel)").font(.system(size: 10)).foregroundStyle(palette.inkTertiary).lineLimit(1)
                if item.hasSuggestedWakeShift {
                    Text("→").font(.system(size: 10)).foregroundStyle(palette.accentAi)
                    Text("\(l("snoozed_ai.studio.suggested_wake")): \(suggestedLabel)").font(.system(size: 10, weight: .semibold)).foregroundStyle(palette.accentAi).lineLimit(1)
                }
            }

            if item.verdict == .wakeEarly || item.hasSuggestedWakeShift,
               let msg = snoozedMessages.first(where: { $0.id == item.messageId }) {
                HStack(spacing: 5) {
                    if item.verdict == .wakeEarly {
                        rowActionPill(l("snoozed_ai.drawer.wake_now"), fg: palette.accentWarning, bg: palette.accentWarningSoft) {
                            onWakeNow(msg); showToast(l("snoozed_ai.toast.woken_now"))
                        }
                    }
                    if item.hasSuggestedWakeShift {
                        rowActionPill(l("snoozed_ai.drawer.apply_wake"), fg: palette.accentAi, bg: palette.accentAiSoft) {
                            onApplySuggestedWake(msg, Date(timeIntervalSince1970: TimeInterval(item.suggestedWakeTs)))
                            showToast(l("snoozed_ai.toast.wake_applied"))
                        }
                    }
                }.padding(.top, 1)
            }
        }
        .padding(9).frame(maxWidth: .infinity, alignment: .leading)
        .background(shape.fill(isSelected ? palette.surfaceSelection : palette.surfaceCard))
        .overlay(shape.strokeBorder(isSelected ? palette.surfaceSelectionBorder : palette.borderSubtle, lineWidth: isSelected ? 1.25 : 1))
        .contentShape(shape)
        .onTapGesture { selectMessage(id: item.messageId) }
    }

    // MARK: - Right Pane: Bilingual Brief & Cross-Language Reply

    @ViewBuilder
    private var rightReentryPane: some View {
        if let msg = selectedMessage {
            ScrollView {
                VStack(alignment: .leading, spacing: PlumeMetrics.space3) {
                    bilingualBriefCard
                    crossLanguageComposerCard(for: msg)
                }
                .padding(PlumeMetrics.space3 + 2)
            }
        } else {
            VStack {
                Spacer()
                Text(l("snoozed_ai.studio.select_prompt")).plumeFont(PlumeTypography.callout).foregroundStyle(palette.inkSecondary).multilineTextAlignment(.center).padding(.horizontal, PlumeMetrics.space6)
                Spacer()
            }
        }
    }

    private var bilingualBriefCard: some View {
        let shape = PlumeMetrics.roundedShape(PlumeMetrics.radiusMd)
        let fg = liveFactGuard

        return VStack(alignment: .leading, spacing: PlumeMetrics.space2) {
            HStack(spacing: 6) {
                Image(systemName: "text.document").font(.system(size: 11.5, weight: .semibold)).foregroundStyle(palette.accentAi)
                Text(l("snoozed_ai.brief.title")).plumeFont(PlumeTypography.cardTitle).foregroundStyle(palette.inkPrimary).lineLimit(1)

                if let count = draftResult?.appliedGlossaryCount, count > 0 {
                    pillBadge(lf("snoozed_ai.brief.glossary_badge", Int64(count)), fg: palette.accentPrimary, bg: palette.accentPrimarySoft)
                }
                if fg.checkedCount == 0 {
                    pillBadge(l("snoozed_ai.brief.fact_guard.none"), fg: palette.accentSuccess, bg: palette.accentSuccessSoft)
                } else if fg.isClean {
                    pillBadge(lf("snoozed_ai.brief.fact_guard.clean", Int64(fg.preservedCount), Int64(fg.checkedCount)), fg: palette.accentSuccess, bg: palette.accentSuccessSoft)
                } else {
                    pillBadge(lf("snoozed_ai.brief.fact_guard.warning", Int64(fg.missingTokens.count), fg.missingTokens.prefix(2).joined(separator: ", ")), fg: palette.accentWarning, bg: palette.accentWarningSoft)
                }

                Spacer(minLength: 4)
                Button { briefBilingualMode.toggle() } label: {
                    Text(l(briefBilingualMode ? "snoozed_ai.brief.mode.bilingual" : "snoozed_ai.brief.mode.translated"))
                        .font(.system(size: 10, weight: .semibold)).foregroundStyle(palette.inkSecondary)
                        .padding(.horizontal, 7).padding(.vertical, 2.5)
                        .background(Capsule().fill(palette.surfaceSubtle))
                        .overlay(Capsule().strokeBorder(palette.borderSubtle, lineWidth: 1))
                }
                .buttonStyle(PlumePressButtonStyle()).focusEffectDisabled().fixedSize(horizontal: true, vertical: false)
            }

            if let draft = draftResult {
                VStack(alignment: .leading, spacing: 6) {
                    briefBlock(title: l("snoozed_ai.brief.why_snoozed"), content: briefBilingualMode ? draft.contextSummaryBilingual : draft.whySnoozedTranslated)
                    if !draft.keyFacts.isEmpty {
                        VStack(alignment: .leading, spacing: 3) {
                            Text(l("snoozed_ai.brief.key_facts")).font(.system(size: 10, weight: .semibold)).foregroundStyle(palette.inkTertiary)
                            PlumeFlowLayout(horizontalSpacing: 5, verticalSpacing: 5) {
                                ForEach(draft.keyFacts, id: \.self) { fact in
                                    Text(fact).font(.system(size: 10.5, weight: .medium)).foregroundStyle(palette.inkPrimary)
                                        .padding(.horizontal, 7).padding(.vertical, 2.5)
                                        .background(PlumeMetrics.roundedShape(4).fill(palette.surfaceSubtle))
                                }
                            }
                        }
                    }
                    briefBlock(title: l("snoozed_ai.brief.next_step"), content: briefBilingualMode ? draft.nextStepBilingual : draft.nextStepTranslated)
                }
            } else {
                HStack(spacing: 6) {
                    ProgressView().controlSize(.small)
                    Text(l("snoozed_ai.studio.loading_draft")).plumeFont(PlumeTypography.caption).foregroundStyle(palette.inkSecondary)
                }.padding(.vertical, 4)
            }
        }
        .padding(PlumeMetrics.space3)
        .background(shape.fill(palette.surfaceCard))
        .overlay(shape.strokeBorder(palette.borderSubtle, lineWidth: 1))
    }

    private func briefBlock(title: String, content: String) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(title).font(.system(size: 10, weight: .semibold)).foregroundStyle(palette.inkTertiary)
            Text(content).plumeFont(PlumeTypography.caption).foregroundStyle(palette.inkPrimary).fixedSize(horizontal: false, vertical: true)
        }
    }

    private func crossLanguageComposerCard(for msg: MessageSummary) -> some View {
        let shape = PlumeMetrics.roundedShape(PlumeMetrics.radiusMd)

        return VStack(alignment: .leading, spacing: PlumeMetrics.space2) {
            HStack(spacing: 6) {
                Image(systemName: "globe").font(.system(size: 11.5, weight: .semibold)).foregroundStyle(palette.accentPrimary)
                Text(l("snoozed_ai.composer.title")).plumeFont(PlumeTypography.cardTitle).foregroundStyle(palette.inkPrimary).lineLimit(1)
                Spacer(minLength: 4)
                languageMenu(for: msg)
                if isGeneratingDraft {
                    PlumeSubtlePillButton(title: l("snoozed_ai.composer.cancel"), systemImage: "stop.circle", prominentTint: palette.accentDanger, horizontalPadding: 8) {
                        draftTask?.cancel(); isGeneratingDraft = false
                    }
                } else {
                    PlumeSubtlePillButton(title: l(draftResult == nil ? "snoozed_ai.composer.generate" : "snoozed_ai.composer.regenerate"), systemImage: "sparkles", prominentTint: palette.accentAi, horizontalPadding: 8) {
                        triggerDraft(for: msg, forceRefresh: true)
                    }
                }
            }

            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 4) {
                    ForEach(SnoozedReentryIntent.allCases) { intent in
                        let active = selectedIntent == intent
                        Button {
                            guard selectedIntent != intent else { return }
                            selectedIntent = intent; triggerDraft(for: msg, forceRefresh: false)
                        } label: {
                            HStack(spacing: 4) {
                                Image(systemName: intent.systemImage).font(.system(size: 9.5, weight: .semibold))
                                Text(intent.localizedTitle(localeCode: localeCode)).font(.system(size: 10.5, weight: active ? .semibold : .medium)).lineLimit(1)
                            }
                            .foregroundStyle(active ? palette.accentPrimary : palette.inkSecondary)
                            .padding(.horizontal, 8).padding(.vertical, 4)
                            .background(Capsule().fill(active ? palette.accentPrimarySoft : palette.surfaceSubtle))
                            .overlay(Capsule().strokeBorder(active ? palette.accentPrimary.opacity(0.35) : palette.borderSubtle, lineWidth: 1))
                        }
                        .buttonStyle(PlumePressButtonStyle()).focusEffectDisabled().fixedSize(horizontal: true, vertical: false)
                    }
                }
            }

            HStack(spacing: 6) {
                Text(l("snoozed_ai.composer.tone")).font(.system(size: 10.5, weight: .semibold)).foregroundStyle(palette.inkSecondary)
                ForEach(SnoozedReentryTone.allCases) { tone in
                    let active = selectedTone == tone
                    Button {
                        guard selectedTone != tone else { return }
                        selectedTone = tone; triggerDraft(for: msg, forceRefresh: false)
                    } label: {
                        Text(tone.localizedTitle(localeCode: localeCode))
                            .font(.system(size: 10.5, weight: active ? .semibold : .medium))
                            .foregroundStyle(active ? palette.accentAi : palette.inkSecondary)
                            .padding(.horizontal, 8).padding(.vertical, 3)
                            .background(Capsule().fill(active ? palette.accentAiSoft : palette.surfaceSubtle))
                            .overlay(Capsule().strokeBorder(active ? palette.accentAi.opacity(0.35) : palette.borderSubtle, lineWidth: 1))
                    }
                    .buttonStyle(PlumePressButtonStyle()).focusEffectDisabled().fixedSize(horizontal: true, vertical: false)
                }
                Spacer(minLength: 0)
            }

            HStack(spacing: 6) {
                Text(l("snoozed_ai.composer.subject_label")).font(.system(size: 10.5, weight: .semibold)).foregroundStyle(palette.inkTertiary)
                TextField("", text: $editedSubject).textFieldStyle(.plain).plumeFont(PlumeTypography.callout).foregroundStyle(palette.inkPrimary)
            }
            .padding(.horizontal, 8).padding(.vertical, 6)
            .background(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm).fill(palette.surfaceSubtle))

            HStack(alignment: .top, spacing: PlumeMetrics.space2) {
                VStack(alignment: .leading, spacing: 4) {
                    Text("\(l("snoozed_ai.composer.draft_label")) · \(selectedTargetLanguage.nativeName)")
                        .font(.system(size: 10, weight: .semibold)).foregroundStyle(palette.inkTertiary)
                    TextEditor(text: $editedBody).font(.system(size: 12)).scrollContentBackground(.hidden).padding(6)
                        .frame(minHeight: 132, maxHeight: 168)
                        .background(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm).fill(palette.surfaceSubtle))
                        .overlay(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm).strokeBorder(palette.borderSubtle, lineWidth: 1))
                }.frame(maxWidth: .infinity)

                VStack(alignment: .leading, spacing: 4) {
                    HStack(spacing: 4) {
                        Text(l("snoozed_ai.composer.back_translation_label")).font(.system(size: 10, weight: .semibold)).foregroundStyle(palette.inkTertiary)
                        Spacer(minLength: 2)
                        Button { syncBackTranslation() } label: {
                            HStack(spacing: 3) {
                                if isSyncingBackTranslation { ProgressView().controlSize(.mini).scaleEffect(0.7) }
                                else { Image(systemName: "arrow.triangle.2.circlepath").font(.system(size: 9.5, weight: .semibold)) }
                                Text(l("snoozed_ai.composer.sync_back_translation")).font(.system(size: 9.5, weight: .semibold)).lineLimit(1)
                            }.foregroundStyle(palette.accentAi)
                        }
                        .buttonStyle(PlumePressButtonStyle())
                        .disabled(isSyncingBackTranslation || editedBody.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                    }
                    ScrollView {
                        VStack(alignment: .leading, spacing: 4) {
                            if !backTranslatedSubject.isEmpty {
                                Text(backTranslatedSubject).font(.system(size: 11, weight: .semibold)).foregroundStyle(palette.inkPrimary)
                            }
                            Text(backTranslatedBody.isEmpty ? l("snoozed_ai.composer.back_translation_hint") : backTranslatedBody)
                                .font(.system(size: 11.5)).foregroundStyle(backTranslatedBody.isEmpty ? palette.inkTertiary : palette.inkSecondary)
                                .frame(maxWidth: .infinity, alignment: .leading).fixedSize(horizontal: false, vertical: true)
                        }.padding(7)
                    }
                    .frame(minHeight: 132, maxHeight: 168)
                    .background(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm).fill(palette.surfaceSubtle.opacity(0.65)))
                    .overlay(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm).strokeBorder(palette.borderSubtle, lineWidth: 1))
                }.frame(maxWidth: .infinity)
            }
        }
        .padding(PlumeMetrics.space3)
        .background(shape.fill(palette.surfaceCard))
        .overlay(shape.strokeBorder(palette.borderSubtle, lineWidth: 1))
    }

    private func languageMenu(for msg: MessageSummary) -> some View {
        Menu {
            ForEach(TranslationTargetLanguage.allCases) { lang in
                Button {
                    guard selectedTargetLanguage != lang else { return }
                    selectedTargetLanguage = lang; triggerDraft(for: msg, forceRefresh: false)
                } label: {
                    HStack { Text(lang.nativeName); if selectedTargetLanguage == lang { Image(systemName: "checkmark") } }
                }
            }
        } label: {
            HStack(spacing: 4) {
                Text(selectedTargetLanguage.nativeName).font(.system(size: 10.5, weight: .semibold)).foregroundStyle(palette.inkPrimary).lineLimit(1)
                Image(systemName: "chevron.down").font(.system(size: 8.5, weight: .semibold)).foregroundStyle(palette.inkTertiary)
            }
            .padding(.horizontal, 8).padding(.vertical, 4)
            .background(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm).fill(palette.surfaceSubtle))
            .overlay(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm).strokeBorder(palette.borderSubtle, lineWidth: 1))
        }
        .menuStyle(.borderlessButton).fixedSize(horizontal: true, vertical: false)
    }

    // MARK: - Footer

    private var footerBar: some View {
        HStack(spacing: PlumeMetrics.space2) {
            if let msg = selectedMessage {
                if let audit = selectedAuditItem, audit.hasSuggestedWakeShift {
                    PlumeSubtlePillButton(title: l("snoozed_ai.action.apply_suggested_wake"), systemImage: "calendar.badge.clock", horizontalPadding: 9) {
                        onApplySuggestedWake(msg, Date(timeIntervalSince1970: TimeInterval(audit.suggestedWakeTs)))
                        showToast(l("snoozed_ai.toast.wake_applied"))
                    }
                }
                PlumeSubtlePillButton(title: l("snoozed_ai.action.wake_now"), systemImage: "bell.badge", horizontalPadding: 9) {
                    onWakeNow(msg); showToast(l("snoozed_ai.toast.woken_now"))
                }
            }
            if let transientToast { pillBadge(transientToast, fg: palette.accentSuccess, bg: palette.accentSuccessSoft) }
            Spacer(minLength: PlumeMetrics.space2)
            let hasBody = !editedBody.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
            PlumeSubtlePillButton(title: l("snoozed_ai.action.copy_bilingual"), systemImage: "doc.on.doc", horizontalPadding: 9, isDisabled: !hasBody) {
                copyBilingual()
            }
            if let msg = selectedMessage {
                PlumeSubtlePillButton(title: l("snoozed_ai.action.open_compose"), systemImage: "square.and.pencil", horizontalPadding: 9, isDisabled: !hasBody) {
                    onOpenComposeDraft(msg, editedSubject, editedBody, selectedTargetLanguage, false); dismiss()
                }
                PlumeSubtlePillButton(title: l("snoozed_ai.action.compose_and_wake"), systemImage: "paperplane.fill", prominentTint: palette.accentPrimary, horizontalPadding: 10, isDisabled: !hasBody) {
                    onOpenComposeDraft(msg, editedSubject, editedBody, selectedTargetLanguage, true); dismiss()
                }
            }
        }
        .padding(.horizontal, PlumeMetrics.space4).padding(.vertical, PlumeMetrics.space2 + 2).background(palette.surfaceCard)
    }

    // MARK: - Async Pipeline (Cache + Live AI + Demo Fallback)

    private func triggerAudit(forceRefresh: Bool) {
        auditTask?.cancel()
        auditTask = Task { @MainActor in await runAudit(forceRefresh: forceRefresh) }
    }

    private func selectMessage(id: String) {
        selectedMessageId = id
        if let msg = snoozedMessages.first(where: { $0.id == id }) {
            selectedTargetLanguage = SnoozedAiReentryEngine.defaultTargetLanguage(for: msg, body: bodiesById[msg.id])
            triggerDraft(for: msg, forceRefresh: false)
        }
    }

    private func triggerDraft(for msg: MessageSummary, forceRefresh: Bool) {
        draftTask?.cancel()
        draftTask = Task { @MainActor in await runDraft(for: msg, forceRefresh: forceRefresh) }
    }

    private func runAudit(forceRefresh: Bool) async {
        isAuditing = true
        defer { isAuditing = false }

        store.configureTranslationGlossaryForCurrentMode()
        let glossaryEntries = TranslationGlossaryStore.shared.enabledEntries
        let cacheKey = SnoozedAiReentryEngine.auditCacheKey(
            messages: snoozedMessages, localeCode: localeCode, glossaryFingerprint: TranslationGlossaryStore.shared.glossaryFingerprint
        )

        if !forceRefresh, !isDemoActive,
           let cachedJson = try? await store.client.getTranslationCache(key: cacheKey),
           let cached = SnoozedAiReentryEngine.decodeEnvelope(cachedJson, as: SnoozedAiQueueAuditResult.self) {
            guard !Task.isCancelled else { return }
            auditResult = cached; alignSelectionAndLoadDraft(forceRefresh: false); return
        }

        for msg in snoozedMessages.prefix(8) where bodiesById[msg.id] == nil {
            if let detail = try? await store.client.readMessage(id: msg.id, allowRemote: false) { bodiesById[msg.id] = detail.textBody }
            if Task.isCancelled { return }
        }

        if isAiLive, let anchorId = snoozedMessages.first?.id {
            let prompt = SnoozedAiReentryEngine.buildAuditPrompt(messages: snoozedMessages, bodiesById: bodiesById, uiLocale: localeCode, glossaryEntries: glossaryEntries)
            let targetLang = SnoozedAiReentryEngine.nativeUiLanguage(for: localeCode)
            let glossaryParams = SnoozedAiReentryEngine.glossaryParams(from: glossaryEntries)
            if let rawText = try? await runLiveTextTask(anchorMessageId: anchorId, subject: "Snoozed Queue Audit", prompt: prompt, targetLanguage: targetLang.aiLanguageCode, tone: selectedTone.aiTranslationTone, glossary: glossaryParams), !Task.isCancelled {
                let parsed = SnoozedAiReentryEngine.parseAuditResponse(rawText: rawText, messages: snoozedMessages, bodiesById: bodiesById, localeCode: localeCode, glossaryCount: glossaryEntries.count)
                auditResult = parsed
                if let encoded = SnoozedAiReentryEngine.encodeEnvelope(parsed) { try? await store.client.setTranslationCache(key: cacheKey, contentJson: encoded) }
                alignSelectionAndLoadDraft(forceRefresh: forceRefresh); return
            }
        }

        guard !Task.isCancelled else { return }
        auditResult = SnoozedAiReentryEngine.auditQueueLocal(messages: snoozedMessages, bodiesById: bodiesById, localeCode: localeCode, glossaryCount: glossaryEntries.count, isDemo: isDemoActive)
        alignSelectionAndLoadDraft(forceRefresh: forceRefresh)
    }

    private func alignSelectionAndLoadDraft(forceRefresh: Bool) {
        guard let msg = selectedMessage else { return }
        selectedMessageId = msg.id
        selectedTargetLanguage = SnoozedAiReentryEngine.defaultTargetLanguage(for: msg, body: bodiesById[msg.id])
        triggerDraft(for: msg, forceRefresh: forceRefresh)
    }

    private func runDraft(for msg: MessageSummary, forceRefresh: Bool) async {
        isGeneratingDraft = true
        defer { isGeneratingDraft = false }

        store.configureTranslationGlossaryForCurrentMode()
        let glossaryEntries = TranslationGlossaryStore.shared.enabledEntries
        let targetLang = selectedTargetLanguage, intent = selectedIntent, tone = selectedTone
        let cacheKey = SnoozedAiReentryEngine.replyCacheKey(
            messageId: msg.id, targetLanguage: targetLang, intent: intent, tone: tone,
            localeCode: localeCode, glossaryFingerprint: TranslationGlossaryStore.shared.glossaryFingerprint
        )

        if !forceRefresh, !isDemoActive,
           let cachedJson = try? await store.client.getTranslationCache(key: cacheKey),
           let cached = SnoozedAiReentryEngine.decodeEnvelope(cachedJson, as: SnoozedAiReentryDraftResult.self) {
            guard !Task.isCancelled else { return }
            applyDraft(cached); return
        }

        if bodiesById[msg.id] == nil, let detail = try? await store.client.readMessage(id: msg.id, allowRemote: false) {
            bodiesById[msg.id] = detail.textBody
        }
        guard !Task.isCancelled else { return }
        let bodyText = bodiesById[msg.id] ?? ""

        if isAiLive {
            let prompt = SnoozedAiReentryEngine.buildReentryDraftPrompt(
                message: msg, body: bodyText, targetLanguage: targetLang, intent: intent,
                tone: tone, uiLocale: localeCode, glossaryEntries: glossaryEntries
            )
            let glossaryParams = SnoozedAiReentryEngine.glossaryParams(from: glossaryEntries)
            if let rawText = try? await runLiveTextTask(anchorMessageId: msg.id, subject: msg.subject, prompt: prompt, targetLanguage: targetLang.aiLanguageCode, tone: tone.aiTranslationTone, glossary: glossaryParams), !Task.isCancelled {
                let parsed = SnoozedAiReentryEngine.parseReentryDraftResponse(
                    rawText: rawText, message: msg, body: bodyText, targetLanguage: targetLang,
                    intent: intent, tone: tone, uiLocale: localeCode, glossaryEntries: glossaryEntries
                )
                applyDraft(parsed)
                if let encoded = SnoozedAiReentryEngine.encodeEnvelope(parsed) { try? await store.client.setTranslationCache(key: cacheKey, contentJson: encoded) }
                return
            }
        }

        guard !Task.isCancelled else { return }
        applyDraft(SnoozedAiReentryEngine.buildDraftLocal(
            message: msg, body: bodyText, targetLanguage: targetLang, intent: intent,
            tone: tone, uiLocale: localeCode, glossaryEntries: glossaryEntries, isDemo: isDemoActive
        ))
    }

    private func runLiveTextTask(
        anchorMessageId: String, subject: String, prompt: String,
        targetLanguage: String, tone: String, glossary: [TranslationGlossaryParam]
    ) async throws -> String {
        do {
            return try await store.client.aiDraftReply(messageId: anchorMessageId, instruction: prompt, outputLanguage: targetLanguage).body
        } catch {
            return try await store.client.aiCompleteText(
                system: subject.isEmpty ? "Snoozed Re-Entry Draft" : subject,
                prompt: prompt,
                scenario: "compose",
                outputLanguage: targetLanguage,
                responseFormat: "json",
                glossary: glossary
            ).text
        }
    }

    private func applyDraft(_ draft: SnoozedAiReentryDraftResult) {
        draftResult = draft
        editedSubject = draft.replySubject
        editedBody = draft.replyBody
        backTranslatedSubject = draft.backTranslationSubject
        backTranslatedBody = draft.backTranslationBody
    }

    private func syncBackTranslation() {
        backTranslateTask?.cancel()
        let subjectSnap = editedSubject, bodySnap = editedBody, toneSnap = selectedTone
        let uiLang = SnoozedAiReentryEngine.nativeUiLanguage(for: localeCode)

        backTranslateTask = Task { @MainActor in
            isSyncingBackTranslation = true
            defer { isSyncingBackTranslation = false }
            store.configureTranslationGlossaryForCurrentMode()
            let glossaryParams = SnoozedAiReentryEngine.glossaryParams(from: TranslationGlossaryStore.shared.enabledEntries)

            if isAiLive,
               let tr = try? await store.client.aiTranslateText(subject: subjectSnap, body: bodySnap, targetLanguage: uiLang.aiLanguageCode, tone: toneSnap.aiTranslationTone, glossary: glossaryParams),
               !Task.isCancelled {
                backTranslatedSubject = tr.translatedSubject.isEmpty ? subjectSnap : tr.translatedSubject
                backTranslatedBody = tr.translatedBody.isEmpty ? bodySnap : tr.translatedBody
                showToast(l("snoozed_ai.toast.back_translated"))
                return
            }
            if let msg = selectedMessage {
                let local = SnoozedAiReentryEngine.buildDraftLocal(
                    message: msg, body: bodiesById[msg.id] ?? "", targetLanguage: selectedTargetLanguage,
                    intent: selectedIntent, tone: toneSnap, uiLocale: localeCode,
                    glossaryEntries: TranslationGlossaryStore.shared.enabledEntries, isDemo: isDemoActive
                )
                backTranslatedSubject = local.backTranslationSubject
                backTranslatedBody = bodySnap == local.replyBody ? local.backTranslationBody : "\(local.backTranslationBody)\n[\(bodySnap)]"
                showToast(l("snoozed_ai.toast.back_translated"))
            }
        }
    }

    private func copyBilingual() {
        let md = SnoozedAiReentryEngine.exportBilingualMarkdown(
            subject: editedSubject, draftBody: editedBody, backTranslationSubject: backTranslatedSubject,
            backTranslationBody: backTranslatedBody, brief: draftResult, localeCode: localeCode
        )
        NSPasteboard.general.clearContents(); NSPasteboard.general.setString(md, forType: .string)
        showToast(l("snoozed_ai.toast.copied"))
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

    private func verdictStyle(_ verdict: SnoozedWakeVerdict) -> (fg: Color, bg: Color) {
        switch verdict {
        case .wakeEarly: (palette.accentWarning, palette.accentWarningSoft)
        case .onTrack: (palette.accentSuccess, palette.accentSuccessSoft)
        case .safeToDefer: (palette.accentPrimary, palette.accentPrimarySoft)
        }
    }

    private func pillBadge(_ text: String, fg: Color, bg: Color) -> some View {
        Text(text).font(.system(size: 10, weight: .semibold)).foregroundStyle(fg).lineLimit(1)
            .padding(.horizontal, 7).padding(.vertical, 2.5).background(Capsule().fill(bg)).fixedSize(horizontal: true, vertical: false)
    }

    private func rowActionPill(_ title: String, fg: Color, bg: Color, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Text(title).font(.system(size: 10, weight: .semibold)).foregroundStyle(fg).lineLimit(1)
                .padding(.horizontal, 7).padding(.vertical, 3).background(Capsule().fill(bg))
                .overlay(Capsule().strokeBorder(fg.opacity(0.26), lineWidth: 0.75))
        }
        .buttonStyle(PlumePressButtonStyle()).focusEffectDisabled().fixedSize(horizontal: true, vertical: false)
    }
}
