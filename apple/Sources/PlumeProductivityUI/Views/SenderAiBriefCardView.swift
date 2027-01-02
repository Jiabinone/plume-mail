import AppKit
import PlumeAppCore
import PlumeModels
import PlumeProductivityKit
import SwiftUI

/// Compact Atelier AI relationship brief & commitment tracker card rendered inside `SenderDossierPopover`.
struct SenderAiBriefCardView: View {
    @Bindable var store: AppStore
    let senderAddr: String
    let displayName: String
    let isVip: Bool
    let senderMessages: [MessageSummary]
    let anchorMessageId: String?
    let privateNote: String
    let onDismissPopover: () -> Void
    let onStrategyAdopted: () -> Void

    @Environment(\.plumePalette) private var palette
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.openSettings) private var openSettings

    @State private var brief: SenderAiRelationshipBrief? = nil
    @State private var isGenerating: Bool = false
    @State private var isExpanded: Bool = true
    @State private var selectedOutputLang: SenderAiBriefOutputLanguage = .auto
    @State private var errorMessage: String? = nil
    @State private var adoptedFeedback: Bool = false
    @State private var copiedFeedback: Bool = false

    private var localeCode: String { store.effectiveLocaleCode }
    private var isDemoActive: Bool { store.isDemoMode || store.launchDemoMode }
    private var isAiLive: Bool { store.settings.ai.enabled }
    private var canRunAi: Bool { isAiLive || isDemoActive }

    private var normalizedAddr: String {
        SenderRelationshipEngine.normalizeEmail(senderAddr)
    }

    private var effectiveOutputLangCode: String {
        selectedOutputLang.resolvedCode(appLocaleCode: localeCode)
    }

    private var taskKey: String {
        "\(normalizedAddr):\(effectiveOutputLangCode)"
    }

    private var statusBadge: (title: String, tint: Color, softBg: Color) {
        if let brief {
            if brief.isDemoFallback {
                return (l("brief.card.badge.demo"), palette.accentPrimary, palette.accentPrimarySoft)
            }
            if brief.fromCache {
                return (l("brief.card.badge.cached"), palette.accentSuccess, palette.accentSuccessSoft)
            }
            return (l("brief.card.badge.live"), palette.accentAi, palette.accentAiSoft)
        }
        if isAiLive {
            return (l("brief.card.badge.live"), palette.accentAi, palette.accentAiSoft)
        }
        return (l("brief.card.badge.demo"), palette.accentPrimary, palette.accentPrimarySoft)
    }

    var body: some View {
        let shape = PlumeMetrics.roundedShape(PlumeMetrics.radiusSm + 2)
        VStack(alignment: .leading, spacing: 8) {
            headerRow

            if isExpanded {
                if !canRunAi {
                    aiDisabledBanner
                } else if isGenerating {
                    loadingRow
                } else if let brief {
                    briefBody(brief)
                } else {
                    emptyPromptState
                }

                if let errorMessage {
                    errorBanner(errorMessage)
                }
            }
        }
        .padding(10)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(shape.fill(palette.surfaceSubtle))
        .overlay(
            shape.strokeBorder(
                brief != nil ? palette.accentAi.opacity(palette.isDark ? 0.28 : 0.20) : palette.borderSubtle,
                lineWidth: 1
            )
        )
        .task(id: taskKey) {
            await loadCachedBrief()
        }
    }

    // MARK: - Header

    private var headerRow: some View {
        HStack(spacing: 6) {
            Button {
                PlumeMotion.perform(PlumeMotion.snappy, reduceMotion: reduceMotion) {
                    isExpanded.toggle()
                }
            } label: {
                HStack(spacing: 5) {
                    Image(systemName: "sparkles")
                        .font(.system(size: 11, weight: .semibold))
                        .foregroundStyle(palette.accentAi)
                    Text(l("brief.card.title"))
                        .plumeFont(PlumeTypography.caption)
                        .fontWeight(.semibold)
                        .foregroundStyle(palette.inkPrimary)
                        .lineLimit(1)
                    Image(systemName: isExpanded ? "chevron.down" : "chevron.right")
                        .font(.system(size: 9, weight: .semibold))
                        .foregroundStyle(palette.inkTertiary)
                }
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .focusEffectDisabled()

            if brief != nil || canRunAi {
                let badge = statusBadge
                Text(badge.title)
                    .font(.system(size: 9.5, weight: .semibold))
                    .foregroundStyle(badge.tint)
                    .padding(.horizontal, 6)
                    .padding(.vertical, 1.5)
                    .background(Capsule().fill(badge.softBg))
                    .fixedSize()
            }

            Spacer(minLength: 4)

            outputLanguageMenu
        }
    }

    private var outputLanguageMenu: some View {
        Menu {
            ForEach(SenderAiBriefOutputLanguage.allCases) { option in
                Button {
                    selectedOutputLang = option
                } label: {
                    if selectedOutputLang == option {
                        Label(option.localizedTitle(localeCode: localeCode), systemImage: "checkmark")
                    } else {
                        Text(option.localizedTitle(localeCode: localeCode))
                    }
                }
            }
        } label: {
            HStack(spacing: 3) {
                Image(systemName: "globe")
                    .font(.system(size: 9.5, weight: .medium))
                Text(selectedOutputLang.localizedTitle(localeCode: localeCode))
                    .font(.system(size: 10, weight: .medium))
                    .lineLimit(1)
            }
            .foregroundStyle(palette.inkSecondary)
            .padding(.horizontal, 6)
            .padding(.vertical, 2.5)
            .background(PlumeMetrics.roundedShape(PlumeMetrics.radiusXs + 1).fill(palette.surfaceCard))
            .overlay(
                PlumeMetrics.roundedShape(PlumeMetrics.radiusXs + 1)
                    .strokeBorder(palette.borderSubtle, lineWidth: 0.75)
            )
            .fixedSize()
        }
        .menuStyle(.borderlessButton)
        .focusEffectDisabled()
    }

    // MARK: - States

    private var aiDisabledBanner: some View {
        HStack(alignment: .center, spacing: 8) {
            Text(l("brief.card.ai_disabled"))
                .plumeFont(PlumeTypography.timestamp)
                .foregroundStyle(palette.inkSecondary)
                .fixedSize(horizontal: false, vertical: true)
                .frame(maxWidth: .infinity, alignment: .leading)

            Button {
                onDismissPopover()
                store.selectedSettingsTab = .ai
                openSettings()
            } label: {
                Text(l("brief.card.open_ai_settings"))
                    .plumeFont(PlumeTypography.timestamp)
                    .fontWeight(.semibold)
                    .foregroundStyle(palette.accentPrimary)
                    .padding(.horizontal, 8)
                    .padding(.vertical, 4)
                    .background(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm).fill(palette.accentPrimarySoft))
            }
            .buttonStyle(PlumePressButtonStyle(pressedScale: 0.96))
            .focusEffectDisabled()
            .fixedSize()
        }
    }

    private var loadingRow: some View {
        HStack(spacing: 8) {
            ProgressView()
                .controlSize(.small)
                .scaleEffect(0.8)
            Text(l("brief.card.generating"))
                .plumeFont(PlumeTypography.caption)
                .foregroundStyle(palette.inkSecondary)
        }
        .padding(.vertical, 6)
    }

    private var emptyPromptState: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(l("brief.card.subtitle"))
                .plumeFont(PlumeTypography.timestamp)
                .foregroundStyle(palette.inkSecondary)
                .fixedSize(horizontal: false, vertical: true)

            HStack(spacing: 8) {
                Button {
                    Task { await generateBrief(forceRefresh: false) }
                } label: {
                    HStack(spacing: 5) {
                        Image(systemName: "sparkles")
                            .font(.system(size: 10.5, weight: .semibold))
                        Text(l("brief.card.generate"))
                            .plumeFont(PlumeTypography.caption)
                            .fontWeight(.semibold)
                    }
                    .foregroundStyle(palette.inkOnAccent)
                    .padding(.horizontal, 10)
                    .padding(.vertical, 5.5)
                    .background(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm).fill(palette.accentAi))
                }
                .buttonStyle(PlumePressButtonStyle(pressedScale: 0.97))
                .focusEffectDisabled()
                .fixedSize()

                Text(
                    senderMessages.isEmpty
                        ? l("brief.card.history_empty")
                        : lf("brief.card.history_count", senderMessages.count)
                )
                .plumeFont(PlumeTypography.timestamp)
                .foregroundStyle(palette.inkTertiary)
                .lineLimit(1)
                .truncationMode(.tail)
            }
        }
    }

    private func errorBanner(_ message: String) -> some View {
        HStack(spacing: 6) {
            Image(systemName: "exclamationmark.triangle.fill")
                .font(.system(size: 10.5, weight: .semibold))
                .foregroundStyle(palette.accentDanger)
            Text(message)
                .plumeFont(PlumeTypography.timestamp)
                .foregroundStyle(palette.accentDanger)
                .lineLimit(2)
                .frame(maxWidth: .infinity, alignment: .leading)
            Button(l("brief.action.retry")) {
                Task { await generateBrief(forceRefresh: true) }
            }
            .plumeFont(PlumeTypography.timestamp)
            .fontWeight(.semibold)
            .foregroundStyle(palette.accentPrimary)
            .buttonStyle(.plain)
            .fixedSize()
        }
        .padding(.horizontal, 8)
        .padding(.vertical, 5)
        .background(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm).fill(palette.accentDangerSoft))
    }

    // MARK: - Brief Content

    private func briefBody(_ brief: SenderAiRelationshipBrief) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            PlumeFlowLayout(horizontalSpacing: 5, verticalSpacing: 4) {
                metaPill(
                    icon: "person.badge.shield.checkmark",
                    text: brief.relationshipRole,
                    fg: palette.accentAi,
                    bg: palette.accentAiSoft
                )
                metaPill(
                    icon: "character.bubble",
                    text: lf(
                        "brief.meta.detected_lang",
                        TranslationTargetLanguage.from(code: brief.detectedLanguage).nativeName
                    ),
                    fg: palette.inkSecondary,
                    bg: palette.surfaceCard
                )
                let countText = brief.latencyMs > 0
                    ? "\(lf("brief.card.messages_analyzed", brief.analyzedMessageCount)) · \(lf("brief.card.latency_ms", brief.latencyMs))"
                    : lf("brief.card.messages_analyzed", brief.analyzedMessageCount)
                metaPill(
                    icon: "tray.2",
                    text: countText,
                    fg: palette.inkTertiary,
                    bg: palette.surfaceCard
                )
            }

            Text(brief.executiveSummary)
                .plumeFont(PlumeTypography.caption)
                .foregroundStyle(palette.inkPrimary)
                .fixedSize(horizontal: false, vertical: true)
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(8)
                .background(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm).fill(palette.surfaceCard))
                .overlay(
                    PlumeMetrics.roundedShape(PlumeMetrics.radiusSm)
                        .strokeBorder(palette.borderSubtle, lineWidth: 0.75)
                )

            if !brief.activeTopics.isEmpty {
                VStack(alignment: .leading, spacing: 4) {
                    sectionLabel(l("brief.section.topics"))
                    PlumeFlowLayout(horizontalSpacing: 5, verticalSpacing: 5) {
                        ForEach(brief.activeTopics, id: \.self) { topic in
                            Text(topic)
                                .plumeFont(PlumeTypography.timestamp)
                                .fontWeight(.medium)
                                .foregroundStyle(palette.inkPrimary)
                                .padding(.horizontal, 7)
                                .padding(.vertical, 3)
                                .background(
                                    PlumeMetrics.roundedShape(PlumeMetrics.radiusSm)
                                        .fill(palette.surfaceCard)
                                )
                                .overlay(
                                    PlumeMetrics.roundedShape(PlumeMetrics.radiusSm)
                                        .strokeBorder(palette.borderSubtle, lineWidth: 0.75)
                                )
                        }
                    }
                }
            }

            if !brief.openCommitments.isEmpty {
                VStack(alignment: .leading, spacing: 4) {
                    sectionLabel(l("brief.section.commitments"))
                    VStack(alignment: .leading, spacing: 5) {
                        ForEach(brief.openCommitments) { item in
                            commitmentRow(item)
                        }
                    }
                }
            }

            VStack(alignment: .leading, spacing: 4) {
                sectionLabel(l("brief.section.etiquette"))
                VStack(alignment: .leading, spacing: 3) {
                    Text(brief.communicationStyle)
                        .plumeFont(PlumeTypography.timestamp)
                        .foregroundStyle(palette.inkSecondary)
                        .fixedSize(horizontal: false, vertical: true)
                    HStack(alignment: .top, spacing: 5) {
                        Image(systemName: "globe.asia.australia.fill")
                            .font(.system(size: 10, weight: .semibold))
                            .foregroundStyle(palette.accentAi)
                            .padding(.top, 2)
                        Text(brief.culturalEtiquetteTip)
                            .plumeFont(PlumeTypography.timestamp)
                            .fontWeight(.medium)
                            .foregroundStyle(palette.inkPrimary)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                }
                .padding(7.5)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm).fill(palette.accentAiSoft.opacity(0.65)))
            }

            VStack(alignment: .leading, spacing: 3) {
                sectionLabel(l("brief.section.next_step"))
                HStack(alignment: .top, spacing: 5) {
                    Image(systemName: "arrow.turn.down.right")
                        .font(.system(size: 10, weight: .semibold))
                        .foregroundStyle(palette.accentPrimary)
                        .padding(.top, 2)
                    Text(brief.recommendedNextStep)
                        .plumeFont(PlumeTypography.timestamp)
                        .foregroundStyle(palette.inkPrimary)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }

            actionBar(brief)
        }
    }

    private func commitmentRow(_ item: SenderCommitmentItem) -> some View {
        let isThem = item.owner == .them
        let ownerTitle = l(isThem ? "brief.commitment.them" : "brief.commitment.me")
        let tint = isThem ? palette.accentWarning : palette.accentPrimary
        let softBg = isThem ? palette.accentWarningSoft : palette.accentPrimarySoft

        return HStack(alignment: .top, spacing: 6) {
            Text(ownerTitle)
                .font(.system(size: 9.5, weight: .semibold))
                .foregroundStyle(tint)
                .padding(.horizontal, 5.5)
                .padding(.vertical, 2)
                .background(Capsule().fill(softBg))
                .fixedSize()
                .padding(.top, 1)

            VStack(alignment: .leading, spacing: 1.5) {
                Text(item.text)
                    .plumeFont(PlumeTypography.timestamp)
                    .foregroundStyle(palette.inkPrimary)
                    .fixedSize(horizontal: false, vertical: true)
                if let due = item.dueHint, !due.isEmpty {
                    Text(due)
                        .font(.system(size: 10, weight: .medium))
                        .foregroundStyle(palette.inkTertiary)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .padding(.horizontal, 7)
        .padding(.vertical, 5)
        .background(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm).fill(palette.surfaceCard))
        .overlay(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm).strokeBorder(palette.borderSubtle, lineWidth: 0.75))
    }

    private func actionBar(_ brief: SenderAiRelationshipBrief) -> some View {
        PlumeFlowLayout(horizontalSpacing: 6, verticalSpacing: 6) {
            actionButton(
                icon: adoptedFeedback ? "checkmark" : "wand.and.stars",
                title: l(adoptedFeedback ? "brief.action.adopted" : "brief.action.adopt"),
                fg: adoptedFeedback ? palette.accentSuccess : palette.inkOnAccent,
                bg: adoptedFeedback ? palette.accentSuccessSoft : palette.accentAi,
                border: adoptedFeedback ? palette.accentSuccess.opacity(0.32) : .clear
            ) {
                SenderLanguageProfileStore.shared.adoptBriefStrategy(for: senderAddr, brief: brief)
                onStrategyAdopted()
                store.showActionToast(l("brief.toast.adopted"))
                adoptedFeedback = true
                Task { @MainActor in
                    try? await Task.sleep(for: .seconds(1.8))
                    adoptedFeedback = false
                }
            }

            actionButton(
                icon: "arrowshape.turn.up.left.fill",
                title: l("brief.action.reply"),
                fg: palette.inkPrimary,
                bg: palette.surfaceCard,
                border: palette.borderSubtle
            ) {
                Task { await replyWithStrategy(brief) }
            }

            actionButton(
                icon: copiedFeedback ? "checkmark" : "doc.on.doc",
                title: l(copiedFeedback ? "brief.action.copied" : "brief.action.copy"),
                fg: copiedFeedback ? palette.accentSuccess : palette.inkSecondary,
                bg: copiedFeedback ? palette.accentSuccessSoft : palette.surfaceCard,
                border: copiedFeedback ? palette.accentSuccess.opacity(0.32) : palette.borderSubtle
            ) {
                let md = SenderAiRelationshipEngine.exportMarkdownBrief(
                    brief,
                    displayName: displayName,
                    localeCode: localeCode
                )
                NSPasteboard.general.clearContents()
                NSPasteboard.general.setString(md, forType: .string)
                store.showActionToast(l("brief.toast.copied"))
                copiedFeedback = true
                Task { @MainActor in
                    try? await Task.sleep(for: .seconds(1.5))
                    copiedFeedback = false
                }
            }

            actionButton(
                icon: "arrow.clockwise",
                title: l("brief.card.refresh"),
                fg: palette.inkSecondary,
                bg: palette.surfaceCard,
                border: palette.borderSubtle
            ) {
                Task { await generateBrief(forceRefresh: true) }
            }
        }
    }

    private func actionButton(
        icon: String,
        title: String,
        fg: Color,
        bg: Color,
        border: Color,
        action: @escaping () -> Void
    ) -> some View {
        let shape = PlumeMetrics.roundedShape(PlumeMetrics.radiusSm)
        return Button(action: action) {
            HStack(spacing: 4) {
                Image(systemName: icon)
                    .font(.system(size: 10, weight: .semibold))
                Text(title)
                    .plumeFont(PlumeTypography.timestamp)
                    .fontWeight(.semibold)
                    .lineLimit(1)
            }
            .foregroundStyle(fg)
            .padding(.horizontal, 8)
            .padding(.vertical, 4.5)
            .background(shape.fill(bg))
            .overlay(shape.strokeBorder(border, lineWidth: 0.75))
            .contentShape(shape)
        }
        .buttonStyle(PlumePressButtonStyle(pressedScale: 0.96))
        .focusEffectDisabled()
        .fixedSize()
    }

    private func metaPill(icon: String, text: String, fg: Color, bg: Color) -> some View {
        HStack(spacing: 3.5) {
            Image(systemName: icon)
                .font(.system(size: 9, weight: .semibold))
            Text(text)
                .font(.system(size: 10, weight: .medium))
                .lineLimit(1)
        }
        .foregroundStyle(fg)
        .padding(.horizontal, 6.5)
        .padding(.vertical, 2.5)
        .background(Capsule().fill(bg))
        .fixedSize()
    }

    private func sectionLabel(_ text: String) -> some View {
        Text(text)
            .font(.system(size: 10, weight: .semibold))
            .foregroundStyle(palette.inkTertiary)
    }

    // MARK: - Actions

    private func loadCachedBrief() async {
        brief = nil
        errorMessage = nil
        let key = SenderAiRelationshipEngine.cacheKey(
            senderAddr: senderAddr,
            outputLanguage: effectiveOutputLangCode
        )
        if let json = try? await store.client.getTranslationCache(key: key),
           let cached = SenderAiRelationshipEngine.decodeCache(json) {
            brief = cached
        }
    }

    private func generateBrief(forceRefresh: Bool) async {
        errorMessage = nil
        let outLang = effectiveOutputLangCode
        let key = SenderAiRelationshipEngine.cacheKey(senderAddr: senderAddr, outputLanguage: outLang)

        if !forceRefresh,
           let json = try? await store.client.getTranslationCache(key: key),
           let cached = SenderAiRelationshipEngine.decodeCache(json) {
            brief = cached
            return
        }

        isGenerating = true
        defer { isGenerating = false }

        if isAiLive {
            guard let anchorId = anchorMessageId ?? senderMessages.first?.id else {
                errorMessage = l("brief.error.no_anchor")
                return
            }
            let startedAt = Date()
            do {
                let prompt = SenderAiRelationshipEngine.buildRelationshipPrompt(
                    senderAddr: senderAddr,
                    displayName: displayName,
                    isVip: isVip,
                    messages: senderMessages,
                    selectedDetail: store.selectedDetail,
                    outputLanguage: outLang,
                    privateNote: privateNote
                )
                let result = try await store.client.aiDraftReply(
                    messageId: anchorId,
                    instruction: prompt,
                    outputLanguage: outLang
                )
                let elapsedMs = max(1, Int(Date().timeIntervalSince(startedAt) * 1000.0))
                let parsed = SenderAiRelationshipEngine.parseRelationshipBrief(
                    result.body,
                    senderAddr: senderAddr,
                    analyzedMessageCount: max(senderMessages.count, 1),
                    outputLanguage: outLang,
                    latencyMs: elapsedMs
                )
                brief = parsed
                if let encoded = SenderAiRelationshipEngine.encodeCache(parsed) {
                    try? await store.client.setTranslationCache(key: key, contentJson: encoded)
                }
            } catch {
                errorMessage = lf("brief.error.generic", error.localizedDescription)
            }
        } else if isDemoActive {
            let demo = SenderAiRelationshipEngine.demoBrief(
                senderAddr: senderAddr,
                displayName: displayName,
                isVip: isVip,
                messages: senderMessages,
                outputLanguage: outLang
            )
            brief = demo
            if let encoded = SenderAiRelationshipEngine.encodeCache(demo) {
                try? await store.client.setTranslationCache(key: key, contentJson: encoded)
            }
        }
    }

    private func replyWithStrategy(_ brief: SenderAiRelationshipBrief) async {
        guard let targetId = anchorMessageId ?? senderMessages.first?.id else {
            errorMessage = l("brief.toast.reply_unavailable")
            return
        }
        let detail: MessageDetail?
        if let selected = store.selectedDetail, selected.summary.id == targetId {
            detail = selected
        } else {
            detail = try? await store.client.readMessage(id: targetId, allowRemote: false)
        }
        guard let detail else {
            errorMessage = l("brief.toast.reply_unavailable")
            return
        }

        let senderProfile = SenderLanguageProfileStore.shared.profile(for: senderAddr)
        let instruction = SenderAiRelationshipEngine.buildReplyInstruction(
            brief: brief,
            profile: senderProfile,
            displayName: displayName,
            localeCode: localeCode
        )
        let targetLang = senderProfile.resolvedReplyLanguage
            ?? TranslationTargetLanguage.from(code: brief.suggestedReplyLanguage)

        onDismissPopover()
        if isAiLive || isDemoActive {
            await store.startAiDraftReplyStream(detail: detail, instruction: instruction)
        } else {
            store.prepareReply(detail: detail, replyAll: false)
            store.onRestoreComposeWindow?()
        }
        store.composeState.suggestedTranslateLanguage = targetLang
        store.showActionToast(l("brief.toast.reply_ready"))
    }

    private func l(_ key: String) -> String {
        SenderAiProfileL10n.string(key, localeCode: localeCode)
    }

    private func lf(_ key: String, _ args: CVarArg...) -> String {
        String(format: l(key), locale: Locale(identifier: SenderAiProfileL10n.resolvedLocaleCode(from: localeCode)), arguments: args)
    }
}
