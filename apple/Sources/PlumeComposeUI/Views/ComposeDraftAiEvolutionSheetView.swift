import AppKit
import PlumeAppCore
import PlumeComposeKit
import PlumeModels
import SwiftUI

/// Dedicated `780×560` Plume Atelier studio sheet comparing an older `DraftSnapshot`
/// against the live compose draft with Semantic Evolution Audit, Tone Shift Radar,
/// Dropped-Fact Guard, and Bilingual Synthesis with Back-Translation Verification.
struct ComposeDraftAiEvolutionSheetView: View {
    enum StudioTab: String, CaseIterable, Identifiable {
        case audit, synthesis
        var id: String { rawValue }
    }

    @Bindable var store: AppStore
    @Bindable var historyStore: DraftVersionHistoryStore
    let draftKey: String
    let snapshot: DraftSnapshot
    let isDemoActive: Bool
    let onApplySynthesis: (String, String) -> Void

    @Environment(\.dismiss) private var dismiss
    @Environment(\.openSettings) private var openSettings
    @Environment(\.plumePalette) private var palette
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    @State private var selectedTab: StudioTab = .audit
    @State private var auditReport: DraftEvolutionAuditReport? = nil
    @State private var auditFromCache: Bool = false
    @State private var isAuditing: Bool = false

    @State private var pinnedFactIds: Set<String> = []
    @State private var didInitializePinnedFacts: Bool = false

    @State private var synthesisGoal: DraftSynthesisGoal = .mergeBestAndLocalize
    @State private var targetLanguage: TranslationTargetLanguage
    @State private var customInstruction: String = ""
    @State private var synthesisResult: DraftEvolutionSynthesisResult? = nil
    @State private var editedSubject: String = ""
    @State private var editedBody: String = ""
    @State private var synthesisFromCache: Bool = false
    @State private var isSynthesizing: Bool = false
    @State private var isBackTranslating: Bool = false

    @State private var errorMessage: String? = nil
    @State private var showCopiedFeedback: Bool = false

    init(
        store: AppStore,
        historyStore: DraftVersionHistoryStore,
        draftKey: String,
        snapshot: DraftSnapshot,
        isDemoActive: Bool,
        onApplySynthesis: @escaping (String, String) -> Void
    ) {
        self.store = store
        self.historyStore = historyStore
        self.draftKey = draftKey
        self.snapshot = snapshot
        self.isDemoActive = isDemoActive
        self.onApplySynthesis = onApplySynthesis

        let locale = store.effectiveLocaleCode
        let combined = "\(store.composeState.subject)\n\(store.composeState.body)"
        let fallbackDetected = EmailTranslationHelper.detectSourceLanguageIdentifier(for: combined)
        let defaultLang = store.composeState.suggestedTranslateLanguage
            ?? TranslationTargetLanguage.from(code: fallbackDetected ?? locale)
        _targetLanguage = State(initialValue: defaultLang)
    }

    private var locale: String { store.effectiveLocaleCode }
    private var isAiLive: Bool { store.settings.ai.enabled }
    private var canRunAiOrDemo: Bool { isAiLive || isDemoActive }
    private var currentSubject: String { store.composeState.subject }
    private var currentBody: String { store.composeState.body }
    private var hasAnyDraftContent: Bool {
        !snapshot.subject.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
            || !snapshot.body.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
            || !currentSubject.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
            || !currentBody.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
    }

    private var pinnedFacts: [DraftFactDriftItem] {
        (auditReport?.factDriftItems ?? []).filter { pinnedFactIds.contains($0.id) }
    }

    private var liveFactGuard: (preserved: [String], missing: [String]) {
        DraftEvolutionAiEngine.verifyFactPreservation(
            expectedTokens: pinnedFacts.map(\.token),
            synthesizedSubject: editedSubject,
            synthesizedBody: editedBody
        )
    }

    private func l(_ key: String) -> String { DraftEvolutionAiL10n.string(key, localeCode: locale) }
    private func lf(_ key: String, _ args: CVarArg...) -> String {
        DraftEvolutionAiL10n.format(key, localeCode: locale, arguments: args)
    }

    var body: some View {
        VStack(spacing: 0) {
            headerBar
            Divider().overlay(palette.borderSubtle)
            comparisonContextStrip
            Divider().overlay(palette.borderSubtle)
            tabSegmentBar
            Divider().overlay(palette.borderSubtle)

            ScrollView(.vertical, showsIndicators: true) {
                VStack(alignment: .leading, spacing: PlumeMetrics.space3) {
                    if !isAiLive && !isDemoActive { aiDisabledBanner }
                    if let errorMessage, !errorMessage.isEmpty { errorBanner(errorMessage) }
                    if selectedTab == .audit { auditWorkspaceView } else { synthesisWorkspaceView }
                }
                .padding(PlumeMetrics.space4)
            }
            .background(palette.canvasDetail)

            SettingsFooterBar { footerContent }
        }
        .frame(width: 780, height: 560)
        .background(palette.canvasDetail)
        .task(id: snapshot.id) { await loadAudit(forceRefresh: false) }
    }

