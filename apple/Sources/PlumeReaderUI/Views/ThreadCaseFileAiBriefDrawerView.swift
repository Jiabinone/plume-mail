import PlumeAppCore
import PlumeModels
import PlumeReaderKit
import SwiftUI

/// Collapsible Atelier AI Executive Brief & Multilingual Dossier drawer embedded inside
/// `ThreadCaseFileSheetView` above the live paper preview split pane.
struct ThreadCaseFileAiBriefDrawerView: View {
    private enum SectionTab: String, CaseIterable, Identifiable {
        case summary
        case decisions
        case commitments
        case risks
        var id: String { rawValue }
    }

    let brief: ThreadCaseFileAiBrief?
    let secondaryBrief: ThreadCaseFileAiSecondaryBrief?
    let translatedTurnCount: Int
    let hasSelection: Bool
    let isPiiRedacted: Bool
    let isLoadingBrief: Bool
    let isTranslatingTurns: Bool
    let errorMessage: String?
    let isAiEnabled: Bool
    let isDemoActive: Bool
    let isViewingDemoSample: Bool
    let localeCode: String

    @Binding var audience: ThreadCaseFileAiAudience
    @Binding var targetLanguage: TranslationTargetLanguage
    @Binding var includeBriefInExport: Bool
    @Binding var includeBilingualCover: Bool
    @Binding var includeTurnsInExport: Bool

    let onGenerateBrief: (_ forceRefresh: Bool) -> Void
    let onTranslateTurns: () -> Void
    let onOpenHandoffStudio: () -> Void
    let onOpenAiSettings: () -> Void
    let onClose: () -> Void

    @Environment(\.plumePalette) private var palette
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var activeTab: SectionTab = .summary

    private func s(_ key: String) -> String {
        ThreadCaseFileAiL10n.string(key, localeCode: localeCode)
    }

    private func sf(_ key: String, _ args: CVarArg...) -> String {
        String(format: ThreadCaseFileAiL10n.string(key, localeCode: localeCode), locale: Locale(identifier: localeCode), arguments: args)
    }

    var body: some View {
        VStack(spacing: 0) {
            drawerHeader
            Rectangle().fill(palette.borderSubtle).frame(height: 1)
            controlsStrip
            Rectangle().fill(palette.borderSubtle).frame(height: 1)
            drawerBody
                .frame(maxWidth: .infinity)
                .frame(height: 176)
        }
        .background(palette.surfaceCard.opacity(0.7))
    }

    // MARK: - Header & Controls

