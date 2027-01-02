import AppKit
import PlumeAppCore
import PlumeClient
import PlumeModels
import PlumeTriageKit
import SwiftUI

/// Multi-Select AI Batch Intelligence card mounted inside `MultiSelectBatchWorkbenchView`.
/// Provides 4 analysis lenses, cross-language output selector, grounded headline & findings,
/// clickable structured comparison matrix, and executable P0/P1/P2 triage actions.
package struct MultiSelectAiBatchCardView: View {
    @Bindable package var store: AppStore
    package let targets: [MessageSummary]

    @Environment(\.plumePalette) var palette
    @Environment(\.accessibilityReduceMotion) var reduceMotion

    @State var selectedLens: MultiSelectAiLens = .executiveBrief
    @State var outputLanguageOption: MultiSelectAiOutputLanguageOption = .auto
    @State var report: MultiSelectAiBatchReport? = nil
    @State var isAnalyzing: Bool = false
    @State var errorMessage: String? = nil
    @State var analyzeTask: Task<Void, Never>? = nil
    @State private var hoveredRowId: String? = nil
    @State private var hoveredTriageId: String? = nil
    @State private var isApplyingAction: Bool = false
    @State private var copiedReport: Bool = false
    @State private var copiedResetTask: Task<Void, Never>? = nil
    @State var expandedComparisonIds: Set<String> = []
    @State var loadedBodyByMessageId: [String: String] = [:]
    @State var loadingBodyIds: Set<String> = []
    @State var copiedOriginalMessageId: String? = nil
    @State var copiedOriginalResetTask: Task<Void, Never>? = nil

    package init(store: AppStore, targets: [MessageSummary]) {
        self.store = store
        self.targets = targets
    }

    var localeCode: String { store.effectiveLocaleCode }
    var selectionFingerprint: String { MultiSelectAiBatchEngine.selectionFingerprint(for: targets) }
    private var activeReport: MultiSelectAiBatchReport? {
        guard let report, report.selectionFingerprint == selectionFingerprint else { return nil }
        return report
    }
    var messageById: [String: MessageSummary] {
        Dictionary(uniqueKeysWithValues: targets.map { ($0.id, $0) })
    }

    package var body: some View {
        PlumeGlassCard(
            cornerRadius: PlumeMetrics.radiusMd,
            padding: EdgeInsets(
                top: PlumeMetrics.space4, leading: PlumeMetrics.space4,
                bottom: PlumeMetrics.space4, trailing: PlumeMetrics.space4
            ),
            elevation: .card,
            accentBarColor: palette.accentAi,
            tint: palette.accentAi
        ) {
            VStack(alignment: .leading, spacing: PlumeMetrics.space3) {
                headerRow
                lensChipStrip
                if let errorMessage { errorBanner(errorMessage) }
                if shouldShowStreamBanner {
                    MultiSelectBatchStreamBannerView(
                        hub: streamHub,
                        lens: activeStreamLens,
                        hasCompletedReport: activeReport != nil,
                        localeCode: localeCode
                    ) {
                        stopStreamingAnalysis()
                    }
                }
                if let current = activeReport {
                    reportContent(current)
                } else if isAnalyzing && !shouldShowStreamBanner {
                    loadingPlaceholderRow
                } else if !shouldShowStreamBanner {
                    idleHintRow
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .onChange(of: streamHub.completedResult) { _, newValue in
            handleStreamCompletionChange(newValue)
        }
        .onChange(of: streamHub.errorMessage) { _, newError in
            handleStreamErrorChange(newError)
        }
        .onChange(of: streamHub.isStreaming) { _, streaming in
            handleStreamActiveChange(streaming)
        }
        .onChange(of: selectionFingerprint) { _, _ in
            resetStreamOnSelectionChange()
            isAnalyzing = false
            report = nil
            errorMessage = nil
            expandedComparisonIds = []
            loadedBodyByMessageId = [:]
            loadingBodyIds = []
            copiedOriginalMessageId = nil
            copiedOriginalResetTask?.cancel()
            copiedOriginalResetTask = nil
        }
        .onDisappear {
            cancelStreamOnDisappear()
            copiedResetTask?.cancel()
            copiedResetTask = nil
            copiedOriginalResetTask?.cancel()
            copiedOriginalResetTask = nil
        }
    }

    // MARK: - Header & Control Bar

    private var headerRow: some View {
        HStack(alignment: .top, spacing: PlumeMetrics.space3) {
            ZStack {
                PlumeMetrics.roundedShape(PlumeMetrics.radiusSm)
                    .fill(palette.accentAiSoft)
                    .frame(width: 34, height: 34)
                Image(systemName: "sparkles")
                    .font(.system(size: 15, weight: .semibold))
                    .foregroundStyle(palette.accentAi)
            }

            VStack(alignment: .leading, spacing: 3) {
                HStack(spacing: 6) {
                    Text(l("batch.ai.title"))
                        .plumeFont(PlumeTypography.cardTitle)
                        .foregroundStyle(palette.inkPrimary)

                    if let current = activeReport {
                        if current.cached {
                            metaBadge(l("batch.ai.badge.cached"), icon: "bolt.fill", tint: palette.accentSuccess)
                        }
                        if let fusion = MultiSelectAiBatchEngine.languageFusionLabel(
                            languagesDetected: current.languagesDetected,
                            outputLanguage: current.outputLanguage,
                            localeCode: localeCode
                        ) {
                            metaBadge(fusion, icon: "globe", tint: palette.accentAi)
                        }
                    } else if targets.count > MultiSelectAiBatchEngine.maxBatchSize {
                        metaBadge(
                            lformat("batch.ai.cap_notice", Int64(MultiSelectAiBatchEngine.maxBatchSize), Int64(targets.count)),
                            icon: "info.circle",
                            tint: palette.accentWarning
                        )
                    }
                }

                Text(l("batch.ai.subtitle"))
                    .plumeFont(PlumeTypography.caption)
                    .foregroundStyle(palette.inkSecondary)
                    .fixedSize(horizontal: false, vertical: true)
            }

            Spacer(minLength: PlumeMetrics.space2)

            HStack(spacing: 6) {
                languagePickerMenu
                runAnalysisButton
            }
        }
    }

    private var languagePickerMenu: some View {
        Menu {
            ForEach(MultiSelectAiOutputLanguageOption.allCases) { option in
                Button {
                    let changed = outputLanguageOption != option
                    outputLanguageOption = option
                    if changed && activeReport != nil { triggerStreamingAnalysis(forceRefresh: false) }
                } label: {
                    HStack {
                        Text(option.localizedTitle(localeCode: localeCode))
                        if option == outputLanguageOption { Image(systemName: "checkmark") }
                    }
                }
            }
        } label: {
            HStack(spacing: 4) {
                Image(systemName: "globe")
                    .font(.system(size: 11, weight: .medium))
                    .foregroundStyle(palette.inkSecondary)
                Text(
                    outputLanguageOption == .auto
                        ? l("batch.ai.lang.menu_label")
                        : MultiSelectAiBatchEngine.normalizedLanguageBadge(outputLanguageOption.rawValue)
                )
                .plumeFont(PlumeTypography.caption)
                .fontWeight(.medium)
                .foregroundStyle(palette.inkPrimary)
                Image(systemName: "chevron.down")
                    .font(.system(size: 9, weight: .semibold))
                    .foregroundStyle(palette.inkTertiary)
            }
            .padding(.horizontal, 9)
            .padding(.vertical, 5)
            .background(Capsule().fill(palette.surfaceSubtle))
            .overlay(Capsule().strokeBorder(palette.borderSubtle, lineWidth: 1))
        }
        .menuStyle(.borderlessButton)
        .fixedSize()
        .disabled(isAnalyzing)
    }

    private var runAnalysisButton: some View {
        let hasReport = activeReport != nil
        let title = isAnalyzing
            ? l("batch.ai.action.regenerating")
            : l(hasReport ? "batch.ai.action.regenerate" : "batch.ai.action.analyze")

        return Button {
            triggerStreamingAnalysis(forceRefresh: hasReport)
        } label: {
            HStack(spacing: 5) {
                if isAnalyzing {
                    ProgressView().controlSize(.mini).scaleEffect(0.72).frame(width: 12, height: 12)
                } else {
                    Image(systemName: hasReport ? "arrow.clockwise" : "sparkles")
                        .font(.system(size: 11, weight: .semibold))
                }
                Text(title).plumeFont(PlumeTypography.caption).fontWeight(.semibold)
            }
            .foregroundStyle(hasReport ? palette.accentAi : palette.inkOnAccent)
            .padding(.horizontal, 11)
            .padding(.vertical, 5.5)
            .background(Capsule().fill(hasReport ? palette.accentAiSoft : palette.accentAi))
            .overlay(Capsule().strokeBorder(hasReport ? palette.accentAi.opacity(0.35) : .clear, lineWidth: 1))
        }
        .buttonStyle(PlumePressButtonStyle())
        .disabled(isAnalyzing || targets.isEmpty)
    }

    // MARK: - Lenses & Status Banners

    private var lensChipStrip: some View {
        PlumeFlowLayout(horizontalSpacing: 6, verticalSpacing: 6) {
            ForEach(MultiSelectAiLens.allCases) { lens in
                let isSelected = selectedLens == lens
                Button {
                    let changed = selectedLens != lens
                    PlumeMotion.perform(PlumeMotion.snappy, reduceMotion: reduceMotion) { selectedLens = lens }
                    if changed && activeReport != nil { triggerStreamingAnalysis(forceRefresh: false) }
                } label: {
                    HStack(spacing: 5) {
                        Image(systemName: lens.systemImage)
                            .font(.system(size: 11, weight: .semibold))
                            .foregroundStyle(isSelected ? palette.accentAi : palette.inkSecondary)
                        Text(lens.localizedTitle(localeCode: localeCode))
                            .plumeFont(PlumeTypography.caption)
                            .fontWeight(isSelected ? .semibold : .medium)
                            .foregroundStyle(isSelected ? palette.inkPrimary : palette.inkSecondary)
                    }
                    .padding(.horizontal, 10)
                    .padding(.vertical, 5)
                    .background(Capsule().fill(isSelected ? palette.accentAiSoft : palette.surfaceSubtle))
                    .overlay(Capsule().strokeBorder(isSelected ? palette.accentAi.opacity(0.45) : palette.borderSubtle, lineWidth: 1))
                }
                .buttonStyle(PlumePressButtonStyle())
                .disabled(isAnalyzing)
            }
        }
    }

    private var idleHintRow: some View {
        HStack(spacing: 8) {
            Image(systemName: selectedLens.systemImage)
                .font(.system(size: 12))
                .foregroundStyle(palette.accentAi)
            Text(selectedLens.localizedHint(count: min(targets.count, MultiSelectAiBatchEngine.maxBatchSize), localeCode: localeCode))
                .plumeFont(PlumeTypography.callout)
                .foregroundStyle(palette.inkSecondary)
                .fixedSize(horizontal: false, vertical: true)
        }
        .padding(.horizontal, 11)
        .padding(.vertical, 9)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm).fill(palette.surfaceSubtle))
    }

    private var loadingPlaceholderRow: some View {
        HStack(spacing: 10) {
            ProgressView().controlSize(.small)
            Text(l("batch.ai.action.regenerating"))
                .plumeFont(PlumeTypography.callout)
                .foregroundStyle(palette.inkSecondary)
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 12)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm).fill(palette.surfaceSubtle))
    }

    private func errorBanner(_ message: String) -> some View {
        HStack(alignment: .top, spacing: 8) {
            Image(systemName: "exclamationmark.triangle.fill")
                .font(.system(size: 12.5))
                .foregroundStyle(palette.accentDanger)
                .padding(.top, 1)
            Text(message)
                .plumeFont(PlumeTypography.caption)
                .foregroundStyle(palette.inkPrimary)
                .fixedSize(horizontal: false, vertical: true)
        }
        .padding(.horizontal, 11)
        .padding(.vertical, 8)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm).fill(palette.accentDangerSoft))
        .overlay(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm).strokeBorder(palette.accentDanger.opacity(0.35), lineWidth: 1))
    }

    // MARK: - Synthesis Report Content

    @ViewBuilder
    private func reportContent(_ current: MultiSelectAiBatchReport) -> some View {
        let buckets = MultiSelectAiBatchEngine.priorityBuckets(for: current, in: targets)
        VStack(alignment: .leading, spacing: PlumeMetrics.space3) {
            headlineBox(current.headline)
            if !current.keyFindings.isEmpty { findingsSection(current.keyFindings) }
            if !current.comparisonRows.isEmpty { comparisonMatrixSection(current.comparisonRows) }
            if !current.triageItems.isEmpty { triageSection(current, buckets: buckets) }
        }
    }

    private func headlineBox(_ headline: String) -> some View {
        HStack(alignment: .top, spacing: 9) {
            Image(systemName: "text.quote")
                .font(.system(size: 13, weight: .semibold))
                .foregroundStyle(palette.accentAi)
                .padding(.top, 2)
            Text(headline)
                .plumeFont(PlumeTypography.body)
                .fontWeight(.medium)
                .foregroundStyle(palette.inkPrimary)
                .fixedSize(horizontal: false, vertical: true)
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 10)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm).fill(palette.accentAiSoft))
        .overlay(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm).strokeBorder(palette.accentAi.opacity(0.28), lineWidth: 1))
    }

    private func findingsSection(_ findings: [String]) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(l("batch.ai.section.findings"))
                .plumeFont(PlumeTypography.sectionHeader)
                .foregroundStyle(palette.inkTertiary)
            VStack(alignment: .leading, spacing: 5) {
                ForEach(Array(findings.enumerated()), id: \.offset) { _, finding in
                    HStack(alignment: .top, spacing: 7) {
                        Circle().fill(palette.accentAi).frame(width: 5, height: 5).padding(.top, 6)
                        Text(finding)
                            .plumeFont(PlumeTypography.callout)
                            .foregroundStyle(palette.inkPrimary)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                }
            }
        }
    }

    private func comparisonMatrixSection(_ rows: [MultiSelectAiFactRow]) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack(alignment: .firstTextBaseline) {
                Text(l("batch.ai.section.comparison"))
                    .plumeFont(PlumeTypography.sectionHeader)
                    .foregroundStyle(palette.inkTertiary)
                Spacer(minLength: 8)
                Text(l("batch.ai.section.comparison_hint"))
                    .plumeFont(PlumeTypography.caption)
                    .foregroundStyle(palette.inkTertiary)
            }
            listContainer {
                ForEach(Array(rows.enumerated()), id: \.element.id) { index, row in
                    comparisonRowView(row)
                    if index < rows.count - 1 {
                        Rectangle().fill(palette.borderSubtle).frame(height: 1)
                    }
                }
            }
        }
    }

    private func comparisonRowView(_ row: MultiSelectAiFactRow) -> some View {
        let isHovered = hoveredRowId == row.messageId
        let isExpanded = expandedComparisonIds.contains(row.messageId)
        let langBadge = MultiSelectAiBatchEngine.normalizedLanguageBadge(row.detectedLanguage)

        return VStack(spacing: 0) {
            HStack(alignment: .top, spacing: 6) {
                Button {
                    Task { await store.openMessageById(row.messageId) }
                } label: {
                    HStack(alignment: .top, spacing: 9) {
                        VStack(alignment: .leading, spacing: 3) {
                            HStack(spacing: 6) {
                                Text(row.sender)
                                    .plumeFont(PlumeTypography.caption)
                                    .fontWeight(.semibold)
                                    .foregroundStyle(palette.inkPrimary)
                                    .lineLimit(1)
                                Text(langBadge)
                                    .font(.system(size: 9.5, weight: .bold, design: .monospaced))
                                    .foregroundStyle(palette.accentPrimary)
                                    .padding(.horizontal, 5)
                                    .padding(.vertical, 1.5)
                                    .background(Capsule().fill(palette.accentPrimarySoft))
                                Spacer(minLength: 4)
                                if !row.keyValue.isEmpty && row.keyValue != "—" {
                                    Text(row.keyValue)
                                        .plumeFont(PlumeTypography.caption)
                                        .fontWeight(.semibold)
                                        .foregroundStyle(palette.accentAi)
                                        .padding(.horizontal, 7)
                                        .padding(.vertical, 2)
                                        .background(Capsule().fill(palette.accentAiSoft))
                                        .lineLimit(1)
                                }
                            }
                            Text(row.topic)
                                .plumeFont(PlumeTypography.rowSubjectUnread)
                                .foregroundStyle(palette.inkPrimary)
                                .lineLimit(1)
                            if !row.translatedSummary.isEmpty {
                                Text(row.translatedSummary)
                                    .plumeFont(PlumeTypography.caption)
                                    .foregroundStyle(palette.inkSecondary)
                                    .lineLimit(2)
                                    .fixedSize(horizontal: false, vertical: true)
                            }
                        }
                        Image(systemName: "arrow.up.right")
                            .font(.system(size: 10, weight: .semibold))
                            .foregroundStyle(isHovered ? palette.accentPrimary : palette.inkTertiary)
                            .padding(.top, 3)
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .help(l("batch.ai.open_row_help"))

                PlumeIconButton(
                    systemImage: isExpanded ? "chevron.up" : "chevron.down",
                    isActive: isExpanded,
                    activeTint: palette.accentAi,
                    size: 24,
                    iconSize: 10.5,
                    helpText: l(isExpanded ? "batch.ai.drawer.collapse" : "batch.ai.drawer.expand"),
                    accessibilityLabelText: l(isExpanded ? "batch.ai.drawer.collapse" : "batch.ai.drawer.expand")
                ) {
                    toggleComparisonDrawer(for: row.messageId)
                }
                .padding(.top, 1)
            }
            .padding(.horizontal, 10)
            .padding(.vertical, 8)
            .background(isHovered || isExpanded ? palette.surfaceHover : Color.clear)
            .onHover { hovering in hoveredRowId = hovering ? row.messageId : nil }

            if isExpanded {
                comparisonBodyDrawer(for: row)
                    .transition(PlumeMotion.revealTransition(edge: .top, reduceMotion: reduceMotion))
            }
        }
    }

    // MARK: - Smart Priority Triage & Execution Bar

    private func triageSection(_ current: MultiSelectAiBatchReport, buckets: MultiSelectAiPriorityBuckets) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(alignment: .center, spacing: 6) {
                Text(l("batch.ai.section.triage"))
                    .plumeFont(PlumeTypography.sectionHeader)
                    .foregroundStyle(palette.inkTertiary)
                Spacer(minLength: 8)
                prioritySummaryPill(.p0, count: buckets.p0Count)
                prioritySummaryPill(.p1, count: buckets.p1Count)
                prioritySummaryPill(.p2, count: buckets.p2Count)
            }
            listContainer {
                ForEach(Array(current.triageItems.enumerated()), id: \.element.id) { index, item in
                    triageItemRow(item)
                    if index < current.triageItems.count - 1 {
                        Rectangle().fill(palette.borderSubtle).frame(height: 1)
                    }
                }
            }
            triageExecutionBar(current, buckets: buckets)
        }
    }

    private func triageItemRow(_ item: MultiSelectAiTriageItem) -> some View {
        let msg = messageById[item.messageId]
        let sender = msg?.from.displayLabel ?? item.messageId
        let rawSubject = msg?.subject.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        let subject = rawSubject.isEmpty ? l("batch.ai.no_subject") : rawSubject
        let isHovered = hoveredTriageId == item.messageId
        let tint = priorityTint(item.priority)

        return Button {
            Task { await store.openMessageById(item.messageId) }
        } label: {
            HStack(alignment: .top, spacing: 8) {
                Text(item.priority.badgeCode)
                    .font(.system(size: 10, weight: .bold, design: .monospaced))
                    .foregroundStyle(tint)
                    .padding(.horizontal, 6)
                    .padding(.vertical, 2)
                    .background(Capsule().fill(tint.opacity(palette.isDark ? 0.22 : 0.13)))
                    .padding(.top, 1)

                VStack(alignment: .leading, spacing: 2) {
                    HStack(spacing: 6) {
                        Text(sender)
                            .plumeFont(PlumeTypography.caption)
                            .fontWeight(.semibold)
                            .foregroundStyle(palette.inkPrimary)
                            .lineLimit(1)
                        Text("·").foregroundStyle(palette.inkTertiary)
                        Text(subject)
                            .plumeFont(PlumeTypography.caption)
                            .foregroundStyle(palette.inkSecondary)
                            .lineLimit(1)
                    }
                    Text(item.reason)
                        .plumeFont(PlumeTypography.caption)
                        .foregroundStyle(palette.inkTertiary)
                        .lineLimit(2)
                        .fixedSize(horizontal: false, vertical: true)
                }

                Spacer(minLength: 4)

                Label(
                    item.recommendedAction.localizedLabel(localeCode: localeCode),
                    systemImage: item.recommendedAction.systemImage
                )
                .font(.system(size: 10.5, weight: .medium))
                .foregroundStyle(palette.inkSecondary)
                .padding(.horizontal, 7)
                .padding(.vertical, 3)
                .background(Capsule().fill(palette.surfaceCard))
                .overlay(Capsule().strokeBorder(palette.borderSubtle, lineWidth: 1))
            }
            .padding(.horizontal, 10)
            .padding(.vertical, 7)
            .background(isHovered ? palette.surfaceHover : Color.clear)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .help(l("batch.ai.open_row_help"))
        .onHover { hovering in hoveredTriageId = hovering ? item.messageId : nil }
    }

    private func triageExecutionBar(_ current: MultiSelectAiBatchReport, buckets: MultiSelectAiPriorityBuckets) -> some View {
        PlumeFlowLayout(horizontalSpacing: 6, verticalSpacing: 6) {
            if buckets.p0Count > 0 {
                let unstarred = buckets.unstarredP0Messages
                let allStarred = unstarred.isEmpty
                PlumeSubtlePillButton(
                    title: allStarred
                        ? l("batch.ai.exec.p0_all_starred")
                        : lformat("batch.ai.exec.star_p0", Int64(unstarred.count)),
                    systemImage: allStarred ? "checkmark.circle.fill" : "star.fill",
                    prominentTint: allStarred ? palette.accentSuccess : palette.accentStar,
                    isDisabled: allStarred || isApplyingAction
                ) { Task { await starUnstarredP0(unstarred) } }
            }

            if buckets.p2Count > 0 {
                PlumeSubtlePillButton(
                    title: lformat("batch.ai.exec.archive_p2", Int64(buckets.p2Count)),
                    systemImage: "archivebox",
                    prominentTint: palette.accentPrimary,
                    isDisabled: isApplyingAction
                ) {
                    let snapshot = buckets.p2Messages
                    Task { await archiveLowPriorityP2(snapshot) }
                }
            }

            if !buckets.highPriorityMessages.isEmpty && buckets.highPriorityMessages.count < targets.count {
                PlumeSubtlePillButton(
                    title: lformat("batch.ai.exec.keep_high", Int64(buckets.highPriorityMessages.count)),
                    systemImage: "line.3.horizontal.decrease.circle",
                    isDisabled: isApplyingAction
                ) { narrowSelectionToHighPriority(buckets.highPriorityMessages) }
            }

            PlumeSubtlePillButton(
                title: l(copiedReport ? "batch.ai.exec.copied_md" : "batch.ai.exec.copy_md"),
                systemImage: copiedReport ? "checkmark" : "doc.on.doc",
                prominentTint: copiedReport ? palette.accentSuccess : nil
            ) { copyAiMarkdownReport(current) }
        }
    }

    // MARK: - Shared Styling Helpers

    private func listContainer<Content: View>(@ViewBuilder content: () -> Content) -> some View {
        let shape = PlumeMetrics.roundedShape(PlumeMetrics.radiusSm)
        return VStack(spacing: 0, content: content)
            .background(shape.fill(palette.surfaceSubtle))
            .overlay(shape.strokeBorder(palette.borderSubtle, lineWidth: 1))
            .clipShape(shape)
    }

    private func metaBadge(_ text: String, icon: String, tint: Color) -> some View {
        HStack(spacing: 4) {
            Image(systemName: icon).font(.system(size: 9.5, weight: .semibold)).foregroundStyle(tint)
            Text(text).font(.system(size: 10.5, weight: .medium)).foregroundStyle(tint).lineLimit(1)
        }
        .padding(.horizontal, 7)
        .padding(.vertical, 2.5)
        .background(Capsule().fill(tint.opacity(palette.isDark ? 0.18 : 0.11)))
    }

    private func prioritySummaryPill(_ priority: MultiSelectAiPriority, count: Int) -> some View {
        let tint = priorityTint(priority)
        return Text(lformat("batch.ai.priority.pill", priority.badgeCode, Int64(count)))
            .font(.system(size: 10.5, weight: .semibold, design: .monospaced))
            .foregroundStyle(count > 0 ? tint : palette.inkTertiary)
            .padding(.horizontal, 7)
            .padding(.vertical, 2.5)
            .background(Capsule().fill(count > 0 ? tint.opacity(palette.isDark ? 0.18 : 0.12) : palette.surfaceSubtle))
    }

    private func priorityTint(_ priority: MultiSelectAiPriority) -> Color {
        switch priority {
        case .p0: palette.accentDanger
        case .p1: palette.accentWarning
        case .p2: palette.inkSecondary
        }
    }

    // MARK: - Batch Execution Actions

    private func starUnstarredP0(_ unstarred: [MessageSummary]) async {
        guard !unstarred.isEmpty, !isApplyingAction else { return }
        isApplyingAction = true
        defer { isApplyingAction = false }
        await store.toggleStar(unstarred)
        store.showActionToast(lformat("batch.ai.toast.starred_p0", Int64(unstarred.count)))
    }

    private func archiveLowPriorityP2(_ messages: [MessageSummary]) async {
        guard !messages.isEmpty, !isApplyingAction else { return }
        isApplyingAction = true
        defer { isApplyingAction = false }
        if await store.archiveMessages(messages) {
            store.showActionToast(lformat("batch.ai.toast.archived_p2", Int64(messages.count)))
        }
    }

    private func narrowSelectionToHighPriority(_ highPriority: [MessageSummary]) {
        guard !highPriority.isEmpty else { return }
        PlumeMotion.perform(PlumeMotion.snappy, reduceMotion: reduceMotion) {
            if highPriority.count == 1, let only = highPriority.first {
                store.selectSingleMessage(only.id)
            } else {
                store.selectedMessageIds = Set(highPriority.map(\.id))
            }
        }
        store.showActionToast(lformat("batch.ai.toast.narrowed_high", Int64(highPriority.count)))
    }

    private func copyAiMarkdownReport(_ current: MultiSelectAiBatchReport) {
        let markdown = MultiSelectAiBatchEngine.buildMarkdownReport(
            report: current, targets: targets, localeCode: localeCode
        )
        let pasteboard = NSPasteboard.general
        pasteboard.clearContents()
        pasteboard.setString(markdown, forType: .string)

        store.showActionToast(l("batch.ai.toast.copied_md"))
        copiedResetTask?.cancel()
        PlumeMotion.perform(PlumeMotion.snappy, reduceMotion: reduceMotion) { copiedReport = true }
        copiedResetTask = Task { @MainActor in
            try? await Task.sleep(for: .seconds(2))
            guard !Task.isCancelled else { return }
            PlumeMotion.perform(PlumeMotion.snappy, reduceMotion: reduceMotion) { copiedReport = false }
        }
    }

    func l(_ key: String) -> String {
        MultiSelectAiBatchL10n.string(key, localeCode: localeCode)
    }

    func lformat(_ key: String, _ arguments: CVarArg...) -> String {
        let template = MultiSelectAiBatchL10n.string(key, localeCode: localeCode)
        return String(format: template, locale: Locale(identifier: localeCode), arguments: arguments)
    }
}
