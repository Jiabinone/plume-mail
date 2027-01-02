import AppKit
import PlumeAppCore
import PlumeClient
import PlumeModels
import PlumeProductivityKit
import SwiftUI

enum SignatureAiStudioTab: String, CaseIterable, Identifiable {
    case parser, delta, intro
    var id: String { rawValue }
    func localizedTitle(localeCode: String) -> String {
        SignatureHarvesterAiL10n.string("sig_ai.studio.tab.\(rawValue)", localeCode: localeCode)
    }
}

/// Dedicated `860×620` modal studio for AI multilingual signature parsing,
/// cross-cultural title normalization, CRM delta diff & enrichment write-back,
/// and culturally calibrated bilingual intro outreach.
struct SignatureHarvesterAiStudioSheetView: View {
    @Bindable var store: AppStore
    let cards: [HarvestedContactCard]
    let bodiesByMessageId: [String: String]
    let contactStore: ContactAutocompleteStore
    @Binding var selectedEmail: String?
    @Binding var enrichedProfiles: [String: SignatureAiEnrichedProfile]
    let appliedEmails: Set<String>
    let isDemoActive: Bool
    let onApplyEnrichment: (HarvestedContactCard, SignatureAiEnrichedProfile) -> Void

    @Environment(\.dismiss) private var dismiss
    @Environment(\.openWindow) private var openWindow
    @Environment(\.openSettings) private var openSettings
    @Environment(\.plumePalette) private var palette
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    @State private var activeTab: SignatureAiStudioTab = .parser
    @State private var searchQuery: String = ""
    @State private var isParsingProfile: Bool = false
    @State private var parseError: String? = nil
    @State private var parseTask: Task<Void, Never>? = nil
    @State private var showReasoning: Bool = false

    @State private var introLanguage: TranslationTargetLanguage = .en
    @State private var introPurpose: SignatureAiIntroPurpose = .saveContactAndIntro
    @State private var introFormality: SignatureAiFormalityLevel = .business
    @State private var introDrafts: [String: SignatureAiIntroDraft] = [:]
    @State private var isGeneratingIntro: Bool = false
    @State private var introError: String? = nil
    @State private var introTask: Task<Void, Never>? = nil

    private var localeCode: String { store.effectiveLocaleCode }
    private var nativeLanguage: TranslationTargetLanguage { TranslationTargetLanguage.from(code: localeCode) }
    private func s(_ key: String) -> String { SignatureHarvesterAiL10n.string(key, localeCode: localeCode) }
    private func sf(_ key: String, _ args: CVarArg...) -> String {
        String(format: s(key), locale: Locale(identifier: localeCode), arguments: args)
    }

    private var activeCards: [HarvestedContactCard] { cards.filter { !$0.isDismissed } }

    private var filteredCards: [HarvestedContactCard] {
        let q = searchQuery.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        guard !q.isEmpty else { return activeCards }
        return activeCards.filter {
            $0.effectiveName.lowercased().contains(q) || $0.email.lowercased().contains(q)
                || ($0.jobTitle ?? "").lowercased().contains(q) || ($0.company ?? "").lowercased().contains(q)
        }
    }

    private var selectedCard: HarvestedContactCard? {
        if let selectedEmail, let match = activeCards.first(where: { $0.email == selectedEmail }) { return match }
        return activeCards.first
    }

    private var currentProfile: SignatureAiEnrichedProfile? {
        selectedCard.flatMap { enrichedProfiles[$0.email] }
    }

    var body: some View {
        VStack(spacing: 0) {
            headerBar
            Divider().overlay(palette.borderSubtle)
            HStack(spacing: 0) {
                leftContactRail.frame(width: 245).background(palette.canvasList.opacity(0.65))
                Divider().overlay(palette.borderSubtle)
                rightWorkspace.frame(maxWidth: .infinity, maxHeight: .infinity)
            }
        }
        .frame(width: 860, height: 620)
        .background(palette.canvasDetail)
        .task {
            if selectedEmail == nil { selectedEmail = activeCards.first?.email }
            if let card = selectedCard { await ensureProfileLoaded(for: card, forceRefresh: false) }
        }
        .onChange(of: selectedEmail) { _, _ in
            parseError = nil; introError = nil
            if let card = selectedCard { Task { @MainActor in await ensureProfileLoaded(for: card, forceRefresh: false) } }
        }
        .onChange(of: activeTab) { _, newTab in
            if newTab == .intro, let card = selectedCard, let prof = currentProfile {
                triggerIntroGeneration(for: card, profile: prof, forceRefresh: false)
            }
        }
        .onChange(of: introLanguage) { _, _ in regenerateIntroIfVisible() }
        .onChange(of: introPurpose) { _, _ in regenerateIntroIfVisible() }
        .onChange(of: introFormality) { _, _ in regenerateIntroIfVisible() }
        .onDisappear { parseTask?.cancel(); introTask?.cancel() }
    }

    // MARK: - Header & Left Rail

