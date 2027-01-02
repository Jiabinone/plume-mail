import PlumeAppCore
import PlumeModels
import PlumeReaderKit
import SwiftUI

/// Collapsible Plume Atelier drawer rendering AI Bilingual Thread Synthesis,
/// Semantic Decision Consensus Ledger, Cross-Language Open-Loop Radar, and Commitments.
struct ThreadBriefAiDrawerView: View {
    private enum DrawerTab: String, CaseIterable, Identifiable {
        case tldr
        case decisions
        case radar
        case commitments
        var id: String { rawValue }
    }

    let report: ThreadAiSynthesisReport?
    let isLoading: Bool
    let errorMessage: String?
    let isAiEnabled: Bool
    let isDemoActive: Bool
    let didCopyMarkdown: Bool
    let localeCode: String

    @Binding var targetLanguage: TranslationTargetLanguage

    let onRefresh: () -> Void
    let onCopyMarkdown: () -> Void
    let onOpenAlignmentStudio: () -> Void
    let onJumpToMessage: (String) -> Void
    let onOpenAiSettings: () -> Void
    let onCollapse: () -> Void

    @Environment(\.plumePalette) private var palette
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var activeTab: DrawerTab = .tldr

    private func s(_ key: String) -> String {
        ThreadBriefAiL10n.string(key, localeCode: localeCode)
    }

    private func sf(_ key: String, _ args: CVarArg...) -> String {
        String(
            format: ThreadBriefAiL10n.string(key, localeCode: localeCode),
            locale: Locale(identifier: localeCode),
            arguments: args
        )
    }

    var body: some View {
        let shape = PlumeMetrics.roundedShape(PlumeMetrics.radiusMd)
        VStack(spacing: 0) {
            drawerHeader
            Rectangle().fill(palette.borderSubtle).frame(height: 1)
            drawerBody
                .frame(maxWidth: .infinity)
                .frame(height: 224)
        }
        .background(shape.fill(palette.surfaceCard))
        .overlay(shape.strokeBorder(palette.accentAi.opacity(palette.isDark ? 0.30 : 0.20), lineWidth: 1))
        .clipShape(shape)
    }

    // MARK: - Header

    private var drawerHeader: some View {
        HStack(spacing: PlumeMetrics.space2) {
            Image(systemName: "sparkles")
                .font(.system(size: 11.5, weight: .semibold))
                .foregroundStyle(palette.accentAi)
            Text(s("tb_ai.drawer.title"))
                .plumeFont(PlumeTypography.caption)
                .fontWeight(.semibold)
                .foregroundStyle(palette.inkPrimary)
                .lineLimit(1)

            if let report {
                if !report.detectedLanguages.isEmpty {
                    pillBadge(
                        report.detectedLanguages.joined(separator: " ↔ "),
                        icon: "globe",
                        fg: palette.accentAi,
                        bg: palette.accentAiSoft
                    )
                }
                if report.isDemo {
                    pillBadge(s("tb_ai.drawer.badge.demo"), icon: "sparkles", fg: palette.accentWarning, bg: palette.accentWarningSoft)
                } else if report.isHeuristicFallback {
                    pillBadge(s("tb_ai.drawer.badge.heuristic"), icon: "doc.plaintext", fg: palette.inkSecondary, bg: palette.surfaceSubtle)
                } else if report.fromCache {
                    pillBadge(s("tb_ai.drawer.badge.cached"), icon: "bolt.fill", fg: palette.accentPrimary, bg: palette.accentPrimarySoft)
                }
                if report.glossaryAppliedCount > 0 {
                    pillBadge(
                        sf("tb_ai.drawer.badge.glossary", Int64(report.glossaryAppliedCount)),
                        icon: "character.book.closed",
                        fg: palette.inkSecondary,
                        bg: palette.surfaceSubtle
                    )
                }
            }

            Spacer(minLength: PlumeMetrics.space1)

            languageMenu

            Button { onCopyMarkdown() } label: {
                Label(
                    s(didCopyMarkdown ? "tb_ai.drawer.copied_md" : "tb_ai.drawer.copy_md"),
                    systemImage: didCopyMarkdown ? "checkmark" : "doc.on.doc"
                )
                .lineLimit(1)
            }
            .buttonStyle(SettingsActionButtonStyle(variant: .secondary, compact: true))
            .disabled(report == nil)
            .fixedSize(horizontal: true, vertical: false)

            Button { onRefresh() } label: {
                Label(s("tb_ai.drawer.refresh"), systemImage: "arrow.clockwise")
                    .lineLimit(1)
            }
            .buttonStyle(SettingsActionButtonStyle(variant: .secondary, compact: true))
            .disabled(isLoading)
            .fixedSize(horizontal: true, vertical: false)
            .help(s("tb_ai.drawer.refresh_help"))

            Button { onOpenAlignmentStudio() } label: {
                Label(s("tb_ai.drawer.open_studio"), systemImage: "paperplane.fill")
                    .lineLimit(1)
            }
            .buttonStyle(SettingsActionButtonStyle(variant: .primary, compact: true))
            .fixedSize(horizontal: true, vertical: false)

            Button { onCollapse() } label: {
                Image(systemName: "chevron.up")
                    .font(.system(size: 10, weight: .semibold))
                    .foregroundStyle(palette.inkSecondary)
                    .frame(width: 22, height: 22)
                    .background(Circle().fill(palette.surfaceSubtle))
            }
            .buttonStyle(.plain)
            .help(s("tb_ai.drawer.close"))
        }
        .padding(.horizontal, PlumeMetrics.space3)
        .padding(.vertical, 7)
        .background(palette.surfaceSubtle.opacity(0.45))
    }