    // MARK: - Header, Context Strip & Mode Tabs

    private var headerBar: some View {
        HStack(spacing: PlumeMetrics.space3) {
            ZStack {
                PlumeMetrics.roundedShape(PlumeMetrics.radiusSm + 1).fill(palette.accentAiSoft)
                PlumeMetrics.roundedShape(PlumeMetrics.radiusSm + 1)
                    .strokeBorder(palette.accentAi.opacity(palette.isDark ? 0.36 : 0.22), lineWidth: 1)
                Image(systemName: "sparkles").font(.system(size: 13.5, weight: .semibold)).foregroundStyle(palette.accentAi)
            }
            .frame(width: 30, height: 30)

            VStack(alignment: .leading, spacing: 2) {
                Text(l("evo.sheet.title")).plumeFont(PlumeTypography.cardTitle).foregroundStyle(palette.inkPrimary)
                Text(l("evo.sheet.subtitle")).plumeFont(PlumeTypography.caption).foregroundStyle(palette.inkSecondary).lineLimit(1)
            }

            Spacer(minLength: PlumeMetrics.space2)

            if (selectedTab == .audit && auditFromCache) || (selectedTab == .synthesis && synthesisFromCache) {
                statusBadge(l("evo.badge.cached"), fg: palette.accentPrimary, bg: palette.accentPrimarySoft)
            }
            if isAiLive {
                statusBadge(l("evo.badge.live"), fg: palette.accentSuccess, bg: palette.accentSuccessSoft)
            } else if isDemoActive {
                statusBadge(l("evo.badge.demo"), fg: palette.accentAi, bg: palette.accentAiSoft)
            } else {
                statusBadge(l("evo.badge.heuristic"), fg: palette.accentWarning, bg: palette.accentWarningSoft)
            }

            Button(l("evo.action.done")) { dismiss() }
                .buttonStyle(SettingsActionButtonStyle(variant: .secondary, compact: true))
                .focusEffectDisabled()
        }
        .padding(.horizontal, PlumeMetrics.space4)
        .padding(.vertical, PlumeMetrics.space3)
        .background(palette.canvasList)
    }

