import AppKit
import PlumeAppCore
import PlumeClient
import PlumeModels
import PlumeProductivityKit
import SwiftUI
import UniformTypeIdentifiers

/// 3-Tab Translation Memory, Auto-Translation Policy Matrix & Terminology Audit Studio Sheet (760×560).
package struct TranslationMemoryHubSheetView: View {
    @Bindable package var store: AppStore
    package let initialTab: TranslationMemoryStudioTab
    package let initialSummary: TranslationMemorySummaryResult
    package let onSummaryUpdated: (TranslationMemorySummaryResult) -> Void

    @Environment(\.dismiss) private var dismiss
    @Environment(\.plumePalette) private var palette

    @State private var activeTab: TranslationMemoryStudioTab
    @State private var summary: TranslationMemorySummaryResult
    @State private var entries: [TranslationMemoryEntry] = []
    @State private var totalMatched: UInt64 = 0
    @State private var isLoadingMemory: Bool = false

    @State private var searchQuery: String = ""
    @State private var selectedKind: TranslationMemoryKindFilter = .all
    @State private var selectedLanguage: String = "all"
    @State private var expandedKeys: Set<String> = []

    @State private var nlInstruction: String = ""
    @State private var isCompilingPolicy: Bool = false
    @State private var compileResult: TranslationPolicyCompileResult? = nil
    @State private var selectedDraftIds: Set<UUID> = []
    @State private var policyError: String? = nil

    @State private var manualPattern: String = ""
    @State private var manualScope: TranslationPolicyMatchScope = .domain
    @State private var manualAction: TranslationPolicyAction = .autoTranslate
    @State private var manualTargetLang: String = "zh-Hans"
    @State private var manualTone: TranslationPolicyTone = .natural

    @State private var auditResult: TranslationConsistencyAuditResult? = nil
    @State private var isAuditing: Bool = false
    @State private var auditError: String? = nil
    @State private var lockedDriftIds: Set<UUID> = []
    @State private var addedCandidateIds: Set<UUID> = []

    @State private var statusBanner: String? = nil
    @State private var errorBanner: String? = nil

    package init(
        store: AppStore,
        initialTab: TranslationMemoryStudioTab = .memory,
        initialSummary: TranslationMemorySummaryResult = .empty,
        onSummaryUpdated: @escaping (TranslationMemorySummaryResult) -> Void = { _ in }
    ) {
        self.store = store
        self.initialTab = initialTab
        self.initialSummary = initialSummary
        self.onSummaryUpdated = onSummaryUpdated
        self._activeTab = State(initialValue: initialTab)
        self._summary = State(initialValue: initialSummary)
    }

    private var isDemoActive: Bool { store.isDemoMode || store.launchDemoMode }
    private var locale: String { store.effectiveLocaleCode }
    private func t(_ key: String) -> String { TranslationMemoryAiL10n.string(key, localeCode: locale) }
    private func tf(_ key: String, _ args: CVarArg...) -> String {
        let resolved = TranslationMemoryAiL10n.resolvedLocaleCode(from: locale)
        return String(format: t(key), locale: Locale(identifier: resolved), arguments: args)
    }

    private var availableLanguages: [String] {
        var langs = summary.byTargetLanguage.map(\.targetLanguage)
        if selectedLanguage != "all" && !langs.contains(selectedLanguage) { langs.append(selectedLanguage) }
        return langs
    }

    package var body: some View {
        VStack(spacing: 0) {
            headerBar
            Rectangle().fill(palette.borderSubtle).frame(height: 1)
            if summary.isDemoSeeded { demoBanner }

            Group {
                switch activeTab {
                case .memory:
                    memoryTabBody
                case .policies:
                    policiesTabBody
                case .audit:
                    TranslationMemoryAiAuditDrawerView(
                        result: auditResult, isAuditing: isAuditing,
                        glossaryCount: TranslationGlossaryStore.shared.enabledCount,
                        lockedDriftIds: lockedDriftIds, addedCandidateIds: addedCandidateIds,
                        localeCode: locale, errorMessage: auditError,
                        onRunAudit: { Task { await runConsistencyAudit() } },
                        onLockAndInvalidate: { item in Task { await lockDriftItem(item) } },
                        onAddCandidate: { cand in addGlossaryCandidate(cand) }
                    )
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)

            SettingsFooterBar { footerContent }
        }
        .frame(width: 760, height: 560)
        .background(palette.canvasDetail)
        .task {
            TranslationPolicyStore.shared.configureForDemoIfNeeded(isDemo: isDemoActive, localeCode: locale)
            TranslationGlossaryStore.shared.configureForDemoIfNeeded(isDemo: isDemoActive, localeCode: locale)
            await refreshAll()
        }
    }

    private func pill(_ text: String, fg: Color, bg: Color) -> some View {
        Text(text)
            .plumeFont(PlumeTypography.keycap)
            .foregroundStyle(fg)
            .padding(.horizontal, 6.5)
            .padding(.vertical, 2)
            .background(Capsule().fill(bg))
    }

    // MARK: - Header & Demo Banner

    private var headerBar: some View {
        HStack(spacing: PlumeMetrics.space3) {
            ZStack {
                PlumeMetrics.roundedShape(PlumeMetrics.radiusSm + 1).fill(palette.accentPrimarySoft)
                PlumeMetrics.roundedShape(PlumeMetrics.radiusSm + 1)
                    .strokeBorder(palette.accentPrimary.opacity(palette.isDark ? 0.35 : 0.22), lineWidth: 1)
                Image(systemName: "character.book.closed.fill")
                    .font(.system(size: 13.5, weight: .semibold))
                    .foregroundStyle(palette.accentPrimary)
            }
            .frame(width: 30, height: 30)

            VStack(alignment: .leading, spacing: 2) {
                Text(t("hub.title")).plumeFont(PlumeTypography.cardTitle).foregroundStyle(palette.inkPrimary)
                Text(t("hub.subtitle")).plumeFont(PlumeTypography.caption).foregroundStyle(palette.inkSecondary).lineLimit(1)
            }

            Spacer(minLength: PlumeMetrics.space2)

            Picker("", selection: $activeTab) {
                Text(t("hub.tab.memory")).tag(TranslationMemoryStudioTab.memory)
                Text(t("hub.tab.policies")).tag(TranslationMemoryStudioTab.policies)
                Text(t("hub.tab.audit")).tag(TranslationMemoryStudioTab.audit)
            }
            .labelsHidden().pickerStyle(.segmented).frame(width: 280)

            Button(t("hub.done")) { dismiss() }
                .buttonStyle(SettingsActionButtonStyle(variant: .secondary, compact: true))
                .focusEffectDisabled().keyboardShortcut(.escape, modifiers: [])
        }
        .padding(.horizontal, PlumeMetrics.space4)
        .padding(.vertical, PlumeMetrics.space3)
        .background(palette.canvasList)
    }

    private var demoBanner: some View {
        HStack(spacing: 8) {
            Image(systemName: "sparkles").font(.system(size: 11, weight: .semibold)).foregroundStyle(palette.accentWarning)
            Text(t("hub.demo_banner")).plumeFont(PlumeTypography.caption).foregroundStyle(palette.inkSecondary).lineLimit(1)
            Spacer(minLength: 0)
        }
        .padding(.horizontal, PlumeMetrics.space4).padding(.vertical, 6)
        .background(palette.accentWarningSoft.opacity(0.65))
    }

    // MARK: - Tab 1: Translation Memory

    private var memoryTabBody: some View {
        VStack(spacing: 0) {
            VStack(spacing: PlumeMetrics.space2) {
                HStack(spacing: PlumeMetrics.space2) {
                    SettingsInputField(
                        placeholder: t("filter.search_placeholder"),
                        text: $searchQuery,
                        commitOnBlur: false,
                        onCommit: { Task { await loadMemoryList() } }
                    )
                    .onChange(of: searchQuery) { _, _ in Task { await loadMemoryList() } }

                    Picker("", selection: $selectedLanguage) {
                        Text(t("filter.all_languages")).tag("all")
                        ForEach(availableLanguages, id: \.self) { lang in
                            Text(TranslationMemoryAiL10n.languageLabel(lang, localeCode: locale)).tag(lang)
                        }
                    }
                    .labelsHidden().frame(width: 124)
                    .onChange(of: selectedLanguage) { _, _ in Task { await loadMemoryList() } }

                    Menu {
                        Button(t("memory.purge_7d")) { Task { await purgeCache(olderThanDays: 7, currentLangOnly: false) } }
                        Button(t("memory.purge_30d")) { Task { await purgeCache(olderThanDays: 30, currentLangOnly: false) } }
                        if selectedLanguage != "all" {
                            Button(t("memory.purge_current_lang")) { Task { await purgeCache(olderThanDays: nil, currentLangOnly: true) } }
                        }
                        Divider()
                        Button(t("memory.purge_all"), role: .destructive) { Task { await purgeCache(olderThanDays: nil, currentLangOnly: false) } }
                    } label: { Label(t("memory.purge_menu"), systemImage: "trash") }
                    .controlSize(.small).fixedSize()

                    Menu {
                        Button(t("memory.export.copy_tsv")) { copyExport(asJSON: false) }
                        Button(t("memory.export.copy_json")) { copyExport(asJSON: true) }
                        Divider()
                        Button(t("memory.export.save_tsv")) { saveExportFile(asJSON: false) }
                        Button(t("memory.export.save_json")) { saveExportFile(asJSON: true) }
                    } label: { Label(t("memory.export_menu"), systemImage: "square.and.arrow.up") }
                    .controlSize(.small).fixedSize()
                }

                HStack(spacing: 6) {
                    ForEach(TranslationMemoryKindFilter.allCases) { kind in
                        let isSelected = selectedKind == kind
                        Button {
                            selectedKind = kind
                            Task { await loadMemoryList() }
                        } label: {
                            Text(TranslationMemoryAiL10n.kindLabel(kind.rawValue, localeCode: locale))
                                .plumeFont(PlumeTypography.caption)
                                .fontWeight(isSelected ? .semibold : .regular)
                                .foregroundStyle(isSelected ? palette.accentPrimary : palette.inkSecondary)
                                .padding(.horizontal, 9).padding(.vertical, 3.5)
                                .background(Capsule().fill(isSelected ? palette.accentPrimarySoft : palette.surfaceSubtle))
                        }
                        .buttonStyle(.plain)
                    }

                    Spacer(minLength: 8)
                    Text(tf(
                        "memory.stats_summary",
                        Int64(summary.totalEntries),
                        TranslationMemoryAiEngine.formatBytes(summary.totalBytes),
                        Int64(summary.byTargetLanguage.count)
                    ))
                    .plumeFont(PlumeTypography.timestamp).foregroundStyle(palette.inkTertiary)
                }
            }
            .padding(.horizontal, PlumeMetrics.space4).padding(.vertical, PlumeMetrics.space3)

            Rectangle().fill(palette.borderSubtle).frame(height: 1)

            if isLoadingMemory && entries.isEmpty {
                VStack { Spacer(); ProgressView(); Spacer() }
            } else if entries.isEmpty {
                VStack(spacing: 8) {
                    Spacer()
                    Image(systemName: "tray").font(.system(size: 26)).foregroundStyle(palette.inkTertiary)
                    Text(t("memory.empty.title")).plumeFont(PlumeTypography.callout).fontWeight(.semibold).foregroundStyle(palette.inkPrimary)
                    Text(searchQuery.isEmpty && selectedKind == .all && selectedLanguage == "all"
                         ? t("memory.empty.subtitle") : t("memory.empty.filtered"))
                        .plumeFont(PlumeTypography.caption).foregroundStyle(palette.inkSecondary)
                        .multilineTextAlignment(.center).frame(maxWidth: 380)
                    Spacer()
                }
            } else {
                ScrollView {
                    LazyVStack(spacing: PlumeMetrics.space2) {
                        ForEach(entries) { entry in memoryEntryCard(entry) }
                    }
                    .padding(PlumeMetrics.space4)
                }
            }
        }
    }

    private func memoryEntryCard(_ entry: TranslationMemoryEntry) -> some View {
        let isExpanded = expandedKeys.contains(entry.cacheKey)
        let shape = PlumeMetrics.roundedShape(PlumeMetrics.radiusSm)
        let langPair = entry.sourceLanguage.map {
            "\(TranslationMemoryAiL10n.languageLabel($0, localeCode: locale)) → \(TranslationMemoryAiL10n.languageLabel(entry.targetLanguage, localeCode: locale))"
        } ?? TranslationMemoryAiL10n.languageLabel(entry.targetLanguage, localeCode: locale)

        return VStack(alignment: .leading, spacing: 6) {
            HStack(spacing: 6) {
                pill(TranslationMemoryAiL10n.kindLabel(entry.kind, localeCode: locale), fg: palette.accentPrimary, bg: palette.accentPrimarySoft)
                pill(langPair, fg: palette.accentAi, bg: palette.accentAiSoft)
                Text(TranslationMemoryAiEngine.formatBytes(entry.byteSize)).plumeFont(PlumeTypography.timestamp).foregroundStyle(palette.inkTertiary)
                Text("·").foregroundStyle(palette.inkTertiary)
                Text(TranslationMemoryAiL10n.formatRelativeTime(timestamp: entry.createdAtTs, localeCode: locale))
                    .plumeFont(PlumeTypography.timestamp).foregroundStyle(palette.inkTertiary)
                Spacer(minLength: 6)

                Button(isExpanded ? t("memory.entry.collapse") : t("memory.entry.expand")) {
                    if isExpanded { expandedKeys.remove(entry.cacheKey) } else { expandedKeys.insert(entry.cacheKey) }
                }
                .buttonStyle(SettingsActionButtonStyle(variant: .secondary, compact: true)).focusEffectDisabled()

                PlumeIconButton(systemImage: "trash", size: 24, iconSize: 11, helpText: t("memory.entry.delete")) {
                    Task { await deleteSingleEntry(entry) }
                }
            }

            Text(entry.subjectPreview.isEmpty ? t("memory.entry.no_subject") : entry.subjectPreview)
                .plumeFont(PlumeTypography.callout).fontWeight(.medium).foregroundStyle(palette.inkPrimary)
                .lineLimit(isExpanded ? nil : 1)

            if !entry.bodyPreview.isEmpty {
                Text(entry.bodyPreview)
                    .plumeFont(PlumeTypography.caption).foregroundStyle(palette.inkSecondary)
                    .lineLimit(isExpanded ? nil : 2).fixedSize(horizontal: false, vertical: true)
            }

            if isExpanded {
                HStack(spacing: 6) {
                    Text(t("memory.entry.cache_key")).plumeFont(PlumeTypography.keycap).foregroundStyle(palette.inkTertiary)
                    Text(entry.cacheKey).plumeFont(PlumeTypography.keycap).foregroundStyle(palette.inkSecondary)
                        .textSelection(.enabled).lineLimit(1).truncationMode(.middle)
                }
                .padding(.top, 2)
            }
        }
        .padding(.horizontal, 12).padding(.vertical, 10)
        .background(shape.fill(palette.surfaceCard))
        .overlay(shape.strokeBorder(palette.borderSubtle, lineWidth: 1))
    }

    // MARK: - Tab 2: Auto-Translate Policies & NL Compiler

    private var policiesTabBody: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: PlumeMetrics.space3) {
                policyCompilerCard
                manualPolicyAddCard
                domainRulesSection
                daemonOverridesSection
            }
            .padding(PlumeMetrics.space4)
        }
    }

    private var policyCompilerCard: some View {
        PlumeGlassCard(
            cornerRadius: PlumeMetrics.radiusMd,
            padding: EdgeInsets(top: 12, leading: 14, bottom: 12, trailing: 14),
            elevation: .flat,
            accentBarColor: palette.accentAi
        ) {
            VStack(alignment: .leading, spacing: 9) {
                HStack(spacing: 6) {
                    Image(systemName: "wand.and.stars").font(.system(size: 12.5, weight: .semibold)).foregroundStyle(palette.accentAi)
                    Text(t("policy.compiler.title")).plumeFont(PlumeTypography.callout).fontWeight(.semibold).foregroundStyle(palette.inkPrimary)
                    Spacer()
                }
                Text(t("policy.compiler.subtitle")).plumeFont(PlumeTypography.caption).foregroundStyle(palette.inkSecondary)

                HStack(spacing: 8) {
                    SettingsInputField(
                        placeholder: t("policy.compiler.placeholder"),
                        text: $nlInstruction,
                        commitOnBlur: false,
                        onCommit: { Task { await compileNaturalLanguagePolicy() } }
                    )
                    Button { Task { await compileNaturalLanguagePolicy() } } label: {
                        HStack(spacing: 5) {
                            if isCompilingPolicy {
                                ProgressView().controlSize(.small)
                                Text(t("policy.compiler.compiling"))
                            } else {
                                Image(systemName: "sparkles").font(.system(size: 11, weight: .semibold))
                                Text(t("policy.compiler.compile"))
                            }
                        }
                    }
                    .buttonStyle(SettingsActionButtonStyle(variant: .primary, compact: true))
                    .disabled(isCompilingPolicy || nlInstruction.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                    .focusEffectDisabled()
                }

                HStack(spacing: 6) {
                    exampleChip(t("policy.compiler.example_1"))
                    exampleChip(t("policy.compiler.example_2"))
                }

                if let policyError {
                    Text(policyError).plumeFont(PlumeTypography.caption).foregroundStyle(palette.accentDanger)
                }
                if let compiled = compileResult {
                    compiledDraftsPreview(compiled)
                }
            }
        }
    }

    private func exampleChip(_ text: String) -> some View {
        Button { nlInstruction = text } label: {
            Text(text).plumeFont(PlumeTypography.keycap).foregroundStyle(palette.inkSecondary)
                .lineLimit(1).truncationMode(.tail)
                .padding(.horizontal, 8).padding(.vertical, 3.5)
                .background(Capsule().fill(palette.surfaceSubtle))
                .overlay(Capsule().strokeBorder(palette.borderSubtle, lineWidth: 1))
        }
        .buttonStyle(.plain)
    }

    private func compiledDraftsPreview(_ compiled: TranslationPolicyCompileResult) -> some View {
        let shape = PlumeMetrics.roundedShape(PlumeMetrics.radiusSm)
        return VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 6) {
                Text(t("policy.compiler.preview_title")).plumeFont(PlumeTypography.caption).fontWeight(.semibold).foregroundStyle(palette.inkPrimary)
                pill(compiled.usedLiveAi ? t("policy.compiler.badge_live") : t("policy.compiler.badge_demo"),
                     fg: compiled.usedLiveAi ? palette.accentAi : palette.accentWarning,
                     bg: compiled.usedLiveAi ? palette.accentAiSoft : palette.accentWarningSoft)
                Spacer()
                Button(t("policy.compiler.discard")) {
                    compileResult = nil
                    selectedDraftIds.removeAll()
                }
                .buttonStyle(SettingsActionButtonStyle(variant: .secondary, compact: true)).focusEffectDisabled()

                Button(tf("policy.compiler.apply_selected", Int64(selectedDraftIds.count))) { applyCompiledDrafts() }
                    .buttonStyle(SettingsActionButtonStyle(variant: .primary, compact: true))
                    .disabled(selectedDraftIds.isEmpty).focusEffectDisabled()
            }

            Text(compiled.summary).plumeFont(PlumeTypography.caption).foregroundStyle(palette.inkSecondary)

            ForEach(compiled.drafts) { draft in
                let checked = selectedDraftIds.contains(draft.id)
                HStack(spacing: 8) {
                    Button {
                        if checked { selectedDraftIds.remove(draft.id) } else { selectedDraftIds.insert(draft.id) }
                    } label: {
                        Image(systemName: checked ? "checkmark.square.fill" : "square")
                            .font(.system(size: 13))
                            .foregroundStyle(checked ? palette.accentPrimary : palette.inkTertiary)
                    }
                    .buttonStyle(.plain)

                    VStack(alignment: .leading, spacing: 2) {
                        HStack(spacing: 6) {
                            Text(draft.pattern).plumeFont(PlumeTypography.callout).fontWeight(.semibold).foregroundStyle(palette.inkPrimary)
                            pill(TranslationMemoryAiL10n.actionLabel(draft.action, localeCode: locale),
                                 fg: draft.action == .autoTranslate ? palette.accentSuccess : palette.accentWarning,
                                 bg: draft.action == .autoTranslate ? palette.accentSuccessSoft : palette.accentWarningSoft)
                            if draft.action == .autoTranslate {
                                Text("\(TranslationMemoryAiL10n.languageLabel(draft.targetLanguage, localeCode: locale)) · \(TranslationMemoryAiL10n.displayModeLabel(draft.displayMode, localeCode: locale)) · \(TranslationMemoryAiL10n.toneLabel(draft.tone, localeCode: locale))")
                                    .plumeFont(PlumeTypography.keycap).foregroundStyle(palette.inkSecondary)
                            }
                            if draft.replacesExisting {
                                Text(t("policy.compiler.badge_replace")).plumeFont(PlumeTypography.keycap).foregroundStyle(palette.accentPrimary)
                            }
                        }
                        Text(draft.rationale).plumeFont(PlumeTypography.caption).foregroundStyle(palette.inkSecondary).lineLimit(2)
                    }
                    Spacer(minLength: 0)
                }
                .padding(8)
                .background(shape.fill(palette.surfaceCard))
                .overlay(shape.strokeBorder(palette.borderSubtle, lineWidth: 1))
            }
        }
        .padding(10)
        .background(shape.fill(palette.surfaceSubtle))
    }

    private var manualPolicyAddCard: some View {
        let shape = PlumeMetrics.roundedShape(PlumeMetrics.radiusSm)
        return VStack(alignment: .leading, spacing: 8) {
            Text(t("policy.manual.title")).plumeFont(PlumeTypography.sectionHeader).foregroundStyle(palette.inkSecondary)
            HStack(spacing: 6) {
                SettingsInputField(placeholder: t("policy.manual.pattern_placeholder"), text: $manualPattern, commitOnBlur: false, onCommit: addManualRule)
                Picker("", selection: $manualScope) {
                    ForEach(TranslationPolicyMatchScope.allCases) { s in Text(TranslationMemoryAiL10n.scopeLabel(s, localeCode: locale)).tag(s) }
                }.labelsHidden().frame(width: 84)
                Picker("", selection: $manualAction) {
                    ForEach(TranslationPolicyAction.allCases) { a in Text(TranslationMemoryAiL10n.actionLabel(a, localeCode: locale)).tag(a) }
                }.labelsHidden().frame(width: 112)
                Picker("", selection: $manualTargetLang) {
                    ForEach(TranslationTargetLanguage.allCases) { l in Text(l.nativeName).tag(l.rawValue) }
                }.labelsHidden().frame(width: 96).disabled(manualAction == .neverTranslate)
                Picker("", selection: $manualTone) {
                    ForEach(TranslationPolicyTone.allCases) { tn in Text(TranslationMemoryAiL10n.toneLabel(tn, localeCode: locale)).tag(tn) }
                }.labelsHidden().frame(width: 102).disabled(manualAction == .neverTranslate)
                Button(t("policy.manual.add")) { addManualRule() }
                    .buttonStyle(SettingsActionButtonStyle(variant: .secondary, compact: true))
                    .disabled(manualPattern.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                    .focusEffectDisabled()
            }
        }
        .padding(12)
        .background(shape.fill(palette.surfaceCard))
        .overlay(shape.strokeBorder(palette.borderSubtle, lineWidth: 1))
    }

    private var domainRulesSection: some View {
        let rules = TranslationPolicyStore.shared.rules
        let shape = PlumeMetrics.roundedShape(PlumeMetrics.radiusSm)
        return VStack(alignment: .leading, spacing: 6) {
            Text(tf("policy.rules.title", Int64(rules.count))).plumeFont(PlumeTypography.sectionHeader).foregroundStyle(palette.inkSecondary)
            if rules.isEmpty {
                Text(t("policy.rules.empty")).plumeFont(PlumeTypography.caption).foregroundStyle(palette.inkTertiary)
                    .padding(12).frame(maxWidth: .infinity, alignment: .leading).background(shape.fill(palette.surfaceSubtle))
            } else {
                ForEach(rules) { rule in
                    HStack(spacing: 8) {
                        VStack(alignment: .leading, spacing: 2) {
                            HStack(spacing: 6) {
                                pill(TranslationMemoryAiL10n.scopeLabel(rule.matchScope, localeCode: locale), fg: palette.inkSecondary, bg: palette.surfaceSubtle)
                                Text(rule.pattern).plumeFont(PlumeTypography.callout).fontWeight(.semibold).foregroundStyle(palette.inkPrimary)
                                if rule.action == .autoTranslate {
                                    Text("\(TranslationMemoryAiL10n.languageLabel(rule.targetLanguage, localeCode: locale)) · \(TranslationMemoryAiL10n.displayModeLabel(rule.displayMode, localeCode: locale)) · \(TranslationMemoryAiL10n.toneLabel(rule.tone, localeCode: locale))")
                                        .plumeFont(PlumeTypography.keycap).foregroundStyle(palette.accentPrimary)
                                }
                            }
                            if !rule.note.isEmpty {
                                Text(rule.note).plumeFont(PlumeTypography.caption).foregroundStyle(palette.inkSecondary).lineLimit(1)
                            }
                        }
                        Spacer(minLength: 8)
                        Button(TranslationMemoryAiL10n.actionLabel(rule.action, localeCode: locale)) {
                            TranslationPolicyStore.shared.toggleAction(id: rule.id)
                        }
                        .buttonStyle(SettingsActionButtonStyle(variant: .secondary, compact: true)).focusEffectDisabled()
                        PlumeIconButton(systemImage: "trash", size: 24, iconSize: 11, helpText: t("memory.entry.delete")) {
                            TranslationPolicyStore.shared.deleteRule(id: rule.id)
                        }
                    }
                    .padding(.horizontal, 12).padding(.vertical, 9)
                    .background(shape.fill(palette.surfaceCard))
                    .overlay(shape.strokeBorder(palette.borderSubtle, lineWidth: 1))
                }
            }
        }
    }

    private var daemonOverridesSection: some View {
        let overrides = summary.senderOverrides
        let shape = PlumeMetrics.roundedShape(PlumeMetrics.radiusSm)
        return VStack(alignment: .leading, spacing: 6) {
            Text(tf("policy.overrides.title", Int64(overrides.count))).plumeFont(PlumeTypography.sectionHeader).foregroundStyle(palette.inkSecondary)
            if overrides.isEmpty {
                Text(t("policy.overrides.empty")).plumeFont(PlumeTypography.caption).foregroundStyle(palette.inkTertiary)
                    .padding(12).frame(maxWidth: .infinity, alignment: .leading).background(shape.fill(palette.surfaceSubtle))
            } else {
                ForEach(overrides) { ov in
                    HStack(spacing: 8) {
                        Text(ov.senderAddr).plumeFont(PlumeTypography.callout).foregroundStyle(palette.inkPrimary).lineLimit(1)
                        if let auto = ov.autoTranslate {
                            pill(auto ? t("policy.action.auto") : t("policy.action.never"),
                                 fg: auto ? palette.accentSuccess : palette.accentWarning,
                                 bg: auto ? palette.accentSuccessSoft : palette.accentWarningSoft)
                        }
                        if let mode = ov.displayMode {
                            Text(TranslationMemoryAiL10n.displayModeLabel(mode, localeCode: locale)).plumeFont(PlumeTypography.keycap).foregroundStyle(palette.inkSecondary)
                        }
                        Spacer(minLength: 8)
                        PlumeIconButton(systemImage: "xmark.circle", size: 24, iconSize: 11, helpText: t("policy.overrides.remove")) {
                            Task { await removeSenderOverride(ov.senderAddr) }
                        }
                    }
                    .padding(.horizontal, 12).padding(.vertical, 8)
                    .background(shape.fill(palette.surfaceSubtle))
                    .overlay(shape.strokeBorder(palette.borderSubtle, lineWidth: 1))
                }
            }
        }
    }

    // MARK: - Footer

    private var footerContent: some View {
        HStack(spacing: 8) {
            if let err = errorBanner {
                Image(systemName: "exclamationmark.triangle.fill").font(.system(size: 11.5)).foregroundStyle(palette.accentDanger)
                Text(err).plumeFont(PlumeTypography.caption).foregroundStyle(palette.accentDanger).lineLimit(1)
            } else if let ok = statusBanner {
                Image(systemName: "checkmark.circle.fill").font(.system(size: 11.5)).foregroundStyle(palette.accentSuccess)
                Text(ok).plumeFont(PlumeTypography.caption).foregroundStyle(palette.accentSuccess).lineLimit(1)
            } else {
                Text(tf(
                    "memory.stats_summary",
                    Int64(totalMatched > 0 ? totalMatched : summary.totalEntries),
                    TranslationMemoryAiEngine.formatBytes(summary.totalBytes),
                    Int64(summary.byTargetLanguage.count)
                ))
                .plumeFont(PlumeTypography.caption).foregroundStyle(palette.inkTertiary)
            }
            Spacer(minLength: 8)
            PlumeIconButton(systemImage: "arrow.clockwise", size: 26, iconSize: 12, helpText: t("card.action.refresh")) {
                Task { await refreshAll() }
            }
        }
    }

    // MARK: - Actions

    private func refreshAll() async {
        await loadSummary()
        await loadMemoryList()
    }

    private func loadSummary() async {
        if let fetched = try? await store.client.aiTranslationMemorySummary() {
            summary = fetched
            onSummaryUpdated(fetched)
        }
    }

    private func loadMemoryList() async {
        isLoadingMemory = true
        defer { isLoadingMemory = false }
        do {
            let res = try await store.client.aiTranslationMemoryList(
                query: searchQuery, kind: selectedKind.rawValue,
                targetLanguage: selectedLanguage, limit: 100, offset: 0
            )
            entries = res.entries
            totalMatched = res.totalMatched
        } catch {
            errorBanner = error.localizedDescription
        }
    }

    private func deleteSingleEntry(_ entry: TranslationMemoryEntry) async {
        errorBanner = nil
        do {
            let res = try await store.client.aiTranslationMemoryDelete(cacheKeys: [entry.cacheKey])
            statusBanner = tf("memory.status.deleted", Int64(res.deletedCount), TranslationMemoryAiEngine.formatBytes(res.reclaimedBytes))
            await refreshAll()
        } catch {
            errorBanner = error.localizedDescription
        }
    }

    private func purgeCache(olderThanDays: Int?, currentLangOnly: Bool) async {
        errorBanner = nil
        do {
            let res = try await store.client.aiTranslationMemoryPurge(
                kind: selectedKind == .all ? nil : selectedKind.rawValue,
                targetLanguage: currentLangOnly && selectedLanguage != "all" ? selectedLanguage : nil,
                olderThanDays: olderThanDays
            )
            statusBanner = res.deletedCount > 0
                ? tf("memory.status.purged", Int64(res.deletedCount), TranslationMemoryAiEngine.formatBytes(res.reclaimedBytes))
                : t("memory.status.nothing_purged")
            await refreshAll()
        } catch {
            errorBanner = error.localizedDescription
        }
    }

    private func copyExport(asJSON: Bool) {
        let payload = asJSON ? TranslationMemoryAiEngine.exportEntriesAsJSON(entries) : TranslationMemoryAiEngine.exportEntriesAsTSV(entries)
        NSPasteboard.general.clearContents()
        NSPasteboard.general.setString(payload, forType: .string)
        errorBanner = nil
        statusBanner = tf(asJSON ? "memory.status.copied_json" : "memory.status.copied_tsv", Int64(entries.count))
    }

    private func saveExportFile(asJSON: Bool) {
        let payload = asJSON ? TranslationMemoryAiEngine.exportEntriesAsJSON(entries) : TranslationMemoryAiEngine.exportEntriesAsTSV(entries)
        let panel = NSSavePanel()
        panel.allowedContentTypes = [asJSON ? .json : .tabSeparatedText]
        panel.nameFieldStringValue = asJSON ? "plume-translation-memory.json" : "plume-translation-memory.tsv"
        if panel.runModal() == .OK, let url = panel.url {
            do {
                try payload.write(to: url, atomically: true, encoding: .utf8)
                errorBanner = nil
                statusBanner = tf("memory.status.saved_file", Int64(entries.count), url.lastPathComponent)
            } catch {
                errorBanner = error.localizedDescription
            }
        }
    }

    private func addManualRule() {
        let trimmed = manualPattern.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return }
        let rule = DomainTranslationRule(
            pattern: trimmed, matchScope: manualScope, action: manualAction,
            targetLanguage: manualTargetLang,
            displayMode: manualAction == .neverTranslate ? "original" : "bilingual",
            tone: manualTone
        )
        if TranslationPolicyStore.shared.upsertRule(rule) {
            manualPattern = ""
            errorBanner = nil
            statusBanner = tf("policy.compiler.applied", Int64(1))
        }
    }

    private func removeSenderOverride(_ senderAddr: String) async {
        errorBanner = nil
        if (try? await store.client.deleteSenderPreference(senderAddr: senderAddr)) != nil || isDemoActive {
            summary = TranslationMemorySummaryResult(
                totalEntries: summary.totalEntries, totalBytes: summary.totalBytes,
                oldestCreatedAtTs: summary.oldestCreatedAtTs, newestCreatedAtTs: summary.newestCreatedAtTs,
                byKind: summary.byKind, byTargetLanguage: summary.byTargetLanguage,
                senderOverrides: summary.senderOverrides.filter { $0.senderAddr != senderAddr },
                isDemoSeeded: summary.isDemoSeeded
            )
            onSummaryUpdated(summary)
            statusBanner = tf("policy.overrides.removed", senderAddr)
        }
    }

    private func makeAiCompletionFn() -> TranslationMemoryCompleteTextFn {
        let client = store.client
        let glossaryParams = TranslationGlossaryStore.shared.rpcGlossaryParams
        return { system, prompt, scenario, outputLanguage, responseFormat in
            let res = try await client.aiCompleteText(
                system: system, prompt: prompt, scenario: scenario,
                outputLanguage: outputLanguage, responseFormat: responseFormat, glossary: glossaryParams
            )
            return res.text
        }
    }

    private func compileNaturalLanguagePolicy() async {
        isCompilingPolicy = true
        policyError = nil
        defer { isCompilingPolicy = false }
        do {
            let compiled = try await TranslationMemoryAiEngine.compileNaturalLanguagePolicies(
                instruction: nlInstruction, existingRules: TranslationPolicyStore.shared.rules,
                localeCode: locale, isDemo: isDemoActive, aiEnabled: store.settings.ai.enabled,
                completeText: makeAiCompletionFn()
            )
            compileResult = compiled
            selectedDraftIds = Set(compiled.drafts.map(\.id))
        } catch TranslationMemoryAiEngineError.aiDisabled {
            policyError = t("policy.error.ai_disabled")
        } catch {
            policyError = error.localizedDescription
        }
    }

    private func applyCompiledDrafts() {
        guard let compiled = compileResult else { return }
        let chosen = compiled.drafts.filter { selectedDraftIds.contains($0.id) }.map { $0.toDomainRule() }
        let count = TranslationPolicyStore.shared.applyRules(chosen)
        compileResult = nil
        selectedDraftIds.removeAll()
        nlInstruction = ""
        errorBanner = nil
        statusBanner = tf("policy.compiler.applied", Int64(count))
    }

    private func runConsistencyAudit() async {
        isAuditing = true
        auditError = nil
        defer { isAuditing = false }
        if entries.isEmpty { await loadMemoryList() }
        do {
            let result = try await TranslationMemoryAiEngine.auditConsistencyAndDrift(
                entries: entries, glossaryTerms: TranslationGlossaryStore.shared.enabledEntries,
                localeCode: locale, isDemo: isDemoActive, aiEnabled: store.settings.ai.enabled,
                completeText: makeAiCompletionFn()
            )
            auditResult = result
            lockedDriftIds.removeAll()
            addedCandidateIds.removeAll()
        } catch TranslationMemoryAiEngineError.aiDisabled {
            auditError = t("audit.error.ai_disabled")
        } catch {
            auditError = error.localizedDescription
        }
    }

    private func lockDriftItem(_ item: TranslationTermDriftItem) async {
        TranslationGlossaryStore.shared.addEntry(
            source: item.term, target: item.preserveOriginal ? "" : item.recommendedTarget,
            preserveOriginal: item.preserveOriginal, note: item.rationale
        )
        var clearedCount: UInt64 = 0
        if !item.affectedCacheKeys.isEmpty,
           let res = try? await store.client.aiTranslationMemoryDelete(cacheKeys: item.affectedCacheKeys)
        {
            clearedCount = res.deletedCount
        }
        lockedDriftIds.insert(item.id)
        errorBanner = nil
        statusBanner = tf("audit.drift.status_locked", item.term, Int64(clearedCount))
        await refreshAll()
    }

    private func addGlossaryCandidate(_ candidate: TranslationGlossaryCandidate) {
        TranslationGlossaryStore.shared.addEntry(
            source: candidate.source, target: candidate.preserveOriginal ? "" : candidate.recommendedTarget,
            preserveOriginal: candidate.preserveOriginal, note: candidate.note
        )
        addedCandidateIds.insert(candidate.id)
        errorBanner = nil
        statusBanner = tf("audit.candidates.status_added", candidate.source)
    }
}
