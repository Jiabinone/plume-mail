import AppKit
import PlumeAppCore
import PlumeClient
import PlumeModels
import PlumeReaderKit
import SwiftUI

/// 840×620 Atelier Studio sheet for inspecting chronological bilingual narrative chapters,
/// turn-by-turn stance & inflection radar, and generating Fact-Guarded Catch-Up Memos.
struct ThreadTimelineAiArcSheetView: View {
    private enum StudioTab: String, CaseIterable, Identifiable {
        case arc, radar, catchUp
        var id: String { rawValue }
    }

    @Bindable var store: AppStore
    let orderedMessages: [MessageSummary]
    let isDemoActive: Bool
    let refreshToken: Int
    let onJumpToTurn: (String, Int) -> Void

    @Environment(\.dismiss) private var dismiss
    @Environment(\.openWindow) private var openWindow
    @Environment(\.openSettings) private var openSettings
    @Environment(\.plumePalette) private var palette
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    @State private var activeTab: StudioTab = .arc
    @State private var targetLanguage: ThreadArcTargetLanguage = .auto
    @State private var report: ThreadTimelineAiArcReport? = nil
    @State private var hydratedBodies: [String: String] = [:]
    @State private var expandedOriginalIds: Set<String> = []
    @State private var isLoading: Bool = false
    @State private var errorMessage: String? = nil
    @State private var copyFeedbackLabel: String? = nil
    @State private var loadTask: Task<Void, Never>? = nil
    @State private var copyResetTask: Task<Void, Never>? = nil

    private var localeCode: String { store.effectiveLocaleCode }
    private var uiLanguage: TranslationTargetLanguage { TranslationTargetLanguage.from(code: localeCode) }
    private func s(_ key: String) -> String { ThreadTimelineAiArcL10n.string(key, localeCode: localeCode) }
    private func sf(_ key: String, _ args: CVarArg...) -> String {
        String(format: ThreadTimelineAiArcL10n.string(key, localeCode: localeCode), locale: Locale(identifier: localeCode), arguments: args)
    }

    var body: some View {
        VStack(spacing: 0) {
            headerBar
            Rectangle().fill(palette.borderSubtle).frame(height: 1)
            tabBar
            Rectangle().fill(palette.borderSubtle).frame(height: 1)
            contentArea.frame(maxWidth: .infinity, maxHeight: .infinity)
            Rectangle().fill(palette.borderSubtle).frame(height: 1)
            footerBar
        }
        .frame(width: 840, height: 620)
        .background(palette.canvasDetail)
        .onAppear { triggerSynthesis(forceRefresh: false) }
        .onChange(of: targetLanguage) { _, _ in triggerSynthesis(forceRefresh: false) }
        .onChange(of: refreshToken) { _, _ in triggerSynthesis(forceRefresh: true) }
        .onDisappear {
            loadTask?.cancel(); loadTask = nil
            copyResetTask?.cancel(); copyResetTask = nil
        }
    }

    // MARK: - Header, Tabs & Footer

    private var headerBar: some View {
        HStack(spacing: PlumeMetrics.space3) {
            ZStack {
                PlumeMetrics.roundedShape(PlumeMetrics.radiusSm + 1).fill(palette.accentAiSoft)
                PlumeMetrics.roundedShape(PlumeMetrics.radiusSm + 1)
                    .strokeBorder(palette.accentAi.opacity(palette.isDark ? 0.36 : 0.22), lineWidth: 1)
                Image(systemName: "point.3.connected.trianglepath.dotted")
                    .font(.system(size: 13.5, weight: .semibold))
                    .foregroundStyle(palette.accentAi)
            }
            .frame(width: 32, height: 32)

            VStack(alignment: .leading, spacing: 1.5) {
                HStack(spacing: 6) {
                    Text(s("thread.arc.studio.title"))
                        .plumeFont(PlumeTypography.cardTitle).foregroundStyle(palette.inkPrimary).lineLimit(1)
                    if let report {
                        sourceBadge(for: report)
                        if report.glossaryAppliedCount > 0 {
                            pillBadge(sf("thread.arc.badge.glossary", Int64(report.glossaryAppliedCount)),
                                      icon: "character.book.closed", fg: palette.inkSecondary, bg: palette.surfaceSubtle)
                        }
                    }
                }
                Text(s("thread.arc.studio.subtitle"))
                    .plumeFont(PlumeTypography.caption).foregroundStyle(palette.inkSecondary).lineLimit(1)
            }

            Spacer(minLength: PlumeMetrics.space2)

            Button { triggerSynthesis(forceRefresh: true) } label: {
                HStack(spacing: 5) {
                    if isLoading {
                        ProgressView().controlSize(.mini).scaleEffect(0.72).frame(width: 11, height: 11)
                    } else {
                        Image(systemName: "arrow.clockwise").font(.system(size: 10.5, weight: .semibold))
                    }
                    Text(s("thread.arc.studio.refresh")).plumeFont(PlumeTypography.caption).fontWeight(.medium)
                }
            }
            .buttonStyle(SettingsActionButtonStyle(variant: .secondary, compact: true))
            .disabled(isLoading)
            .help(s("thread.arc.studio.refresh_help"))

            Button { dismiss() } label: {
                Text(s("thread.arc.studio.close")).plumeFont(PlumeTypography.caption).fontWeight(.medium)
            }
            .buttonStyle(SettingsActionButtonStyle(variant: .secondary, compact: true))
            .keyboardShortcut(.escape, modifiers: [])
        }
        .padding(.horizontal, PlumeMetrics.space4)
        .padding(.vertical, PlumeMetrics.space2 + 2)
        .background(palette.canvasDetail)
    }

