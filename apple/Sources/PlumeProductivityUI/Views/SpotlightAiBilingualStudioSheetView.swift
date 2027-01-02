import PlumeAppCore
import PlumeClient
import PlumeModels
import PlumeProductivityKit
import SwiftUI

enum SpotlightAiStudioTab: String, CaseIterable, Identifiable {
    case entries
    case recall

    var id: String { rawValue }

    func title(localeCode: String) -> String {
        switch self {
        case .entries: SpotlightAiBilingualL10n.string("spotlight_ai.studio.tab.entries", localeCode: localeCode)
        case .recall: SpotlightAiBilingualL10n.string("spotlight_ai.studio.tab.recall", localeCode: localeCode)
        }
    }
}

enum SpotlightAiEntrySourceFilter: String, CaseIterable, Identifiable {
    case all
    case ai
    case local

    var id: String { rawValue }

    func title(localeCode: String) -> String {
        switch self {
        case .all: SpotlightAiBilingualL10n.string("spotlight_ai.entries.filter_all", localeCode: localeCode)
        case .ai: SpotlightAiBilingualL10n.string("spotlight_ai.entries.filter_ai", localeCode: localeCode)
        case .local: SpotlightAiBilingualL10n.string("spotlight_ai.entries.filter_local", localeCode: localeCode)
        }
    }
}

/// 820×600 Atelier modal studio for cross-language Spotlight semantic keyword enrichment
/// and Before vs. After CoreSpotlight recall testing.
struct SpotlightAiBilingualStudioSheetView: View {
    @Bindable var store: AppStore
    @Bindable var spotlight: SpotlightIndexingService

    @Environment(\.dismiss) private var dismiss
    @Environment(\.openSettings) private var openSettings
    @Environment(\.plumePalette) private var palette

    @State private var activeTab: SpotlightAiStudioTab = .entries
    @State private var selectedPack: SpotlightBilingualLanguagePack = .zhEn
    @State private var draftEntries: [SpotlightBilingualEnrichmentEntry] = []
    @State private var entryFilterText: String = ""
    @State private var sourceFilter: SpotlightAiEntrySourceFilter = .all
    @State private var newKeywordInputs: [String: String] = [:]
    @State private var probeQuery: String = "发票"

    @State private var isEnriching: Bool = false
    @State private var isApplying: Bool = false
    @State private var statusBanner: (message: String, isError: Bool)? = nil
    @State private var enrichTask: Task<Void, Never>? = nil

    private var localeCode: String { store.effectiveLocaleCode }
    private var isDemoActive: Bool { store.isDemoMode || store.launchDemoMode || spotlight.isDemoMode }
    private var privacyOnly: Bool { spotlight.preferences.privacySubjectAndSenderOnly }

    private func sb(_ key: String) -> String {
        SpotlightAiBilingualL10n.string(key, localeCode: localeCode)
    }

    private func sbf(_ key: String, _ args: CVarArg...) -> String {
        let resolved = SpotlightIndexingL10n.resolvedLocaleCode(from: localeCode)
        let template = SpotlightAiBilingualL10n.string(key, localeCode: resolved)
        return String(format: template, locale: Locale(identifier: resolved), arguments: args)
    }

    private var messagesById: [String: MessageSummary] {
        Dictionary(uniqueKeysWithValues: store.messages.map { ($0.id, $0) })
    }

    private var draftEnrichmentsById: [String: SpotlightBilingualEnrichmentEntry] {
        Dictionary(uniqueKeysWithValues: draftEntries.map { ($0.messageId, $0) })
    }

    private var filteredEntries: [SpotlightBilingualEnrichmentEntry] {
        let needle = entryFilterText.trimmingCharacters(in: .whitespacesAndNewlines)
        return draftEntries.filter { entry in
            switch sourceFilter {
            case .all: break
            case .ai: if entry.source != .ai { return false }
            case .local: if entry.source != .localFallback { return false }
            }
            guard !needle.isEmpty else { return true }
            let msg = messagesById[entry.messageId]
            let subject = msg?.subject ?? ""
            let sender = msg?.from.address ?? ""
            let senderName = msg?.from.name ?? ""
            return subject.localizedCaseInsensitiveContains(needle)
                || sender.localizedCaseInsensitiveContains(needle)
                || senderName.localizedCaseInsensitiveContains(needle)
                || entry.bilingualTitle.localizedCaseInsensitiveContains(needle)
                || entry.crossLanguageKeywords.contains(where: { $0.localizedCaseInsensitiveContains(needle) })
        }
    }

