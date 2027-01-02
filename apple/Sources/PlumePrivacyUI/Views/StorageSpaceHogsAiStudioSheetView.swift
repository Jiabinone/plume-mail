#if canImport(AppKit)
import AppKit
#endif
import PlumeAppCore
import PlumeClient
import PlumeModels
import PlumePrivacyKit
import SwiftUI

/// 780×580 dedicated AI Storage Space Hogs Bilingual Retention & Safe-Reclaim Studio modal.
struct StorageSpaceHogsAiStudioSheetView: View {
    @Bindable var store: AppStore
    let sourceReport: StorageSpaceHogsReport
    @Binding var aiReport: StorageSpaceHogsAiReport?
    let isLoadingAi: Bool
    let isEvicting: Bool
    let onRefreshAi: () -> Void
    let onEvictMessageIds: ([String]) async -> Void

    @Environment(\.dismiss) private var dismiss
    @Environment(\.openSettings) private var openSettings
    @Environment(\.plumePalette) private var palette
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    @State private var selectedTab: StorageHogStudioTab = .emailAssessments
    @State private var selectedFilter: StorageHogMessageFilter = .all
    @State private var selectedEvictIds: Set<String> = []
    @State private var hasSeededSelection = false
    @State private var exportLanguage: StorageHogExportLanguage
    @State private var customTranslatedBrief: String?
    @State private var isTranslatingBrief = false
    @State private var copiedBrief = false
    @State private var copiedResetTask: Task<Void, Never>?
    @State private var evictingSingleId: String?
    @State private var showEvictSelectedConfirm = false

    private var localeCode: String { store.effectiveLocaleCode }
    private var isAiLive: Bool { store.settings.ai.enabled }
    private var isDemoActive: Bool { store.isDemoMode || store.launchDemoMode || CommandLine.arguments.contains("--demo") }

    init(
        store: AppStore,
        sourceReport: StorageSpaceHogsReport,
        aiReport: Binding<StorageSpaceHogsAiReport?>,
        isLoadingAi: Bool,
        isEvicting: Bool,
        onRefreshAi: @escaping () -> Void,
        onEvictMessageIds: @escaping ([String]) async -> Void
    ) {
        self.store = store
        self.sourceReport = sourceReport
        self._aiReport = aiReport
        self.isLoadingAi = isLoadingAi
        self.isEvicting = isEvicting
        self.onRefreshAi = onRefreshAi
        self.onEvictMessageIds = onEvictMessageIds
        let pref = store.settings.ai.targetLanguage.trimmingCharacters(in: .whitespacesAndNewlines)
        let lang = pref.isEmpty ? TranslationTargetLanguage.from(code: store.effectiveLocaleCode) : TranslationTargetLanguage.from(code: pref)
        _exportLanguage = State(initialValue: lang)
    }

    private var activeReport: StorageSpaceHogsAiReport {
        aiReport ?? StorageSpaceHogsAiEngine.analyzeLocally(report: sourceReport, localeCode: localeCode, isDemo: isDemoActive)
    }

    private var selectedReclaimableBytes: UInt64 {
        activeReport.findings
            .filter { selectedEvictIds.contains($0.messageId) }
            .reduce(UInt64(0)) { $0 + $1.totalBytes }
    }

    private var protectedOfflineBytes: UInt64 {
        sourceReport.totalReclaimableBytes >= selectedReclaimableBytes
            ? sourceReport.totalReclaimableBytes - selectedReclaimableBytes
            : 0
    }

    private var filteredFindings: [StorageHogMessageFinding] {
        activeReport.findings.filter { selectedFilter.matches($0.verdict) }
    }

    private var currentExportMarkdown: String {
        if let customTranslatedBrief, !customTranslatedBrief.isEmpty {
            return customTranslatedBrief
        }
        return StorageSpaceHogsAiEngine.renderExportMarkdown(
            report: activeReport,
            language: exportLanguage,
            selectedEvictIds: selectedEvictIds
        )
    }