    private var drawerHeader: some View {
        HStack(spacing: PlumeMetrics.space2) {
            Image(systemName: "sparkles")
                .font(.system(size: 11.5, weight: .semibold))
                .foregroundStyle(palette.accentAi)
            Text(s("cf_ai.drawer.title"))
                .plumeFont(PlumeTypography.cardTitle)
                .foregroundStyle(palette.inkPrimary)
                .lineLimit(1)

            if isPiiRedacted {
                badgePill(s("cf_ai.drawer.pii_badge"), icon: "eye.slash.fill", fg: palette.accentDanger, bg: palette.accentDangerSoft)
            }

            if let brief {
                if brief.isDemoFallback {
                    badgePill(s("cf_ai.drawer.badge_demo"), icon: "sparkles", fg: palette.accentWarning, bg: palette.accentWarningSoft)
                } else if brief.isHeuristicFallback {
                    badgePill(s("cf_ai.drawer.badge_heuristic"), icon: "doc.plaintext", fg: palette.inkSecondary, bg: palette.surfaceSubtle)
                } else if brief.fromCache {
                    badgePill(s("cf_ai.drawer.badge_cached"), icon: "bolt.fill", fg: palette.accentPrimary, bg: palette.accentPrimarySoft)
                }

                let check = brief.factCheck
                if check.isHealthy {
                    badgePill(
                        sf("cf_ai.drawer.fact_ok", Int64(check.validCitations.count)),
                        icon: "checkmark.shield.fill",
                        fg: palette.accentSuccess,
                        bg: palette.accentSuccessSoft
                    )
                } else {
                    let warnCount = check.invalidCitations.count + check.unmatchedFigures.count
                    badgePill(
                        sf("cf_ai.drawer.fact_warn", Int64(warnCount)),
                        icon: "exclamationmark.triangle.fill",
                        fg: palette.accentWarning,
                        bg: palette.accentWarningSoft
                    )
                }
            }

            Spacer(minLength: PlumeMetrics.space1)

            Button { onGenerateBrief(true) } label: {
                Label(
                    s(brief == nil ? "cf_ai.drawer.generate" : "cf_ai.drawer.refresh"),
                    systemImage: brief == nil ? "sparkles" : "arrow.clockwise"
                )
                .lineLimit(1)
            }
            .buttonStyle(SettingsActionButtonStyle(variant: .secondary, compact: true))
            .disabled(isLoadingBrief || !hasSelection)
            .fixedSize(horizontal: true, vertical: false)
            .help(s("cf_ai.drawer.refresh_help"))

            Button { onOpenHandoffStudio() } label: {
                Label(s("cf_ai.drawer.draft_handoff"), systemImage: "paperplane.fill")
                    .lineLimit(1)
            }
            .buttonStyle(SettingsActionButtonStyle(variant: .primary, compact: true))
            .disabled(!hasSelection)
            .fixedSize(horizontal: true, vertical: false)

            Button { onClose() } label: {
                Image(systemName: "xmark")
                    .font(.system(size: 10, weight: .semibold))
                    .foregroundStyle(palette.inkSecondary)
                    .frame(width: 22, height: 22)
                    .background(Circle().fill(palette.surfaceSubtle))
            }
            .buttonStyle(.plain)
            .help(s("cf_ai.drawer.close"))
        }
        .padding(.horizontal, PlumeMetrics.space3)
        .padding(.vertical, 7)
        .background(palette.surfaceCard)
    }

