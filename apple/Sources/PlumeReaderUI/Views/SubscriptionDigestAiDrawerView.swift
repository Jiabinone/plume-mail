import PlumeAppCore
import PlumeModels
import PlumeReaderKit
import SwiftUI

/// Collapsible Atelier AI Bilingual Editorial Desk embedded inside `SubscriptionDigestIssueSheetView`.
struct SubscriptionDigestAiDrawerView: View {
    let edition: DigestAiEditionResult?
    let isLoading: Bool
    let errorMessage: String?
    let needsAiSetup: Bool
    let isDemoActive: Bool
    let glossaryCount: Int
    let localeCode: String
    let didCopyMarkdown: Bool
    let hasArticles: Bool

    @Binding var targetLanguage: TranslationTargetLanguage
    @Binding var editionMode: DigestAiEditionMode
    @Binding var tone: DigestAiTone
    @Binding var isExpanded: Bool

    let onGenerate: (_ forceRefresh: Bool) -> Void
    let onCancel: () -> Void
    let onJumpToArticle: (String) -> Void
    let onCopyMarkdown: () -> Void
    let onShareInCompose: () -> Void
    let onOpenAiSettings: () -> Void

    @Environment(\.plumePalette) private var palette
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private func s(_ key: String) -> String {
        SubscriptionDigestAiL10n.string(key, localeCode: localeCode)
    }

    private func sf(_ key: String, _ args: CVarArg...) -> String {
        String(format: s(key), arguments: args)
    }

    var body: some View {
        let shape = PlumeMetrics.roundedShape(PlumeMetrics.radiusLg)
        VStack(alignment: .leading, spacing: 0) {
            headerBar
            if isExpanded {
                Rectangle().fill(palette.borderSubtle).frame(height: 1)
                controlsStrip
                Rectangle().fill(palette.borderSubtle).frame(height: 1)
                drawerBody
            }
        }
        .background(shape.fill(palette.isDark ? palette.surfaceCardElevated : palette.surfaceCard))
        .overlay(
            shape.strokeBorder(
                palette.accentAi.opacity(palette.isDark ? 0.34 : 0.24),
                lineWidth: 1
            )
        )
        .clipShape(shape)
    }

    // MARK: - Header & Controls

    private var headerBar: some View {
        HStack(spacing: PlumeMetrics.space2 + 2) {
            ZStack {
                PlumeMetrics.roundedShape(PlumeMetrics.radiusSm).fill(palette.accentAiSoft)
                Image(systemName: "sparkles")
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundStyle(palette.accentAi)
            }
            .frame(width: 26, height: 26)

            VStack(alignment: .leading, spacing: 1) {
                HStack(spacing: 6) {
                    Text(s("subs_ai.drawer.title"))
                        .plumeFont(PlumeTypography.cardTitle)
                        .foregroundStyle(palette.inkPrimary)
                        .lineLimit(1)

                    if let edition {
                        badgePill(
                            s(edition.usedLiveAi ? "subs_ai.badge.live" : "subs_ai.badge.demo"),
                            fg: edition.usedLiveAi ? palette.accentAi : palette.accentOtp,
                            bg: edition.usedLiveAi ? palette.accentAiSoft : palette.accentOtpSoft
                        )
                        if edition.fromCache {
                            badgePill(s("subs_ai.badge.cached"), fg: palette.accentSuccess, bg: palette.accentSuccessSoft)
                        }
                        if edition.appliedGlossaryCount > 0 {
                            badgePill(
                                sf("subs_ai.badge.glossary", Int64(edition.appliedGlossaryCount)),
                                fg: palette.accentPrimary,
                                bg: palette.accentPrimarySoft
                            )
                        }
                        factGuardPill(edition.factGuard)
                    } else if isDemoActive {
                        badgePill(s("subs_ai.badge.demo"), fg: palette.accentOtp, bg: palette.accentOtpSoft)
                    } else if glossaryCount > 0 {
                        badgePill(
                            sf("subs_ai.badge.glossary", Int64(glossaryCount)),
                            fg: palette.accentPrimary,
                            bg: palette.accentPrimarySoft
                        )
                    }
                }
                Text(s("subs_ai.drawer.subtitle"))
                    .plumeFont(PlumeTypography.timestamp)
                    .foregroundStyle(palette.inkSecondary)
                    .lineLimit(1)
            }

            Spacer(minLength: PlumeMetrics.space2)

            Button {
                PlumeMotion.perform(PlumeMotion.snappy, reduceMotion: reduceMotion) {
                    isExpanded.toggle()
                }
            } label: {
                HStack(spacing: 4) {
                    Text(s(isExpanded ? "subs_ai.drawer.collapse" : "subs_ai.drawer.expand"))
                        .plumeFont(PlumeTypography.timestamp)
                        .fontWeight(.medium)
                    Image(systemName: isExpanded ? "chevron.up" : "chevron.down")
                        .font(.system(size: 10, weight: .semibold))
                }
                .foregroundStyle(palette.inkSecondary)
                .padding(.horizontal, 8)
                .padding(.vertical, 4)
                .background(Capsule().fill(palette.surfaceSubtle))
            }
            .buttonStyle(PlumePressButtonStyle())
            .focusEffectDisabled()
            .fixedSize()
        }
        .padding(.horizontal, PlumeMetrics.space3 + 2)
        .padding(.vertical, PlumeMetrics.space2 + 2)
    }

