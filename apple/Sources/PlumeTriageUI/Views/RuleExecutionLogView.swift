import AppKit
import PlumeModels
import PlumeAppCore
import PlumeTriageKit
import SwiftUI

// MARK: - Smart Mail Rules Execution Audit Log & Activity Studio

package struct RuleExecutionLogView: View {
    @Bindable package var store: AppStore

    @Environment(\.plumePalette) var palette
    @Environment(\.accessibilityReduceMotion) var reduceMotion

    @State var entries: [RuleExecutionLogEntry] = []
    @State var hitStats: [RuleHitStat] = []
    @State private var isLoading: Bool = false
    @State private var isClearing: Bool = false
    @State var errorMessage: String? = nil
    @State var statusMessage: String? = nil
    @State var selectedRuleId: String = ""
    @State private var triggerFilter: RuleAuditTriggerFilter = .all
    @State private var searchText: String = ""
    @State private var copiedEntryId: String? = nil
    @State private var showClearConfirm: Bool = false
    @State private var clearResetTask: Task<Void, Never>? = nil

    @State var showAiDrawer: Bool = false
    @State var showAiStudio: Bool = false
    @State var aiReport: RuleAuditAiReport? = nil
    @State var isRunningAiForensics: Bool = false
    @State var aiError: String? = nil
    @State var aiForensicsTask: Task<Void, Never>? = nil
    @State var applyingPatchIds: Set<String> = []
    @State var appliedPatchIds: Set<String> = []

    var locale: String { store.effectiveLocaleCode }

    private var totalRuleHitCount: UInt64 {
        store.mailRules.reduce(0) { $0 + $1.hitCount }
    }


    package init(
        store: AppStore
    ) {
        self.store = store
    }
    private func t(_ key: String) -> String {
        RuleExecutionLogL10n.string(key, localeCode: locale)
    }

    private func tf(_ key: String, _ args: CVarArg...) -> String {
        let template = t(key)
        return String(format: template, locale: Locale(identifier: locale), arguments: args)
    }

    private var availableRuleOptions: [(id: String, name: String)] {
        var seen = Set<String>()
        var options: [(id: String, name: String)] = []
        for rule in store.mailRules where seen.insert(rule.id).inserted {
            options.append((id: rule.id, name: rule.name))
        }
        for rule in RuleExecutionLogFormatter.distinctRules(from: entries) where seen.insert(rule.id).inserted {
            options.append(rule)
        }
        return options
    }

    private var selectedRuleName: String? {
        guard !selectedRuleId.isEmpty else { return nil }
        return availableRuleOptions.first(where: { $0.id == selectedRuleId })?.name ?? selectedRuleId
    }

    private var filteredEntries: [RuleExecutionLogEntry] {
        RuleExecutionLogFormatter.filterEntries(
            entries,
            ruleId: selectedRuleId.isEmpty ? nil : selectedRuleId,
            triggerFilter: triggerFilter,
            searchText: searchText
        )
    }

    private var hasActiveFilters: Bool {
        !selectedRuleId.isEmpty
            || triggerFilter != .all
            || !searchText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
    }

    package var body: some View {
        let displayed = filteredEntries
        let nowTs = Int64(Date().timeIntervalSince1970)

        VStack(alignment: .leading, spacing: PlumeMetrics.space2) {
            if let err = errorMessage, !err.isEmpty {
                feedbackStrip(
                    text: err,
                    icon: "exclamationmark.triangle.fill",
                    tint: palette.accentDanger,
                    background: palette.accentDangerSoft
                ) {
                    errorMessage = nil
                }
            } else if let status = statusMessage, !status.isEmpty {
                feedbackStrip(
                    text: status,
                    icon: "checkmark.circle.fill",
                    tint: palette.accentSuccess,
                    background: palette.accentSuccessSoft
                ) {
                    statusMessage = nil
                }
            }

            SettingsSectionCard(
                title: t("rule_audit.section.title"),
                footer: t("rule_audit.section.footer"),
                headerAccessory: {
                    headerAccessory(totalCount: displayed.count)
                }
            ) {
                VStack(alignment: .leading, spacing: PlumeMetrics.space3) {
                    if showAiDrawer {
                        aiForensicsDrawerSection
                        SettingsRowDivider()
                    }

                    if !hitStats.isEmpty {
                        topRuleStatsStrip
                    }

                    filterControlsBar

                    SettingsRowDivider()

                    if isLoading && entries.isEmpty {
                        loadingState
                    } else if entries.isEmpty {
                        emptyState(isFiltered: false)
                    } else if displayed.isEmpty {
                        emptyState(isFiltered: true)
                    } else {
                        VStack(spacing: 0) {
                            ForEach(Array(displayed.enumerated()), id: \.element.id) { index, entry in
                                if index > 0 {
                                    SettingsRowDivider()
                                }
                                logEntryRow(entry, nowTs: nowTs)
                                    .padding(.vertical, 6)
                            }
                        }
                    }
                }
            }
        }
        .onAppear {
            Task { await reloadLogs() }
        }
        .onChange(of: totalRuleHitCount) { _, _ in
            Task { await reloadLogs() }
        }
        .onChange(of: locale) { _, _ in
            if showAiDrawer || showAiStudio {
                scheduleAiForensics(forceRefresh: false)
            }
        }
        .onDisappear {
            clearResetTask?.cancel()
            aiForensicsTask?.cancel()
        }
        .sheet(isPresented: $showAiStudio) {
            aiForensicsStudioSheet
        }
        .alert(
            t("rule_audit.confirm_clear.title"),
            isPresented: $showClearConfirm
        ) {
            Button(t("rule_audit.confirm_clear.cancel"), role: .cancel) {}
            Button(t("rule_audit.confirm_clear.confirm"), role: .destructive) {
                Task { await clearLogs() }
            }
        } message: {
            if let ruleName = selectedRuleName {
                Text(tf("rule_audit.confirm_clear.message_rule", ruleName))
            } else {
                Text(tf("rule_audit.confirm_clear.message_all", Int64(entries.count)))
            }
        }
    }

    // MARK: - Header & Strips

    private func headerAccessory(totalCount: Int) -> some View {
        HStack(spacing: PlumeMetrics.space2) {
            let badgeText = totalCount == 1
                ? t("rule_audit.badge.count_one")
                : tf("rule_audit.badge.count_many", Int64(totalCount))
            Text(badgeText)
                .plumeFont(PlumeTypography.timestamp)
                .fontWeight(.medium)
                .foregroundStyle(totalCount > 0 ? palette.accentPrimary : palette.inkSecondary)
                .padding(.horizontal, 7.5)
                .padding(.vertical, 2.5)
                .background(
                    Capsule().fill(totalCount > 0 ? palette.accentPrimarySoft : palette.surfaceSubtle)
                )

            aiForensicsHeaderButton

            Button {
                Task { await reloadLogs() }
            } label: {
                Label(t("rule_audit.action.refresh"), systemImage: "arrow.clockwise")
            }
            .buttonStyle(SettingsActionButtonStyle(variant: .secondary, compact: true))
            .help(t("rule_audit.action.refresh_help"))
            .focusEffectDisabled()
            .disabled(isLoading)

            Button {
                showClearConfirm = true
            } label: {
                Label(t("rule_audit.action.clear"), systemImage: "trash")
            }
            .buttonStyle(SettingsActionButtonStyle(variant: .secondary, compact: true))
            .help(t("rule_audit.action.clear_help"))
            .focusEffectDisabled()
            .disabled(entries.isEmpty || isClearing)
        }
    }

    private var topRuleStatsStrip: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 6) {
                Text(t("rule_audit.stats.label"))
                    .plumeFont(PlumeTypography.timestamp)
                    .foregroundStyle(palette.inkTertiary)

                ForEach(hitStats.prefix(5)) { stat in
                    Button {
                        withAnimation(PlumeMotion.adaptive(PlumeMotion.snappy, reduceMotion: reduceMotion)) {
                            selectedRuleId = (selectedRuleId == stat.ruleId) ? "" : stat.ruleId
                        }
                    } label: {
                        let active = selectedRuleId == stat.ruleId
                        Text(tf("rule_audit.stats.item", stat.ruleName, Int64(stat.hitCountLogged)))
                            .plumeFont(PlumeTypography.timestamp)
                            .fontWeight(.medium)
                            .foregroundStyle(active ? palette.inkOnAccent : palette.inkSecondary)
                            .lineLimit(1)
                            .padding(.horizontal, 8)
                            .padding(.vertical, 3)
                            .background(
                                Capsule().fill(active ? palette.accentPrimary : palette.surfaceSubtle)
                            )
                    }
                    .buttonStyle(.plain)
                    .focusEffectDisabled()
                }
            }
        }
    }

    private var filterControlsBar: some View {
        VStack(alignment: .leading, spacing: PlumeMetrics.space2) {
            HStack(spacing: PlumeMetrics.space2) {
                Picker(t("rule_audit.filter.rule_label"), selection: $selectedRuleId) {
                    Text(t("rule_audit.filter.all_rules")).tag("")
                    ForEach(availableRuleOptions, id: \.id) { option in
                        Text(option.name).tag(option.id)
                    }
                }
                .labelsHidden()
                .pickerStyle(.menu)
                .frame(maxWidth: 210)
                .focusEffectDisabled()

                HStack(spacing: 4) {
                    ForEach(RuleAuditTriggerFilter.allCases) { filter in
                        let isSelected = triggerFilter == filter
                        Button {
                            withAnimation(PlumeMotion.adaptive(PlumeMotion.snappy, reduceMotion: reduceMotion)) {
                                triggerFilter = filter
                            }
                        } label: {
                            Text(filter.localizedLabel(localeCode: locale))
                                .plumeFont(PlumeTypography.caption)
                                .fontWeight(isSelected ? .semibold : .regular)
                                .foregroundStyle(isSelected ? palette.accentPrimary : palette.inkSecondary)
                                .padding(.horizontal, 9)
                                .padding(.vertical, 4)
                                .background(
                                    Capsule().fill(isSelected ? palette.accentPrimarySoft : palette.surfaceSubtle)
                                )
                        }
                        .buttonStyle(.plain)
                        .focusEffectDisabled()
                    }
                }

                Spacer(minLength: 0)
            }

            HStack(spacing: PlumeMetrics.space2) {
                Image(systemName: "magnifyingglass")
                    .font(.system(size: 12, weight: .medium))
                    .foregroundStyle(palette.inkTertiary)

                SettingsInputField(
                    placeholder: t("rule_audit.filter.search_placeholder"),
                    text: $searchText,
                    commitOnBlur: false,
                    onCommit: {}
                )

                if hasActiveFilters {
                    Button(t("rule_audit.action.clear_filters")) {
                        withAnimation(PlumeMotion.adaptive(PlumeMotion.snappy, reduceMotion: reduceMotion)) {
                            selectedRuleId = ""
                            triggerFilter = .all
                            searchText = ""
                        }
                    }
                    .buttonStyle(SettingsActionButtonStyle(variant: .secondary, compact: true))
                    .focusEffectDisabled()
                }
            }
        }
    }

    // MARK: - Timeline Rows

    private func logEntryRow(_ entry: RuleExecutionLogEntry, nowTs: Int64) -> some View {
        let isCopied = copiedEntryId == entry.id
        let displaySubject = entry.messageSubject.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
            ? t("rule_audit.empty.no_subject")
            : entry.messageSubject
        let actionLabels = RuleExecutionLogFormatter.localizedActionLabels(
            from: entry.actionsSummary,
            localeCode: locale
        )

        return HStack(alignment: .top, spacing: PlumeMetrics.space3) {
            triggerIndicator(for: entry.triggerSource)

            VStack(alignment: .leading, spacing: 4) {
                HStack(spacing: 6) {
                    Text(entry.ruleName)
                        .plumeFont(PlumeTypography.timestamp)
                        .fontWeight(.semibold)
                        .foregroundStyle(palette.accentPrimary)
                        .lineLimit(1)
                        .padding(.horizontal, 7)
                        .padding(.vertical, 2)
                        .background(Capsule().fill(palette.accentPrimarySoft))

                    sourceBadge(for: entry.triggerSource)

                    Spacer(minLength: PlumeMetrics.space2)

                    Text(RuleExecutionLogFormatter.relativeTimestamp(
                        executedAtTs: entry.executedAtTs,
                        nowTs: nowTs,
                        localeCode: locale
                    ))
                    .plumeFont(PlumeTypography.timestamp)
                    .foregroundStyle(palette.inkTertiary)
                }

                Text(displaySubject)
                    .plumeFont(PlumeTypography.callout)
                    .fontWeight(.medium)
                    .foregroundStyle(palette.inkPrimary)
                    .lineLimit(1)
                    .truncationMode(.tail)

                HStack(spacing: 6) {
                    if !entry.fromAddr.isEmpty {
                        Text(entry.fromAddr)
                            .plumeFont(PlumeTypography.caption)
                            .foregroundStyle(palette.inkSecondary)
                            .lineLimit(1)
                            .truncationMode(.middle)
                    }

                    Text("·")
                        .plumeFont(PlumeTypography.caption)
                        .foregroundStyle(palette.inkTertiary)

                    Text(entry.accountId)
                        .plumeFont(PlumeTypography.timestamp)
                        .foregroundStyle(palette.inkTertiary)
                        .lineLimit(1)
                }

                if !actionLabels.isEmpty {
                    HStack(spacing: 5) {
                        ForEach(Array(actionLabels.enumerated()), id: \.offset) { _, label in
                            Text(label)
                                .plumeFont(PlumeTypography.timestamp)
                                .foregroundStyle(palette.inkSecondary)
                                .padding(.horizontal, 6.5)
                                .padding(.vertical, 2)
                                .background(
                                    PlumeMetrics.roundedShape(PlumeMetrics.radiusXs)
                                        .fill(palette.surfaceSubtle)
                                )
                        }
                    }
                    .padding(.top, 1)
                }
            }

            PlumeIconButton(
                systemImage: isCopied ? "checkmark" : "doc.on.doc",
                size: 26,
                iconSize: 11,
                helpText: t("rule_audit.action.copy_help")
            ) {
                copySummary(for: entry, nowTs: nowTs)
            }
            .focusEffectDisabled()
            .padding(.top, 2)
        }
    }

    private func triggerIndicator(for source: RuleTriggerSource) -> some View {
        let icon: String
        let tint: Color
        let bg: Color
        switch source {
        case .autoSync:
            icon = "bolt.fill"
            tint = palette.accentAi
            bg = palette.accentAiSoft
        case .manualRun:
            icon = "play.fill"
            tint = palette.accentWarning
            bg = palette.accentWarningSoft
        case .unknown:
            icon = "clock.arrow.circlepath"
            tint = palette.inkSecondary
            bg = palette.surfaceSubtle
        }
        return ZStack {
            PlumeMetrics.roundedShape(PlumeMetrics.radiusXs + 2)
                .fill(bg)
                .frame(width: 24, height: 24)
            Image(systemName: icon)
                .font(.system(size: 10.5, weight: .semibold))
                .foregroundStyle(tint)
        }
        .padding(.top, 2)
    }

    private func sourceBadge(for source: RuleTriggerSource) -> some View {
        let fg: Color
        let bg: Color
        switch source {
        case .autoSync:
            fg = palette.accentAi
            bg = palette.accentAiSoft
        case .manualRun:
            fg = palette.accentWarning
            bg = palette.accentWarningSoft
        case .unknown:
            fg = palette.inkSecondary
            bg = palette.surfaceSubtle
        }
        return Text(source.localizedLabel(localeCode: locale))
            .plumeFont(PlumeTypography.timestamp)
            .fontWeight(.medium)
            .foregroundStyle(fg)
            .padding(.horizontal, 6.5)
            .padding(.vertical, 2)
            .background(Capsule().fill(bg))
    }

    // MARK: - States

    private var loadingState: some View {
        HStack(spacing: PlumeMetrics.space2) {
            ProgressView().controlSize(.small)
            Text(t("rule_audit.loading"))
                .plumeFont(PlumeTypography.caption)
                .foregroundStyle(palette.inkSecondary)
        }
        .frame(maxWidth: .infinity, alignment: .center)
        .padding(.vertical, PlumeMetrics.space4)
    }

    private func emptyState(isFiltered: Bool) -> some View {
        VStack(spacing: PlumeMetrics.space2) {
            ZStack {
                PlumeMetrics.roundedShape(PlumeMetrics.radiusMd)
                    .fill(palette.surfaceSubtle)
                    .frame(width: 40, height: 40)
                Image(systemName: isFiltered ? "line.3.horizontal.decrease.circle" : "clock.arrow.trianglehead.counterclockwise.rotate.90")
                    .font(.system(size: 17, weight: .medium))
                    .foregroundStyle(palette.inkTertiary)
            }

            Text(t(isFiltered ? "rule_audit.empty.filtered_title" : "rule_audit.empty.title"))
                .plumeFont(PlumeTypography.cardTitle)
                .foregroundStyle(palette.inkPrimary)

            Text(t(isFiltered ? "rule_audit.empty.filtered_desc" : "rule_audit.empty.desc"))
                .plumeFont(PlumeTypography.caption)
                .foregroundStyle(palette.inkSecondary)
                .multilineTextAlignment(.center)
                .frame(maxWidth: 380)

            if isFiltered {
                Button(t("rule_audit.action.clear_filters")) {
                    selectedRuleId = ""
                    triggerFilter = .all
                    searchText = ""
                }
                .buttonStyle(SettingsActionButtonStyle(variant: .secondary, compact: true))
                .focusEffectDisabled()
                .padding(.top, 2)
            }
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, PlumeMetrics.space4)
    }

    private func feedbackStrip(
        text: String,
        icon: String,
        tint: Color,
        background: Color,
        onDismiss: @escaping () -> Void
    ) -> some View {
        let shape = PlumeMetrics.roundedShape(PlumeMetrics.radiusSm)
        return HStack(spacing: PlumeMetrics.space2) {
            Image(systemName: icon)
                .font(.system(size: 12.5, weight: .semibold))
                .foregroundStyle(tint)
            Text(text)
                .plumeFont(PlumeTypography.caption)
                .foregroundStyle(palette.inkPrimary)
                .fixedSize(horizontal: false, vertical: true)
            Spacer(minLength: PlumeMetrics.space2)
            Button(action: onDismiss) {
                Image(systemName: "xmark")
                    .font(.system(size: 10, weight: .semibold))
                    .foregroundStyle(palette.inkSecondary)
                    .frame(width: 20, height: 20)
            }
            .buttonStyle(.plain)
            .focusEffectDisabled()
        }
        .padding(.horizontal, PlumeMetrics.space3)
        .padding(.vertical, PlumeMetrics.space2)
        .background(shape.fill(background))
        .overlay(shape.strokeBorder(tint.opacity(0.28), lineWidth: 1))
    }

    // MARK: - Actions

    @MainActor
    private func reloadLogs() async {
        isLoading = true
        defer { isLoading = false }
        do {
            async let logsTask = store.client.listRuleAuditLog(limit: 150)
            async let statsTask = store.client.listRuleHitStats()
            let (loadedLogs, loadedStats) = try await (logsTask, statsTask)
            entries = loadedLogs
            hitStats = loadedStats
            errorMessage = nil
        } catch {
            errorMessage = tf("rule_audit.error.load_failed", error.localizedDescription)
        }
    }

    @MainActor
    private func clearLogs() async {
        isClearing = true
        defer { isClearing = false }
        let targetRuleId = selectedRuleId.isEmpty ? nil : selectedRuleId
        do {
            let result = try await store.client.clearRuleAuditLog(ruleId: targetRuleId)
            statusMessage = result.deletedCount == 1
                ? t("rule_audit.status.cleared_one")
                : tf("rule_audit.status.cleared_many", Int64(result.deletedCount))
            errorMessage = nil
            if targetRuleId != nil {
                selectedRuleId = ""
            }
            await reloadLogs()
        } catch {
            errorMessage = tf("rule_audit.error.clear_failed", error.localizedDescription)
        }
    }

    private func copySummary(for entry: RuleExecutionLogEntry, nowTs: Int64) {
        let text = RuleExecutionLogFormatter.clipboardSummary(
            for: entry,
            nowTs: nowTs,
            localeCode: locale
        )
        NSPasteboard.general.clearContents()
        NSPasteboard.general.setString(text, forType: .string)
        copiedEntryId = entry.id
        statusMessage = t("rule_audit.action.copied")
        clearResetTask?.cancel()
        clearResetTask = Task { @MainActor in
            try? await Task.sleep(for: .milliseconds(1_600))
            if !Task.isCancelled && copiedEntryId == entry.id {
                copiedEntryId = nil
            }
        }
    }
}
