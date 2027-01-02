#if canImport(AppKit)
import AppKit
#endif
import PlumeAppCore
import PlumeClient
import PlumeModels
import PlumePrivacyKit
import SwiftUI

/// 780×580 dedicated AI Duplicate Cleaner Bilingual Safety Auditor Studio modal.
struct DuplicateCleanerAiStudioSheetView: View {
    @Bindable var store: AppStore
    let scanReport: DuplicateScanReport
    @Binding var auditReport: DuplicateAiAuditReport?
    let isLoadingAudit: Bool
    let isCleaning: Bool
    let onRefreshAudit: () -> Void
    let onCleanMessageIds: ([String]) async -> Void

    @Environment(\.dismiss) private var dismiss
    @Environment(\.openSettings) private var openSettings
    @Environment(\.plumePalette) private var palette
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    @State private var selectedTab: DuplicateAiStudioTab = .groupComparison
    @State private var selectedFilter: DuplicateAiGroupFilter = .all
    @State private var selectedSafeKeys: Set<String> = []
    @State private var hasSeededSelection = false
    @State private var exportLanguage: TranslationTargetLanguage
    @State private var customTranslatedBrief: String?
    @State private var isTranslatingBrief = false
    @State private var copiedBrief = false
    @State private var copiedResetTask: Task<Void, Never>?
    @State private var cleaningSingleKey: String?
    @State private var showCleanSelectedConfirm = false

    private var localeCode: String { store.effectiveLocaleCode }
    private var isAiLive: Bool { store.settings.ai.enabled }
    private var isDemoActive: Bool { store.isDemoMode || store.launchDemoMode || CommandLine.arguments.contains("--demo") }

    init(
        store: AppStore,
        scanReport: DuplicateScanReport,
        auditReport: Binding<DuplicateAiAuditReport?>,
        isLoadingAudit: Bool,
        isCleaning: Bool,
        onRefreshAudit: @escaping () -> Void,
        onCleanMessageIds: @escaping ([String]) async -> Void
    ) {
        self.store = store
        self.scanReport = scanReport
        self._auditReport = auditReport
        self.isLoadingAudit = isLoadingAudit
        self.isCleaning = isCleaning
        self.onRefreshAudit = onRefreshAudit
        self.onCleanMessageIds = onCleanMessageIds
        let pref = store.settings.ai.targetLanguage.trimmingCharacters(in: .whitespacesAndNewlines)
        let lang = pref.isEmpty ? TranslationTargetLanguage.from(code: store.effectiveLocaleCode) : TranslationTargetLanguage.from(code: pref)
        _exportLanguage = State(initialValue: lang)
    }

    private var activeAudit: DuplicateAiAuditReport {
        auditReport ?? DuplicateCleanerAiEngine.analyzeLocally(report: scanReport, localeCode: localeCode, isDemo: isDemoActive)
    }

    private var groupsByKey: [String: DuplicateMessageGroup] {
        Dictionary(uniqueKeysWithValues: scanReport.groups.map { ($0.dedupKey, $0) })
    }

    private var selectedMessageIds: [String] {
        scanReport.groups.filter { selectedSafeKeys.contains($0.dedupKey) }.flatMap(\.redundantMessageIds)
    }

    private var selectedReclaimableBytes: UInt64 {
        scanReport.groups.filter { selectedSafeKeys.contains($0.dedupKey) }.reduce(UInt64(0)) { $0 + $1.reclaimableBytes }
    }

    private var protectedBytes: UInt64 {
        scanReport.totalReclaimableBytes >= selectedReclaimableBytes ? scanReport.totalReclaimableBytes - selectedReclaimableBytes : 0
    }

    private var filteredFindings: [DuplicateAiGroupFinding] {
        activeAudit.findings.filter { selectedFilter.matches($0.verdict) }
    }

    private var currentMarkdownBrief: String {
        if let customTranslatedBrief, !customTranslatedBrief.isEmpty { return customTranslatedBrief }
        return DuplicateCleanerAiEngine.buildMarkdownReport(audit: activeAudit, source: scanReport, targetLanguage: exportLanguage, localeCode: localeCode)
    }

    private func l(_ key: String) -> String { DuplicateCleanerAiL10n.string(key, localeCode: localeCode) }
    private func lf(_ key: String, _ args: CVarArg...) -> String { DuplicateCleanerAiL10n.formatArgs(key, localeCode: localeCode, arguments: args) }

