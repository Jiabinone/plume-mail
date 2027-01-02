import AppKit
import PlumeAppCore
import PlumeClient
import PlumeModels
import PlumeProductivityKit
import SwiftUI

/// 800×600 Atelier modal studio for:
/// 1) Natural-language Zero-Hallucination Smart Group Architect
/// 2) Cross-Language Bilingual Broadcast & Dual-Language Announcement Studio
struct ContactGroupsAiStudioSheetView: View {
    @Bindable var store: AppStore
    let groups: [ContactGroupRecord]
    let contacts: [ContactSuggestion]
    let initialTab: ContactGroupAiStudioTab
    let initialGroupId: UUID?
    let isDemoActive: Bool
    let onCreateGroup: (ContactGroupAiBlueprint) -> ContactGroupRecord?
    let onSwitchGroupToBcc: (UUID) -> Void
    let onComposeBroadcast: (ContactGroupRecord, ContactGroupAiBroadcastDraft) -> Void
    let onFeedback: (String, Bool) -> Void

    @Environment(\.dismiss) private var dismiss
    @Environment(\.openSettings) private var openSettings
    @Environment(\.plumePalette) private var palette

    @State private var activeTab: ContactGroupAiStudioTab
    @State private var selectedGroupId: UUID?

    @State private var architectPrompt: String = ""
    @State private var blueprint: ContactGroupAiBlueprint? = nil
    @State private var savedGroupRecord: ContactGroupRecord? = nil
    @State private var isArchitecting: Bool = false
    @State private var architectStreamTokens: Int = 0
    @State private var architectError: String? = nil
    @State private var showArchitectThinking: Bool = false

    @State private var broadcastFormat: ContactGroupAiBroadcastFormat = .dualLanguage
    @State private var targetLanguage: TranslationTargetLanguage = .en
    @State private var broadcastTone: ContactGroupAiBroadcastTone = .partnerWarm
    @State private var topicPrompt: String = ""
    @State private var broadcastDraft: ContactGroupAiBroadcastDraft? = nil
    @State private var isBroadcasting: Bool = false
    @State private var broadcastStreamTokens: Int = 0
    @State private var broadcastError: String? = nil
    @State private var showBroadcastThinking: Bool = false

    @State private var activeTask: Task<Void, Never>? = nil
    @State private var activeStreamId: String? = nil

    init(
        store: AppStore, groups: [ContactGroupRecord], contacts: [ContactSuggestion],
        initialTab: ContactGroupAiStudioTab, initialGroupId: UUID?, isDemoActive: Bool,
        onCreateGroup: @escaping (ContactGroupAiBlueprint) -> ContactGroupRecord?,
        onSwitchGroupToBcc: @escaping (UUID) -> Void,
        onComposeBroadcast: @escaping (ContactGroupRecord, ContactGroupAiBroadcastDraft) -> Void,
        onFeedback: @escaping (String, Bool) -> Void
    ) {
        self.store = store
        self.groups = groups
        self.contacts = contacts
        self.initialTab = initialTab
        self.initialGroupId = initialGroupId
        self.isDemoActive = isDemoActive
        self.onCreateGroup = onCreateGroup
        self.onSwitchGroupToBcc = onSwitchGroupToBcc
        self.onComposeBroadcast = onComposeBroadcast
        self.onFeedback = onFeedback
        _activeTab = State(initialValue: initialTab)
        _selectedGroupId = State(initialValue: initialGroupId ?? groups.first?.id)
        let defaultLang: TranslationTargetLanguage = store.effectiveLocaleCode.lowercased().hasPrefix("zh") ? .en : .zhHans
        _targetLanguage = State(initialValue: defaultLang)
    }

    private var localeCode: String { store.effectiveLocaleCode }
    private var nativeLanguage: TranslationTargetLanguage { TranslationTargetLanguage.from(code: localeCode) }
    private func s(_ key: String) -> String { ContactGroupsAiL10n.string(key, localeCode: localeCode) }
    private func sf(_ key: String, _ args: CVarArg...) -> String {
        String(format: s(key), locale: Locale(identifier: localeCode), arguments: args)
    }
    private var groundedPool: [ContactSuggestion] {
        ContactGroupsAiEngine.availableContactsForArchitect(contacts: contacts, existingGroups: groups, isDemo: isDemoActive)
    }
    private var selectedGroup: ContactGroupRecord? {
        if let selectedGroupId, let match = groups.first(where: { $0.id == selectedGroupId }) { return match }
        return groups.first
    }

    var body: some View {
        VStack(spacing: 0) {
            headerBar
            Divider().overlay(palette.borderSubtle)
            if !store.settings.ai.enabled && !isDemoActive {
                disabledAiBanner
                Divider().overlay(palette.borderSubtle)
            }
            if activeTab == .architect { architectTabBody } else { broadcastTabBody }
        }
        .frame(width: 800, height: 600)
        .background(palette.canvasDetail)
        .onAppear {
            if activeTab == .broadcast && broadcastDraft == nil && selectedGroup != nil && (isDemoActive || !store.settings.ai.enabled) {
                triggerBroadcast(forceRefresh: false)
            }
        }
        .onChange(of: activeTab) { _, newTab in
            if newTab == .broadcast && broadcastDraft == nil && selectedGroup != nil && (isDemoActive || !store.settings.ai.enabled) {
                triggerBroadcast(forceRefresh: false)
            }
        }
        .onChange(of: selectedGroupId) { _, _ in regenerateBroadcastIfReady() }
        .onChange(of: broadcastFormat) { _, _ in regenerateBroadcastIfReady() }
        .onChange(of: targetLanguage) { _, _ in regenerateBroadcastIfReady() }
        .onChange(of: broadcastTone) { _, _ in regenerateBroadcastIfReady() }
        .onDisappear { cancelActiveWork() }
    }