    private var controlsStrip: some View {
        HStack(spacing: PlumeMetrics.space2) {
            HStack(spacing: 4) {
                ForEach(ThreadCaseFileAiAudience.allCases) { item in
                    let isActive = audience == item
                    Button {
                        PlumeMotion.perform(PlumeMotion.snappy, reduceMotion: reduceMotion) { audience = item }
                    } label: {
                        HStack(spacing: 4) {
                            Image(systemName: item.systemImage).font(.system(size: 9.5, weight: .semibold))
                            Text(item.localizedTitle(localeCode: localeCode)).font(.system(size: 10.5, weight: isActive ? .semibold : .medium))
                        }
                        .foregroundStyle(isActive ? palette.inkOnAccent : palette.inkSecondary)
                        .padding(.horizontal, 7.5)
                        .padding(.vertical, 3.5)
                        .background(Capsule().fill(isActive ? palette.accentPrimary : palette.surfaceSubtle))
                    }
                    .buttonStyle(.plain)
                    .focusEffectDisabled()
                    .help(item.localizedDescription(localeCode: localeCode))
                }
            }

            Divider().frame(height: 14)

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
                .padding(.vertical, 3)
                .background(PlumeMetrics.roundedShape(PlumeMetrics.radiusXs).fill(palette.surfaceSubtle))
                .overlay(PlumeMetrics.roundedShape(PlumeMetrics.radiusXs).strokeBorder(palette.borderSubtle, lineWidth: 0.75))
            }
            .menuStyle(.borderlessButton)
            .fixedSize()

            Toggle(s("cf_ai.drawer.bilingual_cover"), isOn: $includeBilingualCover)
                .toggleStyle(.checkbox)
                .controlSize(.mini)
                .font(.system(size: 10.5))

            Toggle(s("cf_ai.drawer.embed_toggle"), isOn: $includeBriefInExport)
                .toggleStyle(.checkbox)
                .controlSize(.mini)
                .font(.system(size: 10.5))

            Spacer(minLength: 4)

            if translatedTurnCount > 0 {
                Toggle(sf("cf_ai.drawer.show_turns_toggle", Int64(translatedTurnCount)), isOn: $includeTurnsInExport)
                    .toggleStyle(.checkbox)
                    .controlSize(.mini)
                    .font(.system(size: 10.5, weight: .medium))
            }

            Button { onTranslateTurns() } label: {
                HStack(spacing: 4) {
                    if isTranslatingTurns { ProgressView().controlSize(.mini).scaleEffect(0.7) }
                    else { Image(systemName: "character.book.closed").font(.system(size: 10, weight: .semibold)) }
                    Text(s(isTranslatingTurns ? "cf_ai.drawer.translating_turns" : "cf_ai.drawer.translate_turns"))
                        .font(.system(size: 10.5, weight: .medium))
                        .lineLimit(1)
                }
            }
            .buttonStyle(SettingsActionButtonStyle(variant: .secondary, compact: true))
            .disabled(!hasSelection || isTranslatingTurns)
            .fixedSize(horizontal: true, vertical: false)
        }
        .padding(.horizontal, PlumeMetrics.space3)
        .padding(.vertical, 5.5)
        .background(palette.surfaceSubtle.opacity(0.45))
    }

    // MARK: - Body

    @ViewBuilder
    private var drawerBody: some View {
        if isLoadingBrief && brief == nil {
            HStack(spacing: PlumeMetrics.space2) {
                ProgressView().controlSize(.small)
                Text(s("cf_ai.drawer.loading"))
                    .plumeFont(PlumeTypography.caption)
                    .foregroundStyle(palette.inkSecondary)
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        } else if let errorMessage, brief == nil {
            VStack(spacing: 6) {
                Text(errorMessage)
                    .plumeFont(PlumeTypography.caption)
                    .foregroundStyle(palette.accentDanger)
                    .lineLimit(2)
                Button(s("cf_ai.drawer.error_retry")) { onGenerateBrief(true) }
                    .buttonStyle(SettingsActionButtonStyle(variant: .secondary, compact: true))
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        } else if let brief {
            VStack(spacing: 0) {
                tabBar(brief: brief)
                Rectangle().fill(palette.borderSubtle).frame(height: 1)
                ScrollView {
                    VStack(alignment: .leading, spacing: 8) {
                        if brief.isHeuristicFallback && !isAiEnabled && !isDemoActive && !isViewingDemoSample {
                            aiDisabledBanner
                        }
                        tabContent(brief: brief)
                    }
                    .padding(.horizontal, PlumeMetrics.space3)
                    .padding(.vertical, 8)
                }
            }
        } else {
            VStack(spacing: 5) {
                Text(s("cf_ai.drawer.empty_title"))
                    .plumeFont(PlumeTypography.caption)
                    .fontWeight(.semibold)
                    .foregroundStyle(palette.inkPrimary)
                Text(s("cf_ai.drawer.empty_subtitle"))
                    .font(.system(size: 11))
                    .foregroundStyle(palette.inkSecondary)
                Button(s("cf_ai.drawer.generate")) { onGenerateBrief(false) }
                    .buttonStyle(SettingsActionButtonStyle(variant: .primary, compact: true))
                    .disabled(!hasSelection)
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
    }

    private func tabBar(brief: ThreadCaseFileAiBrief) -> some View {
        HStack(spacing: 6) {
            tabPill(.summary, title: s("cf_ai.tab.summary"))
            tabPill(.decisions, title: sf("cf_ai.tab.decisions", Int64(brief.decisions.count)))
            tabPill(.commitments, title: sf("cf_ai.tab.commitments", Int64(brief.commitments.count)))
            tabPill(.risks, title: sf("cf_ai.tab.risks", Int64(brief.openRisks.count + brief.participantStances.count)))
            Spacer(minLength: 0)
            if isLoadingBrief { ProgressView().controlSize(.mini) }
        }
        .padding(.horizontal, PlumeMetrics.space3)
        .padding(.vertical, 5)
        .background(palette.surfaceCard.opacity(0.4))
    }

    private func tabPill(_ tab: SectionTab, title: String) -> some View {
        let isActive = activeTab == tab
        return Button {
            activeTab = tab
        } label: {
            Text(title)
                .font(.system(size: 10.5, weight: isActive ? .semibold : .medium))
                .foregroundStyle(isActive ? palette.accentPrimary : palette.inkSecondary)
                .padding(.horizontal, 8)
                .padding(.vertical, 2.5)
                .background(Capsule().fill(isActive ? palette.accentPrimarySoft : Color.clear))
        }
        .buttonStyle(.plain)
        .focusEffectDisabled()
    }

    @ViewBuilder
    private func tabContent(brief: ThreadCaseFileAiBrief) -> some View {
        switch activeTab {
        case .summary:
            HStack(alignment: .top, spacing: PlumeMetrics.space3) {
                VStack(alignment: .leading, spacing: 4) {
                    Text(brief.headline)
                        .font(.system(size: 12, weight: .semibold))
                        .foregroundStyle(palette.inkPrimary)
                    Text(brief.executiveSummary)
                        .font(.system(size: 11.5))
                        .foregroundStyle(palette.inkSecondary)
                        .fixedSize(horizontal: false, vertical: true)
                        .textSelection(.enabled)
                }
                .frame(maxWidth: .infinity, alignment: .leading)

                if let secondaryBrief {
                    VStack(alignment: .leading, spacing: 4) {
                        Text("\(s("cf_ai.doc.bilingual_secondary")) · \(TranslationTargetLanguage.from(code: secondaryBrief.languageCode).nativeName)")
                            .font(.system(size: 10, weight: .semibold))
                            .foregroundStyle(palette.accentAi)
                        Text(secondaryBrief.headline)
                            .font(.system(size: 11.5, weight: .semibold))
                            .foregroundStyle(palette.inkPrimary)
                        Text(secondaryBrief.executiveSummary)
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

            if !brief.factCheck.isHealthy || !brief.factCheck.validCitations.isEmpty {
                factGuardBar(brief.factCheck)
            }

        case .decisions:
            if brief.decisions.isEmpty {
                emptyHint(s("cf_ai.section.decisions_empty"))
            } else {
                ForEach(brief.decisions) { dec in
                    HStack(alignment: .top, spacing: 8) {
                        Text("#\(dec.messageIndex)")
                            .font(.system(size: 10, weight: .bold, design: .monospaced))
                            .foregroundStyle(palette.accentPrimary)
                            .padding(.horizontal, 5)
                            .padding(.vertical, 1.5)
                            .background(Capsule().fill(palette.accentPrimarySoft))
                        VStack(alignment: .leading, spacing: 1.5) {
                            Text("\(dec.speaker): \(dec.summary)")
                                .font(.system(size: 11.5, weight: .medium))
                                .foregroundStyle(palette.inkPrimary)
                            if !dec.impact.isEmpty {
                                Text(dec.impact)
                                    .font(.system(size: 10.5))
                                    .foregroundStyle(palette.inkSecondary)
                            }
                        }
                    }
                }
            }

        case .commitments:
            if brief.commitments.isEmpty {
                emptyHint(s("cf_ai.section.commitments_empty"))
            } else {
                ForEach(brief.commitments) { item in
                    HStack(spacing: 8) {
                        Text("#\(item.messageIndex)")
                            .font(.system(size: 10, weight: .bold, design: .monospaced))
                            .foregroundStyle(palette.accentPrimary)
                        Text(item.owner)
                            .font(.system(size: 11, weight: .semibold))
                            .foregroundStyle(palette.inkPrimary)
                            .frame(width: 120, alignment: .leading)
                        Text(item.obligation)
                            .font(.system(size: 11))
                            .foregroundStyle(palette.inkSecondary)
                            .frame(maxWidth: .infinity, alignment: .leading)
                        Text(item.deadlineOrAmount)
                            .font(.system(size: 10.5, weight: .semibold, design: .monospaced))
                            .foregroundStyle(palette.accentAi)
                    }
                    .padding(.vertical, 2)
                }
            }

        case .risks:
            HStack(alignment: .top, spacing: PlumeMetrics.space3) {
                VStack(alignment: .leading, spacing: 4) {
                    Text(s("cf_ai.section.risks"))
                        .font(.system(size: 10.5, weight: .semibold))
                        .foregroundStyle(palette.inkTertiary)
                    if brief.openRisks.isEmpty {
                        emptyHint(s("cf_ai.section.risks_empty"))
                    } else {
                        ForEach(brief.openRisks) { risk in
                            HStack(alignment: .top, spacing: 5) {
                                Text(risk.severity.localizedTitle(localeCode: localeCode))
                                    .font(.system(size: 9.5, weight: .bold))
                                    .foregroundStyle(riskColor(risk.severity))
                                    .padding(.horizontal, 5)
                                    .padding(.vertical, 1)
                                    .background(Capsule().fill(riskBg(risk.severity)))
                                Text(risk.detail)
                                    .font(.system(size: 11))
                                    .foregroundStyle(palette.inkPrimary)
                            }
                        }
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)

                VStack(alignment: .leading, spacing: 4) {
                    Text(s("cf_ai.section.stances"))
                        .font(.system(size: 10.5, weight: .semibold))
                        .foregroundStyle(palette.inkTertiary)
                    if brief.participantStances.isEmpty {
                        emptyHint(s("cf_ai.section.stances_empty"))
                    } else {
                        ForEach(brief.participantStances) { st in
                            Text("• \(st.participant): \(st.stance)")
                                .font(.system(size: 11))
                                .foregroundStyle(palette.inkPrimary)
                        }
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            }
        }
    }

    private var aiDisabledBanner: some View {
        HStack(spacing: 8) {
            Image(systemName: "info.circle").font(.system(size: 11)).foregroundStyle(palette.accentAi)
            Text(s("cf_ai.drawer.ai_disabled_notice")).font(.system(size: 10.5)).foregroundStyle(palette.inkSecondary)
            Spacer()
            Button(s("cf_ai.drawer.open_ai_settings")) { onOpenAiSettings() }
                .buttonStyle(SettingsActionButtonStyle(variant: .secondary, compact: true))
        }
        .padding(6)
        .background(PlumeMetrics.roundedShape(PlumeMetrics.radiusXs).fill(palette.surfaceSubtle))
    }

    private func factGuardBar(_ check: ThreadCaseFileAiFactCheck) -> some View {
        HStack(spacing: 8) {
            Image(systemName: check.isHealthy ? "checkmark.shield.fill" : "exclamationmark.triangle.fill")
                .font(.system(size: 10.5))
                .foregroundStyle(check.isHealthy ? palette.accentSuccess : palette.accentWarning)
            Text(sf("cf_ai.section.fact_citations_ok", Int64(check.validCitations.count)))
                .font(.system(size: 10.5))
                .foregroundStyle(palette.inkSecondary)
            if !check.invalidCitations.isEmpty {
                let bad = check.invalidCitations.map { "#\($0)" }.joined(separator: ", ")
                Text(sf("cf_ai.section.fact_citations_bad", bad))
                    .font(.system(size: 10.5, weight: .semibold))
                    .foregroundStyle(palette.accentWarning)
            }
            if !check.unmatchedFigures.isEmpty {
                Text(sf("cf_ai.section.fact_figures_unmatched", check.unmatchedFigures.joined(separator: ", ")))
                    .font(.system(size: 10.5, weight: .semibold))
                    .foregroundStyle(palette.accentWarning)
            }
        }
        .padding(.top, 2)
    }

    private func emptyHint(_ text: String) -> some View {
        Text(text).font(.system(size: 11)).foregroundStyle(palette.inkTertiary)
    }

    private func badgePill(_ text: String, icon: String, fg: Color, bg: Color) -> some View {
        HStack(spacing: 3.5) {
            Image(systemName: icon).font(.system(size: 9, weight: .semibold))
            Text(text).font(.system(size: 9.5, weight: .semibold)).lineLimit(1)
        }
        .foregroundStyle(fg)
        .padding(.horizontal, 6.5)
        .padding(.vertical, 2)
        .background(Capsule().fill(bg))
        .fixedSize(horizontal: true, vertical: false)
    }

    private func riskColor(_ sev: ThreadCaseFileAiRiskSeverity) -> Color {
        switch sev {
        case .high: palette.accentDanger
        case .medium: palette.accentWarning
        case .low: palette.accentSuccess
        }
    }

    private func riskBg(_ sev: ThreadCaseFileAiRiskSeverity) -> Color {
        switch sev {
        case .high: palette.accentDangerSoft
        case .medium: palette.accentWarningSoft
        case .low: palette.accentSuccessSoft
        }
    }
}