    var body: some View {
        VStack(spacing: 0) {
            headerBar
            Divider().overlay(palette.borderSubtle)
            if !isAiLive && !isDemoActive {
                aiOffBanner
                Divider().overlay(palette.borderSubtle)
            }
            kpiStrip
            Divider().overlay(palette.borderSubtle)
            tabBar
            Divider().overlay(palette.borderSubtle)

            Group {
                switch selectedTab {
                case .groupComparison: groupComparisonBody
                case .bilingualBrief: bilingualBriefBody
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .background(palette.canvasDetail)

            Divider().overlay(palette.borderSubtle)
            footerBar
        }
        .frame(width: 780, height: 580)
        .background(palette.canvasDetail)
        .onExitCommand { dismiss() }
        .onAppear { seedSelectionIfNeeded() }
        .onChange(of: auditReport) { _, _ in
            customTranslatedBrief = nil
            seedSelectionIfNeeded(forceReset: true)
        }
        .onDisappear { copiedResetTask?.cancel() }
        .confirmationDialog(l("dup_ai.confirm.selected_title"), isPresented: $showCleanSelectedConfirm, titleVisibility: .visible) {
            Button(l("dup_ai.confirm.safe_action"), role: .destructive) {
                let ids = selectedMessageIds
                Task {
                    await onCleanMessageIds(ids)
                    selectedSafeKeys.removeAll()
                }
            }
            Button(DuplicateCleanerL10n.string("duplicates.action.cancel", localeCode: localeCode), role: .cancel) {}
        } message: {
            let sizeStr = DuplicateScanReport.formattedBytes(selectedReclaimableBytes, localeCode: localeCode)
            Text(lf("dup_ai.confirm.selected_message", Int64(selectedMessageIds.count), sizeStr))
        }
    }

    // MARK: - Header & KPI Strip

    private var headerBar: some View {
        HStack(spacing: PlumeMetrics.space3) {
            ZStack {
                PlumeMetrics.roundedShape(PlumeMetrics.radiusSm + 1).fill(palette.accentAiSoft)
                PlumeMetrics.roundedShape(PlumeMetrics.radiusSm + 1).strokeBorder(palette.accentAi.opacity(palette.isDark ? 0.36 : 0.22), lineWidth: 1)
                Image(systemName: "sparkles").font(.system(size: 13.5, weight: .semibold)).foregroundStyle(palette.accentAi)
            }
            .frame(width: 32, height: 32)

            VStack(alignment: .leading, spacing: 2) {
                Text(l("dup_ai.studio.title")).plumeFont(PlumeTypography.cardTitle).foregroundStyle(palette.inkPrimary).lineLimit(1)
                Text(l("dup_ai.studio.subtitle")).plumeFont(PlumeTypography.caption).foregroundStyle(palette.inkSecondary).lineLimit(1)
            }

            Spacer(minLength: PlumeMetrics.space2)

            PlumeSubtlePillButton(title: l("dup_ai.studio.refresh_ai"), systemImage: "arrow.clockwise", horizontalPadding: 9, isLoading: isLoadingAudit) {
                onRefreshAudit()
            }
            .fixedSize(horizontal: true, vertical: false)

            Button(l("dup_ai.studio.close")) { dismiss() }
                .buttonStyle(SettingsActionButtonStyle(variant: .secondary, compact: true))
                .keyboardShortcut(.escape, modifiers: [])
        }
        .padding(.horizontal, PlumeMetrics.space4)
        .padding(.vertical, PlumeMetrics.space3)
        .background(palette.surfaceCard)
    }

    private var aiOffBanner: some View {
        HStack(spacing: PlumeMetrics.space2) {
            Image(systemName: "sparkles").font(.system(size: 12, weight: .semibold)).foregroundStyle(palette.accentAi)
            Text(l("dup_ai.studio.ai_off_banner")).plumeFont(PlumeTypography.caption).foregroundStyle(palette.inkSecondary).lineLimit(1)
            Spacer(minLength: 8)
            Button(l("dup_ai.drawer.open_settings")) {
                store.selectedSettingsTab = .ai
                dismiss()
                openSettings()
            }
            .buttonStyle(SettingsActionButtonStyle(variant: .secondary, compact: true))
            .fixedSize(horizontal: true, vertical: false)
        }
        .padding(.horizontal, PlumeMetrics.space4)
        .padding(.vertical, 6)
        .background(palette.accentAiSoft.opacity(0.65))
    }

    private var kpiStrip: some View {
        HStack(spacing: PlumeMetrics.space2) {
            kpiTile(label: l("dup_ai.studio.kpi_safe_reclaim"), value: DuplicateScanReport.formattedBytes(selectedReclaimableBytes, localeCode: localeCode), tint: palette.accentSuccess)
            kpiTile(label: l("dup_ai.studio.kpi_protected_hold"), value: DuplicateScanReport.formattedBytes(protectedBytes, localeCode: localeCode), tint: palette.accentWarning)
            kpiTile(label: l("dup_ai.studio.kpi_bilingual"), value: "\(activeAudit.bilingualTranslatedCount)", tint: palette.accentAi)
            kpiTile(label: l("dup_ai.studio.kpi_fact_guard"), value: lf("dup_ai.studio.kpi_fact_verified", Int64(activeAudit.factCheck.verifiedGroupCount)), tint: activeAudit.factCheck.passed ? palette.accentSuccess : palette.accentWarning)
        }
        .padding(.horizontal, PlumeMetrics.space4)
        .padding(.vertical, PlumeMetrics.space2 + 2)
        .background(palette.surfaceCard)
    }

    private func kpiTile(label: String, value: String, tint: Color) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(label).plumeFont(PlumeTypography.timestamp).foregroundStyle(palette.inkTertiary).lineLimit(1)
            Text(value).plumeFont(PlumeTypography.callout).fontWeight(.semibold).foregroundStyle(tint).monospacedDigit().lineLimit(1)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.horizontal, 10)
        .padding(.vertical, 6)
        .background(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm).fill(palette.surfaceSubtle))
    }

    private var tabBar: some View {
        HStack(spacing: PlumeMetrics.space2) {
            ForEach(DuplicateAiStudioTab.allCases) { tab in
                let isSelected = selectedTab == tab
                Button {
                    PlumeMotion.perform(PlumeMotion.snappy, reduceMotion: reduceMotion) { selectedTab = tab }
                } label: {
                    HStack(spacing: 6) {
                        Image(systemName: tab.systemImage).font(.system(size: 11.5, weight: .semibold))
                        Text(tab.localizedTitle(localeCode: localeCode)).plumeFont(PlumeTypography.caption).fontWeight(isSelected ? .semibold : .medium)
                    }
                    .foregroundStyle(isSelected ? palette.accentAi : palette.inkSecondary)
                    .padding(.horizontal, 12)
                    .padding(.vertical, 6)
                    .background(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm).fill(isSelected ? palette.accentAiSoft : Color.clear))
                    .overlay(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm).strokeBorder(isSelected ? palette.accentAi.opacity(0.36) : Color.clear, lineWidth: 1))
                }
                .buttonStyle(PlumePressButtonStyle())
            }
            Spacer(minLength: 0)
        }
        .padding(.horizontal, PlumeMetrics.space4)
        .padding(.vertical, PlumeMetrics.space2)
        .background(palette.surfaceCard)
    }

    // MARK: - Tab 1: Group Comparison Matrix

    private var groupComparisonBody: some View {
        VStack(spacing: 0) {
            filterControlBar
            Divider().overlay(palette.borderSubtle)

            if scanReport.groups.isEmpty {
                emptyPlaceholder(text: l("dup_ai.studio.empty_groups"))
            } else if filteredFindings.isEmpty {
                emptyPlaceholder(text: l("dup_ai.studio.empty_filter"))
            } else {
                ScrollView {
                    VStack(alignment: .leading, spacing: PlumeMetrics.space3) {
                        ForEach(filteredFindings) { finding in
                            if let group = groupsByKey[finding.dedupKey] {
                                groupComparisonCard(group: group, finding: finding)
                            }
                        }
                    }
                    .padding(PlumeMetrics.space4)
                }
            }
        }
    }

    private var filterControlBar: some View {
        HStack(spacing: 6) {
            ForEach(DuplicateAiGroupFilter.allCases) { filter in
                let isSelected = selectedFilter == filter
                let count = activeAudit.findings.filter { filter.matches($0.verdict) }.count
                Button {
                    PlumeMotion.perform(PlumeMotion.snappy, reduceMotion: reduceMotion) { selectedFilter = filter }
                } label: {
                    Text("\(filter.localizedTitle(localeCode: localeCode)) (\(count))")
                        .plumeFont(PlumeTypography.timestamp)
                        .fontWeight(isSelected ? .semibold : .medium)
                        .monospacedDigit()
                        .foregroundStyle(isSelected ? palette.accentAi : palette.inkSecondary)
                        .padding(.horizontal, 9)
                        .padding(.vertical, 4)
                        .background(Capsule(style: .continuous).fill(isSelected ? palette.accentAiSoft : palette.surfaceSubtle))
                        .overlay(Capsule(style: .continuous).strokeBorder(isSelected ? palette.accentAi.opacity(0.35) : palette.borderSubtle, lineWidth: 1))
                }
                .buttonStyle(PlumePressButtonStyle())
                .fixedSize(horizontal: true, vertical: false)
            }

            Spacer(minLength: 8)

            Button(l("dup_ai.studio.select_all_safe")) {
                selectedSafeKeys = Set(activeAudit.findings.filter { $0.verdict == .safeToPurge }.map(\.dedupKey))
            }
            .buttonStyle(SettingsActionButtonStyle(variant: .secondary, compact: true))
            .fixedSize(horizontal: true, vertical: false)

            Button(l("dup_ai.studio.clear_selection")) { selectedSafeKeys.removeAll() }
                .buttonStyle(SettingsActionButtonStyle(variant: .secondary, compact: true))
                .fixedSize(horizontal: true, vertical: false)
        }
        .padding(.horizontal, PlumeMetrics.space4)
        .padding(.vertical, PlumeMetrics.space2)
        .background(palette.surfaceCard)
    }

    private func groupComparisonCard(group: DuplicateMessageGroup, finding: DuplicateAiGroupFinding) -> some View {
        let isIncluded = selectedSafeKeys.contains(group.dedupKey)
        let (verdictFg, verdictBg) = verdictColors(finding.verdict)
        let dateStr = PlumeRelativeTimeFormatter.string(for: Date(timeIntervalSince1970: TimeInterval(group.dateTs)), localeCode: localeCode)

        return PlumeGlassCard(
            cornerRadius: PlumeMetrics.radiusMd,
            padding: EdgeInsets(top: 12, leading: 14, bottom: 12, trailing: 14),
            elevation: .card,
            accentBarColor: verdictFg
        ) {
            VStack(alignment: .leading, spacing: PlumeMetrics.space2) {
                HStack(alignment: .top, spacing: PlumeMetrics.space2) {
                    Toggle(isOn: Binding(
                        get: { isIncluded },
                        set: { enabled in
                            if enabled { selectedSafeKeys.insert(group.dedupKey) } else { selectedSafeKeys.remove(group.dedupKey) }
                        }
                    )) { EmptyView() }
                    .toggleStyle(.checkbox)
                    .help(l("dup_ai.studio.include_in_safe_purge"))

                    VStack(alignment: .leading, spacing: 3) {
                        HStack(spacing: 6) {
                            Text(group.subject).plumeFont(PlumeTypography.callout).fontWeight(.semibold).foregroundStyle(palette.inkPrimary).lineLimit(2)
                            Text(finding.detectedLanguage.uppercased())
                                .font(.system(size: 9.5, weight: .bold, design: .monospaced))
                                .foregroundStyle(palette.inkSecondary)
                                .padding(.horizontal, 5).padding(.vertical, 1.5)
                                .background(Capsule(style: .continuous).fill(palette.surfaceSubtle))
                        }

                        if !finding.translatedSubject.isEmpty {
                            HStack(spacing: 5) {
                                Image(systemName: "character.book.closed.fill").font(.system(size: 10)).foregroundStyle(palette.accentAi)
                                Text(finding.translatedSubject).plumeFont(PlumeTypography.caption).fontWeight(.medium).foregroundStyle(palette.accentAi).fixedSize(horizontal: false, vertical: true)
                            }
                        }
                        Text("\(group.fromAddr) · \(dateStr)").plumeFont(PlumeTypography.timestamp).foregroundStyle(palette.inkTertiary)
                    }

                    Spacer(minLength: 8)

                    VStack(alignment: .trailing, spacing: 5) {
                        Label(finding.verdict.localizedTitle(localeCode: localeCode), systemImage: finding.verdict.systemImage)
                            .font(.system(size: 10.5, weight: .semibold)).foregroundStyle(verdictFg)
                            .padding(.horizontal, 8).padding(.vertical, 3)
                            .background(Capsule(style: .continuous).fill(verdictBg))
                            .fixedSize(horizontal: true, vertical: false)

                        Button {
                            cleaningSingleKey = group.dedupKey
                            Task {
                                await onCleanMessageIds(group.redundantMessageIds)
                                selectedSafeKeys.remove(group.dedupKey)
                                cleaningSingleKey = nil
                            }
                        } label: {
                            if cleaningSingleKey == group.dedupKey { ProgressView().controlSize(.mini) }
                            else { Text(l("dup_ai.studio.clean_this_group")) }
                        }
                        .buttonStyle(SettingsActionButtonStyle(variant: .secondary, compact: true))
                        .disabled(isCleaning || cleaningSingleKey != nil || group.redundantMessageIds.isEmpty)
                    }
                }

                if !finding.divergenceFlags.isEmpty {
                    HStack(spacing: 5) {
                        ForEach(finding.divergenceFlags) { flag in
                            Label(flag.localizedTitle(localeCode: localeCode), systemImage: flag.systemImage)
                                .font(.system(size: 10, weight: .medium)).foregroundStyle(palette.inkSecondary)
                                .padding(.horizontal, 6).padding(.vertical, 2)
                                .background(Capsule(style: .continuous).fill(palette.surfaceSubtle))
                        }
                    }
                }

                HStack(alignment: .top, spacing: PlumeMetrics.space3) {
                    keepCopyColumn(group.keepCopy, keepNote: finding.canonicalKeepNote)
                    redundantCopiesColumn(group.redundantCopies, keepSize: group.keepCopy.rawSize)
                }

                Text(finding.rationale)
                    .plumeFont(PlumeTypography.caption).foregroundStyle(palette.inkSecondary)
                    .padding(.horizontal, 9).padding(.vertical, 6)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .background(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm).fill(palette.surfaceSubtle.opacity(0.65)))
            }
        }
    }

    private func keepCopyColumn(_ copy: DuplicateCopyInfo, keepNote: String) -> some View {
        VStack(alignment: .leading, spacing: 5) {
            HStack(spacing: 5) {
                Text(l("dup_ai.studio.keep_column")).font(.system(size: 10.5, weight: .semibold)).foregroundStyle(palette.accentSuccess)
                Spacer()
                Text(DuplicateScanReport.formattedBytes(copy.rawSize, localeCode: localeCode)).plumeFont(PlumeTypography.timestamp).foregroundStyle(palette.inkPrimary)
            }
            Text("\(copy.accountId) / \(copy.folderPath)").plumeFont(PlumeTypography.caption).fontWeight(.medium).foregroundStyle(palette.inkPrimary).lineLimit(1).truncationMode(.middle)
            copyMetaBadges(copy)
            if !keepNote.isEmpty {
                Text(keepNote).plumeFont(PlumeTypography.timestamp).foregroundStyle(palette.inkSecondary).fixedSize(horizontal: false, vertical: true)
            }
        }
        .padding(9)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm).fill(palette.accentSuccessSoft.opacity(0.45)))
        .overlay(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm).strokeBorder(palette.accentSuccess.opacity(0.25), lineWidth: 1))
    }

    private func redundantCopiesColumn(_ copies: [DuplicateCopyInfo], keepSize: UInt64) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            ForEach(Array(copies.enumerated()), id: \.element.id) { idx, copy in
                VStack(alignment: .leading, spacing: 4) {
                    HStack(spacing: 5) {
                        Text(lf("dup_ai.studio.redundant_column", Int64(idx + 1))).font(.system(size: 10.5, weight: .semibold)).foregroundStyle(palette.accentDanger)
                        Spacer()
                        Text(DuplicateScanReport.formattedBytes(copy.rawSize, localeCode: localeCode)).plumeFont(PlumeTypography.timestamp).foregroundStyle(palette.inkPrimary)
                    }
                    Text("\(copy.accountId) / \(copy.folderPath)").plumeFont(PlumeTypography.caption).fontWeight(.medium).foregroundStyle(palette.inkPrimary).lineLimit(1).truncationMode(.middle)
                    HStack(spacing: 6) {
                        copyMetaBadges(copy)
                        sizeDeltaBadge(copySize: copy.rawSize, keepSize: keepSize)
                    }
                }
                .padding(9)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm).fill(palette.accentDangerSoft.opacity(0.35)))
                .overlay(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm).strokeBorder(palette.accentDanger.opacity(0.22), lineWidth: 1))
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private func copyMetaBadges(_ copy: DuplicateCopyInfo) -> some View {
        HStack(spacing: 5) {
            if copy.isStarred {
                Label(l("dup_ai.studio.status_starred"), systemImage: "star.fill").font(.system(size: 10, weight: .semibold)).foregroundStyle(palette.accentStar)
            }
            Text(l(copy.isRead ? "dup_ai.studio.status_read" : "dup_ai.studio.status_unread"))
                .font(.system(size: 10, weight: .medium))
                .foregroundStyle(copy.isRead ? palette.inkTertiary : palette.accentWarning)
        }
    }

    private func sizeDeltaBadge(copySize: UInt64, keepSize: UInt64) -> some View {
        let diff = copySize > keepSize ? copySize - keepSize : keepSize - copySize
        let text = diff == 0 ? l("dup_ai.studio.size_identical") : lf("dup_ai.studio.size_delta_fmt", (copySize > keepSize ? "+" : "-") + DuplicateScanReport.formattedBytes(diff, localeCode: localeCode))
        return Text(text).font(.system(size: 10, weight: .medium)).foregroundStyle(diff == 0 ? palette.accentSuccess : palette.accentWarning)
    }

    // MARK: - Tab 2: 7-Language Bilingual Audit Brief & Markdown Export

    private var bilingualBriefBody: some View {
        VStack(alignment: .leading, spacing: PlumeMetrics.space3) {
            HStack(spacing: PlumeMetrics.space2) {
                Text(l("dup_ai.brief.language_label")).plumeFont(PlumeTypography.caption).fontWeight(.semibold).foregroundStyle(palette.inkSecondary)

                Menu {
                    ForEach(TranslationTargetLanguage.allCases) { lang in
                        Button {
                            exportLanguage = lang
                            customTranslatedBrief = nil
                        } label: {
                            if exportLanguage == lang { Label(lang.nativeName, systemImage: "checkmark") }
                            else { Text(lang.nativeName) }
                        }
                    }
                } label: {
                    HStack(spacing: 5) {
                        Image(systemName: "globe").font(.system(size: 11, weight: .semibold))
                        Text(exportLanguage.nativeName).plumeFont(PlumeTypography.caption).fontWeight(.medium)
                    }
                    .foregroundStyle(palette.inkPrimary)
                    .padding(.horizontal, 9).padding(.vertical, 5)
                    .background(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm).fill(palette.surfaceCard))
                    .overlay(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm).strokeBorder(palette.borderSubtle, lineWidth: 1))
                }
                .menuStyle(.borderlessButton)
                .fixedSize(horizontal: true, vertical: false)

                let glossaryCount = TranslationGlossaryStore.shared.enabledCount
                if glossaryCount > 0 {
                    Text(lf("dup_ai.brief.glossary_badge", Int64(glossaryCount)))
                        .font(.system(size: 10.5, weight: .medium)).foregroundStyle(palette.accentAi)
                        .padding(.horizontal, 8).padding(.vertical, 3)
                        .background(Capsule(style: .continuous).fill(palette.accentAiSoft))
                }

                Spacer(minLength: 6)

                if isAiLive {
                    PlumeSubtlePillButton(
                        title: l(isTranslatingBrief ? "dup_ai.brief.translating" : "dup_ai.brief.translate_ai"),
                        systemImage: "sparkles", prominentTint: palette.accentAi, horizontalPadding: 9, isLoading: isTranslatingBrief
                    ) { Task { await translateBriefWithAi() } }
                    .fixedSize(horizontal: true, vertical: false)
                }

                Button { copyMarkdownBrief() } label: {
                    Label(l(copiedBrief ? "dup_ai.brief.copied_markdown" : "dup_ai.brief.copy_markdown"), systemImage: copiedBrief ? "checkmark" : "doc.on.doc")
                }
                .buttonStyle(SettingsActionButtonStyle(variant: .primary, compact: true))
                .fixedSize(horizontal: true, vertical: false)
            }

            ScrollView {
                Text(currentMarkdownBrief)
                    .font(.system(size: 12, design: .monospaced))
                    .foregroundStyle(palette.inkPrimary)
                    .textSelection(.enabled)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(PlumeMetrics.space3)
            }
            .background(PlumeMetrics.roundedShape(PlumeMetrics.radiusMd).fill(palette.surfaceCard))
            .overlay(PlumeMetrics.roundedShape(PlumeMetrics.radiusMd).strokeBorder(palette.borderSubtle, lineWidth: 1))
        }
        .padding(PlumeMetrics.space4)
    }

    private var footerBar: some View {
        HStack(spacing: PlumeMetrics.space3) {
            let sizeStr = DuplicateScanReport.formattedBytes(selectedReclaimableBytes, localeCode: localeCode)
            Text(lf("dup_ai.studio.clean_selected_cta", Int64(selectedMessageIds.count), sizeStr))
                .plumeFont(PlumeTypography.caption).fontWeight(.medium).foregroundStyle(palette.inkSecondary).monospacedDigit()

            Spacer(minLength: 8)

            Button { showCleanSelectedConfirm = true } label: {
                HStack(spacing: 5) {
                    if isCleaning { ProgressView().controlSize(.mini) }
                    else { Image(systemName: "checkmark.shield.fill").font(.system(size: 11)) }
                    Text(lf("dup_ai.studio.clean_selected_cta", Int64(selectedMessageIds.count), sizeStr))
                }
            }
            .buttonStyle(SettingsActionButtonStyle(variant: .primary))
            .disabled(selectedMessageIds.isEmpty || isCleaning || cleaningSingleKey != nil)
        }
        .padding(.horizontal, PlumeMetrics.space4)
        .padding(.vertical, PlumeMetrics.space3)
        .background(palette.surfaceCard)
    }

    private func emptyPlaceholder(text: String) -> some View {
        VStack(spacing: 8) {
            Image(systemName: "checkmark.seal.fill").font(.system(size: 22)).foregroundStyle(palette.accentSuccess)
            Text(text).plumeFont(PlumeTypography.callout).foregroundStyle(palette.inkSecondary)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    private func verdictColors(_ verdict: DuplicateAiSafetyVerdict) -> (Color, Color) {
        switch verdict {
        case .safeToPurge: (palette.accentSuccess, palette.accentSuccessSoft)
        case .reviewDivergence: (palette.accentWarning, palette.accentWarningSoft)
        case .bilingualOrContextKeep: (palette.accentPrimary, palette.accentPrimarySoft)
        case .legalOrStarredHold: (palette.accentDanger, palette.accentDangerSoft)
        }
    }

    private func seedSelectionIfNeeded(forceReset: Bool = false) {
        if hasSeededSelection && !forceReset { return }
        hasSeededSelection = true
        selectedSafeKeys = Set(activeAudit.findings.filter { $0.verdict == .safeToPurge }.map(\.dedupKey))
    }

    private func copyMarkdownBrief() {
        #if canImport(AppKit)
        NSPasteboard.general.clearContents()
        NSPasteboard.general.setString(currentMarkdownBrief, forType: .string)
        #endif
        copiedBrief = true
        store.showActionToast(l("dup_ai.brief.toast_copied"))
        copiedResetTask?.cancel()
        copiedResetTask = Task {
            try? await Task.sleep(nanoseconds: 2_000_000_000)
            guard !Task.isCancelled else { return }
            copiedBrief = false
        }
    }

    private func translateBriefWithAi() async {
        guard !isTranslatingBrief else { return }
        isTranslatingBrief = true
        defer { isTranslatingBrief = false }

        TranslationGlossaryStore.shared.configureForDemoIfNeeded(isDemo: isDemoActive, localeCode: localeCode)
        let baseMarkdown = DuplicateCleanerAiEngine.buildMarkdownReport(
            audit: activeAudit, source: scanReport, targetLanguage: exportLanguage, localeCode: localeCode
        )
        do {
            let res = try await store.client.aiTranslateText(
                subject: "Plume Mail Duplicate Cleaner Audit Brief",
                body: baseMarkdown,
                targetLanguage: exportLanguage.aiLanguageCode,
                tone: "technical",
                glossary: TranslationGlossaryStore.shared.rpcGlossaryParams
            )
            let translated = res.translatedBody.trimmingCharacters(in: .whitespacesAndNewlines)
            if !translated.isEmpty { customTranslatedBrief = translated }
        } catch {
            customTranslatedBrief = nil
        }
    }
}