    private var controlsStrip: some View {
        HStack(spacing: PlumeMetrics.space2) {
            Menu {
                ForEach(TranslationTargetLanguage.allCases) { lang in
                    Button {
                        targetLanguage = lang
                    } label: {
                        if targetLanguage == lang {
                            Label(lang.nativeName, systemImage: "checkmark")
                        } else {
                            Text(lang.nativeName)
                        }
                    }
                }
            } label: {
                controlMenuLabel(icon: "globe", title: targetLanguage.nativeName)
            }
            .menuStyle(.borderlessButton)
            .menuIndicator(.hidden)
            .fixedSize()

            Menu {
                ForEach(DigestAiEditionMode.allCases) { mode in
                    Button {
                        editionMode = mode
                    } label: {
                        if editionMode == mode {
                            Label(mode.localizedTitle(localeCode: localeCode), systemImage: "checkmark")
                        } else {
                            Text(mode.localizedTitle(localeCode: localeCode))
                        }
                    }
                }
            } label: {
                controlMenuLabel(icon: "rectangle.split.2x1", title: editionMode.localizedTitle(localeCode: localeCode))
            }
            .menuStyle(.borderlessButton)
            .menuIndicator(.hidden)
            .fixedSize()

            Menu {
                ForEach(DigestAiTone.allCases) { item in
                    Button {
                        tone = item
                    } label: {
                        if tone == item {
                            Label(item.localizedTitle(localeCode: localeCode), systemImage: "checkmark")
                        } else {
                            Text(item.localizedTitle(localeCode: localeCode))
                        }
                    }
                }
            } label: {
                controlMenuLabel(icon: "textformat", title: tone.localizedTitle(localeCode: localeCode))
            }
            .menuStyle(.borderlessButton)
            .menuIndicator(.hidden)
            .fixedSize()

            Spacer(minLength: PlumeMetrics.space2)

            if isLoading {
                Button(action: onCancel) {
                    HStack(spacing: 4) {
                        Image(systemName: "xmark.circle.fill").font(.system(size: 10.5))
                        Text(s("subs_ai.drawer.cancel")).plumeFont(PlumeTypography.caption).fontWeight(.semibold)
                    }
                    .foregroundStyle(palette.accentDanger)
                    .padding(.horizontal, 9)
                    .padding(.vertical, 4.5)
                    .background(Capsule().fill(palette.accentDangerSoft))
                }
                .buttonStyle(PlumePressButtonStyle())
                .focusEffectDisabled()
                .fixedSize()
            } else {
                Button {
                    onGenerate(edition != nil)
                } label: {
                    HStack(spacing: 4.5) {
                        Image(systemName: edition == nil ? "sparkles" : "arrow.clockwise")
                            .font(.system(size: 10.5, weight: .semibold))
                        Text(s(edition == nil ? "subs_ai.drawer.generate" : "subs_ai.drawer.refresh"))
                            .plumeFont(PlumeTypography.caption)
                            .fontWeight(.semibold)
                    }
                    .foregroundStyle(palette.inkOnAccent)
                    .padding(.horizontal, 10)
                    .padding(.vertical, 4.5)
                    .background(Capsule().fill(palette.accentAi))
                }
                .buttonStyle(PlumePressButtonStyle())
                .focusEffectDisabled()
                .disabled(!hasArticles)
                .fixedSize()
            }
        }
        .padding(.horizontal, PlumeMetrics.space3 + 2)
        .padding(.vertical, PlumeMetrics.space2)
        .background(palette.surfaceSubtle.opacity(0.6))
    }

