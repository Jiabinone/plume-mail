import AppKit
import PlumeAppCore
import PlumeClient
import PlumeModels
import PlumeReaderKit
import SwiftUI

/// Dedicated `820×580` Atelier studio for cross-language related-thread timeline compilation,
/// Delta & Contradiction Radar, carry-over commitment resolution, and verified bilingual replies.
struct RelatedThreadsAiSynthesizerSheetView: View {
    private enum StudioTab: String, CaseIterable, Identifiable {
        case overview, timeline, reply
        var id: String { rawValue }
    }

    @Bindable var store: AppStore
    let detail: MessageDetail
    let candidates: [RelatedThreadCandidate]
    let hydratedInputs: [RelatedThreadHydratedInput]
    @Binding var report: RelatedThreadSynthesisReport?
    @Binding var targetLanguage: TranslationTargetLanguage
    @Binding var showBilingual: Bool
    let isLoadingSynthesis: Bool
    let synthesisError: String?
    let onRefreshSynthesis: (_ forceRefresh: Bool) -> Void
    let onJumpToMessage: (String) -> Void
    let onOpenInCompose: (RelatedThreadReplyDraft) -> Void

    @Environment(\.dismiss) private var dismiss
    @Environment(\.openSettings) private var openSettings
    @Environment(\.plumePalette) private var palette
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    @State private var activeTab: StudioTab = .overview
    @State private var replyLanguage: TranslationTargetLanguage = .en
    @State private var replyTone: RelatedThreadReplyTone = .diplomatic
    @State private var replyInstruction: String = ""
    @State private var replyDraft: RelatedThreadReplyDraft? = nil
    @State private var isGeneratingReply: Bool = false
    @State private var isTranslatingTimeline: Bool = false
    @State private var replyError: String? = nil
    @State private var didCopyMarkdown: Bool = false
    @State private var replyTask: Task<Void, Never>? = nil
    @State private var timelineTask: Task<Void, Never>? = nil
    @State private var copyResetTask: Task<Void, Never>? = nil

    private var localeCode: String { store.effectiveLocaleCode }
    private var nativeLanguage: TranslationTargetLanguage { TranslationTargetLanguage.from(code: localeCode) }
    private var isAiLive: Bool { store.settings.ai.enabled }
    private var isDemoActive: Bool { store.isDemoMode || store.launchDemoMode || CommandLine.arguments.contains("--demo") }
    private var canRunAi: Bool { isAiLive || isDemoActive }

    private func s(_ key: String) -> String { RelatedThreadsAiL10n.string(key, localeCode: localeCode) }
    private func sf(_ key: String, _ args: CVarArg...) -> String { RelatedThreadsAiL10n.format(key, localeCode: localeCode, arguments: args) }

    var body: some View {
        VStack(spacing: 0) {
            headerBar
            Rectangle().fill(palette.borderSubtle).frame(height: 1)
            tabBar
            Rectangle().fill(palette.borderSubtle).frame(height: 1)
            studioContent.frame(maxWidth: .infinity, maxHeight: .infinity)
            Rectangle().fill(palette.borderSubtle).frame(height: 1)
            footerBar
        }
        .frame(width: 820, height: 580)
        .background(palette.canvasDetail)
        .onAppear {
            let bodyText = RelatedThreadsAiEngine.extractPlainBody(from: detail)
            replyLanguage = RelatedThreadsAiEngine.detectLanguage(for: "\(detail.summary.subject)\n\(bodyText)")
            if report == nil && !isLoadingSynthesis { onRefreshSynthesis(false) }
            if isDemoActive && replyDraft == nil { generateReply() }
        }
        .onDisappear {
            replyTask?.cancel(); replyTask = nil
            timelineTask?.cancel(); timelineTask = nil
            copyResetTask?.cancel(); copyResetTask = nil
        }
    }

    // MARK: - Header & Tabs