    private func regenerateBroadcastIfReady() {
        if activeTab == .broadcast && (isDemoActive || broadcastDraft != nil) {
            triggerBroadcast(forceRefresh: false)
        }
    }

    // MARK: - Header & Mode Bar

    private var headerBar: some View {
        HStack(spacing: PlumeMetrics.space3) {
            ZStack {
                PlumeMetrics.roundedShape(PlumeMetrics.radiusSm + 1).fill(palette.accentAiSoft)
                PlumeMetrics.roundedShape(PlumeMetrics.radiusSm + 1).strokeBorder(palette.accentAi.opacity(palette.isDark ? 0.36 : 0.22), lineWidth: 1)
                Image(systemName: "sparkles").font(.system(size: 13.5, weight: .semibold)).foregroundStyle(palette.accentAi)
            }.frame(width: 30, height: 30)

            VStack(alignment: .leading, spacing: 1.5) {
                Text(s("groups_ai.studio.title")).plumeFont(PlumeTypography.cardTitle).foregroundStyle(palette.inkPrimary).lineLimit(1)
                Text(s("groups_ai.studio.subtitle")).plumeFont(PlumeTypography.caption).foregroundStyle(palette.inkSecondary).lineLimit(1)
            }
            Spacer(minLength: PlumeMetrics.space2)

            Picker("", selection: $activeTab) {
                ForEach(ContactGroupAiStudioTab.allCases) { tab in Text(tab.localizedTitle(localeCode: localeCode)).tag(tab) }
            }.pickerStyle(.segmented).frame(width: 260)

            Button(s("groups_ai.studio.close")) { dismiss() }
                .buttonStyle(SettingsActionButtonStyle(variant: .secondary, compact: true))
                .keyboardShortcut(.escape, modifiers: [])
        }
        .padding(.horizontal, PlumeMetrics.space4).padding(.vertical, PlumeMetrics.space2 + 2)
    }

    private var disabledAiBanner: some View {
        HStack(spacing: 8) {
            Image(systemName: "info.circle.fill").font(.system(size: 11.5)).foregroundStyle(palette.accentAi)
            Text(s("groups_ai.badge.ai_disabled_hint")).plumeFont(PlumeTypography.timestamp).foregroundStyle(palette.inkSecondary)
            Spacer()
            Button(s("groups_ai.action.open_ai_settings")) {
                dismiss()
                store.selectedSettingsTab = .ai
                openSettings()
            }.buttonStyle(SettingsActionButtonStyle(variant: .secondary, compact: true))
        }
        .padding(.horizontal, PlumeMetrics.space4).padding(.vertical, 6).background(palette.accentAiSoft.opacity(0.4))
    }

    // MARK: - Tab 1: Smart Group Architect