    // MARK: - Drawer Content

    @ViewBuilder
    private var drawerBody: some View {
        if isLoading && edition == nil {
            HStack(spacing: PlumeMetrics.space2) {
                ProgressView().controlSize(.small)
                Text(s("subs_ai.drawer.loading"))
                    .plumeFont(PlumeTypography.callout)
                    .foregroundStyle(palette.inkSecondary)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(PlumeMetrics.space4)
        } else if needsAiSetup {
            HStack(spacing: PlumeMetrics.space3) {
                Image(systemName: "sparkles.rectangle.stack")
                    .font(.system(size: 18, weight: .semibold))
                    .foregroundStyle(palette.accentAi)
                VStack(alignment: .leading, spacing: 2) {
                    Text(s("subs_ai.setup.title")).plumeFont(PlumeTypography.cardTitle).foregroundStyle(palette.inkPrimary)
                    Text(s("subs_ai.setup.subtitle")).plumeFont(PlumeTypography.caption).foregroundStyle(palette.inkSecondary)
                }
                Spacer(minLength: PlumeMetrics.space2)
                Button(s("subs_ai.setup.open_settings"), action: onOpenAiSettings)
                    .buttonStyle(.borderedProminent)
                    .controlSize(.small)
            }
            .padding(PlumeMetrics.space4)
        } else if let errorMessage {
            HStack(spacing: PlumeMetrics.space2) {
                Image(systemName: "exclamationmark.triangle.fill").foregroundStyle(palette.accentWarning)
                Text(sf("subs_ai.error.prefix", errorMessage))
                    .plumeFont(PlumeTypography.caption)
                    .foregroundStyle(palette.inkSecondary)
                    .lineLimit(2)
                Spacer(minLength: PlumeMetrics.space2)
                Button(s("subs_ai.error.retry")) { onGenerate(true) }
                    .buttonStyle(.bordered)
                    .controlSize(.small)
            }
            .padding(PlumeMetrics.space4)
        } else if let edition {
            VStack(alignment: .leading, spacing: PlumeMetrics.space3 + 2) {
                leadStoryCard(edition)

                if !edition.factGuard.isClean && !edition.factGuard.missingTokens.isEmpty {
                    Text(sf("subs_ai.drawer.missing_facts_hint", edition.factGuard.missingTokens.joined(separator: ", ")))
                        .plumeFont(PlumeTypography.timestamp)
                        .foregroundStyle(palette.accentWarning)
                        .padding(.horizontal, 10)
                        .padding(.vertical, 6)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .background(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm).fill(palette.accentWarningSoft))
                }

                if !edition.trends.isEmpty {
                    trendsSection(edition.trends)
                }

                if !edition.articleTakeaways.isEmpty && edition.editionMode != .trendSynthesis {
                    takeawaysSection(edition.articleTakeaways)
                }

                quickActionsRow
            }
            .padding(PlumeMetrics.space3 + 2)
        } else {
            HStack(spacing: PlumeMetrics.space2) {
                Image(systemName: "book.pages").foregroundStyle(palette.accentAi)
                Text(s("subs_ai.drawer.empty_prompt"))
                    .plumeFont(PlumeTypography.callout)
                    .foregroundStyle(palette.inkSecondary)
            }
            .padding(PlumeMetrics.space4)
        }
    }

    private func leadStoryCard(_ edition: DigestAiEditionResult) -> some View {
        VStack(alignment: .leading, spacing: 5) {
            Text(s("subs_ai.drawer.lead_label").uppercased())
                .plumeFont(PlumeTypography.sectionHeader)
                .foregroundStyle(palette.accentAi)

            Text(edition.leadHeadlineTranslated)
                .plumeFont(PlumeTypography.windowTitle)
                .foregroundStyle(palette.inkPrimary)
                .textSelection(.enabled)

            if edition.editionMode != .targetExecutiveOnly && edition.leadHeadlineSource != edition.leadHeadlineTranslated {
                Text(edition.leadHeadlineSource)
                    .plumeFont(PlumeTypography.caption)
                    .italic()
                    .foregroundStyle(palette.inkTertiary)
                    .textSelection(.enabled)
            }

            Text(edition.executiveLeadBilingual)
                .plumeFont(PlumeTypography.callout)
                .foregroundStyle(palette.inkSecondary)
                .fixedSize(horizontal: false, vertical: true)
                .textSelection(.enabled)
        }
        .padding(PlumeMetrics.space3)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(PlumeMetrics.roundedShape(PlumeMetrics.radiusMd).fill(palette.accentAiSoft.opacity(palette.isDark ? 0.48 : 0.65)))
        .overlay(alignment: .leading) {
            RoundedRectangle(cornerRadius: 2, style: .continuous)
                .fill(palette.accentAi)
                .frame(width: 3)
                .padding(.vertical, 6)
                .padding(.leading, 4)
        }
    }