    private var headerBar: some View {
        HStack(spacing: PlumeMetrics.space3) {
            ZStack {
                PlumeMetrics.roundedShape(PlumeMetrics.radiusSm + 1).fill(palette.accentAiSoft)
                PlumeMetrics.roundedShape(PlumeMetrics.radiusSm + 1).strokeBorder(palette.accentAi.opacity(palette.isDark ? 0.36 : 0.22), lineWidth: 1)
                Image(systemName: "sparkles").font(.system(size: 13.5, weight: .semibold)).foregroundStyle(palette.accentAi)
            }.frame(width: 30, height: 30)

            VStack(alignment: .leading, spacing: 1.5) {
                Text(s("sig_ai.studio.title")).plumeFont(PlumeTypography.cardTitle).foregroundStyle(palette.inkPrimary).lineLimit(1)
                Text(s("sig_ai.studio.subtitle")).plumeFont(PlumeTypography.caption).foregroundStyle(palette.inkSecondary).lineLimit(1)
            }
            Spacer(minLength: PlumeMetrics.space2)
            Button(s("sig_ai.studio.close")) { dismiss() }
                .buttonStyle(SettingsActionButtonStyle(variant: .primary, compact: true))
                .keyboardShortcut(.escape, modifiers: [])
        }
        .padding(.horizontal, PlumeMetrics.space4)
        .padding(.vertical, PlumeMetrics.space3)
    }

    private var leftContactRail: some View {
        VStack(spacing: 0) {
            HStack(spacing: 6) {
                Image(systemName: "magnifyingglass").font(.system(size: 11.5)).foregroundStyle(palette.inkTertiary)
                TextField(s("sig_ai.studio.search_placeholder"), text: $searchQuery).textFieldStyle(.plain).plumeFont(PlumeTypography.caption)
            }
            .padding(.horizontal, 8).padding(.vertical, 6)
            .background(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm).fill(palette.surfaceSubtle))
            .overlay(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm).strokeBorder(palette.borderSubtle, lineWidth: 1))
            .padding(PlumeMetrics.space2 + 2)