    private var comparisonContextStrip: some View {
        let relTime = PlumeRelativeTimeFormatter.string(
            for: Date(timeIntervalSince1970: TimeInterval(snapshot.createdAtTs)), localeCode: locale
        )
        let snapTitle = snapshot.subject.trimmingCharacters(in: .whitespacesAndNewlines)
        let currTitle = currentSubject.trimmingCharacters(in: .whitespacesAndNewlines)
        let isIdentical = snapshot.subject == currentSubject && snapshot.body == currentBody

        return VStack(alignment: .leading, spacing: 4) {
            HStack(spacing: PlumeMetrics.space2) {
                HStack(spacing: 5) {
                    Text(l("evo.compare.snapshot")).font(.system(size: 10, weight: .semibold))
                        .foregroundStyle(palette.accentPrimary).padding(.horizontal, 6).padding(.vertical, 1.5)
                        .background(Capsule().fill(palette.accentPrimarySoft))
                    Text(snapshot.label ?? relTime).plumeFont(PlumeTypography.caption).fontWeight(.medium)
                        .foregroundStyle(palette.inkPrimary).lineLimit(1)
                    Text("· \(snapTitle.isEmpty ? l("evo.compare.untitled") : snapTitle)")
                        .plumeFont(PlumeTypography.caption).foregroundStyle(palette.inkSecondary).lineLimit(1)
                }
                .frame(maxWidth: .infinity, alignment: .leading)

                Image(systemName: "arrow.right").font(.system(size: 10, weight: .semibold)).foregroundStyle(palette.inkTertiary)

                HStack(spacing: 5) {
                    Text(l("evo.compare.current")).font(.system(size: 10, weight: .semibold))
                        .foregroundStyle(palette.accentSuccess).padding(.horizontal, 6).padding(.vertical, 1.5)
                        .background(Capsule().fill(palette.accentSuccessSoft))
                    Text(currTitle.isEmpty ? l("evo.compare.untitled") : currTitle)
                        .plumeFont(PlumeTypography.caption).foregroundStyle(palette.inkPrimary).lineLimit(1)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            }
            if isIdentical {
                Text(l("evo.compare.identical_note")).plumeFont(PlumeTypography.timestamp).foregroundStyle(palette.inkTertiary)
            }
        }
        .padding(.horizontal, PlumeMetrics.space4)
        .padding(.vertical, 7)
        .background(palette.surfaceSubtle.opacity(0.65))
    }

    private var tabSegmentBar: some View {
        HStack(spacing: PlumeMetrics.space2) {
            tabPill(.audit, title: l("evo.tab.audit"), icon: "waveform.path.ecg")
            tabPill(.synthesis, title: l("evo.tab.synthesis"), icon: "globe.badge.chevron.backward")
        }
        .padding(.horizontal, PlumeMetrics.space4)
        .padding(.vertical, PlumeMetrics.space2)
        .background(palette.canvasList.opacity(0.55))
    }

    private func tabPill(_ tab: StudioTab, title: String, icon: String) -> some View {
        let isSelected = selectedTab == tab
        let shape = PlumeMetrics.roundedShape(PlumeMetrics.radiusSm)
        return Button {
            errorMessage = nil
            PlumeMotion.perform(PlumeMotion.snappy, reduceMotion: reduceMotion) { selectedTab = tab }
        } label: {
            HStack(spacing: 6) {
                Image(systemName: icon).font(.system(size: 11, weight: .semibold))
                Text(title).plumeFont(PlumeTypography.caption).fontWeight(isSelected ? .semibold : .medium)
                if tab == .synthesis && !pinnedFactIds.isEmpty {
                    Text("\(pinnedFactIds.count)").plumeFont(PlumeTypography.badgeCount)
                        .foregroundStyle(palette.accentAi).padding(.horizontal, 5).padding(.vertical, 1)
                        .background(Capsule().fill(palette.accentAiSoft))
                }
            }
            .foregroundStyle(isSelected ? palette.accentAi : palette.inkSecondary)
            .frame(maxWidth: .infinity).padding(.vertical, 6.5)
            .background(shape.fill(isSelected ? palette.accentAiSoft : palette.surfaceSubtle))
            .overlay(shape.strokeBorder(isSelected ? palette.accentAi.opacity(0.42) : palette.borderSubtle, lineWidth: 1))
        }
        .buttonStyle(PlumePressButtonStyle(pressedScale: 0.98))
        .focusEffectDisabled()
    }

    // MARK: - Tab 1: Semantic Audit & Drift

    private var auditWorkspaceView: some View {
        VStack(alignment: .leading, spacing: PlumeMetrics.space3) {
            if isAuditing && auditReport == nil {
                HStack(spacing: 8) {
                    ProgressView().controlSize(.small)
                    Text(l("evo.audit.running")).plumeFont(PlumeTypography.callout).foregroundStyle(palette.inkSecondary)
                }
                .padding(PlumeMetrics.space4).frame(maxWidth: .infinity, alignment: .center)
                .background(PlumeMetrics.roundedShape(PlumeMetrics.radiusMd).fill(palette.surfaceCard))
            } else if let report = auditReport {
                semanticSummaryCard(report)
                toneShiftRadarCard(report)
                droppedFactGuardCard(report)
            }
        }
    }

    private func semanticSummaryCard(_ report: DraftEvolutionAuditReport) -> some View {
        let shape = PlumeMetrics.roundedShape(PlumeMetrics.radiusMd)
        return VStack(alignment: .leading, spacing: PlumeMetrics.space2 + 2) {
            HStack(spacing: PlumeMetrics.space2) {
                Label(l("evo.audit.summary_title"), systemImage: "text.magnifyingglass")
                    .plumeFont(PlumeTypography.cardTitle).foregroundStyle(palette.inkPrimary)
                Spacer()
                Button {
                    Task { await loadAudit(forceRefresh: true) }
                } label: {
                    HStack(spacing: 4) {
                        if isAuditing { ProgressView().controlSize(.mini) }
                        else { Image(systemName: "arrow.clockwise").font(.system(size: 10.5, weight: .semibold)) }
                        Text(l("evo.action.refresh"))
                    }
                }
                .buttonStyle(SettingsActionButtonStyle(variant: .secondary, compact: true))
                .disabled(isAuditing)
            }

            Text(report.semanticSummary).plumeFont(PlumeTypography.body).foregroundStyle(palette.inkPrimary)
                .fixedSize(horizontal: false, vertical: true)

            HStack(alignment: .top, spacing: PlumeMetrics.space2 + 2) {
                bulletBox(title: l("evo.audit.improvements_title"), icon: "checkmark.circle.fill",
                          tint: palette.accentSuccess, softBg: palette.accentSuccessSoft, items: report.improvements)
                bulletBox(title: l("evo.audit.risks_title"), icon: "exclamationmark.triangle.fill",
                          tint: palette.accentWarning, softBg: palette.accentWarningSoft, items: report.risks)
            }

            HStack(alignment: .top, spacing: 7) {
                Image(systemName: "globe.asia.australia.fill").font(.system(size: 12, weight: .semibold))
                    .foregroundStyle(palette.accentAi).padding(.top, 2)
                VStack(alignment: .leading, spacing: 2) {
                    Text(l("evo.audit.coaching_title")).plumeFont(PlumeTypography.timestamp)
                        .fontWeight(.semibold).foregroundStyle(palette.accentAi)
                    Text(report.culturalCoaching).plumeFont(PlumeTypography.caption)
                        .foregroundStyle(palette.inkPrimary).fixedSize(horizontal: false, vertical: true)
                }
            }
            .padding(9).frame(maxWidth: .infinity, alignment: .leading)
            .background(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm).fill(palette.accentAiSoft.opacity(0.65)))
        }
        .padding(PlumeMetrics.space3)
        .background(shape.fill(palette.surfaceCard))
        .overlay(shape.strokeBorder(palette.borderSubtle, lineWidth: 1))
    }

