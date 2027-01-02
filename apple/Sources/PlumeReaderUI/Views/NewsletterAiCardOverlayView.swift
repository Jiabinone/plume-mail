import AppKit
import PlumeAppCore
import PlumeClient
import PlumeModels
import PlumeReaderKit
import SwiftUI

/// In-card Atelier overlay combining:
/// 1. Single-issue AI Brief card (bilingual headline, TL;DR, numbered takeaways, topic tags, time saved, Markdown export)
/// 2. Paragraph-level Bilingual Deep Read section (`Bilingual | Translation | Original` switcher, glossary count, aligned paragraphs)
struct NewsletterAiCardOverlayView: View {
    let item: SubscriptionFeedItem
    @Bindable var store: AppStore
    @Bindable var controller: SubscriptionFeedController

    @Binding var showBrief: Bool
    @Binding var showBilingual: Bool
    @Binding var targetLanguage: TranslationTargetLanguage
    @Binding var displayMode: NewsletterBilingualDisplayMode

    @Environment(\.plumePalette) private var palette
    @Environment(\.openSettings) private var openSettings
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    @State private var isLoadingBrief: Bool = false
    @State private var isLoadingBilingual: Bool = false
    @State private var briefError: String? = nil
    @State private var bilingualError: String? = nil
    @State private var briefNeedsAiConfig: Bool = false
    @State private var bilingualNeedsAiConfig: Bool = false
    @State private var briefGeneration: Int = 0
    @State private var bilingualGeneration: Int = 0
    @State private var copiedBrief: Bool = false
    @State private var copyResetTask: Task<Void, Never>? = nil

    private var brief: NewsletterAiBrief? {
        controller.aiBrief(for: item.id, targetLanguage: targetLanguage)
    }

    private var bilingualIssue: NewsletterBilingualIssue? {
        controller.aiBilingual(for: item.id, targetLanguage: targetLanguage)
    }

    private var localeCode: String { store.effectiveLocaleCode }
    private var isAiEnabled: Bool { store.settings.ai.enabled }
    private var isDemoActive: Bool {
        store.isDemoMode || store.launchDemoMode || CommandLine.arguments.contains("--demo")
    }

    private func s(_ key: String) -> String { NewsletterAiL10n.string(key, localeCode: localeCode) }
    private func sf(_ key: String, _ args: CVarArg...) -> String { String(format: s(key), arguments: args) }

    var body: some View {
        VStack(alignment: .leading, spacing: PlumeMetrics.space3) {
            if showBrief {
                briefCardSection
                    .transition(PlumeMotion.scaleRevealTransition(anchor: .top, reduceMotion: reduceMotion))
            }
            if showBilingual {
                bilingualReaderSection
                    .transition(PlumeMotion.scaleRevealTransition(anchor: .top, reduceMotion: reduceMotion))
            }
        }
        .task(id: "\(item.id)|brief:\(showBrief)|lang:\(targetLanguage.rawValue)") {
            guard showBrief else { return }
            await loadBrief(forceRefresh: false)
        }
        .task(id: "\(item.id)|bilingual:\(showBilingual)|lang:\(targetLanguage.rawValue)") {
            guard showBilingual else { return }
            await loadBilingual(forceRefresh: false)
        }
        .onDisappear {
            copyResetTask?.cancel()
            copyResetTask = nil
        }
    }

    // MARK: - Single-Issue AI Brief Card

    private var briefCardSection: some View {
        let shape = PlumeMetrics.roundedShape(PlumeMetrics.radiusMd)
        return VStack(alignment: .leading, spacing: PlumeMetrics.space3) {
            briefHeaderBar
            if isLoadingBrief {
                loadingRow(s("nl_ai.loading.brief"))
            } else if briefNeedsAiConfig {
                aiSetupBanner
            } else if let briefError {
                errorBanner(briefError) { Task { await loadBrief(forceRefresh: true) } }
            } else if let brief {
                briefContentView(brief)
            }
        }
        .padding(PlumeMetrics.space3 + 2)
        .background(shape.fill(palette.accentAiSoft.opacity(palette.isDark ? 0.34 : 0.42)))
        .overlay(shape.strokeBorder(palette.accentAi.opacity(palette.isDark ? 0.34 : 0.22), lineWidth: 1))
    }