    private func trendsSection(_ trends: [DigestAiCrossSourceTrend]) -> some View {
        VStack(alignment: .leading, spacing: PlumeMetrics.space2) {
            Text(s("subs_ai.drawer.trends_label").uppercased())
                .plumeFont(PlumeTypography.sectionHeader)
                .foregroundStyle(palette.inkTertiary)

            ForEach(trends) { trend in
                HStack(alignment: .top, spacing: PlumeMetrics.space2) {
                    let tint = signalColor(for: trend.signalKind)
                    let bg = signalSoftColor(for: trend.signalKind)
                    HStack(spacing: 4) {
                        Image(systemName: trend.signalKind.sfSymbol).font(.system(size: 9.5, weight: .semibold))
                        Text(trend.signalKind.localizedTitle(localeCode: localeCode))
                            .plumeFont(PlumeTypography.timestamp)
                            .fontWeight(.semibold)
                    }
                    .foregroundStyle(tint)
                    .padding(.horizontal, 7)
                    .padding(.vertical, 3)
                    .background(Capsule().fill(bg))
                    .fixedSize()

                    VStack(alignment: .leading, spacing: 2) {
                        Text(trend.themeTitleBilingual)
                            .plumeFont(PlumeTypography.caption)
                            .fontWeight(.semibold)
                            .foregroundStyle(palette.inkPrimary)
                        Text(trend.consensusOrTensionBilingual)
                            .plumeFont(PlumeTypography.caption)
                            .foregroundStyle(palette.inkSecondary)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                }
                .padding(PlumeMetrics.space2 + 2)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm).fill(palette.surfaceSubtle.opacity(0.65)))
            }
        }
    }

    private func takeawaysSection(_ items: [DigestAiArticleTakeaway]) -> some View {
        VStack(alignment: .leading, spacing: PlumeMetrics.space2) {
            Text(s("subs_ai.drawer.takeaways_label").uppercased())
                .plumeFont(PlumeTypography.sectionHeader)
                .foregroundStyle(palette.inkTertiary)

            ForEach(items) { item in
                HStack(alignment: .top, spacing: PlumeMetrics.space2) {
                    VStack(alignment: .leading, spacing: 3) {
                        HStack(spacing: 6) {
                            badgePill(item.sourceLanguage.uppercased(), fg: palette.accentPrimary, bg: palette.accentPrimarySoft)
                            badgePill(sf("subs_ai.drawer.signal_score", Int64(item.signalScore)), fg: palette.inkSecondary, bg: palette.surfaceSubtle)
                        }
                        Text(item.translatedTitle)
                            .plumeFont(PlumeTypography.caption)
                            .fontWeight(.semibold)
                            .foregroundStyle(palette.inkPrimary)
                        if edition?.editionMode == .bilingualParallel && item.sourceTitle != item.translatedTitle {
                            Text(item.sourceTitle)
                                .plumeFont(PlumeTypography.timestamp)
                                .foregroundStyle(palette.inkTertiary)
                        }
                        Text(item.executiveTakeawayBilingual)
                            .plumeFont(PlumeTypography.caption)
                            .foregroundStyle(palette.inkSecondary)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                    Spacer(minLength: PlumeMetrics.space2)
                    Button {
                        onJumpToArticle(item.articleId)
                    } label: {
                        HStack(spacing: 3.5) {
                            Image(systemName: "arrow.down.circle").font(.system(size: 10, weight: .semibold))
                            Text(s("subs_ai.drawer.jump_article"))
                                .plumeFont(PlumeTypography.timestamp)
                                .fontWeight(.medium)
                        }
                        .foregroundStyle(palette.accentPrimary)
                        .padding(.horizontal, 8)
                        .padding(.vertical, 4)
                        .background(Capsule().fill(palette.accentPrimarySoft))
                    }
                    .buttonStyle(PlumePressButtonStyle())
                    .focusEffectDisabled()
                    .fixedSize()
                }
                .padding(PlumeMetrics.space2 + 2)
                .background(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm).fill(palette.surfaceSubtle.opacity(0.5)))
                .overlay(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm).strokeBorder(palette.borderSubtle, lineWidth: 0.75))
            }
        }
    }

    private var quickActionsRow: some View {
        HStack(spacing: PlumeMetrics.space2) {
            Spacer(minLength: 0)
            Button(action: onCopyMarkdown) {
                HStack(spacing: 4.5) {
                    Image(systemName: didCopyMarkdown ? "checkmark" : "doc.on.doc")
                        .font(.system(size: 10.5, weight: .semibold))
                    Text(s(didCopyMarkdown ? "subs_ai.drawer.copied_bilingual_md" : "subs_ai.drawer.copy_bilingual_md"))
                        .plumeFont(PlumeTypography.caption)
                        .fontWeight(.semibold)
                }
                .foregroundStyle(didCopyMarkdown ? palette.accentSuccess : palette.inkPrimary)
                .padding(.horizontal, 10)
                .padding(.vertical, 5.5)
                .background(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm).fill(didCopyMarkdown ? palette.accentSuccessSoft : palette.surfaceSubtle))
                .overlay(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm).strokeBorder(palette.borderSubtle, lineWidth: 1))
            }
            .buttonStyle(PlumePressButtonStyle())
            .focusEffectDisabled()

            Button(action: onShareInCompose) {
                HStack(spacing: 4.5) {
                    Image(systemName: "square.and.pencil")
                        .font(.system(size: 10.5, weight: .semibold))
                    Text(s("subs_ai.drawer.share_compose"))
                        .plumeFont(PlumeTypography.caption)
                        .fontWeight(.semibold)
                }
                .foregroundStyle(palette.inkOnAccent)
                .padding(.horizontal, 10)
                .padding(.vertical, 5.5)
                .background(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm).fill(palette.accentAi))
            }
            .buttonStyle(PlumePressButtonStyle())
            .focusEffectDisabled()
        }
        .padding(.top, 2)
    }

    // MARK: - Small UI Helpers

    private func controlMenuLabel(icon: String, title: String) -> some View {
        HStack(spacing: 4) {
            Image(systemName: icon).font(.system(size: 10, weight: .semibold))
            Text(title).plumeFont(PlumeTypography.caption).fontWeight(.medium).lineLimit(1)
            Image(systemName: "chevron.down").font(.system(size: 8, weight: .semibold))
        }
        .foregroundStyle(palette.inkPrimary)
        .padding(.horizontal, 8)
        .padding(.vertical, 4)
        .background(Capsule().fill(palette.surfaceCard))
        .overlay(Capsule().strokeBorder(palette.borderSubtle, lineWidth: 1))
    }

    private func badgePill(_ text: String, fg: Color, bg: Color) -> some View {
        Text(text)
            .plumeFont(PlumeTypography.timestamp)
            .fontWeight(.semibold)
            .foregroundStyle(fg)
            .padding(.horizontal, 7)
            .padding(.vertical, 2)
            .background(Capsule().fill(bg))
            .fixedSize()
    }

    private func factGuardPill(_ guardInfo: DigestAiFactGuard) -> some View {
        let fg = guardInfo.isClean ? palette.accentSuccess : palette.accentWarning
        let bg = guardInfo.isClean ? palette.accentSuccessSoft : palette.accentWarningSoft
        let text = guardInfo.isClean
            ? sf("subs_ai.badge.fact_clean", Int64(guardInfo.preservedCount), Int64(guardInfo.checkedCount))
            : sf("subs_ai.badge.fact_missing", Int64(guardInfo.missingTokens.count))
        return badgePill(text, fg: fg, bg: bg)
    }

    private func signalColor(for kind: DigestAiTrendSignalKind) -> Color {
        switch kind {
        case .consensus: palette.accentSuccess
        case .divergence: palette.accentWarning
        case .emerging: palette.accentAi
        }
    }

    private func signalSoftColor(for kind: DigestAiTrendSignalKind) -> Color {
        switch kind {
        case .consensus: palette.accentSuccessSoft
        case .divergence: palette.accentWarningSoft
        case .emerging: palette.accentAiSoft
        }
    }
}