    private func bulletBox(title: String, icon: String, tint: Color, softBg: Color, items: [String]) -> some View {
        let shape = PlumeMetrics.roundedShape(PlumeMetrics.radiusSm)
        return VStack(alignment: .leading, spacing: 5) {
            HStack(spacing: 5) {
                Image(systemName: icon).font(.system(size: 10.5, weight: .semibold)).foregroundStyle(tint)
                Text(title).plumeFont(PlumeTypography.timestamp).fontWeight(.semibold).foregroundStyle(palette.inkPrimary)
            }
            if items.isEmpty {
                Text(l("evo.audit.empty_items")).plumeFont(PlumeTypography.caption).foregroundStyle(palette.inkTertiary)
            } else {
                ForEach(Array(items.enumerated()), id: \.offset) { _, line in
                    Text("• \(line)").plumeFont(PlumeTypography.caption).foregroundStyle(palette.inkSecondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
        }
        .padding(9).frame(maxWidth: .infinity, alignment: .topLeading)
        .background(shape.fill(softBg.opacity(palette.isDark ? 0.35 : 0.45)))
        .overlay(shape.strokeBorder(tint.opacity(0.22), lineWidth: 1))
    }

    private func toneShiftRadarCard(_ report: DraftEvolutionAuditReport) -> some View {
        let shape = PlumeMetrics.roundedShape(PlumeMetrics.radiusMd)
        return VStack(alignment: .leading, spacing: PlumeMetrics.space2) {
            Label(l("evo.tone.title"), systemImage: "slider.horizontal.3")
                .plumeFont(PlumeTypography.cardTitle).foregroundStyle(palette.inkPrimary)
            LazyVGrid(columns: [GridItem(.flexible(), spacing: PlumeMetrics.space2),
                                GridItem(.flexible(), spacing: PlumeMetrics.space2)], spacing: PlumeMetrics.space2) {
                ForEach(report.toneShifts) { metric in toneMetricTile(metric) }
            }
        }
        .padding(PlumeMetrics.space3)
        .background(shape.fill(palette.surfaceCard))
        .overlay(shape.strokeBorder(palette.borderSubtle, lineWidth: 1))
    }

    private func toneMetricTile(_ metric: DraftToneShiftMetric) -> some View {
        let tileShape = PlumeMetrics.roundedShape(PlumeMetrics.radiusSm)
        let (dirFg, dirBg): (Color, Color) = switch metric.direction {
        case .higher: (palette.accentPrimary, palette.accentPrimarySoft)
        case .steady: (palette.inkSecondary, palette.surfaceSubtle)
        case .lower: (palette.accentWarning, palette.accentWarningSoft)
        }
        return VStack(alignment: .leading, spacing: 5) {
            HStack(spacing: 6) {
                Image(systemName: metric.axis.systemImage).font(.system(size: 11, weight: .semibold)).foregroundStyle(palette.accentAi)
                Text(metric.axis.localizedTitle(localeCode: locale)).plumeFont(PlumeTypography.caption)
                    .fontWeight(.semibold).foregroundStyle(palette.inkPrimary)
                Spacer(minLength: 4)
                HStack(spacing: 3) {
                    Image(systemName: metric.direction.systemImage).font(.system(size: 9, weight: .bold))
                    Text(metric.direction.localizedTitle(localeCode: locale))
                }
                .font(.system(size: 10, weight: .semibold)).foregroundStyle(dirFg)
                .padding(.horizontal, 6).padding(.vertical, 2).background(Capsule().fill(dirBg))
            }
            HStack(spacing: 4) {
                Text("\(metric.beforeLevel) → \(metric.afterLevel)")
                    .font(.system(size: 10, weight: .semibold, design: .monospaced)).foregroundStyle(palette.inkTertiary)
                HStack(spacing: 3) {
                    ForEach(1...5, id: \.self) { step in
                        Circle().fill(step <= metric.afterLevel ? palette.accentAi : palette.borderSubtle).frame(width: 6, height: 6)
                    }
                }
                Spacer(minLength: 4)
            }
            Text(metric.note).plumeFont(PlumeTypography.timestamp).foregroundStyle(palette.inkSecondary).lineLimit(2)
        }
        .padding(9).frame(maxWidth: .infinity, alignment: .leading)
        .background(tileShape.fill(palette.surfaceSubtle))
        .overlay(tileShape.strokeBorder(palette.borderSubtle, lineWidth: 1))
    }

    private func droppedFactGuardCard(_ report: DraftEvolutionAuditReport) -> some View {
        let shape = PlumeMetrics.roundedShape(PlumeMetrics.radiusMd)
        return VStack(alignment: .leading, spacing: PlumeMetrics.space2) {
            HStack(spacing: PlumeMetrics.space2) {
                Label(l("evo.facts.title"), systemImage: "shield.lefthalf.filled")
                    .plumeFont(PlumeTypography.cardTitle).foregroundStyle(palette.inkPrimary)
                statusBadge(lf("evo.facts.preserved_fmt", Int64(report.preservedFactCount)),
                            fg: palette.accentSuccess, bg: palette.accentSuccessSoft)
                Spacer()
                if !report.factDriftItems.isEmpty {
                    Button(l("evo.facts.select_all")) { pinnedFactIds = Set(report.factDriftItems.map(\.id)) }
                        .buttonStyle(.plain).plumeFont(PlumeTypography.caption).foregroundStyle(palette.accentPrimary)
                    Button(l("evo.facts.clear_selection")) { pinnedFactIds.removeAll() }
                        .buttonStyle(.plain).plumeFont(PlumeTypography.caption).foregroundStyle(palette.inkTertiary)
                }
            }

            Text(l("evo.facts.subtitle")).plumeFont(PlumeTypography.caption).foregroundStyle(palette.inkSecondary)

            if report.factDriftItems.isEmpty {
                HStack(spacing: 7) {
                    Image(systemName: "checkmark.seal.fill").foregroundStyle(palette.accentSuccess)
                    Text(l("evo.facts.none_dropped")).plumeFont(PlumeTypography.caption).foregroundStyle(palette.inkPrimary)
                }
                .padding(9).frame(maxWidth: .infinity, alignment: .leading)
                .background(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm).fill(palette.accentSuccessSoft.opacity(0.55)))
            } else {
                PlumeFlowLayout(horizontalSpacing: 6, verticalSpacing: 6) {
                    ForEach(report.factDriftItems) { item in factChip(item) }
                }
                HStack {
                    if !pinnedFactIds.isEmpty {
                        Text(lf("evo.facts.selected_count_fmt", Int64(pinnedFactIds.count)))
                            .plumeFont(PlumeTypography.caption).fontWeight(.medium).foregroundStyle(palette.accentAi)
                    }
                    Spacer()
                    if !pinnedFactIds.isEmpty {
                        Button {
                            synthesisGoal = .restoreDroppedFacts
                            PlumeMotion.perform(PlumeMotion.snappy, reduceMotion: reduceMotion) { selectedTab = .synthesis }
                        } label: {
                            HStack(spacing: 4) {
                                Image(systemName: "arrow.uturn.left.circle.fill").font(.system(size: 11, weight: .semibold))
                                Text(l("evo.facts.send_to_synthesis"))
                            }
                        }
                        .buttonStyle(SettingsActionButtonStyle(variant: .primary, compact: true))
                    }
                }
                .padding(.top, 2)
            }
        }
        .padding(PlumeMetrics.space3)
        .background(shape.fill(palette.surfaceCard))
        .overlay(shape.strokeBorder(palette.borderSubtle, lineWidth: 1))
    }

    private func factChip(_ item: DraftFactDriftItem) -> some View {
        let isPinned = pinnedFactIds.contains(item.id)
        let chipShape = PlumeMetrics.roundedShape(PlumeMetrics.radiusSm)
        let statusColor = item.status == .dropped ? palette.accentDanger : palette.accentWarning

        return Button {
            PlumeMotion.perform(PlumeMotion.snappy, reduceMotion: reduceMotion) {
                if isPinned { pinnedFactIds.remove(item.id) } else { pinnedFactIds.insert(item.id) }
            }
        } label: {
            HStack(spacing: 6) {
                Image(systemName: isPinned ? "checkmark.square.fill" : "square")
                    .font(.system(size: 11, weight: .semibold)).foregroundStyle(isPinned ? palette.accentAi : palette.inkTertiary)
                Image(systemName: item.kind.systemImage).font(.system(size: 10.5, weight: .semibold)).foregroundStyle(statusColor)
                VStack(alignment: .leading, spacing: 1) {
                    HStack(spacing: 4) {
                        Text(item.token).font(.system(size: 11.5, weight: .semibold, design: .monospaced)).foregroundStyle(palette.inkPrimary)
                        Text(item.status.localizedTitle(localeCode: locale)).font(.system(size: 9.5, weight: .semibold)).foregroundStyle(statusColor)
                    }
                    Text(item.contextSnippet).plumeFont(PlumeTypography.timestamp).foregroundStyle(palette.inkTertiary).lineLimit(1)
                }
            }
            .padding(.horizontal, 8.5).padding(.vertical, 5.5)
            .background(chipShape.fill(isPinned ? palette.accentAiSoft : palette.surfaceSubtle))
            .overlay(chipShape.strokeBorder(isPinned ? palette.accentAi.opacity(0.45) : palette.borderSubtle, lineWidth: 1))
        }
        .buttonStyle(PlumePressButtonStyle(pressedScale: 0.97))
        .focusEffectDisabled()
    }

    // MARK: - Tab 2: Bilingual Synthesis & Back-Translation

    private var synthesisWorkspaceView: some View {
        let cardShape = PlumeMetrics.roundedShape(PlumeMetrics.radiusMd)
        let glossaryCount = TranslationGlossaryStore.shared.enabledCount

        return VStack(alignment: .leading, spacing: PlumeMetrics.space3) {
            VStack(alignment: .leading, spacing: PlumeMetrics.space2 + 2) {
                HStack(alignment: .top, spacing: PlumeMetrics.space3) {
                    VStack(alignment: .leading, spacing: 4) {
                        Text(l("evo.goal.label")).plumeFont(PlumeTypography.timestamp).fontWeight(.semibold).foregroundStyle(palette.inkSecondary)
                        Picker("", selection: $synthesisGoal) {
                            ForEach(DraftSynthesisGoal.allCases) { goal in Text(goal.localizedTitle(localeCode: locale)).tag(goal) }
                        }
                        .labelsHidden().frame(width: 220)
                        Text(synthesisGoal.localizedSubtitle(localeCode: locale)).plumeFont(PlumeTypography.timestamp)
                            .foregroundStyle(palette.inkTertiary).lineLimit(2)
                    }
                    VStack(alignment: .leading, spacing: 4) {
                        Text(l("evo.lang.label")).plumeFont(PlumeTypography.timestamp).fontWeight(.semibold).foregroundStyle(palette.inkSecondary)
                        Picker("", selection: $targetLanguage) {
                            ForEach(TranslationTargetLanguage.allCases) { lang in Text(lang.nativeName).tag(lang) }
                        }
                        .labelsHidden().frame(width: 155)
                    }
                    Spacer(minLength: 4)
                    VStack(alignment: .trailing, spacing: 5) {
                        if !pinnedFacts.isEmpty {
                            statusBadge(lf("evo.synthesis.pinned_facts_fmt", Int64(pinnedFacts.count)),
                                        fg: palette.accentAi, bg: palette.accentAiSoft)
                        }
                        if glossaryCount > 0 {
                            statusBadge(lf("evo.synthesis.glossary_fmt", Int64(glossaryCount)),
                                        fg: palette.accentPrimary, bg: palette.accentPrimarySoft)
                        }
                    }
                }

                HStack(spacing: PlumeMetrics.space2) {
                    TextField(l("evo.instruction.placeholder"), text: $customInstruction)
                        .textFieldStyle(.plain).plumeFont(PlumeTypography.caption).foregroundStyle(palette.inkPrimary)
                        .padding(.horizontal, 9).padding(.vertical, 6)
                        .background(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm).fill(palette.surfaceSubtle))
                        .overlay(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm).strokeBorder(palette.borderSubtle, lineWidth: 1))

                    Button {
                        Task { await executeSynthesis(forceRefresh: synthesisResult != nil) }
                    } label: {
                        HStack(spacing: 5) {
                            if isSynthesizing { ProgressView().controlSize(.small) }
                            else { Image(systemName: "sparkles").font(.system(size: 11, weight: .semibold)) }
                            Text(isSynthesizing
                                 ? l("evo.synthesis.generating")
                                 : (synthesisResult == nil ? l("evo.synthesis.generate") : l("evo.synthesis.regenerate")))
                        }
                    }
                    .buttonStyle(SettingsActionButtonStyle(variant: .primary, compact: false))
                    .disabled(isSynthesizing || !canRunAiOrDemo || !hasAnyDraftContent)
                }
            }
            .padding(PlumeMetrics.space3)
            .background(cardShape.fill(palette.surfaceCard))
            .overlay(cardShape.strokeBorder(palette.borderSubtle, lineWidth: 1))

            if let result = synthesisResult {
                synthesisResultSplitView(result)
            } else {
                Text(l("evo.preview.placeholder_empty")).plumeFont(PlumeTypography.callout).foregroundStyle(palette.inkTertiary)
                    .frame(maxWidth: .infinity, alignment: .center).padding(PlumeMetrics.space6)
                    .background(cardShape.fill(palette.surfaceCard))
                    .overlay(cardShape.strokeBorder(palette.borderSubtle, lineWidth: 1))
            }
        }
    }