    private var tabBar: some View {
        HStack(spacing: PlumeMetrics.space2) {
            tabButton(.arc, title: s("thread.arc.tab.arc"), icon: "timeline.selection")
            tabButton(.radar, title: sf("thread.arc.tab.radar", Int64(report?.inflections.count ?? 0)), icon: "dot.radiowaves.left.and.right")
            tabButton(.catchUp, title: s("thread.arc.tab.catchup"), icon: "text.badge.checkmark")
            Spacer(minLength: PlumeMetrics.space2)
            languagePicker
        }
        .padding(.horizontal, PlumeMetrics.space4)
        .padding(.vertical, 8)
        .background(palette.surfaceSubtle.opacity(0.45))
    }

    private func tabButton(_ tab: StudioTab, title: String, icon: String) -> some View {
        let selected = activeTab == tab
        let shape = PlumeMetrics.roundedShape(PlumeMetrics.radiusXs + 2)
        return Button {
            PlumeMotion.perform(PlumeMotion.snappy, reduceMotion: reduceMotion) { activeTab = tab }
        } label: {
            HStack(spacing: 5) {
                Image(systemName: icon).font(.system(size: 10.5, weight: .semibold))
                Text(title).font(.system(size: 11.5, weight: selected ? .semibold : .medium))
            }
            .foregroundStyle(selected ? palette.accentAi : palette.inkSecondary)
            .padding(.horizontal, 10).padding(.vertical, 5)
            .background(shape.fill(selected ? palette.accentAiSoft : palette.surfaceCard.opacity(0.75)))
            .overlay(shape.strokeBorder(selected ? palette.accentAi.opacity(0.32) : palette.borderSubtle, lineWidth: 1))
        }
        .buttonStyle(PlumePressButtonStyle(pressedScale: 0.96)).focusEffectDisabled()
    }

    private var languagePicker: some View {
        let shape = PlumeMetrics.roundedShape(PlumeMetrics.radiusXs + 2)
        return Menu {
            ForEach(ThreadArcTargetLanguage.allCases) { lang in
                Button { targetLanguage = lang } label: {
                    HStack {
                        Text(lang.nativeName(localeCode: localeCode))
                        if targetLanguage == lang { Image(systemName: "checkmark") }
                    }
                }
            }
        } label: {
            HStack(spacing: 5) {
                Image(systemName: "globe").font(.system(size: 10.5, weight: .semibold)).foregroundStyle(palette.accentPrimary)
                Text(targetLanguage.shortLabel(localeCode: localeCode)).font(.system(size: 11, weight: .semibold)).foregroundStyle(palette.inkPrimary)
                Image(systemName: "chevron.down").font(.system(size: 8.5, weight: .semibold)).foregroundStyle(palette.inkTertiary)
            }
            .padding(.horizontal, 9).padding(.vertical, 4.5)
            .background(shape.fill(palette.surfaceCard))
            .overlay(shape.strokeBorder(palette.borderSubtle, lineWidth: 1))
        }
        .menuStyle(.borderlessButton).fixedSize(horizontal: true, vertical: false)
    }