    private func l(_ key: String) -> String { StorageSpaceHogsAiL10n.string(key, localeCode: localeCode) }
    private func lf(_ key: String, _ args: CVarArg...) -> String {
        StorageSpaceHogsAiL10n.formatArgs(key, localeCode: localeCode, arguments: args)
    }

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
                case .emailAssessments: emailAssessmentsBody
                case .senderGovernance: senderGovernanceBody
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
        .onChange(of: aiReport) { _, _ in
            customTranslatedBrief = nil
            seedSelectionIfNeeded(forceReset: true)
        }
        .onDisappear { copiedResetTask?.cancel() }
        .confirmationDialog(l("hog_ai.confirm.selected_title"), isPresented: $showEvictSelectedConfirm, titleVisibility: .visible) {
            Button(l("hog_ai.confirm.safe_action"), role: .destructive) {
                let ids = activeReport.findings.map(\.messageId).filter { selectedEvictIds.contains($0) }
                Task {
                    await onEvictMessageIds(ids)
                    selectedEvictIds.subtract(ids)
                }
            }
            Button(StorageSpaceHogsL10n.string("storage_hogs.cancel", localeCode: localeCode), role: .cancel) {}
        } message: {
            let sizeStr = StorageSpaceHogsReport.formattedBytes(selectedReclaimableBytes, localeCode: localeCode)
            Text(lf("hog_ai.confirm.selected_message", Int64(selectedEvictIds.count), sizeStr))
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
                Text(l("hog_ai.studio.title")).plumeFont(PlumeTypography.cardTitle).foregroundStyle(palette.inkPrimary).lineLimit(1)
                Text(l("hog_ai.studio.subtitle")).plumeFont(PlumeTypography.caption).foregroundStyle(palette.inkSecondary).lineLimit(1)
            }

            Spacer(minLength: PlumeMetrics.space2)

            PlumeSubtlePillButton(title: l("hog_ai.studio.refresh_ai"), systemImage: "arrow.clockwise", horizontalPadding: 9, isLoading: isLoadingAi) {
                onRefreshAi()
            }
            .fixedSize(horizontal: true, vertical: false)