    var body: some View {
        VStack(spacing: 0) {
            headerBar
            Divider().overlay(palette.borderSubtle)

            if isDemoActive {
                demoBanner
                Divider().overlay(palette.borderSubtle)
            } else if !store.settings.ai.enabled {
                aiDisabledBanner
                Divider().overlay(palette.borderSubtle)
            }

            controlToolbar
            Divider().overlay(palette.borderSubtle)

            if let statusBanner {
                statusBannerStrip(message: statusBanner.message, isError: statusBanner.isError)
                Divider().overlay(palette.borderSubtle)
            }

            if activeTab == .entries {
                entriesWorkspace
            } else {
                SpotlightAiBilingualRecallProbeView(
                    messages: store.messages,
                    enrichmentsById: draftEnrichmentsById,
                    preferences: spotlight.preferences,
                    localeCode: localeCode,
                    probeQuery: $probeQuery
                )
            }
        }
        .frame(width: 820, height: 600)
        .background(palette.canvasDetail)
        .onAppear {
            loadInitialDrafts()
        }
        .onDisappear {
            enrichTask?.cancel()
            enrichTask = nil
        }
    }

    // MARK: - Header & Banners

    private var headerBar: some View {
        HStack(spacing: PlumeMetrics.space3) {
            ZStack {
                PlumeMetrics.roundedShape(PlumeMetrics.radiusSm + 1)
                    .fill(palette.accentAiSoft)
                PlumeMetrics.roundedShape(PlumeMetrics.radiusSm + 1)
                    .strokeBorder(palette.accentAi.opacity(palette.isDark ? 0.36 : 0.22), lineWidth: 1)
                Image(systemName: "sparkles")
                    .font(.system(size: 13.5, weight: .semibold))
                    .foregroundStyle(palette.accentAi)
            }
            .frame(width: 30, height: 30)

            VStack(alignment: .leading, spacing: 1.5) {
                Text(sb("spotlight_ai.studio.title"))
                    .plumeFont(PlumeTypography.cardTitle)
                    .foregroundStyle(palette.inkPrimary)
                    .lineLimit(1)
                Text(sb("spotlight_ai.studio.subtitle"))
                    .plumeFont(PlumeTypography.caption)
                    .foregroundStyle(palette.inkSecondary)
                    .lineLimit(1)
            }

            Spacer(minLength: PlumeMetrics.space2)

            HStack(spacing: 4) {
                Image(systemName: privacyOnly ? "lock.shield.fill" : "doc.text.magnifyingglass")
                    .font(.system(size: 10.5, weight: .semibold))
                Text(sb(privacyOnly ? "spotlight_ai.studio.privacy_on" : "spotlight_ai.studio.privacy_off"))
                    .plumeFont(PlumeTypography.caption)
                    .fontWeight(.medium)
            }
            .foregroundStyle(privacyOnly ? palette.accentPrimary : palette.inkSecondary)
            .padding(.horizontal, 8)
            .padding(.vertical, 4)
            .background(Capsule(style: .continuous).fill(privacyOnly ? palette.accentPrimarySoft : palette.surfaceSubtle))

            Button(sb("spotlight_ai.studio.close")) {
                dismiss()
            }
            .buttonStyle(SettingsActionButtonStyle(variant: .secondary, compact: true))
            .keyboardShortcut(.escape, modifiers: [])
        }
        .padding(.horizontal, PlumeMetrics.space4)
        .padding(.vertical, PlumeMetrics.space2 + 2)
    }

    private var demoBanner: some View {
        HStack(spacing: 8) {
            Image(systemName: "info.circle.fill")
                .font(.system(size: 11.5))
                .foregroundStyle(palette.accentAi)
            Text(sb("spotlight_ai.studio.demo_banner"))
                .plumeFont(PlumeTypography.caption)
                .foregroundStyle(palette.inkSecondary)
            Spacer()
        }
        .padding(.horizontal, PlumeMetrics.space4)
        .padding(.vertical, 6)
        .background(palette.accentAiSoft.opacity(0.35))
    }

