import AppKit
import PlumeAppCore
import PlumeClient
import PlumeModels
import PlumeReaderKit
import SwiftUI

/// Modal Plume Atelier Studio for decoding domain acronyms, regulatory codes, and industry
/// jargon in context, locking rules into TranslationGlossaryStore, and drafting clarification replies.
@MainActor
package struct BilingualJargonDecoderStudioSheetView: View {
    @Bindable package var store: AppStore
    package let detail: MessageDetail
    package let onOpenCompose: () -> Void

    @Environment(\.dismiss) private var dismiss
    @Environment(\.openSettings) private var openSettings
    @Environment(\.plumePalette) private var palette
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    @State private var outputLanguage: TranslationTargetLanguage
    @State private var report: BilingualJargonReport? = nil
    @State private var selectedDomain: JargonDomainCategory = .all
    @State private var searchQuery: String = ""
    @State private var selectedClarifyIds: Set<String> = []
    @State private var isRunningAi: Bool = false
    @State private var hasRunLiveAi: Bool = false
    @State private var warningMessage: String? = nil
    @State private var aiTask: Task<Void, Never>? = nil
    @State private var feedbackMessage: String? = nil
    @State private var feedbackResetTask: Task<Void, Never>? = nil
    @State private var lastBootstrappedMessageId: String? = nil

    private var cache: BilingualJargonDecoderCache { .shared }
    private var glossaryStore: TranslationGlossaryStore { .shared }

    package init(
        store: AppStore,
        detail: MessageDetail,
        onOpenCompose: @escaping () -> Void
    ) {
        self.store = store
        self.detail = detail
        self.onOpenCompose = onOpenCompose
        _outputLanguage = State(initialValue: TranslationTargetLanguage.from(code: store.effectiveLocaleCode))
    }

    private var uiLocaleCode: String { store.effectiveLocaleCode }
    private var outputLocaleCode: String { outputLanguage.rawValue }
    private var isAiEnabled: Bool { store.settings.ai.enabled }
    private var isDemoActive: Bool {
        store.isDemoMode || store.launchDemoMode || CommandLine.arguments.contains("--demo")
    }

    private func l(_ key: String) -> String {
        BilingualJargonDecoderL10n.string(key, localeCode: uiLocaleCode)
    }

    private func lf(_ key: String, _ args: CVarArg...) -> String {
        let template = BilingualJargonDecoderL10n.string(key, localeCode: uiLocaleCode)
        return String(format: template, locale: Locale(identifier: uiLocaleCode), arguments: args)
    }

    private var filteredEntries: [DecodedJargonEntry] {
        guard let report else { return [] }
        let trimmedQuery = searchQuery.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        return report.entries.filter { entry in
            let matchesDomain = selectedDomain == .all || entry.domain == selectedDomain
            guard matchesDomain else { return false }
            guard !trimmedQuery.isEmpty else { return true }
            return entry.term.lowercased().contains(trimmedQuery)
                || entry.expansion.lowercased().contains(trimmedQuery)
                || entry.nativeExplanation.lowercased().contains(trimmedQuery)
                || entry.contextualImplication.lowercased().contains(trimmedQuery)
        }
    }

    private func isLocked(_ entry: DecodedJargonEntry) -> Bool {
        let trimmed = entry.term.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return false }
        return glossaryStore.entries.contains {
            $0.isEnabled &&
                $0.source.trimmingCharacters(in: .whitespacesAndNewlines)
                    .caseInsensitiveCompare(trimmed) == .orderedSame
        }
    }

    private var lockedCountInReport: Int {
        guard let report else { return 0 }
        return report.entries.filter { isLocked($0) }.count
    }

    private var selectedClarifyEntries: [DecodedJargonEntry] {
        guard let report else { return [] }
        return report.entries.filter { selectedClarifyIds.contains($0.id) }
    }

    package var body: some View {
        VStack(spacing: 0) {
            headerBar
            Divider().overlay(palette.borderSubtle)

            if isDemoActive && !isAiEnabled {
                bannerStrip(icon: "sparkles", tint: palette.accentAi, background: palette.accentAiSoft.opacity(0.65), text: l("jargon.demo.banner"))
            } else if !isAiEnabled && !isDemoActive {
                aiDisabledBanner
            }

            if let warningMessage {
                bannerStrip(icon: "exclamationmark.triangle.fill", tint: palette.accentWarning, background: palette.accentWarningSoft, text: warningMessage)
            }

            if let report {
                kpiStrip(report)
                Divider().overlay(palette.borderSubtle)
                filterAndSearchBar(report)
                Divider().overlay(palette.borderSubtle)
            }

            mainContent
                .frame(maxWidth: .infinity, maxHeight: .infinity)

            if !selectedClarifyEntries.isEmpty {
                Divider().overlay(palette.borderSubtle)
                JargonClarificationTrayView(
                    selectedEntries: selectedClarifyEntries,
                    localeCode: uiLocaleCode,
                    onClear: {
                        PlumeMotion.perform(PlumeMotion.snappy, reduceMotion: reduceMotion) {
                            selectedClarifyIds.removeAll()
                        }
                    },
                    onDraftReply: draftClarificationReply
                )
            }

            Divider().overlay(palette.borderSubtle)
            footerBar
        }
        .frame(width: 780, height: 600)
        .background(palette.canvasDetail)
        .onAppear {
            glossaryStore.configureForDemoIfNeeded(isDemo: isDemoActive, localeCode: uiLocaleCode)
            if lastBootstrappedMessageId != detail.summary.id {
                lastBootstrappedMessageId = detail.summary.id
                bootstrapReport()
            }
        }
        .onDisappear {
            aiTask?.cancel()
            aiTask = nil
            feedbackResetTask?.cancel()
            feedbackResetTask = nil
        }
    }

    // MARK: - Header & Banners

    private var headerBar: some View {
        HStack(spacing: PlumeMetrics.space3) {
            ZStack {
                PlumeMetrics.roundedShape(PlumeMetrics.radiusSm + 1)
                    .fill(palette.accentAiSoft)
                PlumeMetrics.roundedShape(PlumeMetrics.radiusSm + 1)
                    .strokeBorder(palette.accentAi.opacity(0.32), lineWidth: 1)
                Image(systemName: "character.book.closed")
                    .font(.system(size: 13.5, weight: .semibold))
                    .foregroundStyle(palette.accentAi)
            }
            .frame(width: 32, height: 32)

            VStack(alignment: .leading, spacing: 2) {
                HStack(spacing: 7) {
                    Text(l("jargon.sheet.title"))
                        .plumeFont(PlumeTypography.cardTitle)
                        .foregroundStyle(palette.inkPrimary)
                    if let report {
                        modeBadge(for: report)
                        pillTag(text: lf("jargon.meta.source_lang", report.detectedSourceLanguage), foreground: palette.inkSecondary, background: palette.surfaceSubtle)
                        pillTag(text: lf("jargon.meta.glossary_locked", Int64(lockedCountInReport)), foreground: palette.accentSuccess, background: palette.accentSuccessSoft)
                    }
                }
                Text(l("jargon.sheet.subtitle"))
                    .plumeFont(PlumeTypography.caption)
                    .foregroundStyle(palette.inkSecondary)
                    .lineLimit(1)
            }

            Spacer(minLength: PlumeMetrics.space2)
            outputLanguageMenu

            PlumeSubtlePillButton(
                title: l(
                    isRunningAi
                        ? "jargon.action.running_ai"
                        : ((report?.isAiEnriched == true && !isDemoActive) ? "jargon.action.refresh_ai" : "jargon.action.run_ai")
                ),
                systemImage: "sparkles",
                prominentTint: palette.accentAi,
                horizontalPadding: 10,
                isLoading: isRunningAi
            ) {
                runAiDecode(forceRefresh: true)
            }

            PlumeIconButton(
                systemImage: "xmark",
                size: 26,
                iconSize: 11,
                helpText: l("jargon.sheet.close"),
                accessibilityLabelText: l("jargon.sheet.close")
            ) {
                dismiss()
            }
        }
        .padding(.horizontal, PlumeMetrics.space5)
        .padding(.vertical, PlumeMetrics.space3)
        .background(palette.surfaceCard)
    }

    private func modeBadge(for report: BilingualJargonReport) -> some View {
        let (key, fg, bg): (String, Color, Color) = if isDemoActive && !hasRunLiveAi {
            ("jargon.badge.demo", palette.accentPrimary, palette.accentPrimarySoft)
        } else if report.isAiEnriched {
            ("jargon.badge.ai", palette.accentAi, palette.accentAiSoft)
        } else {
            ("jargon.badge.local", palette.accentOtp, palette.accentOtpSoft)
        }
        return pillTag(text: l(key), foreground: fg, background: bg)
    }

    private func pillTag(text: String, foreground: Color, background: Color) -> some View {
        Text(text)
            .plumeFont(PlumeTypography.timestamp)
            .fontWeight(.semibold)
            .foregroundStyle(foreground)
            .padding(.horizontal, 7.5)
            .padding(.vertical, 2)
            .background(Capsule().fill(background))
            .lineLimit(1)
    }

    private var outputLanguageMenu: some View {
        let supported: [TranslationTargetLanguage] = [.zhHans, .en, .ja, .de, .fr, .ko, .es]
        return Menu {
            ForEach(supported) { lang in
                Button {
                    outputLanguage = lang
                    bootstrapReport()
                } label: {
                    HStack {
                        Text(lang.nativeName)
                        if lang == outputLanguage {
                            Image(systemName: "checkmark")
                        }
                    }
                }
            }
        } label: {
            HStack(spacing: 5) {
                Image(systemName: "globe")
                    .font(.system(size: 11, weight: .semibold))
                Text("\(l("jargon.lang.output")): \(outputLanguage.nativeName)")
                    .plumeFont(PlumeTypography.caption)
                    .fontWeight(.medium)
                Image(systemName: "chevron.down")
                    .font(.system(size: 9, weight: .semibold))
            }
            .foregroundStyle(palette.inkPrimary)
            .padding(.horizontal, 9)
            .padding(.vertical, 5)
            .background(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm).fill(palette.surfaceSubtle))
            .overlay(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm).strokeBorder(palette.borderSubtle, lineWidth: 1))
        }
        .menuStyle(.borderlessButton)
        .fixedSize()
    }

    private var aiDisabledBanner: some View {
        HStack(spacing: 10) {
            Image(systemName: "sparkles")
                .font(.system(size: 12, weight: .semibold))
                .foregroundStyle(palette.accentAi)
            Text(l("jargon.ai_disabled.banner"))
                .plumeFont(PlumeTypography.caption)
                .foregroundStyle(palette.inkSecondary)
                .lineLimit(2)
            Spacer()
            PlumeSubtlePillButton(
                title: l("jargon.ai_disabled.settings"),
                prominentTint: palette.accentPrimary,
                horizontalPadding: 9
            ) {
                store.selectedSettingsTab = .ai
                dismiss()
                openSettings()
            }
        }
        .padding(.horizontal, PlumeMetrics.space5)
        .padding(.vertical, 8)
        .background(palette.accentAiSoft.opacity(0.65))
    }

    private func bannerStrip(icon: String, tint: Color, background: Color, text: String) -> some View {
        HStack(spacing: 8) {
            Image(systemName: icon)
                .font(.system(size: 12, weight: .semibold))
                .foregroundStyle(tint)
            Text(text)
                .plumeFont(PlumeTypography.caption)
                .foregroundStyle(palette.inkSecondary)
                .lineLimit(2)
            Spacer()
        }
        .padding(.horizontal, PlumeMetrics.space5)
        .padding(.vertical, 7)
        .background(background)
    }

    // MARK: - KPI & Filter Bars

    private func kpiStrip(_ report: BilingualJargonReport) -> some View {
        HStack(spacing: PlumeMetrics.space3) {
            kpiCard(label: l("jargon.kpi.total_terms"), value: "\(report.entries.count)", tint: palette.accentPrimary)
            kpiCard(label: l("jargon.kpi.ambiguous_alerts"), value: "\(report.ambiguousCount)", tint: report.ambiguousCount > 0 ? palette.accentWarning : palette.inkSecondary)
            kpiCard(label: l("jargon.kpi.locked_glossary"), value: "\(lockedCountInReport)/\(report.entries.count)", tint: palette.accentSuccess)
            Spacer()
            PlumeSubtlePillButton(
                title: l("jargon.action.lock_all"),
                systemImage: "lock.shield",
                prominentTint: lockedCountInReport < report.entries.count ? palette.accentPrimary : nil,
                horizontalPadding: 10,
                isDisabled: report.entries.isEmpty
            ) { lockAllUnlocked(in: report) }
            PlumeSubtlePillButton(
                title: l("jargon.action.copy_cheat_sheet"),
                systemImage: "tablecells",
                horizontalPadding: 10,
                isDisabled: report.entries.isEmpty
            ) { copyCheatSheet(report) }
        }
        .padding(.horizontal, PlumeMetrics.space5)
        .padding(.vertical, PlumeMetrics.space2 + 2)
        .background(palette.surfaceCard.opacity(0.65))
    }

    private func kpiCard(label: String, value: String, tint: Color) -> some View {
        VStack(alignment: .leading, spacing: 1) {
            Text(label)
                .plumeFont(PlumeTypography.sectionHeader)
                .foregroundStyle(palette.inkTertiary)
            Text(value)
                .font(.system(size: 14, weight: .bold, design: .rounded).monospacedDigit())
                .foregroundStyle(tint)
        }
        .padding(.horizontal, 10)
        .padding(.vertical, 5)
        .background(
            PlumeMetrics.roundedShape(PlumeMetrics.radiusSm)
                .fill(palette.surfaceSubtle.opacity(0.75))
        )
    }

    private func filterAndSearchBar(_ report: BilingualJargonReport) -> some View {
        HStack(spacing: PlumeMetrics.space2) {
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 6) {
                    ForEach(JargonDomainCategory.filterCases) { category in
                        let count = category == .all
                            ? report.entries.count
                            : report.entries.filter { $0.domain == category }.count
                        let isSelected = selectedDomain == category
                        Button {
                            PlumeMotion.perform(PlumeMotion.hover, reduceMotion: reduceMotion) {
                                selectedDomain = category
                            }
                        } label: {
                            HStack(spacing: 4.5) {
                                Image(systemName: category.sfSymbol)
                                    .font(.system(size: 10, weight: .semibold))
                                Text(category.localizedTitle(localeCode: uiLocaleCode))
                                    .plumeFont(PlumeTypography.caption)
                                    .fontWeight(isSelected ? .semibold : .medium)
                                if count > 0 || category == .all {
                                    Text("\(count)")
                                        .plumeFont(PlumeTypography.badgeCount)
                                        .foregroundStyle(isSelected ? palette.accentAi : palette.inkTertiary)
                                }
                            }
                            .foregroundStyle(isSelected ? palette.accentAi : palette.inkSecondary)
                            .padding(.horizontal, 9)
                            .padding(.vertical, 4.5)
                            .background(
                                Capsule().fill(isSelected ? palette.accentAiSoft : palette.surfaceSubtle)
                            )
                            .overlay(
                                Capsule().strokeBorder(
                                    isSelected ? palette.accentAi.opacity(0.45) : palette.borderSubtle,
                                    lineWidth: 1
                                )
                            )
                        }
                        .buttonStyle(PlumePressButtonStyle())
                    }
                }
            }

            HStack(spacing: 6) {
                Image(systemName: "magnifyingglass")
                    .font(.system(size: 11))
                    .foregroundStyle(palette.inkTertiary)
                TextField(l("jargon.search.placeholder"), text: $searchQuery)
                    .textFieldStyle(.plain)
                    .plumeFont(PlumeTypography.caption)
                    .frame(width: 170)
                if !searchQuery.isEmpty {
                    Button {
                        searchQuery = ""
                    } label: {
                        Image(systemName: "xmark.circle.fill")
                            .font(.system(size: 11))
                            .foregroundStyle(palette.inkTertiary)
                    }
                    .buttonStyle(.plain)
                }
            }
            .padding(.horizontal, 8)
            .padding(.vertical, 4.5)
            .background(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm).fill(palette.surfaceSubtle))
            .overlay(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm).strokeBorder(palette.borderSubtle, lineWidth: 1))
        }
        .padding(.horizontal, PlumeMetrics.space5)
        .padding(.vertical, PlumeMetrics.space2)
        .background(palette.surfaceCard.opacity(0.45))
    }

    // MARK: - Main Content

    @ViewBuilder
    private var mainContent: some View {
        if isRunningAi && report == nil {
            VStack(spacing: PlumeMetrics.space3) {
                ProgressView().controlSize(.regular)
                Text(l("jargon.loading.title"))
                    .plumeFont(PlumeTypography.cardTitle)
                    .foregroundStyle(palette.inkPrimary)
                Text(l("jargon.loading.subtitle"))
                    .plumeFont(PlumeTypography.caption)
                    .foregroundStyle(palette.inkSecondary)
                    .multilineTextAlignment(.center)
                    .frame(maxWidth: 420)
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        } else if let report {
            if report.entries.isEmpty {
                emptyStateView(icon: "character.book.closed", title: l("jargon.empty.title"), subtitle: l("jargon.empty.subtitle"))
            } else if filteredEntries.isEmpty {
                emptyStateView(icon: "magnifyingglass", title: l("jargon.empty_filter.title"), subtitle: l("jargon.empty_filter.subtitle"))
            } else {
                ScrollView {
                    VStack(alignment: .leading, spacing: PlumeMetrics.space3) {
                        if !report.summaryNote.isEmpty {
                            Text(report.summaryNote)
                                .plumeFont(PlumeTypography.callout)
                                .foregroundStyle(palette.inkSecondary)
                                .padding(.horizontal, 4)
                        }
                        ForEach(filteredEntries) { entry in
                            JargonDecodedTermCardView(
                                entry: entry, localeCode: uiLocaleCode,
                                isLockedInGlossary: isLocked(entry),
                                isSelectedForClarify: selectedClarifyIds.contains(entry.id),
                                onToggleLock: { toggleGlossaryLock(for: entry) },
                                onToggleClarify: { toggleClarifySelection(for: entry) },
                                onCopyNote: { copyTermNote(entry) }
                            )
                        }
                    }
                    .padding(PlumeMetrics.space5)
                }
            }
        }
    }

    private func emptyStateView(icon: String, title: String, subtitle: String) -> some View {
        VStack(spacing: PlumeMetrics.space3) {
            Image(systemName: icon)
                .font(.system(size: 28))
                .foregroundStyle(palette.inkTertiary)
            Text(title)
                .plumeFont(PlumeTypography.cardTitle)
                .foregroundStyle(palette.inkPrimary)
            Text(subtitle)
                .plumeFont(PlumeTypography.caption)
                .foregroundStyle(palette.inkSecondary)
                .multilineTextAlignment(.center)
                .frame(maxWidth: 420)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .padding(PlumeMetrics.space5)
    }

    // MARK: - Footer

    private var footerBar: some View {
        HStack(spacing: PlumeMetrics.space3) {
            if let feedbackMessage {
                HStack(spacing: 6) {
                    Image(systemName: "checkmark.circle.fill")
                        .font(.system(size: 12))
                        .foregroundStyle(palette.accentSuccess)
                    Text(feedbackMessage)
                        .plumeFont(PlumeTypography.caption)
                        .foregroundStyle(palette.inkPrimary)
                }
            } else {
                Text(lf("jargon.footer.glossary_active", Int64(glossaryStore.enabledCount)))
                    .plumeFont(PlumeTypography.caption)
                    .foregroundStyle(palette.inkTertiary)
            }
            Spacer()
            if let report {
                let timeStr = report.generatedAt.formatted(
                    Date.FormatStyle(date: .omitted, time: .shortened, locale: Locale(identifier: uiLocaleCode))
                )
                Text(lf("jargon.footer.generated_at", timeStr))
                    .plumeFont(PlumeTypography.timestamp)
                    .foregroundStyle(palette.inkTertiary)
            }
        }
        .padding(.horizontal, PlumeMetrics.space5)
        .padding(.vertical, 9)
        .background(palette.surfaceCard)
    }

    // MARK: - Execution & Actions

    private func bootstrapReport() {
        aiTask?.cancel()
        warningMessage = nil
        selectedClarifyIds.removeAll()
        let outLocale = outputLocaleCode

        if let cached = cache.report(forMessageId: detail.summary.id, outputLocaleCode: outLocale) {
            report = cached
            isRunningAi = false
            return
        }

        if isDemoActive && !isAiEnabled {
            let demoReport = BilingualJargonDecoderEngine.buildDemoReport(
                detail: detail,
                outputLocaleCode: outLocale
            )
            cache.store(demoReport)
            report = demoReport
            isRunningAi = false
            return
        }

        let local = BilingualJargonDecoderEngine.localPreScan(
            detail: detail,
            outputLocaleCode: outLocale
        )
        report = local

        if isAiEnabled && !isDemoActive {
            runAiDecode(forceRefresh: false)
        } else if isDemoActive {
            let demoReport = BilingualJargonDecoderEngine.buildDemoReport(
                detail: detail,
                outputLocaleCode: outLocale
            )
            cache.store(demoReport)
            report = demoReport
        }
    }

    private func runAiDecode(forceRefresh: Bool) {
        aiTask?.cancel()
        warningMessage = nil

        let outLocale = outputLocaleCode
        let aiLangCode = outputLanguage.aiLanguageCode
        let demoOn = isDemoActive
        let locale = uiLocaleCode

        if !forceRefresh,
           let cached = cache.report(forMessageId: detail.summary.id, outputLocaleCode: outLocale),
           cached.isAiEnriched {
            report = cached
            isRunningAi = false
            return
        }

        let sourceText = BilingualJargonDecoderEngine.extractSourceText(from: detail)
        if sourceText.isEmpty {
            warningMessage = l("jargon.error.empty_email")
            isRunningAi = false
            return
        }

        let baseline = BilingualJargonDecoderEngine.localPreScan(
            detail: detail,
            outputLocaleCode: outLocale
        )

        if !isAiEnabled {
            let fallback = demoOn
                ? BilingualJargonDecoderEngine.buildDemoReport(detail: detail, outputLocaleCode: outLocale)
                : baseline
            cache.store(fallback)
            report = fallback
            isRunningAi = false
            return
        }

        isRunningAi = true
        glossaryStore.configureForDemoIfNeeded(isDemo: demoOn, localeCode: locale)
        let glossaryEntries = glossaryStore.enabledEntries
        let glossaryParams = glossaryStore.rpcGlossaryParams
        let client = store.client
        let targetDetail = detail

        aiTask = Task {
            do {
                let prompt = BilingualJargonDecoderEngine.buildAiPrompt(
                    detail: targetDetail,
                    localReport: baseline,
                    outputLocaleCode: outLocale,
                    glossaryEntries: glossaryEntries
                )
                let res = try await client.aiCompleteText(
                    system: prompt.system,
                    prompt: prompt.user,
                    scenario: "analysis",
                    outputLanguage: aiLangCode,
                    responseFormat: "json",
                    glossary: glossaryParams
                )
                guard !Task.isCancelled else { return }

                if let parsed = BilingualJargonDecoderEngine.parseAiResponse(
                    res.text,
                    detail: targetDetail,
                    fallback: baseline,
                    outputLocaleCode: outLocale
                ) {
                    cache.store(parsed)
                    hasRunLiveAi = true
                    report = parsed
                    isRunningAi = false
                } else {
                    applyFallback(
                        baseline: demoOn
                            ? BilingualJargonDecoderEngine.buildDemoReport(detail: targetDetail, outputLocaleCode: outLocale)
                            : baseline,
                        warning: demoOn ? nil : BilingualJargonDecoderL10n.format("jargon.error.ai_failed", localeCode: locale, "Invalid JSON")
                    )
                }
            } catch {
                guard !Task.isCancelled else { return }
                applyFallback(
                    baseline: demoOn
                        ? BilingualJargonDecoderEngine.buildDemoReport(detail: targetDetail, outputLocaleCode: outLocale)
                        : baseline,
                    warning: demoOn ? nil : BilingualJargonDecoderL10n.format("jargon.error.ai_failed", localeCode: locale, error.localizedDescription)
                )
            }
        }
    }

    private func applyFallback(baseline: BilingualJargonReport, warning: String?) {
        cache.store(baseline)
        report = baseline
        isRunningAi = false
        warningMessage = warning
    }

    private func toggleGlossaryLock(for entry: DecodedJargonEntry) {
        let trimmed = entry.term.trimmingCharacters(in: .whitespacesAndNewlines)
        if let existing = glossaryStore.entries.first(where: {
            $0.source.trimmingCharacters(in: .whitespacesAndNewlines)
                .caseInsensitiveCompare(trimmed) == .orderedSame
        }), existing.isEnabled {
            glossaryStore.toggleEntry(id: existing.id)
        } else {
            BilingualJargonDecoderEngine.lockTermToGlossary(entry)
            let msg = lf("jargon.toast.locked_one", entry.term)
            showFeedback(msg)
            store.showActionToast(msg)
        }
    }

    private func lockAllUnlocked(in report: BilingualJargonReport) {
        var added = 0
        for entry in report.entries where !isLocked(entry) {
            if BilingualJargonDecoderEngine.lockTermToGlossary(entry) {
                added += 1
            }
        }
        let msg = added > 0
            ? lf("jargon.toast.locked_all", Int64(added))
            : l("jargon.toast.already_all_locked")
        showFeedback(msg)
        store.showActionToast(msg)
    }

    private func toggleClarifySelection(for entry: DecodedJargonEntry) {
        PlumeMotion.perform(PlumeMotion.snappy, reduceMotion: reduceMotion) {
            if selectedClarifyIds.contains(entry.id) {
                selectedClarifyIds.remove(entry.id)
            } else {
                selectedClarifyIds.insert(entry.id)
            }
        }
    }

    private func copyTermNote(_ entry: DecodedJargonEntry) {
        let content = """
        \(entry.term) — \(entry.expansion)
        \(entry.nativeExplanation)
        \(entry.contextualImplication)
        """
        NSPasteboard.general.clearContents()
        NSPasteboard.general.setString(content, forType: .string)
        let msg = l("jargon.toast.copied_note")
        showFeedback(msg)
        store.showActionToast(msg)
    }

    private func copyCheatSheet(_ report: BilingualJargonReport) {
        let markdown = BilingualJargonDecoderEngine.exportMarkdownCheatSheet(
            report: report,
            detail: detail,
            localeCode: uiLocaleCode
        )
        NSPasteboard.general.clearContents()
        NSPasteboard.general.setString(markdown, forType: .string)
        let msg = l("jargon.toast.copied_cheatsheet")
        showFeedback(msg)
        store.showActionToast(msg)
    }

    private func draftClarificationReply() {
        let selected = selectedClarifyEntries
        guard !selected.isEmpty else { return }
        let body = BilingualJargonDecoderEngine.buildClarificationReplyBody(
            selectedEntries: selected,
            detail: detail,
            localeCode: uiLocaleCode
        )
        guard !body.isEmpty else { return }
        store.prepareReply(detail: detail, replyAll: false)
        store.composeState.body = ReplyTemplateRenderer.insertRendered(body, into: store.composeState.body)
        store.showActionToast(l("jargon.toast.opened_compose"))
        dismiss()
        onOpenCompose()
    }

    private func showFeedback(_ text: String) {
        feedbackResetTask?.cancel()
        PlumeMotion.perform(PlumeMotion.snappy, reduceMotion: reduceMotion) {
            feedbackMessage = text
        }
        feedbackResetTask = Task {
            try? await Task.sleep(for: .seconds(3.0))
            guard !Task.isCancelled else { return }
            PlumeMotion.perform(PlumeMotion.snappy, reduceMotion: reduceMotion) {
                feedbackMessage = nil
            }
        }
    }
}