    private var headerBar: some View {
        HStack(spacing: PlumeMetrics.space3) {
            ZStack {
                PlumeMetrics.roundedShape(PlumeMetrics.radiusSm + 1).fill(palette.accentAiSoft)
                PlumeMetrics.roundedShape(PlumeMetrics.radiusSm + 1).strokeBorder(palette.accentAi.opacity(palette.isDark ? 0.36 : 0.22), lineWidth: 1)
                Image(systemName: "point.3.connected.trianglepath.dotted").font(.system(size: 13, weight: .semibold)).foregroundStyle(palette.accentAi)
            }
            .frame(width: 30, height: 30)

            VStack(alignment: .leading, spacing: 1.5) {
                Text(s("rt_ai.studio.title")).plumeFont(PlumeTypography.cardTitle).foregroundStyle(palette.inkPrimary).lineLimit(1)
                Text(s("rt_ai.studio.subtitle")).plumeFont(PlumeTypography.caption).foregroundStyle(palette.inkSecondary).lineLimit(1)
            }
            Spacer(minLength: PlumeMetrics.space2)

            Menu {
                ForEach(TranslationTargetLanguage.allCases) { lang in
                    Button { targetLanguage = lang } label: {
                        HStack { Text(lang.nativeName); if lang == targetLanguage { Image(systemName: "checkmark") } }
                    }
                }
            } label: {
                HStack(spacing: 4) {
                    Image(systemName: "globe").font(.system(size: 10.5, weight: .semibold))
                    Text(targetLanguage.nativeName).font(.system(size: 11, weight: .medium)).lineLimit(1)
                }
                .foregroundStyle(palette.inkPrimary)
                .padding(.horizontal, 8).padding(.vertical, 4)
                .background(PlumeMetrics.roundedShape(PlumeMetrics.radiusXs).fill(palette.surfaceSubtle))
                .overlay(PlumeMetrics.roundedShape(PlumeMetrics.radiusXs).strokeBorder(palette.borderSubtle, lineWidth: 0.75))
            }
            .menuStyle(.borderlessButton).fixedSize().help(s("rt_ai.studio.target_lang"))

            Toggle(s("rt_ai.studio.bilingual_toggle"), isOn: $showBilingual).toggleStyle(.checkbox).controlSize(.small).font(.system(size: 11))

            Button { onRefreshSynthesis(true) } label: {
                Label(s("rt_ai.studio.refresh"), systemImage: "arrow.clockwise").plumeFont(PlumeTypography.caption).fontWeight(.medium)
            }
            .buttonStyle(SettingsActionButtonStyle(variant: .secondary, compact: true)).disabled(isLoadingSynthesis)

            Button { dismiss() } label: { Text(s("rt_ai.studio.close")).plumeFont(PlumeTypography.caption).fontWeight(.medium) }
                .buttonStyle(SettingsActionButtonStyle(variant: .secondary, compact: true))
                .keyboardShortcut(.escape, modifiers: [])
        }
        .padding(.horizontal, PlumeMetrics.space4).padding(.vertical, PlumeMetrics.space2 + 2).background(palette.canvasDetail)
    }

    private var tabBar: some View {
        let deltaCount = Int64(report?.deltas.count ?? 0)
        let timelineCount = Int64(report?.timeline.count ?? (candidates.count + 1))
        return HStack(spacing: PlumeMetrics.space2) {
            tabPill(.overview, title: sf("rt_ai.tab.overview", deltaCount), icon: "waveform.path.ecg")
            tabPill(.timeline, title: sf("rt_ai.tab.timeline", timelineCount), icon: "clock.arrow.circlepath")
            tabPill(.reply, title: s("rt_ai.tab.reply"), icon: "text.bubble.fill")
            Spacer()
            if isLoadingSynthesis || isTranslatingTimeline { ProgressView().controlSize(.mini).scaleEffect(0.75) }
        }
        .padding(.horizontal, PlumeMetrics.space4).padding(.vertical, 6).background(palette.surfaceCard.opacity(0.65))
    }

    private func tabPill(_ tab: StudioTab, title: String, icon: String) -> some View {
        let isActive = activeTab == tab
        return Button {
            PlumeMotion.perform(PlumeMotion.snappy, reduceMotion: reduceMotion) { activeTab = tab }
        } label: {
            HStack(spacing: 5) {
                Image(systemName: icon).font(.system(size: 10.5, weight: .semibold))
                Text(title).font(.system(size: 11.5, weight: isActive ? .semibold : .medium))
            }
            .foregroundStyle(isActive ? palette.inkOnAccent : palette.inkSecondary)
            .padding(.horizontal, 10).padding(.vertical, 4.5)
            .background(Capsule().fill(isActive ? palette.accentPrimary : palette.surfaceSubtle))
        }
        .buttonStyle(.plain).focusEffectDisabled()
    }

    // MARK: - Studio Router

    @ViewBuilder
    private var studioContent: some View {
        if isLoadingSynthesis && report == nil {
            VStack(spacing: PlumeMetrics.space2) {
                ProgressView().controlSize(.regular)
                Text(s("rt_ai.drawer.loading")).plumeFont(PlumeTypography.caption).foregroundStyle(palette.inkSecondary)
            }.frame(maxWidth: .infinity, maxHeight: .infinity)
        } else if let synthesisError, report == nil {
            VStack(spacing: PlumeMetrics.space2) {
                Image(systemName: "exclamationmark.triangle.fill").font(.system(size: 20, weight: .semibold)).foregroundStyle(palette.accentDanger)
                Text(synthesisError).plumeFont(PlumeTypography.caption).foregroundStyle(palette.accentDanger).multilineTextAlignment(.center).padding(.horizontal, PlumeMetrics.space5)
                Button(s("rt_ai.drawer.retry")) { onRefreshSynthesis(true) }.buttonStyle(SettingsActionButtonStyle(variant: .secondary, compact: true))
            }.frame(maxWidth: .infinity, maxHeight: .infinity)
        } else {
            switch activeTab {
            case .overview: overviewTab
            case .timeline: timelineTab
            case .reply: replyTab
            }
        }
    }

    // MARK: - Tab 1: Overview & Deltas

    @ViewBuilder
    private var overviewTab: some View {
        if let report {
            ScrollView {
                VStack(alignment: .leading, spacing: PlumeMetrics.space3) {
                    narrativeCard(report)
                    factGuardBanner(report.factGuard)
                    deltasSection(report.deltas)
                    carryOverPreviewSection(report)
                }.padding(PlumeMetrics.space4)
            }
        }
    }

