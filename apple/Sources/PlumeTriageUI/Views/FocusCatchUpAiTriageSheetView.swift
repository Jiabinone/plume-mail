import AppKit
import PlumeAppCore
import PlumeClient
import PlumeModels
import PlumeTriageKit
import SwiftUI

/// Full-featured 840×600 AI Focus Catch-Up Studio combining a bucketed Smart Release Plan
/// with a cross-language Return-to-Desk Quick Reply workshop (with back-translation and Fact Guard).
package struct FocusCatchUpAiTriageSheetView: View {
    @Bindable package var controller: FocusModeController
    @Bindable package var store: AppStore
    package let localeCode: String
    package let brief: FocusAiCatchUpBrief?
    package let isLoadingBrief: Bool
    package let briefError: String?
    package let targetLanguage: TranslationTargetLanguage
    package let onSelectTargetLanguage: (TranslationTargetLanguage) -> Void
    package let onRefreshBrief: () -> Void
    package let onExecuteBatchPlan: ([String: FocusAiRecommendedAction]) async -> Int
    package let onOpenMessage: (String) -> Void

    @Environment(\.dismiss) private var dismiss
    @Environment(\.openSettings) private var openSettings
    @Environment(\.openWindow) private var openWindow
    @Environment(\.plumePalette) var palette

    @State private var checkedIds: Set<String> = []
    @State private var actionOverrides: [String: FocusAiRecommendedAction] = [:]
    @State private var isExecutingBatch: Bool = false
    @State private var batchToastText: String? = nil

    @State private var selectedReplyItemId: String? = nil
    @State var replyIntent: FocusAiReplyIntent = .acknowledgeWithEta
    @State var replyTone: FocusAiReplyTone = .warm
    @State var replyTargetLanguage: TranslationTargetLanguage = .en
    @State var etaText: String = ""
    @State var editedSubject: String = ""
    @State var editedBody: String = ""
    @State var replyDraft: FocusAiReturnReplyDraft? = nil
    @State private var isBackTranslationExpanded: Bool = true
    @State var isGeneratingReply: Bool = false
    @State var replyError: String? = nil
    @State var replyToastText: String? = nil
    @State var replyTask: Task<Void, Never>? = nil
    @State var activeReplyStreamId: String? = nil
    @State var streamingReplyPreviewText: String = ""
    @State var replyRequestToken: UUID = UUID()

    package init(
        controller: FocusModeController,
        store: AppStore,
        localeCode: String,
        brief: FocusAiCatchUpBrief?,
        isLoadingBrief: Bool,
        briefError: String?,
        targetLanguage: TranslationTargetLanguage,
        onSelectTargetLanguage: @escaping (TranslationTargetLanguage) -> Void,
        onRefreshBrief: @escaping () -> Void,
        onExecuteBatchPlan: @escaping ([String: FocusAiRecommendedAction]) async -> Int,
        onOpenMessage: @escaping (String) -> Void
    ) {
        self.controller = controller
        self.store = store
        self.localeCode = localeCode
        self.brief = brief
        self.isLoadingBrief = isLoadingBrief
        self.briefError = briefError
        self.targetLanguage = targetLanguage
        self.onSelectTargetLanguage = onSelectTargetLanguage
        self.onRefreshBrief = onRefreshBrief
        self.onExecuteBatchPlan = onExecuteBatchPlan
        self.onOpenMessage = onOpenMessage
    }

    func lc(_ key: String) -> String { FocusCatchUpAiL10n.string(key, localeCode: localeCode) }
    private func lcf(_ key: String, _ args: CVarArg...) -> String {
        let resolved = FocusCatchUpAiL10n.resolvedLocaleCode(from: localeCode)
        return String(format: lc(key), locale: Locale(identifier: resolved), arguments: args)
    }

    var isDemoActive: Bool { store.isDemoMode || store.launchDemoMode }
    var isAiLive: Bool { store.settings.ai.enabled }

    private var vipAddresses: Set<String> {
        Set(store.senderPreferences.filter { $0.isVip == true }.map { SenderPreference.normalizedAddress($0.senderAddr) })
    }

    private var knownMessages: [MessageSummary] {
        var combined: [MessageSummary] = []
        var seen: Set<String> = []
        for msg in store.messages where seen.insert(msg.id).inserted { combined.append(msg) }
        for msg in store.recentUnreadMessages where seen.insert(msg.id).inserted { combined.append(msg) }
        if let detail = store.selectedDetail, seen.insert(detail.summary.id).inserted { combined.append(detail.summary) }
        return combined
    }

    private var classifiedItems: [FocusCatchUpItem] {
        FocusCatchUpEngine.classify(records: controller.heldNotifications, messages: knownMessages, vipAddresses: vipAddresses)
    }

    private var effectiveBrief: FocusAiCatchUpBrief {
        if let brief { return brief }
        let glossaryCount = TranslationGlossaryStore.shared.enabledCount
        return isDemoActive
            ? FocusCatchUpAiEngine.demoBrief(items: classifiedItems, targetLanguage: targetLanguage, localeCode: localeCode, glossaryAppliedCount: glossaryCount)
            : FocusCatchUpAiEngine.heuristicBrief(items: classifiedItems, targetLanguage: targetLanguage, localeCode: localeCode, glossaryAppliedCount: glossaryCount)
    }

    var selectedReplyItem: FocusCatchUpItem? {
        if let id = selectedReplyItemId, let match = classifiedItems.first(where: { $0.id == id }) { return match }
        return highestPriorityItem ?? classifiedItems.first
    }

    private var highestPriorityItem: FocusCatchUpItem? {
        if let top = effectiveBrief.assessments.sorted(by: { $0.urgencyScore > $1.urgencyScore }).first,
           let match = classifiedItems.first(where: { $0.id == top.id }) {
            return match
        }
        return classifiedItems.first
    }

    private var liveFactGuard: FocusAiFactGuardResult {
        var texts: [String] = []
        let trimmedEta = etaText.trimmingCharacters(in: .whitespacesAndNewlines)
        if !trimmedEta.isEmpty { texts.append(trimmedEta) }
        if let item = selectedReplyItem, replyDraft?.isDemo == false {
            texts.append(item.record.subject)
            if let snip = item.matchedSummary?.snippet { texts.append(snip) }
        }
        return FocusCatchUpAiEngine.verifyFactPreservation(sourceTexts: texts, draftBody: "\(editedSubject)\n\(editedBody)")
    }

    package var body: some View {
        VStack(spacing: 0) {
            headerBar
            Rectangle().fill(palette.borderSubtle).frame(height: 1)
            if let bannerText = activeBannerText {
                aiStatusBanner(bannerText)
                Rectangle().fill(palette.borderSubtle).frame(height: 1)
            }
            HStack(spacing: 0) {
                leftReleasePlanPane.frame(width: 452)
                Rectangle().fill(palette.borderSubtle).frame(width: 1)
                rightReplyStudioPane.frame(maxWidth: .infinity)
            }
            .background(palette.canvasDetail)
        }
        .frame(width: 840, height: 600)
        .background(palette.canvasDetail)
        .task { syncDefaultsFromBrief() }
        .onChange(of: brief?.generatedAtTs) { _, _ in syncSelectionAfterBriefUpdate() }
        .onDisappear { cancelActiveReplyStream(notifyServer: true) }
    }

    private var activeBannerText: String? {
        if let briefError, !briefError.isEmpty { return briefError }
        if !isAiLive && !isDemoActive { return lc("catchup_ai.drawer.ai_disabled_hint") }
        return nil
    }

    // MARK: - Header & Banner

    private var headerBar: some View {
        HStack(spacing: PlumeMetrics.space3) {
            ZStack {
                PlumeMetrics.roundedShape(PlumeMetrics.radiusSm + 1).fill(palette.accentAiSoft)
                Image(systemName: "sparkles").font(.system(size: 13, weight: .semibold)).foregroundStyle(palette.accentAi)
            }
            .frame(width: 30, height: 30)

            VStack(alignment: .leading, spacing: 2) {
                HStack(spacing: 6) {
                    Text(lc("catchup_ai.studio.title")).plumeFont(PlumeTypography.cardTitle).foregroundStyle(palette.inkPrimary)
                    if effectiveBrief.isDemo {
                        pillBadge(lc("catchup_ai.drawer.demo_badge"), fg: palette.accentAi, bg: palette.accentAiSoft)
                    } else if effectiveBrief.isHeuristicFallback {
                        pillBadge(lc("catchup_ai.drawer.heuristic_badge"), fg: palette.accentWarning, bg: palette.accentWarningSoft)
                    }
                }
                Text(lcf("catchup_ai.studio.subtitle", Int64(classifiedItems.count), targetLanguage.nativeName))
                    .plumeFont(PlumeTypography.caption).foregroundStyle(palette.inkSecondary).lineLimit(1)
            }
            Spacer()
            languageDropdown(selection: targetLanguage, accent: palette.accentPrimary) { onSelectTargetLanguage($0) }
            PlumeSubtlePillButton(title: lc("catchup_ai.studio.refresh"), systemImage: "arrow.clockwise", isLoading: isLoadingBrief) {
                onRefreshBrief()
            }
            PlumeIconButton(systemImage: "xmark", size: 26, iconSize: 11, helpText: lc("catchup_ai.studio.close"), accessibilityLabelText: lc("catchup_ai.studio.close")) {
                dismiss()
            }
        }
        .padding(.horizontal, PlumeMetrics.space4)
        .padding(.vertical, PlumeMetrics.space3)
        .background(palette.surfaceCard)
    }

    private func languageDropdown(
        selection: TranslationTargetLanguage,
        accent: Color,
        onSelect: @escaping (TranslationTargetLanguage) -> Void
    ) -> some View {
        Menu {
            ForEach(TranslationTargetLanguage.allCases) { lang in
                Button { onSelect(lang) } label: {
                    HStack {
                        Text(lang.nativeName)
                        if selection == lang { Image(systemName: "checkmark") }
                    }
                }
            }
        } label: {
            HStack(spacing: 4) {
                Image(systemName: "globe").font(.system(size: 10.5, weight: .semibold)).foregroundStyle(accent)
                Text(selection.nativeName).plumeFont(PlumeTypography.caption).fontWeight(.medium).foregroundStyle(palette.inkPrimary)
                Image(systemName: "chevron.down").font(.system(size: 9, weight: .semibold)).foregroundStyle(palette.inkTertiary)
            }
            .padding(.horizontal, 8)
            .padding(.vertical, 4)
            .background(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm).fill(palette.surfaceSubtle))
            .overlay(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm).strokeBorder(palette.borderSubtle, lineWidth: 1))
        }
        .menuStyle(.borderlessButton)
        .fixedSize(horizontal: true, vertical: false)
    }

    private func aiStatusBanner(_ text: String) -> some View {
        HStack(spacing: 8) {
            Image(systemName: "exclamationmark.triangle.fill").font(.system(size: 11, weight: .semibold)).foregroundStyle(palette.accentWarning)
            Text(text).plumeFont(PlumeTypography.caption).foregroundStyle(palette.inkPrimary).lineLimit(1)
            Spacer()
            if !isAiLive {
                Button(lc("catchup_ai.drawer.open_settings")) {
                    store.selectedSettingsTab = .ai
                    openSettings()
                }
                .buttonStyle(.plain).plumeFont(PlumeTypography.badgeCount).foregroundStyle(palette.accentPrimary)
            }
        }
        .padding(.horizontal, PlumeMetrics.space4)
        .padding(.vertical, 6)
        .background(palette.accentWarningSoft)
    }

    // MARK: - Left Pane: Smart Release Plan

    private var leftReleasePlanPane: some View {
        VStack(spacing: 0) {
            VStack(alignment: .leading, spacing: 6) {
                HStack(spacing: 6) {
                    Text(lc("catchup_ai.studio.plan_header")).plumeFont(PlumeTypography.sectionHeader).foregroundStyle(palette.inkSecondary)
                    Spacer()
                    HStack(spacing: 6) {
                        Button(lc("catchup_ai.studio.select_all")) { checkedIds = Set(classifiedItems.map(\.id)) }
                            .buttonStyle(.plain).font(.system(size: 10.5, weight: .semibold)).foregroundStyle(palette.accentPrimary)
                        Text("·").foregroundStyle(palette.inkTertiary)
                        Button(lc("catchup_ai.studio.select_none")) { checkedIds.removeAll() }
                            .buttonStyle(.plain).font(.system(size: 10.5, weight: .medium)).foregroundStyle(palette.inkSecondary)
                        Text("·").foregroundStyle(palette.inkTertiary)
                        Button(lc("catchup_ai.studio.select_safe")) { checkedIds = Set(items(in: .safeArchive).map(\.id)) }
                            .buttonStyle(.plain).font(.system(size: 10.5, weight: .semibold)).foregroundStyle(palette.accentSuccess)
                    }
                }
                Text(effectiveBrief.headline).plumeFont(PlumeTypography.callout).fontWeight(.semibold).foregroundStyle(palette.inkPrimary).fixedSize(horizontal: false, vertical: true)
                Text(effectiveBrief.executiveSummary).plumeFont(PlumeTypography.caption).foregroundStyle(palette.inkSecondary).lineLimit(2).fixedSize(horizontal: false, vertical: true)
            }
            .padding(.horizontal, PlumeMetrics.space4)
            .padding(.vertical, PlumeMetrics.space3)
            .background(palette.surfaceCard.opacity(0.65))

            Rectangle().fill(palette.borderSubtle).frame(height: 1)

            if classifiedItems.isEmpty {
                PlumeListEmptyState(systemImage: "checkmark.circle", title: lc("catchup_ai.studio.empty_title"), subtitle: lc("catchup_ai.studio.empty_hint"))
            } else {
                ScrollView {
                    VStack(alignment: .leading, spacing: PlumeMetrics.space3) {
                        ForEach(FocusAiTriageBucket.allCases) { bucket in
                            let bucketItems = items(in: bucket)
                            if !bucketItems.isEmpty { bucketSection(bucket: bucket, items: bucketItems) }
                        }
                    }
                    .padding(PlumeMetrics.space3)
                }
            }

            Rectangle().fill(palette.borderSubtle).frame(height: 1)
            leftFooterBar
        }
    }

    private func bucketSection(bucket: FocusAiTriageBucket, items: [FocusCatchUpItem]) -> some View {
        let tint = bucketTint(bucket)
        return VStack(alignment: .leading, spacing: 6) {
            HStack(spacing: 6) {
                Image(systemName: bucket.systemImage).font(.system(size: 10.5, weight: .semibold)).foregroundStyle(tint)
                Text(bucket.localizedTitle(localeCode: localeCode)).plumeFont(PlumeTypography.sectionHeader).foregroundStyle(tint)
                Text("\(items.count)").font(.system(size: 10, weight: .bold).monospacedDigit()).foregroundStyle(tint)
                    .padding(.horizontal, 5).padding(.vertical, 1).background(Capsule().fill(bucketSoftBg(bucket)))
                Spacer()
            }
            ForEach(items) { item in releasePlanRow(item: item, bucket: bucket) }
        }
    }

    private func releasePlanRow(item: FocusCatchUpItem, bucket: FocusAiTriageBucket) -> some View {
        let assessment = effectiveBrief.assessment(for: item.id)
        let action = actionOverrides[item.id] ?? assessment?.recommendedAction ?? .markRead
        let isChecked = checkedIds.contains(item.id)
        let isSelectedForReply = selectedReplyItem?.id == item.id
        let shape = PlumeMetrics.roundedShape(PlumeMetrics.radiusSm)

        return HStack(alignment: .top, spacing: 8) {
            Button {
                if isChecked { checkedIds.remove(item.id) } else { checkedIds.insert(item.id) }
            } label: {
                Image(systemName: isChecked ? "checkmark.square.fill" : "square")
                    .font(.system(size: 13.5, weight: .semibold))
                    .foregroundStyle(isChecked ? palette.accentPrimary : palette.inkTertiary)
            }
            .buttonStyle(.plain).padding(.top, 2)

            VStack(alignment: .leading, spacing: 3) {
                HStack(spacing: 5) {
                    Text(item.record.senderName).plumeFont(PlumeTypography.rowSenderUnread).foregroundStyle(palette.inkPrimary).lineLimit(1)
                    if let score = assessment?.urgencyScore {
                        pillBadge(lcf("catchup_ai.studio.urgency_badge", Int64(score)), fg: bucketTint(bucket), bg: bucketSoftBg(bucket))
                    }
                    if let lang = assessment?.detectedLanguage {
                        Text(lang.uppercased()).font(.system(size: 9, weight: .semibold, design: .monospaced))
                            .foregroundStyle(palette.inkSecondary).padding(.horizontal, 4).padding(.vertical, 1)
                            .background(PlumeMetrics.roundedShape(PlumeMetrics.radiusXs).fill(palette.surfaceSubtle))
                    }
                    Spacer()
                }
                Text(item.record.subject).plumeFont(PlumeTypography.caption).fontWeight(.medium).foregroundStyle(palette.inkPrimary).lineLimit(1)
                if let gloss = assessment?.bilingualSubjectGloss, !gloss.isEmpty {
                    HStack(spacing: 4) {
                        Image(systemName: "globe").font(.system(size: 8.5, weight: .semibold))
                        Text(gloss).font(.system(size: 10.5)).lineLimit(1)
                    }.foregroundStyle(palette.accentAi)
                }
                if let rationale = assessment?.rationale, !rationale.isEmpty {
                    Text(rationale).font(.system(size: 10.5)).foregroundStyle(palette.inkSecondary).lineLimit(2).fixedSize(horizontal: false, vertical: true)
                }
                HStack(spacing: 6) {
                    actionMenu(for: item, current: action)
                    Button(lc("catchup_ai.studio.open_item")) { onOpenMessage(item.id); dismiss() }
                        .buttonStyle(.plain).font(.system(size: 10, weight: .semibold)).foregroundStyle(palette.accentPrimary)
                    Spacer()
                    Button { selectItemForReply(item) } label: {
                        HStack(spacing: 3) {
                            Image(systemName: "arrowshape.turn.up.left").font(.system(size: 9, weight: .semibold))
                            Text(lc("catchup_ai.reply.header")).font(.system(size: 10, weight: .medium))
                        }.foregroundStyle(isSelectedForReply ? palette.accentAi : palette.inkSecondary)
                    }.buttonStyle(.plain)
                }.padding(.top, 2)
            }
        }
        .padding(8)
        .background(shape.fill(isSelectedForReply ? palette.surfaceSelection : palette.surfaceCard))
        .overlay(shape.strokeBorder(isSelectedForReply ? palette.surfaceSelectionBorder : palette.borderSubtle, lineWidth: 1))
    }

    private func actionMenu(for item: FocusCatchUpItem, current: FocusAiRecommendedAction) -> some View {
        Menu {
            ForEach(FocusAiRecommendedAction.allCases) { option in
                Button { actionOverrides[item.id] = option; checkedIds.insert(item.id) } label: {
                    Label(option.localizedTitle(localeCode: localeCode), systemImage: option.systemImage)
                }
            }
        } label: {
            HStack(spacing: 3) {
                Image(systemName: current.systemImage).font(.system(size: 9, weight: .semibold))
                Text(current.localizedTitle(localeCode: localeCode)).font(.system(size: 10, weight: .medium))
                Image(systemName: "chevron.down").font(.system(size: 8, weight: .semibold))
            }
            .foregroundStyle(palette.inkPrimary)
            .padding(.horizontal, 6).padding(.vertical, 2.5)
            .background(PlumeMetrics.roundedShape(PlumeMetrics.radiusXs).fill(palette.surfaceSubtle))
            .overlay(PlumeMetrics.roundedShape(PlumeMetrics.radiusXs).strokeBorder(palette.borderSubtle, lineWidth: 0.8))
        }
        .menuStyle(.borderlessButton).fixedSize(horizontal: true, vertical: false)
    }

    private var leftFooterBar: some View {
        HStack(spacing: PlumeMetrics.space2) {
            Text(lcf("catchup_ai.studio.selected_count", Int64(checkedIds.count)))
                .plumeFont(PlumeTypography.caption).foregroundStyle(palette.inkSecondary)
            if let batchToastText {
                Text(batchToastText).plumeFont(PlumeTypography.caption).foregroundStyle(palette.accentSuccess).lineLimit(1)
            }
            Spacer()
            PlumeSubtlePillButton(
                title: isExecutingBatch ? lc("catchup_ai.studio.executing") : lc("catchup_ai.studio.execute_plan"),
                systemImage: "bolt.circle.fill",
                prominentTint: palette.accentPrimary,
                isLoading: isExecutingBatch,
                isDisabled: checkedIds.isEmpty || isExecutingBatch
            ) {
                Task { await executeCheckedPlan() }
            }
        }
        .padding(.horizontal, PlumeMetrics.space4)
        .padding(.vertical, PlumeMetrics.space3)
        .background(palette.surfaceCard)
    }

    // MARK: - Right Pane: Return-to-Desk Cross-Language Reply Studio

    private var rightReplyStudioPane: some View {
        VStack(spacing: 0) {
            ScrollView {
                VStack(alignment: .leading, spacing: PlumeMetrics.space3) {
                    replyHeaderAndTargetPicker
                    replyControlsGrid
                    replyEditorSection
                    factGuardPill
                    backTranslationCard
                }
                .padding(PlumeMetrics.space4)
            }
            Rectangle().fill(palette.borderSubtle).frame(height: 1)
            rightFooterBar
        }
    }

    private var replyHeaderAndTargetPicker: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack {
                Text(lc("catchup_ai.reply.header")).plumeFont(PlumeTypography.sectionHeader).foregroundStyle(palette.inkSecondary)
                Spacer()
                languageDropdown(selection: replyTargetLanguage, accent: palette.accentAi) { lang in
                    guard replyTargetLanguage != lang else { return }
                    replyTargetLanguage = lang
                    triggerReplyGeneration(forceRefresh: false)
                }
            }
            if !classifiedItems.isEmpty {
                Menu {
                    ForEach(classifiedItems) { item in
                        Button { selectItemForReply(item) } label: { Text("\(item.record.senderName) — \(item.record.subject)") }
                    }
                } label: {
                    HStack(spacing: 6) {
                        Text(lc("catchup_ai.reply.target_message")).font(.system(size: 10.5, weight: .semibold)).foregroundStyle(palette.inkTertiary)
                        Text(selectedReplyItem.map { "\($0.record.senderName) · \($0.record.subject)" } ?? "—")
                            .plumeFont(PlumeTypography.caption).fontWeight(.medium).foregroundStyle(palette.inkPrimary).lineLimit(1)
                        Spacer()
                        Image(systemName: "chevron.down").font(.system(size: 9, weight: .semibold)).foregroundStyle(palette.inkTertiary)
                    }
                    .padding(.horizontal, 9).padding(.vertical, 6)
                    .background(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm).fill(palette.surfaceCard))
                    .overlay(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm).strokeBorder(palette.borderSubtle, lineWidth: 1))
                }.menuStyle(.borderlessButton)
            }
        }
    }

    private var replyControlsGrid: some View {
        VStack(alignment: .leading, spacing: 8) {
            PlumeFlowLayout(horizontalSpacing: 5, verticalSpacing: 5) {
                ForEach(FocusAiReplyIntent.allCases) { intent in
                    let isSelected = replyIntent == intent
                    Button {
                        guard replyIntent != intent else { return }
                        replyIntent = intent
                        triggerReplyGeneration(forceRefresh: false)
                    } label: {
                        HStack(spacing: 4) {
                            Image(systemName: intent.systemImage).font(.system(size: 9.5, weight: .semibold))
                            Text(intent.localizedTitle(localeCode: localeCode)).font(.system(size: 10.5, weight: isSelected ? .semibold : .medium))
                        }
                        .foregroundStyle(isSelected ? palette.accentAi : palette.inkSecondary)
                        .padding(.horizontal, 8).padding(.vertical, 4)
                        .background(Capsule().fill(isSelected ? palette.accentAiSoft : palette.surfaceSubtle))
                        .overlay(Capsule().strokeBorder(isSelected ? palette.accentAi.opacity(0.32) : palette.borderSubtle, lineWidth: 0.9))
                    }
                    .buttonStyle(PlumePressButtonStyle()).focusEffectDisabled()
                }
            }

            HStack(spacing: 6) {
                ForEach(FocusAiReplyTone.allCases) { tone in
                    let isSelected = replyTone == tone
                    Button {
                        guard replyTone != tone else { return }
                        replyTone = tone
                        triggerReplyGeneration(forceRefresh: false)
                    } label: {
                        Text(tone.localizedTitle(localeCode: localeCode))
                            .font(.system(size: 10.5, weight: isSelected ? .semibold : .medium))
                            .foregroundStyle(isSelected ? palette.inkPrimary : palette.inkSecondary)
                            .padding(.horizontal, 8).padding(.vertical, 3.5)
                            .background(PlumeMetrics.roundedShape(PlumeMetrics.radiusXs).fill(isSelected ? palette.surfaceCardElevated : palette.surfaceSubtle))
                            .overlay(PlumeMetrics.roundedShape(PlumeMetrics.radiusXs).strokeBorder(isSelected ? palette.borderStrong : palette.borderSubtle, lineWidth: 0.8))
                    }
                    .buttonStyle(PlumePressButtonStyle()).focusEffectDisabled()
                }
                Spacer()
            }

            HStack(spacing: 6) {
                TextField(lc("catchup_ai.reply.eta_placeholder"), text: $etaText)
                    .textFieldStyle(.plain).plumeFont(PlumeTypography.caption).foregroundStyle(palette.inkPrimary)
                    .padding(.horizontal, 8).padding(.vertical, 5.5)
                    .background(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm).fill(palette.surfaceCard))
                    .overlay(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm).strokeBorder(palette.borderSubtle, lineWidth: 1))
                    .onSubmit { triggerReplyGeneration(forceRefresh: true) }

                PlumeSubtlePillButton(title: lc("catchup_ai.reply.generate"), systemImage: "sparkles", isLoading: isGeneratingReply, isDisabled: selectedReplyItem == nil) {
                    triggerReplyGeneration(forceRefresh: true)
                }
            }
        }
    }

    private var replyEditorSection: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack {
                Text(lcf("catchup_ai.reply.body_label", replyTargetLanguage.nativeName))
                    .plumeFont(PlumeTypography.caption).fontWeight(.semibold).foregroundStyle(palette.inkSecondary)
                Spacer()
                if isGeneratingReply {
                    Text(lc("catchup_ai.reply.generating")).font(.system(size: 10.5)).foregroundStyle(palette.inkTertiary)
                } else if let replyError, !replyError.isEmpty {
                    Text(replyError).font(.system(size: 10)).foregroundStyle(palette.accentWarning).lineLimit(1)
                }
            }

            HStack(spacing: 6) {
                Text(lc("catchup_ai.reply.subject_label")).font(.system(size: 10.5)).foregroundStyle(palette.inkTertiary)
                TextField("", text: $editedSubject).textFieldStyle(.plain).plumeFont(PlumeTypography.callout).fontWeight(.medium).foregroundStyle(palette.inkPrimary)
            }
            .padding(.horizontal, 9).padding(.vertical, 6)
            .background(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm).fill(palette.surfaceCard))
            .overlay(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm).strokeBorder(palette.borderSubtle, lineWidth: 1))

            if isGeneratingReply && (activeReplyStreamId != nil || !streamingReplyPreviewText.isEmpty) {
                streamingReplyPreviewBanner
            }

            TextEditor(text: $editedBody)
                .font(PlumeTypography.body.font).scrollContentBackground(.hidden).foregroundStyle(palette.inkPrimary)
                .padding(8).frame(minHeight: 112, maxHeight: 138)
                .background(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm).fill(palette.surfaceCard))
                .overlay(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm).strokeBorder(palette.borderSubtle, lineWidth: 1))
        }
    }

    private var factGuardPill: some View {
        let fg = liveFactGuard
        let text: String = {
            if !fg.isClean { return lcf("catchup_ai.reply.fact_guard_missing", fg.missingTokens.joined(separator: ", ")) }
            if fg.checkedTokens.isEmpty { return lc("catchup_ai.reply.fact_guard_no_tokens") }
            return lcf("catchup_ai.reply.fact_guard_clean", Int64(fg.preservedTokens.count), Int64(fg.checkedTokens.count))
        }()
        return HStack(spacing: 6) {
            Image(systemName: fg.isClean ? "checkmark.shield.fill" : "exclamationmark.shield.fill").font(.system(size: 10.5, weight: .semibold))
            Text(text).font(.system(size: 10.5, weight: .semibold)).lineLimit(2)
        }
        .foregroundStyle(fg.isClean ? palette.accentSuccess : palette.accentWarning)
        .padding(.horizontal, 9).padding(.vertical, 5).frame(maxWidth: .infinity, alignment: .leading)
        .background(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm).fill(fg.isClean ? palette.accentSuccessSoft : palette.accentWarningSoft))
    }

    @ViewBuilder
    private var backTranslationCard: some View {
        if let draft = replyDraft, let backBody = draft.backTranslationBody, !backBody.isEmpty {
            PlumeGlassCard(
                cornerRadius: PlumeMetrics.radiusMd,
                padding: EdgeInsets(top: 8, leading: 10, bottom: 8, trailing: 10),
                elevation: .flat,
                accentBarColor: palette.accentAi,
                borderColor: palette.borderSubtle
            ) {
                DisclosureGroup(isExpanded: $isBackTranslationExpanded) {
                    VStack(alignment: .leading, spacing: 4) {
                        if let backSubj = draft.backTranslationSubject, !backSubj.isEmpty {
                            Text(backSubj).font(.system(size: 11, weight: .semibold)).foregroundStyle(palette.inkPrimary)
                        }
                        Text(backBody).plumeFont(PlumeTypography.caption).foregroundStyle(palette.inkSecondary).fixedSize(horizontal: false, vertical: true)
                    }.padding(.top, 4)
                } label: {
                    HStack(spacing: 5) {
                        Image(systemName: "checkmark.bubble.fill").font(.system(size: 10, weight: .semibold)).foregroundStyle(palette.accentAi)
                        Text(lc("catchup_ai.reply.back_translation")).plumeFont(PlumeTypography.badgeCount).foregroundStyle(palette.inkPrimary)
                    }
                }
            }
        }
    }

    private var rightFooterBar: some View {
        HStack(spacing: PlumeMetrics.space2) {
            if let replyToastText {
                Text(replyToastText).plumeFont(PlumeTypography.caption).foregroundStyle(palette.accentSuccess)
            }
            Spacer()
            PlumeSubtlePillButton(
                title: lc("catchup_ai.reply.copy"),
                systemImage: "doc.on.doc",
                isDisabled: editedBody.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
            ) { copyReplyDraft() }
            PlumeSubtlePillButton(
                title: lc("catchup_ai.reply.open_compose"),
                systemImage: "paperplane.fill",
                prominentTint: palette.accentAi,
                isDisabled: editedBody.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty || selectedReplyItem == nil
            ) { Task { await openReplyInCompose() } }
        }
        .padding(.horizontal, PlumeMetrics.space4)
        .padding(.vertical, PlumeMetrics.space3)
        .background(palette.surfaceCard)
    }

    // MARK: - Helpers & Actions

    private func items(in bucket: FocusAiTriageBucket) -> [FocusCatchUpItem] {
        classifiedItems.filter { (effectiveBrief.assessment(for: $0.id)?.bucket ?? .replyLater) == bucket }
    }

    private func bucketTint(_ bucket: FocusAiTriageBucket) -> Color {
        switch bucket {
        case .interruptNow: palette.accentDanger
        case .replyLater: palette.accentWarning
        case .safeArchive: palette.accentSuccess
        }
    }

    private func bucketSoftBg(_ bucket: FocusAiTriageBucket) -> Color {
        switch bucket {
        case .interruptNow: palette.accentDangerSoft
        case .replyLater: palette.accentWarningSoft
        case .safeArchive: palette.accentSuccessSoft
        }
    }

    private func pillBadge(_ text: String, fg: Color, bg: Color) -> some View {
        Text(text).font(.system(size: 9.5, weight: .semibold)).foregroundStyle(fg)
            .padding(.horizontal, 5).padding(.vertical, 1.5).background(Capsule().fill(bg)).lineLimit(1)
    }

    private func syncDefaultsFromBrief() {
        let defaults = items(in: .safeArchive).map(\.id) + items(in: .replyLater).map(\.id)
        checkedIds = defaults.isEmpty ? Set(classifiedItems.map(\.id)) : Set(defaults)
        if let top = highestPriorityItem { selectItemForReply(top) }
    }

    private func syncSelectionAfterBriefUpdate() {
        let validIds = Set(classifiedItems.map(\.id))
        checkedIds = checkedIds.intersection(validIds)
        if checkedIds.isEmpty { checkedIds = Set(items(in: .safeArchive).map(\.id)) }
    }

    private func selectItemForReply(_ item: FocusCatchUpItem) {
        selectedReplyItemId = item.id
        replyTargetLanguage = FocusCatchUpAiEngine.detectReplyTargetLanguage(for: item)
        if etaText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty,
           let hint = effectiveBrief.assessment(for: item.id)?.suggestedEtaHint {
            etaText = hint
        }
        triggerReplyGeneration(forceRefresh: false)
    }

    private func executeCheckedPlan() async {
        guard !checkedIds.isEmpty, !isExecutingBatch else { return }
        isExecutingBatch = true
        defer { isExecutingBatch = false }
        var actionsById: [String: FocusAiRecommendedAction] = [:]
        for item in classifiedItems where checkedIds.contains(item.id) {
            actionsById[item.id] = actionOverrides[item.id] ?? effectiveBrief.assessment(for: item.id)?.recommendedAction ?? .markRead
        }
        let count = await onExecuteBatchPlan(actionsById)
        checkedIds.subtract(actionsById.keys)
        if count > 0 { batchToastText = lcf("catchup_ai.studio.executed_toast", Int64(count)) }
    }

    private func copyReplyDraft() {
        let trimmed = editedBody.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return }
        NSPasteboard.general.clearContents()
        NSPasteboard.general.setString(trimmed, forType: .string)
        replyToastText = lc("catchup_ai.reply.copied")
    }

    @MainActor
    private func openReplyInCompose() async {
        guard let item = selectedReplyItem else { return }
        let recipientEmail = FocusCatchUpAiEngine.resolveRecipientEmail(for: item)
        if let detail = try? await store.client.readMessage(id: item.id, allowRemote: false) {
            store.prepareReply(detail: detail, replyAll: false)
            let sig = store.signatureForAccount(id: detail.summary.accountId, context: .reply)
            store.composeState.subject = editedSubject
            store.composeState.body = ComposeSignatureHelper.applyInitialSignature(body: editedBody, signature: sig)
            store.composeState.suggestedTranslateLanguage = replyTargetLanguage
        } else {
            store.prepareNewCompose()
            let accountId = item.matchedSummary?.accountId ?? store.preferredAccountId
            let sig = store.signatureForAccount(id: accountId, context: .reply)
            store.composeState.accountId = accountId
            store.composeState.to = recipientEmail
            store.composeState.subject = editedSubject
            store.composeState.body = ComposeSignatureHelper.applyInitialSignature(body: editedBody, signature: sig)
            store.composeState.inReplyTo = item.matchedSummary?.messageIdHeader
            store.composeState.suggestedTranslateLanguage = replyTargetLanguage
        }
        store.lastComposeError = nil
        openWindow(id: "compose")
        dismiss()
    }
}
