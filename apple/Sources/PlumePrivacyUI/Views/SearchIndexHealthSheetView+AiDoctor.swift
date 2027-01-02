import AppKit
import PlumeAppCore
import PlumeClient
import PlumeModels
import PlumePrivacyKit
import SwiftUI

extension SearchIndexHealthEntryCardView {
    var aiEntryDoctorButton: some View {
        Button {
            showAiDoctorSheet = true
        } label: {
            HStack(spacing: 4.5) {
                Image(systemName: "sparkles")
                    .font(.system(size: 10.5, weight: .semibold))
                Text(SearchIndexAiDoctorL10n.string("fts_ai.entry.doctor_button", localeCode: locale))
                    .lineLimit(1)
            }
            .foregroundStyle(palette.accentAi)
            .padding(.horizontal, 9)
            .padding(.vertical, 5)
            .background(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm).fill(palette.accentAiSoft))
            .overlay(
                PlumeMetrics.roundedShape(PlumeMetrics.radiusSm)
                    .strokeBorder(palette.accentAi.opacity(palette.isDark ? 0.36 : 0.24), lineWidth: 1)
            )
        }
        .buttonStyle(PlumePressButtonStyle())
        .disabled(report == nil && !isDemoActive)
        .help(SearchIndexAiDoctorL10n.string("fts_ai.entry.doctor_help", localeCode: locale))
    }

    var aiEntrySheetContent: some View {
        SearchIndexAiDoctorSheetView(
            store: store,
            report: report ?? .demoSample(),
            onRunMaintenance: { action in
                do {
                    let result = try await store.client.maintainSearchIndex(action: action)
                    report = result.after
                    return result.after
                } catch {
                    return isDemoActive ? (report ?? .demoSample()) : nil
                }
            }
        )
    }

    func entryRecallBadge(for report: SearchIndexHealthReport) -> some View {
        let diag = SearchIndexAiDoctorEngine.diagnoseLocally(
            report: report,
            localeCode: locale,
            isDemo: isDemoActive
        )
        let fg: Color = switch diag.overallSeverity {
        case .optimal: palette.accentAi
        case .advisory: palette.accentWarning
        case .critical: palette.accentDanger
        }
        let bg: Color = switch diag.overallSeverity {
        case .optimal: palette.accentAiSoft
        case .advisory: palette.accentWarningSoft
        case .critical: palette.accentDangerSoft
        }
        return HStack(spacing: 3) {
            Image(systemName: "sparkles")
                .font(.system(size: 9.5, weight: .semibold))
            Text(SearchIndexAiDoctorL10n.format("fts_ai.entry.recall_pill", localeCode: locale, Int64(diag.recallScore)))
        }
        .plumeFont(PlumeTypography.badgeCount)
        .foregroundStyle(fg)
        .padding(.horizontal, 7)
        .padding(.vertical, 2)
        .background(Capsule(style: .continuous).fill(bg))
    }
}

extension SearchIndexHealthSheetView {
    // MARK: - AI Recall Doctor Header & Drawer

    var aiDoctorHeaderButton: some View {
        Button {
            openAiDoctorStudio(tab: .diagnosis)
        } label: {
            HStack(spacing: 5) {
                Image(systemName: "sparkles")
                    .font(.system(size: 11, weight: .semibold))
                Text(SearchIndexAiDoctorL10n.string("fts_ai.header.button", localeCode: locale))
                    .plumeFont(PlumeTypography.caption)
                    .fontWeight(.semibold)
                    .lineLimit(1)
            }
            .foregroundStyle(palette.accentAi)
            .padding(.horizontal, 9)
            .padding(.vertical, 5)
            .background(
                PlumeMetrics.roundedShape(PlumeMetrics.radiusSm)
                    .fill(palette.accentAiSoft)
            )
            .overlay(
                PlumeMetrics.roundedShape(PlumeMetrics.radiusSm)
                    .strokeBorder(palette.accentAi.opacity(palette.isDark ? 0.36 : 0.24), lineWidth: 1)
            )
        }
        .buttonStyle(PlumePressButtonStyle())
        .disabled(report == nil)
        .fixedSize(horizontal: true, vertical: false)
        .help(SearchIndexAiDoctorL10n.string("fts_ai.header.help", localeCode: locale))
    }