    private var architectTabBody: some View {
        VStack(spacing: 0) {
            VStack(alignment: .leading, spacing: 8) {
                HStack(spacing: 8) {
                    VStack(alignment: .leading, spacing: 3) {
                        Text(s("groups_ai.arch.prompt_label")).plumeFont(PlumeTypography.timestamp).fontWeight(.semibold).foregroundStyle(palette.inkSecondary)
                        TextField(s("groups_ai.arch.prompt_placeholder"), text: $architectPrompt)
                            .textFieldStyle(.roundedBorder).font(.system(size: 12.5))
                            .onSubmit { triggerArchitect(forceRefresh: false) }
                    }
                    if isArchitecting {
                        Button(s("groups_ai.arch.cancel")) { cancelActiveWork() }
                            .buttonStyle(SettingsActionButtonStyle(variant: .destructive, compact: true)).padding(.top, 16)
                    } else {
                        Button { triggerArchitect(forceRefresh: true) } label: {
                            Label(s(blueprint == nil ? "groups_ai.arch.generate" : "groups_ai.arch.regenerate"), systemImage: "sparkles")
                        }
                        .buttonStyle(SettingsActionButtonStyle(variant: .primary, compact: true))
                        .disabled(architectPrompt.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                        .padding(.top, 16)
                    }
                }

                HStack(spacing: 6) {
                    Text(s("groups_ai.arch.quick_label")).plumeFont(PlumeTypography.timestamp).foregroundStyle(palette.inkTertiary)
                    ScrollView(.horizontal, showsIndicators: false) {
                        HStack(spacing: 6) {
                            ForEach(ContactGroupsAiEngine.quickStartPrompts(localeCode: localeCode)) { chip in
                                Button {
                                    architectPrompt = chip.prompt
                                    triggerArchitect(forceRefresh: false)
                                } label: {
                                    Label(chip.title, systemImage: chip.systemImage)
                                        .plumeFont(PlumeTypography.caption).foregroundStyle(palette.inkPrimary)
                                        .padding(.horizontal, 9).padding(.vertical, 4)
                                        .background(Capsule().fill(palette.surfaceSubtle))
                                        .overlay(Capsule().strokeBorder(palette.borderSubtle, lineWidth: 1))
                                }.buttonStyle(.plain)
                            }
                        }
                    }
                }
            }
            .padding(.horizontal, PlumeMetrics.space4).padding(.vertical, PlumeMetrics.space3)
            .background(palette.canvasList.opacity(0.55))

            Divider().overlay(palette.borderSubtle)

            if isArchitecting {
                streamingState(label: sf("groups_ai.arch.streaming", Int64(groundedPool.count)), chars: architectStreamTokens)
            } else if let architectError {
                errorState(architectError) { triggerArchitect(forceRefresh: true) }
            } else if let currentBlueprint = blueprint {
                blueprintScrollBody(currentBlueprint)
            } else {
                VStack(spacing: PlumeMetrics.space2) {
                    Spacer()
                    Image(systemName: "person.3.sequence.fill").font(.system(size: 28, weight: .medium)).foregroundStyle(palette.accentAi)
                    Text(s("groups_ai.arch.empty_title")).plumeFont(PlumeTypography.cardTitle).foregroundStyle(palette.inkPrimary)
                    Text(s("groups_ai.arch.empty_subtitle")).plumeFont(PlumeTypography.caption).foregroundStyle(palette.inkSecondary)
                        .multilineTextAlignment(.center).frame(maxWidth: 440)
                    Spacer()
                }.frame(maxWidth: .infinity, maxHeight: .infinity)
            }
        }
    }

    private func blueprintScrollBody(_ bp: ContactGroupAiBlueprint) -> some View {
        ScrollView {
            VStack(alignment: .leading, spacing: PlumeMetrics.space3) {
                PlumeGlassCard(cornerRadius: PlumeMetrics.radiusMd, padding: EdgeInsets(top: 12, leading: 14, bottom: 12, trailing: 14), accentBarColor: bp.color.swatchColor(palette: palette)) {
                    VStack(alignment: .leading, spacing: 10) {
                        HStack(spacing: 6) {
                            statusBadge(isDemo: bp.isDemoFallback, fromCache: bp.fromCache, aiEnabled: store.settings.ai.enabled)
                            let groundingText = bp.droppedHallucinatedCount == 0
                                ? sf("groups_ai.arch.grounding_clean", Int64(bp.groundedMembers.count))
                                : sf("groups_ai.arch.grounding_dropped", Int64(bp.groundedMembers.count), Int64(bp.droppedHallucinatedCount))
                            pill(groundingText, fg: bp.droppedHallucinatedCount == 0 ? palette.accentSuccess : palette.accentWarning, bg: bp.droppedHallucinatedCount == 0 ? palette.accentSuccessSoft : palette.accentWarningSoft)
                            if !bp.languageSummary.isEmpty { pill(bp.languageSummary, fg: palette.accentAi, bg: palette.accentAiSoft) }
                            Spacer()
                        }

                        HStack(spacing: PlumeMetrics.space3) {
                            VStack(alignment: .leading, spacing: 3) {
                                Text(s("groups_ai.arch.field_name")).plumeFont(PlumeTypography.timestamp).foregroundStyle(palette.inkSecondary)
                                TextField("", text: Binding(get: { blueprint?.name ?? "" }, set: { blueprint?.name = $0 }))
                                    .textFieldStyle(.roundedBorder).frame(minWidth: 200)
                            }
                            VStack(alignment: .leading, spacing: 3) {
                                Text(s("groups_ai.arch.field_handle")).plumeFont(PlumeTypography.timestamp).foregroundStyle(palette.inkSecondary)
                                HStack(spacing: 3) {
                                    Text("@").foregroundStyle(palette.inkSecondary)
                                    TextField("", text: Binding(get: { blueprint?.handle ?? "" }, set: { blueprint?.handle = $0 }))
                                        .textFieldStyle(.roundedBorder).frame(width: 150)
                                }
                            }
                            VStack(alignment: .leading, spacing: 3) {
                                Text(s("groups_ai.arch.field_role")).plumeFont(PlumeTypography.timestamp).foregroundStyle(palette.inkSecondary)
                                HStack(spacing: 4) {
                                    ForEach(ContactGroupDefaultRole.allCases) { role in
                                        let active = bp.recommendedRole == role
                                        Button { blueprint?.recommendedRole = role } label: {
                                            Text(ContactGroupsL10n.string("groups.role.\(role.rawValue)", localeCode: localeCode))
                                                .plumeFont(PlumeTypography.caption).fontWeight(active ? .semibold : .medium)
                                                .foregroundStyle(active ? (role == .bcc ? palette.accentWarning : palette.accentPrimary) : palette.inkSecondary)
                                                .padding(.horizontal, 8).padding(.vertical, 4)
                                                .background(PlumeMetrics.roundedShape(PlumeMetrics.radiusXs + 1).fill(active ? (role == .bcc ? palette.accentWarningSoft : palette.accentPrimarySoft) : palette.surfaceSubtle))
                                        }.buttonStyle(.plain)
                                    }
                                }
                            }
                        }

                        if bp.recommendedRole == .bcc {
                            HStack(spacing: 5) {
                                Image(systemName: "lock.shield.fill").font(.system(size: 11)).foregroundStyle(palette.accentWarning)
                                Text(s("groups_ai.arch.bcc_safe_note")).plumeFont(PlumeTypography.timestamp).foregroundStyle(palette.accentWarning)
                            }
                        }

                        Divider().overlay(palette.borderSubtle)
                        Text(sf("groups_ai.arch.members_label", Int64(bp.groundedMembers.count)))
                            .plumeFont(PlumeTypography.timestamp).fontWeight(.semibold).foregroundStyle(palette.inkSecondary)

                        if bp.groundedMembers.isEmpty {
                            Text(s("groups_ai.arch.no_members_warning")).plumeFont(PlumeTypography.caption).foregroundStyle(palette.accentWarning)
                        } else {
                            PlumeFlowLayout(horizontalSpacing: 6, verticalSpacing: 6) {
                                ForEach(bp.groundedMembers, id: \.self) { member in
                                    HStack(spacing: 5) {
                                        Text(member).plumeFont(PlumeTypography.caption).foregroundStyle(palette.inkPrimary).lineLimit(1)
                                        Button { blueprint?.groundedMembers.removeAll { $0 == member } } label: {
                                            Image(systemName: "xmark").font(.system(size: 8.5, weight: .bold)).foregroundStyle(palette.inkTertiary)
                                        }.buttonStyle(.plain)
                                    }
                                    .padding(.leading, 8).padding(.trailing, 6).padding(.vertical, 4)
                                    .background(Capsule().fill(palette.accentPrimarySoft))
                                }
                            }
                        }

                        VStack(alignment: .leading, spacing: 4) {
                            Text(s("groups_ai.arch.rationale_label")).plumeFont(PlumeTypography.timestamp).fontWeight(.semibold).foregroundStyle(palette.inkSecondary)
                            Text(bp.rationaleBackTranslation.isEmpty ? bp.rationaleTarget : bp.rationaleBackTranslation)
                                .plumeFont(PlumeTypography.caption).foregroundStyle(palette.inkPrimary)
                            if !bp.rationaleTarget.isEmpty && bp.rationaleTarget != bp.rationaleBackTranslation {
                                Text(bp.rationaleTarget).plumeFont(PlumeTypography.timestamp).foregroundStyle(palette.inkSecondary)
                            }
                        }.padding(9).frame(maxWidth: .infinity, alignment: .leading).background(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm).fill(palette.surfaceSubtle))

                        if let trace = bp.reasoningTrace, !trace.isEmpty {
                            thinkingDisclosure(trace: trace, isExpanded: $showArchitectThinking)
                        }

                        HStack(spacing: 8) {
                            Spacer()
                            if let saved = savedGroupRecord {
                                pill(sf("groups_ai.arch.saved_badge", saved.handle), fg: palette.accentSuccess, bg: palette.accentSuccessSoft)
                                Button {
                                    selectedGroupId = saved.id
                                    activeTab = .broadcast
                                    triggerBroadcast(forceRefresh: false)
                                } label: {
                                    Label(sf("groups_ai.arch.broadcast_now", saved.handle), systemImage: "paperplane.fill")
                                }.buttonStyle(SettingsActionButtonStyle(variant: .primary, compact: true))
                            } else {
                                Button {
                                    if let saved = onCreateGroup(bp) {
                                        savedGroupRecord = saved
                                        selectedGroupId = saved.id
                                    }
                                } label: {
                                    Label(s("groups_ai.arch.save_group"), systemImage: "checkmark.circle.fill")
                                }.buttonStyle(SettingsActionButtonStyle(variant: .primary, compact: true)).disabled(bp.groundedMembers.isEmpty)
                            }
                        }
                    }
                }
            }.padding(PlumeMetrics.space4)
        }
    }

