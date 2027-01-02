import AppKit
import PlumeAppCore
import PlumeClient
import PlumeModels
import PlumeReaderKit
import SwiftUI

/// 920×620 Thread Participants AI Bilingual Stakeholder Matrix & Targeted Nudge Studio sheet.
/// Hydrates full thread context, computes dropped-CC alerts and per-sender languages,
/// runs cached Responses API synthesis, and opens an inline Nudge Drawer on demand.
package struct ThreadStakeholdersAiStudioSheetView: View {
    private enum RoleFilter: String, CaseIterable, Identifiable {
        case all
        case decisionMaker
        case approver
        case blocker
        case actionOwner
        case observer

        var id: String { rawValue }

        var roleValue: StakeholderRole? {
            switch self {
            case .all: nil
            case .decisionMaker: .decisionMaker
            case .approver: .approver
            case .blocker: .blocker
            case .actionOwner: .actionOwner
            case .observer: .observer
            }
        }
    }

    @Bindable package var store: AppStore
    package let detail: MessageDetail
    package let summary: ThreadParticipantsSummary
    package let onOpenInCompose: (
        _ to: [String],
        _ cc: [String],
        _ subject: String,
        _ body: String,
        _ targetLanguage: TranslationTargetLanguage
    ) -> Void

    @Environment(\.dismiss) private var dismiss
    @Environment(\.openSettings) private var openSettings
    @Environment(\.plumePalette) private var palette
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    @State private var outputLanguage: TranslationTargetLanguage = .en
    @State private var hydratedMessages: [MessageSummary] = []
    @State private var report: ThreadStakeholdersMatrixReport? = nil
    @State private var isLoading: Bool = false
    @State private var errorMessage: String? = nil
    @State private var roleFilter: RoleFilter = .all
    @State private var selectedNudgeTargets: [ThreadStakeholderProfile] = []
    @State private var selectedNudgeIntent: StakeholderNudgeIntent = .requestDecision
    @State private var didCopyBrief: Bool = false
    @State private var analysisTask: Task<Void, Never>? = nil
    @State private var copyResetTask: Task<Void, Never>? = nil

    private var localeCode: String { store.effectiveLocaleCode }
    private var isDemoActive: Bool {
        store.isDemoMode || store.launchDemoMode || CommandLine.arguments.contains("--demo")
    }

    private var filteredStakeholders: [ThreadStakeholderProfile] {
        guard let report else { return [] }
        guard let targetRole = roleFilter.roleValue else { return report.stakeholders }
        return report.stakeholders.filter { $0.role == targetRole }
    }

    package init(
        store: AppStore,
        detail: MessageDetail,
        summary: ThreadParticipantsSummary,
        onOpenInCompose: @escaping ([String], [String], String, String, TranslationTargetLanguage) -> Void
    ) {
        self.store = store
        self.detail = detail
        self.summary = summary
        self.onOpenInCompose = onOpenInCompose
    }

    private func s(_ key: String) -> String {
        ThreadStakeholdersAiL10n.string(key, localeCode: localeCode)
    }

    private func sf(_ key: String, _ args: CVarArg...) -> String {
        ThreadStakeholdersAiL10n.formatArguments(key, localeCode: localeCode, arguments: args)
    }

    package var body: some View {
        VStack(spacing: 0) {
            headerBar
            Rectangle().fill(palette.borderSubtle).frame(height: 1)

            HStack(spacing: 0) {
                matrixMainColumn
                    .frame(maxWidth: .infinity, maxHeight: .infinity)

                if let activeReport = report, !selectedNudgeTargets.isEmpty {
                    Rectangle().fill(palette.borderSubtle).frame(width: 1)
                    ThreadStakeholdersAiNudgeDrawerView(
                        store: store,
                        detail: detail,
                        report: activeReport,
                        targetStakeholders: selectedNudgeTargets,
                        initialIntent: selectedNudgeIntent,
                        isDemoActive: isDemoActive,
                        onOpenInCompose: { to, cc, subject, body, lang in
                            onOpenInCompose(to, cc, subject, body, lang)
                            dismiss()
                        },
                        onClose: {
                            PlumeMotion.perform(PlumeMotion.standard, reduceMotion: reduceMotion) {
                                selectedNudgeTargets = []
                            }
                        }
                    )
                    .frame(width: 376)
                    .transition(PlumeMotion.revealTransition(edge: .trailing, reduceMotion: reduceMotion))
                }
            }
        }
        .frame(width: selectedNudgeTargets.isEmpty ? 760 : 960, height: 620)
        .background(palette.canvasDetail)
        .animation(PlumeMotion.adaptive(PlumeMotion.standard, reduceMotion: reduceMotion), value: selectedNudgeTargets.isEmpty)
        .onAppear {
            outputLanguage = TranslationTargetLanguage.from(code: localeCode)
            hydratedMessages = store.threadMessages
            triggerAnalysis(forceRefresh: false)
        }
        .onDisappear {
            analysisTask?.cancel()
            analysisTask = nil
            copyResetTask?.cancel()
            copyResetTask = nil
        }
    }

    // MARK: - Header

    private var headerBar: some View {
        HStack(spacing: PlumeMetrics.space3) {
            ZStack {
                PlumeMetrics.roundedShape(PlumeMetrics.radiusSm + 1).fill(palette.accentAiSoft)
                PlumeMetrics.roundedShape(PlumeMetrics.radiusSm + 1)
                    .strokeBorder(palette.accentAi.opacity(palette.isDark ? 0.36 : 0.22), lineWidth: 1)
                Image(systemName: "person.3.sequence.fill")
                    .font(.system(size: 13, weight: .semibold))
                    .foregroundStyle(palette.accentAi)
            }
            .frame(width: 32, height: 32)

            VStack(alignment: .leading, spacing: 2) {
                HStack(spacing: 6) {
                    Text(s("st_ai.studio.title"))
                        .plumeFont(PlumeTypography.cardTitle)
                        .foregroundStyle(palette.inkPrimary)
                        .lineLimit(1)
                    if let report {
                        statusBadge(for: report)
                    }
                }
                Text(sf("st_ai.studio.subtitle", Int64(report?.stakeholders.count ?? summary.totalCount)))
                    .plumeFont(PlumeTypography.caption)
                    .foregroundStyle(palette.inkSecondary)
                    .lineLimit(1)
            }

            Spacer(minLength: PlumeMetrics.space2)

            outputLanguageMenu

            Button { triggerAnalysis(forceRefresh: true) } label: {
                Label(s("st_ai.studio.refresh"), systemImage: "arrow.clockwise")
                    .lineLimit(1)
            }
            .buttonStyle(SettingsActionButtonStyle(variant: .secondary, compact: true))
            .disabled(isLoading)
            .help(s("st_ai.studio.refresh_help"))

            if let report, !report.blockersAndDecisionMakers.isEmpty {
                Button {
                    openNudgeDrawer(
                        for: report.blockersAndDecisionMakers,
                        intent: report.droppedAlerts.isEmpty ? .requestDecision : .unblockIssue
                    )
                } label: {
                    Label(s("st_ai.studio.nudge_blockers"), systemImage: "bolt.horizontal.circle.fill")
                        .lineLimit(1)
                }
                .buttonStyle(SettingsActionButtonStyle(variant: .primary, compact: true))
            }

                Button { dismiss() } label: {
                    Text(s("st_ai.studio.close")).plumeFont(PlumeTypography.caption).fontWeight(.medium)
                }
                .buttonStyle(SettingsActionButtonStyle(variant: .secondary, compact: true))
                .keyboardShortcut(.escape, modifiers: [])
        }
        .padding(.horizontal, PlumeMetrics.space4)
        .padding(.vertical, PlumeMetrics.space2 + 2)
        .background(palette.canvasDetail)
    }

    private var outputLanguageMenu: some View {
        Menu {
            ForEach(TranslationTargetLanguage.allCases) { lang in
                Button {
                    guard outputLanguage != lang else { return }
                    outputLanguage = lang
                    triggerAnalysis(forceRefresh: false)
                } label: {
                    HStack {
                        Text(lang.nativeName)
                        if lang == outputLanguage { Image(systemName: "checkmark") }
                    }
                }
            }
        } label: {
            HStack(spacing: 4) {
                Image(systemName: "globe").font(.system(size: 10, weight: .semibold))
                Text(outputLanguage.nativeName).font(.system(size: 10.5, weight: .medium)).lineLimit(1)
            }
            .foregroundStyle(palette.inkPrimary)
            .padding(.horizontal, 8)
            .padding(.vertical, 4)
            .background(PlumeMetrics.roundedShape(PlumeMetrics.radiusXs).fill(palette.surfaceSubtle))
            .overlay(PlumeMetrics.roundedShape(PlumeMetrics.radiusXs).strokeBorder(palette.borderSubtle, lineWidth: 0.75))
        }
        .menuStyle(.borderlessButton)
        .fixedSize()
    }

    @ViewBuilder
    private func statusBadge(for report: ThreadStakeholdersMatrixReport) -> some View {
        if report.isDemo {
            pillBadge(s("st_ai.studio.badge.demo"), fg: palette.accentWarning, bg: palette.accentWarningSoft)
        } else if report.fromCache {
            pillBadge(s("st_ai.studio.badge.cached"), fg: palette.accentPrimary, bg: palette.accentPrimarySoft)
        } else if report.usedLiveAi {
            pillBadge(s("st_ai.studio.badge.live"), fg: palette.accentAi, bg: palette.accentAiSoft)
        } else {
            pillBadge(s("st_ai.studio.badge.heuristic"), fg: palette.inkSecondary, bg: palette.surfaceSubtle)
        }
    }

    // MARK: - Matrix Workspace

    @ViewBuilder
    private var matrixMainColumn: some View {
        if isLoading && report == nil {
            VStack(spacing: PlumeMetrics.space2) {
                ProgressView().controlSize(.regular)
                Text(s("st_ai.studio.loading"))
                    .plumeFont(PlumeTypography.caption)
                    .foregroundStyle(palette.inkSecondary)
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        } else if let errorMessage, report == nil {
            VStack(spacing: PlumeMetrics.space2) {
                Image(systemName: "exclamationmark.triangle.fill")
                    .font(.system(size: 20, weight: .semibold))
                    .foregroundStyle(palette.accentDanger)
                Text(errorMessage)
                    .plumeFont(PlumeTypography.caption)
                    .foregroundStyle(palette.accentDanger)
                    .multilineTextAlignment(.center)
                    .padding(.horizontal, PlumeMetrics.space4)
                Button(s("st_ai.studio.retry")) { triggerAnalysis(forceRefresh: true) }
                    .buttonStyle(SettingsActionButtonStyle(variant: .secondary, compact: true))
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        } else if let report {
            ScrollView(.vertical, showsIndicators: true) {
                VStack(alignment: .leading, spacing: PlumeMetrics.space3) {
                    if !report.usedLiveAi && !report.isDemo && !store.settings.ai.enabled {
                        aiDisabledBanner
                    }

                    consensusCard(report)

                    if !report.droppedAlerts.isEmpty {
                        droppedAlertsStrip(report)
                    }

                    roleFilterStrip(report)

                    if filteredStakeholders.isEmpty {
                        Text(s("st_ai.studio.empty_filter"))
                            .plumeFont(PlumeTypography.caption)
                            .foregroundStyle(palette.inkTertiary)
                            .padding(.vertical, PlumeMetrics.space3)
                    } else {
                        VStack(spacing: PlumeMetrics.space2) {
                            ForEach(filteredStakeholders) { person in
                                stakeholderCard(person)
                            }
                        }
                    }
                }
                .padding(PlumeMetrics.space4)
            }
        }
    }

    private var aiDisabledBanner: some View {
        HStack(spacing: 8) {
            Image(systemName: "info.circle")
                .font(.system(size: 11.5))
                .foregroundStyle(palette.accentAi)
            Text(s("st_ai.studio.ai_disabled_notice"))
                .font(.system(size: 11))
                .foregroundStyle(palette.inkSecondary)
            Spacer(minLength: 4)
            Button(s("st_ai.studio.open_ai_settings")) {
                dismiss()
                store.selectedSettingsTab = .ai
                openSettings()
            }
            .buttonStyle(SettingsActionButtonStyle(variant: .secondary, compact: true))
        }
        .padding(9)
        .background(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm).fill(palette.surfaceSubtle))
    }

    private func consensusCard(_ report: ThreadStakeholdersMatrixReport) -> some View {
        let shape = PlumeMetrics.roundedShape(PlumeMetrics.radiusMd)
        return VStack(alignment: .leading, spacing: 7) {
            HStack(alignment: .top, spacing: 8) {
                VStack(alignment: .leading, spacing: 2.5) {
                    Text(s("st_ai.studio.consensus_title").uppercased())
                        .plumeFont(PlumeTypography.sectionHeader)
                        .foregroundStyle(palette.accentAi)
                    Text(report.threadHeadline)
                        .plumeFont(PlumeTypography.cardTitle)
                        .foregroundStyle(palette.inkPrimary)
                        .fixedSize(horizontal: false, vertical: true)
                    if let bi = report.bilingualHeadline, !bi.isEmpty {
                        Text(bi)
                            .font(.system(size: 11))
                            .foregroundStyle(palette.inkSecondary)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                }
                Spacer(minLength: 6)

                Button { copyBrief(report) } label: {
                    Label(
                        s(didCopyBrief ? "st_ai.studio.copied_brief" : "st_ai.studio.copy_brief"),
                        systemImage: didCopyBrief ? "checkmark" : "doc.on.doc"
                    )
                    .lineLimit(1)
                }
                .buttonStyle(SettingsActionButtonStyle(variant: .secondary, compact: true))
            }

            Text(report.consensusSummary)
                .plumeFont(PlumeTypography.body)
                .foregroundStyle(palette.inkPrimary)
                .fixedSize(horizontal: false, vertical: true)
                .textSelection(.enabled)

            HStack(alignment: .top, spacing: 5) {
                Image(systemName: "arrow.turn.down.right")
                    .font(.system(size: 10.5, weight: .semibold))
                    .foregroundStyle(palette.accentPrimary)
                    .padding(.top, 2)
                Text("\(s("st_ai.studio.next_step_prefix")) \(report.recommendedNextStep)")
                    .font(.system(size: 11.5, weight: .medium))
                    .foregroundStyle(palette.accentPrimary)
                    .fixedSize(horizontal: false, vertical: true)
            }
            .padding(.top, 2)
        }
        .padding(PlumeMetrics.space3)
        .background(shape.fill(palette.surfaceCard))
        .overlay(shape.strokeBorder(palette.accentAi.opacity(palette.isDark ? 0.30 : 0.20), lineWidth: 1))
    }

    private func droppedAlertsStrip(_ report: ThreadStakeholdersMatrixReport) -> some View {
        let shape = PlumeMetrics.roundedShape(PlumeMetrics.radiusMd)
        return VStack(alignment: .leading, spacing: 7) {
            HStack(spacing: 6) {
                Image(systemName: "exclamationmark.triangle.fill")
                    .font(.system(size: 11.5, weight: .semibold))
                    .foregroundStyle(palette.accentWarning)
                Text(sf("st_ai.studio.dropped_title", Int64(report.droppedAlerts.count)))
                    .plumeFont(PlumeTypography.callout)
                    .fontWeight(.semibold)
                    .foregroundStyle(palette.accentWarning)
            }

            ForEach(report.droppedAlerts) { alert in
                HStack(alignment: .center, spacing: 8) {
                    VStack(alignment: .leading, spacing: 2) {
                        Text("\(alert.displayName) <\(alert.email)>")
                            .font(.system(size: 11.5, weight: .semibold))
                            .foregroundStyle(palette.inkPrimary)
                        Text(sf("st_ai.studio.dropped_item_meta", Int64(alert.lastSeenMessageIndex), alert.reason))
                            .font(.system(size: 10.5))
                            .foregroundStyle(palette.inkSecondary)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                    Spacer(minLength: 6)
                    if let profile = report.stakeholders.first(where: { $0.id == alert.email.lowercased() }) {
                        Button {
                            openNudgeDrawer(for: [profile], intent: .reLoopDropped)
                        } label: {
                            Label(s("st_ai.studio.reloop_cta"), systemImage: "person.badge.plus")
                                .lineLimit(1)
                        }
                        .buttonStyle(SettingsActionButtonStyle(variant: .primary, compact: true))
                    }
                }
                .padding(.horizontal, 8)
                .padding(.vertical, 6)
                .background(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm).fill(palette.surfaceCard.opacity(0.85)))
            }
        }
        .padding(PlumeMetrics.space3)
        .background(shape.fill(palette.accentWarningSoft.opacity(palette.isDark ? 0.55 : 0.72)))
        .overlay(shape.strokeBorder(palette.accentWarning.opacity(0.32), lineWidth: 1))
    }

    private func roleFilterStrip(_ report: ThreadStakeholdersMatrixReport) -> some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 6) {
                filterPill(
                    filter: .all,
                    label: sf("st_ai.studio.filter.all", Int64(report.stakeholders.count))
                )
                ForEach(RoleFilter.allCases.dropFirst()) { filter in
                    if let role = filter.roleValue {
                        let count = report.count(for: role)
                        if count > 0 {
                            filterPill(
                                filter: filter,
                                label: "\(role.localizedTitle(localeCode: localeCode)) (\(count))"
                            )
                        }
                    }
                }
            }
        }
    }

    private func filterPill(filter: RoleFilter, label: String) -> some View {
        let isActive = roleFilter == filter
        return Button {
            PlumeMotion.perform(PlumeMotion.snappy, reduceMotion: reduceMotion) {
                roleFilter = filter
            }
        } label: {
            Text(label)
                .font(.system(size: 10.5, weight: isActive ? .semibold : .medium))
                .foregroundStyle(isActive ? palette.inkOnAccent : palette.inkSecondary)
                .padding(.horizontal, 9)
                .padding(.vertical, 4)
                .background(Capsule().fill(isActive ? palette.accentPrimary : palette.surfaceSubtle))
        }
        .buttonStyle(.plain)
        .focusEffectDisabled()
    }

    private func stakeholderCard(_ person: ThreadStakeholderProfile) -> some View {
        let isSelected = selectedNudgeTargets.contains(where: { $0.id == person.id })
        let roleTint = roleColors(person.role)
        let shape = PlumeMetrics.roundedShape(PlumeMetrics.radiusMd)

        return VStack(alignment: .leading, spacing: 8) {
            HStack(alignment: .top, spacing: 10) {
                PlumeAvatarBadge(name: person.displayName, color: deterministicAvatarColor(for: person.id), size: 32, shape: .circle)
                    .overlay(Circle().strokeBorder(person.isExternal ? palette.accentWarning.opacity(0.65) : .clear, lineWidth: 1.5))

                VStack(alignment: .leading, spacing: 3) {
                    HStack(spacing: 5) {
                        Text(person.displayName).plumeFont(PlumeTypography.callout).fontWeight(.semibold).foregroundStyle(palette.inkPrimary)
                        if person.isExternal { pillBadge(s("st_ai.card.external"), fg: palette.accentWarning, bg: palette.accentWarningSoft) }
                        if person.isVip { pillBadge(s("st_ai.card.vip"), fg: palette.accentStar, bg: palette.accentStarSoft) }
                        if person.wasDroppedFromLatest { pillBadge(s("st_ai.card.dropped"), fg: palette.accentDanger, bg: palette.accentDangerSoft) }
                    }
                    Text("\(person.email) · \(sf("st_ai.card.msg_count", Int64(person.messageCount)))")
                        .font(.system(size: 10.5)).foregroundStyle(palette.inkTertiary)
                }

                Spacer(minLength: 6)

                HStack(spacing: 5) {
                    HStack(spacing: 3.5) {
                        Image(systemName: person.role.sfSymbol).font(.system(size: 9.5, weight: .semibold))
                        Text(person.role.localizedTitle(localeCode: localeCode))
                            .font(.system(size: 10, weight: .semibold))
                    }
                    .foregroundStyle(roleTint.fg)
                    .padding(.horizontal, 7)
                    .padding(.vertical, 3)
                    .background(Capsule().fill(roleTint.bg))

                    Text(person.formality.compactChipLabel(for: person.detectedLanguage, localeCode: localeCode))
                        .font(.system(size: 10, weight: .semibold)).foregroundStyle(palette.accentPrimary)
                        .padding(.horizontal, 7).padding(.vertical, 3).background(Capsule().fill(palette.accentPrimarySoft))
                }
            }

            Text(person.stanceSummary)
                .font(.system(size: 12))
                .foregroundStyle(palette.inkPrimary)
                .fixedSize(horizontal: false, vertical: true)

            if let bi = person.bilingualStanceSummary, !bi.isEmpty {
                Text(bi)
                    .font(.system(size: 11))
                    .foregroundStyle(palette.inkSecondary)
                    .fixedSize(horizontal: false, vertical: true)
            }

            HStack(alignment: .bottom, spacing: 8) {
                if !person.openAsks.isEmpty {
                    VStack(alignment: .leading, spacing: 2.5) {
                        Text(s("st_ai.card.open_asks"))
                            .font(.system(size: 9.5, weight: .semibold))
                            .foregroundStyle(palette.inkTertiary)
                        ForEach(person.openAsks, id: \.self) { ask in
                            HStack(alignment: .top, spacing: 4) {
                                Text("•").foregroundStyle(palette.accentPrimary)
                                Text(ask)
                                    .font(.system(size: 11))
                                    .foregroundStyle(palette.inkSecondary)
                                    .fixedSize(horizontal: false, vertical: true)
                            }
                        }
                    }
                }
                Spacer(minLength: 8)

                Button {
                    let defaultIntent: StakeholderNudgeIntent = {
                        if person.wasDroppedFromLatest { return .reLoopDropped }
                        switch person.role {
                        case .decisionMaker, .approver: return .requestDecision
                        case .blocker: return .unblockIssue
                        case .actionOwner, .observer: return .confirmOwnership
                        }
                    }()
                    openNudgeDrawer(for: [person], intent: defaultIntent)
                } label: {
                    Label(s("st_ai.card.draft_nudge"), systemImage: "paperplane.fill")
                        .lineLimit(1)
                }
                .buttonStyle(SettingsActionButtonStyle(variant: isSelected ? .primary : .secondary, compact: true))
            }
        }
        .padding(PlumeMetrics.space3)
        .background(shape.fill(isSelected ? palette.surfaceSelection : palette.surfaceCard))
        .overlay(
            shape.strokeBorder(
                isSelected ? palette.accentPrimary.opacity(0.45) : palette.borderSubtle,
                lineWidth: isSelected ? 1.25 : 0.85
            )
        )
    }

    private func pillBadge(_ text: String, fg: Color, bg: Color) -> some View {
        Text(text)
            .font(.system(size: 9.5, weight: .semibold))
            .foregroundStyle(fg)
            .lineLimit(1)
            .padding(.horizontal, 6)
            .padding(.vertical, 2)
            .background(Capsule().fill(bg))
            .fixedSize(horizontal: true, vertical: false)
    }

    private func roleColors(_ role: StakeholderRole) -> (fg: Color, bg: Color) {
        switch role {
        case .decisionMaker: (palette.accentAi, palette.accentAiSoft)
        case .approver: (palette.accentSuccess, palette.accentSuccessSoft)
        case .blocker: (palette.accentDanger, palette.accentDangerSoft)
        case .actionOwner: (palette.accentPrimary, palette.accentPrimarySoft)
        case .observer: (palette.inkSecondary, palette.surfaceSubtle)
        }
    }

    // MARK: - Orchestration

    private func openNudgeDrawer(for targets: [ThreadStakeholderProfile], intent: StakeholderNudgeIntent) {
        PlumeMotion.perform(PlumeMotion.standard, reduceMotion: reduceMotion) {
            selectedNudgeTargets = targets
            selectedNudgeIntent = intent
        }
    }

    private func triggerAnalysis(forceRefresh: Bool) {
        analysisTask?.cancel()
        analysisTask = Task { @MainActor in
            await runAnalysis(forceRefresh: forceRefresh)
        }
    }

    @MainActor
    private func runAnalysis(forceRefresh: Bool) async {
        errorMessage = nil
        let targetLang = outputLanguage

        if isDemoActive {
            report = ThreadStakeholdersAiEngine.demoReport(
                summary: summary,
                detail: detail,
                outputLanguage: targetLang,
                uiLocale: localeCode
            )
            return
        }

        isLoading = true
        defer { isLoading = false }

        // Hydrate full thread via getThread(messageId:), gracefully falling back to store.threadMessages.
        if let fetched = try? await store.client.getThread(messageId: detail.summary.id), !fetched.isEmpty {
            hydratedMessages = fetched
        } else if hydratedMessages.isEmpty {
            hydratedMessages = store.threadMessages
        }
        guard !Task.isCancelled else { return }

        let messages = hydratedMessages.isEmpty ? [detail.summary] : hydratedMessages
        let accountEmail = store.accounts.first(where: { $0.id == detail.summary.accountId })?.email.address
        let vipAddresses = Set(
            store.senderPreferences
                .filter { $0.isVip == true }
                .map { SenderPreference.normalizedAddress($0.senderAddr) }
        )
        let effectiveSummary = ThreadParticipantsAnalyzer.analyze(
            detail: detail,
            threadMessages: messages,
            accountEmail: accountEmail,
            vipAddresses: vipAddresses
        )
        let droppedAlerts = ThreadStakeholdersAiEngine.detectDroppedParticipants(
            summary: effectiveSummary,
            threadMessages: messages,
            latestDetail: detail,
            localeCode: localeCode
        )

        if !store.settings.ai.enabled {
            report = ThreadStakeholdersAiEngine.buildHeuristicMatrix(
                detail: detail,
                threadMessages: messages,
                summary: effectiveSummary,
                droppedAlerts: droppedAlerts,
                outputLanguage: targetLang,
                uiLocale: localeCode
            )
            return
        }

        let cacheKey = ThreadStakeholdersAiEngine.cacheKey(
            threadId: detail.summary.threadId,
            messageCount: messages.count,
            outputLanguage: targetLang,
            uiLocale: localeCode
        )

        if !forceRefresh,
           let cachedJson = try? await store.client.getTranslationCache(key: cacheKey),
           let env = ThreadStakeholdersAiEngine.decodeCache(cachedJson) {
            guard !Task.isCancelled else { return }
            report = env.report
            return
        }

        let prompt = ThreadStakeholdersAiEngine.buildMatrixPrompt(
            detail: detail,
            threadMessages: messages,
            summary: effectiveSummary,
            droppedAlerts: droppedAlerts,
            outputLanguage: targetLang,
            uiLocale: localeCode
        )

        do {
            let rawText: String
            do {
                let res = try await store.client.aiDraftReply(
                    messageId: detail.summary.id,
                    instruction: prompt,
                    outputLanguage: targetLang.aiLanguageCode
                )
                rawText = res.body
            } catch {
                let completed = try await store.client.aiCompleteText(
                    system: "Thread Stakeholders Matrix",
                    prompt: prompt,
                    scenario: "analysis",
                    outputLanguage: targetLang.aiLanguageCode,
                    responseFormat: "json",
                    glossary: nil
                )
                rawText = completed.text
            }
            guard !Task.isCancelled else { return }

            let parsed = ThreadStakeholdersAiEngine.parseMatrixResponse(
                rawText: rawText,
                detail: detail,
                threadMessages: messages,
                summary: effectiveSummary,
                droppedAlerts: droppedAlerts,
                outputLanguage: targetLang,
                uiLocale: localeCode
            )
            report = parsed

            let env = ThreadStakeholdersAiCacheEnvelope(report: parsed)
            if let encoded = ThreadStakeholdersAiEngine.encodeCache(env) {
                try? await store.client.setTranslationCache(key: cacheKey, contentJson: encoded)
            }
        } catch {
            guard !Task.isCancelled else { return }
            report = ThreadStakeholdersAiEngine.buildHeuristicMatrix(
                detail: detail,
                threadMessages: messages,
                summary: effectiveSummary,
                droppedAlerts: droppedAlerts,
                outputLanguage: targetLang,
                uiLocale: localeCode
            )
            errorMessage = error.localizedDescription
        }
    }

    private func copyBrief(_ report: ThreadStakeholdersMatrixReport) {
        let md = ThreadStakeholdersAiEngine.exportBilingualBriefMarkdown(report: report, localeCode: localeCode)
        guard !md.isEmpty else { return }
        NSPasteboard.general.clearContents()
        NSPasteboard.general.setString(md, forType: .string)

        PlumeMotion.perform(PlumeMotion.snappy, reduceMotion: reduceMotion) { didCopyBrief = true }
        copyResetTask?.cancel()
        copyResetTask = Task { @MainActor in
            try? await Task.sleep(for: .seconds(1.6))
            guard !Task.isCancelled else { return }
            PlumeMotion.perform(PlumeMotion.hover, reduceMotion: reduceMotion) { didCopyBrief = false }
        }
    }
}
