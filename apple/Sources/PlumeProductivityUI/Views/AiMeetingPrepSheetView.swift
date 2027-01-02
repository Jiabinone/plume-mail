import AppKit
import PlumeAppCore
import PlumeClient
import PlumeModels
import PlumeProductivityKit
import SwiftUI

/// 780×590 native Atelier sheet for AI Meeting Prep Brief & Cross-Language RSVP Studio.
package struct AiMeetingPrepSheetView: View {
    @Bindable package var store: AppStore
    package let input: AiMeetingPrepInput
    package let sourceDetail: MessageDetail?

    @Environment(\.dismiss) var dismiss
    @Environment(\.plumePalette) var palette
    @Environment(\.accessibilityReduceMotion) var reduceMotion
    @Environment(\.openSettings) private var openSettings
    @Environment(\.openWindow) var openWindow

    @State var activeTab: AiMeetingPrepTab = .prepBrief
    @State var targetLanguage: TranslationTargetLanguage = .zhHans
    @State var detectedLanguage: TranslationTargetLanguage = .en
    @State var relatedContext: [AiMeetingPrepContextItem] = []
    @State var showRelatedContext: Bool = false

    @State var report: AiMeetingPrepReport? = nil
    @State var isLoadingBrief: Bool = false
    @State var briefError: String? = nil

    // RSVP Studio state (used by AiMeetingPrepSheetView+Rsvp.swift)
    @State var rsvpIntent: AiMeetingRsvpIntent = .accept
    @State var rsvpTone: AiMeetingRsvpTone = .politeFormal
    @State var useAutoRsvpLanguage: Bool = true
    @State var manualRsvpLanguage: TranslationTargetLanguage = .en
    @State var rsvpNote: String = ""
    @State var rsvpDraft: AiMeetingRsvpDraft? = nil
    @State var isGeneratingRsvp: Bool = false
    @State var rsvpError: String? = nil

    var localeCode: String { store.effectiveLocaleCode }
    var isDemoActive: Bool { store.isDemoMode || store.launchDemoMode || CommandLine.arguments.contains("--demo") }
    var isAiLive: Bool { store.settings.ai.enabled }

    package init(
        store: AppStore,
        input: AiMeetingPrepInput,
        sourceDetail: MessageDetail? = nil,
        initialTab: AiMeetingPrepTab = .prepBrief
    ) {
        self.store = store
        self.input = input
        self.sourceDetail = sourceDetail
        self._activeTab = State(initialValue: initialTab)
    }

    package var body: some View {
        VStack(spacing: 0) {
            headerBar
            Divider().overlay(palette.borderSubtle)
            contextAndConflictStrip
            Divider().overlay(palette.borderSubtle)
            tabBar
            Divider().overlay(palette.borderSubtle)

            if !isAiLive && !isDemoActive {
                aiOffBanner
                Divider().overlay(palette.borderSubtle)
            }

            Group {
                switch activeTab {
                case .prepBrief: prepBriefTabView
                case .rsvpStudio: rsvpStudioTabView
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
        .frame(width: 780, height: 590)
        .background(palette.canvasDetail)
        .onExitCommand { dismiss() }
        .task(id: input.id) { await bootstrapStudio() }
    }

    // MARK: - Header Bar

    private var headerBar: some View {
        HStack(spacing: PlumeMetrics.space3) {
            ZStack {
                PlumeMetrics.roundedShape(PlumeMetrics.radiusSm + 1).fill(palette.accentAiSoft)
                PlumeMetrics.roundedShape(PlumeMetrics.radiusSm + 1)
                    .strokeBorder(palette.accentAi.opacity(palette.isDark ? 0.36 : 0.22), lineWidth: 1)
                Image(systemName: "sparkles").font(.system(size: 14, weight: .semibold)).foregroundStyle(palette.accentAi)
            }
            .frame(width: 34, height: 34)

            VStack(alignment: .leading, spacing: 3) {
                HStack(spacing: 6) {
                    Text(l("meeting_prep.sheet.title")).plumeFont(PlumeTypography.cardTitle).foregroundStyle(palette.inkPrimary).lineLimit(1)
                    statusPill(
                        isAiLive ? l("meeting_prep.badge.live") : (isDemoActive ? l("meeting_prep.badge.demo") : l("meeting_prep.badge.ai_off")),
                        fg: isAiLive ? palette.accentAi : (isDemoActive ? palette.accentOtp : palette.inkSecondary),
                        bg: isAiLive ? palette.accentAiSoft : (isDemoActive ? palette.accentOtpSoft : palette.surfaceSubtle)
                    )
                    if let report, report.fromCache {
                        statusPill(l("meeting_prep.badge.cached"), fg: palette.accentSuccess, bg: palette.accentSuccessSoft)
                    } else if let report, report.isBaselineFallback {
                        statusPill(l("meeting_prep.badge.baseline"), fg: palette.inkSecondary, bg: palette.surfaceSubtle)
                    }
                    statusPill(lf("meeting_prep.badge.detected_lang", detectedLanguage.nativeName), fg: palette.accentPrimary, bg: palette.accentPrimarySoft)
                }
                Text(input.title).plumeFont(PlumeTypography.caption).foregroundStyle(palette.inkSecondary).lineLimit(1).truncationMode(.tail)
            }

            Spacer(minLength: PlumeMetrics.space2)

            HStack(spacing: 6) {
                Text(l("meeting_prep.sheet.target_lang")).plumeFont(PlumeTypography.timestamp).foregroundStyle(palette.inkTertiary)
                Picker("", selection: $targetLanguage) {
                    ForEach(TranslationTargetLanguage.allCases) { Text($0.nativeName).tag($0) }
                }
                .labelsHidden().frame(width: 112)
                .onChange(of: targetLanguage) { _, _ in Task { await loadOrGenerateBrief(forceRefresh: false) } }
            }

            PlumeIconButton(
                systemImage: "arrow.clockwise", isDisabled: isLoadingBrief, size: 28, iconSize: 12,
                helpText: l("meeting_prep.sheet.refresh"), accessibilityLabelText: l("meeting_prep.sheet.refresh")
            ) { Task { await loadOrGenerateBrief(forceRefresh: true) } }

            Button { dismiss() } label: {
                Text(l("meeting_prep.sheet.close"))
                    .plumeFont(PlumeTypography.caption).fontWeight(.medium).foregroundStyle(palette.inkPrimary)
                    .padding(.horizontal, 11).padding(.vertical, 5)
                    .background(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm).fill(palette.surfaceCard))
                    .overlay(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm).strokeBorder(palette.borderSubtle, lineWidth: 1))
            }
            .buttonStyle(PlumePressButtonStyle())
            .keyboardShortcut(.escape, modifiers: [])
        }
        .padding(.horizontal, PlumeMetrics.space4).padding(.vertical, PlumeMetrics.space3)
        .background(palette.canvasDetail)
    }

    // MARK: - Context & Conflict Strip

    private var contextAndConflictStrip: some View {
        VStack(alignment: .leading, spacing: 8) {
            PlumeFlowLayout(horizontalSpacing: 8, verticalSpacing: 6) {
                contextChip(icon: "clock", text: input.timeDisplayText)
                contextChip(icon: "person.crop.circle", text: input.organizerDisplay)
                if !input.attendees.isEmpty {
                    contextChip(icon: "person.2", text: lf("meeting_prep.context.attendees", Int64(input.attendees.count)))
                }

                Button {
                    PlumeMotion.perform(PlumeMotion.snappy, reduceMotion: reduceMotion) {
                        if !relatedContext.isEmpty { showRelatedContext.toggle() }
                    }
                } label: {
                    HStack(spacing: 4) {
                        Image(systemName: "tray.2").font(.system(size: 10.5, weight: .medium))
                        Text(relatedContext.isEmpty ? l("meeting_prep.context.no_related") : lf("meeting_prep.context.related_emails", Int64(relatedContext.count)))
                            .plumeFont(PlumeTypography.caption).fontWeight(.medium)
                    }
                    .foregroundStyle(relatedContext.isEmpty ? palette.inkTertiary : palette.accentPrimary)
                    .padding(.horizontal, 8).padding(.vertical, 3.5)
                    .background(Capsule().fill(relatedContext.isEmpty ? palette.surfaceSubtle : palette.accentPrimarySoft))
                }
                .buttonStyle(PlumePressButtonStyle()).disabled(relatedContext.isEmpty)

                if input.hasConflict {
                    statusPill(
                        lf("meeting_prep.context.conflict_badge", Int64(input.conflictingTitles.count)),
                        fg: palette.accentDanger, bg: palette.accentDangerSoft, icon: "exclamationmark.triangle.fill"
                    )
                    .help(input.conflictingTitles.joined(separator: ", "))
                } else {
                    statusPill(l("meeting_prep.context.schedule_clear"), fg: palette.accentSuccess, bg: palette.accentSuccessSoft, icon: "checkmark.circle.fill")
                }

                let activeTerms = TranslationGlossaryStore.shared.enabledCount
                if activeTerms > 0 {
                    statusPill(lf("meeting_prep.badge.glossary_active", Int64(activeTerms)), fg: palette.accentAi, bg: palette.accentAiSoft, icon: "character.book.closed")
                }
            }

            if showRelatedContext && !relatedContext.isEmpty {
                VStack(alignment: .leading, spacing: 5) {
                    Text(l("meeting_prep.context.related_header"))
                        .plumeFont(PlumeTypography.timestamp).fontWeight(.semibold).foregroundStyle(palette.inkSecondary)
                    ForEach(relatedContext) { ctx in
                        HStack(spacing: 8) {
                            Text(ctx.sender).plumeFont(PlumeTypography.caption).fontWeight(.semibold).foregroundStyle(palette.inkPrimary).lineLimit(1)
                            Text(ctx.subject).plumeFont(PlumeTypography.caption).foregroundStyle(palette.inkSecondary).lineLimit(1)
                            Spacer(minLength: 4)
                            Text(ctx.date.formatted(Date.FormatStyle(date: .abbreviated, time: .omitted).locale(store.effectiveLocale)))
                                .plumeFont(PlumeTypography.timestamp).foregroundStyle(palette.inkTertiary)
                        }
                    }
                }
                .padding(10)
                .background(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm).fill(palette.surfaceSubtle))
                .overlay(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm).strokeBorder(palette.borderSubtle, lineWidth: 1))
            }
        }
        .padding(.horizontal, PlumeMetrics.space4).padding(.vertical, 9)
        .background(palette.canvasList)
    }

    private var tabBar: some View {
        HStack(spacing: PlumeMetrics.space2) {
            ForEach(AiMeetingPrepTab.allCases) { tab in
                let isSelected = activeTab == tab
                Button { PlumeMotion.perform(PlumeMotion.snappy, reduceMotion: reduceMotion) { activeTab = tab } } label: {
                    HStack(spacing: 6) {
                        Image(systemName: tab.systemImage).font(.system(size: 11.5, weight: .semibold))
                        Text(tab.localizedTitle(localeCode: localeCode)).plumeFont(PlumeTypography.callout).fontWeight(isSelected ? .semibold : .medium)
                    }
                    .foregroundStyle(isSelected ? palette.accentAi : palette.inkSecondary)
                    .padding(.horizontal, 12).padding(.vertical, 6)
                    .background(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm + 1).fill(isSelected ? palette.accentAiSoft : Color.clear))
                    .overlay(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm + 1).strokeBorder(isSelected ? palette.accentAi.opacity(palette.isDark ? 0.36 : 0.24) : Color.clear, lineWidth: 1))
                }
                .buttonStyle(PlumePressButtonStyle()).focusEffectDisabled()
            }

            Spacer()

            if let report {
                Button {
                    copyWithFeedback(AiMeetingPrepEngine.renderMarkdownBrief(report: report, input: input, localeCode: localeCode), toast: l("meeting_prep.brief.copied_markdown"))
                } label: {
                    HStack(spacing: 5) {
                        Image(systemName: "doc.on.doc").font(.system(size: 11, weight: .medium))
                        Text(l("meeting_prep.brief.copy_markdown")).plumeFont(PlumeTypography.caption).fontWeight(.medium)
                    }
                    .foregroundStyle(palette.inkPrimary)
                    .padding(.horizontal, 10).padding(.vertical, 5)
                    .background(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm).fill(palette.surfaceCard))
                    .overlay(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm).strokeBorder(palette.borderSubtle, lineWidth: 1))
                }
                .buttonStyle(PlumePressButtonStyle())
            }
        }
        .padding(.horizontal, PlumeMetrics.space4).padding(.vertical, 8)
        .background(palette.canvasDetail)
    }

    private var aiOffBanner: some View {
        HStack(spacing: PlumeMetrics.space3) {
            Image(systemName: "sparkles.slash").font(.system(size: 13, weight: .semibold)).foregroundStyle(palette.accentWarning)
            Text(l("meeting_prep.ai_off.banner")).plumeFont(PlumeTypography.caption).foregroundStyle(palette.inkPrimary).fixedSize(horizontal: false, vertical: true)
            Spacer(minLength: PlumeMetrics.space2)
            Button {
                store.selectedSettingsTab = .ai
                dismiss()
                openSettings()
            } label: {
                Text(l("meeting_prep.ai_off.open_settings"))
                    .plumeFont(PlumeTypography.caption).fontWeight(.semibold).foregroundStyle(palette.inkOnAccent)
                    .padding(.horizontal, 10).padding(.vertical, 5)
                    .background(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm).fill(palette.accentAi))
            }
            .buttonStyle(PlumePressButtonStyle())
        }
        .padding(.horizontal, PlumeMetrics.space4).padding(.vertical, 9)
        .background(palette.accentWarningSoft)
    }

    // MARK: - Tab 1: Prep Brief & Bilingual Agenda

    @ViewBuilder
    private var prepBriefTabView: some View {
        if isLoadingBrief {
            VStack(spacing: PlumeMetrics.space3) {
                ProgressView().controlSize(.regular)
                Text(l("meeting_prep.brief.loading")).plumeFont(PlumeTypography.callout).foregroundStyle(palette.inkSecondary)
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        } else if let briefError {
            VStack(spacing: PlumeMetrics.space3) {
                Image(systemName: "exclamationmark.triangle.fill").font(.system(size: 24)).foregroundStyle(palette.accentDanger)
                Text(briefError).plumeFont(PlumeTypography.callout).foregroundStyle(palette.inkPrimary).multilineTextAlignment(.center).frame(maxWidth: 460)
                Button { Task { await loadOrGenerateBrief(forceRefresh: true) } } label: {
                    Text(l("meeting_prep.action.retry"))
                        .plumeFont(PlumeTypography.caption).fontWeight(.semibold).foregroundStyle(palette.inkOnAccent)
                        .padding(.horizontal, 14).padding(.vertical, 6)
                        .background(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm).fill(palette.accentAi))
                }
                .buttonStyle(PlumePressButtonStyle())
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        } else if let report {
            ScrollView {
                VStack(alignment: .leading, spacing: PlumeMetrics.space4) {
                    bilingualTitleCard(report)
                    executiveSummaryCard(report)
                    if !report.agendaPoints.isEmpty { bilingualAgendaSection(report.agendaPoints) }
                    if !report.openQuestions.isEmpty {
                        bulletSection(title: l("meeting_prep.brief.questions_section"), items: report.openQuestions, numbered: true, accent: palette.accentPrimary)
                    }
                    if !report.talkingPoints.isEmpty {
                        bulletSection(title: l("meeting_prep.brief.talking_points_section"), items: report.talkingPoints, numbered: false, accent: palette.accentAi)
                    }
                    if !report.riskAndConflictNotes.isEmpty { risksCard(report.riskAndConflictNotes) }
                    recommendedRsvpFooter(report.recommendedRsvp)
                }
                .padding(PlumeMetrics.space4)
            }
        } else {
            VStack(spacing: PlumeMetrics.space3) {
                Image(systemName: "doc.text.magnifyingglass").font(.system(size: 28, weight: .light)).foregroundStyle(palette.accentAi)
                Text(l("meeting_prep.brief.empty_title")).plumeFont(PlumeTypography.cardTitle).foregroundStyle(palette.inkPrimary)
                Text(l("meeting_prep.brief.empty_subtitle")).plumeFont(PlumeTypography.caption).foregroundStyle(palette.inkSecondary).multilineTextAlignment(.center).frame(maxWidth: 440)
                Button { Task { await loadOrGenerateBrief(forceRefresh: true) } } label: {
                    Text(l("meeting_prep.brief.generate"))
                        .plumeFont(PlumeTypography.caption).fontWeight(.semibold).foregroundStyle(palette.inkOnAccent)
                        .padding(.horizontal, 14).padding(.vertical, 6)
                        .background(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm).fill(palette.accentAi))
                }
                .buttonStyle(PlumePressButtonStyle())
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
    }

    private func bilingualTitleCard(_ report: AiMeetingPrepReport) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(l("meeting_prep.brief.bilingual_title")).plumeFont(PlumeTypography.sectionHeader).foregroundStyle(palette.inkSecondary)
            HStack(alignment: .top, spacing: PlumeMetrics.space3) {
                VStack(alignment: .leading, spacing: 4) {
                    Text("\(l("meeting_prep.brief.original_label")) · \(report.detectedLanguage.nativeName)")
                        .plumeFont(PlumeTypography.timestamp).foregroundStyle(palette.inkTertiary)
                    Text(input.title).plumeFont(PlumeTypography.callout).fontWeight(.medium).foregroundStyle(palette.inkPrimary).textSelection(.enabled)
                }
                .frame(maxWidth: .infinity, alignment: .leading).padding(PlumeMetrics.space3)
                .background(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm).fill(palette.surfaceSubtle))

                VStack(alignment: .leading, spacing: 4) {
                    Text("\(l("meeting_prep.brief.translated_label")) · \(report.targetLanguage.nativeName)")
                        .plumeFont(PlumeTypography.timestamp).foregroundStyle(palette.accentAi)
                    Text(report.translatedTitle).plumeFont(PlumeTypography.callout).fontWeight(.semibold).foregroundStyle(palette.inkPrimary).textSelection(.enabled)
                }
                .frame(maxWidth: .infinity, alignment: .leading).padding(PlumeMetrics.space3)
                .background(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm).fill(palette.surfaceCard))
                .overlay(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm).strokeBorder(palette.borderSubtle, lineWidth: 1))
            }
        }
    }

    private func executiveSummaryCard(_ report: AiMeetingPrepReport) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(l("meeting_prep.brief.summary_section")).plumeFont(PlumeTypography.sectionHeader).foregroundStyle(palette.inkSecondary)
            Text(report.executiveSummary)
                .plumeFont(PlumeTypography.body).foregroundStyle(palette.inkPrimary).textSelection(.enabled)
                .frame(maxWidth: .infinity, alignment: .leading).padding(PlumeMetrics.space3 + 2)
                .background(PlumeMetrics.roundedShape(PlumeMetrics.radiusMd).fill(palette.surfaceCard))
                .overlay(PlumeMetrics.roundedShape(PlumeMetrics.radiusMd).strokeBorder(palette.borderSubtle, lineWidth: 1))
        }
    }

    private func bilingualAgendaSection(_ points: [AiMeetingAgendaPoint]) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(l("meeting_prep.brief.agenda_section")).plumeFont(PlumeTypography.sectionHeader).foregroundStyle(palette.inkSecondary)
            VStack(alignment: .leading, spacing: 8) {
                ForEach(points) { point in
                    VStack(alignment: .leading, spacing: 4) {
                        HStack(alignment: .firstTextBaseline, spacing: 8) {
                            Text(point.translated).plumeFont(PlumeTypography.callout).fontWeight(.semibold).foregroundStyle(palette.inkPrimary).textSelection(.enabled)
                            Spacer(minLength: 4)
                            if let owner = point.ownerHint, !owner.isEmpty {
                                statusPill(owner, fg: palette.accentPrimary, bg: palette.accentPrimarySoft)
                            }
                        }
                        if point.original.caseInsensitiveCompare(point.translated) != .orderedSame {
                            Text(point.original).plumeFont(PlumeTypography.caption).foregroundStyle(palette.inkTertiary).textSelection(.enabled)
                        }
                    }
                    .padding(PlumeMetrics.space3).frame(maxWidth: .infinity, alignment: .leading)
                    .background(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm + 1).fill(palette.surfaceSubtle))
                    .overlay(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm + 1).strokeBorder(palette.borderSubtle, lineWidth: 1))
                }
            }
        }
    }

    private func bulletSection(title: String, items: [String], numbered: Bool, accent: Color) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(title).plumeFont(PlumeTypography.sectionHeader).foregroundStyle(palette.inkSecondary)
            VStack(alignment: .leading, spacing: 8) {
                ForEach(Array(items.enumerated()), id: \.offset) { idx, text in
                    HStack(alignment: .top, spacing: 8) {
                        if numbered {
                            Text("\(idx + 1)").plumeFont(PlumeTypography.timestamp).fontWeight(.bold).foregroundStyle(accent)
                                .frame(width: 18, height: 18).background(Circle().fill(accent.opacity(palette.isDark ? 0.20 : 0.12)))
                        } else {
                            Circle().fill(accent).frame(width: 6, height: 6).padding(.top, 5)
                        }
                        Text(text).plumeFont(PlumeTypography.callout).foregroundStyle(palette.inkPrimary).textSelection(.enabled).frame(maxWidth: .infinity, alignment: .leading)
                    }
                }
            }
            .padding(PlumeMetrics.space3 + 2)
            .background(PlumeMetrics.roundedShape(PlumeMetrics.radiusMd).fill(palette.surfaceSubtle))
            .overlay(PlumeMetrics.roundedShape(PlumeMetrics.radiusMd).strokeBorder(palette.borderSubtle, lineWidth: 1))
        }
    }

    private func risksCard(_ notes: [String]) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(l("meeting_prep.brief.risks_section")).plumeFont(PlumeTypography.sectionHeader).foregroundStyle(palette.accentWarning)
            VStack(alignment: .leading, spacing: 8) {
                ForEach(Array(notes.enumerated()), id: \.offset) { _, note in
                    HStack(alignment: .top, spacing: 8) {
                        Image(systemName: "exclamationmark.triangle.fill").font(.system(size: 11.5, weight: .semibold)).foregroundStyle(palette.accentWarning).padding(.top, 2)
                        Text(note).plumeFont(PlumeTypography.callout).foregroundStyle(palette.inkPrimary).textSelection(.enabled).frame(maxWidth: .infinity, alignment: .leading)
                    }
                }
            }
            .padding(PlumeMetrics.space3 + 2)
            .background(PlumeMetrics.roundedShape(PlumeMetrics.radiusMd).fill(palette.accentWarningSoft))
            .overlay(PlumeMetrics.roundedShape(PlumeMetrics.radiusMd).strokeBorder(palette.accentWarning.opacity(palette.isDark ? 0.35 : 0.22), lineWidth: 1))
        }
    }

    private func recommendedRsvpFooter(_ recommended: AiMeetingRsvpIntent) -> some View {
        HStack(spacing: PlumeMetrics.space3) {
            Image(systemName: recommended.systemImage).font(.system(size: 13, weight: .semibold)).foregroundStyle(palette.accentAi)
            Text("\(l("meeting_prep.brief.recommended_rsvp")) \(recommended.localizedTitle(localeCode: localeCode))")
                .plumeFont(PlumeTypography.callout).fontWeight(.medium).foregroundStyle(palette.inkPrimary)
            Spacer()
            Button {
                rsvpIntent = recommended
                PlumeMotion.perform(PlumeMotion.snappy, reduceMotion: reduceMotion) { activeTab = .rsvpStudio }
            } label: {
                HStack(spacing: 5) {
                    Image(systemName: "envelope.badge").font(.system(size: 11, weight: .semibold))
                    Text(lf("meeting_prep.brief.draft_recommended_rsvp", recommended.localizedTitle(localeCode: localeCode)))
                        .plumeFont(PlumeTypography.caption).fontWeight(.semibold)
                }
                .foregroundStyle(palette.inkOnAccent)
                .padding(.horizontal, 12).padding(.vertical, 6)
                .background(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm).fill(palette.accentAi))
            }
            .buttonStyle(PlumePressButtonStyle())
        }
        .padding(PlumeMetrics.space3)
        .background(PlumeMetrics.roundedShape(PlumeMetrics.radiusMd).fill(palette.surfaceCard))
        .overlay(PlumeMetrics.roundedShape(PlumeMetrics.radiusMd).strokeBorder(palette.borderSubtle, lineWidth: 1))
    }

    // MARK: - Data & Caching Orchestration

    private func bootstrapStudio() async {
        TranslationGlossaryStore.shared.configureForDemoIfNeeded(isDemo: isDemoActive, localeCode: localeCode)
        targetLanguage = TranslationTargetLanguage.from(code: store.settings.ai.targetLanguage.isEmpty ? localeCode : store.settings.ai.targetLanguage)
        let detected = AiMeetingPrepEngine.detectInviteLanguage(input: input)
        detectedLanguage = detected
        manualRsvpLanguage = detected
        relatedContext = AiMeetingPrepEngine.findRelatedContext(for: input, in: store.messages, maxCount: 4)
        rsvpIntent = input.hasConflict ? .proposeNewTime : .accept
        await loadOrGenerateBrief(forceRefresh: false)
    }

    private func loadOrGenerateBrief(forceRefresh: Bool) async {
        briefError = nil
        TranslationGlossaryStore.shared.configureForDemoIfNeeded(isDemo: isDemoActive, localeCode: localeCode)
        let glossaryEntries = TranslationGlossaryStore.shared.enabledEntries
        let cacheKey = AiMeetingPrepEngine.cacheKey(
            messageId: input.sourceMessageId,
            targetLanguage: targetLanguage,
            glossaryFingerprint: TranslationGlossaryStore.shared.glossaryFingerprint
        )

        if !forceRefresh,
           let cachedJson = try? await store.client.getTranslationCache(key: cacheKey),
           let cached = AiMeetingPrepEngine.decodeReportCache(cachedJson),
           !(cached.isDemoFixture && isAiLive),
           !(cached.isBaselineFallback && (isAiLive || isDemoActive)) {
            report = cached.withFromCache(true)
            rsvpIntent = cached.recommendedRsvp
            return
        }

        if isAiLive && !input.isSample {
            isLoadingBrief = true
            defer { isLoadingBrief = false }
            do {
                let prompt = AiMeetingPrepEngine.buildPrepPrompt(input: input, relatedContext: relatedContext, targetLanguage: targetLanguage, glossaryEntries: glossaryEntries)
                let res = try await store.client.aiDraftReply(messageId: input.sourceMessageId, instruction: prompt, outputLanguage: targetLanguage.aiLanguageCode)
                let parsed = AiMeetingPrepEngine.parsePrepResponse(rawText: res.body, input: input, targetLanguage: targetLanguage, localeCode: localeCode)
                report = parsed
                rsvpIntent = parsed.recommendedRsvp
                if let encoded = AiMeetingPrepEngine.encodeReportCache(parsed) {
                    try? await store.client.setTranslationCache(key: cacheKey, contentJson: encoded)
                }
            } catch {
                if isDemoActive {
                    let demo = AiMeetingPrepEngine.demoPrepReport(for: input, targetLanguage: targetLanguage, localeCode: localeCode)
                    report = demo; rsvpIntent = demo.recommendedRsvp
                } else {
                    briefError = lf("meeting_prep.error.prefix", error.localizedDescription)
                }
            }
        } else if isDemoActive {
            let demo = AiMeetingPrepEngine.demoPrepReport(for: input, targetLanguage: targetLanguage, localeCode: localeCode)
            report = demo; rsvpIntent = demo.recommendedRsvp
            if let encoded = AiMeetingPrepEngine.encodeReportCache(demo) {
                try? await store.client.setTranslationCache(key: cacheKey, contentJson: encoded)
            }
        } else {
            let baseline = AiMeetingPrepEngine.baselineFallbackReport(for: input, relatedContext: relatedContext, targetLanguage: targetLanguage, localeCode: localeCode)
            report = baseline; rsvpIntent = baseline.recommendedRsvp
        }
    }

    // MARK: - Shared Helpers

    func contextChip(icon: String, text: String) -> some View {
        HStack(spacing: 4) {
            Image(systemName: icon).font(.system(size: 10.5, weight: .medium)).foregroundStyle(palette.inkTertiary)
            Text(text).plumeFont(PlumeTypography.caption).foregroundStyle(palette.inkSecondary).lineLimit(1)
        }
        .padding(.horizontal, 8).padding(.vertical, 3.5)
        .background(Capsule().fill(palette.surfaceSubtle))
    }

    func statusPill(_ text: String, fg: Color, bg: Color, icon: String? = nil) -> some View {
        HStack(spacing: 4) {
            if let icon { Image(systemName: icon).font(.system(size: 9.5, weight: .semibold)) }
            Text(text).font(.system(size: 10.5, weight: .semibold)).lineLimit(1).fixedSize(horizontal: true, vertical: false)
        }
        .foregroundStyle(fg).padding(.horizontal, 7.5).padding(.vertical, 2.5)
        .background(Capsule().fill(bg))
    }

    func copyWithFeedback(_ value: String, toast: String) {
        let pb = NSPasteboard.general; pb.clearContents(); pb.setString(value, forType: .string)
        store.showActionToast(toast)
    }

    func l(_ key: String) -> String { AiMeetingPrepL10n.string(key, localeCode: localeCode) }
    func lf(_ key: String, _ args: CVarArg...) -> String {
        String(format: AiMeetingPrepL10n.string(key, localeCode: localeCode), locale: store.effectiveLocale, arguments: args)
    }
}