    // MARK: - Tab 2: Bilingual Broadcast Composer

    @ViewBuilder
    private var broadcastTabBody: some View {
        if groups.isEmpty {
            VStack(spacing: PlumeMetrics.space2) {
                Spacer()
                Image(systemName: "person.3").font(.system(size: 28)).foregroundStyle(palette.inkTertiary)
                Text(s("groups_ai.bcast.no_groups")).plumeFont(PlumeTypography.caption).foregroundStyle(palette.inkSecondary)
                Button(s("groups_ai.bcast.create_first")) { activeTab = .architect }
                    .buttonStyle(SettingsActionButtonStyle(variant: .primary, compact: true))
                Spacer()
            }.frame(maxWidth: .infinity, maxHeight: .infinity)
        } else if let group = selectedGroup {
            let groupBuckets = ContactGroupsAiEngine.languageBuckets(for: group, contacts: contacts)
            let glossaryCount = TranslationGlossaryStore.shared.enabledCount
            VStack(spacing: 0) {
                VStack(alignment: .leading, spacing: 8) {
                    HStack(spacing: 10) {
                        labeledPicker(s("groups_ai.bcast.group_label"), width: 200) {
                            Picker("", selection: $selectedGroupId) {
                                ForEach(groups) { item in Text("\(item.name) (\(item.handleTag))").tag(Optional(item.id)) }
                            }
                        }
                        labeledPicker(s("groups_ai.bcast.format_label"), width: 170) {
                            Picker("", selection: $broadcastFormat) {
                                ForEach(ContactGroupAiBroadcastFormat.allCases) { f in Text(f.localizedTitle(localeCode: localeCode)).tag(f) }
                            }
                        }
                        labeledPicker(s("groups_ai.bcast.lang_label"), width: 102) {
                            Picker("", selection: $targetLanguage) {
                                ForEach(TranslationTargetLanguage.allCases) { lang in Text(lang.nativeName).tag(lang) }
                            }
                        }
                        labeledPicker(s("groups_ai.bcast.tone_label"), width: 112) {
                            Picker("", selection: $broadcastTone) {
                                ForEach(ContactGroupAiBroadcastTone.allCases) { t in Text(t.localizedTitle(localeCode: localeCode)).tag(t) }
                            }
                        }
                    }

                    HStack(spacing: 6) {
                        if group.defaultRole == .bcc {
                            pill(sf("groups_ai.bcast.bcc_privacy_ok", Int64(group.members.count)), fg: palette.accentSuccess, bg: palette.accentSuccessSoft)
                        } else {
                            let roleLabel = ContactGroupsL10n.string("groups.role.\(group.defaultRole.rawValue)", localeCode: localeCode)
                            pill(sf("groups_ai.bcast.bcc_privacy_warn", roleLabel), fg: palette.accentWarning, bg: palette.accentWarningSoft)
                            Button(s("groups_ai.drawer.fix_bcc")) { onSwitchGroupToBcc(group.id) }
                                .buttonStyle(SettingsActionButtonStyle(variant: .secondary, compact: true))
                        }
                        ForEach(groupBuckets.prefix(4)) { b in pill("\(b.languageCode.uppercased()) \(b.memberCount)", fg: palette.accentAi, bg: palette.accentAiSoft) }
                        if glossaryCount > 0 { pill(sf("groups_ai.bcast.glossary_badge", Int64(glossaryCount)), fg: palette.accentPrimary, bg: palette.accentPrimarySoft) }
                        Spacer()
                    }

                    HStack(spacing: 8) {
                        VStack(alignment: .leading, spacing: 3) {
                            Text(s("groups_ai.bcast.topic_label")).plumeFont(PlumeTypography.timestamp).fontWeight(.semibold).foregroundStyle(palette.inkSecondary)
                            TextField(s("groups_ai.bcast.topic_placeholder"), text: $topicPrompt)
                                .textFieldStyle(.roundedBorder).font(.system(size: 12))
                                .onSubmit { triggerBroadcast(forceRefresh: true) }
                        }
                        if isBroadcasting {
                            Button(s("groups_ai.arch.cancel")) { cancelActiveWork() }
                                .buttonStyle(SettingsActionButtonStyle(variant: .destructive, compact: true)).padding(.top, 16)
                        } else {
                            Button { triggerBroadcast(forceRefresh: true) } label: {
                                Label(s(broadcastDraft == nil ? "groups_ai.bcast.generate" : "groups_ai.bcast.regenerate"), systemImage: "sparkles")
                            }.buttonStyle(SettingsActionButtonStyle(variant: .primary, compact: true)).padding(.top, 16)
                        }
                    }
                }.padding(.horizontal, PlumeMetrics.space4).padding(.vertical, 9).background(palette.canvasList.opacity(0.55))

                Divider().overlay(palette.borderSubtle)

                if isBroadcasting {
                    streamingState(label: s("groups_ai.bcast.streaming"), chars: broadcastStreamTokens)
                } else if let broadcastError {
                    errorState(broadcastError) { triggerBroadcast(forceRefresh: true) }
                } else if let draft = broadcastDraft {
                    broadcastEditorSection(draft: draft, group: group)
                } else {
                    Spacer()
                }
            }
        }
    }