    @ViewBuilder
    func aiDoctorDrawerSlot(for report: SearchIndexHealthReport) -> some View {
        SearchIndexAiDoctorDrawerView(
            diagnosis: aiDiagnosis ?? SearchIndexAiDoctorEngine.diagnoseLocally(
                report: report,
                localeCode: locale,
                isDemo: isDemoActive
            ),
            report: report,
            isLoading: isRunningAiDiagnosis,
            isAiEnabled: store.settings.ai.enabled,
            isDemoActive: isDemoActive,
            activeAction: activeAction,
            localeCode: locale,
            isExpanded: $isAiDrawerExpanded,
            onRefresh: {
                scheduleAiDiagnosis(for: report, forceRefresh: true)
            },
            onRunMaintenance: { action in
                if action == .rebuild {
                    showRebuildConfirm = true
                } else {
                    Task { await runMaintenance(action) }
                }
            },
            onOpenStudio: { tab in
                openAiDoctorStudio(tab: tab)
            }
        )
    }

    @ViewBuilder
    var aiDoctorSheetContent: some View {
        if let activeReport = report ?? (isDemoActive ? .demoSample() : nil) {
            SearchIndexAiDoctorSheetView(
                store: store,
                report: activeReport,
                initialDiagnosis: aiDiagnosis,
                initialTab: aiStudioInitialTab,
                onRunMaintenance: { action in
                    await runMaintenanceAndReturnReport(action)
                }
            )
        }
    }

    var isDemoActive: Bool {
        store.isDemoMode || store.launchDemoMode || CommandLine.arguments.contains("--demo")
    }

    func openAiDoctorStudio(tab: SearchIndexAiStudioTab) {
        aiStudioInitialTab = tab
        showAiDoctorStudio = true
    }

    func scheduleAiDiagnosis(for report: SearchIndexHealthReport, forceRefresh: Bool) {
        aiDiagnosisTask?.cancel()
        aiDiagnosisTask = Task {
            await runAiDiagnosis(for: report, forceRefresh: forceRefresh)
        }
    }

    func runAiDiagnosis(for report: SearchIndexHealthReport, forceRefresh: Bool) async {
        let localBaseline = SearchIndexAiDoctorEngine.diagnoseLocally(
            report: report,
            localeCode: locale,
            isDemo: isDemoActive
        )
        let glossary = TranslationGlossaryStore.shared.entries
        let cacheKey = SearchIndexAiDoctorEngine.diagnosisCacheKey(
            report: report,
            glossary: glossary,
            outputLocale: locale
        )

        if !forceRefresh,
           let cachedJson = try? await store.client.getTranslationCache(key: cacheKey),
           let cached = SearchIndexAiDoctorEngine.decodeDiagnosisCache(from: cachedJson),
           !(store.settings.ai.enabled && !isDemoActive && cached.isDemoFallback) {
            aiDiagnosis = cached
            return
        }

        if isDemoActive || !store.settings.ai.enabled {
            aiDiagnosis = localBaseline
            if let encoded = SearchIndexAiDoctorEngine.encodeDiagnosisCache(localBaseline) {
                try? await store.client.setTranslationCache(key: cacheKey, contentJson: encoded)
            }
            return
        }

        isRunningAiDiagnosis = true
        defer { isRunningAiDiagnosis = false }

        let prompt = SearchIndexAiDoctorEngine.buildDiagnosisPrompt(
            report: report,
            localReport: localBaseline,
            glossary: glossary,
            outputLocale: locale
        )
        let langCode = TranslationTargetLanguage.from(code: locale).aiLanguageCode
        do {
            let res = try await store.client.aiCompleteText(
                system: "FTS5 Multilingual Index Diagnosis",
                prompt: prompt,
                scenario: "analysis",
                outputLanguage: langCode,
                responseFormat: "json",
                glossary: SearchIndexAiDoctorEngine.glossaryParams(from: glossary)
            )
            guard !Task.isCancelled else { return }
            let parsed = SearchIndexAiDoctorEngine.parseDiagnosisResponse(
                res.text,
                report: report,
                localFallback: localBaseline
            )
            aiDiagnosis = parsed
            if let encoded = SearchIndexAiDoctorEngine.encodeDiagnosisCache(parsed) {
                try? await store.client.setTranslationCache(key: cacheKey, contentJson: encoded)
            }
        } catch {
            guard !Task.isCancelled else { return }
            aiDiagnosis = localBaseline
        }
    }

