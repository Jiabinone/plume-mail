import AppKit
import PlumeAppCore
import PlumeModels
import PlumeProductivityKit
import SwiftUI

/// Dedicated 780×580 AI Qualifier, Domain Organization Profiles, and Cross-Language Warm-Intro Studio.
struct ContactsDiscoveryAiStudioSheetView: View {
    @Bindable var store: AppStore
    let contactStore: ContactAutocompleteStore
    let candidates: [FrequentSenderCandidate]
    let domainGroups: [ContactDomainGroup]
    let report: ContactsDiscoveryAiReport?
    let isQualifying: Bool
    let isDemoActive: Bool

    let onRefreshQualification: () -> Void
    let onSaveVerdict: (DiscoveryAiCandidateVerdict, Bool) -> Void
    let onApplyRecommended: (Bool) -> Void
    let onPromoteDomainVip: (String) -> Void
    let onGenerateWarmIntro: (
        _ recipientEmail: String, _ recipientName: String, _ domain: String,
        _ domainBrief: DiscoveryAiDomainBrief?, _ intent: DiscoveryAiWarmIntroIntent,
        _ tone: DiscoveryAiTone, _ targetLanguage: TranslationTargetLanguage,
        _ note: String, _ forceRefresh: Bool
    ) async -> Result<DiscoveryAiWarmIntroDraft, Error>
    let onOpenInCompose: (DiscoveryAiWarmIntroDraft) -> Void

    @Environment(\.dismiss) private var dismiss
    @Environment(\.plumePalette) private var palette
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    @State private var activeTab: DiscoveryAiStudioTab
    @State private var candidateFilter: DiscoveryAiCandidateFilter = .all
    @State private var savedEmails: Set<String> = []
    @State private var selectedRecipientEmail: String = ""
    @State private var selectedRecipientName: String = ""
    @State private var selectedDomain: String = ""
    @State private var introIntent: DiscoveryAiWarmIntroIntent = .warmCheckIn
    @State private var introTone: DiscoveryAiTone = .warm
    @State private var targetLanguage: TranslationTargetLanguage = .en
    @State private var contextNote: String = ""
    @State private var warmIntroDraft: DiscoveryAiWarmIntroDraft? = nil
    @State private var isGeneratingIntro: Bool = false
    @State private var introError: String? = nil
    @State private var introTask: Task<Void, Never>? = nil

    init(
        store: AppStore, contactStore: ContactAutocompleteStore,
        candidates: [FrequentSenderCandidate], domainGroups: [ContactDomainGroup],
        report: ContactsDiscoveryAiReport?, isQualifying: Bool, isDemoActive: Bool,
        initialTab: DiscoveryAiStudioTab, initialRecipientEmail: String?, initialDomain: String?,
        onRefreshQualification: @escaping () -> Void,
        onSaveVerdict: @escaping (DiscoveryAiCandidateVerdict, Bool) -> Void,
        onApplyRecommended: @escaping (Bool) -> Void,
        onPromoteDomainVip: @escaping (String) -> Void,
        onGenerateWarmIntro: @escaping (
            String, String, String, DiscoveryAiDomainBrief?,
            DiscoveryAiWarmIntroIntent, DiscoveryAiTone, TranslationTargetLanguage, String, Bool
        ) async -> Result<DiscoveryAiWarmIntroDraft, Error>,
        onOpenInCompose: @escaping (DiscoveryAiWarmIntroDraft) -> Void
    ) {
        self.store = store; self.contactStore = contactStore; self.candidates = candidates
        self.domainGroups = domainGroups; self.report = report; self.isQualifying = isQualifying
        self.isDemoActive = isDemoActive; self.onRefreshQualification = onRefreshQualification
        self.onSaveVerdict = onSaveVerdict; self.onApplyRecommended = onApplyRecommended
        self.onPromoteDomainVip = onPromoteDomainVip; self.onGenerateWarmIntro = onGenerateWarmIntro
        self.onOpenInCompose = onOpenInCompose
        _activeTab = State(initialValue: initialTab)

        let seed = Self.resolveInitialRecipient(
            recipientEmail: initialRecipientEmail, domain: initialDomain,
            candidates: candidates, domainGroups: domainGroups, report: report
        )
        _selectedRecipientEmail = State(initialValue: seed.email)
        _selectedRecipientName = State(initialValue: seed.name)
        _selectedDomain = State(initialValue: seed.domain)
        _targetLanguage = State(initialValue: seed.language)
        _introTone = State(initialValue: seed.tone)
    }

    private var localeCode: String { store.effectiveLocaleCode }
    private var uiLanguage: TranslationTargetLanguage { TranslationTargetLanguage.from(code: localeCode) }
    private func s(_ key: String) -> String { ContactsDiscoveryAiL10n.string(key, localeCode: localeCode) }
    private func sf(_ key: String, _ args: CVarArg...) -> String {
        String(format: ContactsDiscoveryAiL10n.string(key, localeCode: localeCode), locale: Locale(identifier: localeCode), arguments: args)
    }