    private func synthesisResultSplitView(_ result: DraftEvolutionSynthesisResult) -> some View {
        let cardShape = PlumeMetrics.roundedShape(PlumeMetrics.radiusMd)
        let inputShape = PlumeMetrics.roundedShape(PlumeMetrics.radiusSm)
        let guardStats = liveFactGuard

        return VStack(alignment: .leading, spacing: PlumeMetrics.space2 + 2) {
            HStack(spacing: PlumeMetrics.space2) {
                if pinnedFacts.isEmpty {
                    statusBadge(l("evo.preview.fact_guard_none"), fg: palette.inkSecondary, bg: palette.surfaceSubtle)
                } else if guardStats.missing.isEmpty {
                    statusBadge(lf("evo.preview.fact_guard_pass_fmt", Int64(guardStats.preserved.count), Int64(pinnedFacts.count)),
                                fg: palette.accentSuccess, bg: palette.accentSuccessSoft)
                } else {
                    statusBadge(lf("evo.preview.fact_guard_warn_fmt", guardStats.missing.joined(separator: ", ")),
                                fg: palette.accentWarning, bg: palette.accentWarningSoft)
                }
                Text("• \(result.rationale)").plumeFont(PlumeTypography.caption).foregroundStyle(palette.inkSecondary).lineLimit(2)
            }

            HStack(alignment: .top, spacing: PlumeMetrics.space3) {
                VStack(alignment: .leading, spacing: 6) {
                    Text(l("evo.preview.subject_label")).plumeFont(PlumeTypography.timestamp).fontWeight(.semibold).foregroundStyle(palette.inkSecondary)
                    TextField("", text: $editedSubject).textFieldStyle(.plain).plumeFont(PlumeTypography.callout).fontWeight(.medium)
                        .foregroundStyle(palette.inkPrimary).padding(.horizontal, 9).padding(.vertical, 6)
                        .background(inputShape.fill(palette.surfaceSubtle)).overlay(inputShape.strokeBorder(palette.borderSubtle, lineWidth: 1))

                    Text(l("evo.preview.body_label")).plumeFont(PlumeTypography.timestamp).fontWeight(.semibold).foregroundStyle(palette.inkSecondary)
                    TextEditor(text: $editedBody).font(PlumeTypography.callout.font).scrollContentBackground(.hidden)
                        .foregroundStyle(palette.inkPrimary).padding(6).frame(minHeight: 168, maxHeight: 205)
                        .background(inputShape.fill(palette.surfaceSubtle)).overlay(inputShape.strokeBorder(palette.borderSubtle, lineWidth: 1))
                }
                .padding(PlumeMetrics.space3).frame(maxWidth: .infinity, alignment: .topLeading)
                .background(cardShape.fill(palette.surfaceCard)).overlay(cardShape.strokeBorder(palette.borderSubtle, lineWidth: 1))

                VStack(alignment: .leading, spacing: 6) {
                    HStack {
                        Label(l("evo.preview.back_translation_title"), systemImage: "arrow.triangle.2.circlepath")
                            .plumeFont(PlumeTypography.timestamp).fontWeight(.semibold).foregroundStyle(palette.accentAi)
                        Spacer()
                        Button {
                            Task { await refreshBackTranslationOnly() }
                        } label: {
                            HStack(spacing: 4) {
                                if isBackTranslating { ProgressView().controlSize(.mini) }
                                Text(l("evo.preview.back_translation_refresh"))
                            }
                        }
                        .buttonStyle(SettingsActionButtonStyle(variant: .secondary, compact: true))
                        .disabled(isBackTranslating || !canRunAiOrDemo)
                    }
                    Text(result.backTranslatedSubject).plumeFont(PlumeTypography.caption).fontWeight(.semibold)
                        .foregroundStyle(palette.inkPrimary).textSelection(.enabled)
                    ScrollView {
                        Text(result.backTranslatedBody).plumeFont(PlumeTypography.caption).foregroundStyle(palette.inkSecondary)
                            .textSelection(.enabled).frame(maxWidth: .infinity, alignment: .leading)
                    }
                    .frame(minHeight: 168, maxHeight: 205)
                }
                .padding(PlumeMetrics.space3).frame(maxWidth: .infinity, alignment: .topLeading)
                .background(cardShape.fill(palette.surfaceSubtle.opacity(0.65)))
                .overlay(cardShape.strokeBorder(palette.borderSubtle, lineWidth: 1))
            }
        }
    }