    private func broadcastEditorSection(draft: ContactGroupAiBroadcastDraft, group: ContactGroupRecord) -> some View {
        let liveGuard = ContactGroupsAiEngine.verifyFactGuard(sourcePrompt: topicPrompt, generatedBody: "\(draft.subjectTarget)\n\(draft.bodyTarget)")
        return VStack(spacing: 0) {
            HStack(spacing: 0) {
                ScrollView {
                    VStack(alignment: .leading, spacing: 8) {
                        HStack(spacing: 6) {
                            statusBadge(isDemo: draft.isDemoFallback, fromCache: draft.fromCache, aiEnabled: store.settings.ai.enabled)
                            if draft.glossaryAppliedCount > 0 {
                                pill(sf("groups_ai.bcast.glossary_badge", Int64(draft.glossaryAppliedCount)), fg: palette.accentAi, bg: palette.accentAiSoft)
                            }
                            Spacer()
                        }
                        Text(s("groups_ai.bcast.subject_label")).plumeFont(PlumeTypography.timestamp).fontWeight(.semibold).foregroundStyle(palette.inkSecondary)
                        TextField("", text: Binding(get: { broadcastDraft?.subjectTarget ?? "" }, set: { broadcastDraft?.subjectTarget = $0 }))
                            .textFieldStyle(.roundedBorder).font(.system(size: 12, weight: .medium))

                        Text(s("groups_ai.bcast.body_label")).plumeFont(PlumeTypography.timestamp).fontWeight(.semibold).foregroundStyle(palette.inkSecondary)
                        TextEditor(text: Binding(get: { broadcastDraft?.bodyTarget ?? "" }, set: { broadcastDraft?.bodyTarget = $0 }))
                            .font(.system(size: 12)).scrollContentBackground(.hidden).padding(7)
                            .frame(minHeight: 165, maxHeight: 220)
                            .background(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm).fill(palette.surfaceCard))
                            .overlay(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm).strokeBorder(palette.borderSubtle, lineWidth: 1))
                    }.padding(PlumeMetrics.space3 + 2)
                }.frame(maxWidth: .infinity, maxHeight: .infinity)

                Divider().overlay(palette.borderSubtle)

                ScrollView {
                    VStack(alignment: .leading, spacing: 10) {
                        HStack(spacing: 5) {
                            Image(systemName: "character.bubble").font(.system(size: 11.5, weight: .semibold)).foregroundStyle(palette.accentAi)
                            Text(sf("groups_ai.bcast.back_pane_title", nativeLanguage.nativeName))
                                .plumeFont(PlumeTypography.caption).fontWeight(.semibold).foregroundStyle(palette.inkPrimary)
                        }
                        Text(draft.backTranslationSummary)
                            .plumeFont(PlumeTypography.caption).foregroundStyle(palette.inkSecondary)
                            .fixedSize(horizontal: false, vertical: true).textSelection(.enabled)
                            .padding(10).frame(maxWidth: .infinity, alignment: .leading)
                            .background(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm).fill(palette.surfaceCard))
                            .overlay(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm).strokeBorder(palette.borderSubtle, lineWidth: 0.75))

                        if let trace = draft.reasoningTrace, !trace.isEmpty {
                            thinkingDisclosure(trace: trace, isExpanded: $showBroadcastThinking)
                        }
                    }.padding(PlumeMetrics.space3 + 2)
                }.frame(width: 280).frame(maxHeight: .infinity).background(palette.canvasList.opacity(0.55))
            }

            Divider().overlay(palette.borderSubtle)
            HStack(spacing: 8) {
                let tint = liveGuard.passed ? palette.accentSuccess : palette.accentWarning
                Image(systemName: liveGuard.passed ? "checkmark.shield.fill" : "exclamationmark.triangle.fill").font(.system(size: 12, weight: .semibold)).foregroundStyle(tint)
                Text(s("groups_ai.bcast.fact_guard_title")).plumeFont(PlumeTypography.timestamp).fontWeight(.semibold).foregroundStyle(palette.inkPrimary)
                Text(liveGuard.passed ? s("groups_ai.bcast.fact_guard_ok") : sf("groups_ai.bcast.fact_guard_warn", Int64(liveGuard.unmatchedTokens.count)))
                    .plumeFont(PlumeTypography.timestamp).foregroundStyle(tint).lineLimit(1)
                if !liveGuard.unmatchedTokens.isEmpty {
                    ForEach(liveGuard.unmatchedTokens.prefix(3), id: \.self) { tok in
                        Text(tok).font(.system(size: 10, design: .monospaced)).foregroundStyle(palette.accentWarning)
                            .padding(.horizontal, 5).padding(.vertical, 1.5).background(Capsule().fill(palette.accentWarningSoft))
                    }
                    Button(s("groups_ai.bcast.reinsert_missing")) {
                        broadcastDraft?.bodyTarget.append("\n\nRef: \(liveGuard.unmatchedTokens.joined(separator: " · "))")
                    }.buttonStyle(SettingsActionButtonStyle(variant: .secondary, compact: true))
                }
                Spacer()
            }.padding(.horizontal, PlumeMetrics.space4).padding(.vertical, 6).background(palette.surfaceSubtle.opacity(0.65))

            Divider().overlay(palette.borderSubtle)
            HStack(spacing: PlumeMetrics.space2) {
                Spacer()
                Button { copyBroadcast(draft: draft, markdown: true) } label: { Label(s("groups_ai.bcast.copy_md"), systemImage: "doc.richtext") }
                    .buttonStyle(SettingsActionButtonStyle(variant: .secondary, compact: true))
                Button { copyBroadcast(draft: draft, markdown: false) } label: { Label(s("groups_ai.bcast.copy_text"), systemImage: "doc.on.doc") }
                    .buttonStyle(SettingsActionButtonStyle(variant: .secondary, compact: true))
                Button {
                    onComposeBroadcast(group, draft)
                    dismiss()
                } label: { Label(s("groups_ai.bcast.compose_cta"), systemImage: "paperplane.fill") }
                    .buttonStyle(SettingsActionButtonStyle(variant: .primary, compact: true))
            }.padding(.horizontal, PlumeMetrics.space4).padding(.vertical, PlumeMetrics.space2 + 2).background(palette.surfaceCard)
        }
    }

    // MARK: - Streaming Execution & Cache

    private func triggerArchitect(forceRefresh: Bool) {
        let prompt = architectPrompt.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !prompt.isEmpty else { return }
        cancelActiveWork()
        architectError = nil
        savedGroupRecord = nil
        activeTask = Task { @MainActor in await runArchitect(promptText: prompt, forceRefresh: forceRefresh) }
    }

    @MainActor
    private func runArchitect(promptText: String, forceRefresh: Bool) async {
        let pool = groundedPool
        let cacheKey = ContactGroupsAiEngine.architectCacheKey(userPrompt: promptText, contacts: pool, existingGroups: groups, localeCode: localeCode)
        if !forceRefresh, !isDemoActive,
           let cachedJson = try? await store.client.getTranslationCache(key: cacheKey),
           var cached = ContactGroupsAiEngine.decodeCache(cachedJson, as: ContactGroupAiBlueprint.self, isDemoPredicate: { $0.isDemoFallback }) {
            cached.fromCache = true
            blueprint = cached
            return
        }
        if isDemoActive || !store.settings.ai.enabled {
            blueprint = ContactGroupsAiEngine.buildFallbackGroupBlueprint(
                userPrompt: promptText, contacts: pool, existingGroups: groups, localeCode: localeCode, isDemoFallback: isDemoActive
            )
            return
        }

        isArchitecting = true
        architectStreamTokens = 0
        defer { isArchitecting = false }

        let llmPrompt = ContactGroupsAiEngine.buildGroupArchitectPrompt(userPrompt: promptText, contacts: pool, existingGroups: groups, localeCode: localeCode)
        do {
            let raw = try await streamViaPolishText(promptBody: llmPrompt) { architectStreamTokens = $0 }
            guard !Task.isCancelled else { return }
            let parsed = ContactGroupsAiEngine.parseGroupBlueprint(raw: raw, contacts: pool, existingGroups: groups, localeCode: localeCode)
                ?? ContactGroupsAiEngine.buildFallbackGroupBlueprint(userPrompt: promptText, contacts: pool, existingGroups: groups, localeCode: localeCode, isDemoFallback: false)
            blueprint = parsed
            if !parsed.isDemoFallback, let encoded = ContactGroupsAiEngine.encodeCache(parsed) {
                try? await store.client.setTranslationCache(key: cacheKey, contentJson: encoded)
            }
        } catch is CancellationError {
            return
        } catch {
            guard !Task.isCancelled else { return }
            architectError = error.localizedDescription
        }
    }

    private func triggerBroadcast(forceRefresh: Bool) {
        guard let group = selectedGroup else { return }
        cancelActiveWork()
        broadcastError = nil
        activeTask = Task { @MainActor in await runBroadcast(group: group, forceRefresh: forceRefresh) }
    }

    @MainActor
    private func runBroadcast(group: ContactGroupRecord, forceRefresh: Bool) async {
        let glossary = ContactGroupsAiEngine.activeGlossaryEntries(matching: [group.name, topicPrompt], isDemo: isDemoActive, localeCode: localeCode)
        let cacheKey = ContactGroupsAiEngine.broadcastCacheKey(
            group: group, topicPrompt: topicPrompt, targetLanguage: targetLanguage.rawValue,
            format: broadcastFormat, tone: broadcastTone, glossaryFingerprint: glossary.fingerprint, localeCode: localeCode
        )
        if !forceRefresh, !isDemoActive,
           let cachedJson = try? await store.client.getTranslationCache(key: cacheKey),
           var cached = ContactGroupsAiEngine.decodeCache(cachedJson, as: ContactGroupAiBroadcastDraft.self, isDemoPredicate: { $0.isDemoFallback }) {
            cached.fromCache = true
            broadcastDraft = cached
            return
        }
        if isDemoActive || !store.settings.ai.enabled {
            broadcastDraft = ContactGroupsAiEngine.buildFallbackBroadcastDraft(
                group: group, topicPrompt: topicPrompt, targetLanguage: targetLanguage.rawValue,
                format: broadcastFormat, tone: broadcastTone, glossaryEntries: glossary.entries,
                localeCode: localeCode, isDemoFallback: isDemoActive
            )
            return
        }

        isBroadcasting = true
        broadcastStreamTokens = 0
        defer { isBroadcasting = false }

        let llmPrompt = ContactGroupsAiEngine.buildBroadcastPrompt(
            group: group, topicPrompt: topicPrompt, targetLanguage: targetLanguage.rawValue,
            format: broadcastFormat, tone: broadcastTone, glossaryEntries: glossary.entries, localeCode: localeCode
        )
        do {
            let raw = try await streamViaPolishText(promptBody: llmPrompt) { broadcastStreamTokens = $0 }
            guard !Task.isCancelled else { return }
            let parsed = ContactGroupsAiEngine.parseBroadcastDraft(
                raw: raw, group: group, topicPrompt: topicPrompt, targetLanguage: targetLanguage.rawValue,
                format: broadcastFormat, tone: broadcastTone, glossaryAppliedCount: glossary.entries.count, localeCode: localeCode
            ) ?? ContactGroupsAiEngine.buildFallbackBroadcastDraft(
                group: group, topicPrompt: topicPrompt, targetLanguage: targetLanguage.rawValue,
                format: broadcastFormat, tone: broadcastTone, glossaryEntries: glossary.entries, localeCode: localeCode, isDemoFallback: false
            )
            broadcastDraft = parsed
            if !parsed.isDemoFallback, let encoded = ContactGroupsAiEngine.encodeCache(parsed) {
                try? await store.client.setTranslationCache(key: cacheKey, contentJson: encoded)
            }
        } catch is CancellationError {
            return
        } catch {
            guard !Task.isCancelled else { return }
            broadcastError = error.localizedDescription
        }
    }

    @MainActor
    private func streamViaPolishText(promptBody: String, onProgress: @escaping @MainActor (Int) -> Void) async throws -> String {
        let streamId = UUID().uuidString
        activeStreamId = streamId
        let events = await store.client.subscribeEvents()

        let streamTask = Task { @MainActor () throws -> String in
            var rawBuffer = ""
            for await event in events {
                if Task.isCancelled { throw CancellationError() }
                switch event {
                case .aiStreamDelta(let sid, _, let kind, let delta) where sid == streamId && kind == "polish_text":
                    rawBuffer.append(delta)
                    onProgress(rawBuffer.count)
                case .aiStreamCompleted(let sid, _, let kind, _, let draftResult) where sid == streamId && kind == "polish_text":
                    let trimmed = rawBuffer.trimmingCharacters(in: .whitespacesAndNewlines)
                    return trimmed.isEmpty ? (draftResult?.body ?? rawBuffer) : rawBuffer
                case .aiStreamError(let sid, _, let kind, let err, let canceled) where sid == streamId && kind == "polish_text":
                    if canceled { throw CancellationError() }
                    throw NSError(domain: "ContactGroupsAi", code: 1, userInfo: [NSLocalizedDescriptionKey: err])
                default: break
                }
            }
            return rawBuffer
        }

        do {
            let res = try await store.client.aiPolishTextStream(
                subject: "", body: promptBody, style: .professional, includeSubject: false, streamId: streamId
            )
            if res.streamId != streamId { activeStreamId = res.streamId }
            let result = try await streamTask.value
            activeStreamId = nil
            return result
        } catch {
            streamTask.cancel()
            activeStreamId = nil
            throw error
        }
    }

    private func cancelActiveWork() {
        activeTask?.cancel()
        activeTask = nil
        if let sid = activeStreamId {
            activeStreamId = nil
            Task { [client = store.client] in _ = try? await client.aiCancelStream(streamId: sid) }
        }
        isArchitecting = false
        isBroadcasting = false
    }

    private func copyBroadcast(draft: ContactGroupAiBroadcastDraft, markdown: Bool) {
        let content = markdown
            ? "# \(draft.subjectTarget)\n\n\(draft.bodyTarget)\n\n---\n> \(draft.backTranslationSummary)"
            : "\(draft.subjectTarget)\n\n\(draft.bodyTarget)"
        NSPasteboard.general.clearContents()
        NSPasteboard.general.setString(content, forType: .string)
        onFeedback(s(markdown ? "groups_ai.toast.copied_markdown" : "groups_ai.toast.copied_plain"), false)
    }

    // MARK: - Small Reusable Views

    private func labeledPicker<P: View>(_ label: String, width: CGFloat, @ViewBuilder picker: () -> P) -> some View {
        HStack(spacing: 5) {
            Text(label).plumeFont(PlumeTypography.timestamp).fontWeight(.semibold).foregroundStyle(palette.inkSecondary)
            picker().labelsHidden().controlSize(.small).frame(width: width)
        }
    }

    private func streamingState(label: String, chars: Int) -> some View {
        VStack(spacing: PlumeMetrics.space2) {
            ProgressView().controlSize(.regular)
            Text(label).plumeFont(PlumeTypography.caption).foregroundStyle(palette.inkSecondary)
            if chars > 0 {
                Text("\(chars) chars").font(.system(size: 10, design: .monospaced)).foregroundStyle(palette.inkTertiary)
            }
        }.frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    private func thinkingDisclosure(trace: String, isExpanded: Binding<Bool>) -> some View {
        DisclosureGroup(isExpanded: isExpanded) {
            Text(trace).font(.system(size: 11, design: .monospaced)).foregroundStyle(palette.inkSecondary)
                .textSelection(.enabled).padding(.top, 4)
        } label: {
            HStack(spacing: 4) {
                Image(systemName: "brain.head.profile").font(.system(size: 10.5)).foregroundStyle(palette.accentAi)
                Text(s("groups_ai.badge.thinking")).plumeFont(PlumeTypography.timestamp).fontWeight(.semibold).foregroundStyle(palette.inkSecondary)
            }
        }
    }

    @ViewBuilder
    private func statusBadge(isDemo: Bool, fromCache: Bool, aiEnabled: Bool) -> some View {
        if isDemo {
            pill(s("groups_ai.badge.demo"), fg: palette.accentWarning, bg: palette.accentWarningSoft)
        } else if fromCache {
            pill(s("groups_ai.badge.cached"), fg: palette.accentPrimary, bg: palette.accentPrimarySoft)
        } else if !aiEnabled {
            pill(s("groups_ai.badge.offline"), fg: palette.inkSecondary, bg: palette.surfaceSubtle)
        } else {
            pill(s("groups_ai.badge.live"), fg: palette.accentSuccess, bg: palette.accentSuccessSoft)
        }
    }

    private func errorState(_ message: String, retry: @escaping () -> Void) -> some View {
        VStack(spacing: PlumeMetrics.space2) {
            Image(systemName: "exclamationmark.triangle.fill").font(.system(size: 22)).foregroundStyle(palette.accentDanger)
            Text(message).plumeFont(PlumeTypography.caption).foregroundStyle(palette.accentDanger).multilineTextAlignment(.center).frame(maxWidth: 440)
            Button(s("groups_ai.bcast.regenerate"), action: retry).buttonStyle(SettingsActionButtonStyle(variant: .secondary, compact: true))
        }.frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    private func pill(_ text: String, fg: Color, bg: Color) -> some View {
        Text(text).plumeFont(PlumeTypography.timestamp).fontWeight(.semibold).foregroundStyle(fg)
            .padding(.horizontal, 7).padding(.vertical, 2).background(Capsule().fill(bg)).fixedSize()
    }
}