    private var briefHeaderBar: some View {
        ViewThatFits(in: .horizontal) {
            HStack(spacing: PlumeMetrics.space2) {
                briefHeaderTitleAndBadges
                Spacer(minLength: PlumeMetrics.space2)
                targetLanguageMenu
                if brief != nil { copyBriefButton }
                regenerateIconButton(disabled: isLoadingBrief) { Task { await loadBrief(forceRefresh: true) } }
                collapseIconButton { PlumeMotion.perform(PlumeMotion.snappy, reduceMotion: reduceMotion) { showBrief = false } }
            }
            VStack(alignment: .leading, spacing: PlumeMetrics.space2) {
                HStack(spacing: PlumeMetrics.space2) {
                    briefHeaderTitleAndBadges
                    Spacer(minLength: 0)
                    collapseIconButton { PlumeMotion.perform(PlumeMotion.snappy, reduceMotion: reduceMotion) { showBrief = false } }
                }
                HStack(spacing: PlumeMetrics.space2) {
                    targetLanguageMenu
                    if brief != nil { copyBriefButton }
                    regenerateIconButton(disabled: isLoadingBrief) { Task { await loadBrief(forceRefresh: true) } }
                }
            }
        }
    }

    private var briefHeaderTitleAndBadges: some View {
        HStack(spacing: 6) {
            Image(systemName: "sparkles").font(.system(size: 11.5, weight: .semibold)).foregroundStyle(palette.accentAi)
            Text(s("nl_ai.brief.title")).plumeFont(PlumeTypography.callout).fontWeight(.semibold).foregroundStyle(palette.inkPrimary)
            if let brief {
                statusBadge(fromCache: brief.fromCache, isDemo: brief.isDemoFallback, latencyMs: brief.latencyMs)
                pillTag(
                    icon: "clock.badge.checkmark",
                    text: sf("nl_ai.brief.saved_minutes", Int64(brief.readingMinutesSaved)),
                    fg: palette.accentSuccess,
                    bg: palette.accentSuccessSoft
                )
            }
        }
    }

    private var copyBriefButton: some View {
        let shape = PlumeMetrics.roundedShape(PlumeMetrics.radiusSm)
        return Button {
            guard let brief else { return }
            let md = NewsletterAiEngine.exportBriefMarkdown(
                brief, originalSubject: item.subject, senderName: item.senderName, localeCode: localeCode
            )
            store.copyWithToast(value: md, label: s("nl_ai.toast.copied_brief"))
            copiedBrief = true
            copyResetTask?.cancel()
            copyResetTask = Task {
                try? await Task.sleep(for: .seconds(1.5))
                guard !Task.isCancelled else { return }
                copiedBrief = false
            }
        } label: {
            HStack(spacing: 4) {
                Image(systemName: copiedBrief ? "checkmark" : "doc.on.doc").font(.system(size: 10, weight: .semibold))
                Text(s(copiedBrief ? "nl_ai.action.copied" : "nl_ai.action.copy_markdown"))
                    .plumeFont(PlumeTypography.timestamp).fontWeight(.medium)
            }
            .foregroundStyle(copiedBrief ? palette.accentSuccess : palette.inkPrimary)
            .padding(.horizontal, 8).padding(.vertical, 4)
            .background(shape.fill(palette.surfaceCardElevated))
            .overlay(shape.strokeBorder(palette.borderSubtle, lineWidth: 1))
        }
        .buttonStyle(PlumePressButtonStyle()).focusEffectDisabled().fixedSize()
    }