    private var languageMenu: some View {
        Menu {
            ForEach(TranslationTargetLanguage.allCases) { lang in
                Button {
                    targetLanguage = lang
                } label: {
                    HStack {
                        Text(lang.nativeName)
                        if lang == targetLanguage { Image(systemName: "checkmark") }
                    }
                }
            }
        } label: {
            HStack(spacing: 4) {
                Image(systemName: "globe").font(.system(size: 10, weight: .semibold))
                Text(targetLanguage.nativeName).font(.system(size: 10.5, weight: .medium)).lineLimit(1)
            }
            .foregroundStyle(palette.inkPrimary)
            .padding(.horizontal, 7)
            .padding(.vertical, 3.5)
            .background(PlumeMetrics.roundedShape(PlumeMetrics.radiusXs).fill(palette.surfaceCard))
            .overlay(PlumeMetrics.roundedShape(PlumeMetrics.radiusXs).strokeBorder(palette.borderSubtle, lineWidth: 0.75))
        }
        .menuStyle(.borderlessButton)
        .fixedSize()
    }

    // MARK: - Body

    @ViewBuilder
    private var drawerBody: some View {
        if isLoading && report == nil {
            HStack(spacing: PlumeMetrics.space2) {
                ProgressView().controlSize(.small)
                Text(s("tb_ai.drawer.loading"))
                    .plumeFont(PlumeTypography.caption)
                    .foregroundStyle(palette.inkSecondary)
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        } else if let errorMessage, report == nil {
            VStack(spacing: 6) {
                Text(errorMessage)
                    .plumeFont(PlumeTypography.caption)
                    .foregroundStyle(palette.accentDanger)
                    .multilineTextAlignment(.center)
                    .lineLimit(2)
                Button(s("tb_ai.drawer.retry")) { onRefresh() }
                    .buttonStyle(SettingsActionButtonStyle(variant: .secondary, compact: true))
            }
            .padding(.horizontal, PlumeMetrics.space4)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        } else if let report {
            VStack(spacing: 0) {
                drawerTabBar(report: report)
                Rectangle().fill(palette.borderSubtle).frame(height: 1)
                ScrollView(.vertical, showsIndicators: true) {
                    VStack(alignment: .leading, spacing: 8) {
                        if report.isHeuristicFallback && !isAiEnabled && !isDemoActive {
                            aiDisabledBanner
                        }
                        drawerTabContent(report: report)
                    }
                    .padding(.horizontal, PlumeMetrics.space3)
                    .padding(.vertical, 8)
                }
            }
        } else {
            VStack(spacing: 5) {
                Text(s("tb_ai.drawer.empty_title"))
                    .plumeFont(PlumeTypography.caption)
                    .fontWeight(.semibold)
                    .foregroundStyle(palette.inkPrimary)
                Text(s("tb_ai.drawer.empty_subtitle"))
                    .font(.system(size: 11))
                    .foregroundStyle(palette.inkSecondary)
                Button(s("tb_ai.drawer.run")) { onRefresh() }
                    .buttonStyle(SettingsActionButtonStyle(variant: .primary, compact: true))
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
    }

    private func drawerTabBar(report: ThreadAiSynthesisReport) -> some View {
        HStack(spacing: 6) {
            tabPill(.tldr, title: s("tb_ai.drawer.tab.tldr"))
            tabPill(.decisions, title: sf("tb_ai.drawer.tab.decisions", Int64(report.decisions.count)))
            tabPill(.radar, title: sf("tb_ai.drawer.tab.radar", Int64(report.openLoops.count)))
            tabPill(.commitments, title: sf("tb_ai.drawer.tab.commitments", Int64(report.commitments.count)))
            Spacer(minLength: 4)
            if isLoading {
                ProgressView().controlSize(.mini)
            } else {
                Text(
                    sf(
                        "tb_ai.drawer.summary_counts",
                        Int64(report.confirmedDecisionsCount),
                        Int64(report.blockingOpenLoopsCount),
                        Int64(report.resolvedCrossLinguallyCount)
                    )
                )
                .font(.system(size: 10, weight: .medium))
                .monospacedDigit()
                .foregroundStyle(palette.inkTertiary)
                .lineLimit(1)
            }
        }
        .padding(.horizontal, PlumeMetrics.space3)
        .padding(.vertical, 5)
        .background(palette.surfaceCard.opacity(0.65))
    }

    private func tabPill(_ tab: DrawerTab, title: String) -> some View {
        let isSelected = activeTab == tab
        return Button {
            PlumeMotion.perform(PlumeMotion.snappy, reduceMotion: reduceMotion) { activeTab = tab }
        } label: {
            Text(title)
                .font(.system(size: 10.5, weight: isSelected ? .semibold : .medium))
                .foregroundStyle(isSelected ? palette.accentAi : palette.inkSecondary)
                .padding(.horizontal, 8)
                .padding(.vertical, 3)
                .background(Capsule().fill(isSelected ? palette.accentAiSoft : Color.clear))
        }
        .buttonStyle(.plain)
        .focusEffectDisabled()
        .fixedSize(horizontal: true, vertical: false)
    }

    @ViewBuilder
    private func drawerTabContent(report: ThreadAiSynthesisReport) -> some View {
        switch activeTab {
        case .tldr:
            VStack(alignment: .leading, spacing: 7) {
                Text(report.headline)
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundStyle(palette.inkPrimary)
                    .fixedSize(horizontal: false, vertical: true)
                Text(report.executiveTldr)
                    .font(.system(size: 11.5))
                    .foregroundStyle(palette.inkSecondary)
                    .fixedSize(horizontal: false, vertical: true)
                    .textSelection(.enabled)

                if let bilingual = report.bilingualTldr, !bilingual.isEmpty {
                    VStack(alignment: .leading, spacing: 3) {
                        Text(s("tb_ai.drawer.tldr.parallel"))
                            .font(.system(size: 10, weight: .semibold))
                            .foregroundStyle(palette.accentAi)
                        Text(bilingual)
                            .font(.system(size: 11))
                            .foregroundStyle(palette.inkSecondary)
                            .fixedSize(horizontal: false, vertical: true)
                            .textSelection(.enabled)
                    }
                    .padding(7)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .background(PlumeMetrics.roundedShape(PlumeMetrics.radiusXs).fill(palette.accentAiSoft.opacity(0.45)))
                }
            }

        case .decisions:
            if report.decisions.isEmpty {
                emptyHint(s("tb_ai.drawer.decisions.empty"))
            } else {
                ForEach(report.decisions) { item in
                    decisionCard(item)
                }
            }

        case .radar:
            if report.openLoops.isEmpty {
                emptyHint(s("tb_ai.drawer.radar.empty"))
            } else {
                ForEach(report.openLoops) { loop in
                    openLoopCard(loop)
                }
            }

        case .commitments:
            if report.commitments.isEmpty {
                emptyHint(s("tb_ai.drawer.commitments.empty"))
            } else {
                ForEach(report.commitments) { item in
                    commitmentCard(item)
                }
            }
        }
    }

    private func decisionCard(_ item: ThreadAiDecisionItem) -> some View {
        let style = consensusStyle(for: item.status)
        return HStack(alignment: .top, spacing: 8) {
            Text(item.status.localizedTitle(localeCode: localeCode))
                .font(.system(size: 9.5, weight: .semibold))
                .foregroundStyle(style.fg)
                .padding(.horizontal, 6)
                .padding(.vertical, 2)
                .background(Capsule().fill(style.bg))
                .fixedSize(horizontal: true, vertical: false)

            VStack(alignment: .leading, spacing: 2.5) {
                Text(item.summary)
                    .font(.system(size: 11.5, weight: .medium))
                    .foregroundStyle(palette.inkPrimary)
                    .fixedSize(horizontal: false, vertical: true)
                if let gloss = item.bilingualGloss, !gloss.isEmpty {
                    Text(gloss)
                        .font(.system(size: 10.5))
                        .foregroundStyle(palette.inkSecondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
                if let owner = item.owner, !owner.isEmpty {
                    Text(sf("tb_ai.drawer.owner_prefix", owner))
                        .font(.system(size: 10, weight: .medium))
                        .foregroundStyle(palette.inkTertiary)
                }
            }
            Spacer(minLength: 4)
            if let msgId = item.sourceMessageId, !msgId.isEmpty {
                jumpButton(messageId: msgId)
            }
        }
        .padding(7)
        .background(PlumeMetrics.roundedShape(PlumeMetrics.radiusXs).fill(palette.surfaceSubtle.opacity(0.6)))
    }

    private func openLoopCard(_ loop: ThreadAiOpenLoopItem) -> some View {
        let style = openLoopStyle(for: loop.status)
        return HStack(alignment: .top, spacing: 8) {
            Text(loop.status.localizedTitle(localeCode: localeCode))
                .font(.system(size: 9.5, weight: .semibold))
                .foregroundStyle(style.fg)
                .padding(.horizontal, 6)
                .padding(.vertical, 2)
                .background(Capsule().fill(style.bg))
                .fixedSize(horizontal: true, vertical: false)

            VStack(alignment: .leading, spacing: 2.5) {
                Text(loop.question)
                    .font(.system(size: 11.5, weight: .medium))
                    .foregroundStyle(palette.inkPrimary)
                    .fixedSize(horizontal: false, vertical: true)
                if let gloss = loop.bilingualGloss, !gloss.isEmpty {
                    Text(gloss)
                        .font(.system(size: 10.5))
                        .foregroundStyle(palette.inkSecondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
                HStack(spacing: 6) {
                    Text(sf("tb_ai.drawer.radar.asked_by", loop.askedBy))
                    if let owner = loop.ownerToAnswer, !owner.isEmpty, loop.status != .resolvedCrossLingually {
                        Text("·")
                        Text(sf("tb_ai.drawer.radar.awaiting", owner))
                            .foregroundStyle(palette.accentWarning)
                    }
                }
                .font(.system(size: 10))
                .foregroundStyle(palette.inkTertiary)

                if let res = loop.resolutionSummary, !res.isEmpty {
                    Text(sf("tb_ai.drawer.radar.resolved_note", res))
                        .font(.system(size: 10.5, weight: .medium))
                        .foregroundStyle(palette.accentSuccess)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
            Spacer(minLength: 4)
            if let msgId = loop.sourceMessageId, !msgId.isEmpty {
                jumpButton(messageId: msgId)
            }
        }
        .padding(7)
        .background(PlumeMetrics.roundedShape(PlumeMetrics.radiusXs).fill(palette.surfaceSubtle.opacity(0.6)))
    }

    private func commitmentCard(_ item: ThreadAiCommitmentItem) -> some View {
        HStack(alignment: .top, spacing: 8) {
            VStack(alignment: .leading, spacing: 2) {
                Text(item.description)
                    .font(.system(size: 11.5, weight: .medium))
                    .foregroundStyle(palette.inkPrimary)
                if let gloss = item.bilingualGloss, !gloss.isEmpty {
                    Text(gloss)
                        .font(.system(size: 10.5))
                        .foregroundStyle(palette.inkSecondary)
                }
                HStack(spacing: 6) {
                    if let amt = item.amountText, !amt.isEmpty {
                        pillBadge(amt, icon: "banknote", fg: palette.accentPrimary, bg: palette.accentPrimarySoft)
                    }
                    if let due = item.dueDateText, !due.isEmpty {
                        pillBadge(due, icon: "calendar", fg: palette.accentWarning, bg: palette.accentWarningSoft)
                    }
                    if let owner = item.owner, !owner.isEmpty {
                        Text(owner).font(.system(size: 10)).foregroundStyle(palette.inkTertiary)
                    }
                }
            }
            Spacer(minLength: 4)
            if let msgId = item.sourceMessageId, !msgId.isEmpty {
                jumpButton(messageId: msgId)
            }
        }
        .padding(7)
        .background(PlumeMetrics.roundedShape(PlumeMetrics.radiusXs).fill(palette.surfaceSubtle.opacity(0.6)))
    }

    private var aiDisabledBanner: some View {
        HStack(spacing: 8) {
            Image(systemName: "info.circle").font(.system(size: 11)).foregroundStyle(palette.accentAi)
            Text(s("tb_ai.drawer.ai_disabled_notice"))
                .font(.system(size: 10.5))
                .foregroundStyle(palette.inkSecondary)
            Spacer()
            Button(s("tb_ai.drawer.open_ai_settings")) { onOpenAiSettings() }
                .buttonStyle(SettingsActionButtonStyle(variant: .secondary, compact: true))
        }
        .padding(7)
        .background(PlumeMetrics.roundedShape(PlumeMetrics.radiusXs).fill(palette.surfaceSubtle))
    }

    private func jumpButton(messageId: String) -> some View {
        Button { onJumpToMessage(messageId) } label: {
            HStack(spacing: 3) {
                Image(systemName: "arrow.up.right.square").font(.system(size: 10, weight: .semibold))
                Text(s("tb_ai.drawer.jump")).font(.system(size: 10, weight: .semibold)).lineLimit(1)
            }
            .foregroundStyle(palette.accentPrimary)
            .padding(.horizontal, 6.5)
            .padding(.vertical, 3)
            .background(PlumeMetrics.roundedShape(PlumeMetrics.radiusXs).fill(palette.accentPrimarySoft))
        }
        .buttonStyle(.plain)
        .focusEffectDisabled()
        .fixedSize(horizontal: true, vertical: false)
    }

    private func pillBadge(_ text: String, icon: String, fg: Color, bg: Color) -> some View {
        HStack(spacing: 3) {
            Image(systemName: icon).font(.system(size: 9, weight: .semibold))
            Text(text).font(.system(size: 9.5, weight: .semibold)).lineLimit(1)
        }
        .foregroundStyle(fg)
        .padding(.horizontal, 6)
        .padding(.vertical, 2)
        .background(Capsule().fill(bg))
        .fixedSize(horizontal: true, vertical: false)
    }

    private func emptyHint(_ text: String) -> some View {
        Text(text).font(.system(size: 11)).foregroundStyle(palette.inkTertiary).padding(.vertical, 8)
    }

    private func consensusStyle(for status: ThreadAiConsensusStatus) -> (fg: Color, bg: Color) {
        switch status {
        case .confirmed: (palette.accentSuccess, palette.accentSuccessSoft)
        case .tentative: (palette.accentWarning, palette.accentWarningSoft)
        case .contested: (palette.accentDanger, palette.accentDangerSoft)
        }
    }

    private func openLoopStyle(for status: ThreadAiOpenLoopStatus) -> (fg: Color, bg: Color) {
        switch status {
        case .blockingOpen: (palette.accentDanger, palette.accentDangerSoft)
        case .resolvedCrossLingually: (palette.accentSuccess, palette.accentSuccessSoft)
        case .needsClarification: (palette.accentWarning, palette.accentWarningSoft)
        }
    }
}