    private func narrativeCard(_ report: RelatedThreadSynthesisReport) -> some View {
        VStack(alignment: .leading, spacing: PlumeMetrics.space2) {
            HStack(spacing: 6) {
                Image(systemName: "sparkles").font(.system(size: 11, weight: .semibold)).foregroundStyle(palette.accentAi)
                Text(s("rt_ai.overview.narrative_title")).font(.system(size: 11, weight: .semibold)).foregroundStyle(palette.inkTertiary)
                Spacer()
                Text(report.targetLanguage.nativeName).font(.system(size: 10, weight: .semibold)).foregroundStyle(palette.accentPrimary)
                    .padding(.horizontal, 7).padding(.vertical, 2).background(Capsule().fill(palette.accentPrimarySoft))
            }
            Text(report.headline).plumeFont(PlumeTypography.cardTitle).foregroundStyle(palette.inkPrimary)
            Text(report.executiveNarrative).plumeFont(PlumeTypography.body).foregroundStyle(palette.inkPrimary).textSelection(.enabled)
            if showBilingual, let biNarrative = report.bilingualNarrative, !biNarrative.isEmpty {
                VStack(alignment: .leading, spacing: 3) {
                    Text(sf("rt_ai.overview.bilingual_ref", report.secondaryLanguage?.nativeName ?? nativeLanguage.nativeName))
                        .font(.system(size: 10, weight: .semibold)).foregroundStyle(palette.accentAi)
                    if let biHeadline = report.bilingualHeadline, !biHeadline.isEmpty {
                        Text(biHeadline).font(.system(size: 12, weight: .semibold)).foregroundStyle(palette.inkPrimary)
                    }
                    Text(biNarrative).plumeFont(PlumeTypography.callout).foregroundStyle(palette.inkSecondary).textSelection(.enabled)
                }
                .padding(PlumeMetrics.space2).frame(maxWidth: .infinity, alignment: .leading)
                .background(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm).fill(palette.accentAiSoft.opacity(0.5)))
            }
        }
        .padding(PlumeMetrics.space3)
        .background(PlumeMetrics.roundedShape(PlumeMetrics.radiusMd).fill(palette.surfaceCard))
        .overlay(PlumeMetrics.roundedShape(PlumeMetrics.radiusMd).strokeBorder(palette.borderSubtle, lineWidth: 1))
    }

    private func factGuardBanner(_ guardResult: RelatedThreadFactGuardResult) -> some View {
        let isHealthy = guardResult.isHealthy
        let text = isHealthy
            ? sf("rt_ai.overview.fact_banner_ok", Int64(guardResult.verifiedTokens.count), Int64(guardResult.validCitations.count))
            : sf("rt_ai.overview.fact_banner_warn", (guardResult.missingOrChangedTokens + guardResult.invalidCitations.map { "[#\($0)]" }).joined(separator: ", "))
        return HStack(spacing: 8) {
            Image(systemName: isHealthy ? "checkmark.shield.fill" : "exclamationmark.triangle.fill")
                .font(.system(size: 12, weight: .semibold)).foregroundStyle(isHealthy ? palette.accentSuccess : palette.accentWarning)
            Text(text).font(.system(size: 11, weight: .medium)).foregroundStyle(isHealthy ? palette.inkPrimary : palette.accentWarning)
            Spacer()
        }
        .padding(.horizontal, PlumeMetrics.space3).padding(.vertical, 8)
        .background(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm).fill(isHealthy ? palette.accentSuccessSoft : palette.accentWarningSoft))
    }

    private func deltasSection(_ deltas: [RelatedThreadDeltaItem]) -> some View {
        VStack(alignment: .leading, spacing: PlumeMetrics.space2) {
            Text(s("rt_ai.overview.deltas_title")).plumeFont(PlumeTypography.sectionHeader).foregroundStyle(palette.inkSecondary)
            if deltas.isEmpty {
                Text(s("rt_ai.overview.deltas_empty")).plumeFont(PlumeTypography.caption).foregroundStyle(palette.inkTertiary)
                    .padding(PlumeMetrics.space3).frame(maxWidth: .infinity, alignment: .leading)
                    .background(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm).fill(palette.surfaceCard))
            } else {
                ForEach(deltas) { deltaCard($0) }
            }
        }
    }

    private func deltaCard(_ delta: RelatedThreadDeltaItem) -> some View {
        let (fg, bg): (Color, Color) = switch delta.severity {
        case .high: (palette.accentDanger, palette.accentDangerSoft)
        case .medium: (palette.accentWarning, palette.accentWarningSoft)
        case .info: (palette.accentPrimary, palette.accentPrimarySoft)
        }
        let targetMsgId = report?.citation(for: delta.earlierCitationIndex)?.messageId
        return VStack(alignment: .leading, spacing: 6) {
            HStack(spacing: 6) {
                Label(delta.severity.localizedTitle(localeCode: localeCode), systemImage: delta.severity.systemImage)
                    .font(.system(size: 10, weight: .semibold)).foregroundStyle(fg)
                    .padding(.horizontal, 7).padding(.vertical, 2.5).background(Capsule().fill(bg))
                Text(delta.topic).font(.system(size: 12.5, weight: .semibold)).foregroundStyle(palette.inkPrimary)
                Spacer()
                if let targetMsgId {
                    Button { onJumpToMessage(targetMsgId); dismiss() } label: {
                        Text(sf("rt_ai.overview.earlier_label", Int64(delta.earlierCitationIndex)))
                            .font(.system(size: 10.5, weight: .semibold)).foregroundStyle(palette.accentPrimary)
                    }.buttonStyle(.plain).help(sf("rt_ai.drawer.jump_thread", Int64(delta.earlierCitationIndex)))
                }
            }
            HStack(spacing: PlumeMetrics.space2) {
                valueBox(title: sf("rt_ai.overview.earlier_label", Int64(delta.earlierCitationIndex)), value: delta.earlierValue, tint: palette.inkSecondary)
                Image(systemName: "arrow.right").font(.system(size: 10, weight: .bold)).foregroundStyle(fg)
                valueBox(title: s("rt_ai.overview.current_label"), value: delta.currentValue, tint: fg)
            }
            Text(delta.explanation).plumeFont(PlumeTypography.callout).foregroundStyle(palette.inkPrimary)
            if showBilingual, let sec = delta.secondaryExplanation, !sec.isEmpty {
                Text(sec).font(.system(size: 11)).foregroundStyle(palette.inkSecondary)
            }
        }
        .padding(PlumeMetrics.space3)
        .background(PlumeMetrics.roundedShape(PlumeMetrics.radiusMd).fill(palette.surfaceCard))
        .overlay(PlumeMetrics.roundedShape(PlumeMetrics.radiusMd).strokeBorder(palette.borderSubtle, lineWidth: 1))
    }

    private func valueBox(title: String, value: String, tint: Color) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(title).font(.system(size: 9.5, weight: .semibold)).foregroundStyle(palette.inkTertiary)
            Text(value).font(.system(size: 11.5, weight: .semibold)).foregroundStyle(tint).lineLimit(2)
        }
        .padding(.horizontal, 8).padding(.vertical, 5).frame(maxWidth: .infinity, alignment: .leading)
        .background(PlumeMetrics.roundedShape(PlumeMetrics.radiusXs).fill(palette.surfaceSubtle))
    }

    private func carryOverPreviewSection(_ report: RelatedThreadSynthesisReport) -> some View {
        VStack(alignment: .leading, spacing: PlumeMetrics.space2) {
            Text(sf("rt_ai.overview.carryover_preview_title", Int64(report.carryOverItems.count)))
                .plumeFont(PlumeTypography.sectionHeader).foregroundStyle(palette.inkSecondary)
            if report.carryOverItems.isEmpty {
                Text(s("rt_ai.overview.carryover_empty")).plumeFont(PlumeTypography.caption).foregroundStyle(palette.inkTertiary)
                    .padding(PlumeMetrics.space3).frame(maxWidth: .infinity, alignment: .leading)
                    .background(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm).fill(palette.surfaceCard))
            } else {
                ForEach(report.carryOverItems) { item in
                    HStack(alignment: .top, spacing: 8) {
                        Text("[#\(item.sourceCitationIndex)]").font(.system(size: 10.5, weight: .bold).monospacedDigit()).foregroundStyle(palette.accentPrimary)
                        VStack(alignment: .leading, spacing: 2) {
                            Text(item.sourceSender).font(.system(size: 10.5, weight: .semibold)).foregroundStyle(palette.inkSecondary)
                            Text(item.questionOrCommitment).plumeFont(PlumeTypography.callout).foregroundStyle(palette.inkPrimary)
                            if showBilingual, let note = item.bilingualNote, !note.isEmpty {
                                Text(note).font(.system(size: 10.5)).foregroundStyle(palette.inkSecondary)
                            }
                        }
                        Spacer()
                    }
                    .padding(PlumeMetrics.space2 + 2)
                    .background(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm).fill(palette.surfaceCard))
                    .overlay(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm).strokeBorder(palette.borderSubtle, lineWidth: 0.75))
                }
            }
        }
    }

    // MARK: - Tab 2: Bilingual Timeline

    @ViewBuilder
    private var timelineTab: some View {
        if let report {
            VStack(spacing: 0) {
                HStack {
                    Spacer()
                    Button { translateTimelineSegments() } label: {
                        HStack(spacing: 5) {
                            if isTranslatingTimeline { ProgressView().controlSize(.mini).scaleEffect(0.7) }
                            else { Image(systemName: "character.book.closed").font(.system(size: 10.5, weight: .semibold)) }
                            Text(s(isTranslatingTimeline ? "rt_ai.timeline.translating" : "rt_ai.timeline.translate_all")).font(.system(size: 11, weight: .medium))
                        }
                    }
                    .buttonStyle(SettingsActionButtonStyle(variant: .secondary, compact: true))
                    .disabled(isTranslatingTimeline || !canRunAi)
                }.padding(.horizontal, PlumeMetrics.space4).padding(.vertical, 8)

                ScrollView {
                    VStack(alignment: .leading, spacing: PlumeMetrics.space2 + 2) {
                        ForEach(report.timeline) { timelineCard($0) }
                    }.padding(.horizontal, PlumeMetrics.space4).padding(.bottom, PlumeMetrics.space4)
                }
            }
        }
    }

    private func timelineCard(_ entry: RelatedThreadTimelineEntry) -> some View {
        let dateStr = PlumeDateFormatterPool.shared.string(from: Date(timeIntervalSince1970: TimeInterval(entry.dateTs)), dateFormat: "yyyy-MM-dd HH:mm", locale: Locale(identifier: "en_US_POSIX"))
        return VStack(alignment: .leading, spacing: 6) {
            HStack(spacing: 6) {
                if entry.isCurrentMessage {
                    Text(s("rt_ai.timeline.current_badge")).font(.system(size: 10, weight: .bold)).foregroundStyle(palette.inkOnAccent)
                        .padding(.horizontal, 7).padding(.vertical, 2).background(Capsule().fill(palette.accentPrimary))
                } else if let idx = entry.citationIndex {
                    Text("[#\(idx)]").font(.system(size: 10.5, weight: .bold).monospacedDigit()).foregroundStyle(palette.accentPrimary)
                        .padding(.horizontal, 6).padding(.vertical, 2).background(Capsule().fill(palette.accentPrimarySoft))
                }
                Text(entry.senderLabel).font(.system(size: 12, weight: .semibold)).foregroundStyle(palette.inkPrimary).lineLimit(1)
                Text(entry.detectedLanguage.nativeName).font(.system(size: 9.5, weight: .semibold)).foregroundStyle(palette.accentAi)
                    .padding(.horizontal, 6).padding(.vertical, 1.5).background(Capsule().fill(palette.accentAiSoft))
                if entry.usedSnippetFallback {
                    Text(s("rt_ai.timeline.snippet_fallback")).font(.system(size: 9.5, weight: .medium)).foregroundStyle(palette.inkTertiary)
                }
                Spacer()
                Text(dateStr).plumeFont(PlumeTypography.timestamp).foregroundStyle(palette.inkTertiary)
                if !entry.isCurrentMessage {
                    Button { onJumpToMessage(entry.messageId); dismiss() } label: {
                        Label(s("rt_ai.timeline.jump"), systemImage: "arrow.up.right.square").font(.system(size: 10.5, weight: .medium))
                    }.buttonStyle(SettingsActionButtonStyle(variant: .secondary, compact: true))
                }
            }
            Text(entry.subject).font(.system(size: 12, weight: .medium)).foregroundStyle(palette.inkSecondary)
            Text(entry.summary).plumeFont(PlumeTypography.callout).foregroundStyle(palette.inkPrimary).fixedSize(horizontal: false, vertical: true)
            if showBilingual, let bi = entry.bilingualSummary, !bi.isEmpty {
                VStack(alignment: .leading, spacing: 2) {
                    Text(sf("rt_ai.timeline.bilingual_summary", report?.secondaryLanguage?.nativeName ?? nativeLanguage.nativeName)).font(.system(size: 9.5, weight: .semibold)).foregroundStyle(palette.accentAi)
                    Text(bi).font(.system(size: 11)).foregroundStyle(palette.inkSecondary).fixedSize(horizontal: false, vertical: true)
                }
                .padding(6).frame(maxWidth: .infinity, alignment: .leading)
                .background(PlumeMetrics.roundedShape(PlumeMetrics.radiusXs).fill(palette.accentAiSoft.opacity(0.45)))
            }
            if !entry.reasonTags.isEmpty {
                HStack(spacing: 5) {
                    ForEach(Array(entry.reasonTags.prefix(3).enumerated()), id: \.offset) { _, tag in
                        Text(RelatedThreadsL10n.reasonLabel(for: tag.asReason, localeCode: localeCode))
                            .font(.system(size: 9.5, weight: .semibold)).foregroundStyle(palette.inkSecondary)
                            .padding(.horizontal, 6).padding(.vertical, 2).background(Capsule().fill(palette.surfaceSubtle))
                    }
                }
            }
        }
        .padding(PlumeMetrics.space3)
        .background(PlumeMetrics.roundedShape(PlumeMetrics.radiusMd).fill(palette.surfaceCard))
        .overlay(PlumeMetrics.roundedShape(PlumeMetrics.radiusMd).strokeBorder(entry.isCurrentMessage ? palette.accentPrimary.opacity(0.45) : palette.borderSubtle, lineWidth: 1))
    }

    // MARK: - Tab 3: Context Reply

    private var replyTab: some View {
        HStack(spacing: 0) {
            replyControlsColumn.frame(width: 284)
            Rectangle().fill(palette.borderSubtle).frame(width: 1)
            replyDraftColumn.frame(maxWidth: .infinity, maxHeight: .infinity)
        }
    }

    private var replyControlsColumn: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: PlumeMetrics.space3) {
                VStack(alignment: .leading, spacing: 5) {
                    HStack {
                        Text(s("rt_ai.reply.carryover_title")).font(.system(size: 10.5, weight: .semibold)).foregroundStyle(palette.inkTertiary)
                        Spacer()
                        Button(s("rt_ai.reply.select_all")) { setAllCarryOver(selected: true) }.font(.system(size: 10, weight: .medium)).buttonStyle(.plain).foregroundStyle(palette.accentPrimary)
                        Button(s("rt_ai.reply.clear_all")) { setAllCarryOver(selected: false) }.font(.system(size: 10, weight: .medium)).buttonStyle(.plain).foregroundStyle(palette.inkSecondary)
                    }
                    Text(s("rt_ai.reply.carryover_hint")).font(.system(size: 10)).foregroundStyle(palette.inkSecondary)
                    let items = report?.carryOverItems ?? []
                    if items.isEmpty {
                        Text(s("rt_ai.overview.carryover_empty")).font(.system(size: 10.5)).foregroundStyle(palette.inkTertiary).padding(.vertical, 4)
                    } else {
                        ForEach(Array(items.enumerated()), id: \.element.id) { idx, item in
                            Toggle(isOn: Binding(get: { report?.carryOverItems[safe: idx]?.isSelected ?? false }, set: { report?.carryOverItems[safe: idx]?.isSelected = $0 })) {
                                VStack(alignment: .leading, spacing: 1.5) {
                                    Text("[#\(item.sourceCitationIndex)] \(item.sourceSender)").font(.system(size: 9.5, weight: .semibold)).foregroundStyle(palette.accentPrimary)
                                    Text(item.questionOrCommitment).font(.system(size: 10.5)).foregroundStyle(palette.inkPrimary).fixedSize(horizontal: false, vertical: true)
                                }
                            }.toggleStyle(.checkbox).controlSize(.small)
                        }
                    }
                }

                VStack(alignment: .leading, spacing: 4) {
                    Text(s("rt_ai.reply.lang_label")).font(.system(size: 10.5, weight: .semibold)).foregroundStyle(palette.inkTertiary)
                    Picker("", selection: $replyLanguage) { ForEach(TranslationTargetLanguage.allCases) { Text($0.nativeName).tag($0) } }.labelsHidden().controlSize(.small)
                }

                VStack(alignment: .leading, spacing: 5) {
                    Text(s("rt_ai.reply.tone_label")).font(.system(size: 10.5, weight: .semibold)).foregroundStyle(palette.inkTertiary)
                    PlumeFlowLayout(horizontalSpacing: 5, verticalSpacing: 5) {
                        ForEach(RelatedThreadReplyTone.allCases) { tone in
                            let isActive = replyTone == tone
                            Button { replyTone = tone } label: {
                                HStack(spacing: 4) {
                                    Image(systemName: tone.systemImage).font(.system(size: 9.5, weight: .semibold))
                                    Text(tone.localizedTitle(localeCode: localeCode)).font(.system(size: 10.5, weight: isActive ? .semibold : .medium))
                                }
                                .foregroundStyle(isActive ? palette.inkOnAccent : palette.inkSecondary)
                                .padding(.horizontal, 8).padding(.vertical, 4)
                                .background(Capsule().fill(isActive ? palette.accentPrimary : palette.surfaceSubtle))
                            }.buttonStyle(.plain).focusEffectDisabled()
                        }
                    }
                }

                VStack(alignment: .leading, spacing: 4) {
                    Text(s("rt_ai.reply.instruction_label")).font(.system(size: 10.5, weight: .semibold)).foregroundStyle(palette.inkTertiary)
                    TextField(s("rt_ai.reply.instruction_placeholder"), text: $replyInstruction, axis: .vertical)
                        .textFieldStyle(.plain).font(.system(size: 11)).lineLimit(2...4).padding(6)
                        .background(PlumeMetrics.roundedShape(PlumeMetrics.radiusXs).fill(palette.surfaceSubtle))
                        .overlay(PlumeMetrics.roundedShape(PlumeMetrics.radiusXs).strokeBorder(palette.borderSubtle, lineWidth: 0.75))
                }

                Button { generateReply() } label: {
                    HStack(spacing: 5) {
                        Image(systemName: "sparkles").font(.system(size: 11, weight: .semibold))
                        Text(s(replyDraft == nil ? "rt_ai.reply.generate" : "rt_ai.reply.regenerate")).plumeFont(PlumeTypography.caption).fontWeight(.semibold)
                    }.frame(maxWidth: .infinity)
                }
                .buttonStyle(SettingsActionButtonStyle(variant: .primary, compact: true)).disabled(isGeneratingReply || !canRunAi)
            }.padding(PlumeMetrics.space3)
        }.background(palette.surfaceCard.opacity(0.65))
    }

    @ViewBuilder
    private var replyDraftColumn: some View {
        if isGeneratingReply {
            VStack(spacing: PlumeMetrics.space2) {
                ProgressView().controlSize(.regular)
                Text(s("rt_ai.reply.generating")).plumeFont(PlumeTypography.caption).foregroundStyle(palette.inkSecondary)
            }.frame(maxWidth: .infinity, maxHeight: .infinity)
        } else if let replyError {
            VStack(spacing: PlumeMetrics.space2) {
                Image(systemName: "exclamationmark.triangle.fill").font(.system(size: 20, weight: .semibold)).foregroundStyle(palette.accentDanger)
                Text(replyError).plumeFont(PlumeTypography.caption).foregroundStyle(palette.accentDanger).multilineTextAlignment(.center).padding(.horizontal, PlumeMetrics.space4)
                Button(s("rt_ai.drawer.retry")) { generateReply() }.buttonStyle(SettingsActionButtonStyle(variant: .secondary, compact: true))
            }.frame(maxWidth: .infinity, maxHeight: .infinity)
        } else if let draft = replyDraft {
            let liveCheck = RelatedThreadsAiEngine.verifyReplyFacts(subject: draft.subject, body: draft.body, detail: detail, hydrated: hydratedInputs)
            ScrollView {
                VStack(alignment: .leading, spacing: PlumeMetrics.space2 + 2) {
                    VStack(alignment: .leading, spacing: 3) {
                        Text(s("rt_ai.reply.subject_label")).font(.system(size: 10, weight: .semibold)).foregroundStyle(palette.inkTertiary)
                        TextField("", text: Binding(get: { replyDraft?.subject ?? "" }, set: { replyDraft?.subject = $0 }))
                            .textFieldStyle(.plain).font(.system(size: 12, weight: .medium)).padding(.horizontal, 8).padding(.vertical, 5)
                            .background(PlumeMetrics.roundedShape(PlumeMetrics.radiusXs).fill(palette.surfaceCard))
                            .overlay(PlumeMetrics.roundedShape(PlumeMetrics.radiusXs).strokeBorder(palette.borderSubtle, lineWidth: 1))
                    }
                    VStack(alignment: .leading, spacing: 3) {
                        Text(sf("rt_ai.reply.body_label", draft.targetLanguage.nativeName)).font(.system(size: 10, weight: .semibold)).foregroundStyle(palette.inkTertiary)
                        TextEditor(text: Binding(get: { replyDraft?.body ?? "" }, set: { replyDraft?.body = $0 }))
                            .font(.system(size: 11.5)).scrollContentBackground(.hidden).padding(6).frame(minHeight: 165, maxHeight: 220)
                            .background(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm).fill(palette.surfaceCard))
                            .overlay(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm).strokeBorder(palette.borderSubtle, lineWidth: 1))
                    }
                    if !draft.backTranslation.isEmpty {
                        VStack(alignment: .leading, spacing: 4) {
                            HStack(spacing: 4) {
                                Image(systemName: "character.bubble").font(.system(size: 10, weight: .semibold)).foregroundStyle(palette.accentAi)
                                Text(sf("rt_ai.reply.back_translation_title", nativeLanguage.nativeName)).font(.system(size: 10.5, weight: .semibold)).foregroundStyle(palette.inkPrimary)
                            }
                            Text(draft.backTranslation).font(.system(size: 11)).foregroundStyle(palette.inkSecondary).fixedSize(horizontal: false, vertical: true).textSelection(.enabled)
                        }
                        .padding(PlumeMetrics.space2).frame(maxWidth: .infinity, alignment: .leading)
                        .background(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm).fill(palette.accentAiSoft.opacity(0.45)))
                        .overlay(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm).strokeBorder(palette.accentAi.opacity(0.22), lineWidth: 0.75))
                    }
                    replyFactGuardBox(liveCheck)
                }.padding(PlumeMetrics.space3)
            }
        } else {
            VStack(spacing: PlumeMetrics.space2) {
                Image(systemName: "text.bubble.fill").font(.system(size: 22, weight: .medium)).foregroundStyle(palette.accentAi)
                Text(s("rt_ai.reply.empty_cta")).plumeFont(PlumeTypography.caption).foregroundStyle(palette.inkSecondary).multilineTextAlignment(.center).padding(.horizontal, PlumeMetrics.space5)
                Button(s("rt_ai.reply.generate")) { generateReply() }.buttonStyle(SettingsActionButtonStyle(variant: .primary, compact: true)).disabled(!canRunAi)
            }.frame(maxWidth: .infinity, maxHeight: .infinity)
        }
    }

    private func replyFactGuardBox(_ check: RelatedThreadFactGuardResult) -> some View {
        HStack(spacing: 6) {
            Image(systemName: check.isHealthy ? "checkmark.shield.fill" : "exclamationmark.triangle.fill")
                .font(.system(size: 10.5, weight: .semibold)).foregroundStyle(check.isHealthy ? palette.accentSuccess : palette.accentWarning)
            Text(check.isHealthy ? s("rt_ai.reply.fact_ok") : sf("rt_ai.reply.fact_warn", (check.missingOrChangedTokens + check.invalidCitations.map { "[#\($0)]" }).joined(separator: ", ")))
                .font(.system(size: 10.5, weight: .medium)).foregroundStyle(check.isHealthy ? palette.accentSuccess : palette.accentWarning)
            Spacer()
        }
        .padding(PlumeMetrics.space2)
        .background(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm).fill(palette.surfaceSubtle.opacity(0.75)))
        .overlay(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm).strokeBorder(palette.borderSubtle, lineWidth: 0.75))
    }

    // MARK: - Footer & Actions

    private var footerBar: some View {
        HStack(spacing: PlumeMetrics.space2) {
            if !canRunAi {
                HStack(spacing: 6) {
                    Image(systemName: "sparkles").font(.system(size: 11)).foregroundStyle(palette.accentAi)
                    Text(s("rt_ai.reply.ai_disabled_notice")).font(.system(size: 10.5)).foregroundStyle(palette.inkSecondary).lineLimit(1)
                    Button(s("rt_ai.drawer.open_settings")) {
                        dismiss(); store.selectedSettingsTab = .ai; openSettings()
                    }.buttonStyle(SettingsActionButtonStyle(variant: .secondary, compact: true))
                }
            }
            Spacer(minLength: PlumeMetrics.space2)
            Button { copyMarkdownBrief() } label: {
                Label(s(didCopyMarkdown ? "rt_ai.studio.copied" : "rt_ai.studio.copy_markdown"), systemImage: didCopyMarkdown ? "checkmark" : "doc.on.doc")
                    .plumeFont(PlumeTypography.caption).fontWeight(.medium)
            }.buttonStyle(SettingsActionButtonStyle(variant: .secondary, compact: true)).disabled(report == nil)

            Button {
                if let replyDraft { onOpenInCompose(replyDraft); dismiss() }
            } label: {
                Label(s("rt_ai.studio.open_compose"), systemImage: "paperplane.fill").plumeFont(PlumeTypography.caption).fontWeight(.semibold)
            }.buttonStyle(SettingsActionButtonStyle(variant: .primary, compact: true)).disabled(replyDraft == nil)
        }
        .padding(.horizontal, PlumeMetrics.space4).padding(.vertical, PlumeMetrics.space2 + 1).background(palette.surfaceCard)
    }

    private func setAllCarryOver(selected: Bool) {
        guard var current = report else { return }
        for idx in current.carryOverItems.indices { current.carryOverItems[idx].isSelected = selected }
        report = current
    }

    private func translateTimelineSegments() {
        guard let currentReport = report, !isTranslatingTimeline else { return }
        if isDemoActive {
            var updated = currentReport
            updated.timeline = updated.timeline.map { entry in
                var copy = entry
                if (copy.bilingualSummary ?? "").isEmpty {
                    copy.bilingualSummary = nativeLanguage == .zhHans ? "【双语摘要】\(copy.senderLabel)：\(copy.summary)" : "[Bilingual] \(copy.senderLabel): \(copy.summary)"
                }
                return copy
            }
            report = updated
            return
        }
        guard isAiLive else { return }
        let batch = RelatedThreadsAiEngine.encodeTimelineForTranslation(entries: currentReport.timeline, targetLanguage: nativeLanguage)
        guard !batch.entriesToTranslate.isEmpty else { return }
        isTranslatingTimeline = true
        timelineTask?.cancel()
        timelineTask = Task { @MainActor in
            defer { isTranslatingTimeline = false }
            guard let tr = try? await store.client.aiTranslateText(subject: currentReport.headline, body: batch.encodedBody, targetLanguage: nativeLanguage.aiLanguageCode), !Task.isCancelled else { return }
            let decoded = RelatedThreadsAiEngine.decodeTranslatedTimeline(rawBody: tr.translatedBody, entries: batch.entriesToTranslate)
            var updated = currentReport
            updated.timeline = updated.timeline.map { entry in
                var copy = entry
                if let bi = decoded[entry.id], !bi.isEmpty { copy.bilingualSummary = bi }
                return copy
            }
            report = updated
        }
    }

    private func generateReply() {
        replyTask?.cancel(); replyError = nil
        let selectedIds = Set((report?.carryOverItems ?? []).filter(\.isSelected).map(\.id))
        let chosenLang = replyLanguage
        let chosenTone = replyTone
        if isDemoActive {
            replyDraft = RelatedThreadsAiEngine.demoReplyDraft(
                detail: detail, hydrated: hydratedInputs, report: report, selectedCarryOverIds: selectedIds,
                tone: chosenTone, targetLanguage: chosenLang, backTranslationLanguage: nativeLanguage, userInstruction: replyInstruction
            )
            return
        }
        guard isAiLive else { return }
        let corpus = [detail.summary.subject, RelatedThreadsAiEngine.extractPlainBody(from: detail)] + hydratedInputs.flatMap { [$0.message.subject, $0.bodyText] }
        let glossary = RelatedThreadsAiEngine.activeGlossaryEntries(matching: corpus, isDemo: false, localeCode: localeCode)
        let prompt = RelatedThreadsAiEngine.buildReplyPrompt(
            detail: detail, hydrated: hydratedInputs, report: report, selectedCarryOverIds: selectedIds,
            tone: chosenTone, targetLanguage: chosenLang, backTranslationLanguage: nativeLanguage,
            userInstruction: replyInstruction, glossaryEntries: glossary.entries
        )
        isGeneratingReply = true
        replyTask = Task { @MainActor in
            defer { isGeneratingReply = false }
            do {
                let res = try await store.client.aiDraftReply(messageId: detail.summary.id, instruction: prompt, outputLanguage: chosenLang.aiLanguageCode)
                guard !Task.isCancelled else { return }
                var parsed = RelatedThreadsAiEngine.parseReplyResponse(
                    rawBody: res.body, rawSubject: res.subject, detail: detail, hydrated: hydratedInputs,
                    tone: chosenTone, targetLanguage: chosenLang, backTranslationLanguage: nativeLanguage, includedCarryOverIds: Array(selectedIds)
                )
                if parsed.backTranslation.isEmpty && chosenLang != nativeLanguage,
                   let back = try? await store.client.aiTranslateText(subject: parsed.subject, body: parsed.body, targetLanguage: nativeLanguage.aiLanguageCode),
                   !Task.isCancelled {
                    parsed.backTranslation = back.translatedBody.trimmingCharacters(in: .whitespacesAndNewlines)
                }
                guard !Task.isCancelled else { return }
                replyDraft = parsed
            } catch {
                guard !Task.isCancelled else { return }
                replyError = error.localizedDescription
            }
        }
    }

    private func copyMarkdownBrief() {
        guard let report else { return }
        NSPasteboard.general.clearContents()
        NSPasteboard.general.setString(RelatedThreadsAiEngine.exportMarkdownBrief(report: report, detail: detail, localeCode: localeCode), forType: .string)
        PlumeMotion.perform(PlumeMotion.snappy, reduceMotion: reduceMotion) { didCopyMarkdown = true }
        copyResetTask?.cancel()
        copyResetTask = Task { @MainActor in
            try? await Task.sleep(for: .seconds(1.6))
            guard !Task.isCancelled else { return }
            PlumeMotion.perform(PlumeMotion.hover, reduceMotion: reduceMotion) { didCopyMarkdown = false }
        }
    }
}

private extension Array {
    subscript(safe index: Int) -> Element? {
        get { indices.contains(index) ? self[index] : nil }
        set { if indices.contains(index), let newValue { self[index] = newValue } }
    }
}
