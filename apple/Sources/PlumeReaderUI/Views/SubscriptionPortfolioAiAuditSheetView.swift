import AppKit
import PlumeAppCore
import PlumeClient
import PlumeModels
import PlumeReaderKit
import SwiftUI

private enum PortfolioAuditFilterTab: String, CaseIterable, Identifiable {
    case all, keep, digest, unsubscribe
    var id: String { rawValue }
}

/// Atelier `800 × 580` sheet for Subscription Portfolio Signal-to-Noise Audit
/// and Cross-Language Polite Opt-Out / Frequency Note Composer.
struct SubscriptionPortfolioAiAuditSheetView: View {
    @Bindable var store: AppStore
    let senders: [SubscriptionSenderSummary]
    let isDemoActive: Bool
    let onApplyUnsubscribeCandidates: (Set<String>) -> Void

    @Environment(\.dismiss) private var dismiss
    @Environment(\.openWindow) private var openWindow
    @Environment(\.openSettings) private var openSettings
    @Environment(\.plumePalette) private var palette
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.accessibilityReduceTransparency) private var reduceTransparency

    @State private var targetLanguage: TranslationTargetLanguage
    @State private var auditResult: SubscriptionPortfolioAiAuditResult? = nil
    @State private var isAuditing: Bool = false
    @State private var auditError: String? = nil
    @State private var needsAiSetup: Bool = false
    @State private var auditGeneration: Int = 0
    @State private var auditTask: Task<Void, Never>? = nil

    @State private var filterTab: PortfolioAuditFilterTab = .all
    @State private var selectedSenderAddr: String? = nil

    @State private var optOutLanguage: TranslationTargetLanguage = .en
    @State private var optOutGoal: SubscriptionOptOutGoal = .unsubscribePolite
    @State private var optOutNote: String = ""
    @State private var optOutSubject: String = ""
    @State private var optOutBody: String = ""
    @State private var optOutBackTranslation: String = ""
    @State private var isDraftingOptOut: Bool = false
    @State private var optOutError: String? = nil
    @State private var optOutGeneration: Int = 0
    @State private var optOutTask: Task<Void, Never>? = nil
    @State private var didCopyOptOut: Bool = false
    @State private var copyResetTask: Task<Void, Never>? = nil

    init(store: AppStore, senders: [SubscriptionSenderSummary], isDemoActive: Bool, onApplyUnsubscribeCandidates: @escaping (Set<String>) -> Void) {
        self.store = store
        self.senders = senders
        self.isDemoActive = isDemoActive
        self.onApplyUnsubscribeCandidates = onApplyUnsubscribeCandidates
        let pref = store.settings.ai.targetLanguage.trimmingCharacters(in: .whitespacesAndNewlines)
        let initialLang: TranslationTargetLanguage = !pref.isEmpty
            ? TranslationTargetLanguage.from(code: pref)
            : (store.effectiveLocaleCode.lowercased().hasPrefix("zh") ? .zhHans : .en)
        _targetLanguage = State(initialValue: initialLang)
    }

    private var localeCode: String { store.effectiveLocaleCode }
    private var isAiEnabled: Bool { store.settings.ai.enabled }
    private func s(_ key: String) -> String { SubscriptionDigestAiL10n.string(key, localeCode: localeCode) }
    private func sf(_ key: String, _ args: CVarArg...) -> String { String(format: s(key), arguments: args) }

    private var filteredItems: [SubscriptionPortfolioAiItem] {
        guard let auditResult else { return [] }
        switch filterTab {
        case .all: return auditResult.items
        case .keep: return auditResult.items.filter { $0.verdict == .keepActive }
        case .digest: return auditResult.items.filter { $0.verdict == .moveToDigest }
        case .unsubscribe: return auditResult.items.filter { $0.verdict == .unsubscribeCandidate }
        }
    }

    private var selectedItem: SubscriptionPortfolioAiItem? {
        guard let selectedSenderAddr else { return auditResult?.items.first }
        return auditResult?.items.first { $0.senderAddr == selectedSenderAddr } ?? auditResult?.items.first
    }

    private var unsubscribeCandidateAddresses: Set<String> {
        Set((auditResult?.items ?? []).filter { $0.verdict == .unsubscribeCandidate }.map(\.senderAddr))
    }

    var body: some View {
        VStack(spacing: 0) {
            mastheadBar
            Rectangle().fill(palette.borderSubtle).frame(height: 1)
            mainBody.frame(maxWidth: .infinity, maxHeight: .infinity)
        }
        .frame(width: 800, height: 580)
        .background(palette.canvasDetail)
        .task { await runPortfolioAudit(forceRefresh: false) }
        .onChange(of: targetLanguage) { _, _ in Task { await runPortfolioAudit(forceRefresh: false) } }
        .onDisappear { auditTask?.cancel(); optOutTask?.cancel(); copyResetTask?.cancel() }
    }

    // MARK: - Masthead

    private var mastheadBar: some View {
        HStack(spacing: PlumeMetrics.space3) {
            ZStack {
                PlumeMetrics.roundedShape(PlumeMetrics.radiusSm + 2).fill(palette.accentAiSoft)
                PlumeMetrics.roundedShape(PlumeMetrics.radiusSm + 2).strokeBorder(palette.accentAi.opacity(palette.isDark ? 0.36 : 0.24), lineWidth: 1)
                Image(systemName: "waveform.path.ecg").font(.system(size: 13.5, weight: .semibold)).foregroundStyle(palette.accentAi)
            }
            .frame(width: 34, height: 34)

            VStack(alignment: .leading, spacing: 2) {
                HStack(spacing: PlumeMetrics.space2) {
                    Text(s("subs_ai.portfolio.title")).plumeFont(PlumeTypography.windowTitle).foregroundStyle(palette.inkPrimary).lineLimit(1)
                    if let auditResult {
                        badgePill(s(auditResult.usedLiveAi ? "subs_ai.badge.live" : "subs_ai.badge.demo"), fg: auditResult.usedLiveAi ? palette.accentAi : palette.accentOtp, bg: auditResult.usedLiveAi ? palette.accentAiSoft : palette.accentOtpSoft)
                        if auditResult.fromCache { badgePill(s("subs_ai.badge.cached"), fg: palette.accentSuccess, bg: palette.accentSuccessSoft) }
                    } else if isDemoActive {
                        badgePill(s("subs_ai.badge.demo"), fg: palette.accentOtp, bg: palette.accentOtpSoft)
                    }
                }
                Text(s("subs_ai.portfolio.subtitle")).plumeFont(PlumeTypography.timestamp).foregroundStyle(palette.inkSecondary).lineLimit(1)
            }

            Spacer(minLength: PlumeMetrics.space2)

            languageMenu($targetLanguage, prefix: nil)

            if isAuditing {
                Button {
                    auditGeneration &+= 1; auditTask?.cancel(); isAuditing = false
                } label: {
                    Text(s("subs_ai.portfolio.cancel")).plumeFont(PlumeTypography.caption).fontWeight(.semibold)
                        .foregroundStyle(palette.accentDanger).padding(.horizontal, 10).padding(.vertical, 5)
                        .background(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm + 1).fill(palette.accentDangerSoft))
                }.buttonStyle(PlumePressButtonStyle()).focusEffectDisabled()
            } else {
                Button { Task { await runPortfolioAudit(forceRefresh: true) } } label: {
                    HStack(spacing: 4) {
                        Image(systemName: "arrow.clockwise").font(.system(size: 10.5, weight: .semibold))
                        Text(s("subs_ai.portfolio.refresh")).plumeFont(PlumeTypography.caption).fontWeight(.medium)
                    }
                    .foregroundStyle(palette.inkPrimary).padding(.horizontal, 10).padding(.vertical, 5)
                    .background(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm + 1).fill(palette.surfaceCardElevated))
                    .overlay(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm + 1).strokeBorder(palette.borderSubtle, lineWidth: 1))
                }.buttonStyle(PlumePressButtonStyle()).focusEffectDisabled()
            }

            Button { dismiss() } label: {
                Text(s("subs_ai.portfolio.close")).plumeFont(PlumeTypography.caption).fontWeight(.medium)
                    .foregroundStyle(palette.inkPrimary).padding(.horizontal, 10).padding(.vertical, 5)
                    .background(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm + 1).fill(palette.surfaceCard))
                    .overlay(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm + 1).strokeBorder(palette.borderSubtle, lineWidth: 1))
            }.buttonStyle(PlumePressButtonStyle()).focusEffectDisabled().keyboardShortcut(.escape, modifiers: [])
        }
        .padding(.horizontal, PlumeMetrics.space4).padding(.vertical, PlumeMetrics.space3)
        .background(reduceTransparency ? palette.canvasDetail : palette.canvasDetail.opacity(0.96))
    }

    // MARK: - Main Body

    @ViewBuilder
    private var mainBody: some View {
        if isAuditing && auditResult == nil {
            VStack(spacing: PlumeMetrics.space3) {
                ProgressView().controlSize(.regular)
                Text(s("subs_ai.portfolio.loading")).plumeFont(PlumeTypography.callout).foregroundStyle(palette.inkSecondary)
            }.frame(maxWidth: .infinity, maxHeight: .infinity)
        } else if needsAiSetup {
            aiSetupView
        } else if let auditError, auditResult == nil {
            errorView(auditError)
        } else if let auditResult {
            if auditResult.items.isEmpty {
                emptySendersView
            } else {
                VStack(spacing: 0) {
                    kpiStripAndToolbar(auditResult)
                    Rectangle().fill(palette.borderSubtle).frame(height: 1)
                    HStack(spacing: 0) {
                        senderAuditList.frame(width: 445)
                        Rectangle().fill(palette.borderSubtle).frame(width: 1)
                        optOutComposerPane.frame(maxWidth: .infinity, maxHeight: .infinity)
                    }
                }
            }
        }
    }

    private func kpiStripAndToolbar(_ result: SubscriptionPortfolioAiAuditResult) -> some View {
        VStack(alignment: .leading, spacing: PlumeMetrics.space2 + 2) {
            HStack(spacing: PlumeMetrics.space2) {
                kpiTile(title: s("subs_ai.portfolio.kpi.keep"), value: "\(result.keepCount)", tint: palette.accentSuccess, bg: palette.accentSuccessSoft)
                kpiTile(title: s("subs_ai.portfolio.kpi.digest"), value: "\(result.digestCount)", tint: palette.accentPrimary, bg: palette.accentPrimarySoft)
                kpiTile(title: s("subs_ai.portfolio.kpi.unsubscribe"), value: "\(result.unsubscribeCount)", tint: palette.accentWarning, bg: palette.accentWarningSoft)
                kpiTile(title: s("subs_ai.portfolio.kpi.minutes_saved"), value: sf("subs_ai.portfolio.kpi.minutes_value", Int64(result.estimatedWeeklyMinutesSaved)), tint: palette.accentAi, bg: palette.accentAiSoft)
            }

            HStack(spacing: PlumeMetrics.space2) {
                filterPill(.all, label: sf("subs_ai.portfolio.filter.all", Int64(result.items.count)))
                filterPill(.keep, label: sf("subs_ai.portfolio.filter.keep", Int64(result.keepCount)))
                filterPill(.digest, label: sf("subs_ai.portfolio.filter.digest", Int64(result.digestCount)))
                filterPill(.unsubscribe, label: sf("subs_ai.portfolio.filter.unsubscribe", Int64(result.unsubscribeCount)))

                Spacer(minLength: PlumeMetrics.space2)

                let candidateAddrs = unsubscribeCandidateAddresses
                Button {
                    onApplyUnsubscribeCandidates(candidateAddrs)
                    dismiss()
                } label: {
                    HStack(spacing: 5) {
                        Image(systemName: "checklist").font(.system(size: 10.5, weight: .semibold))
                        Text(candidateAddrs.isEmpty ? s("subs_ai.portfolio.no_candidates") : sf("subs_ai.portfolio.select_candidates", Int64(candidateAddrs.count)))
                            .plumeFont(PlumeTypography.caption).fontWeight(.semibold)
                    }
                    .foregroundStyle(candidateAddrs.isEmpty ? palette.inkTertiary : palette.inkOnAccent)
                    .padding(.horizontal, 10).padding(.vertical, 5)
                    .background(Capsule().fill(candidateAddrs.isEmpty ? palette.surfaceSubtle : palette.accentPrimary))
                }
                .buttonStyle(PlumePressButtonStyle()).focusEffectDisabled().disabled(candidateAddrs.isEmpty).fixedSize()
            }
        }
        .padding(.horizontal, PlumeMetrics.space4).padding(.vertical, PlumeMetrics.space3)
        .background(palette.canvasList)
    }

    private var senderAuditList: some View {
        ScrollView {
            LazyVStack(spacing: PlumeMetrics.space2) {
                if let note = auditResult?.executiveNoteBilingual, !note.isEmpty {
                    Text(note)
                        .plumeFont(PlumeTypography.caption).foregroundStyle(palette.inkSecondary)
                        .padding(PlumeMetrics.space2 + 2).frame(maxWidth: .infinity, alignment: .leading)
                        .background(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm).fill(palette.accentAiSoft.opacity(0.5)))
                }
                ForEach(filteredItems) { senderAuditCard($0) }
            }
            .padding(PlumeMetrics.space3)
        }
        .background(palette.canvasList)
    }

    private func senderAuditCard(_ item: SubscriptionPortfolioAiItem) -> some View {
        let isSelected = selectedItem?.senderAddr == item.senderAddr
        let shape = PlumeMetrics.roundedShape(PlumeMetrics.radiusMd)
        return Button { selectSender(item) } label: {
            VStack(alignment: .leading, spacing: 6) {
                HStack(alignment: .center, spacing: PlumeMetrics.space2) {
                    PlumeAvatarBadge(name: item.senderName, size: 24, shape: .squircle)
                    VStack(alignment: .leading, spacing: 1) {
                        Text(item.senderName).plumeFont(PlumeTypography.callout).fontWeight(.semibold).foregroundStyle(palette.inkPrimary).lineLimit(1)
                        Text(item.senderAddr).plumeFont(PlumeTypography.timestamp).foregroundStyle(palette.inkTertiary).lineLimit(1)
                    }
                    Spacer(minLength: 4)
                    badgePill(item.detectedLanguage.uppercased(), fg: palette.inkSecondary, bg: palette.surfaceSubtle)
                    verdictPill(item.verdict)
                }

                HStack(spacing: PlumeMetrics.space2) {
                    Text(sf("subs_ai.portfolio.signal_meter", Int64(item.signalScore), Int64(item.noiseScore)))
                        .plumeFont(PlumeTypography.timestamp).fontWeight(.medium).foregroundStyle(palette.inkSecondary)
                    GeometryReader { geo in
                        let w = max(0, geo.size.width)
                        let frac = min(max(Double(item.signalScore) / 100.0, 0.05), 1.0)
                        ZStack(alignment: .leading) {
                            Capsule().fill(palette.surfaceSubtle)
                            Capsule().fill(verdictColor(item.verdict)).frame(width: w * frac)
                        }
                    }.frame(height: 4)
                    Text(item.topicCluster).plumeFont(PlumeTypography.timestamp).foregroundStyle(palette.accentPrimary).lineLimit(1)
                }

                if let peer = item.overlapPeerName {
                    HStack(spacing: 4) {
                        Image(systemName: "square.on.square").font(.system(size: 9.5, weight: .semibold))
                        Text(sf("subs_ai.portfolio.overlap_badge", peer)).plumeFont(PlumeTypography.timestamp).fontWeight(.medium)
                    }
                    .foregroundStyle(palette.accentWarning).padding(.horizontal, 7).padding(.vertical, 2)
                    .background(Capsule().fill(palette.accentWarningSoft))
                }

                Text(item.rationaleBilingual)
                    .plumeFont(PlumeTypography.caption).foregroundStyle(palette.inkSecondary)
                    .fixedSize(horizontal: false, vertical: true).multilineTextAlignment(.leading)
            }
            .padding(PlumeMetrics.space3).frame(maxWidth: .infinity, alignment: .leading)
            .background(shape.fill(isSelected ? palette.surfaceSelection : palette.surfaceCard))
            .overlay(shape.strokeBorder(isSelected ? palette.surfaceSelectionBorder : palette.borderSubtle, lineWidth: isSelected ? 1.2 : 0.8))
            .contentShape(shape)
        }
        .buttonStyle(PlumePressButtonStyle(pressedScale: 0.99)).focusEffectDisabled()
    }

    // MARK: - Opt-Out & Frequency Note Composer

    private var optOutComposerPane: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: PlumeMetrics.space3) {
                HStack(spacing: 6) {
                    Image(systemName: "paperplane.circle.fill").font(.system(size: 13, weight: .semibold)).foregroundStyle(palette.accentAi)
                    Text(s("subs_ai.optout.title")).plumeFont(PlumeTypography.cardTitle).foregroundStyle(palette.inkPrimary)
                }

                if let item = selectedItem {
                    HStack(spacing: 6) {
                        Text(item.senderName).plumeFont(PlumeTypography.caption).fontWeight(.semibold).foregroundStyle(palette.inkPrimary)
                        Text("<\(item.senderAddr)>").plumeFont(PlumeTypography.timestamp).foregroundStyle(palette.inkTertiary).lineLimit(1)
                    }

                    HStack(spacing: PlumeMetrics.space2) {
                        languageMenu($optOutLanguage, prefix: "\(s("subs_ai.optout.target_lang")):")
                        Menu {
                            ForEach(SubscriptionOptOutGoal.allCases) { goal in
                                Button { optOutGoal = goal } label: {
                                    if optOutGoal == goal { Label(goal.localizedTitle(localeCode: localeCode), systemImage: "checkmark") }
                                    else { Text(goal.localizedTitle(localeCode: localeCode)) }
                                }
                            }
                        } label: {
                            HStack(spacing: 4) {
                                Image(systemName: optOutGoal.sfSymbol).font(.system(size: 10))
                                Text(optOutGoal.localizedTitle(localeCode: localeCode)).plumeFont(PlumeTypography.caption).fontWeight(.semibold)
                                Image(systemName: "chevron.down").font(.system(size: 8))
                            }
                            .foregroundStyle(palette.inkPrimary).padding(.horizontal, 8).padding(.vertical, 4.5)
                            .background(Capsule().fill(palette.surfaceSubtle))
                        }.menuStyle(.borderlessButton).menuIndicator(.hidden).fixedSize()
                    }

                    TextField(s("subs_ai.optout.note_placeholder"), text: $optOutNote)
                        .textFieldStyle(.roundedBorder).plumeFont(PlumeTypography.caption)

                    HStack {
                        Button { generateOptOutDraft(for: item) } label: {
                            HStack(spacing: 5) {
                                if isDraftingOptOut { ProgressView().controlSize(.small).scaleEffect(0.7).frame(width: 11, height: 11) }
                                else { Image(systemName: "sparkles").font(.system(size: 10.5, weight: .semibold)) }
                                Text(s(isDraftingOptOut ? "subs_ai.optout.drafting" : "subs_ai.optout.draft_button")).plumeFont(PlumeTypography.caption).fontWeight(.semibold)
                            }
                            .foregroundStyle(palette.inkOnAccent).padding(.horizontal, 11).padding(.vertical, 5.5)
                            .background(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm).fill(palette.accentAi))
                        }.buttonStyle(PlumePressButtonStyle()).focusEffectDisabled().disabled(isDraftingOptOut)

                        if let optOutError { Text(optOutError).plumeFont(PlumeTypography.timestamp).foregroundStyle(palette.accentDanger).lineLimit(1) }
                    }

                    if !optOutBody.isEmpty { optOutDraftEditor(item: item) }
                } else {
                    Text(s("subs_ai.optout.empty_selection")).plumeFont(PlumeTypography.callout).foregroundStyle(palette.inkSecondary)
                }
            }
            .padding(PlumeMetrics.space3 + 2)
        }
        .background(palette.canvasDetail)
    }

    private func optOutDraftEditor(item: SubscriptionPortfolioAiItem) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(s("subs_ai.optout.subject_label").uppercased()).plumeFont(PlumeTypography.sectionHeader).foregroundStyle(palette.inkTertiary)
            TextField("", text: $optOutSubject).textFieldStyle(.roundedBorder).plumeFont(PlumeTypography.caption)

            Text(s("subs_ai.optout.body_label").uppercased()).plumeFont(PlumeTypography.sectionHeader).foregroundStyle(palette.inkTertiary)
            TextEditor(text: $optOutBody)
                .font(.system(size: 12)).scrollContentBackground(.hidden).padding(6).frame(minHeight: 110, maxHeight: 135)
                .background(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm).fill(palette.surfaceCard))
                .overlay(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm).strokeBorder(palette.borderSubtle, lineWidth: 1))

            if !optOutBackTranslation.isEmpty {
                Text(s("subs_ai.optout.back_translation_label").uppercased()).plumeFont(PlumeTypography.sectionHeader).foregroundStyle(palette.accentPrimary)
                Text(optOutBackTranslation)
                    .plumeFont(PlumeTypography.caption).foregroundStyle(palette.inkSecondary)
                    .padding(8).frame(maxWidth: .infinity, alignment: .leading)
                    .background(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm).fill(palette.surfaceSubtle)).textSelection(.enabled)
            }

            HStack(spacing: PlumeMetrics.space2) {
                Button { copyOptOutDraft() } label: {
                    HStack(spacing: 4) {
                        Image(systemName: didCopyOptOut ? "checkmark" : "doc.on.doc").font(.system(size: 10.5))
                        Text(s(didCopyOptOut ? "subs_ai.optout.copied" : "subs_ai.optout.copy")).plumeFont(PlumeTypography.caption).fontWeight(.semibold)
                    }
                    .foregroundStyle(didCopyOptOut ? palette.accentSuccess : palette.inkPrimary)
                    .padding(.horizontal, 10).padding(.vertical, 5.5)
                    .background(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm).fill(didCopyOptOut ? palette.accentSuccessSoft : palette.surfaceSubtle))
                    .overlay(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm).strokeBorder(palette.borderSubtle, lineWidth: 1))
                }.buttonStyle(PlumePressButtonStyle()).focusEffectDisabled()

                Button { openOptOutInCompose(item: item) } label: {
                    HStack(spacing: 4) {
                        Image(systemName: "square.and.pencil").font(.system(size: 10.5))
                        Text(s("subs_ai.optout.open_compose")).plumeFont(PlumeTypography.caption).fontWeight(.semibold)
                    }
                    .foregroundStyle(palette.inkOnAccent).padding(.horizontal, 10).padding(.vertical, 5.5)
                    .background(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm).fill(palette.accentPrimary))
                }.buttonStyle(PlumePressButtonStyle()).focusEffectDisabled()
            }
        }
    }

    // MARK: - Small UI Helpers & States

    private func languageMenu(_ selection: Binding<TranslationTargetLanguage>, prefix: String?) -> some View {
        Menu {
            ForEach(TranslationTargetLanguage.allCases) { lang in
                Button { selection.wrappedValue = lang } label: {
                    if selection.wrappedValue == lang { Label(lang.nativeName, systemImage: "checkmark") }
                    else { Text(lang.nativeName) }
                }
            }
        } label: {
            HStack(spacing: 4) {
                if let prefix { Text(prefix).plumeFont(PlumeTypography.timestamp).foregroundStyle(palette.inkTertiary) }
                else { Image(systemName: "globe").font(.system(size: 10.5, weight: .semibold)) }
                Text(selection.wrappedValue.nativeName).plumeFont(PlumeTypography.caption).fontWeight(.medium)
                Image(systemName: "chevron.down").font(.system(size: 8, weight: .semibold))
            }
            .foregroundStyle(palette.inkPrimary).padding(.horizontal, 8.5).padding(.vertical, 4.5)
            .background(Capsule().fill(prefix == nil ? palette.surfaceCardElevated : palette.surfaceSubtle))
            .overlay(Capsule().strokeBorder(prefix == nil ? palette.borderSubtle : Color.clear, lineWidth: 1))
        }.menuStyle(.borderlessButton).menuIndicator(.hidden).fixedSize()
    }

    private func kpiTile(title: String, value: String, tint: Color, bg: Color) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(title).plumeFont(PlumeTypography.timestamp).foregroundStyle(palette.inkSecondary).lineLimit(1)
            Text(value).font(.system(size: 16, weight: .bold).monospacedDigit()).foregroundStyle(tint)
        }
        .padding(.horizontal, 10).padding(.vertical, 7).frame(maxWidth: .infinity, alignment: .leading)
        .background(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm + 1).fill(bg.opacity(palette.isDark ? 0.55 : 0.72)))
    }

    private func filterPill(_ tab: PortfolioAuditFilterTab, label: String) -> some View {
        let isActive = filterTab == tab
        return Button { PlumeMotion.perform(PlumeMotion.snappy, reduceMotion: reduceMotion) { filterTab = tab } } label: {
            Text(label).plumeFont(PlumeTypography.caption).fontWeight(isActive ? .semibold : .medium)
                .foregroundStyle(isActive ? palette.inkPrimary : palette.inkSecondary)
                .padding(.horizontal, 9).padding(.vertical, 4)
                .background(Capsule().fill(isActive ? palette.surfaceSelection : palette.surfaceSubtle))
                .overlay(Capsule().strokeBorder(isActive ? palette.surfaceSelectionBorder : palette.borderSubtle, lineWidth: 1))
        }.buttonStyle(PlumePressButtonStyle()).focusEffectDisabled().fixedSize()
    }

    private func verdictPill(_ verdict: SubscriptionPortfolioVerdict) -> some View {
        HStack(spacing: 3.5) {
            Image(systemName: verdict.sfSymbol).font(.system(size: 9.5, weight: .semibold))
            Text(verdict.localizedTitle(localeCode: localeCode)).plumeFont(PlumeTypography.timestamp).fontWeight(.semibold)
        }
        .foregroundStyle(verdictColor(verdict)).padding(.horizontal, 7).padding(.vertical, 2.5)
        .background(Capsule().fill(verdictSoftColor(verdict))).fixedSize()
    }

    private func badgePill(_ text: String, fg: Color, bg: Color) -> some View {
        Text(text).plumeFont(PlumeTypography.timestamp).fontWeight(.semibold).foregroundStyle(fg)
            .padding(.horizontal, 7).padding(.vertical, 2).background(Capsule().fill(bg)).fixedSize()
    }

    private func verdictColor(_ verdict: SubscriptionPortfolioVerdict) -> Color {
        switch verdict { case .keepActive: palette.accentSuccess; case .moveToDigest: palette.accentPrimary; case .unsubscribeCandidate: palette.accentWarning }
    }

    private func verdictSoftColor(_ verdict: SubscriptionPortfolioVerdict) -> Color {
        switch verdict { case .keepActive: palette.accentSuccessSoft; case .moveToDigest: palette.accentPrimarySoft; case .unsubscribeCandidate: palette.accentWarningSoft }
    }

    private var emptySendersView: some View {
        VStack(spacing: PlumeMetrics.space2) {
            Image(systemName: "tray").font(.system(size: 26)).foregroundStyle(palette.inkTertiary)
            Text(s("subs_ai.portfolio.empty_senders")).plumeFont(PlumeTypography.callout).foregroundStyle(palette.inkSecondary)
        }.frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    private var aiSetupView: some View {
        VStack(spacing: PlumeMetrics.space3) {
            Image(systemName: "sparkles").font(.system(size: 24, weight: .semibold)).foregroundStyle(palette.accentAi)
            Text(s("subs_ai.setup.title")).plumeFont(PlumeTypography.cardTitle).foregroundStyle(palette.inkPrimary)
            Text(s("subs_ai.setup.subtitle")).plumeFont(PlumeTypography.callout).foregroundStyle(palette.inkSecondary).multilineTextAlignment(.center).frame(maxWidth: 420)
            Button(s("subs_ai.setup.open_settings")) { store.selectedSettingsTab = .ai; openSettings(); dismiss() }.buttonStyle(.borderedProminent)
        }.frame(maxWidth: .infinity, maxHeight: .infinity).padding(PlumeMetrics.space6)
    }

    private func errorView(_ msg: String) -> some View {
        VStack(spacing: PlumeMetrics.space3) {
            Image(systemName: "exclamationmark.triangle.fill").font(.system(size: 24)).foregroundStyle(palette.accentWarning)
            Text(sf("subs_ai.error.prefix", msg)).plumeFont(PlumeTypography.callout).foregroundStyle(palette.inkSecondary).multilineTextAlignment(.center).frame(maxWidth: 440)
            Button(s("subs_ai.error.retry")) { Task { await runPortfolioAudit(forceRefresh: true) } }.buttonStyle(.borderedProminent)
        }.frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    // MARK: - Async Orchestration

    private func selectSender(_ item: SubscriptionPortfolioAiItem) {
        selectedSenderAddr = item.senderAddr
        optOutLanguage = TranslationTargetLanguage.from(code: item.detectedLanguage)
        optOutGoal = switch item.verdict {
        case .unsubscribeCandidate: .unsubscribePolite
        case .moveToDigest: .switchToWeeklyDigest
        case .keepActive: .updateTopicPrefs
        }
        optOutError = nil
        if isDemoActive { generateOptOutDraft(for: item) }
    }

    private func runPortfolioAudit(forceRefresh: Bool) async {
        auditTask?.cancel()
        auditGeneration &+= 1
        let gen = auditGeneration
        auditError = nil; needsAiSetup = false

        if !isDemoActive && !isAiEnabled { needsAiSetup = true; return }

        let targetLang = targetLanguage
        let corpus = senders.map { "\($0.displayName) \($0.latestSubject)" }.joined(separator: "\n")
        let glossary = SubscriptionDigestAiEngine.activeGlossary(matching: corpus, isDemo: isDemoActive, localeCode: localeCode)
        let cacheKey = SubscriptionDigestAiEngine.portfolioAuditCacheKey(senders: senders, targetLanguage: targetLang, glossaryFingerprint: glossary.fingerprint)

        isAuditing = true
        let task = Task { @MainActor in
            defer { if gen == auditGeneration { isAuditing = false } }

            if !forceRefresh,
               let cachedJson = try? await store.client.getTranslationCache(key: cacheKey),
               let cached = SubscriptionDigestAiEngine.decodeCache(cachedJson, as: SubscriptionPortfolioAiAuditResult.self),
               !(!cached.usedLiveAi && isAiEnabled && !isDemoActive) {
                guard !Task.isCancelled, gen == auditGeneration else { return }
                auditResult = cached.withFromCache(true)
                if let first = cached.items.first { selectSender(first) }
                return
            }

            if isDemoActive {
                if !reduceMotion { try? await Task.sleep(for: .milliseconds(120)) }
                guard !Task.isCancelled, gen == auditGeneration else { return }
                let demo = SubscriptionDigestAiEngine.demoPortfolioAudit(senders: senders, targetLanguage: targetLang, localeCode: localeCode)
                auditResult = demo
                if let first = demo.items.first { selectSender(first) }
                if let encoded = SubscriptionDigestAiEngine.encodeCache(demo) { try? await store.client.setTranslationCache(key: cacheKey, contentJson: encoded) }
                return
            }

            guard !senders.isEmpty else {
                auditResult = SubscriptionPortfolioAiAuditResult(items: [], totalSenders: 0, keepCount: 0, digestCount: 0, unsubscribeCount: 0, estimatedWeeklyMinutesSaved: 0, executiveNoteBilingual: "", usedLiveAi: true)
                return
            }

            let prompt = SubscriptionDigestAiEngine.buildPortfolioAuditPrompt(senders: senders, targetLanguage: targetLang, glossaryEntries: glossary.entries, uiLocaleCode: localeCode)
            do {
                let res = try await store.client.aiCompleteText(
                    system: prompt.subject,
                    prompt: prompt.body,
                    scenario: "analysis",
                    outputLanguage: targetLang.aiLanguageCode,
                    responseFormat: "json",
                    glossary: glossary.params.isEmpty ? nil : glossary.params
                )
                guard !Task.isCancelled, gen == auditGeneration else { return }
                let parsed = SubscriptionDigestAiEngine.parsePortfolioAuditResponse(rawText: res.text, senders: senders, targetLanguage: targetLang, usedLiveAi: true, localeCode: localeCode)
                auditResult = parsed
                if let first = parsed.items.first { selectSender(first) }
                if let encoded = SubscriptionDigestAiEngine.encodeCache(parsed) { try? await store.client.setTranslationCache(key: cacheKey, contentJson: encoded) }
            } catch {
                guard !Task.isCancelled, gen == auditGeneration else { return }
                auditError = error.localizedDescription
            }
        }
        auditTask = task
        await task.value
    }

    private func generateOptOutDraft(for item: SubscriptionPortfolioAiItem) {
        optOutTask?.cancel()
        optOutGeneration &+= 1
        let gen = optOutGeneration
        optOutError = nil
        let targetLang = optOutLanguage; let goal = optOutGoal; let note = optOutNote
        let sender = senders.first { $0.senderAddr == item.senderAddr } ?? SubscriptionSenderSummary(senderAddr: item.senderAddr, senderName: item.senderName, accountId: store.preferredAccountId, totalCount: 1, recent30dCount: 1, unreadCount: 0, readRatePct: UInt8(item.signalScore), isInactive: false, latestMessageId: "", latestSubject: item.topicCluster, latestDateTs: 0)

        if isDemoActive || !isAiEnabled {
            let demoDraft = SubscriptionDigestAiEngine.demoOptOutDraft(sender: sender, targetLanguage: targetLang, goal: goal, uiLocaleCode: localeCode, customNote: note)
            optOutSubject = demoDraft.subject; optOutBody = demoDraft.body; optOutBackTranslation = demoDraft.backTranslation
            return
        }

        let backLang = TranslationTargetLanguage.from(code: localeCode)
        let glossary = SubscriptionDigestAiEngine.activeGlossary(matching: "\(sender.displayName) \(note)", isDemo: false, localeCode: localeCode)
        let cacheKey = SubscriptionDigestAiEngine.optOutDraftCacheKey(senderAddr: sender.senderAddr, targetLanguage: targetLang, goal: goal, customNote: note, glossaryFingerprint: glossary.fingerprint)

        isDraftingOptOut = true
        optOutTask = Task { @MainActor in
            defer { if gen == optOutGeneration { isDraftingOptOut = false } }
            if let cachedJson = try? await store.client.getTranslationCache(key: cacheKey),
               let cached = SubscriptionDigestAiEngine.decodeCache(cachedJson, as: SubscriptionOptOutDraftResult.self) {
                guard !Task.isCancelled, gen == optOutGeneration else { return }
                optOutSubject = cached.subject; optOutBody = cached.body; optOutBackTranslation = cached.backTranslation
                return
            }

            let prompt = SubscriptionDigestAiEngine.buildOptOutDraftPrompt(sender: sender, targetLanguage: targetLang, goal: goal, backTranslationLanguage: backLang, glossaryEntries: glossary.entries, customNote: note)
            do {
                let res = try await store.client.aiCompleteText(
                    system: prompt.subject,
                    prompt: prompt.body,
                    scenario: "compose",
                    outputLanguage: targetLang.aiLanguageCode,
                    responseFormat: "json",
                    glossary: glossary.params.isEmpty ? nil : glossary.params
                )
                guard !Task.isCancelled, gen == optOutGeneration else { return }
                let parsed = SubscriptionDigestAiEngine.parseOptOutDraftResponse(rawText: res.text, rawSubject: "", sender: sender, targetLanguage: targetLang, goal: goal, usedLiveAi: true, localeCode: localeCode)
                optOutSubject = parsed.subject; optOutBody = parsed.body; optOutBackTranslation = parsed.backTranslation
                if let encoded = SubscriptionDigestAiEngine.encodeCache(parsed) { try? await store.client.setTranslationCache(key: cacheKey, contentJson: encoded) }
            } catch {
                guard !Task.isCancelled, gen == optOutGeneration else { return }
                optOutError = error.localizedDescription
            }
        }
    }

    private func copyOptOutDraft() {
        NSPasteboard.general.clearContents()
        NSPasteboard.general.setString("\(optOutSubject)\n\n\(optOutBody)", forType: .string)
        didCopyOptOut = true
        copyResetTask?.cancel()
        copyResetTask = Task { @MainActor in
            try? await Task.sleep(for: .seconds(1.5))
            guard !Task.isCancelled else { return }
            didCopyOptOut = false
        }
        store.showActionToast(s("subs_ai.optout.toast_copied"))
    }

    private func openOptOutInCompose(item: SubscriptionPortfolioAiItem) {
        store.prepareNewCompose()
        store.composeState.to = item.senderAddr
        store.composeState.subject = optOutSubject
        store.composeState.body = ComposeSignatureHelper.applyInitialSignature(body: optOutBody, signature: store.signatureForAccount(id: store.preferredAccountId, context: .newMessage))
        store.composeState.suggestedTranslateLanguage = optOutLanguage
        openWindow(id: "compose")
        store.showActionToast(s("subs_ai.optout.toast_compose"))
        dismiss()
    }
}