            Button(l("hog_ai.studio.close")) { dismiss() }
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
            Text(l("hog_ai.studio.ai_off_banner")).plumeFont(PlumeTypography.caption).foregroundStyle(palette.inkSecondary).lineLimit(1)
            Spacer(minLength: 8)
            Button(l("hog_ai.drawer.open_settings")) {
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
            kpiTile(label: l("hog_ai.studio.kpi_safe_reclaim"), value: StorageSpaceHogsReport.formattedBytes(selectedReclaimableBytes, localeCode: localeCode), tint: palette.accentSuccess)
            kpiTile(label: l("hog_ai.studio.kpi_protected_offline"), value: StorageSpaceHogsReport.formattedBytes(protectedOfflineBytes, localeCode: localeCode), tint: palette.accentWarning)
            kpiTile(label: l("hog_ai.studio.kpi_analyzed_emails"), value: "\(activeReport.findings.count)", tint: palette.accentAi)
            kpiTile(label: l("hog_ai.studio.kpi_heavy_senders"), value: "\(activeReport.senderAdvices.count)", tint: palette.accentPrimary)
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
            ForEach(StorageHogStudioTab.allCases) { tab in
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

    // MARK: - Tab 1: Per-Email Bilingual Value Assessments

    private var emailAssessmentsBody: some View {
        VStack(spacing: 0) {
            filterControlBar
            Divider().overlay(palette.borderSubtle)

            if activeReport.findings.isEmpty {
                emptyPlaceholder(text: l("hog_ai.studio.empty_emails"))
            } else if filteredFindings.isEmpty {
                emptyPlaceholder(text: l("hog_ai.studio.empty_filter"))
            } else {
                ScrollView {
                    VStack(alignment: .leading, spacing: PlumeMetrics.space3) {
                        ForEach(filteredFindings) { finding in
                            emailAssessmentCard(finding)
                        }
                    }
                    .padding(PlumeMetrics.space4)
                }
            }
        }
    }

    private var filterControlBar: some View {
        HStack(spacing: 6) {
            ForEach(StorageHogMessageFilter.allCases) { filter in
                let isSelected = selectedFilter == filter
                let count = activeReport.findings.filter { filter.matches($0.verdict) }.count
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

            Button(l("hog_ai.studio.select_all_safe")) {
                selectedEvictIds = Set(activeReport.findings.filter { $0.verdict == .safeToEvictNow }.map(\.messageId))
            }
            .buttonStyle(SettingsActionButtonStyle(variant: .secondary, compact: true))
            .fixedSize(horizontal: true, vertical: false)

            Button(l("hog_ai.studio.clear_selection")) { selectedEvictIds.removeAll() }
                .buttonStyle(SettingsActionButtonStyle(variant: .secondary, compact: true))
                .fixedSize(horizontal: true, vertical: false)
        }
        .padding(.horizontal, PlumeMetrics.space4)
        .padding(.vertical, PlumeMetrics.space2)
        .background(palette.surfaceCard)
    }

    private func emailAssessmentCard(_ finding: StorageHogMessageFinding) -> some View {
        let isIncluded = selectedEvictIds.contains(finding.messageId)
        let (verdictFg, verdictBg) = verdictColors(finding.verdict)
        let msgMeta = sourceReport.topMessages.first { $0.messageId == finding.messageId }
        let dateStr = msgMeta.map {
            PlumeRelativeTimeFormatter.string(for: Date(timeIntervalSince1970: TimeInterval($0.dateTs)), localeCode: localeCode)
        } ?? ""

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
                            if enabled { selectedEvictIds.insert(finding.messageId) } else { selectedEvictIds.remove(finding.messageId) }
                        }
                    )) { EmptyView() }
                    .toggleStyle(.checkbox)
                    .help(l("hog_ai.studio.include_in_reclaim"))

                    VStack(alignment: .leading, spacing: 3) {
                        HStack(spacing: 6) {
                            Text(finding.originalSubject)
                                .plumeFont(PlumeTypography.callout)
                                .fontWeight(.semibold)
                                .foregroundStyle(palette.inkPrimary)
                                .lineLimit(2)

                            Text(finding.sourceLanguage.uppercased())
                                .font(.system(size: 9.5, weight: .bold, design: .monospaced))
                                .foregroundStyle(palette.inkSecondary)
                                .padding(.horizontal, 5)
                                .padding(.vertical, 1.5)
                                .background(Capsule(style: .continuous).fill(palette.surfaceSubtle))
                        }

                        if !finding.translatedSubject.isEmpty {
                            HStack(spacing: 5) {
                                Image(systemName: "character.book.closed.fill")
                                    .font(.system(size: 10))
                                    .foregroundStyle(palette.accentAi)
                                Text(finding.translatedSubject)
                                    .plumeFont(PlumeTypography.caption)
                                    .fontWeight(.medium)
                                    .foregroundStyle(palette.accentAi)
                                    .fixedSize(horizontal: false, vertical: true)
                            }
                        }

                        Text(dateStr.isEmpty ? finding.senderDisplay : "\(finding.senderDisplay) · \(dateStr)")
                            .plumeFont(PlumeTypography.timestamp)
                            .foregroundStyle(palette.inkTertiary)
                    }

                    Spacer(minLength: 8)

                    VStack(alignment: .trailing, spacing: 5) {
                        Label(finding.verdict.localizedTitle(localeCode: localeCode), systemImage: finding.verdict.systemImage)
                            .font(.system(size: 10.5, weight: .semibold))
                            .foregroundStyle(verdictFg)
                            .padding(.horizontal, 8)
                            .padding(.vertical, 3)
                            .background(Capsule(style: .continuous).fill(verdictBg))
                            .fixedSize(horizontal: true, vertical: false)

                        HStack(spacing: 6) {
                            Text(StorageSpaceHogsReport.formattedBytes(finding.totalBytes, localeCode: localeCode))
                                .plumeFont(PlumeTypography.caption)
                                .fontWeight(.semibold)
                                .foregroundStyle(palette.inkPrimary)
                                .monospacedDigit()

                            Button {
                                evictingSingleId = finding.messageId
                                Task {
                                    await onEvictMessageIds([finding.messageId])
                                    selectedEvictIds.remove(finding.messageId)
                                    evictingSingleId = nil
                                }
                            } label: {
                                if evictingSingleId == finding.messageId { ProgressView().controlSize(.mini) }
                                else { Text(l("hog_ai.studio.evict_single")) }
                            }
                            .buttonStyle(SettingsActionButtonStyle(variant: .secondary, compact: true))
                            .disabled(isEvicting || evictingSingleId != nil)
                        }
                    }
                }