    var body: some View {
        VStack(spacing: 0) {
            headerBar
            Divider().overlay(palette.borderSubtle)
            tabBar
            Divider().overlay(palette.borderSubtle)
            Group {
                switch activeTab {
                case .candidates: candidatesTabView
                case .domains: domainsTabView
                case .warmIntro: warmIntroTabView
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
        .frame(width: 780, height: 580)
        .background(palette.canvasDetail)
        .task { if activeTab == .warmIntro && warmIntroDraft == nil && !selectedRecipientEmail.isEmpty { triggerWarmIntroGeneration(forceRefresh: false) } }
        .onChange(of: activeTab) { _, tab in if tab == .warmIntro && warmIntroDraft == nil && !selectedRecipientEmail.isEmpty { triggerWarmIntroGeneration(forceRefresh: false) } }
        .onChange(of: introIntent) { _, _ in if activeTab == .warmIntro && !selectedRecipientEmail.isEmpty { triggerWarmIntroGeneration(forceRefresh: false) } }
        .onChange(of: introTone) { _, _ in if activeTab == .warmIntro && !selectedRecipientEmail.isEmpty { triggerWarmIntroGeneration(forceRefresh: false) } }
        .onChange(of: targetLanguage) { _, _ in if activeTab == .warmIntro && !selectedRecipientEmail.isEmpty { triggerWarmIntroGeneration(forceRefresh: false) } }
        .onDisappear { introTask?.cancel() }
    }

    // MARK: - Header & Tabs

    private var headerBar: some View {
        HStack(spacing: PlumeMetrics.space3) {
            ZStack {
                PlumeMetrics.roundedShape(PlumeMetrics.radiusSm + 1).fill(palette.accentAiSoft)
                PlumeMetrics.roundedShape(PlumeMetrics.radiusSm + 1)
                    .strokeBorder(palette.accentAi.opacity(palette.isDark ? 0.36 : 0.22), lineWidth: 1)
                Image(systemName: "sparkles").font(.system(size: 13.5, weight: .semibold)).foregroundStyle(palette.accentAi)
            }
            .frame(width: 30, height: 30)

            VStack(alignment: .leading, spacing: 1.5) {
                Text(s("disc_ai.studio.title")).plumeFont(PlumeTypography.cardTitle).foregroundStyle(palette.inkPrimary).lineLimit(1)
                Text(s("disc_ai.studio.subtitle")).plumeFont(PlumeTypography.caption).foregroundStyle(palette.inkSecondary).lineLimit(1)
            }
            Spacer(minLength: PlumeMetrics.space2)
            PlumeIconButton(
                systemImage: "arrow.clockwise", isDisabled: isQualifying, size: 26, iconSize: 11.5,
                helpText: s("disc_ai.drawer.refresh"), accessibilityLabelText: s("disc_ai.drawer.refresh"), action: onRefreshQualification
            )
            Button(s("disc_ai.studio.close")) { dismiss() }
                .buttonStyle(SettingsActionButtonStyle(variant: .secondary, compact: true))
                .keyboardShortcut(.escape, modifiers: [])
        }
        .padding(.horizontal, PlumeMetrics.space4)
        .padding(.vertical, PlumeMetrics.space2 + 2)
    }

    private var tabBar: some View {
        HStack(spacing: 6) {
            ForEach(DiscoveryAiStudioTab.allCases) { tab in
                let isSelected = activeTab == tab
                Button {
                    PlumeMotion.perform(PlumeMotion.snappy, reduceMotion: reduceMotion) { activeTab = tab }
                } label: {
                    HStack(spacing: 5) {
                        Image(systemName: tab.systemImage).font(.system(size: 11, weight: isSelected ? .semibold : .medium))
                        Text(tab.localizedTitle(localeCode: localeCode)).plumeFont(PlumeTypography.caption).fontWeight(isSelected ? .semibold : .medium)
                    }
                    .foregroundStyle(isSelected ? palette.inkPrimary : palette.inkSecondary)
                    .padding(.horizontal, 12).padding(.vertical, 5)
                    .background(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm).fill(isSelected ? palette.surfaceCardElevated : Color.clear))
                    .overlay(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm).strokeBorder(isSelected ? palette.borderSubtle : Color.clear, lineWidth: 1))
                }
                .buttonStyle(PlumePressButtonStyle(pressedScale: 0.98, pressedOpacity: 0.94))
                .focusEffectDisabled()
            }
            Spacer()
        }
        .padding(.horizontal, PlumeMetrics.space4).padding(.vertical, 6).background(palette.surfaceSubtle.opacity(0.6))
    }

    // MARK: - Tab 1: Candidates Qualifier

    private var candidatesTabView: some View {
        let activeReport = report ?? ContactsDiscoveryAiEngine.qualifyLocally(
            candidates: candidates, domainGroups: domainGroups, localeCode: localeCode, isDemo: isDemoActive
        )
        let filteredVerdicts = activeReport.verdicts.filter { verdict in
            switch candidateFilter {
            case .all: true
            case .vip: verdict.tier == .promoteVip
            case .save: verdict.tier == .saveContact
            case .noise: verdict.tier == .automatedNoise
            }
        }
        let recCount = activeReport.recommendedSaveVerdicts.count
        let vipCount = activeReport.vipRecommendedVerdicts.count

        return VStack(spacing: 0) {
            HStack(spacing: 8) {
                HStack(spacing: 4) {
                    ForEach(DiscoveryAiCandidateFilter.allCases) { filter in
                        let selected = candidateFilter == filter
                        Button {
                            PlumeMotion.perform(PlumeMotion.snappy, reduceMotion: reduceMotion) { candidateFilter = filter }
                        } label: {
                            Text(filter.localizedTitle(localeCode: localeCode))
                                .plumeFont(PlumeTypography.timestamp).fontWeight(selected ? .semibold : .medium)
                                .foregroundStyle(selected ? palette.inkOnAccent : palette.inkSecondary)
                                .padding(.horizontal, 9).padding(.vertical, 4)
                                .background(Capsule().fill(selected ? palette.accentPrimary : palette.surfaceSubtle))
                        }
                        .buttonStyle(.plain)
                    }
                }
                Spacer()
                if vipCount > 0 {
                    Button {
                        onApplyRecommended(false)
                        for item in activeReport.vipRecommendedVerdicts { savedEmails.insert(item.email) }
                    } label: { Label(sf("disc_ai.candidates.promote_vips_only", Int64(vipCount)), systemImage: "crown.fill") }
                        .buttonStyle(SettingsActionButtonStyle(variant: .secondary, compact: true))
                }
                if recCount > 0 {
                    Button {
                        onApplyRecommended(true)
                        for item in activeReport.recommendedSaveVerdicts { savedEmails.insert(item.email) }
                    } label: { Label(sf("disc_ai.candidates.apply_all", Int64(recCount)), systemImage: "checkmark.circle.fill") }
                        .buttonStyle(SettingsActionButtonStyle(variant: .primary, compact: true))
                }
            }
            .padding(.horizontal, PlumeMetrics.space4).padding(.vertical, 8).background(palette.canvasList.opacity(0.65))
            Divider().overlay(palette.borderSubtle)

            if filteredVerdicts.isEmpty {
                emptyPlaceholder(icon: "person.crop.circle.badge.checkmark", text: s("disc_ai.candidates.empty"))
            } else {
                ScrollView {
                    LazyVStack(spacing: 8) {
                        ForEach(filteredVerdicts) { candidateVerdictRow($0) }
                    }
                    .padding(PlumeMetrics.space4)
                }
            }
        }
    }

    private func candidateVerdictRow(_ verdict: DiscoveryAiCandidateVerdict) -> some View {
        let alreadySaved = savedEmails.contains(verdict.email) || contactStore.suggestion(for: verdict.email) != nil
        let tierTint: (Color, Color) = switch verdict.tier {
        case .promoteVip: (palette.accentStar, palette.accentStarSoft)
        case .saveContact: (palette.accentPrimary, palette.accentPrimarySoft)
        case .needsReview: (palette.accentWarning, palette.accentWarningSoft)
        case .automatedNoise: (palette.inkSecondary, palette.surfaceSubtle)
        }

        return VStack(alignment: .leading, spacing: 6) {
            HStack(spacing: 8) {
                PlumeAvatarBadge(name: verdict.effectiveTitle, size: 28, shape: .circle)
                VStack(alignment: .leading, spacing: 1) {
                    HStack(spacing: 6) {
                        Text(verdict.effectiveTitle).plumeFont(PlumeTypography.callout).fontWeight(.semibold).foregroundStyle(palette.inkPrimary).lineLimit(1)
                        pill(verdict.tier.localizedTitle(localeCode: localeCode), fg: tierTint.0, bg: tierTint.1)
                        pill(verdict.inferredLanguage.nativeName, fg: palette.accentAi, bg: palette.accentAiSoft)
                        pill(verdict.recommendedTone.localizedTitle(localeCode: localeCode), fg: palette.inkSecondary, bg: palette.surfaceSubtle)
                    }
                    HStack(spacing: 6) {
                        Text(verdict.email).plumeFont(PlumeTypography.timestamp).foregroundStyle(palette.inkSecondary)
                        Text("·").plumeFont(PlumeTypography.timestamp).foregroundStyle(palette.inkTertiary)
                        Text(verdict.roleHint).plumeFont(PlumeTypography.timestamp).foregroundStyle(palette.inkSecondary)
                        Text("·").plumeFont(PlumeTypography.timestamp).foregroundStyle(palette.inkTertiary)
                        Text(sf("disc_ai.candidates.confidence", Int64(verdict.confidence))).plumeFont(PlumeTypography.timestamp).foregroundStyle(palette.inkTertiary)
                    }
                }
                Spacer(minLength: 4)
                HStack(spacing: 6) {
                    Button(s("disc_ai.candidates.action.intro")) {
                        jumpToWarmIntro(
                            email: verdict.email, name: verdict.effectiveTitle, domain: verdict.domain,
                            language: verdict.inferredLanguage, tone: verdict.recommendedTone
                        )
                    }
                    .buttonStyle(SettingsActionButtonStyle(variant: .secondary, compact: true))

                    if alreadySaved {
                        pill(s("disc_ai.candidates.action.saved_done"), fg: palette.accentSuccess, bg: palette.accentSuccessSoft)
                    } else {
                        Button(s("disc_ai.candidates.action.save")) {
                            onSaveVerdict(verdict, false); savedEmails.insert(verdict.email)
                        }
                        .buttonStyle(SettingsActionButtonStyle(variant: .secondary, compact: true))

                        Button {
                            onSaveVerdict(verdict, true); savedEmails.insert(verdict.email)
                        } label: { Label(s("disc_ai.candidates.action.save_vip"), systemImage: "crown.fill") }
                            .buttonStyle(SettingsActionButtonStyle(variant: .primary, compact: true))
                    }
                }
            }
            if !verdict.rationale.isEmpty {
                Text(verdict.rationale).plumeFont(PlumeTypography.caption).foregroundStyle(palette.inkSecondary).fixedSize(horizontal: false, vertical: true)
            }
        }
        .padding(10)
        .background(PlumeMetrics.roundedShape(PlumeMetrics.radiusMd).fill(palette.surfaceCard))
        .overlay(PlumeMetrics.roundedShape(PlumeMetrics.radiusMd).strokeBorder(palette.borderSubtle, lineWidth: 1))
    }

    // MARK: - Tab 2: Domain Org Profiles

    private var domainsTabView: some View {
        let activeReport = report ?? ContactsDiscoveryAiEngine.qualifyLocally(
            candidates: candidates, domainGroups: domainGroups, localeCode: localeCode, isDemo: isDemoActive
        )
        return Group {
            if activeReport.domainBriefs.isEmpty {
                emptyPlaceholder(icon: "building.2.crop.circle", text: s("disc_ai.domains.empty"))
            } else {
                ScrollView {
                    LazyVStack(spacing: 10) {
                        ForEach(activeReport.domainBriefs) { domainBriefCard($0) }
                    }
                    .padding(PlumeMetrics.space4)
                }
            }
        }
    }

    private func domainBriefCard(_ brief: DiscoveryAiDomainBrief) -> some View {
        let group = domainGroups.first(where: { $0.domain == brief.domain })
        let isAllVip = group?.allVip ?? (brief.vipCount >= brief.memberCount)
        let firstMember = group?.members.first
        let firstCand = candidates.first(where: { $0.domain == brief.domain })

        return VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 8) {
                ZStack {
                    PlumeMetrics.roundedShape(PlumeMetrics.radiusSm).fill(palette.accentPrimarySoft)
                    Image(systemName: "building.2.fill").font(.system(size: 12, weight: .semibold)).foregroundStyle(palette.accentPrimary)
                }
                .frame(width: 28, height: 28)

                VStack(alignment: .leading, spacing: 1) {
                    HStack(spacing: 6) {
                        Text(brief.orgLabel).plumeFont(PlumeTypography.cardTitle).foregroundStyle(palette.inkPrimary)
                        pill("@\(brief.domain)", fg: palette.inkSecondary, bg: palette.surfaceSubtle)
                        pill(brief.inferredLanguage.nativeName, fg: palette.accentAi, bg: palette.accentAiSoft)
                    }
                    Text(sf("disc_ai.domains.member_vip", Int64(brief.memberCount), Int64(brief.vipCount)))
                        .plumeFont(PlumeTypography.timestamp).foregroundStyle(palette.inkSecondary)
                }
                Spacer(minLength: 4)

                Button {
                    let targetEmail = firstMember?.email ?? firstCand?.email ?? ""
                    let targetName = firstMember?.effectiveTitle ?? firstCand?.effectiveTitle ?? brief.orgLabel
                    jumpToWarmIntro(
                        email: targetEmail, name: targetName, domain: brief.domain, language: brief.inferredLanguage,
                        tone: (brief.inferredLanguage == .ja || brief.inferredLanguage == .de) ? .formal : .warm
                    )
                } label: { Label(s("disc_ai.domains.draft_intro"), systemImage: "globe") }
                    .buttonStyle(SettingsActionButtonStyle(variant: .secondary, compact: true))

                if isAllVip {
                    pill(s("disc_ai.domains.all_vip"), fg: palette.accentStar, bg: palette.accentStarSoft)
                } else {
                    Button { onPromoteDomainVip(brief.domain) } label: {
                        Label(s("disc_ai.domains.promote_domain"), systemImage: "crown.fill")
                    }
                    .buttonStyle(SettingsActionButtonStyle(variant: .primary, compact: true))
                }
            }

            Text(brief.relationshipSummary).plumeFont(PlumeTypography.caption).foregroundStyle(palette.inkPrimary).fixedSize(horizontal: false, vertical: true)

            HStack(spacing: 10) {
                briefHintBox(title: s("disc_ai.domains.etiquette_label"), text: brief.etiquetteHint, tint: palette.accentAi, bg: palette.accentAiSoft.opacity(0.4))
                briefHintBox(title: s("disc_ai.domains.action_label"), text: brief.recommendedAction, tint: palette.accentPrimary, bg: palette.accentPrimarySoft.opacity(0.4))
            }
        }
        .padding(12)
        .background(PlumeMetrics.roundedShape(PlumeMetrics.radiusMd).fill(palette.surfaceCard))
        .overlay(PlumeMetrics.roundedShape(PlumeMetrics.radiusMd).strokeBorder(palette.borderSubtle, lineWidth: 1))
    }

    private func briefHintBox(title: String, text: String, tint: Color, bg: Color) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(title).plumeFont(PlumeTypography.timestamp).fontWeight(.semibold).foregroundStyle(tint)
            Text(text).plumeFont(PlumeTypography.timestamp).foregroundStyle(palette.inkSecondary)
        }
        .padding(8).frame(maxWidth: .infinity, alignment: .leading)
        .background(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm).fill(bg))
    }

    // MARK: - Tab 3: Warm-Intro Composer

    private var warmIntroTabView: some View {
        VStack(spacing: 0) {
            introControlsBar
            Divider().overlay(palette.borderSubtle)
            introNoteBar
            Divider().overlay(palette.borderSubtle)

            if isGeneratingIntro {
                VStack(spacing: 8) {
                    ProgressView().controlSize(.regular)
                    Text(s("disc_ai.intro.generating")).plumeFont(PlumeTypography.caption).foregroundStyle(palette.inkSecondary)
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            } else if let introError {
                VStack(spacing: 8) {
                    Image(systemName: "exclamationmark.triangle.fill").font(.system(size: 22)).foregroundStyle(palette.accentDanger)
                    Text(introError).plumeFont(PlumeTypography.caption).foregroundStyle(palette.accentDanger).multilineTextAlignment(.center).frame(maxWidth: 440)
                    Button(s("disc_ai.intro.regenerate")) { triggerWarmIntroGeneration(forceRefresh: true) }
                        .buttonStyle(SettingsActionButtonStyle(variant: .secondary, compact: true))
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            } else if let activeDraft = warmIntroDraft {
                introEditorAndBackTranslation(activeDraft)
            } else {
                emptyPlaceholder(icon: "globe", text: s("disc_ai.intro.select_hint"))
            }

            Divider().overlay(palette.borderSubtle)
            introFooterBar
        }
    }

    private var introControlsBar: some View {
        let glossaryCount = TranslationGlossaryStore.shared.enabledCount
        return HStack(spacing: 10) {
            recipientMenu
            HStack(spacing: 4) {
                Text(s("disc_ai.intro.intent_label")).plumeFont(PlumeTypography.timestamp).fontWeight(.semibold).foregroundStyle(palette.inkSecondary)
                Picker("", selection: $introIntent) {
                    ForEach(DiscoveryAiWarmIntroIntent.allCases) { Text($0.localizedTitle(localeCode: localeCode)).tag($0) }
                }.labelsHidden().controlSize(.small).frame(width: 126)
            }
            HStack(spacing: 4) {
                Text(s("disc_ai.intro.tone_label")).plumeFont(PlumeTypography.timestamp).fontWeight(.semibold).foregroundStyle(palette.inkSecondary)
                Picker("", selection: $introTone) {
                    ForEach(DiscoveryAiTone.allCases) { Text($0.localizedTitle(localeCode: localeCode)).tag($0) }
                }.labelsHidden().controlSize(.small).frame(width: 92)
            }
            HStack(spacing: 4) {
                Text(s("disc_ai.intro.lang_label")).plumeFont(PlumeTypography.timestamp).fontWeight(.semibold).foregroundStyle(palette.inkSecondary)
                Picker("", selection: $targetLanguage) {
                    ForEach(TranslationTargetLanguage.allCases) { Text($0.nativeName).tag($0) }
                }.labelsHidden().controlSize(.small).frame(width: 106)
            }
            Spacer(minLength: 4)
            if glossaryCount > 0 {
                pill(sf("disc_ai.intro.glossary_active", Int64(glossaryCount)), fg: palette.accentAi, bg: palette.accentAiSoft)
            }
        }
        .padding(.horizontal, PlumeMetrics.space4).padding(.vertical, 8).background(palette.canvasList.opacity(0.65))
    }

    private var recipientMenu: some View {
        Menu {
            if !candidates.isEmpty {
                Section(s("disc_ai.studio.tab.candidates")) {
                    ForEach(candidates.prefix(15)) { cand in
                        Button {
                            let v = report?.verdicts.first(where: { $0.email == cand.email })
                            let lang = v?.inferredLanguage ?? ContactsDiscoveryAiEngine.inferLanguage(email: cand.email, displayName: cand.displayName, domain: cand.domain)
                            jumpToWarmIntro(email: cand.email, name: cand.effectiveTitle, domain: cand.domain, language: lang, tone: v?.recommendedTone ?? .warm)
                        } label: { Text("\(cand.effectiveTitle) (\(cand.email))") }
                    }
                }
            }
            let orgGroups = domainGroups.filter { !$0.isPersonalWebmail }
            if !orgGroups.isEmpty {
                Section(s("disc_ai.studio.tab.domains")) {
                    ForEach(orgGroups.prefix(10)) { group in
                        if let first = group.members.first {
                            Button {
                                let lang = ContactsDiscoveryAiEngine.inferLanguage(email: first.email, displayName: first.displayName, domain: group.domain)
                                jumpToWarmIntro(email: first.email, name: first.effectiveTitle, domain: group.domain, language: lang, tone: (lang == .ja || lang == .de) ? .formal : .warm)
                            } label: { Text("@\(group.domain) — \(first.effectiveTitle)") }
                        }
                    }
                }
            }
        } label: {
            HStack(spacing: 4) {
                Image(systemName: "person.crop.circle").font(.system(size: 11, weight: .semibold))
                Text(selectedRecipientName.isEmpty ? (selectedRecipientEmail.isEmpty ? s("disc_ai.intro.recipient_label") : selectedRecipientEmail) : selectedRecipientName)
                    .plumeFont(PlumeTypography.caption).lineLimit(1)
            }
            .foregroundStyle(palette.inkPrimary)
            .padding(.horizontal, 8).padding(.vertical, 4)
            .background(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm).fill(palette.surfaceCard))
            .overlay(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm).strokeBorder(palette.borderSubtle, lineWidth: 1))
        }
        .menuStyle(.borderlessButton).frame(maxWidth: 180)
    }

    private var introNoteBar: some View {
        HStack(spacing: 8) {
            Text(s("disc_ai.intro.note_label")).plumeFont(PlumeTypography.timestamp).fontWeight(.semibold).foregroundStyle(palette.inkSecondary)
            TextField(s("disc_ai.intro.note_placeholder"), text: $contextNote).textFieldStyle(.roundedBorder).font(.system(size: 12))
            Button { triggerWarmIntroGeneration(forceRefresh: true) } label: {
                Label(s(warmIntroDraft == nil ? "disc_ai.intro.generate" : "disc_ai.intro.regenerate"), systemImage: "sparkles")
            }
            .buttonStyle(SettingsActionButtonStyle(variant: .primary, compact: true))
            .disabled(isGeneratingIntro || selectedRecipientEmail.isEmpty)
        }
        .padding(.horizontal, PlumeMetrics.space4).padding(.vertical, 8).background(palette.surfaceSubtle.opacity(0.45))
    }

    private func introEditorAndBackTranslation(_ activeDraft: DiscoveryAiWarmIntroDraft) -> some View {
        let liveCheck = ContactsDiscoveryAiEngine.verifyWarmIntroFacts(
            recipientName: selectedRecipientName, recipientEmail: selectedRecipientEmail,
            domain: selectedDomain, note: contextNote, subject: activeDraft.subject, body: activeDraft.body
        )
        return VStack(spacing: 0) {
            HStack(spacing: 0) {
                ScrollView {
                    VStack(alignment: .leading, spacing: 8) {
                        HStack {
                            Text(sf("disc_ai.intro.target_pane", activeDraft.targetLanguage.nativeName))
                                .plumeFont(PlumeTypography.caption).fontWeight(.semibold).foregroundStyle(palette.inkPrimary)
                            Spacer()
                            Button { copyDraft(activeDraft) } label: { Label(s("disc_ai.intro.copy_draft"), systemImage: "doc.on.doc") }
                                .buttonStyle(SettingsActionButtonStyle(variant: .secondary, compact: true))
                        }
                        Text(s("disc_ai.intro.subject_label")).plumeFont(PlumeTypography.timestamp).fontWeight(.semibold).foregroundStyle(palette.inkSecondary)
                        TextField("", text: Binding(get: { warmIntroDraft?.subject ?? "" }, set: { warmIntroDraft?.subject = $0 }))
                            .textFieldStyle(.roundedBorder).font(.system(size: 12, weight: .medium))

                        Text(s("disc_ai.intro.body_label")).plumeFont(PlumeTypography.timestamp).fontWeight(.semibold).foregroundStyle(palette.inkSecondary)
                        TextEditor(text: Binding(get: { warmIntroDraft?.body ?? "" }, set: { warmIntroDraft?.body = $0 }))
                            .font(.system(size: 12)).scrollContentBackground(.hidden).padding(7)
                            .frame(minHeight: 170, maxHeight: 220)
                            .background(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm).fill(palette.surfaceCard))
                            .overlay(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm).strokeBorder(palette.borderSubtle, lineWidth: 1))
                    }
                    .padding(PlumeMetrics.space3 + 2)
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)

                Divider().overlay(palette.borderSubtle)

                ScrollView {
                    VStack(alignment: .leading, spacing: 10) {
                        HStack(spacing: 5) {
                            Image(systemName: "character.bubble").font(.system(size: 11.5, weight: .semibold)).foregroundStyle(palette.accentAi)
                            Text(sf("disc_ai.intro.back_pane", uiLanguage.nativeName)).plumeFont(PlumeTypography.caption).fontWeight(.semibold).foregroundStyle(palette.inkPrimary)
                        }
                        VStack(alignment: .leading, spacing: 6) {
                            if !activeDraft.backTranslatedSubject.isEmpty {
                                Text(activeDraft.backTranslatedSubject).plumeFont(PlumeTypography.caption).fontWeight(.semibold).foregroundStyle(palette.inkPrimary).textSelection(.enabled)
                            }
                            Text(activeDraft.backTranslatedBody).plumeFont(PlumeTypography.caption).foregroundStyle(palette.inkSecondary).fixedSize(horizontal: false, vertical: true).textSelection(.enabled)
                        }
                        .padding(10).frame(maxWidth: .infinity, alignment: .leading)
                        .background(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm).fill(palette.surfaceCard))
                        .overlay(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm).strokeBorder(palette.borderSubtle, lineWidth: 0.75))

                        if !activeDraft.etiquetteNote.isEmpty {
                            VStack(alignment: .leading, spacing: 4) {
                                HStack(spacing: 5) {
                                    Image(systemName: "sparkles").font(.system(size: 10.5, weight: .semibold)).foregroundStyle(palette.accentPrimary)
                                    Text(s("disc_ai.intro.etiquette_title")).plumeFont(PlumeTypography.timestamp).fontWeight(.semibold).foregroundStyle(palette.inkPrimary)
                                }
                                Text(activeDraft.etiquetteNote).plumeFont(PlumeTypography.timestamp).foregroundStyle(palette.inkSecondary).fixedSize(horizontal: false, vertical: true)
                            }
                            .padding(9).frame(maxWidth: .infinity, alignment: .leading)
                            .background(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm).fill(palette.accentAiSoft.opacity(0.45)))
                            .overlay(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm).strokeBorder(palette.accentAi.opacity(0.22), lineWidth: 0.75))
                        }
                    }
                    .padding(PlumeMetrics.space3 + 2)
                }
                .frame(width: 300).frame(maxHeight: .infinity).background(palette.canvasList.opacity(0.55))
            }

            Divider().overlay(palette.borderSubtle)

            HStack(spacing: 8) {
                Image(systemName: liveCheck.isClean ? "checkmark.shield.fill" : "exclamationmark.triangle.fill")
                    .font(.system(size: 11.5, weight: .semibold))
                    .foregroundStyle(liveCheck.isClean ? palette.accentSuccess : palette.accentWarning)
                Text(liveCheck.isClean ? s("disc_ai.intro.fact_clean") : sf("disc_ai.intro.fact_missing", Int64(liveCheck.missingTokens.count)))
                    .plumeFont(PlumeTypography.timestamp)
                    .foregroundStyle(liveCheck.isClean ? palette.accentSuccess : palette.accentWarning)
                Spacer()
                if !liveCheck.missingTokens.isEmpty {
                    Button(s("disc_ai.intro.fact_reinsert")) { reinsertMissingTokens(liveCheck.missingTokens) }
                        .buttonStyle(SettingsActionButtonStyle(variant: .secondary, compact: true))
                }
            }
            .padding(.horizontal, PlumeMetrics.space4).padding(.vertical, 6).background(palette.surfaceSubtle.opacity(0.6))
        }
    }

    private var introFooterBar: some View {
        HStack(spacing: 8) {
            Spacer()
            Button { if let activeDraft = warmIntroDraft { copyBilingual(activeDraft) } } label: {
                Label(s("disc_ai.intro.copy_bilingual"), systemImage: "doc.on.doc")
            }
            .buttonStyle(SettingsActionButtonStyle(variant: .secondary, compact: true))
            .disabled(warmIntroDraft == nil || isGeneratingIntro)

            Button {
                if let activeDraft = warmIntroDraft { onOpenInCompose(activeDraft); dismiss() }
            } label: { Label(s("disc_ai.intro.open_compose"), systemImage: "paperplane.fill") }
                .buttonStyle(SettingsActionButtonStyle(variant: .primary, compact: true))
                .disabled(warmIntroDraft == nil || isGeneratingIntro)
        }
        .padding(.horizontal, PlumeMetrics.space4).padding(.vertical, PlumeMetrics.space2 + 2).background(palette.surfaceCard)
    }

    // MARK: - Helpers

    private func jumpToWarmIntro(email: String, name: String, domain: String, language: TranslationTargetLanguage, tone: DiscoveryAiTone) {
        selectedRecipientEmail = email; selectedRecipientName = name; selectedDomain = domain
        targetLanguage = language; introTone = tone; warmIntroDraft = nil
        PlumeMotion.perform(PlumeMotion.snappy, reduceMotion: reduceMotion) { activeTab = .warmIntro }
        triggerWarmIntroGeneration(forceRefresh: false)
    }

    private func triggerWarmIntroGeneration(forceRefresh: Bool) {
        introTask?.cancel()
        introTask = Task { @MainActor in
            introError = nil; isGeneratingIntro = true
            defer { isGeneratingIntro = false }
            let domainBrief = report?.domainBriefs.first(where: { $0.domain == selectedDomain })
            let result = await onGenerateWarmIntro(
                selectedRecipientEmail, selectedRecipientName, selectedDomain, domainBrief,
                introIntent, introTone, targetLanguage, contextNote, forceRefresh
            )
            guard !Task.isCancelled else { return }
            switch result {
            case .success(let generated): warmIntroDraft = generated
            case .failure(let error): introError = sf("disc_ai.error.intro_failed", error.localizedDescription)
            }
        }
    }

    private func reinsertMissingTokens(_ missing: [String]) {
        guard var current = warmIntroDraft, !missing.isEmpty else { return }
        current.body = current.body.trimmingCharacters(in: .whitespacesAndNewlines) + "\n\n" + missing.joined(separator: " · ")
        warmIntroDraft = current
    }

    private func copyDraft(_ activeDraft: DiscoveryAiWarmIntroDraft) {
        NSPasteboard.general.clearContents()
        NSPasteboard.general.setString("\(activeDraft.subject)\n\n\(activeDraft.body)", forType: .string)
        store.showActionToast(s("disc_ai.feedback.draft_copied"))
    }

    private func copyBilingual(_ activeDraft: DiscoveryAiWarmIntroDraft) {
        let text = "\(activeDraft.subject)\n\n\(activeDraft.body)\n\n--- \(uiLanguage.nativeName) ---\n\(activeDraft.backTranslatedSubject)\n\n\(activeDraft.backTranslatedBody)"
        NSPasteboard.general.clearContents()
        NSPasteboard.general.setString(text, forType: .string)
        store.showActionToast(s("disc_ai.feedback.bilingual_copied"))
    }

    private func emptyPlaceholder(icon: String, text: String) -> some View {
        VStack(spacing: 8) {
            Spacer()
            Image(systemName: icon).font(.system(size: 26)).foregroundStyle(palette.inkTertiary)
            Text(text).plumeFont(PlumeTypography.caption).foregroundStyle(palette.inkSecondary)
            Spacer()
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    private func pill(_ text: String, fg: Color, bg: Color) -> some View {
        Text(text).plumeFont(PlumeTypography.timestamp).fontWeight(.semibold).foregroundStyle(fg)
            .padding(.horizontal, 6).padding(.vertical, 2).background(Capsule().fill(bg))
            .lineLimit(1).fixedSize(horizontal: true, vertical: false)
    }

    private static func resolveInitialRecipient(
        recipientEmail: String?, domain: String?,
        candidates: [FrequentSenderCandidate], domainGroups: [ContactDomainGroup], report: ContactsDiscoveryAiReport?
    ) -> (email: String, name: String, domain: String, language: TranslationTargetLanguage, tone: DiscoveryAiTone) {
        if let recipientEmail, !recipientEmail.isEmpty {
            let norm = ContactsDirectoryBuilder.normalizeEmail(recipientEmail)
            if let cand = candidates.first(where: { $0.email == norm }) {
                let v = report?.verdicts.first(where: { $0.email == norm })
                let lang = v?.inferredLanguage ?? ContactsDiscoveryAiEngine.inferLanguage(email: cand.email, displayName: cand.displayName, domain: cand.domain)
                return (cand.email, cand.effectiveTitle, cand.domain, lang, v?.recommendedTone ?? .warm)
            }
        }
        if let domain, !domain.isEmpty {
            let normDomain = domain.lowercased()
            if let cand = candidates.first(where: { $0.domain == normDomain }) {
                let v = report?.verdicts.first(where: { $0.email == cand.email })
                let lang = v?.inferredLanguage ?? ContactsDiscoveryAiEngine.inferLanguage(email: cand.email, displayName: cand.displayName, domain: cand.domain)
                return (cand.email, cand.effectiveTitle, cand.domain, lang, v?.recommendedTone ?? .warm)
            }
            if let member = domainGroups.first(where: { $0.domain == normDomain })?.members.first {
                let lang = ContactsDiscoveryAiEngine.inferLanguage(email: member.email, displayName: member.displayName, domain: normDomain)
                return (member.email, member.effectiveTitle, normDomain, lang, (lang == .ja || lang == .de) ? .formal : .warm)
            }
        }
        if let first = candidates.first {
            let v = report?.verdicts.first(where: { $0.email == first.email })
            let lang = v?.inferredLanguage ?? ContactsDiscoveryAiEngine.inferLanguage(email: first.email, displayName: first.displayName, domain: first.domain)
            return (first.email, first.effectiveTitle, first.domain, lang, v?.recommendedTone ?? .warm)
        }
        if let firstGroup = domainGroups.first(where: { !$0.isPersonalWebmail }), let member = firstGroup.members.first {
            let lang = ContactsDiscoveryAiEngine.inferLanguage(email: member.email, displayName: member.displayName, domain: firstGroup.domain)
            return (member.email, member.effectiveTitle, firstGroup.domain, lang, .warm)
        }
        return ("", "", "", .en, .warm)
    }
}
