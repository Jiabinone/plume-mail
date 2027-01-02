import PlumeAppCore
import PlumeModels
import PlumeProductivityKit
import SwiftUI

/// Dedicated 740×580 Atelier Studio for cross-meeting bilingual executive digest,
/// portfolio conflict & triage matrix, and pre-read / handover pack composer
/// with native back-translation verification and 1-click Compose handoff.
package struct MeetingsAgendaAiStudioSheetView: View {
    package let briefing: MeetingsAgendaAiBriefing?
    package let scopedItems: [MeetingAgendaItem]
    package let draft: MeetingsAgendaAiDraft?
    package let isLoadingBriefing: Bool
    package let isGeneratingDraft: Bool
    package let isTranslatingSecondary: Bool
    package let errorMessage: String?
    package let isAiEnabled: Bool
    package let isDemoActive: Bool
    package let glossaryCount: Int
    package let didCopyHandover: Bool
    package let localeCode: String

    @Binding package var scope: MeetingsAgendaAiFocusScope
    @Binding package var targetLanguage: TranslationTargetLanguage
    @Binding package var draftIntent: MeetingsAgendaAiDraftIntent
    @Binding package var draftTargetLanguage: TranslationTargetLanguage
    @Binding package var draftSubject: String
    @Binding package var draftBody: String
    @Binding package var customGuidance: String
    @Binding package var checkedChecklistItems: Set<String>

    package let onRefreshBriefing: () -> Void
    package let onRetranslateSecondary: () -> Void
    package let onGenerateDraft: (Bool) -> Void
    package let onVerifyEditedDraft: () -> Void
    package let onCopyMarkdownHandover: () -> Void
    package let onCopyDraft: () -> Void
    package let onOpenInCompose: () -> Void
    package let onOpenMeetingPrep: (String) -> Void
    package let onOpenSourceEmail: (String) -> Void
    package let onOpenSettings: () -> Void
    package let onClose: () -> Void

    @Environment(\.plumePalette) private var palette
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var activeTab: MeetingsAgendaAiStudioTab = .executiveDigest
    @State private var showSecondaryMirror: Bool = true
    @State private var selectedTierFilter: MeetingsAgendaTriageTier? = nil

    package init(
        briefing: MeetingsAgendaAiBriefing?, scopedItems: [MeetingAgendaItem], draft: MeetingsAgendaAiDraft?,
        isLoadingBriefing: Bool, isGeneratingDraft: Bool, isTranslatingSecondary: Bool, errorMessage: String?,
        isAiEnabled: Bool, isDemoActive: Bool, glossaryCount: Int, didCopyHandover: Bool, localeCode: String,
        scope: Binding<MeetingsAgendaAiFocusScope>, targetLanguage: Binding<TranslationTargetLanguage>,
        draftIntent: Binding<MeetingsAgendaAiDraftIntent>, draftTargetLanguage: Binding<TranslationTargetLanguage>,
        draftSubject: Binding<String>, draftBody: Binding<String>, customGuidance: Binding<String>,
        checkedChecklistItems: Binding<Set<String>>,
        onRefreshBriefing: @escaping () -> Void, onRetranslateSecondary: @escaping () -> Void,
        onGenerateDraft: @escaping (Bool) -> Void, onVerifyEditedDraft: @escaping () -> Void,
        onCopyMarkdownHandover: @escaping () -> Void, onCopyDraft: @escaping () -> Void,
        onOpenInCompose: @escaping () -> Void, onOpenMeetingPrep: @escaping (String) -> Void,
        onOpenSourceEmail: @escaping (String) -> Void, onOpenSettings: @escaping () -> Void,
        onClose: @escaping () -> Void
    ) {
        self.briefing = briefing; self.scopedItems = scopedItems; self.draft = draft
        self.isLoadingBriefing = isLoadingBriefing; self.isGeneratingDraft = isGeneratingDraft
        self.isTranslatingSecondary = isTranslatingSecondary; self.errorMessage = errorMessage
        self.isAiEnabled = isAiEnabled; self.isDemoActive = isDemoActive; self.glossaryCount = glossaryCount
        self.didCopyHandover = didCopyHandover; self.localeCode = localeCode
        self._scope = scope; self._targetLanguage = targetLanguage; self._draftIntent = draftIntent
        self._draftTargetLanguage = draftTargetLanguage; self._draftSubject = draftSubject
        self._draftBody = draftBody; self._customGuidance = customGuidance; self._checkedChecklistItems = checkedChecklistItems
        self.onRefreshBriefing = onRefreshBriefing; self.onRetranslateSecondary = onRetranslateSecondary
        self.onGenerateDraft = onGenerateDraft; self.onVerifyEditedDraft = onVerifyEditedDraft
        self.onCopyMarkdownHandover = onCopyMarkdownHandover; self.onCopyDraft = onCopyDraft
        self.onOpenInCompose = onOpenInCompose; self.onOpenMeetingPrep = onOpenMeetingPrep
        self.onOpenSourceEmail = onOpenSourceEmail; self.onOpenSettings = onOpenSettings; self.onClose = onClose
    }

    private func s(_ key: String) -> String { MeetingsAgendaAiL10n.string(key, localeCode: localeCode) }

    private func sf(_ key: String, _ args: CVarArg...) -> String {
        let locale = Locale(identifier: AppLanguage.from(code: localeCode) == .zhHans ? "zh_Hans" : "en")
        return String(format: s(key), locale: locale, arguments: args)
    }

    private var nativeLanguage: TranslationTargetLanguage { TranslationTargetLanguage.from(code: localeCode) }

    package var body: some View {
        VStack(spacing: 0) {
            headerBar
            Divider().overlay(palette.borderSubtle)
            tabBar
            Divider().overlay(palette.borderSubtle)
            if let errorMessage, !errorMessage.isEmpty {
                errorBanner(errorMessage)
                Divider().overlay(palette.borderSubtle)
            }
            Group {
                switch activeTab {
                case .executiveDigest: executiveDigestTab
                case .triageMatrix: triageMatrixTab
                case .handoverStudio: handoverStudioTab
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            Divider().overlay(palette.borderSubtle)
            footerBar
        }
        .frame(width: 740, height: 580)
        .background(palette.canvasDetail)
        .onChange(of: activeTab) { _, tab in
            if tab == .handoverStudio && draft == nil && !isGeneratingDraft { onGenerateDraft(false) }
        }
        .onChange(of: draftIntent) { _, _ in if activeTab == .handoverStudio { onGenerateDraft(false) } }
        .onChange(of: draftTargetLanguage) { _, _ in if activeTab == .handoverStudio { onGenerateDraft(false) } }
    }

    // MARK: - Header & Tab Bar

    private var headerBar: some View {
        HStack(spacing: PlumeMetrics.space3) {
            ZStack {
                PlumeMetrics.roundedShape(PlumeMetrics.radiusSm + 1).fill(palette.accentAiSoft)
                PlumeMetrics.roundedShape(PlumeMetrics.radiusSm + 1).strokeBorder(palette.accentAi.opacity(palette.isDark ? 0.36 : 0.22), lineWidth: 1)
                Image(systemName: "sparkles").font(.system(size: 14, weight: .semibold)).foregroundStyle(palette.accentAi)
            }
            .frame(width: 32, height: 32)

            VStack(alignment: .leading, spacing: 2) {
                HStack(spacing: 6) {
                    Text(s("meetings_agenda_ai.studio.title")).plumeFont(PlumeTypography.cardTitle).foregroundStyle(palette.inkPrimary).lineLimit(1)
                    if let briefing {
                        pill(briefing.source.localizedBadge(isDemo: isDemoActive, localeCode: localeCode),
                             fg: briefing.source == .ai ? palette.accentAi : palette.inkSecondary,
                             bg: briefing.source == .ai ? palette.accentAiSoft : palette.surfaceSubtle)
                    }
                    if glossaryCount > 0 {
                        pill(sf("meetings_agenda_ai.badge.glossary", Int64(glossaryCount)), fg: palette.accentPrimary, bg: palette.accentPrimarySoft)
                    }
                }
                Text(sf("meetings_agenda_ai.studio.subtitle", Int64(scopedItems.count), targetLanguage.nativeName))
                    .plumeFont(PlumeTypography.caption).foregroundStyle(palette.inkSecondary).lineLimit(1)
            }

            Spacer(minLength: PlumeMetrics.space2)

            Picker("", selection: $targetLanguage) {
                ForEach(TranslationTargetLanguage.allCases) { Text($0.nativeName).tag($0) }
            }
            .labelsHidden().frame(width: 110)
            .onChange(of: targetLanguage) { _, _ in onRefreshBriefing() }

            PlumeIconButton(systemImage: "arrow.clockwise", isDisabled: isLoadingBriefing, size: 26, iconSize: 11.5,
                            helpText: s("meetings_agenda_ai.drawer.refresh"), accessibilityLabelText: s("meetings_agenda_ai.drawer.refresh"),
                            action: onRefreshBriefing)

            Button(s("meetings_agenda_ai.studio.close"), action: onClose)
                .buttonStyle(SettingsActionButtonStyle(variant: .secondary, compact: true))
                .keyboardShortcut(.escape, modifiers: [])
        }
        .padding(.horizontal, PlumeMetrics.space4).padding(.vertical, PlumeMetrics.space2 + 4)
    }

    private var tabBar: some View {
        ViewThatFits(in: .horizontal) {
            HStack(spacing: PlumeMetrics.space2) {
                tabButtons
                Spacer(minLength: PlumeMetrics.space2)
                scopePicker
            }
            VStack(alignment: .leading, spacing: 6) {
                HStack(spacing: PlumeMetrics.space2) { tabButtons }
                HStack(spacing: PlumeMetrics.space2) { scopePicker; Spacer() }
            }
        }
        .padding(.horizontal, PlumeMetrics.space4).padding(.vertical, PlumeMetrics.space2)
        .background(palette.surfaceSubtle.opacity(0.45))
    }

    private var tabButtons: some View {
        ForEach(MeetingsAgendaAiStudioTab.allCases) { tab in
            let selected = activeTab == tab
            Button {
                PlumeMotion.perform(PlumeMotion.snappy, reduceMotion: reduceMotion) { activeTab = tab }
            } label: {
                HStack(spacing: 5) {
                    Image(systemName: tab.systemImage).font(.system(size: 11, weight: .semibold))
                    Text(tab.localizedTitle(localeCode: localeCode))
                        .plumeFont(PlumeTypography.caption).fontWeight(selected ? .semibold : .medium).lineLimit(1)
                }
                .foregroundStyle(selected ? palette.accentAi : palette.inkSecondary)
                .padding(.horizontal, 10).padding(.vertical, 5)
                .background(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm).fill(selected ? palette.accentAiSoft : palette.surfaceCard))
                .overlay(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm).strokeBorder(selected ? palette.accentAi.opacity(0.45) : palette.borderSubtle, lineWidth: 1))
            }
            .buttonStyle(PlumePressButtonStyle()).fixedSize(horizontal: true, vertical: false)
        }
    }

    private var scopePicker: some View {
        HStack(spacing: 4) {
            ForEach(MeetingsAgendaAiFocusScope.allCases) { option in
                let active = scope == option
                Button {
                    scope = option
                    onRefreshBriefing()
                } label: {
                    Text(option.localizedTitle(localeCode: localeCode))
                        .font(.system(size: 10.5, weight: active ? .semibold : .medium))
                        .foregroundStyle(active ? palette.inkPrimary : palette.inkSecondary)
                        .padding(.horizontal, 8).padding(.vertical, 4)
                        .background(Capsule().fill(active ? palette.surfaceCardElevated : palette.surfaceSubtle))
                }
                .buttonStyle(.plain).fixedSize(horizontal: true, vertical: false)
            }
        }
    }

    // MARK: - Tab 1: Executive Digest

    private var executiveDigestTab: some View {
        ScrollView(.vertical) {
            VStack(alignment: .leading, spacing: PlumeMetrics.space3) {
                if !isAiEnabled && !isDemoActive { offlineBanner }
                if isLoadingBriefing && briefing == nil {
                    loadingBox(s("meetings_agenda_ai.drawer.loading"))
                } else if let briefing {
                    digestCard(briefing)
                    conflictAdviceCard(briefing)
                    themesCard(briefing)
                    checklistCard(briefing)
                } else {
                    Text(s("meetings_agenda_ai.drawer.empty"))
                        .plumeFont(PlumeTypography.callout).foregroundStyle(palette.inkSecondary)
                        .frame(maxWidth: .infinity, alignment: .center).padding(.vertical, PlumeMetrics.space6)
                }
            }
            .padding(PlumeMetrics.space4)
        }
    }

    private func digestCard(_ briefing: MeetingsAgendaAiBriefing) -> some View {
        PlumeGlassCard(
            cornerRadius: PlumeMetrics.radiusMd, padding: EdgeInsets(top: 12, leading: 14, bottom: 12, trailing: 14),
            elevation: .flat, accentBarColor: palette.accentAi, tint: palette.accentAi
        ) {
            VStack(alignment: .leading, spacing: 8) {
                HStack(spacing: 6) {
                    Text(s("meetings_agenda_ai.studio.executive_summary")).plumeFont(PlumeTypography.sectionHeader).foregroundStyle(palette.accentAi)
                    Spacer()
                    if !briefing.secondarySummary.isEmpty {
                        Button {
                            PlumeMotion.perform(PlumeMotion.snappy, reduceMotion: reduceMotion) { showSecondaryMirror.toggle() }
                        } label: {
                            Text(s(showSecondaryMirror ? "meetings_agenda_ai.studio.hide_secondary" : "meetings_agenda_ai.studio.show_secondary"))
                                .plumeFont(PlumeTypography.timestamp).foregroundStyle(palette.accentPrimary)
                        }.buttonStyle(.plain)
                    }
                    PlumeSubtlePillButton(title: s("meetings_agenda_ai.studio.translate_secondary"), systemImage: "globe",
                                          horizontalPadding: 7, isLoading: isTranslatingSecondary, action: onRetranslateSecondary)
                }
                Text(briefing.headline).plumeFont(PlumeTypography.cardTitle).foregroundStyle(palette.inkPrimary).fixedSize(horizontal: false, vertical: true)
                Text(briefing.executiveSummary).plumeFont(PlumeTypography.callout).foregroundStyle(palette.inkSecondary).fixedSize(horizontal: false, vertical: true)

                if showSecondaryMirror && !briefing.secondarySummary.isEmpty {
                    VStack(alignment: .leading, spacing: 4) {
                        Text(sf("meetings_agenda_ai.studio.secondary_summary", nativeLanguage.nativeName))
                            .plumeFont(PlumeTypography.timestamp).fontWeight(.semibold).foregroundStyle(palette.inkTertiary)
                        if !briefing.secondaryHeadline.isEmpty {
                            Text(briefing.secondaryHeadline).plumeFont(PlumeTypography.caption).fontWeight(.semibold)
                                .foregroundStyle(palette.inkPrimary).fixedSize(horizontal: false, vertical: true)
                        }
                        Text(briefing.secondarySummary).plumeFont(PlumeTypography.caption)
                            .foregroundStyle(palette.inkSecondary).fixedSize(horizontal: false, vertical: true)
                    }
                    .padding(10).frame(maxWidth: .infinity, alignment: .leading)
                    .background(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm).fill(palette.surfaceSubtle))
                }
            }
        }
    }

    private func conflictAdviceCard(_ briefing: MeetingsAgendaAiBriefing) -> some View {
        let hasConflicts = scopedItems.contains(where: \.hasConflict)
        let tint = hasConflicts ? palette.accentDanger : palette.accentSuccess
        return VStack(alignment: .leading, spacing: 5) {
            HStack(spacing: 6) {
                Image(systemName: hasConflicts ? "exclamationmark.triangle.fill" : "checkmark.circle.fill")
                    .font(.system(size: 11.5, weight: .semibold)).foregroundStyle(tint)
                Text(s("meetings_agenda_ai.studio.conflict_guidance")).plumeFont(PlumeTypography.sectionHeader).foregroundStyle(palette.inkPrimary)
            }
            Text(briefing.conflictAdvice).plumeFont(PlumeTypography.callout).foregroundStyle(palette.inkSecondary).fixedSize(horizontal: false, vertical: true)
        }
        .padding(12).frame(maxWidth: .infinity, alignment: .leading)
        .background(PlumeMetrics.roundedShape(PlumeMetrics.radiusMd).fill(palette.surfaceCard))
        .overlay(PlumeMetrics.roundedShape(PlumeMetrics.radiusMd).strokeBorder(tint.opacity(0.35), lineWidth: 1))
    }

    private func themesCard(_ briefing: MeetingsAgendaAiBriefing) -> some View {
        VStack(alignment: .leading, spacing: 7) {
            Text(s("meetings_agenda_ai.studio.themes")).plumeFont(PlumeTypography.sectionHeader).foregroundStyle(palette.inkPrimary)
            ForEach(Array(briefing.crossMeetingThemes.enumerated()), id: \.offset) { _, theme in
                HStack(alignment: .top, spacing: 7) {
                    Circle().fill(palette.accentAi).frame(width: 5, height: 5).padding(.top, 6)
                    Text(theme).plumeFont(PlumeTypography.callout).foregroundStyle(palette.inkSecondary).fixedSize(horizontal: false, vertical: true)
                }
            }
        }
        .padding(12).frame(maxWidth: .infinity, alignment: .leading)
        .background(PlumeMetrics.roundedShape(PlumeMetrics.radiusMd).fill(palette.surfaceCard))
        .overlay(PlumeMetrics.roundedShape(PlumeMetrics.radiusMd).strokeBorder(palette.borderSubtle, lineWidth: 1))
    }

    private func checklistCard(_ briefing: MeetingsAgendaAiBriefing) -> some View {
        let doneCount = briefing.prepChecklist.filter { checkedChecklistItems.contains($0) }.count
        return VStack(alignment: .leading, spacing: 7) {
            HStack {
                Text(s("meetings_agenda_ai.studio.prep_checklist")).plumeFont(PlumeTypography.sectionHeader).foregroundStyle(palette.inkPrimary)
                Spacer()
                pill(sf("meetings_agenda_ai.studio.checklist_progress", Int64(doneCount), Int64(briefing.prepChecklist.count)),
                     fg: palette.accentPrimary, bg: palette.accentPrimarySoft)
            }
            ForEach(Array(briefing.prepChecklist.enumerated()), id: \.offset) { _, item in
                let checked = checkedChecklistItems.contains(item)
                Button {
                    PlumeMotion.perform(PlumeMotion.snappy, reduceMotion: reduceMotion) {
                        if checked { checkedChecklistItems.remove(item) } else { checkedChecklistItems.insert(item) }
                    }
                } label: {
                    HStack(alignment: .top, spacing: 8) {
                        Image(systemName: checked ? "checkmark.circle.fill" : "circle")
                            .font(.system(size: 13, weight: .semibold))
                            .foregroundStyle(checked ? palette.accentSuccess : palette.inkTertiary).padding(.top, 1)
                        Text(item).plumeFont(PlumeTypography.callout)
                            .foregroundStyle(checked ? palette.inkTertiary : palette.inkPrimary)
                            .strikethrough(checked, color: palette.inkTertiary).fixedSize(horizontal: false, vertical: true)
                    }.frame(maxWidth: .infinity, alignment: .leading).contentShape(Rectangle())
                }.buttonStyle(.plain)
            }
        }
        .padding(12).frame(maxWidth: .infinity, alignment: .leading)
        .background(PlumeMetrics.roundedShape(PlumeMetrics.radiusMd).fill(palette.surfaceCard))
        .overlay(PlumeMetrics.roundedShape(PlumeMetrics.radiusMd).strokeBorder(palette.borderSubtle, lineWidth: 1))
    }

    // MARK: - Tab 2: Triage & Conflict Matrix

    private var triageMatrixTab: some View {
        VStack(alignment: .leading, spacing: PlumeMetrics.space3) {
            PlumeFlowLayout(horizontalSpacing: 6, verticalSpacing: 6) {
                tierFilterChip(nil, title: s("meetings_agenda_ai.tier.all"))
                ForEach(MeetingsAgendaTriageTier.allCases) { tier in
                    tierFilterChip(tier, title: tier.localizedTitle(localeCode: localeCode))
                }
            }
            let ranks = (briefing?.rankedMeetings ?? []).filter { selectedTierFilter == nil || $0.tier == selectedTierFilter }
            if ranks.isEmpty {
                Text(s("meetings_agenda_ai.studio.matrix_empty")).plumeFont(PlumeTypography.callout)
                    .foregroundStyle(palette.inkSecondary).frame(maxWidth: .infinity, maxHeight: .infinity)
            } else {
                ScrollView(.vertical) {
                    LazyVStack(spacing: PlumeMetrics.space2 + 2) {
                        ForEach(ranks) { triageMatrixCard($0) }
                    }
                }
            }
        }
        .padding(PlumeMetrics.space4)
    }

    private func tierFilterChip(_ tier: MeetingsAgendaTriageTier?, title: String) -> some View {
        let active = selectedTierFilter == tier
        return Button {
            PlumeMotion.perform(PlumeMotion.snappy, reduceMotion: reduceMotion) { selectedTierFilter = tier }
        } label: {
            Text(title).plumeFont(PlumeTypography.caption).fontWeight(active ? .semibold : .medium)
                .foregroundStyle(active ? palette.accentPrimary : palette.inkSecondary)
                .padding(.horizontal, 10).padding(.vertical, 5)
                .background(Capsule().fill(active ? palette.accentPrimarySoft : palette.surfaceCard))
                .overlay(Capsule().strokeBorder(active ? palette.accentPrimary.opacity(0.4) : palette.borderSubtle, lineWidth: 1))
        }.buttonStyle(.plain)
    }

    private func triageMatrixCard(_ rank: MeetingsAgendaAiMeetingRank) -> some View {
        let tint = tierTint(rank.tier)
        return VStack(alignment: .leading, spacing: 7) {
            HStack(spacing: 8) {
                HStack(spacing: 4) {
                    Image(systemName: rank.tier.systemImage).font(.system(size: 10, weight: .semibold))
                    Text(rank.tier.localizedTitle(localeCode: localeCode)).font(.system(size: 10.5, weight: .semibold))
                }
                .foregroundStyle(tint).padding(.horizontal, 8).padding(.vertical, 3)
                .background(Capsule().fill(tint.opacity(palette.isDark ? 0.2 : 0.12)))

                Text(rank.title).plumeFont(PlumeTypography.callout).fontWeight(.semibold).foregroundStyle(palette.inkPrimary).lineLimit(1)
                Spacer(minLength: 4)
                Text(rank.organizer).plumeFont(PlumeTypography.timestamp).foregroundStyle(palette.inkTertiary).lineLimit(1)
            }
            HStack(alignment: .top, spacing: PlumeMetrics.space3) {
                VStack(alignment: .leading, spacing: 2) {
                    Text(s("meetings_agenda_ai.studio.readiness_gap")).font(.system(size: 10, weight: .semibold)).foregroundStyle(palette.inkTertiary)
                    Text(rank.readinessGap).plumeFont(PlumeTypography.caption).foregroundStyle(palette.inkSecondary).fixedSize(horizontal: false, vertical: true)
                }.frame(maxWidth: .infinity, alignment: .leading)
                VStack(alignment: .leading, spacing: 2) {
                    Text(s("meetings_agenda_ai.studio.recommended_action")).font(.system(size: 10, weight: .semibold)).foregroundStyle(palette.inkTertiary)
                    Text(rank.recommendedAction).plumeFont(PlumeTypography.caption).foregroundStyle(palette.inkPrimary).fixedSize(horizontal: false, vertical: true)
                }.frame(maxWidth: .infinity, alignment: .leading)
            }
            HStack(spacing: 8) {
                if !rank.secondaryAction.isEmpty {
                    Text("\(s("meetings_agenda_ai.studio.secondary_action")): \(rank.secondaryAction)")
                        .plumeFont(PlumeTypography.timestamp).foregroundStyle(palette.inkTertiary).lineLimit(1)
                }
                Spacer(minLength: 4)
                PlumeSubtlePillButton(title: s("meetings_agenda_ai.drawer.open_prep"), systemImage: "sparkles", horizontalPadding: 8) {
                    onOpenMeetingPrep(rank.meetingId)
                }
                PlumeSubtlePillButton(title: s("meetings_agenda_ai.drawer.open_email"), systemImage: "envelope.open", horizontalPadding: 8) {
                    onOpenSourceEmail(rank.meetingId)
                }
            }
        }
        .padding(11)
        .background(PlumeMetrics.roundedShape(PlumeMetrics.radiusMd).fill(palette.surfaceCard))
        .overlay(PlumeMetrics.roundedShape(PlumeMetrics.radiusMd).strokeBorder(palette.borderSubtle, lineWidth: 1))
    }

    // MARK: - Tab 3: Pre-Read & Handover Studio

    private var handoverStudioTab: some View {
        ScrollView(.vertical) {
            VStack(alignment: .leading, spacing: PlumeMetrics.space3) {
                composerControlsCard
                if isGeneratingDraft && draft == nil {
                    loadingBox(s("meetings_agenda_ai.compose.generating"))
                } else {
                    draftEditorCard
                    backTranslationVerificationCard
                }
            }
            .padding(PlumeMetrics.space4)
        }
    }

    private var composerControlsCard: some View {
        VStack(alignment: .leading, spacing: PlumeMetrics.space2 + 2) {
            Text(s("meetings_agenda_ai.compose.intent_label")).plumeFont(PlumeTypography.sectionHeader).foregroundStyle(palette.inkSecondary)
            HStack(spacing: 8) {
                ForEach(MeetingsAgendaAiDraftIntent.allCases) { intent in
                    let selected = draftIntent == intent
                    Button {
                        PlumeMotion.perform(PlumeMotion.snappy, reduceMotion: reduceMotion) { draftIntent = intent }
                    } label: {
                        HStack(spacing: 5) {
                            Image(systemName: intent.systemImage).font(.system(size: 11, weight: .semibold))
                            Text(intent.localizedTitle(localeCode: localeCode)).plumeFont(PlumeTypography.caption)
                                .fontWeight(selected ? .semibold : .medium).lineLimit(1)
                        }
                        .foregroundStyle(selected ? palette.accentAi : palette.inkPrimary)
                        .padding(.horizontal, 10).padding(.vertical, 6)
                        .background(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm).fill(selected ? palette.accentAiSoft : palette.surfaceSubtle))
                        .overlay(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm).strokeBorder(selected ? palette.accentAi.opacity(0.45) : palette.borderSubtle, lineWidth: 1))
                    }.buttonStyle(PlumePressButtonStyle())
                }
            }
            HStack(spacing: PlumeMetrics.space2) {
                VStack(alignment: .leading, spacing: 4) {
                    Text(s("meetings_agenda_ai.compose.lang_label")).plumeFont(PlumeTypography.timestamp).foregroundStyle(palette.inkTertiary)
                    Picker("", selection: $draftTargetLanguage) {
                        ForEach(TranslationTargetLanguage.allCases) { Text($0.nativeName).tag($0) }
                    }.labelsHidden().frame(width: 120)
                }
                VStack(alignment: .leading, spacing: 4) {
                    Text(s("meetings_agenda_ai.compose.guidance_label")).plumeFont(PlumeTypography.timestamp).foregroundStyle(palette.inkTertiary)
                    TextField(s("meetings_agenda_ai.compose.guidance_placeholder"), text: $customGuidance)
                        .textFieldStyle(.roundedBorder).plumeFont(PlumeTypography.callout)
                }
                PlumeSubtlePillButton(title: s("meetings_agenda_ai.compose.generate"), systemImage: "sparkles",
                                      prominentTint: palette.accentAi, horizontalPadding: 11, isLoading: isGeneratingDraft) {
                    onGenerateDraft(true)
                }.padding(.top, 16)
            }
        }
        .padding(12)
        .background(PlumeMetrics.roundedShape(PlumeMetrics.radiusMd).fill(palette.surfaceCard))
        .overlay(PlumeMetrics.roundedShape(PlumeMetrics.radiusMd).strokeBorder(palette.borderSubtle, lineWidth: 1))
    }

    private var draftEditorCard: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(s("meetings_agenda_ai.compose.subject")).plumeFont(PlumeTypography.timestamp).fontWeight(.semibold).foregroundStyle(palette.inkTertiary)
            TextField("", text: $draftSubject).textFieldStyle(.roundedBorder).plumeFont(PlumeTypography.callout)
            Text(s("meetings_agenda_ai.compose.body")).plumeFont(PlumeTypography.timestamp).fontWeight(.semibold).foregroundStyle(palette.inkTertiary)
            TextEditor(text: $draftBody).font(.system(size: 12.5)).scrollContentBackground(.hidden)
                .padding(8).frame(minHeight: 130, maxHeight: 160)
                .background(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm).fill(palette.surfaceSubtle))
                .overlay(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm).strokeBorder(palette.borderSubtle, lineWidth: 1))
        }
        .padding(12)
        .background(PlumeMetrics.roundedShape(PlumeMetrics.radiusMd).fill(palette.surfaceCard))
        .overlay(PlumeMetrics.roundedShape(PlumeMetrics.radiusMd).strokeBorder(palette.borderSubtle, lineWidth: 1))
    }

    private var backTranslationVerificationCard: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack {
                HStack(spacing: 5) {
                    Image(systemName: "checkmark.shield.fill").font(.system(size: 11, weight: .semibold)).foregroundStyle(palette.accentSuccess)
                    Text(sf("meetings_agenda_ai.compose.back_translation", nativeLanguage.nativeName))
                        .plumeFont(PlumeTypography.sectionHeader).foregroundStyle(palette.inkPrimary)
                }
                Spacer()
                PlumeSubtlePillButton(
                    title: isTranslatingSecondary ? s("meetings_agenda_ai.compose.verifying") : s("meetings_agenda_ai.compose.verify_edited"),
                    systemImage: "arrow.triangle.2.circlepath", horizontalPadding: 8, isLoading: isTranslatingSecondary, action: onVerifyEditedDraft
                )
            }
            if let draft {
                if !draft.backTranslationSubject.isEmpty {
                    Text(draft.backTranslationSubject).plumeFont(PlumeTypography.caption).fontWeight(.semibold)
                        .foregroundStyle(palette.inkPrimary).fixedSize(horizontal: false, vertical: true)
                }
                Text(draft.backTranslationBody).plumeFont(PlumeTypography.caption)
                    .foregroundStyle(palette.inkSecondary).fixedSize(horizontal: false, vertical: true)
            }
        }
        .padding(12)
        .background(PlumeMetrics.roundedShape(PlumeMetrics.radiusMd).fill(palette.surfaceSubtle))
        .overlay(PlumeMetrics.roundedShape(PlumeMetrics.radiusMd).strokeBorder(palette.borderSubtle, lineWidth: 1))
    }

    // MARK: - Footer & Helpers

    private var footerBar: some View {
        HStack(spacing: PlumeMetrics.space2) {
            PlumeSubtlePillButton(
                title: didCopyHandover ? s("meetings_agenda_ai.drawer.copied_md") : s("meetings_agenda_ai.compose.copy_handover"),
                systemImage: didCopyHandover ? "checkmark" : "doc.on.doc", horizontalPadding: 10, action: onCopyMarkdownHandover
            ).disabled(briefing == nil)

            if activeTab == .handoverStudio {
                PlumeSubtlePillButton(title: s("meetings_agenda_ai.compose.copy_draft"), systemImage: "square.on.square",
                                      horizontalPadding: 10, action: onCopyDraft)
                    .disabled(draftBody.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
            }
            Spacer()
            if activeTab == .handoverStudio {
                Button(action: onOpenInCompose) {
                    HStack(spacing: 6) {
                        Image(systemName: "square.and.pencil").font(.system(size: 11.5, weight: .semibold))
                        Text(s("meetings_agenda_ai.compose.open_compose")).plumeFont(PlumeTypography.caption).fontWeight(.semibold)
                    }
                    .foregroundStyle(palette.inkOnAccent).padding(.horizontal, 14).padding(.vertical, 7)
                    .background(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm).fill(palette.accentPrimary))
                }
                .buttonStyle(PlumePressButtonStyle())
                .disabled(draftBody.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
            }
        }
        .padding(.horizontal, PlumeMetrics.space4).padding(.vertical, PlumeMetrics.space2 + 4)
    }

    private var offlineBanner: some View {
        HStack(spacing: 8) {
            Image(systemName: "info.circle.fill").foregroundStyle(palette.accentAi)
            Text(s("meetings_agenda_ai.drawer.offline_hint")).plumeFont(PlumeTypography.caption).foregroundStyle(palette.inkSecondary)
            Spacer()
            Button(s("meetings_agenda_ai.drawer.open_settings"), action: onOpenSettings)
                .buttonStyle(SettingsActionButtonStyle(variant: .secondary, compact: true))
        }
        .padding(10).background(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm).fill(palette.accentAiSoft.opacity(0.5)))
    }

    private func errorBanner(_ message: String) -> some View {
        HStack(spacing: 6) {
            Image(systemName: "exclamationmark.triangle.fill").foregroundStyle(palette.accentWarning)
            Text(message).plumeFont(PlumeTypography.caption).foregroundStyle(palette.accentWarning).lineLimit(2)
            Spacer()
        }.padding(.horizontal, PlumeMetrics.space4).padding(.vertical, 7).background(palette.accentWarningSoft)
    }

    private func loadingBox(_ text: String) -> some View {
        HStack(spacing: 8) {
            ProgressView().controlSize(.small)
            Text(text).plumeFont(PlumeTypography.callout).foregroundStyle(palette.inkSecondary)
        }.frame(maxWidth: .infinity).padding(.vertical, PlumeMetrics.space6)
    }

    private func pill(_ text: String, fg: Color, bg: Color) -> some View {
        Text(text).font(.system(size: 10, weight: .semibold)).foregroundStyle(fg)
            .padding(.horizontal, 7).padding(.vertical, 2.5).background(Capsule().fill(bg)).fixedSize(horizontal: true, vertical: false)
    }

    private func tierTint(_ tier: MeetingsAgendaTriageTier) -> Color {
        switch tier {
        case .rescheduleCandidate: return palette.accentDanger
        case .mustAttend: return palette.accentPrimary
        case .prepNeeded: return palette.accentOtp
        case .delegateOrAsync: return palette.inkSecondary
        }
    }
}