                byteSplitBar(finding: finding)

                VStack(alignment: .leading, spacing: 3) {
                    Text(finding.rationale)
                        .plumeFont(PlumeTypography.caption)
                        .foregroundStyle(palette.inkSecondary)
                    HStack(spacing: 4) {
                        Text(l("hog_ai.studio.recommended_action_prefix"))
                            .plumeFont(PlumeTypography.timestamp)
                            .fontWeight(.semibold)
                            .foregroundStyle(verdictFg)
                        Text(finding.recommendedAction)
                            .plumeFont(PlumeTypography.timestamp)
                            .foregroundStyle(palette.inkPrimary)
                    }
                }
                .padding(.horizontal, 9)
                .padding(.vertical, 6)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm).fill(palette.surfaceSubtle.opacity(0.65)))
            }
        }
    }

    private func byteSplitBar(finding: StorageHogMessageFinding) -> some View {
        let total = max(Double(finding.totalBytes), 1.0)
        let bodyRatio = min(max(Double(finding.bodyBytes) / total, 0.0), 1.0)
        let attachRatio = min(max(Double(finding.attachmentBytes) / total, 0.0), 1.0)
        let bodyStr = StorageSpaceHogsReport.formattedBytes(finding.bodyBytes, localeCode: localeCode)
        let attachStr = StorageSpaceHogsReport.formattedBytes(finding.attachmentBytes, localeCode: localeCode)

        return VStack(alignment: .leading, spacing: 4) {
            GeometryReader { geo in
                HStack(spacing: 2) {
                    if bodyRatio > 0 {
                        Capsule(style: .continuous)
                            .fill(palette.accentPrimary)
                            .frame(width: max(geo.size.width * CGFloat(bodyRatio) - 1, 4))
                    }
                    if attachRatio > 0 {
                        Capsule(style: .continuous)
                            .fill(palette.accentOtp)
                            .frame(width: max(geo.size.width * CGFloat(attachRatio) - 1, 4))
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            }
            .frame(height: 5)

            HStack(spacing: 10) {
                HStack(spacing: 4) {
                    Circle().fill(palette.accentPrimary).frame(width: 6, height: 6)
                    Text(lf("hog_ai.studio.body_bytes_label", bodyStr))
                        .plumeFont(PlumeTypography.timestamp)
                        .foregroundStyle(palette.inkTertiary)
                        .monospacedDigit()
                }
                HStack(spacing: 4) {
                    Circle().fill(palette.accentOtp).frame(width: 6, height: 6)
                    Text(lf("hog_ai.studio.attachment_bytes_label", attachStr, Int64(finding.attachmentCount)))
                        .plumeFont(PlumeTypography.timestamp)
                        .foregroundStyle(palette.inkTertiary)
                        .monospacedDigit()
                }
            }
        }
    }

    // MARK: - Tab 2: Heaviest Sender Governance

    private var senderGovernanceBody: some View {
        Group {
            if activeReport.senderAdvices.isEmpty {
                emptyPlaceholder(text: l("hog_ai.studio.empty_senders"))
            } else {
                ScrollView {
                    VStack(alignment: .leading, spacing: PlumeMetrics.space3) {
                        ForEach(activeReport.senderAdvices) { advice in
                            senderAdviceCard(advice)
                        }
                    }
                    .padding(PlumeMetrics.space4)
                }
            }
        }
    }

    private func senderAdviceCard(_ advice: StorageHogSenderAdvice) -> some View {
        let (fg, bg) = policyColors(advice.policy)
        let bytesStr = StorageSpaceHogsReport.formattedBytes(advice.totalBytes, localeCode: localeCode)

        return PlumeGlassCard(
            cornerRadius: PlumeMetrics.radiusMd,
            padding: EdgeInsets(top: 12, leading: 14, bottom: 12, trailing: 14),
            elevation: .card,
            accentBarColor: fg
        ) {
            VStack(alignment: .leading, spacing: PlumeMetrics.space2) {
                HStack(alignment: .top, spacing: PlumeMetrics.space2) {
                    VStack(alignment: .leading, spacing: 2) {
                        Text(advice.senderDisplay)
                            .plumeFont(PlumeTypography.callout)
                            .fontWeight(.semibold)
                            .foregroundStyle(palette.inkPrimary)
                        Text(advice.senderAddress)
                            .plumeFont(PlumeTypography.timestamp)
                            .foregroundStyle(palette.inkTertiary)
                        Text(lf("hog_ai.studio.sender_meta", Int64(advice.messageCount), Int64(advice.attachmentCount), bytesStr))
                            .plumeFont(PlumeTypography.caption)
                            .foregroundStyle(palette.inkSecondary)
                            .monospacedDigit()
                    }
                    Spacer(minLength: 8)
                    Label(advice.policy.localizedTitle(localeCode: localeCode), systemImage: advice.policy.systemImage)
                        .font(.system(size: 10.5, weight: .semibold))
                        .foregroundStyle(fg)
                        .padding(.horizontal, 8)
                        .padding(.vertical, 3)
                        .background(Capsule(style: .continuous).fill(bg))
                        .fixedSize(horizontal: true, vertical: false)
                }

                VStack(alignment: .leading, spacing: 4) {
                    Text(advice.adviceTitle)
                        .plumeFont(PlumeTypography.caption)
                        .fontWeight(.semibold)
                        .foregroundStyle(palette.inkPrimary)
                    Text(advice.rationale)
                        .plumeFont(PlumeTypography.caption)
                        .foregroundStyle(palette.inkSecondary)
                    HStack(spacing: 4) {
                        Text(l("hog_ai.studio.sender_rule_prefix"))
                            .plumeFont(PlumeTypography.timestamp)
                            .fontWeight(.semibold)
                            .foregroundStyle(fg)
                        Text(advice.suggestedRuleNote)
                            .plumeFont(PlumeTypography.timestamp)
                            .foregroundStyle(palette.inkPrimary)
                    }
                }
                .padding(.horizontal, 9)
                .padding(.vertical, 6)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm).fill(palette.surfaceSubtle.opacity(0.65)))
            }
        }
    }

    // MARK: - Tab 3: 7-Language Brief & Teammate Archive Notice

    private var bilingualBriefBody: some View {
        VStack(alignment: .leading, spacing: PlumeMetrics.space3) {
            HStack(spacing: PlumeMetrics.space2) {
                Text(l("hog_ai.brief.language_label"))
                    .plumeFont(PlumeTypography.caption)
                    .fontWeight(.semibold)
                    .foregroundStyle(palette.inkSecondary)

                Menu {
                    ForEach(StorageHogExportLanguage.allCases) { lang in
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
                    .padding(.horizontal, 9)
                    .padding(.vertical, 5)
                    .background(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm).fill(palette.surfaceCard))
                    .overlay(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm).strokeBorder(palette.borderSubtle, lineWidth: 1))
                }
                .menuStyle(.borderlessButton)
                .fixedSize(horizontal: true, vertical: false)

                let glossaryCount = TranslationGlossaryStore.shared.enabledCount
                if glossaryCount > 0 {
                    Text(lf("hog_ai.brief.glossary_badge", Int64(glossaryCount)))
                        .font(.system(size: 10.5, weight: .medium))
                        .foregroundStyle(palette.accentAi)
                        .padding(.horizontal, 8)
                        .padding(.vertical, 3)
                        .background(Capsule(style: .continuous).fill(palette.accentAiSoft))
                }

                Spacer(minLength: 6)

                if isAiLive {
                    PlumeSubtlePillButton(
                        title: l(isTranslatingBrief ? "hog_ai.brief.translating" : "hog_ai.brief.translate_ai"),
                        systemImage: "sparkles",
                        prominentTint: palette.accentAi,
                        horizontalPadding: 9,
                        isLoading: isTranslatingBrief
                    ) { Task { await translateBriefWithAi() } }
                    .fixedSize(horizontal: true, vertical: false)
                }

                Button { copyMarkdownBrief() } label: {
                    Label(l(copiedBrief ? "hog_ai.brief.copied_markdown" : "hog_ai.brief.copy_markdown"), systemImage: copiedBrief ? "checkmark" : "doc.on.doc")
                }
                .buttonStyle(SettingsActionButtonStyle(variant: .primary, compact: true))
                .fixedSize(horizontal: true, vertical: false)
            }

            ScrollView {
                Text(currentExportMarkdown)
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
            let sizeStr = StorageSpaceHogsReport.formattedBytes(selectedReclaimableBytes, localeCode: localeCode)
            Text(lf("hog_ai.studio.evict_selected_cta", Int64(selectedEvictIds.count), sizeStr))
                .plumeFont(PlumeTypography.caption)
                .fontWeight(.medium)
                .foregroundStyle(palette.inkSecondary)
                .monospacedDigit()

            Spacer(minLength: 8)

            Button { showEvictSelectedConfirm = true } label: {
                HStack(spacing: 5) {
                    if isEvicting { ProgressView().controlSize(.mini) }
                    else { Image(systemName: "checkmark.shield.fill").font(.system(size: 11)) }
                    Text(lf("hog_ai.studio.evict_selected_cta", Int64(selectedEvictIds.count), sizeStr))
                }
            }
            .buttonStyle(SettingsActionButtonStyle(variant: .primary))
            .disabled(selectedEvictIds.isEmpty || isEvicting || evictingSingleId != nil)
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

    private func verdictColors(_ verdict: StorageHogRetentionVerdict) -> (Color, Color) {
        switch verdict {
        case .safeToEvictNow: (palette.accentSuccess, palette.accentSuccessSoft)
        case .archiveBeforeEvict: (palette.accentOtp, palette.accentOtpSoft)
        case .keepOfflineCritical: (palette.accentDanger, palette.accentDangerSoft)
        case .reviewLargeAttachments: (palette.accentWarning, palette.accentWarningSoft)
        }
    }

    private func policyColors(_ policy: StorageHogSenderPolicy) -> (Color, Color) {
        switch policy {
        case .autoEvictNewsletter: (palette.accentSuccess, palette.accentSuccessSoft)
        case .archiveAttachmentsFirst: (palette.accentOtp, palette.accentOtpSoft)
        case .keepVipOffline: (palette.accentDanger, palette.accentDangerSoft)
        case .reviewRetentionRule: (palette.accentWarning, palette.accentWarningSoft)
        }
    }

    private func seedSelectionIfNeeded(forceReset: Bool = false) {
        if hasSeededSelection && !forceReset { return }
        hasSeededSelection = true
        selectedEvictIds = Set(activeReport.findings.filter { $0.verdict == .safeToEvictNow }.map(\.messageId))
    }

    private func copyMarkdownBrief() {
        #if canImport(AppKit)
        NSPasteboard.general.clearContents()
        NSPasteboard.general.setString(currentExportMarkdown, forType: .string)
        #endif
        copiedBrief = true
        store.showActionToast(l("hog_ai.brief.toast_copied"))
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
        let baseMarkdown = StorageSpaceHogsAiEngine.renderExportMarkdown(
            report: activeReport,
            language: exportLanguage,
            selectedEvictIds: selectedEvictIds
        )
        do {
            let res = try await store.client.aiTranslateText(
                subject: "Plume Mail Storage Space Hogs Retention Brief",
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