    private func briefContentView(_ brief: NewsletterAiBrief) -> some View {
        VStack(alignment: .leading, spacing: PlumeMetrics.space2 + 2) {
            if !brief.translatedHeadline.isEmpty,
               brief.translatedHeadline.caseInsensitiveCompare(item.subject) != .orderedSame {
                Text(brief.translatedHeadline)
                    .font(.system(size: 14.5, weight: .semibold))
                    .foregroundStyle(palette.inkPrimary)
                    .fixedSize(horizontal: false, vertical: true)
                    .textSelection(.enabled)
            }

            HStack(alignment: .top, spacing: PlumeMetrics.space2) {
                RoundedRectangle(cornerRadius: 1.5, style: .continuous).fill(palette.accentAi).frame(width: 3)
                VStack(alignment: .leading, spacing: 3) {
                    Text(s("nl_ai.brief.tldr_label")).plumeFont(PlumeTypography.timestamp).fontWeight(.semibold).foregroundStyle(palette.accentAi)
                    Text(brief.tldr)
                        .font(.system(size: 13, weight: .regular)).lineSpacing(4)
                        .foregroundStyle(palette.inkPrimary).fixedSize(horizontal: false, vertical: true).textSelection(.enabled)
                }
            }
            .padding(PlumeMetrics.space2 + 2)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm + 2).fill(palette.surfaceCardElevated.opacity(0.85)))

            if !brief.keyTakeaways.isEmpty {
                VStack(alignment: .leading, spacing: 6) {
                    Text(s("nl_ai.brief.takeaways_label"))
                        .plumeFont(PlumeTypography.timestamp).fontWeight(.semibold).foregroundStyle(palette.inkSecondary)

                    ForEach(Array(brief.keyTakeaways.enumerated()), id: \.offset) { idx, point in
                        HStack(alignment: .top, spacing: 8) {
                            Text("\(idx + 1)")
                                .font(.system(size: 10, weight: .bold).monospacedDigit())
                                .foregroundStyle(palette.accentAi)
                                .frame(width: 18, height: 18)
                                .background(Circle().fill(palette.accentAiSoft))
                            Text(point)
                                .font(.system(size: 12.5, weight: .regular)).lineSpacing(3.5)
                                .foregroundStyle(palette.inkPrimary.opacity(0.92))
                                .fixedSize(horizontal: false, vertical: true).textSelection(.enabled)
                        }
                    }
                }
            }