    private var aiDisabledBanner: some View {
        HStack(spacing: 8) {
            Image(systemName: "info.circle.fill")
                .font(.system(size: 11.5))
                .foregroundStyle(palette.accentAi)
            Text(sb("spotlight_ai.studio.ai_disabled_banner"))
                .plumeFont(PlumeTypography.caption)
                .foregroundStyle(palette.inkSecondary)
            Spacer()
            Button(sb("spotlight_ai.studio.open_ai_settings")) {
                dismiss()
                store.selectedSettingsTab = .ai
                openSettings()
            }
            .buttonStyle(SettingsActionButtonStyle(variant: .secondary, compact: true))
        }
        .padding(.horizontal, PlumeMetrics.space4)
        .padding(.vertical, 6)
        .background(palette.accentAiSoft.opacity(0.35))
    }

    private var controlToolbar: some View {
        HStack(spacing: PlumeMetrics.space3) {
            Picker("", selection: $activeTab) {
                ForEach(SpotlightAiStudioTab.allCases) { tab in
                    Text(tab.title(localeCode: localeCode)).tag(tab)
                }
            }
            .pickerStyle(.segmented)
            .frame(width: 270)

            Picker(sb("spotlight_ai.studio.language_pack"), selection: $selectedPack) {
                ForEach(SpotlightBilingualLanguagePack.allCases) { pack in
                    Text(pack.displayName(localeCode: localeCode)).tag(pack)
                }
            }
            .labelsHidden()
            .frame(width: 205)
            .onChange(of: selectedPack) { _, newPack in
                spotlight.setBilingualLanguagePack(newPack)
            }

            Spacer(minLength: PlumeMetrics.space2)

            if !draftEntries.isEmpty {
                Button(sb("spotlight_ai.action.clear")) {
                    clearAllEnrichments()
                }
                .buttonStyle(SettingsActionButtonStyle(variant: .destructive, compact: true))
                .disabled(isEnriching || isApplying)
            }

            Button {
                runEnrichment()
            } label: {
                HStack(spacing: 5) {
                    if isEnriching {
                        ProgressView().controlSize(.mini)
                        Text(sb("spotlight_ai.action.running_ai"))
                    } else {
                        Image(systemName: "sparkles")
                            .font(.system(size: 10.5, weight: .semibold))
                        Text(sb(draftEntries.isEmpty ? "spotlight_ai.action.run_ai" : "spotlight_ai.action.rerun_ai"))
                    }
                }
            }
            .buttonStyle(SettingsActionButtonStyle(variant: .secondary, compact: true))
            .disabled(isEnriching || isApplying || store.messages.isEmpty)

            Button {
                applyToSpotlight()
            } label: {
                HStack(spacing: 5) {
                    if isApplying {
                        ProgressView().controlSize(.mini)
                        Text(sb("spotlight_ai.action.applying"))
                    } else {
                        Image(systemName: "checkmark.circle.fill")
                            .font(.system(size: 10.5, weight: .semibold))
                        Text(sb("spotlight_ai.action.apply"))
                    }
                }
            }
            .buttonStyle(SettingsActionButtonStyle(variant: .primary, compact: true))
            .disabled(draftEntries.isEmpty || isEnriching || isApplying)
        }
        .padding(.horizontal, PlumeMetrics.space4)
        .padding(.vertical, PlumeMetrics.space2 + 2)
        .background(palette.canvasList.opacity(0.65))
    }

    private func statusBannerStrip(message: String, isError: Bool) -> some View {
        HStack(spacing: 8) {
            Image(systemName: isError ? "exclamationmark.triangle.fill" : "checkmark.circle.fill")
                .font(.system(size: 11.5))
                .foregroundStyle(isError ? palette.accentWarning : palette.accentSuccess)
            Text(message)
                .plumeFont(PlumeTypography.caption)
                .foregroundStyle(isError ? palette.accentWarning : palette.inkPrimary)
                .lineLimit(2)
            Spacer()
            Button {
                statusBanner = nil
            } label: {
                Image(systemName: "xmark")
                    .font(.system(size: 10, weight: .semibold))
                    .foregroundStyle(palette.inkTertiary)
            }
            .buttonStyle(.plain)
        }
        .padding(.horizontal, PlumeMetrics.space4)
        .padding(.vertical, 6)
        .background(isError ? palette.accentWarningSoft.opacity(0.45) : palette.accentSuccessSoft.opacity(0.45))
    }