    // MARK: - Shared Banners & Footer

    private var aiDisabledBanner: some View {
        let shape = PlumeMetrics.roundedShape(PlumeMetrics.radiusMd)
        return HStack(spacing: PlumeMetrics.space3) {
            Image(systemName: "sparkles.rectangle.stack").font(.system(size: 18, weight: .semibold)).foregroundStyle(palette.accentWarning)
            VStack(alignment: .leading, spacing: 2) {
                Text(l("evo.disabled.title")).plumeFont(PlumeTypography.callout).fontWeight(.semibold).foregroundStyle(palette.inkPrimary)
                Text(l("evo.disabled.subtitle")).plumeFont(PlumeTypography.caption).foregroundStyle(palette.inkSecondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
            Spacer(minLength: PlumeMetrics.space2)
            Button(l("evo.disabled.open_settings")) {
                store.selectedSettingsTab = .ai; dismiss(); openSettings()
            }
            .buttonStyle(SettingsActionButtonStyle(variant: .primary, compact: true))
        }
        .padding(PlumeMetrics.space3)
        .background(shape.fill(palette.accentWarningSoft.opacity(0.65)))
        .overlay(shape.strokeBorder(palette.accentWarning.opacity(0.32), lineWidth: 1))
    }

    private func errorBanner(_ message: String) -> some View {
        HStack(spacing: 8) {
            Image(systemName: "exclamationmark.triangle.fill").font(.system(size: 11.5)).foregroundStyle(palette.accentDanger)
            Text(message).plumeFont(PlumeTypography.caption).foregroundStyle(palette.accentDanger).lineLimit(2)
            Spacer()
        }
        .padding(.horizontal, 10).padding(.vertical, 7)
        .background(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm).fill(palette.accentDangerSoft))
    }

    private func statusBadge(_ text: String, fg: Color, bg: Color) -> some View {
        Text(text).plumeFont(PlumeTypography.timestamp).fontWeight(.semibold).foregroundStyle(fg)
            .padding(.horizontal, 8).padding(.vertical, 3).background(Capsule(style: .continuous).fill(bg)).lineLimit(1)
    }

    private var footerContent: some View {
        let canApply = synthesisResult != nil
            && (!editedSubject.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
                || !editedBody.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)

        return HStack(spacing: PlumeMetrics.space2) {
            Image(systemName: "arrow.uturn.backward.circle").font(.system(size: 11, weight: .semibold)).foregroundStyle(palette.accentAi)
            Text(l("evo.footer.safe_apply_note")).plumeFont(PlumeTypography.caption).foregroundStyle(palette.inkTertiary).lineLimit(1)
            Spacer()
            if showCopiedFeedback {
                Label(l("evo.action.copied"), systemImage: "checkmark.circle.fill")
                    .plumeFont(PlumeTypography.caption).foregroundStyle(palette.accentSuccess)
            }
            Button(l("evo.action.copy")) { copySynthesizedToPasteboard() }
                .buttonStyle(SettingsActionButtonStyle(variant: .secondary, compact: false))
                .disabled(!canApply)
            Button {
                guard canApply else { return }
                onApplySynthesis(editedSubject, editedBody)
                dismiss()
            } label: {
                HStack(spacing: 5) {
                    Image(systemName: "checkmark.circle.fill").font(.system(size: 11.5, weight: .semibold))
                    Text(l("evo.action.apply"))
                }
            }
            .buttonStyle(SettingsActionButtonStyle(variant: .primary, compact: false))
            .disabled(!canApply)
        }
    }

    // MARK: - Actions

    private func loadAudit(forceRefresh: Bool) async {
        guard hasAnyDraftContent else { errorMessage = l("evo.error.empty_draft"); return }
        errorMessage = nil; isAuditing = true; defer { isAuditing = false }
        do {
            let outcome = try await DraftEvolutionAiService.runSemanticAudit(
                store: store, snapshot: snapshot, currentSubject: currentSubject, currentBody: currentBody,
                uiLocaleCode: locale, isDemoActive: isDemoActive, forceRefresh: forceRefresh
            )
            auditReport = outcome.report
            auditFromCache = outcome.fromCache
            if !didInitializePinnedFacts {
                didInitializePinnedFacts = true
                pinnedFactIds = Set(outcome.report.factDriftItems.map(\.id))
            }
        } catch {
            errorMessage = lf("evo.error.prefix", error.localizedDescription)
        }
    }

    private func executeSynthesis(forceRefresh: Bool) async {
        guard hasAnyDraftContent else { errorMessage = l("evo.error.empty_draft"); return }
        errorMessage = nil; isSynthesizing = true; defer { isSynthesizing = false }
        do {
            let outcome = try await DraftEvolutionAiService.runBilingualSynthesis(
                store: store, snapshot: snapshot, currentSubject: currentSubject, currentBody: currentBody,
                goal: synthesisGoal, targetLanguage: targetLanguage, pinnedFacts: pinnedFacts,
                customInstruction: customInstruction, uiLocaleCode: locale, isDemoActive: isDemoActive,
                forceRefresh: forceRefresh
            )
            synthesisResult = outcome.result
            editedSubject = outcome.result.synthesizedSubject
            editedBody = outcome.result.synthesizedBody
            synthesisFromCache = outcome.fromCache
        } catch {
            errorMessage = lf("evo.error.prefix", error.localizedDescription)
        }
    }

    private func refreshBackTranslationOnly() async {
        guard var current = synthesisResult, !isBackTranslating else { return }
        errorMessage = nil; isBackTranslating = true; defer { isBackTranslating = false }
        do {
            let back = try await DraftEvolutionAiService.runBackTranslation(
                store: store, synthesizedSubject: editedSubject, synthesizedBody: editedBody,
                targetLanguage: current.targetLanguage, uiLocaleCode: locale, isDemoActive: isDemoActive
            )
            current.synthesizedSubject = editedSubject
            current.synthesizedBody = editedBody
            current.backTranslatedSubject = back.subject
            current.backTranslatedBody = back.body
            let guardStats = liveFactGuard
            current.preservedFacts = guardStats.preserved
            current.missingFacts = guardStats.missing
            synthesisResult = current
        } catch {
            errorMessage = lf("evo.error.prefix", error.localizedDescription)
        }
    }

    private func copySynthesizedToPasteboard() {
        let subj = editedSubject.trimmingCharacters(in: .whitespacesAndNewlines)
        let body = editedBody.trimmingCharacters(in: .whitespacesAndNewlines)
        let payload = subj.isEmpty ? body : (body.isEmpty ? subj : "\(subj)\n\n\(body)")
        guard !payload.isEmpty else { return }
        let pb = NSPasteboard.general; pb.clearContents(); pb.setString(payload, forType: .string)
        showCopiedFeedback = true
        Task {
            try? await Task.sleep(for: .seconds(2))
            if !Task.isCancelled { showCopiedFeedback = false }
        }
    }
}