            if !brief.topicTags.isEmpty {
                HStack(spacing: 6) {
                    ForEach(brief.topicTags, id: \.self) { tag in
                        Text("#\(tag)")
                            .plumeFont(PlumeTypography.timestamp).fontWeight(.medium).foregroundStyle(palette.inkSecondary)
                            .padding(.horizontal, 8).padding(.vertical, 3)
                            .background(Capsule().fill(palette.surfaceCardElevated))
                            .overlay(Capsule().strokeBorder(palette.borderSubtle, lineWidth: 0.75))
                    }
                }
                .padding(.top, 2)
            }
        }
    }

    // MARK: - Paragraph-Level Bilingual Deep Read Section

    private var bilingualReaderSection: some View {
        let shape = PlumeMetrics.roundedShape(PlumeMetrics.radiusMd)
        return VStack(alignment: .leading, spacing: PlumeMetrics.space3) {
            bilingualHeaderBar
            if isLoadingBilingual {
                loadingRow(s("nl_ai.loading.bilingual"))
            } else if bilingualNeedsAiConfig {
                aiSetupBanner
            } else if let bilingualError {
                errorBanner(bilingualError) { Task { await loadBilingual(forceRefresh: true) } }
            } else if let issue = bilingualIssue {
                bilingualContentView(issue)
            }
        }
        .padding(PlumeMetrics.space3 + 2)
        .background(shape.fill(palette.surfaceSubtle.opacity(palette.isDark ? 0.65 : 0.80)))
        .overlay(shape.strokeBorder(palette.accentPrimary.opacity(palette.isDark ? 0.32 : 0.20), lineWidth: 1))
    }

    private var bilingualHeaderBar: some View {
        ViewThatFits(in: .horizontal) {
            HStack(spacing: PlumeMetrics.space2) {
                bilingualTitleAndBadges
                Spacer(minLength: PlumeMetrics.space2)
                displayModeSegmentedPicker
                targetLanguageMenu
                regenerateIconButton(disabled: isLoadingBilingual) { Task { await loadBilingual(forceRefresh: true) } }
                collapseIconButton { PlumeMotion.perform(PlumeMotion.snappy, reduceMotion: reduceMotion) { showBilingual = false } }
            }
            VStack(alignment: .leading, spacing: PlumeMetrics.space2) {
                HStack(spacing: PlumeMetrics.space2) {
                    bilingualTitleAndBadges
                    Spacer(minLength: 0)
                    collapseIconButton { PlumeMotion.perform(PlumeMotion.snappy, reduceMotion: reduceMotion) { showBilingual = false } }
                }
                HStack(spacing: PlumeMetrics.space2) {
                    displayModeSegmentedPicker
                    Spacer(minLength: 0)
                    targetLanguageMenu
                    regenerateIconButton(disabled: isLoadingBilingual) { Task { await loadBilingual(forceRefresh: true) } }
                }
            }
        }
    }

    private var bilingualTitleAndBadges: some View {
        HStack(spacing: 6) {
            Image(systemName: "character.book.closed.fill").font(.system(size: 11.5, weight: .semibold)).foregroundStyle(palette.accentPrimary)
            Text(s("nl_ai.bilingual.title")).plumeFont(PlumeTypography.callout).fontWeight(.semibold).foregroundStyle(palette.inkPrimary)
            if let issue = bilingualIssue {
                statusBadge(fromCache: issue.fromCache, isDemo: issue.isDemoFallback, latencyMs: issue.latencyMs)
                if issue.glossaryAppliedCount > 0 {
                    pillTag(
                        icon: "text.book.closed",
                        text: sf("nl_ai.bilingual.glossary_badge", Int64(issue.glossaryAppliedCount)),
                        fg: palette.accentAi,
                        bg: palette.accentAiSoft
                    )
                }
            }
        }
    }

    private var displayModeSegmentedPicker: some View {
        let outerShape = PlumeMetrics.roundedShape(PlumeMetrics.radiusSm + 2)
        let innerShape = PlumeMetrics.roundedShape(PlumeMetrics.radiusSm)
        return HStack(spacing: 2) {
            ForEach(NewsletterBilingualDisplayMode.allCases) { mode in
                let isSelected = displayMode == mode
                Button {
                    PlumeMotion.perform(PlumeMotion.snappy, reduceMotion: reduceMotion) { displayMode = mode }
                } label: {
                    Text(mode.localizedTitle(localeCode: localeCode))
                        .plumeFont(PlumeTypography.timestamp).fontWeight(isSelected ? .semibold : .medium)
                        .foregroundStyle(isSelected ? palette.accentPrimary : palette.inkSecondary)
                        .padding(.horizontal, 8).padding(.vertical, 4)
                        .background(innerShape.fill(isSelected ? palette.surfaceCardElevated : .clear))
                        .contentShape(innerShape)
                }
                .buttonStyle(PlumePressButtonStyle(pressedScale: 0.97)).focusEffectDisabled().fixedSize()
            }
        }
        .padding(2)
        .background(outerShape.fill(palette.surfaceCard))
        .overlay(outerShape.strokeBorder(palette.borderSubtle, lineWidth: 1))
    }

    @ViewBuilder
    private func bilingualContentView(_ issue: NewsletterBilingualIssue) -> some View {
        if issue.paragraphs.isEmpty {
            Text(s("nl_ai.bilingual.empty")).plumeFont(PlumeTypography.callout).foregroundStyle(palette.inkSecondary).padding(.vertical, 4)
        } else {
            VStack(alignment: .leading, spacing: PlumeMetrics.space3) {
                if displayMode != .originalOnly,
                   !issue.translatedSubject.isEmpty,
                   issue.translatedSubject.caseInsensitiveCompare(item.subject) != .orderedSame {
                    Text(issue.translatedSubject)
                        .font(.system(size: 14.5, weight: .semibold)).foregroundStyle(palette.accentPrimary)
                        .fixedSize(horizontal: false, vertical: true).textSelection(.enabled)
                }
                ForEach(issue.paragraphs) { bilingualParagraphRow($0) }
                if issue.isTruncated {
                    HStack(spacing: 6) {
                        Image(systemName: "info.circle").font(.system(size: 11, weight: .medium))
                        Text(sf("nl_ai.bilingual.truncated_note", Int64(NewsletterAiEngine.defaultMaxParagraphs)))
                            .plumeFont(PlumeTypography.timestamp)
                    }
                    .foregroundStyle(palette.inkTertiary).padding(.top, 2)
                }
            }
        }
    }

    @ViewBuilder
    private func bilingualParagraphRow(_ paragraph: NewsletterBilingualParagraph) -> some View {
        switch displayMode {
        case .bilingual:
            VStack(alignment: .leading, spacing: 6) {
                paragraphText(paragraph.original, color: palette.inkPrimary)
                HStack(alignment: .top, spacing: 8) {
                    RoundedRectangle(cornerRadius: 1.5, style: .continuous)
                        .fill(palette.accentPrimary.opacity(0.65)).frame(width: 2.5)
                    paragraphText(paragraph.translated, color: palette.inkSecondary)
                }
                .padding(.vertical, 5).padding(.horizontal, 8)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm).fill(palette.accentPrimarySoft.opacity(palette.isDark ? 0.35 : 0.48)))
            }
        case .translationOnly:
            paragraphText(paragraph.translated, color: palette.inkPrimary)
        case .originalOnly:
            paragraphText(paragraph.original, color: palette.inkPrimary)
        }
    }

    private func paragraphText(_ text: String, color: Color) -> some View {
        Text(text)
            .font(.system(size: 13.5, weight: .regular)).lineSpacing(4.5)
            .foregroundStyle(color).fixedSize(horizontal: false, vertical: true).textSelection(.enabled)
    }

    // MARK: - Shared Controls & Status Views

    private var targetLanguageMenu: some View {
        let shape = PlumeMetrics.roundedShape(PlumeMetrics.radiusSm)
        return Menu {
            ForEach(TranslationTargetLanguage.allCases) { lang in
                Button { targetLanguage = lang } label: {
                    if targetLanguage == lang { Label(lang.nativeName, systemImage: "checkmark") }
                    else { Text(lang.nativeName) }
                }
            }
        } label: {
            HStack(spacing: 4) {
                Image(systemName: "globe").font(.system(size: 10, weight: .semibold))
                Text(targetLanguage.nativeName).plumeFont(PlumeTypography.timestamp).fontWeight(.medium)
                Image(systemName: "chevron.down").font(.system(size: 8, weight: .semibold))
            }
            .foregroundStyle(palette.inkSecondary)
            .padding(.horizontal, 8).padding(.vertical, 4)
            .background(shape.fill(palette.surfaceCardElevated))
            .overlay(shape.strokeBorder(palette.borderSubtle, lineWidth: 1))
        }
        .menuStyle(.borderlessButton).menuIndicator(.hidden).focusEffectDisabled().fixedSize()
    }

    private func statusBadge(fromCache: Bool, isDemo: Bool, latencyMs: Int) -> some View {
        HStack(spacing: 4) {
            if fromCache {
                pillTag(icon: "bolt.fill", text: s("nl_ai.badge.cached"), fg: palette.accentSuccess, bg: palette.accentSuccessSoft)
            } else if isDemo {
                pillTag(icon: "sparkles", text: s("nl_ai.badge.demo"), fg: palette.accentOtp, bg: palette.accentOtpSoft)
            } else {
                pillTag(icon: "cpu", text: s("nl_ai.badge.live"), fg: palette.accentAi, bg: palette.accentAiSoft)
            }
            if latencyMs > 0 && !fromCache {
                Text(sf("nl_ai.badge.latency_ms", Int64(latencyMs)))
                    .plumeFont(PlumeTypography.timestamp).monospacedDigit().foregroundStyle(palette.inkTertiary)
            }
        }
    }

    private func pillTag(icon: String, text: String, fg: Color, bg: Color) -> some View {
        HStack(spacing: 3.5) {
            Image(systemName: icon).font(.system(size: 9.5, weight: .semibold))
            Text(text).plumeFont(PlumeTypography.timestamp).fontWeight(.semibold)
        }
        .foregroundStyle(fg).padding(.horizontal, 7).padding(.vertical, 2.5)
        .background(Capsule().fill(bg)).fixedSize()
    }

    private func regenerateIconButton(disabled: Bool, action: @escaping () -> Void) -> some View {
        PlumeIconButton(
            systemImage: "arrow.clockwise", isDisabled: disabled, size: 24, iconSize: 10.5,
            helpText: s("nl_ai.action.regenerate"), accessibilityLabelText: s("nl_ai.action.regenerate"), action: action
        )
    }

    private func collapseIconButton(action: @escaping () -> Void) -> some View {
        PlumeIconButton(
            systemImage: "xmark", size: 24, iconSize: 10,
            helpText: s("nl_ai.action.collapse"), accessibilityLabelText: s("nl_ai.action.collapse"), action: action
        )
    }

    private func loadingRow(_ text: String) -> some View {
        HStack(spacing: 8) {
            ProgressView().controlSize(.small)
            Text(text).plumeFont(PlumeTypography.callout).foregroundStyle(palette.inkSecondary)
        }
        .padding(.vertical, 6)
    }

    private var aiSetupBanner: some View {
        HStack(alignment: .center, spacing: PlumeMetrics.space3) {
            VStack(alignment: .leading, spacing: 2) {
                Text(s("nl_ai.setup.title")).plumeFont(PlumeTypography.callout).fontWeight(.semibold).foregroundStyle(palette.inkPrimary)
                Text(s("nl_ai.setup.subtitle")).plumeFont(PlumeTypography.timestamp).foregroundStyle(palette.inkSecondary)
            }
            Spacer(minLength: PlumeMetrics.space2)
            Button {
                store.selectedSettingsTab = .ai
                openSettings()
            } label: {
                Text(s("nl_ai.action.open_ai_settings"))
                    .plumeFont(PlumeTypography.caption).fontWeight(.semibold).foregroundStyle(palette.inkOnAccent)
                    .padding(.horizontal, 10).padding(.vertical, 5)
                    .background(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm).fill(palette.accentPrimary))
            }
            .buttonStyle(PlumePressButtonStyle()).focusEffectDisabled().fixedSize()
        }
        .padding(PlumeMetrics.space2 + 2)
        .background(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm + 2).fill(palette.surfaceCardElevated))
    }

    private func errorBanner(_ message: String, retryAction: @escaping () -> Void) -> some View {
        HStack(spacing: PlumeMetrics.space2) {
            Image(systemName: "exclamationmark.triangle.fill").font(.system(size: 12, weight: .semibold)).foregroundStyle(palette.accentWarning)
            Text(sf("nl_ai.error.generic", message)).plumeFont(PlumeTypography.caption).foregroundStyle(palette.inkSecondary)
                .fixedSize(horizontal: false, vertical: true)
            Spacer(minLength: PlumeMetrics.space2)
            Button(s("nl_ai.action.retry"), action: retryAction)
                .plumeFont(PlumeTypography.caption).fontWeight(.semibold).buttonStyle(.bordered).controlSize(.small)
        }
        .padding(PlumeMetrics.space2 + 2)
        .background(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm + 2).fill(palette.accentWarningSoft))
    }

    // MARK: - Full-Body Hydration, SQLite Cache & Real AI / Demo Execution

    private func ensureFullBody() async -> String {
        if let existing = controller.expandedBodyById[item.id],
           !existing.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            return existing
        }
        do {
            let detail = try await store.client.readMessage(id: item.id, allowRemote: false)
            if let richHtml = SubscriptionFeedEngine.resolvedRichHtml(sanitizedHtml: detail.sanitizedHtml, rawHtml: detail.htmlBody) {
                controller.expandedHtmlById[item.id] = richHtml
            }
            let resolved = NewsletterAiEngine.cleanedPlainBody(from: detail, fallback: item.excerpt)
            controller.expandedBodyById[item.id] = resolved
            return resolved
        } catch {
            return item.excerpt
        }
    }

    private func loadBrief(forceRefresh: Bool) async {
        briefGeneration &+= 1
        let gen = briefGeneration
        let target = targetLanguage
        briefError = nil
        briefNeedsAiConfig = false
        if !forceRefresh,
           let current = controller.aiBrief(for: item.id, targetLanguage: target),
           !(current.isDemoFallback && isAiEnabled) {
            return
        }

        isLoadingBrief = true
        defer { if gen == briefGeneration { isLoadingBrief = false } }

        let cacheKey = NewsletterAiEngine.briefCacheKey(messageId: item.id, targetLang: target.rawValue)
        if !forceRefresh,
           let cachedJson = try? await store.client.getTranslationCache(key: cacheKey),
           let decoded = NewsletterAiEngine.decodeBriefCache(cachedJson),
           !(decoded.isDemoFallback && isAiEnabled) {
            guard !Task.isCancelled, gen == briefGeneration else { return }
            controller.setAiBrief(decoded.withFromCache(true), for: item.id, targetLanguage: target)
            return
        }

        let fullBody = await ensureFullBody()
        guard !Task.isCancelled, gen == briefGeneration else { return }

        if isAiEnabled {
            let started = Date()
            let glossary = NewsletterAiEngine.activeGlossaryEntries(
                matchingText: "\(item.subject)\n\(fullBody)", isDemo: isDemoActive, localeCode: localeCode
            )
            let instruction = NewsletterAiEngine.buildBriefInstruction(
                subject: item.subject, senderName: item.senderName, body: fullBody, targetLanguage: target, glossaryEntries: glossary
            )
            do {
                let res = try await store.client.aiDraftReply(
                    messageId: item.id, instruction: instruction, outputLanguage: target.aiLanguageCode
                )
                guard !Task.isCancelled, gen == briefGeneration else { return }
                let latency = max(1, Int(Date().timeIntervalSince(started) * 1000))
                let parsed = NewsletterAiEngine.parseBriefResponse(
                    res.body, messageId: item.id, originalSubject: item.subject, fallbackSourceText: fullBody,
                    targetLanguage: target, readingMinutes: item.estimatedReadingMinutes, latencyMs: latency
                )
                controller.setAiBrief(parsed, for: item.id, targetLanguage: target)
                if let encoded = NewsletterAiEngine.encodeBriefCache(parsed) {
                    let client = store.client
                    Task { try? await client.setTranslationCache(key: cacheKey, contentJson: encoded) }
                }
            } catch {
                guard !Task.isCancelled, gen == briefGeneration else { return }
                briefError = error.localizedDescription
            }
            return
        }

        if isDemoActive {
            if !reduceMotion { try? await Task.sleep(for: .milliseconds(140)) }
            guard !Task.isCancelled, gen == briefGeneration else { return }
            let demo = NewsletterAiEngine.demoBrief(for: item, fullBody: fullBody, targetLanguage: target)
            controller.setAiBrief(demo, for: item.id, targetLanguage: target)
            return
        }
        briefNeedsAiConfig = true
    }

    private func loadBilingual(forceRefresh: Bool) async {
        bilingualGeneration &+= 1
        let gen = bilingualGeneration
        let target = targetLanguage
        bilingualError = nil
        bilingualNeedsAiConfig = false
        if !forceRefresh,
           let current = controller.aiBilingual(for: item.id, targetLanguage: target),
           !(current.isDemoFallback && isAiEnabled) {
            return
        }

        isLoadingBilingual = true
        defer { if gen == bilingualGeneration { isLoadingBilingual = false } }

        let cacheKey = NewsletterAiEngine.bilingualCacheKey(messageId: item.id, targetLang: target.rawValue)
        if !forceRefresh,
           let cachedJson = try? await store.client.getTranslationCache(key: cacheKey),
           let decoded = NewsletterAiEngine.decodeBilingualCache(cachedJson),
           !(decoded.isDemoFallback && isAiEnabled) {
            guard !Task.isCancelled, gen == bilingualGeneration else { return }
            controller.setAiBilingual(decoded.withFromCache(true), for: item.id, targetLanguage: target)
            return
        }

        let fullBody = await ensureFullBody()
        guard !Task.isCancelled, gen == bilingualGeneration else { return }

        let glossary = NewsletterAiEngine.activeGlossaryEntries(
            matchingText: "\(item.subject)\n\(fullBody)", isDemo: isDemoActive, localeCode: localeCode
        )

        if isAiEnabled {
            let split = NewsletterAiEngine.splitBodyParagraphsWithStatus(fullBody)
            let paragraphs = split.paragraphs
            if paragraphs.isEmpty {
                let emptyIssue = NewsletterBilingualIssue(
                    messageId: item.id, targetLanguage: target.rawValue, translatedSubject: item.subject,
                    paragraphs: [], glossaryAppliedCount: glossary.count, isTruncated: false,
                    generatedAtTs: Int64(Date().timeIntervalSince1970), latencyMs: 0, isDemoFallback: false, fromCache: false
                )
                controller.setAiBilingual(emptyIssue, for: item.id, targetLanguage: target)
                return
            }
            let started = Date()
            let encodedPayload = NewsletterAiEngine.encodeSegmentsForTranslation(paragraphs, glossaryEntries: glossary)
            do {
                let res = try await store.client.aiTranslateText(
                    subject: item.subject, body: encodedPayload, targetLanguage: target.aiLanguageCode
                )
                guard !Task.isCancelled, gen == bilingualGeneration else { return }
                let latency = max(1, Int(Date().timeIntervalSince(started) * 1000))
                let decodedParagraphs = NewsletterAiEngine.decodeTranslatedSegments(
                    res.translatedBody, originalParagraphs: paragraphs
                )
                let trimmedSubject = res.translatedSubject.trimmingCharacters(in: .whitespacesAndNewlines)
                let result = NewsletterBilingualIssue(
                    messageId: item.id, targetLanguage: target.rawValue,
                    translatedSubject: trimmedSubject.isEmpty ? item.subject : trimmedSubject,
                    paragraphs: decodedParagraphs, glossaryAppliedCount: glossary.count, isTruncated: split.isTruncated,
                    generatedAtTs: Int64(Date().timeIntervalSince1970), latencyMs: latency, isDemoFallback: false, fromCache: false
                )
                controller.setAiBilingual(result, for: item.id, targetLanguage: target)
                if let encoded = NewsletterAiEngine.encodeBilingualCache(result) {
                    let client = store.client
                    Task { try? await client.setTranslationCache(key: cacheKey, contentJson: encoded) }
                }
            } catch {
                guard !Task.isCancelled, gen == bilingualGeneration else { return }
                bilingualError = error.localizedDescription
            }
            return
        }

        if isDemoActive {
            if !reduceMotion { try? await Task.sleep(for: .milliseconds(160)) }
            guard !Task.isCancelled, gen == bilingualGeneration else { return }
            let demo = NewsletterAiEngine.demoBilingualIssue(
                for: item, fullBody: fullBody, targetLanguage: target, glossaryEntries: glossary
            )
            controller.setAiBilingual(demo, for: item.id, targetLanguage: target)
            return
        }
        bilingualNeedsAiConfig = true
    }
}