            Divider().overlay(palette.borderSubtle)
            ScrollView {
                LazyVStack(spacing: 4) { ForEach(filteredCards) { leftRailRow($0) } }.padding(PlumeMetrics.space2)
            }
        }
    }

    private func leftRailRow(_ card: HarvestedContactCard) -> some View {
        let isSelected = selectedCard?.email == card.email
        let lang = enrichedProfiles[card.email]?.detectedLanguage
            ?? SignatureHarvesterAiEngine.detectLanguage(for: card, rawSignature: bodiesByMessageId[card.sourceMessageId] ?? "")
        let isEnriched = enrichedProfiles[card.email] != nil
        let isApplied = appliedEmails.contains(card.email)

        return Button {
            PlumeMotion.perform(PlumeMotion.snappy, reduceMotion: reduceMotion) { selectedEmail = card.email }
        } label: {
            HStack(spacing: 8) {
                PlumeAvatarBadge(name: card.effectiveName, color: deterministicAvatarColor(for: card.email), size: 28, shape: .circle)
                VStack(alignment: .leading, spacing: 2) {
                    HStack(spacing: 4) {
                        Text(card.effectiveName).plumeFont(PlumeTypography.caption).fontWeight(.semibold).foregroundStyle(palette.inkPrimary).lineLimit(1)
                        Spacer(minLength: 2)
                        Text(lang.rawValue.uppercased()).font(.system(size: 9, weight: .bold, design: .monospaced))
                            .foregroundStyle(palette.accentAi).padding(.horizontal, 4).padding(.vertical, 1).background(Capsule().fill(palette.accentAiSoft))
                    }
                    Text(card.roleSummary ?? card.email).plumeFont(PlumeTypography.timestamp).foregroundStyle(palette.inkSecondary).lineLimit(1)
                }
                if isApplied || isEnriched {
                    Image(systemName: isApplied ? "checkmark.seal.fill" : "checkmark.circle.fill")
                        .font(.system(size: 11)).foregroundStyle(isApplied ? palette.accentSuccess : palette.accentPrimary)
                }
            }
            .padding(.horizontal, 8).padding(.vertical, 7)
            .background(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm).fill(isSelected ? palette.surfaceSelection : Color.clear))
            .overlay(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm).strokeBorder(isSelected ? palette.surfaceSelectionBorder : Color.clear, lineWidth: 1))
        }
        .buttonStyle(.plain).focusEffectDisabled()
    }

    // MARK: - Right Workspace

    @ViewBuilder
    private var rightWorkspace: some View {
        if let card = selectedCard {
            VStack(spacing: 0) {
                workspaceTopBar(card: card)
                Divider().overlay(palette.borderSubtle)
                tabContent(card: card).frame(maxWidth: .infinity, maxHeight: .infinity)
            }
        } else {
            VStack(spacing: PlumeMetrics.space2) {
                Image(systemName: "person.text.rectangle").font(.system(size: 28)).foregroundStyle(palette.inkTertiary)
                Text(s("sig_ai.drawer.empty")).plumeFont(PlumeTypography.caption).foregroundStyle(palette.inkSecondary)
            }.frame(maxWidth: .infinity, maxHeight: .infinity)
        }
    }

    private func workspaceTopBar(card: HarvestedContactCard) -> some View {
        HStack(spacing: 8) {
            VStack(alignment: .leading, spacing: 2) {
                HStack(spacing: 6) {
                    Text(currentProfile?.effectiveDisplayName ?? card.effectiveName).plumeFont(PlumeTypography.cardTitle).foregroundStyle(palette.inkPrimary).lineLimit(1)
                    if let profile = currentProfile {
                        statusBadge(for: profile)
                        badgePill(profile.seniorityTier.localizedTitle(localeCode: localeCode), fg: palette.accentPrimary, bg: palette.accentPrimarySoft)
                    }
                    if appliedEmails.contains(card.email) {
                        badgePill(s("sig_ai.badge.applied"), fg: palette.accentSuccess, bg: palette.accentSuccessSoft)
                    }
                }
                Text(card.email).plumeFont(PlumeTypography.timestamp).foregroundStyle(palette.inkSecondary).lineLimit(1)
            }
            Spacer(minLength: 8)
            Picker("", selection: $activeTab) {
                ForEach(SignatureAiStudioTab.allCases) { Text($0.localizedTitle(localeCode: localeCode)).tag($0) }
            }
            .pickerStyle(.segmented).labelsHidden().frame(width: 375)
        }
        .padding(.horizontal, PlumeMetrics.space4).padding(.vertical, 10)
        .background(palette.surfaceCard.opacity(0.7))
    }

    @ViewBuilder
    private func tabContent(card: HarvestedContactCard) -> some View {
        if isParsingProfile && currentProfile == nil {
            VStack(spacing: PlumeMetrics.space2) {
                ProgressView()
                Text(s("sig_ai.parser.parsing")).plumeFont(PlumeTypography.caption).foregroundStyle(palette.inkSecondary)
            }.frame(maxWidth: .infinity, maxHeight: .infinity)
        } else if let profile = currentProfile {
            switch activeTab {
            case .parser: parserTab(card: card, profile: profile)
            case .delta: deltaTab(card: card, profile: profile)
            case .intro: introTab(card: card, profile: profile)
            }
        } else {
            ProgressView().frame(maxWidth: .infinity, maxHeight: .infinity)
        }
    }

    // MARK: - Tab 1: AI Bilingual Parser

    private func parserTab(card: HarvestedContactCard, profile: SignatureAiEnrichedProfile) -> some View {
        let rawSnippet = SignatureHarvesterAiEngine.extractSignatureSnippet(from: bodiesByMessageId[card.sourceMessageId], fallbackCard: card, localeCode: localeCode)
        return ScrollView {
            VStack(alignment: .leading, spacing: PlumeMetrics.space3) {
                if !store.settings.ai.enabled && !isDemoActive { disabledAiBanner }
                if let parseError { errorBanner(parseError) }

                VStack(alignment: .leading, spacing: 6) {
                    HStack {
                        Text(s("sig_ai.parser.raw_signature")).plumeFont(PlumeTypography.sectionHeader).foregroundStyle(palette.inkSecondary)
                        Spacer()
                        Button { triggerProfileRefresh(for: card) } label: { Label(s("sig_ai.parser.refresh"), systemImage: "arrow.clockwise") }
                            .buttonStyle(SettingsActionButtonStyle(variant: .secondary, compact: true)).disabled(isParsingProfile)
                    }
                    Text(rawSnippet).font(.system(size: 11.5, design: .monospaced)).foregroundStyle(palette.inkSecondary).textSelection(.enabled)
                        .padding(10).frame(maxWidth: .infinity, alignment: .leading)
                        .background(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm).fill(palette.surfaceSubtle))
                        .overlay(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm).strokeBorder(palette.borderSubtle, lineWidth: 1))
                }

                LazyVGrid(columns: [GridItem(.flexible(), spacing: 10), GridItem(.flexible(), spacing: 10)], spacing: 10) {
                    infoCard(label: s("sig_ai.parser.native_name"), value: profile.nativeDisplayName, icon: "person.text.rectangle")
                    infoCard(label: s("sig_ai.parser.romanized_name"), value: profile.romanizedDisplayName, icon: "character.phonetic")
                    infoCard(label: s("sig_ai.parser.title_zh"), value: profile.localizedTitleZh, icon: "briefcase.fill")
                    infoCard(label: s("sig_ai.parser.title_en"), value: profile.localizedTitleEn, icon: "building.columns.fill")
                    infoCard(label: s("sig_ai.parser.org_dept"), value: profile.translatedDepartment.isEmpty ? profile.organization : "\(profile.organization) · \(profile.translatedDepartment)", icon: "building.2.fill")
                    infoCard(label: s("sig_ai.parser.location_tz"), value: liveClockLabel(for: profile), icon: "clock.fill")
                    infoCard(label: s("sig_ai.parser.etiquette"), value: "\(profile.detectedLanguage.nativeName) · \(profile.recommendedFormality.localizedTitle(localeCode: localeCode)) · \(profile.greetingHonorific)", icon: "globe")
                    infoCard(label: s("sig_ai.parser.handles"), value: handlesSummary(for: profile), icon: "phone.fill")
                }

                VStack(alignment: .leading, spacing: 6) {
                    Text(s("sig_ai.parser.summary")).plumeFont(PlumeTypography.sectionHeader).foregroundStyle(palette.inkSecondary)
                    Text(profile.bilingualSummary(for: localeCode)).plumeFont(PlumeTypography.callout).foregroundStyle(palette.inkPrimary).fixedSize(horizontal: false, vertical: true)
                    if !profile.lockedGlossaryTerms.isEmpty {
                        PlumeFlowLayout(horizontalSpacing: 5, verticalSpacing: 5) {
                            Text(s("sig_ai.parser.glossary_locked")).plumeFont(PlumeTypography.timestamp).foregroundStyle(palette.accentAi)
                            ForEach(profile.lockedGlossaryTerms, id: \.self) { badgePill($0, fg: palette.accentAi, bg: palette.accentAiSoft) }
                        }
                    }
                }
                .padding(10).frame(maxWidth: .infinity, alignment: .leading)
                .background(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm).fill(palette.surfaceCard))
                .overlay(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm).strokeBorder(palette.borderSubtle, lineWidth: 1))

                if !profile.reasoningSummary.isEmpty {
                    DisclosureGroup(isExpanded: $showReasoning) {
                        Text(profile.reasoningSummary).plumeFont(PlumeTypography.caption).foregroundStyle(palette.inkSecondary).padding(.top, 4)
                    } label: {
                        Text(s("sig_ai.parser.reasoning")).plumeFont(PlumeTypography.caption).fontWeight(.semibold).foregroundStyle(palette.inkPrimary)
                    }
                    .padding(10).background(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm).fill(palette.surfaceSubtle))
                }
            }.padding(PlumeMetrics.space4)
        }
    }

    // MARK: - Tab 2: CRM Delta & Enrich

    private func deltaTab(card: HarvestedContactCard, profile: SignatureAiEnrichedProfile) -> some View {
        let existingContact = contactStore.suggestion(for: card.email)
        return VStack(spacing: 0) {
            ScrollView {
                VStack(alignment: .leading, spacing: PlumeMetrics.space3) {
                    factGuardBanner(profile.factGuard)
                    Text(s("sig_ai.delta.section_title")).plumeFont(PlumeTypography.sectionHeader).foregroundStyle(palette.inkSecondary)

                    if profile.deltas.isEmpty {
                        Text(s("sig_ai.delta.no_changes")).plumeFont(PlumeTypography.callout).foregroundStyle(palette.inkSecondary)
                            .padding(12).frame(maxWidth: .infinity, alignment: .leading)
                            .background(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm).fill(palette.surfaceCard))
                    } else {
                        VStack(spacing: 0) {
                            HStack(spacing: 8) {
                                Text(s("sig_ai.delta.col_field")).frame(width: 120, alignment: .leading)
                                Text(s("sig_ai.delta.col_before")).frame(maxWidth: .infinity, alignment: .leading)
                                Text(s("sig_ai.delta.col_after")).frame(maxWidth: .infinity, alignment: .leading)
                            }
                            .plumeFont(PlumeTypography.timestamp).fontWeight(.semibold).foregroundStyle(palette.inkTertiary)
                            .padding(.horizontal, 10).padding(.vertical, 7).background(palette.surfaceSubtle)

                            ForEach(profile.deltas) { delta in
                                Divider().overlay(palette.borderSubtle)
                                HStack(spacing: 8) {
                                    HStack(spacing: 4) {
                                        Image(systemName: delta.kind.systemImage).font(.system(size: 10.5)).foregroundStyle(palette.accentAi)
                                        Text(delta.fieldLabel).plumeFont(PlumeTypography.caption).fontWeight(.semibold).foregroundStyle(palette.inkPrimary)
                                    }.frame(width: 120, alignment: .leading)
                                    Text(delta.previousValue ?? existingContact?.displayName.nilIfEmptyDelta ?? s("sig_ai.delta.empty_value"))
                                        .plumeFont(PlumeTypography.caption).foregroundStyle(palette.inkTertiary).frame(maxWidth: .infinity, alignment: .leading)
                                    Text(delta.proposedValue)
                                        .plumeFont(PlumeTypography.caption).fontWeight(.medium).foregroundStyle(palette.accentPrimary).frame(maxWidth: .infinity, alignment: .leading)
                                }.padding(.horizontal, 10).padding(.vertical, 8)
                            }
                        }
                        .background(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm).fill(palette.surfaceCard))
                        .overlay(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm).strokeBorder(palette.borderSubtle, lineWidth: 1))
                    }
                }.padding(PlumeMetrics.space4)
            }

            Divider().overlay(palette.borderSubtle)
            HStack(spacing: PlumeMetrics.space2) {
                Button { copyMarkdownCard(card: card, profile: profile) } label: { Label(s("sig_ai.delta.copy_markdown"), systemImage: "doc.on.doc") }
                    .buttonStyle(SettingsActionButtonStyle(variant: .secondary, compact: true))
                Spacer()
                let alreadyApplied = appliedEmails.contains(card.email)
                Button { onApplyEnrichment(card, profile) } label: {
                    Label(s(alreadyApplied ? "sig_ai.delta.applied_button" : "sig_ai.delta.apply_button"), systemImage: alreadyApplied ? "checkmark.circle.fill" : "person.badge.plus")
                }.buttonStyle(SettingsActionButtonStyle(variant: .primary, compact: true))
            }
            .padding(.horizontal, PlumeMetrics.space4).padding(.vertical, PlumeMetrics.space2 + 2).background(palette.surfaceCard)
        }
    }

    // MARK: - Tab 3: Bilingual Intro Studio

    private func introTab(card: HarvestedContactCard, profile: SignatureAiEnrichedProfile) -> some View {
        let draftKey = "\(card.email)|\(introLanguage.rawValue)|\(introPurpose.rawValue)|\(introFormality.rawValue)"
        let draft = introDrafts[draftKey]

        return VStack(spacing: 0) {
            HStack(spacing: PlumeMetrics.space2) {
                Picker(s("sig_ai.intro.lang_label"), selection: $introLanguage) {
                    ForEach(TranslationTargetLanguage.allCases) { Text($0.nativeName).tag($0) }
                }.controlSize(.small).frame(width: 175)
                Picker(s("sig_ai.intro.purpose_label"), selection: $introPurpose) {
                    ForEach(SignatureAiIntroPurpose.allCases) { Text($0.localizedTitle(localeCode: localeCode)).tag($0) }
                }.controlSize(.small).frame(width: 215)
                Picker(s("sig_ai.intro.formality_label"), selection: $introFormality) {
                    ForEach(SignatureAiFormalityLevel.allCases) { Text($0.localizedTitle(localeCode: localeCode)).tag($0) }
                }.controlSize(.small).frame(width: 165)
                Spacer()
                Button { triggerIntroGeneration(for: card, profile: profile, forceRefresh: true) } label: { Label(s("sig_ai.intro.regenerate"), systemImage: "sparkles") }
                    .buttonStyle(SettingsActionButtonStyle(variant: .secondary, compact: true)).disabled(isGeneratingIntro)
            }
            .padding(.horizontal, PlumeMetrics.space4).padding(.vertical, 8).background(palette.surfaceSubtle.opacity(0.55))
            Divider().overlay(palette.borderSubtle)

            if isGeneratingIntro && draft == nil {
                VStack(spacing: PlumeMetrics.space2) {
                    ProgressView()
                    Text(s("sig_ai.intro.generating")).plumeFont(PlumeTypography.caption).foregroundStyle(palette.inkSecondary)
                }.frame(maxWidth: .infinity, maxHeight: .infinity)
            } else if let draft {
                if let introError { errorBanner(introError).padding(.horizontal, PlumeMetrics.space4).padding(.top, 6) }
                HStack(spacing: 0) {
                    introEditorPane(draftKey: draftKey, draft: draft).frame(maxWidth: .infinity, maxHeight: .infinity)
                    Divider().overlay(palette.borderSubtle)
                    introBackTranslationPane(draft: draft).frame(width: 255).frame(maxHeight: .infinity).background(palette.canvasList.opacity(0.5))
                }
                Divider().overlay(palette.borderSubtle)
                factGuardBanner(draft.factGuard).padding(.horizontal, PlumeMetrics.space4).padding(.vertical, 6)
                Divider().overlay(palette.borderSubtle)
                HStack(spacing: PlumeMetrics.space2) {
                    Button { copyMarkdownCard(card: card, profile: profile) } label: { Label(s("sig_ai.delta.copy_markdown"), systemImage: "doc.plaintext") }
                        .buttonStyle(SettingsActionButtonStyle(variant: .secondary, compact: true))
                    Button { copyIntroDraft(draft) } label: { Label(s("sig_ai.intro.copy_draft"), systemImage: "doc.on.doc") }
                        .buttonStyle(SettingsActionButtonStyle(variant: .secondary, compact: true))
                    Spacer()
                    Button { openInCompose(card: card, profile: profile, draft: draft) } label: { Label(s("sig_ai.intro.open_compose"), systemImage: "paperplane.fill") }
                        .buttonStyle(SettingsActionButtonStyle(variant: .primary, compact: true))
                }
                .padding(.horizontal, PlumeMetrics.space4).padding(.vertical, PlumeMetrics.space2 + 2).background(palette.surfaceCard)
            } else {
                ProgressView().frame(maxWidth: .infinity, maxHeight: .infinity)
            }
        }
    }

    private func introEditorPane(draftKey: String, draft: SignatureAiIntroDraft) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack {
                Text(sf("sig_ai.intro.draft_pane", draft.targetLanguage.nativeName)).plumeFont(PlumeTypography.caption).fontWeight(.semibold).foregroundStyle(palette.inkPrimary)
                Spacer()
                if draft.isDemoFallback { badgePill(s("sig_ai.badge.demo"), fg: palette.accentWarning, bg: palette.accentWarningSoft) }
                else if draft.fromCache { badgePill(s("sig_ai.badge.cached"), fg: palette.accentPrimary, bg: palette.accentPrimarySoft) }
                else if draft.isHeuristicFallback { badgePill(s("sig_ai.badge.heuristic"), fg: palette.inkSecondary, bg: palette.surfaceSubtle) }
                else { badgePill(s("sig_ai.badge.live"), fg: palette.accentSuccess, bg: palette.accentSuccessSoft) }
            }
            Text(s("sig_ai.intro.subject")).plumeFont(PlumeTypography.timestamp).foregroundStyle(palette.inkSecondary)
            TextField("", text: Binding(
                get: { introDrafts[draftKey]?.subject ?? draft.subject },
                set: { var u = introDrafts[draftKey] ?? draft; u.subject = $0; introDrafts[draftKey] = u }
            )).textFieldStyle(.roundedBorder).font(.system(size: 12, weight: .medium))

            Text(s("sig_ai.intro.body")).plumeFont(PlumeTypography.timestamp).foregroundStyle(palette.inkSecondary)
            TextEditor(text: Binding(
                get: { introDrafts[draftKey]?.body ?? draft.body },
                set: { var u = introDrafts[draftKey] ?? draft; u.body = $0; introDrafts[draftKey] = u }
            )).font(.system(size: 12)).scrollContentBackground(.hidden).padding(6)
                .background(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm).fill(palette.surfaceCard))
                .overlay(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm).strokeBorder(palette.borderSubtle, lineWidth: 1))
        }.padding(PlumeMetrics.space3)
    }

    private func introBackTranslationPane(draft: SignatureAiIntroDraft) -> some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 10) {
                Text(sf("sig_ai.intro.back_pane", nativeLanguage.nativeName)).plumeFont(PlumeTypography.caption).fontWeight(.semibold).foregroundStyle(palette.inkPrimary)
                VStack(alignment: .leading, spacing: 5) {
                    Text(draft.backTranslationSubject).plumeFont(PlumeTypography.caption).fontWeight(.semibold).foregroundStyle(palette.inkPrimary)
                    Text(draft.backTranslationBody).plumeFont(PlumeTypography.caption).foregroundStyle(palette.inkSecondary).fixedSize(horizontal: false, vertical: true)
                }
                .padding(9).frame(maxWidth: .infinity, alignment: .leading)
                .background(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm).fill(palette.surfaceCard))
                .overlay(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm).strokeBorder(palette.borderSubtle, lineWidth: 0.75))

                if !draft.culturalNotes.isEmpty {
                    VStack(alignment: .leading, spacing: 4) {
                        Text(s("sig_ai.intro.cultural_notes")).plumeFont(PlumeTypography.timestamp).fontWeight(.semibold).foregroundStyle(palette.accentAi)
                        ForEach(draft.culturalNotes, id: \.self) {
                            Text("• \($0)").plumeFont(PlumeTypography.timestamp).foregroundStyle(palette.inkSecondary).fixedSize(horizontal: false, vertical: true)
                        }
                    }.padding(9).frame(maxWidth: .infinity, alignment: .leading)
                        .background(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm).fill(palette.accentAiSoft.opacity(0.45)))
                }
            }.padding(PlumeMetrics.space3)
        }
    }

    // MARK: - AI Pipelines & Actions

    private func triggerProfileRefresh(for card: HarvestedContactCard) {
        parseTask?.cancel()
        parseTask = Task { @MainActor in await ensureProfileLoaded(for: card, forceRefresh: true) }
    }

    @MainActor
    private func ensureProfileLoaded(for card: HarvestedContactCard, forceRefresh: Bool) async {
        if !forceRefresh, let existing = enrichedProfiles[card.email] { syncIntroDefaults(with: existing); return }
        parseError = nil
        let rawSignature = SignatureHarvesterAiEngine.extractSignatureSnippet(from: bodiesByMessageId[card.sourceMessageId], fallbackCard: card, localeCode: localeCode)
        let glossary = SignatureHarvesterAiEngine.activeGlossaryEntries(matching: [card.displayName, card.company ?? "", card.jobTitle ?? "", rawSignature], isDemo: isDemoActive, localeCode: localeCode)
        let lockedTerms = glossary.entries.map(\.source)
        let cacheKey = SignatureHarvesterAiEngine.enrichmentCacheKey(card: card, rawSignature: rawSignature, glossaryFingerprint: glossary.fingerprint, localeCode: localeCode)

        if !forceRefresh, !isDemoActive, let cachedJson = try? await store.client.getTranslationCache(key: cacheKey),
           var cached = SignatureHarvesterAiEngine.decodeCache(cachedJson, as: SignatureAiEnrichedProfile.self, skipDemoEntries: true, isDemoPredicate: { $0.isDemoFallback || $0.isHeuristicFallback }) {
            cached.fromCache = true; enrichedProfiles[card.email] = cached; syncIntroDefaults(with: cached); return
        }
        if isDemoActive || !store.settings.ai.enabled {
            let local = SignatureHarvesterAiEngine.demoEnrichedProfile(for: card, rawSignature: rawSignature, lockedGlossaryTerms: lockedTerms, localeCode: localeCode, markAsDemo: isDemoActive, isHeuristic: !isDemoActive)
            enrichedProfiles[card.email] = local; syncIntroDefaults(with: local); return
        }

        isParsingProfile = true
        defer { isParsingProfile = false }
        let prompt = SignatureHarvesterAiEngine.buildEnrichmentPrompt(card: card, rawSignature: rawSignature, glossary: glossary.entries, outputLocale: localeCode)
        do {
            let res = try await store.client.aiCompleteText(system: "Signature CRM Parse", prompt: prompt, scenario: "analysis", outputLanguage: nativeLanguage.aiLanguageCode, responseFormat: "json", glossary: TranslationGlossaryStore.shared.rpcGlossaryParams)
            guard !Task.isCancelled else { return }
            let parsed = SignatureHarvesterAiEngine.parseEnrichmentResponse(res.text, card: card, rawSignature: rawSignature, lockedGlossaryTerms: lockedTerms, localeCode: localeCode)
            enrichedProfiles[card.email] = parsed; syncIntroDefaults(with: parsed)
            if let encoded = SignatureHarvesterAiEngine.encodeCache(parsed) { try? await store.client.setTranslationCache(key: cacheKey, contentJson: encoded) }
        } catch {
            guard !Task.isCancelled else { return }
            parseError = SignatureHarvesterAiL10n.format("sig_ai.error.parse_failed", localeCode: localeCode, error.localizedDescription)
            let fallback = SignatureHarvesterAiEngine.demoEnrichedProfile(for: card, rawSignature: rawSignature, lockedGlossaryTerms: lockedTerms, localeCode: localeCode, markAsDemo: false, isHeuristic: true)
            enrichedProfiles[card.email] = fallback; syncIntroDefaults(with: fallback)
        }
    }

    private func syncIntroDefaults(with profile: SignatureAiEnrichedProfile) {
        introLanguage = profile.detectedLanguage
        introFormality = profile.recommendedFormality
    }

    private func regenerateIntroIfVisible() {
        guard activeTab == .intro, let card = selectedCard, let prof = currentProfile else { return }
        triggerIntroGeneration(for: card, profile: prof, forceRefresh: false)
    }

    private func triggerIntroGeneration(for card: HarvestedContactCard, profile: SignatureAiEnrichedProfile, forceRefresh: Bool) {
        introTask?.cancel()
        introTask = Task { @MainActor in await generateIntro(for: card, profile: profile, forceRefresh: forceRefresh) }
    }

    @MainActor
    private func generateIntro(for card: HarvestedContactCard, profile: SignatureAiEnrichedProfile, forceRefresh: Bool) async {
        introError = nil
        let targetLang = introLanguage, purpose = introPurpose, formality = introFormality
        let draftKey = "\(card.email)|\(targetLang.rawValue)|\(purpose.rawValue)|\(formality.rawValue)"
        if !forceRefresh, introDrafts[draftKey] != nil { return }

        let glossary = SignatureHarvesterAiEngine.activeGlossaryEntries(matching: [profile.effectiveDisplayName, profile.organization], isDemo: isDemoActive, localeCode: localeCode)
        let cacheKey = SignatureHarvesterAiEngine.introCacheKey(card: card, profile: profile, purpose: purpose, targetLanguage: targetLang, formality: formality, glossaryFingerprint: glossary.fingerprint, localeCode: localeCode)

        if !forceRefresh, !isDemoActive, let cachedJson = try? await store.client.getTranslationCache(key: cacheKey),
           var cached = SignatureHarvesterAiEngine.decodeCache(cachedJson, as: SignatureAiIntroDraft.self, skipDemoEntries: true, isDemoPredicate: { $0.isDemoFallback || $0.isHeuristicFallback }) {
            cached.fromCache = true; introDrafts[draftKey] = cached; return
        }
        if isDemoActive || !store.settings.ai.enabled {
            introDrafts[draftKey] = SignatureHarvesterAiEngine.demoIntroDraft(for: card, profile: profile, purpose: purpose, targetLanguage: targetLang, formality: formality, localeCode: localeCode, markAsDemo: isDemoActive, isHeuristic: !isDemoActive)
            return
        }

        isGeneratingIntro = true
        defer { isGeneratingIntro = false }
        let prompt = SignatureHarvesterAiEngine.buildIntroPrompt(card: card, profile: profile, purpose: purpose, targetLanguage: targetLang, formality: formality, glossary: glossary.entries, outputLocale: localeCode)
        do {
            let res = try await store.client.aiCompleteText(system: "Bilingual Intro", prompt: prompt, scenario: "compose", outputLanguage: targetLang.aiLanguageCode, responseFormat: "json", glossary: TranslationGlossaryStore.shared.rpcGlossaryParams)
            guard !Task.isCancelled else { return }
            var parsed = SignatureHarvesterAiEngine.parseIntroResponse(res.text, card: card, profile: profile, purpose: purpose, targetLanguage: targetLang, formality: formality, localeCode: localeCode)
            if targetLang != nativeLanguage,
               let back = try? await store.client.aiTranslateText(subject: parsed.subject, body: parsed.body, targetLanguage: nativeLanguage.aiLanguageCode, tone: "literal", glossary: TranslationGlossaryStore.shared.rpcGlossaryParams) {
                let bSubj = back.translatedSubject.trimmingCharacters(in: .whitespacesAndNewlines)
                let bBody = back.translatedBody.trimmingCharacters(in: .whitespacesAndNewlines)
                if !bSubj.isEmpty { parsed.backTranslationSubject = bSubj }
                if !bBody.isEmpty { parsed.backTranslationBody = bBody }
            }
            introDrafts[draftKey] = parsed
            if let encoded = SignatureHarvesterAiEngine.encodeCache(parsed) { try? await store.client.setTranslationCache(key: cacheKey, contentJson: encoded) }
        } catch {
            guard !Task.isCancelled else { return }
            introError = SignatureHarvesterAiL10n.format("sig_ai.error.intro_failed", localeCode: localeCode, error.localizedDescription)
            introDrafts[draftKey] = SignatureHarvesterAiEngine.demoIntroDraft(for: card, profile: profile, purpose: purpose, targetLanguage: targetLang, formality: formality, localeCode: localeCode, markAsDemo: false, isHeuristic: true)
        }
    }

    private func copyMarkdownCard(card: HarvestedContactCard, profile: SignatureAiEnrichedProfile) {
        let md = SignatureHarvesterAiEngine.exportBilingualMarkdown(card: card, profile: profile, localeCode: localeCode)
        NSPasteboard.general.clearContents(); NSPasteboard.general.setString(md, forType: .string)
        store.showActionToast(sf("sig_ai.toast.markdown_copied", profile.effectiveDisplayName))
    }

    private func copyIntroDraft(_ draft: SignatureAiIntroDraft) {
        let text = "\(draft.subject)\n\n\(draft.body)\n\n--- \(nativeLanguage.nativeName) ---\n\(draft.backTranslationSubject)\n\n\(draft.backTranslationBody)"
        NSPasteboard.general.clearContents(); NSPasteboard.general.setString(text, forType: .string)
        store.showActionToast(s("sig_ai.toast.intro_copied"))
    }

    private func openInCompose(card: HarvestedContactCard, profile: SignatureAiEnrichedProfile, draft: SignatureAiIntroDraft) {
        let recipient = ContactSuggestion(email: card.email, displayName: profile.effectiveDisplayName, interactionCount: 1, lastUsedTs: 0, isPinned: false, source: .manual).formattedRecipient
        store.prepareNewCompose()
        store.composeState.to = recipient
        store.composeState.subject = draft.subject
        store.composeState.body = draft.body
        store.composeState.suggestedTranslateLanguage = draft.targetLanguage
        openWindow(id: "compose")
        store.showActionToast(s("sig_ai.toast.opened_compose"))
        dismiss()
    }

    // MARK: - Small UI Helpers

    private var disabledAiBanner: some View {
        HStack(spacing: 8) {
            Image(systemName: "info.circle.fill").foregroundStyle(palette.accentAi)
            Text(s("sig_ai.parser.disabled_hint")).plumeFont(PlumeTypography.caption).foregroundStyle(palette.inkSecondary)
            Spacer()
            Button(s("sig_ai.parser.open_settings")) { dismiss(); store.selectedSettingsTab = .ai; openSettings() }
                .buttonStyle(SettingsActionButtonStyle(variant: .secondary, compact: true))
        }.padding(8).background(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm).fill(palette.accentAiSoft.opacity(0.5)))
    }

    private func errorBanner(_ msg: String) -> some View {
        HStack(spacing: 6) {
            Image(systemName: "exclamationmark.triangle.fill").foregroundStyle(palette.accentDanger)
            Text(msg).plumeFont(PlumeTypography.caption).foregroundStyle(palette.accentDanger); Spacer()
        }.padding(8).background(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm).fill(palette.accentDangerSoft))
    }

    private func factGuardBanner(_ report: SignatureAiFactGuardReport) -> some View {
        let tint = report.isClean ? palette.accentSuccess : palette.accentWarning
        let text: String = if report.preservedTokens.isEmpty && report.missingTokens.isEmpty && report.unverifiedTokens.isEmpty { s("sig_ai.guard.none") }
            else if report.isClean { sf("sig_ai.guard.verified", Int64(report.preservedTokens.count)) }
            else { sf("sig_ai.guard.review", Int64(report.missingTokens.count), Int64(report.unverifiedTokens.count)) }
        return HStack(spacing: 6) {
            Image(systemName: report.isClean ? "checkmark.shield.fill" : "exclamationmark.triangle.fill").foregroundStyle(tint)
            Text(s("sig_ai.guard.title")).plumeFont(PlumeTypography.timestamp).fontWeight(.semibold).foregroundStyle(palette.inkPrimary)
            Text(text).plumeFont(PlumeTypography.timestamp).foregroundStyle(tint); Spacer()
        }.padding(.horizontal, 10).padding(.vertical, 6).background(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm).fill(palette.surfaceSubtle))
    }

    private func infoCard(label: String, value: String, icon: String) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            HStack(spacing: 5) {
                Image(systemName: icon).font(.system(size: 10.5)).foregroundStyle(palette.accentAi)
                Text(label).plumeFont(PlumeTypography.timestamp).foregroundStyle(palette.inkTertiary)
            }
            Text(value.isEmpty ? "—" : value).plumeFont(PlumeTypography.caption).fontWeight(.medium)
                .foregroundStyle(palette.inkPrimary).textSelection(.enabled).fixedSize(horizontal: false, vertical: true)
        }.padding(9).frame(maxWidth: .infinity, alignment: .leading)
            .background(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm).fill(palette.surfaceCard))
            .overlay(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm).strokeBorder(palette.borderSubtle, lineWidth: 1))
    }

    private func statusBadge(for profile: SignatureAiEnrichedProfile) -> some View {
        if profile.isDemoFallback { return badgePill(s("sig_ai.badge.demo"), fg: palette.accentWarning, bg: palette.accentWarningSoft) }
        if profile.fromCache { return badgePill(s("sig_ai.badge.cached"), fg: palette.accentPrimary, bg: palette.accentPrimarySoft) }
        if profile.isHeuristicFallback { return badgePill(s("sig_ai.badge.heuristic"), fg: palette.inkSecondary, bg: palette.surfaceSubtle) }
        return badgePill(s("sig_ai.badge.live"), fg: palette.accentSuccess, bg: palette.accentSuccessSoft)
    }

    private func badgePill(_ text: String, fg: Color, bg: Color) -> some View {
        Text(text).font(.system(size: 10, weight: .semibold)).foregroundStyle(fg)
            .padding(.horizontal, 6).padding(.vertical, 2).background(Capsule().fill(bg))
            .lineLimit(1).fixedSize(horizontal: true, vertical: false)
    }

    private func liveClockLabel(for profile: SignatureAiEnrichedProfile) -> String {
        if let clock = profile.liveLocalTimeString(localeCode: localeCode) {
            return profile.officeLocation.isEmpty ? "\(profile.inferredTimeZoneId) · \(clock)" : "\(profile.officeLocation) · \(clock)"
        }
        return profile.officeLocation.isEmpty ? profile.inferredTimeZoneId : profile.officeLocation
    }

    private func handlesSummary(for profile: SignatureAiEnrichedProfile) -> String {
        var parts = profile.directPhones
        if let wx = profile.wechatId { parts.append("WeChat: \(wx)") }
        parts.append(contentsOf: profile.otherHandles)
        return parts.isEmpty ? "—" : parts.joined(separator: " · ")
    }
}

private extension String {
    var nilIfEmptyDelta: String? {
        let trimmed = trimmingCharacters(in: .whitespacesAndNewlines)
        return trimmed.isEmpty ? nil : trimmed
    }
}
