import AppKit
import PlumeAppCore
import PlumeClient
import PlumeModels
import PlumeReaderKit
import SwiftUI

/// Native `780 × 580` Atelier Sheet compiling up to 6 visible/unread newsletters into
/// a themed bilingual magazine briefing with quick jump-to-reader and mark-read actions.
struct NewsletterCrossIssueDigestSheetView: View {
    @Bindable var store: AppStore
    @Bindable var controller: SubscriptionFeedController

    @Environment(\.dismiss) private var dismiss
    @Environment(\.openSettings) private var openSettings
    @Environment(\.plumePalette) private var palette
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.accessibilityReduceTransparency) private var reduceTransparency

    @State private var targetLanguage: TranslationTargetLanguage
    @State private var digest: NewsletterCrossIssueDigest? = nil
    @State private var digestFromCache: Bool = false
    @State private var isLoading: Bool = false
    @State private var errorMessage: String? = nil
    @State private var needsAiConfig: Bool = false
    @State private var compileGeneration: Int = 0
    @State private var didCopyMarkdown: Bool = false
    @State private var copyResetTask: Task<Void, Never>? = nil

    init(store: AppStore, controller: SubscriptionFeedController) {
        self.store = store
        self.controller = controller
        let initialTarget: TranslationTargetLanguage = {
            let pref = store.settings.ai.targetLanguage.trimmingCharacters(in: .whitespacesAndNewlines)
            if !pref.isEmpty {
                return TranslationTargetLanguage.from(code: pref)
            }
            return store.effectiveLocaleCode.lowercased().hasPrefix("zh") ? .zhHans : .en
        }()
        _targetLanguage = State(initialValue: initialTarget)
    }

    private var localeCode: String { store.effectiveLocaleCode }
    private var isAiEnabled: Bool { store.settings.ai.enabled }
    private var isDemoActive: Bool {
        store.isDemoMode || store.launchDemoMode || CommandLine.arguments.contains("--demo")
    }

    private func s(_ key: String) -> String {
        NewsletterAiL10n.string(key, localeCode: localeCode)
    }

    private func sf(_ key: String, _ args: CVarArg...) -> String {
        String(format: s(key), arguments: args)
    }

    var body: some View {
        VStack(spacing: 0) {
            mastheadBar
            Rectangle().fill(palette.borderSubtle).frame(height: 1)
            mainContentArea
                .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
        .frame(width: 780, height: 580)
        .background(palette.canvasDetail)
        .task(id: targetLanguage.rawValue) {
            await compileDigest()
        }
        .onDisappear {
            copyResetTask?.cancel()
            copyResetTask = nil
        }
    }

    // MARK: - Masthead

    private var mastheadBar: some View {
        HStack(spacing: PlumeMetrics.space3) {
            ZStack {
                PlumeMetrics.roundedShape(PlumeMetrics.radiusSm + 2).fill(palette.accentAiSoft)
                PlumeMetrics.roundedShape(PlumeMetrics.radiusSm + 2)
                    .strokeBorder(palette.accentAi.opacity(palette.isDark ? 0.36 : 0.24), lineWidth: 1)
                Image(systemName: "sparkles.rectangle.stack.fill")
                    .font(.system(size: 14, weight: .semibold))
                    .foregroundStyle(palette.accentAi)
            }
            .frame(width: 34, height: 34)

            VStack(alignment: .leading, spacing: 2) {
                HStack(spacing: PlumeMetrics.space2) {
                    Text(s("nl_ai.digest.sheet.title"))
                        .plumeFont(PlumeTypography.windowTitle)
                        .foregroundStyle(palette.inkPrimary)
                        .lineLimit(1)
                    if let digest {
                        statusBadge(isDemo: digest.isDemoFallback, fromCache: digestFromCache, latencyMs: digest.latencyMs)
                    }
                }
                HStack(spacing: 6) {
                    Text(s("nl_ai.digest.sheet.subtitle"))
                        .plumeFont(PlumeTypography.timestamp)
                        .foregroundStyle(palette.inkSecondary)
                        .lineLimit(1)
                    if let digest {
                        Text("·").plumeFont(PlumeTypography.timestamp).foregroundStyle(palette.inkTertiary)
                        statCapsule(sf("nl_ai.digest.stats.issues", Int64(digest.analyzedIssueCount)), fg: palette.accentPrimary, bg: palette.accentPrimarySoft)
                        statCapsule(sf("nl_ai.digest.stats.themes", Int64(digest.themes.count)), fg: palette.inkSecondary, bg: palette.surfaceSubtle)
                    }
                }
            }

            Spacer(minLength: PlumeMetrics.space2)

            targetLanguageMenu

            Button {
                Task { await compileDigest(forceRefresh: true) }
            } label: {
                HStack(spacing: 4.5) {
                    if isLoading {
                        ProgressView().controlSize(.small).scaleEffect(0.7).frame(width: 11, height: 11)
                    } else {
                        Image(systemName: "arrow.clockwise").font(.system(size: 10.5, weight: .semibold))
                    }
                    Text(s("nl_ai.action.recompile"))
                        .plumeFont(PlumeTypography.caption)
                        .fontWeight(.medium)
                }
                .foregroundStyle(palette.inkPrimary)
                .padding(.horizontal, 10)
                .padding(.vertical, 5.5)
                .background(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm + 1).fill(palette.surfaceCardElevated))
                .overlay(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm + 1).strokeBorder(palette.borderSubtle, lineWidth: 1))
            }
            .buttonStyle(PlumePressButtonStyle())
            .focusEffectDisabled()
            .disabled(isLoading || controller.items.isEmpty)

            if let digest {
                Button {
                    let md = NewsletterAiEngine.exportDigestMarkdown(digest, localeCode: localeCode)
                    store.copyWithToast(value: md, label: s("nl_ai.toast.copied_digest"))
                    didCopyMarkdown = true
                    copyResetTask?.cancel()
                    copyResetTask = Task {
                        try? await Task.sleep(for: .seconds(1.5))
                        guard !Task.isCancelled else { return }
                        didCopyMarkdown = false
                    }
                } label: {
                    HStack(spacing: 4.5) {
                        Image(systemName: didCopyMarkdown ? "checkmark" : "doc.on.doc")
                            .font(.system(size: 10.5, weight: .semibold))
                        Text(s(didCopyMarkdown ? "nl_ai.action.copied" : "nl_ai.action.copy_markdown"))
                            .plumeFont(PlumeTypography.caption)
                            .fontWeight(.semibold)
                    }
                    .foregroundStyle(palette.inkOnAccent)
                    .padding(.horizontal, 10)
                    .padding(.vertical, 5.5)
                    .background(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm + 1).fill(didCopyMarkdown ? palette.accentSuccess : palette.accentAi))
                }
                .buttonStyle(PlumePressButtonStyle())
                .focusEffectDisabled()
            }

            Button {
                dismiss()
            } label: {
                Text(s("nl_ai.action.close"))
                    .plumeFont(PlumeTypography.caption)
                    .fontWeight(.medium)
                    .foregroundStyle(palette.inkPrimary)
                    .padding(.horizontal, 10)
                    .padding(.vertical, 5.5)
                    .background(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm + 1).fill(palette.surfaceCard))
                    .overlay(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm + 1).strokeBorder(palette.borderSubtle, lineWidth: 1))
            }
            .buttonStyle(PlumePressButtonStyle())
            .focusEffectDisabled()
            .keyboardShortcut(.escape, modifiers: [])
        }
        .padding(.horizontal, PlumeMetrics.space4)
        .padding(.vertical, PlumeMetrics.space3)
        .background(reduceTransparency ? palette.canvasDetail : palette.canvasDetail.opacity(0.96))
    }

    private var targetLanguageMenu: some View {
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
            HStack(spacing: 4) {
                Image(systemName: "globe").font(.system(size: 10.5, weight: .semibold))
                Text(targetLanguage.nativeName)
                    .plumeFont(PlumeTypography.caption)
                    .fontWeight(.medium)
                Image(systemName: "chevron.down").font(.system(size: 8, weight: .semibold))
            }
            .foregroundStyle(palette.inkPrimary)
            .padding(.horizontal, 9)
            .padding(.vertical, 5.5)
            .background(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm + 1).fill(palette.surfaceCardElevated))
            .overlay(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm + 1).strokeBorder(palette.borderSubtle, lineWidth: 1))
        }
        .menuStyle(.borderlessButton)
        .menuIndicator(.hidden)
        .focusEffectDisabled()
        .fixedSize()
    }

    // MARK: - Main Content

    @ViewBuilder
    private var mainContentArea: some View {
        if controller.items.isEmpty {
            emptyIssuesView
        } else if isLoading && digest == nil {
            VStack(spacing: PlumeMetrics.space3) {
                ProgressView().controlSize(.regular)
                Text(s("nl_ai.loading.digest"))
                    .plumeFont(PlumeTypography.callout)
                    .foregroundStyle(palette.inkSecondary)
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        } else if needsAiConfig {
            aiSetupView
        } else if let errorMessage {
            errorStateView(errorMessage)
        } else if let digest {
            ScrollView {
                VStack(alignment: .leading, spacing: PlumeMetrics.space4) {
                    if !digest.headline.isEmpty {
                        HStack(alignment: .center, spacing: PlumeMetrics.space2) {
                            Text(digest.headline)
                                .font(.system(size: 18, weight: .bold))
                                .tracking(-0.2)
                                .foregroundStyle(palette.inkPrimary)
                                .textSelection(.enabled)
                            Spacer(minLength: 0)
                            if digest.glossaryAppliedCount > 0 {
                                statCapsule(
                                    sf("nl_ai.bilingual.glossary_badge", Int64(digest.glossaryAppliedCount)),
                                    fg: palette.accentAi,
                                    bg: palette.accentAiSoft
                                )
                            }
                        }
                    }

                    ForEach(digest.themes) { theme in
                        themeCard(theme)
                    }
                }
                .padding(PlumeMetrics.space5)
            }
        }
    }

    private func themeCard(_ theme: NewsletterCrossIssueTheme) -> some View {
        PlumeGlassCard(
            cornerRadius: PlumeMetrics.radiusLg,
            padding: EdgeInsets(
                top: PlumeMetrics.space4,
                leading: PlumeMetrics.space4 + 2,
                bottom: PlumeMetrics.space4,
                trailing: PlumeMetrics.space4 + 2
            ),
            elevation: .card,
            accentBarColor: palette.accentAi
        ) {
            VStack(alignment: .leading, spacing: PlumeMetrics.space3) {
                VStack(alignment: .leading, spacing: 4) {
                    Text(theme.themeTitle)
                        .plumeFont(PlumeTypography.cardTitle)
                        .foregroundStyle(palette.inkPrimary)
                        .textSelection(.enabled)
                    if !theme.summary.isEmpty {
                        Text(theme.summary)
                            .font(.system(size: 13, weight: .regular))
                            .lineSpacing(4)
                            .foregroundStyle(palette.inkSecondary)
                            .fixedSize(horizontal: false, vertical: true)
                            .textSelection(.enabled)
                    }
                }

                if !theme.mustReadItems.isEmpty {
                    Rectangle().fill(palette.borderSubtle).frame(height: 1)

                    Text(s("nl_ai.digest.must_read"))
                        .plumeFont(PlumeTypography.timestamp)
                        .fontWeight(.semibold)
                        .foregroundStyle(palette.accentAi)

                    VStack(spacing: PlumeMetrics.space2) {
                        ForEach(theme.mustReadItems) { highlight in
                            highlightRow(highlight)
                        }
                    }
                }
            }
        }
    }

    private func highlightRow(_ highlight: NewsletterDigestHighlight) -> some View {
        let matchedItem = controller.items.first(where: { $0.id == highlight.messageId })
        let isRead = matchedItem?.isRead ?? false

        return HStack(alignment: .top, spacing: PlumeMetrics.space3) {
            VStack(alignment: .leading, spacing: 3) {
                HStack(spacing: 6) {
                    Text(highlight.senderName)
                        .plumeFont(PlumeTypography.timestamp)
                        .fontWeight(.semibold)
                        .foregroundStyle(palette.accentPrimary)
                    if !isRead {
                        Circle().fill(palette.accentPrimary).frame(width: 5.5, height: 5.5)
                    }
                }
                Text(highlight.translatedTitle)
                    .font(.system(size: 13.5, weight: .semibold))
                    .foregroundStyle(palette.inkPrimary)
                    .fixedSize(horizontal: false, vertical: true)
                    .textSelection(.enabled)
                if !highlight.whyItMatters.isEmpty {
                    Text(highlight.whyItMatters)
                        .font(.system(size: 12.5, weight: .regular))
                        .lineSpacing(3.5)
                        .foregroundStyle(palette.inkSecondary)
                        .fixedSize(horizontal: false, vertical: true)
                        .textSelection(.enabled)
                }
            }

            Spacer(minLength: PlumeMetrics.space2)

            VStack(alignment: .trailing, spacing: 6) {
                Button {
                    Task {
                        if let matchedItem {
                            await controller.openInReader(item: matchedItem, store: store)
                        } else {
                            await store.openMessageById(highlight.messageId)
                        }
                        dismiss()
                    }
                } label: {
                    HStack(spacing: 4) {
                        Image(systemName: "arrow.up.right.square").font(.system(size: 10, weight: .semibold))
                        Text(s("nl_ai.action.open_reader"))
                            .plumeFont(PlumeTypography.timestamp)
                            .fontWeight(.medium)
                    }
                    .foregroundStyle(palette.inkPrimary)
                    .padding(.horizontal, 8)
                    .padding(.vertical, 4)
                    .background(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm).fill(palette.surfaceSubtle))
                    .overlay(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm).strokeBorder(palette.borderSubtle, lineWidth: 1))
                }
                .buttonStyle(PlumePressButtonStyle())
                .focusEffectDisabled()
                .fixedSize()

                if let matchedItem {
                    Button {
                        Task { await controller.markRead(item: matchedItem, isRead: true, store: store) }
                    } label: {
                        HStack(spacing: 4) {
                            Image(systemName: isRead ? "checkmark.circle.fill" : "checkmark.circle")
                                .font(.system(size: 10, weight: .semibold))
                            Text(s(isRead ? "nl_ai.action.marked_read" : "nl_ai.action.mark_read"))
                                .plumeFont(PlumeTypography.timestamp)
                                .fontWeight(.medium)
                        }
                        .foregroundStyle(isRead ? palette.accentSuccess : palette.accentPrimary)
                        .padding(.horizontal, 8)
                        .padding(.vertical, 4)
                        .background(
                            PlumeMetrics.roundedShape(PlumeMetrics.radiusSm)
                                .fill(isRead ? palette.accentSuccessSoft : palette.accentPrimarySoft)
                        )
                    }
                    .buttonStyle(PlumePressButtonStyle())
                    .focusEffectDisabled()
                    .disabled(isRead)
                    .fixedSize()
                }
            }
        }
        .padding(PlumeMetrics.space2 + 4)
        .background(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm + 2).fill(palette.surfaceSubtle.opacity(0.72)))
        .overlay(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm + 2).strokeBorder(palette.borderSubtle, lineWidth: 0.75))
    }

    // MARK: - Empty / Setup / Error Views

    private var emptyIssuesView: some View {
        VStack(spacing: PlumeMetrics.space3) {
            Image(systemName: "newspaper")
                .font(.system(size: 28, weight: .medium))
                .foregroundStyle(palette.inkTertiary)
            Text(s("nl_ai.digest.empty.title"))
                .plumeFont(PlumeTypography.cardTitle)
                .foregroundStyle(palette.inkPrimary)
            Text(s("nl_ai.digest.empty.subtitle"))
                .plumeFont(PlumeTypography.callout)
                .foregroundStyle(palette.inkSecondary)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .padding(PlumeMetrics.space6)
    }

    private var aiSetupView: some View {
        VStack(spacing: PlumeMetrics.space3) {
            ZStack {
                Circle().fill(palette.accentAiSoft).frame(width: 48, height: 48)
                Image(systemName: "sparkles").font(.system(size: 20, weight: .semibold)).foregroundStyle(palette.accentAi)
            }
            Text(s("nl_ai.setup.title"))
                .plumeFont(PlumeTypography.cardTitle)
                .foregroundStyle(palette.inkPrimary)
            Text(s("nl_ai.setup.subtitle"))
                .plumeFont(PlumeTypography.callout)
                .foregroundStyle(palette.inkSecondary)
                .multilineTextAlignment(.center)
                .frame(maxWidth: 420)
            Button {
                store.selectedSettingsTab = .ai
                openSettings()
                dismiss()
            } label: {
                Text(s("nl_ai.action.open_ai_settings"))
                    .plumeFont(PlumeTypography.caption)
                    .fontWeight(.semibold)
                    .foregroundStyle(palette.inkOnAccent)
                    .padding(.horizontal, 14)
                    .padding(.vertical, 7)
                    .background(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm).fill(palette.accentPrimary))
            }
            .buttonStyle(PlumePressButtonStyle())
            .focusEffectDisabled()
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .padding(PlumeMetrics.space6)
    }

    private func errorStateView(_ message: String) -> some View {
        VStack(spacing: PlumeMetrics.space3) {
            Image(systemName: "exclamationmark.triangle.fill")
                .font(.system(size: 24, weight: .semibold))
                .foregroundStyle(palette.accentWarning)
            Text(sf("nl_ai.error.generic", message))
                .plumeFont(PlumeTypography.callout)
                .foregroundStyle(palette.inkSecondary)
                .multilineTextAlignment(.center)
                .frame(maxWidth: 440)
            Button(s("nl_ai.action.retry")) {
                Task { await compileDigest(forceRefresh: true) }
            }
            .buttonStyle(.borderedProminent)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .padding(PlumeMetrics.space6)
    }

    private func statusBadge(isDemo: Bool, fromCache: Bool, latencyMs: Int) -> some View {
        HStack(spacing: 4) {
            if fromCache {
                statCapsule(
                    s("nl_ai.digest.badge.cached"),
                    fg: palette.accentSuccess,
                    bg: palette.accentSuccessSoft
                )
            }
            statCapsule(
                s(isDemo ? "nl_ai.badge.demo" : "nl_ai.badge.live"),
                fg: isDemo ? palette.accentOtp : palette.accentAi,
                bg: isDemo ? palette.accentOtpSoft : palette.accentAiSoft
            )
            if latencyMs > 0 && !fromCache {
                Text(sf("nl_ai.badge.latency_ms", Int64(latencyMs)))
                    .plumeFont(PlumeTypography.timestamp)
                    .monospacedDigit()
                    .foregroundStyle(palette.inkTertiary)
            }
        }
    }

    private func statCapsule(_ title: String, fg: Color, bg: Color) -> some View {
        Text(title)
            .plumeFont(PlumeTypography.timestamp)
            .fontWeight(.semibold)
            .foregroundStyle(fg)
            .padding(.horizontal, 7)
            .padding(.vertical, 2.5)
            .background(Capsule().fill(bg))
            .fixedSize()
    }

    // MARK: - Digest Compilation

    private func compileDigest(forceRefresh: Bool = false) async {
        compileGeneration &+= 1
        let gen = compileGeneration
        let target = targetLanguage
        let candidates = NewsletterAiEngine.selectCrossIssueCandidates(from: controller.items)

        errorMessage = nil
        needsAiConfig = false

        guard !candidates.isEmpty else {
            digest = nil
            digestFromCache = false
            return
        }

        if !isAiEnabled && !isDemoActive {
            needsAiConfig = true
            return
        }

        isLoading = true
        defer {
            if gen == compileGeneration { isLoading = false }
        }

        // Preload missing full bodies for selected candidates so compilation uses real text.
        for candidate in candidates where controller.expandedBodyById[candidate.id] == nil {
            if let detail = try? await store.client.readMessage(id: candidate.id, allowRemote: false) {
                controller.expandedBodyById[candidate.id] = NewsletterAiEngine.cleanedPlainBody(
                    from: detail,
                    fallback: candidate.excerpt
                )
            }
            guard !Task.isCancelled, gen == compileGeneration else { return }
        }

        let combinedText = candidates
            .map { "\($0.subject)\n\(controller.expandedBodyById[$0.id] ?? $0.excerpt)" }
            .joined(separator: "\n")
        let glossary = NewsletterAiEngine.activeGlossaryEntries(
            matchingText: combinedText,
            isDemo: isDemoActive,
            localeCode: localeCode
        )
        let glossaryFp = NewsletterAiEngine.glossaryFingerprint(for: glossary)
        let cacheKey = NewsletterAiEngine.digestCacheKey(
            candidateIds: candidates.map(\.id),
            targetLanguage: target,
            glossaryFingerprint: glossaryFp
        )

        if !forceRefresh,
           let cachedJson = try? await store.client.getTranslationCache(key: cacheKey),
           let cached = NewsletterAiEngine.decodeDigestCache(cachedJson),
           !(cached.isDemoFallback && isAiEnabled) {
            guard !Task.isCancelled, gen == compileGeneration else { return }
            digest = cached
            digestFromCache = true
            return
        }

        if isAiEnabled {
            guard let built = NewsletterAiEngine.buildCrossIssueDigestInstruction(
                items: candidates,
                bodyById: controller.expandedBodyById,
                targetLanguage: target,
                glossaryEntries: glossary
            ) else { return }

            let started = Date()
            do {
                let res = try await store.client.aiDraftReply(
                    messageId: built.anchorMessageId,
                    instruction: built.instruction,
                    outputLanguage: target.aiLanguageCode
                )
                guard !Task.isCancelled, gen == compileGeneration else { return }
                let latency = max(1, Int(Date().timeIntervalSince(started) * 1000))
                let compiled = NewsletterAiEngine.parseCrossIssueDigestResponse(
                    res.body,
                    candidates: candidates,
                    targetLanguage: target,
                    glossaryAppliedCount: glossary.count,
                    latencyMs: latency
                )
                digest = compiled
                digestFromCache = false
                if let encoded = NewsletterAiEngine.encodeDigestCache(compiled) {
                    try? await store.client.setTranslationCache(key: cacheKey, contentJson: encoded)
                }
            } catch {
                guard !Task.isCancelled, gen == compileGeneration else { return }
                errorMessage = error.localizedDescription
            }
            return
        }

        if !reduceMotion { try? await Task.sleep(for: .milliseconds(160)) }
        guard !Task.isCancelled, gen == compileGeneration else { return }
        let demoCompiled = NewsletterAiEngine.demoCrossIssueDigest(
            for: candidates,
            bodyById: controller.expandedBodyById,
            targetLanguage: target,
            glossaryEntries: glossary
        )
        digest = demoCompiled
        digestFromCache = false
        if let encoded = NewsletterAiEngine.encodeDigestCache(demoCompiled) {
            try? await store.client.setTranslationCache(key: cacheKey, contentJson: encoded)
        }
    }
}