    func runMaintenanceAndReturnReport(_ action: SearchIndexAction) async -> SearchIndexHealthReport? {
        await runMaintenance(action)
        return report
    }

    // MARK: - Extracted Shadow Tables, Error State & Markdown Export

    func shadowTablesCard(for report: SearchIndexHealthReport) -> some View {
        SettingsSectionCard(
            title: SearchIndexHealthL10n.string("fts_health.shadow.title", localeCode: locale)
        ) {
            VStack(alignment: .leading, spacing: PlumeMetrics.space2) {
                if report.shadowTables.isEmpty {
                    Text(SearchIndexHealthL10n.string("fts_health.shadow.empty", localeCode: locale))
                        .plumeFont(PlumeTypography.callout)
                        .foregroundStyle(palette.inkTertiary)
                } else {
                    VStack(spacing: 0) {
                        ForEach(Array(report.shadowTables.enumerated()), id: \.element.id) { index, st in
                            if index > 0 {
                                SettingsRowDivider()
                            }
                            HStack(spacing: PlumeMetrics.space2) {
                                Text(st.tableName)
                                    .font(.system(size: 12, weight: .medium, design: .monospaced))
                                    .foregroundStyle(palette.inkPrimary)
                                Spacer(minLength: PlumeMetrics.space2)
                                Text(
                                    st.sizeAvailable
                                        ? PlumeByteFormatter.format(st.estimatedBytes, localeCode: locale)
                                        : "—"
                                )
                                .plumeFont(PlumeTypography.caption)
                                .foregroundStyle(palette.inkSecondary)
                                .monospacedDigit()
                            }
                            .padding(.vertical, 5)
                        }
                    }
                }

                if !report.dbstatAvailable {
                    Text(SearchIndexHealthL10n.string("fts_health.shadow.dbstat_notice", localeCode: locale))
                        .plumeFont(PlumeTypography.caption)
                        .foregroundStyle(palette.inkTertiary)
                        .padding(.top, 2)
                }
            }
        }
    }

    var errorStateView: some View {
        VStack(spacing: PlumeMetrics.space3) {
            Image(systemName: "exclamationmark.triangle.fill")
                .font(.system(size: 24))
                .foregroundStyle(palette.accentDanger)
            Text(loadError ?? SearchIndexHealthL10n.string("fts_health.entry.error", localeCode: locale))
                .plumeFont(PlumeTypography.callout)
                .foregroundStyle(palette.inkSecondary)
            Button(SearchIndexHealthL10n.string("fts_health.sheet.retry", localeCode: locale)) {
                Task { await refreshReport(runIntegrityCheck: false) }
            }
            .buttonStyle(SettingsActionButtonStyle(variant: .secondary))
        }
        .frame(maxWidth: .infinity, minHeight: 260)
    }

    func copyMarkdownReport() {
        guard let report else { return }
        let markdown = report.exportMarkdownReport(localeCode: locale)
        NSPasteboard.general.clearContents()
        NSPasteboard.general.setString(markdown, forType: .string)
        copiedReport = true
        Task {
            try? await Task.sleep(nanoseconds: 1_800_000_000)
            copiedReport = false
        }
    }
}