    private var footerBar: some View {
        HStack(spacing: PlumeMetrics.space2) {
            if !store.settings.ai.enabled && !isDemoActive {
                HStack(spacing: 6) {
                    Image(systemName: "sparkles").font(.system(size: 11)).foregroundStyle(palette.accentAi)
                    Text(s("thread.arc.studio.ai_disabled")).font(.system(size: 10.5)).foregroundStyle(palette.inkSecondary).lineLimit(1)
                    Button(s("thread.arc.studio.open_ai_settings")) {
                        dismiss(); store.selectedSettingsTab = .ai; openSettings()
                    }.buttonStyle(SettingsActionButtonStyle(variant: .secondary, compact: true))
                }
            } else if let errorMessage {
                HStack(spacing: 6) {
                    Image(systemName: "exclamationmark.triangle.fill").font(.system(size: 11)).foregroundStyle(palette.accentWarning)
                    Text(errorMessage).font(.system(size: 10.5)).foregroundStyle(palette.inkSecondary).lineLimit(1)
                    Button(s("thread.arc.studio.retry")) { triggerSynthesis(forceRefresh: true) }
                        .buttonStyle(SettingsActionButtonStyle(variant: .secondary, compact: true))
                }
            }
            Spacer(minLength: PlumeMetrics.space2)

            if let memo = report?.catchUpMemo {
                Button { copyToPasteboard(memo.targetText, label: "target") } label: {
                    Label(copyFeedbackLabel == "target" ? s("thread.arc.catchup.copied") : s("thread.arc.catchup.copy_target"),
                          systemImage: copyFeedbackLabel == "target" ? "checkmark" : "doc.on.doc")
                        .plumeFont(PlumeTypography.caption).fontWeight(.medium)
                }
                .buttonStyle(SettingsActionButtonStyle(variant: .secondary, compact: true))

                Button {
                    let md = ThreadTimelineAiArcEngine.exportBilingualCatchUpMarkdown(
                        memo: memo, threadSubject: report?.headline ?? "", includeBackTranslation: true, localeCode: localeCode
                    )
                    copyToPasteboard(md, label: "bilingual")
                } label: {
                    Label(copyFeedbackLabel == "bilingual" ? s("thread.arc.catchup.copied") : s("thread.arc.catchup.copy_bilingual"),
                          systemImage: copyFeedbackLabel == "bilingual" ? "checkmark" : "doc.text")
                        .plumeFont(PlumeTypography.caption).fontWeight(.medium)
                }
                .buttonStyle(SettingsActionButtonStyle(variant: .secondary, compact: true))

                Button { openCatchUpInCompose(memo: memo, headline: report?.headline ?? "") } label: {
                    Label(s("thread.arc.catchup.open_compose"), systemImage: "paperplane.fill")
                        .plumeFont(PlumeTypography.caption).fontWeight(.semibold)
                }
                .buttonStyle(SettingsActionButtonStyle(variant: .primary, compact: true))
            }
        }
        .padding(.horizontal, PlumeMetrics.space4).padding(.vertical, PlumeMetrics.space2 + 2)
        .background(palette.surfaceCard)
    }

    // MARK: - Content Tabs