    // MARK: - Tab 1: Bilingual Index Entries

    private var entriesWorkspace: some View {
        VStack(spacing: 0) {
            entriesFilterBar
            Divider().overlay(palette.borderSubtle)

            if draftEntries.isEmpty {
                emptyEntriesState
            } else if filteredEntries.isEmpty {
                VStack(spacing: 8) {
                    Image(systemName: "line.3.horizontal.decrease.circle")
                        .font(.system(size: 24))
                        .foregroundStyle(palette.inkTertiary)
                    Text(sb("spotlight_ai.entries.no_matches"))
                        .plumeFont(PlumeTypography.callout)
                        .foregroundStyle(palette.inkSecondary)
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            } else {
                ScrollView {
                    LazyVStack(spacing: PlumeMetrics.space2 + 2) {
                        ForEach(filteredEntries) { entry in
                            enrichmentEntryCard(entry)
                        }
                    }
                    .padding(PlumeMetrics.space4)
                }
            }
        }
    }

    private var entriesFilterBar: some View {
        let aiCount = draftEntries.filter { $0.source == .ai }.count
        let localCount = draftEntries.count - aiCount

        return HStack(spacing: PlumeMetrics.space3) {
            HStack(spacing: 6) {
                Image(systemName: "magnifyingglass")
                    .font(.system(size: 11.5))
                    .foregroundStyle(palette.inkTertiary)
                TextField(sb("spotlight_ai.entries.filter_placeholder"), text: $entryFilterText)
                    .textFieldStyle(.plain)
                    .font(.system(size: 12))
                if !entryFilterText.isEmpty {
                    Button {
                        entryFilterText = ""
                    } label: {
                        Image(systemName: "xmark.circle.fill")
                            .font(.system(size: 11.5))
                            .foregroundStyle(palette.inkTertiary)
                    }
                    .buttonStyle(.plain)
                }
            }
            .padding(.horizontal, 9)
            .padding(.vertical, 5)
            .background(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm).fill(palette.surfaceCard))
            .overlay(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm).strokeBorder(palette.borderSubtle, lineWidth: 1))
            .frame(maxWidth: 320)

            Picker("", selection: $sourceFilter) {
                ForEach(SpotlightAiEntrySourceFilter.allCases) { filter in
                    Text(filter.title(localeCode: localeCode)).tag(filter)
                }
            }
            .pickerStyle(.segmented)
            .frame(width: 170)

            Spacer(minLength: PlumeMetrics.space2)

            if !draftEntries.isEmpty {
                Text(sbf("spotlight_ai.entries.summary_stats", Int64(draftEntries.count), Int64(aiCount), Int64(localCount)))
                    .plumeFont(PlumeTypography.caption)
                    .foregroundStyle(palette.inkTertiary)
                    .monospacedDigit()
            }
        }
        .padding(.horizontal, PlumeMetrics.space4)
        .padding(.vertical, PlumeMetrics.space2)
    }

    private var emptyEntriesState: some View {
        VStack(spacing: 12) {
            Image(systemName: "sparkles.rectangle.stack")
                .font(.system(size: 30))
                .foregroundStyle(palette.accentAi)
            Text(sb("spotlight_ai.entries.empty_title"))
                .plumeFont(PlumeTypography.cardTitle)
                .foregroundStyle(palette.inkPrimary)
            Text(sb("spotlight_ai.entries.empty_subtitle"))
                .plumeFont(PlumeTypography.callout)
                .foregroundStyle(palette.inkSecondary)
                .multilineTextAlignment(.center)
                .frame(maxWidth: 440)
            Button(sb("spotlight_ai.action.preview_fallback")) {
                generateLocalPreview()
            }
            .buttonStyle(SettingsActionButtonStyle(variant: .secondary, compact: false))
            .disabled(store.messages.isEmpty)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .padding(PlumeMetrics.space6)
    }

    private func enrichmentEntryCard(_ entry: SpotlightBilingualEnrichmentEntry) -> some View {
        let msg = messagesById[entry.messageId]
        let subject = msg?.subject ?? entry.bilingualTitle
        let sender = msg.map { $0.from.displayLabel } ?? entry.messageId
        let hasIds = msg.map {
            !SpotlightAiBilingualEngine.extractNumericTokens(from: $0, privacySubjectAndSenderOnly: privacyOnly).isEmpty
        } ?? false

        return PlumeGlassCard(
            cornerRadius: PlumeMetrics.radiusMd,
            elevation: .card,
            accentBarColor: entry.source == .ai ? palette.accentAi : palette.accentPrimary
        ) {
            VStack(alignment: .leading, spacing: 8) {
                HStack(alignment: .center, spacing: 6) {
                    Text(subject)
                        .plumeFont(PlumeTypography.rowSubjectUnread)
                        .foregroundStyle(palette.inkPrimary)
                        .lineLimit(1)

                    Spacer(minLength: 6)

                    Text(entry.detectedLanguage.uppercased())
                        .plumeFont(PlumeTypography.keycap)
                        .foregroundStyle(palette.inkSecondary)
                        .padding(.horizontal, 6)
                        .padding(.vertical, 2)
                        .background(Capsule(style: .continuous).fill(palette.surfaceSubtle))

                    Text(entry.semanticCategory)
                        .plumeFont(PlumeTypography.caption)
                        .foregroundStyle(palette.inkSecondary)
                        .padding(.horizontal, 6)
                        .padding(.vertical, 2)
                        .background(Capsule(style: .continuous).fill(palette.surfaceSubtle))

                    if hasIds {
                        HStack(spacing: 3) {
                            Image(systemName: "number")
                                .font(.system(size: 9, weight: .bold))
                            Text(sb("spotlight_ai.entries.id_preserved"))
                                .plumeFont(PlumeTypography.caption)
                        }
                        .foregroundStyle(palette.accentSuccess)
                        .padding(.horizontal, 6)
                        .padding(.vertical, 2)
                        .background(Capsule(style: .continuous).fill(palette.accentSuccessSoft))
                    }

                    if privacyOnly || entry.privacySubjectOnly {
                        HStack(spacing: 3) {
                            Image(systemName: "lock.shield.fill")
                                .font(.system(size: 9))
                            Text(sb("spotlight_ai.entries.privacy_shield"))
                                .plumeFont(PlumeTypography.caption)
                        }
                        .foregroundStyle(palette.accentPrimary)
                        .padding(.horizontal, 6)
                        .padding(.vertical, 2)
                        .background(Capsule(style: .continuous).fill(palette.accentPrimarySoft))
                    }

                    Text(sb(entry.source == .ai ? "spotlight_ai.entries.source_ai" : "spotlight_ai.entries.source_local"))
                        .plumeFont(PlumeTypography.badgeCount)
                        .foregroundStyle(entry.source == .ai ? palette.accentAi : palette.inkSecondary)
                        .padding(.horizontal, 7)
                        .padding(.vertical, 2)
                        .background(
                            Capsule(style: .continuous)
                                .fill(entry.source == .ai ? palette.accentAiSoft : palette.surfaceSubtle)
                        )
                }

                Text(sender)
                    .plumeFont(PlumeTypography.caption)
                    .foregroundStyle(palette.inkTertiary)
                    .lineLimit(1)

                HStack(spacing: 6) {
                    Text(sb("spotlight_ai.entries.bilingual_title_label"))
                        .plumeFont(PlumeTypography.caption)
                        .foregroundStyle(palette.inkTertiary)
                    Text(entry.bilingualTitle)
                        .plumeFont(PlumeTypography.callout)
                        .foregroundStyle(palette.inkPrimary)
                        .lineLimit(2)
                }

                VStack(alignment: .leading, spacing: 5) {
                    Text(sb("spotlight_ai.entries.keywords_label"))
                        .plumeFont(PlumeTypography.caption)
                        .foregroundStyle(palette.inkTertiary)

                    PlumeFlowLayout(horizontalSpacing: 6, verticalSpacing: 6) {
                        ForEach(entry.crossLanguageKeywords, id: \.self) { kw in
                            HStack(spacing: 4) {
                                Text(kw)
                                    .plumeFont(PlumeTypography.caption)
                                    .foregroundStyle(palette.inkPrimary)
                                Button {
                                    removeKeyword(kw, from: entry.messageId)
                                } label: {
                                    Image(systemName: "xmark")
                                        .font(.system(size: 8.5, weight: .bold))
                                        .foregroundStyle(palette.inkTertiary)
                                }
                                .buttonStyle(.plain)
                            }
                            .padding(.horizontal, 8)
                            .padding(.vertical, 3.5)
                            .background(Capsule(style: .continuous).fill(palette.surfaceSubtle))
                            .overlay(Capsule(style: .continuous).strokeBorder(palette.borderSubtle, lineWidth: 1))
                        }

                        HStack(spacing: 4) {
                            TextField(
                                sb("spotlight_ai.entries.add_keyword_placeholder"),
                                text: keywordDraftBinding(for: entry.messageId)
                            )
                            .textFieldStyle(.plain)
                            .font(.system(size: 11))
                            .frame(width: 92)
                            .onSubmit {
                                appendKeyword(for: entry.messageId)
                            }

                            Button(sb("spotlight_ai.entries.add_keyword_btn")) {
                                appendKeyword(for: entry.messageId)
                            }
                            .buttonStyle(.plain)
                            .plumeFont(PlumeTypography.caption)
                            .fontWeight(.semibold)
                            .foregroundStyle(palette.accentPrimary)
                        }
                        .padding(.horizontal, 8)
                        .padding(.vertical, 3)
                        .background(Capsule(style: .continuous).fill(palette.surfaceCard))
                        .overlay(Capsule(style: .continuous).strokeBorder(palette.borderSubtle, lineWidth: 1))
                    }
                }

                if privacyOnly || entry.privacySubjectOnly {
                    HStack(spacing: 5) {
                        Image(systemName: "lock.fill")
                            .font(.system(size: 9.5))
                        Text(sb("spotlight_ai.entries.snippet_redacted"))
                            .plumeFont(PlumeTypography.caption)
                    }
                    .foregroundStyle(palette.inkTertiary)
                } else if let biSnippet = entry.bilingualSnippet, !biSnippet.isEmpty {
                    Text(biSnippet)
                        .plumeFont(PlumeTypography.caption)
                        .foregroundStyle(palette.inkSecondary)
                        .lineLimit(2)
                }
            }
        }
    }

    // MARK: - Actions & Curation

    private func loadInitialDrafts() {
        selectedPack = spotlight.bilingualLanguagePack
        let existing = spotlight.bilingualEnrichmentsById
        if !existing.isEmpty {
            let orderedFromMessages = store.messages.compactMap { existing[$0.id] }
            let remaining = existing.values.filter { entry in
                !store.messages.contains(where: { $0.id == entry.messageId })
            }.sorted { $0.enrichedAt > $1.enrichedAt }
            draftEntries = orderedFromMessages + remaining
        } else if isDemoActive && !store.messages.isEmpty {
            draftEntries = SpotlightAiBilingualEngine.buildDeterministicFallback(
                messages: store.messages,
                languagePack: selectedPack,
                privacySubjectAndSenderOnly: privacyOnly,
                localeCode: localeCode
            )
        }
    }

    private func generateLocalPreview() {
        guard !store.messages.isEmpty else {
            statusBanner = (sb("spotlight_ai.toast.no_messages"), true)
            return
        }
        draftEntries = SpotlightAiBilingualEngine.buildDeterministicFallback(
            messages: store.messages,
            languagePack: selectedPack,
            privacySubjectAndSenderOnly: privacyOnly,
            localeCode: localeCode
        )
        let localCount = Int64(draftEntries.count)
        statusBanner = (sbf("spotlight_ai.toast.ai_done", localCount, Int64(0), localCount), false)
    }

    private func runEnrichment() {
        let messages = store.messages
        guard !messages.isEmpty else {
            statusBanner = (sb("spotlight_ai.toast.no_messages"), true)
            return
        }

        enrichTask?.cancel()
        isEnriching = true
        statusBanner = nil

        let pack = selectedPack
        let isPrivacy = privacyOnly
        let currentLocale = localeCode
        let aiEnabled = store.settings.ai.enabled

        enrichTask = Task {
            if !aiEnabled {
                let fallback = SpotlightAiBilingualEngine.buildDeterministicFallback(
                    messages: messages,
                    languagePack: pack,
                    privacySubjectAndSenderOnly: isPrivacy,
                    localeCode: currentLocale
                )
                guard !Task.isCancelled else { return }
                await MainActor.run {
                    draftEntries = fallback
                    isEnriching = false
                    let count = Int64(fallback.count)
                    statusBanner = (sbf("spotlight_ai.toast.ai_done", count, Int64(0), count), false)
                }
                return
            }

            TranslationGlossaryStore.shared.configureForDemoIfNeeded(isDemo: isDemoActive, localeCode: currentLocale)
            let glossaryParams = TranslationGlossaryStore.shared.rpcGlossaryParams
            let (system, prompt) = SpotlightAiBilingualEngine.buildBatchPrompt(
                messages: messages,
                languagePack: pack,
                privacySubjectAndSenderOnly: isPrivacy,
                localeCode: currentLocale
            )

            do {
                let res = try await store.client.aiCompleteText(
                    system: system,
                    prompt: prompt,
                    scenario: "translation",
                    outputLanguage: pack.outputLanguageHint,
                    responseFormat: "json",
                    glossary: glossaryParams
                )
                guard !Task.isCancelled else { return }
                let parsed = SpotlightAiBilingualEngine.parseBatchResponse(
                    rawText: res.text,
                    messages: messages,
                    languagePack: pack,
                    privacySubjectAndSenderOnly: isPrivacy,
                    localeCode: currentLocale
                )
                let aiCount = Int64(parsed.filter { $0.source == .ai }.count)
                let localCount = Int64(parsed.count) - aiCount
                await MainActor.run {
                    draftEntries = parsed
                    isEnriching = false
                    statusBanner = (sbf("spotlight_ai.toast.ai_done", Int64(parsed.count), aiCount, localCount), false)
                }
            } catch {
                guard !Task.isCancelled else { return }
                let fallback = SpotlightAiBilingualEngine.buildDeterministicFallback(
                    messages: messages,
                    languagePack: pack,
                    privacySubjectAndSenderOnly: isPrivacy,
                    localeCode: currentLocale
                )
                await MainActor.run {
                    draftEntries = fallback
                    isEnriching = false
                    statusBanner = (
                        sbf("spotlight_ai.toast.fallback_used", error.localizedDescription, Int64(fallback.count)),
                        true
                    )
                }
            }
        }
    }

    private func applyToSpotlight() {
        guard !draftEntries.isEmpty else { return }
        isApplying = true
        let entriesToApply = draftEntries
        Task {
            spotlight.setBilingualLanguagePack(selectedPack)
            await spotlight.applyBilingualEnrichments(
                entriesToApply,
                messages: store.messages,
                localeCode: localeCode
            )
            await MainActor.run {
                isApplying = false
                if let err = spotlight.lastError, !err.isEmpty {
                    statusBanner = (err, true)
                } else {
                    statusBanner = (sbf("spotlight_ai.toast.applied", Int64(entriesToApply.count)), false)
                }
            }
        }
    }

    private func clearAllEnrichments() {
        draftEntries = []
        Task {
            await spotlight.clearBilingualEnrichments(messages: store.messages, localeCode: localeCode)
            await MainActor.run {
                statusBanner = (sb("spotlight_ai.toast.cleared"), false)
            }
        }
    }

    private func removeKeyword(_ keyword: String, from messageId: String) {
        guard let idx = draftEntries.firstIndex(where: { $0.messageId == messageId }) else { return }
        draftEntries[idx].crossLanguageKeywords.removeAll { $0 == keyword }
    }

    private func keywordDraftBinding(for messageId: String) -> Binding<String> {
        Binding(
            get: { newKeywordInputs[messageId] ?? "" },
            set: { newKeywordInputs[messageId] = $0 }
        )
    }

    private func appendKeyword(for messageId: String) {
        let raw = (newKeywordInputs[messageId] ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
        guard !raw.isEmpty,
              let idx = draftEntries.firstIndex(where: { $0.messageId == messageId }) else {
            return
        }
        let exists = draftEntries[idx].crossLanguageKeywords.contains {
            $0.caseInsensitiveCompare(raw) == .orderedSame
        }
        if !exists {
            draftEntries[idx].crossLanguageKeywords.append(raw)
        }
        newKeywordInputs[messageId] = ""
    }
}