    @ViewBuilder
    private var contentArea: some View {
        if isLoading && report == nil {
            VStack(spacing: PlumeMetrics.space3) {
                ProgressView().controlSize(.regular)
                Text(s("thread.arc.studio.loading")).plumeFont(PlumeTypography.caption).foregroundStyle(palette.inkSecondary)
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        } else if let report {
            switch activeTab {
            case .arc: narrativeArcTab(report)
            case .radar: inflectionRadarTab(report)
            case .catchUp: catchUpMemoTab(report)
            }
        } else {
            VStack(spacing: PlumeMetrics.space2) {
                Image(systemName: "text.alignleft").font(.system(size: 22)).foregroundStyle(palette.inkTertiary)
                Text(s("thread.arc.arc.empty")).plumeFont(PlumeTypography.caption).foregroundStyle(palette.inkSecondary)
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
    }

    private func narrativeArcTab(_ report: ThreadTimelineAiArcReport) -> some View {
        ScrollView {
            VStack(alignment: .leading, spacing: PlumeMetrics.space3) {
                HStack(spacing: PlumeMetrics.space2) {
                    let mColors = toneColors(for: report.overallMomentum.toneToken)
                    pillBadge(report.overallMomentum.localizedTitle(localeCode: localeCode), icon: report.overallMomentum.sfSymbol, fg: mColors.fg, bg: mColors.bg)
                    if !report.detectedLanguages.isEmpty {
                        pillBadge(report.detectedLanguages.joined(separator: " ↔ "), icon: "globe", fg: palette.accentAi, bg: palette.accentAiSoft)
                    }
                    pillBadge(sf("thread.arc.badge.turns", Int64(report.turnNodes.count)), icon: "bubble.left.and.bubble.right", fg: palette.inkSecondary, bg: palette.surfaceSubtle)
                    Spacer()
                }
                Text(report.headline).plumeFont(PlumeTypography.sectionHeader).foregroundStyle(palette.inkPrimary)

                if !report.chapters.isEmpty {
                    Text(s("thread.arc.arc.chapters_heading")).font(.system(size: 11, weight: .semibold)).foregroundStyle(palette.inkTertiary).padding(.top, 2)
                    LazyVGrid(columns: [GridItem(.adaptive(minimum: 240), spacing: PlumeMetrics.space2)], spacing: PlumeMetrics.space2) {
                        ForEach(report.chapters) { chapterCard($0) }
                    }
                }

                Text(s("thread.arc.arc.turns_heading")).font(.system(size: 11, weight: .semibold)).foregroundStyle(palette.inkTertiary).padding(.top, 4)
                VStack(spacing: PlumeMetrics.space2) {
                    ForEach(report.turnNodes) { turnNodeCard($0) }
                }
            }
            .padding(PlumeMetrics.space4)
        }
    }

    private func chapterCard(_ chapter: ThreadArcChapter) -> some View {
        let sColors = toneColors(for: chapter.stance.toneToken)
        let shape = PlumeMetrics.roundedShape(PlumeMetrics.radiusSm)
        return VStack(alignment: .leading, spacing: 6) {
            HStack(spacing: 6) {
                Text(chapter.turnRangeLabel)
                    .font(.system(size: 10, weight: .bold, design: .monospaced)).foregroundStyle(palette.accentPrimary)
                    .padding(.horizontal, 6).padding(.vertical, 2).background(Capsule().fill(palette.accentPrimarySoft))
                pillBadge(chapter.stance.localizedTitle(localeCode: localeCode), icon: chapter.stance.sfSymbol, fg: sColors.fg, bg: sColors.bg)
                Spacer()
            }
            Text(chapter.title).font(.system(size: 12.5, weight: .semibold)).foregroundStyle(palette.inkPrimary).lineLimit(2)
            Text(chapter.summary).font(.system(size: 11.5)).foregroundStyle(palette.inkSecondary).fixedSize(horizontal: false, vertical: true)
            if let anchor = chapter.keyFactAnchor, !anchor.isEmpty {
                Text(sf("thread.arc.arc.fact_anchor", anchor))
                    .font(.system(size: 10, weight: .medium, design: .monospaced)).foregroundStyle(palette.accentAi)
                    .padding(.horizontal, 6).padding(.vertical, 2).background(RoundedRectangle(cornerRadius: 4).fill(palette.accentAiSoft))
            }
        }
        .padding(11).frame(maxWidth: .infinity, alignment: .leading)
        .background(shape.fill(palette.surfaceCard)).overlay(shape.strokeBorder(palette.borderSubtle, lineWidth: 1))
    }

    private func turnNodeCard(_ node: ThreadArcTurnNode) -> some View {
        let sColors = toneColors(for: node.stance.toneToken)
        let isOrigExpanded = expandedOriginalIds.contains(node.messageId)
        let shape = PlumeMetrics.roundedShape(PlumeMetrics.radiusSm)

        return VStack(alignment: .leading, spacing: 7) {
            HStack(spacing: 6) {
                Text("T\(node.turnIndex)")
                    .font(.system(size: 10.5, weight: .bold, design: .monospaced)).foregroundStyle(palette.accentPrimary)
                    .padding(.horizontal, 6).padding(.vertical, 2).background(Capsule().fill(palette.accentPrimarySoft))
                Text(node.senderDisplay).font(.system(size: 12, weight: .semibold)).foregroundStyle(palette.inkPrimary).lineLimit(1)
                Text(node.detectedLanguage)
                    .font(.system(size: 9.5, weight: .bold, design: .rounded)).foregroundStyle(palette.accentAi)
                    .padding(.horizontal, 5).padding(.vertical, 1.5).background(Capsule().fill(palette.accentAiSoft))
                pillBadge(node.stance.localizedTitle(localeCode: localeCode), icon: node.stance.sfSymbol, fg: sColors.fg, bg: sColors.bg)

                if let gap = node.gapHoursFromPrevious, gap >= 4 {
                    Text(formattedGapLabel(gap)).font(.system(size: 10, weight: .medium))
                        .foregroundStyle(gap >= 24 ? palette.accentWarning : palette.inkTertiary)
                }
                if node.isInflectionPoint {
                    pillBadge(s("thread.arc.arc.inflection_tag"), icon: "bolt.fill", fg: palette.accentWarning, bg: palette.accentWarningSoft)
                }
                Spacer(minLength: 4)
                Button { onJumpToTurn(node.messageId, node.turnIndex) } label: {
                    Label(s("thread.arc.arc.jump_turn"), systemImage: "arrow.up.forward.square").font(.system(size: 10.5, weight: .semibold))
                }.buttonStyle(SettingsActionButtonStyle(variant: .secondary, compact: true))
            }

            Text(node.translatedSummary).font(.system(size: 12)).foregroundStyle(palette.inkPrimary).fixedSize(horizontal: false, vertical: true)

            if let note = node.inflectionNote, !note.isEmpty {
                HStack(spacing: 5) {
                    Image(systemName: "arrow.turn.down.right").font(.system(size: 10, weight: .semibold)).foregroundStyle(palette.accentWarning)
                    Text(note).font(.system(size: 11, weight: .medium)).foregroundStyle(palette.accentWarning)
                }
            }

            if !node.originalExcerpt.isEmpty {
                Button {
                    if isOrigExpanded { expandedOriginalIds.remove(node.messageId) } else { expandedOriginalIds.insert(node.messageId) }
                } label: {
                    HStack(spacing: 4) {
                        Image(systemName: isOrigExpanded ? "chevron.down" : "chevron.right").font(.system(size: 9, weight: .semibold))
                        Text(s(isOrigExpanded ? "thread.arc.arc.hide_original" : "thread.arc.arc.show_original")).font(.system(size: 10.5, weight: .medium))
                    }.foregroundStyle(palette.inkTertiary)
                }.buttonStyle(.plain)

                if isOrigExpanded {
                    Text(node.originalExcerpt)
                        .font(.system(size: 11)).foregroundStyle(palette.inkSecondary).padding(8)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .background(RoundedRectangle(cornerRadius: 6).fill(palette.surfaceSubtle)).textSelection(.enabled)
                }
            }
        }
        .padding(11).background(shape.fill(palette.surfaceCard))
        .overlay(shape.strokeBorder(node.isInflectionPoint ? palette.accentWarning.opacity(0.35) : palette.borderSubtle, lineWidth: 1))
    }

    private func inflectionRadarTab(_ report: ThreadTimelineAiArcReport) -> some View {
        ScrollView {
            VStack(alignment: .leading, spacing: PlumeMetrics.space3) {
                Text(s("thread.arc.radar.heading")).font(.system(size: 11.5, weight: .semibold)).foregroundStyle(palette.inkTertiary)
                if report.inflections.isEmpty {
                    VStack(spacing: PlumeMetrics.space2) {
                        Image(systemName: "checkmark.shield").font(.system(size: 24, weight: .medium)).foregroundStyle(palette.accentSuccess)
                        Text(s("thread.arc.radar.empty_title")).plumeFont(PlumeTypography.cardTitle).foregroundStyle(palette.inkPrimary)
                        Text(s("thread.arc.radar.empty_subtitle")).plumeFont(PlumeTypography.caption).foregroundStyle(palette.inkSecondary)
                    }
                    .frame(maxWidth: .infinity).padding(.vertical, 48)
                } else {
                    ForEach(report.inflections) { inflectionCard($0) }
                }
            }
            .padding(PlumeMetrics.space4)
        }
    }

    private func inflectionCard(_ inf: ThreadArcInflectionPoint) -> some View {
        let sevColors: (fg: Color, bg: Color) = switch inf.kind.severity {
        case .high: (palette.accentDanger, palette.accentDangerSoft)
        case .medium: (palette.accentWarning, palette.accentWarningSoft)
        case .low: (palette.accentAi, palette.accentAiSoft)
        }
        let shape = PlumeMetrics.roundedShape(PlumeMetrics.radiusSm)

        return VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 6) {
                Text("T\(inf.turnIndex)")
                    .font(.system(size: 10.5, weight: .bold, design: .monospaced)).foregroundStyle(palette.accentPrimary)
                    .padding(.horizontal, 6).padding(.vertical, 2).background(Capsule().fill(palette.accentPrimarySoft))
                pillBadge(inf.kind.localizedTitle(localeCode: localeCode), icon: inf.kind.sfSymbol, fg: sevColors.fg, bg: sevColors.bg)
                Text(s("thread.arc.radar.severity.\(inf.kind.severity.rawValue)")).font(.system(size: 10, weight: .semibold)).foregroundStyle(sevColors.fg)
                Spacer()
                Button { onJumpToTurn(inf.messageId, inf.turnIndex) } label: {
                    Label(s("thread.arc.arc.jump_turn"), systemImage: "arrow.up.forward.square").font(.system(size: 10.5, weight: .semibold))
                }.buttonStyle(SettingsActionButtonStyle(variant: .secondary, compact: true))
            }
            Text(inf.headline).font(.system(size: 12.5, weight: .semibold)).foregroundStyle(palette.inkPrimary)
            Text(inf.detail).font(.system(size: 11.5)).foregroundStyle(palette.inkSecondary).fixedSize(horizontal: false, vertical: true)
            if !inf.preservedFacts.isEmpty {
                HStack(spacing: 5) {
                    Text(s("thread.arc.radar.preserved_facts")).font(.system(size: 10, weight: .semibold)).foregroundStyle(palette.inkTertiary)
                    ForEach(inf.preservedFacts.prefix(5), id: \.self) { fact in
                        Text(fact).font(.system(size: 10, weight: .medium, design: .monospaced)).foregroundStyle(palette.inkPrimary)
                            .padding(.horizontal, 6).padding(.vertical, 2).background(RoundedRectangle(cornerRadius: 4).fill(palette.surfaceSubtle))
                    }
                }
            }
        }
        .padding(12).background(shape.fill(palette.surfaceCard)).overlay(shape.strokeBorder(sevColors.fg.opacity(0.28), lineWidth: 1))
    }

    private func catchUpMemoTab(_ report: ThreadTimelineAiArcReport) -> some View {
        let memo = report.catchUpMemo
        return VStack(alignment: .leading, spacing: PlumeMetrics.space3) {
            HStack(spacing: PlumeMetrics.space2) {
                factGuardPill(memo.factGuard)
                if memo.glossaryAppliedCount > 0 {
                    pillBadge(sf("thread.arc.badge.glossary", Int64(memo.glossaryAppliedCount)), icon: "character.book.closed", fg: palette.accentAi, bg: palette.accentAiSoft)
                }
                Spacer()
            }
            HStack(alignment: .top, spacing: PlumeMetrics.space3) {
                memoPane(title: "\(s("thread.arc.catchup.target_pane")) (\(memo.targetLanguage.shortLabel(localeCode: localeCode)))",
                         text: memo.targetText, accent: palette.accentPrimary)
                memoPane(title: s("thread.arc.catchup.back_pane"),
                         text: memo.backTranslationText ?? s("thread.arc.catchup.back_unavailable"),
                         accent: palette.accentAi, isMuted: memo.backTranslationText == nil)
            }
        }
        .padding(PlumeMetrics.space4)
    }

    private func memoPane(title: String, text: String, accent: Color, isMuted: Bool = false) -> some View {
        let shape = PlumeMetrics.roundedShape(PlumeMetrics.radiusSm)
        return VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 5) {
                Circle().fill(accent).frame(width: 6, height: 6)
                Text(title).font(.system(size: 11.5, weight: .semibold)).foregroundStyle(palette.inkPrimary)
            }
            ScrollView {
                Text(text).font(.system(size: 12)).foregroundStyle(isMuted ? palette.inkTertiary : palette.inkPrimary)
                    .frame(maxWidth: .infinity, alignment: .leading).textSelection(.enabled)
            }
        }
        .padding(12).frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .background(shape.fill(palette.surfaceCard)).overlay(shape.strokeBorder(palette.borderSubtle, lineWidth: 1))
    }

    // MARK: - Live AI Pipeline & Actions

    private func triggerSynthesis(forceRefresh: Bool) {
        loadTask?.cancel()
        loadTask = Task { @MainActor in await runSynthesis(forceRefresh: forceRefresh) }
    }

    @MainActor
    private func runSynthesis(forceRefresh: Bool) async {
        errorMessage = nil
        let chosenLang = targetLanguage
        let resolvedLang = chosenLang.resolved(forLocaleCode: localeCode)

        if isDemoActive {
            report = ThreadTimelineAiArcEngine.demoReport(targetLanguage: chosenLang, localeCode: localeCode)
            return
        }
        if let selected = store.selectedDetail, !selected.textBody.isEmpty {
            hydratedBodies[selected.summary.id] = selected.textBody
        }

        let corpusText = orderedMessages.map { hydratedBodies[$0.id] ?? $0.snippet }.joined(separator: "\n")
        let glossary = ThreadTimelineAiArcEngine.activeGlossaryEntries(matching: corpusText, isDemo: false, localeCode: localeCode)
        let baseline = ThreadTimelineAiArcEngine.analyzeLocally(
            messages: orderedMessages, bodyTextById: hydratedBodies, targetLanguage: chosenLang,
            localeCode: localeCode, glossaryCount: glossary.entries.count, isDemo: false
        )
        guard store.settings.ai.enabled else { report = baseline; return }

        let cacheKey = ThreadTimelineAiArcEngine.cacheKey(
            messages: orderedMessages, targetLanguage: chosenLang, glossaryFingerprint: glossary.fingerprint
        )
        if !forceRefresh,
           let cachedJson = try? await store.client.getTranslationCache(key: cacheKey),
           let env = ThreadTimelineAiArcEngine.decodeCache(cachedJson) {
            guard !Task.isCancelled else { return }
            report = env.report
            return
        }

        isLoading = true
        defer { isLoading = false }

        let cappedMessages = Array(orderedMessages.suffix(ThreadTimelineAiArcEngine.maxTurnCount))
        for msg in cappedMessages where hydratedBodies[msg.id] == nil {
            if Task.isCancelled { return }
            if let detail = try? await store.client.readMessage(id: msg.id, allowRemote: false) {
                if Task.isCancelled { return }
                hydratedBodies[msg.id] = detail.textBody
            }
        }

        let hydratedCorpus = cappedMessages.map { hydratedBodies[$0.id] ?? $0.snippet }.joined(separator: "\n")
        let refreshedGlossary = ThreadTimelineAiArcEngine.activeGlossaryEntries(matching: hydratedCorpus, isDemo: false, localeCode: localeCode)
        let hydratedBaseline = ThreadTimelineAiArcEngine.analyzeLocally(
            messages: cappedMessages, bodyTextById: hydratedBodies, targetLanguage: chosenLang,
            localeCode: localeCode, glossaryCount: refreshedGlossary.entries.count, isDemo: false
        )
        report = hydratedBaseline

        do {
            let batchResult = try? await store.client.aiBatchAnalyze(
                messageIds: cappedMessages.map(\.id), mode: "executive_brief",
                outputLanguage: resolvedLang.aiLanguageCode, uiLocale: localeCode, forceRefresh: forceRefresh
            )
            if Task.isCancelled { return }

            let intermediate = ThreadTimelineAiArcEngine.mergeLiveSynthesis(
                baseReport: hydratedBaseline, batchResult: batchResult, translatedMemoText: nil,
                backTranslationText: nil, glossaryAppliedCount: refreshedGlossary.entries.count
            )
            let payload = ThreadTimelineAiArcEngine.buildTranslationPayload(
                report: intermediate, threadSubject: cappedMessages.last?.subject ?? intermediate.headline, localeCode: localeCode
            )
            let translated = try await store.client.aiTranslateText(
                subject: payload.subject, body: payload.body, targetLanguage: resolvedLang.aiLanguageCode,
                tone: "executive", glossary: refreshedGlossary.params.isEmpty ? nil : refreshedGlossary.params
            )
            if Task.isCancelled { return }

            let targetMemoText = translated.translatedBody.trimmingCharacters(in: .whitespacesAndNewlines)
            var backText: String? = nil
            if resolvedLang != uiLanguage && !targetMemoText.isEmpty,
               let back = try? await store.client.aiTranslateText(
                   subject: translated.translatedSubject, body: targetMemoText,
                   targetLanguage: uiLanguage.aiLanguageCode, tone: "neutral",
                   glossary: refreshedGlossary.params.isEmpty ? nil : refreshedGlossary.params
               ), !Task.isCancelled {
                backText = back.translatedBody.trimmingCharacters(in: .whitespacesAndNewlines)
            }
            if Task.isCancelled { return }

            let finalReport = ThreadTimelineAiArcEngine.mergeLiveSynthesis(
                baseReport: hydratedBaseline, batchResult: batchResult, translatedMemoText: targetMemoText,
                backTranslationText: backText, glossaryAppliedCount: refreshedGlossary.entries.count
            )
            report = finalReport
            if let encoded = ThreadTimelineAiArcEngine.encodeCache(ThreadTimelineAiArcCacheEnvelope(report: finalReport)) {
                try? await store.client.setTranslationCache(key: cacheKey, contentJson: encoded)
            }
        } catch {
            guard !Task.isCancelled else { return }
            errorMessage = error.localizedDescription
        }
    }

    private func copyToPasteboard(_ text: String, label: String) {
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return }
        NSPasteboard.general.clearContents(); NSPasteboard.general.setString(trimmed, forType: .string)
        PlumeMotion.perform(PlumeMotion.snappy, reduceMotion: reduceMotion) { copyFeedbackLabel = label }
        copyResetTask?.cancel()
        copyResetTask = Task { @MainActor in
            try? await Task.sleep(for: .seconds(1.6))
            guard !Task.isCancelled else { return }
            PlumeMotion.perform(PlumeMotion.hover, reduceMotion: reduceMotion) { copyFeedbackLabel = nil }
        }
    }

    private func openCatchUpInCompose(memo: ThreadArcCatchUpMemo, headline: String) {
        store.prepareNewCompose()
        let acctId = store.composeState.accountId.isEmpty ? (store.accounts.first?.id ?? "") : store.composeState.accountId
        store.composeState.accountId = acctId
        let subjectText = headline.trimmingCharacters(in: .whitespacesAndNewlines)
        store.composeState.subject = subjectText.isEmpty ? s("thread.arc.studio.title") : sf("thread.arc.catchup.compose_subject_prefix", subjectText)
        store.composeState.body = ComposeSignatureHelper.applyInitialSignature(
            body: memo.targetText, signature: store.signatureForAccount(id: acctId, context: .newMessage)
        )
        store.composeState.suggestedTranslateLanguage = memo.targetLanguage.resolved(forLocaleCode: localeCode)
        openWindow(id: "compose")
        dismiss()
    }

    // MARK: - Helper Badges & Formatters

    @ViewBuilder
    private func sourceBadge(for report: ThreadTimelineAiArcReport) -> some View {
        if report.isDemo {
            pillBadge(s("thread.arc.badge.demo"), icon: "sparkles", fg: palette.accentWarning, bg: palette.accentWarningSoft)
        } else if report.fromCache {
            pillBadge(s("thread.arc.badge.cached"), icon: "bolt.fill", fg: palette.accentPrimary, bg: palette.accentPrimarySoft)
        } else if report.usedLiveAi {
            pillBadge(s("thread.arc.badge.live_ai"), icon: "sparkles", fg: palette.accentAi, bg: palette.accentAiSoft)
        } else {
            pillBadge(s("thread.arc.badge.local"), icon: "doc.plaintext", fg: palette.inkSecondary, bg: palette.surfaceSubtle)
        }
    }

    @ViewBuilder
    private func factGuardPill(_ guardReport: ThreadArcFactGuardReport) -> some View {
        if guardReport.preservedTokens.isEmpty && guardReport.missingTokens.isEmpty {
            pillBadge(s("thread.arc.catchup.fact_guard_none"), icon: "checkmark.shield", fg: palette.inkSecondary, bg: palette.surfaceSubtle)
        } else if guardReport.isVerified {
            pillBadge(sf("thread.arc.catchup.fact_guard_ok", Int64(guardReport.preservedTokens.count)), icon: "checkmark.shield.fill", fg: palette.accentSuccess, bg: palette.accentSuccessSoft)
        } else {
            pillBadge(sf("thread.arc.catchup.fact_guard_warn", Int64(guardReport.missingTokens.count), guardReport.missingTokens.prefix(3).joined(separator: ", ")), icon: "exclamationmark.shield.fill", fg: palette.accentWarning, bg: palette.accentWarningSoft)
        }
    }

    private func pillBadge(_ text: String, icon: String, fg: Color, bg: Color) -> some View {
        HStack(spacing: 3.5) {
            Image(systemName: icon).font(.system(size: 9.5, weight: .semibold))
            Text(text).font(.system(size: 10, weight: .semibold)).lineLimit(1)
        }
        .foregroundStyle(fg).padding(.horizontal, 7).padding(.vertical, 2.5)
        .background(Capsule().fill(bg)).overlay(Capsule().strokeBorder(fg.opacity(0.24), lineWidth: 0.75))
        .fixedSize(horizontal: true, vertical: false)
    }

    private func formattedGapLabel(_ hours: Double) -> String {
        let totalHours = Int(hours.rounded())
        if totalHours >= 24 { return sf("thread.arc.arc.gap_days", Int64(totalHours / 24), Int64(totalHours % 24)) }
        return sf("thread.arc.arc.gap_hours", Int64(totalHours))
    }

    private func toneColors(for token: ThreadArcToneToken) -> (fg: Color, bg: Color) {
        switch token {
        case .accent: (palette.accentPrimary, palette.accentPrimarySoft)
        case .ai: (palette.accentAi, palette.accentAiSoft)
        case .success: (palette.accentSuccess, palette.accentSuccessSoft)
        case .warning: (palette.accentWarning, palette.accentWarningSoft)
        case .danger: (palette.accentDanger, palette.accentDangerSoft)
        case .neutral: (palette.inkSecondary, palette.surfaceSubtle)
        }
    }
}
