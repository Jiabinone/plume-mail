import PlumeModels
import PlumeAppCore
import PlumeProductivityUI
import PlumeProductivityKit
import SwiftUI

extension MessageDetailView {
    // MARK: - Inline AI Controls, Draft Reply & Result Card

    func inlineAiCapsule(_ detail: MessageDetail) -> some View {
        let capsuleShape = PlumeMetrics.roundedShape(PlumeMetrics.radiusSm + 2)
        let activeOutputLang = AiOutputLanguage.from(code: store.settings.ai.outputLanguage)
        let langTooltip = "\(store.l("ai.output_language_help")): \(activeOutputLang.localizedTitle(localeCode: store.effectiveLocaleCode))"

        return HStack(spacing: 2) {
            if store.aiLoading {
                ProgressView()
                    .controlSize(.mini)
                    .scaleEffect(0.8)
                    .frame(width: 18, height: 18)
                    .padding(.leading, 2)
                    .help(store.l("ai.analyzing"))
                    .accessibilityLabel(store.l("ai.analyzing"))
            }

            HStack(spacing: 2) {
                // 只压缩这两个动作，保留起草回复的弹窗锚点和语言选择器。
                ViewThatFits(in: .horizontal) {
                    aiAnalysisButtons(compact: false)
                    aiAnalysisButtons(compact: true)
                }

                Button {
                    showDraftReplyPopover.toggle()
                } label: {
                    HStack(spacing: 4) {
                        Text(store.l("ai.draft_reply"))
                            .plumeFont(PlumeTypography.caption)
                            .fontWeight(.medium)
                        Image(systemName: "chevron.down")
                            .font(.system(size: 8.5, weight: .semibold))
                            .foregroundStyle(palette.accentAi)
                    }
                    .foregroundStyle(palette.inkPrimary)
                    .padding(.horizontal, 7.5)
                    .padding(.vertical, 3.5)
                    .background(
                        PlumeMetrics.roundedShape(PlumeMetrics.radiusSm)
                            .fill(palette.accentAiSoft.opacity(palette.isDark ? 0.72 : 0.85))
                    )
                    .contentShape(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm))
                }
                .buttonStyle(PlumePressButtonStyle(pressedScale: 0.96))
                .disabled(store.aiLoading && !store.isStreamingSummary)
                .fixedSize()
                .help("\(store.l("ai.draft_reply")) (⌥⌘R)")
                .popover(isPresented: $showDraftReplyPopover, arrowEdge: .bottom) {
                    draftReplyIntentPopover(detail)
                }

                AiCustomPromptsCapsuleMenu(store: store, detail: detail) {
                    openWindow(id: "compose")
                }
            }

            Rectangle()
                .fill(palette.borderSubtle)
                .frame(width: 1, height: 13)
                .padding(.horizontal, 3)

            Menu {
                Section(store.l("ai.output_language_help")) {
                    ForEach(AiOutputLanguage.allCases) { lang in
                        Button {
                            Task {
                                await store.setAiOutputLanguage(lang)
                                if store.aiSummary != nil {
                                    await store.runAiSummarize()
                                }
                            }
                        } label: {
                            HStack {
                                Text(lang.localizedTitle(localeCode: store.effectiveLocaleCode))
                                if lang == activeOutputLang {
                                    Image(systemName: "checkmark")
                                }
                            }
                        }
                    }
                }
            } label: {
                Image(systemName: "globe")
                    .font(.system(size: 12, weight: .medium))
                    .foregroundStyle(palette.inkSecondary)
                    .frame(width: 22, height: 22)
            }
            .menuStyle(.borderlessButton)
            .menuIndicator(.hidden)
            .fixedSize()
            .help(langTooltip)
            .accessibilityLabel(langTooltip)

            PlumeIconButton(
                systemImage: "xmark",
                size: 22,
                iconSize: 10,
                helpText: store.l("compose.translate.preview.close"),
                accessibilityLabelText: store.l("compose.translate.preview.close")
            ) {
                store.cancelActiveSummaryStream()
                PlumeMotion.perform(PlumeMotion.snappy, reduceMotion: reduceMotion) {
                    expandedTopCapsule = nil
                    store.showAiPanel = false
                }
            }
        }
        .padding(.horizontal, 4)
        .frame(height: PlumeMetrics.iconButtonSize)
        .background(
            capsuleShape.fill(palette.isDark ? palette.surfaceCard : palette.surfaceSubtle)
        )
        .overlay(
            capsuleShape.strokeBorder(
                palette.accentAi.opacity(palette.isDark ? 0.36 : 0.26),
                lineWidth: 1
            )
        )
    }

    private func aiAnalysisButtons(compact: Bool) -> some View {
        let hasSummary = store.aiSummary != nil
        let hasTodos = !store.aiTodos.isEmpty
        return HStack(spacing: 2) {
            Button {
                PlumeMotion.perform(PlumeMotion.standard, reduceMotion: reduceMotion) {
                    store.showAiPanel = true
                }
                Task { await store.runAiSummarize() }
            } label: {
                Group {
                    if compact { Image(systemName: "text.alignleft") }
                    else { Text(store.l("ai.summarize")) }
                }
                .plumeFont(PlumeTypography.caption)
                .fontWeight(hasSummary ? .semibold : .medium)
                .foregroundStyle(hasSummary ? palette.inkOnAccent : palette.inkSecondary)
                .padding(.horizontal, 7.5)
                .padding(.vertical, 3.5)
                .background(
                    PlumeMetrics.roundedShape(PlumeMetrics.radiusSm)
                        .fill(hasSummary ? palette.accentAi : Color.clear)
                )
                .contentShape(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm))
            }
            .buttonStyle(PlumePressButtonStyle(pressedScale: 0.96))
            .disabled(store.aiLoading)
            .help(store.l("ai.summarize"))
            .accessibilityLabel(store.l("ai.summarize"))
            .fixedSize()

            Button {
                PlumeMotion.perform(PlumeMotion.standard, reduceMotion: reduceMotion) {
                    store.showAiPanel = true
                }
                Task { await store.runAiTodos() }
            } label: {
                Group {
                    if compact { Image(systemName: "checklist") }
                    else { Text(store.l("ai.extract_todos")) }
                }
                .plumeFont(PlumeTypography.caption)
                .fontWeight(hasTodos ? .semibold : .medium)
                .foregroundStyle(hasTodos ? palette.accentAi : palette.inkSecondary)
                .padding(.horizontal, 7.5)
                .padding(.vertical, 3.5)
                .background(
                    PlumeMetrics.roundedShape(PlumeMetrics.radiusSm)
                        .fill(hasTodos ? palette.accentAiSoft : Color.clear)
                )
                .contentShape(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm))
            }
            .buttonStyle(PlumePressButtonStyle(pressedScale: 0.96))
            .disabled(store.aiLoading)
            .help(store.l("ai.extract_todos"))
            .accessibilityLabel(store.l("ai.extract_todos"))
            .fixedSize()
        }
    }

    func draftReplyIntentPopover(_ detail: MessageDetail) -> some View {
        VStack(alignment: .leading, spacing: PlumeMetrics.space3) {
            HStack(spacing: 6) {
                Image(systemName: "sparkles")
                    .font(.system(size: 11.5, weight: .semibold))
                    .foregroundStyle(palette.accentAi)
                Text(store.l("ai.draft_intent.title"))
                    .plumeFont(PlumeTypography.caption)
                    .fontWeight(.semibold)
                    .foregroundStyle(palette.inkPrimary)
                Spacer()
                PlumeKeycapBadge(text: "⌥⌘R")
            }

            LazyVGrid(
                columns: [
                    GridItem(.flexible(), spacing: PlumeMetrics.space2),
                    GridItem(.flexible(), spacing: PlumeMetrics.space2),
                ],
                spacing: PlumeMetrics.space2
            ) {
                ForEach(AiDraftIntentPreset.allCases) { preset in
                    Button {
                        submitDraftReply(detail: detail, instruction: preset.instructionPrompt)
                    } label: {
                        HStack(spacing: 6) {
                            Image(systemName: preset.iconName)
                                .font(.system(size: 11, weight: .semibold))
                                .foregroundStyle(palette.accentAi)
                            Text(preset.localizedTitle(localeCode: store.effectiveLocaleCode))
                                .plumeFont(PlumeTypography.caption)
                                .fontWeight(.medium)
                                .foregroundStyle(palette.inkPrimary)
                                .lineLimit(1)
                            Spacer(minLength: 0)
                        }
                        .padding(.horizontal, PlumeMetrics.space2 + 2)
                        .padding(.vertical, 7)
                        .background(
                            PlumeMetrics.roundedShape(PlumeMetrics.radiusSm)
                                .fill(palette.surfaceSubtle)
                        )
                        .overlay(
                            PlumeMetrics.roundedShape(PlumeMetrics.radiusSm)
                                .strokeBorder(palette.borderSubtle, lineWidth: 1)
                        )
                    }
                    .buttonStyle(PlumePressButtonStyle(pressedScale: 0.97))
                }
            }

            HStack(spacing: PlumeMetrics.space2) {
                ZStack(alignment: .leading) {
                    if draftReplyInstruction.isEmpty {
                        Text(store.l("ai.draft_intent.placeholder"))
                            .plumeFont(PlumeTypography.caption)
                            .foregroundStyle(palette.inkSecondary)
                            .lineLimit(1)
                            .allowsHitTesting(false)
                    }
                    TextField("", text: $draftReplyInstruction)
                        .textFieldStyle(.plain)
                        .plumeFont(PlumeTypography.caption)
                        .foregroundStyle(palette.inkPrimary)
                        .focused($draftReplyFieldFocused)
                        .onSubmit {
                            submitDraftReply(detail: detail, instruction: draftReplyInstruction)
                        }
                }

                Button {
                    submitDraftReply(detail: detail, instruction: draftReplyInstruction)
                } label: {
                    Image(systemName: "arrow.up.circle.fill")
                        .font(.system(size: 17, weight: .semibold))
                        .foregroundStyle(palette.accentAi)
                }
                .buttonStyle(PlumePressButtonStyle())
                .help(store.l("ai.draft_intent.submit_help"))
                .accessibilityLabel(store.l("ai.draft_intent.submit_help"))
            }
            .padding(.horizontal, PlumeMetrics.space3 - 2)
            .padding(.vertical, 8)
            .background(
                PlumeMetrics.roundedShape(PlumeMetrics.radiusSm)
                    .fill(palette.surfaceSubtle)
            )
            .overlay(
                PlumeMetrics.roundedShape(PlumeMetrics.radiusSm)
                    .strokeBorder(
                        draftReplyFieldFocused ? palette.accentAi.opacity(0.65) : palette.borderSubtle,
                        lineWidth: 1
                    )
            )
        }
        .padding(PlumeMetrics.space3 + 2)
        .frame(width: 316)
        .presentationBackground(palette.surfaceCard)
        .onAppear {
            draftReplyFieldFocused = true
        }
    }

    func submitDraftReply(detail: MessageDetail, instruction: String?) {
        let cleaned = instruction?.trimmingCharacters(in: .whitespacesAndNewlines)
        showDraftReplyPopover = false
        draftReplyInstruction = ""
        openWindow(id: "compose")
        Task {
            await store.startAiDraftReplyStream(detail: detail, instruction: cleaned)
        }
    }

    var shouldShowAiResultCard: Bool {
        readerResultPresentation.showsCard
    }

    var readerResultPresentation: ReaderResultPresentation {
        // 自动摘要只把卡片排在信头前部，用户可以继续读当前位置。
        let loadingAutomatically = store.autoSummarizeTask != nil
        return ReaderResultPresentation(
            isOpen: store.showAiPanel,
            loading: store.aiLoading ? (store.isStreamingSummary ? .summary : .todos) : nil,
            hasError: store.aiError != nil,
            hasSummary: store.aiSummary != nil,
            hasTodos: !store.aiTodos.isEmpty,
            isAutomatic: loadingAutomatically
        )
    }

    func aiResultCard(_ detail: MessageDetail) -> some View {
        let sections = readerResultPresentation.sections(preferred: preferredReaderResult)
        return PlumeGlassCard(
            cornerRadius: PlumeMetrics.radiusMd,
            padding: EdgeInsets(top: 11, leading: 14, bottom: 12, trailing: 12),
            elevation: .card,
            accentBarColor: palette.accentAi,
            tint: palette.accentAi
        ) {
            VStack(alignment: .leading, spacing: PlumeMetrics.space2 + 2) {
                HStack(spacing: PlumeMetrics.space2) {
                    HStack(spacing: 5) {
                        Image(systemName: "sparkles")
                            .font(.system(size: 11.5, weight: .semibold))
                            .foregroundStyle(palette.accentAi)
                        Text(store.l("ai.title"))
                            .plumeFont(PlumeTypography.sectionHeader)
                            .foregroundStyle(palette.accentAi)
                        if store.isStreamingSummary {
                            HStack(spacing: 4) {
                                if reduceMotion {
                                    Circle()
                                        .fill(palette.accentAi)
                                        .frame(width: 5, height: 5)
                                } else {
                                    ProgressView()
                                        .controlSize(.mini)
                                        .scaleEffect(0.68)
                                        .frame(width: 12, height: 12)
                                }
                                Text(store.l("ai.stream.generating"))
                                    .plumeFont(PlumeTypography.timestamp)
                                    .foregroundStyle(palette.inkSecondary)
                            }
                            .padding(.leading, 4)
                        }
                    }

                    Spacer(minLength: PlumeMetrics.space2)

                    HStack(spacing: 4) {
                        if store.isStreamingSummary {
                            Button {
                                store.cancelActiveSummaryStream()
                            } label: {
                                HStack(spacing: 4) {
                                    Image(systemName: "stop.fill")
                                        .font(.system(size: 8.5, weight: .semibold))
                                    Text(store.l("ai.stream.stop"))
                                        .plumeFont(PlumeTypography.timestamp)
                                        .fontWeight(.medium)
                                }
                                .foregroundStyle(palette.accentAi)
                                .padding(.horizontal, 8)
                                .padding(.vertical, 3)
                                .background(
                                    PlumeMetrics.roundedShape(PlumeMetrics.radiusSm)
                                        .fill(palette.accentAiSoft)
                                )
                            }
                            .buttonStyle(PlumePressButtonStyle(pressedScale: 0.96))
                            .help(store.l("ai.stream.stop_help"))
                            .accessibilityLabel(store.l("ai.stream.stop_help"))
                        }

                        if !store.aiLoading && (store.aiSummary != nil || !store.aiTodos.isEmpty) {
                            PlumeIconButton(
                                systemImage: "arrow.clockwise",
                                size: 22,
                                iconSize: 10.5,
                                helpText: store.l("ai.summarize"),
                                accessibilityLabelText: store.l("ai.summarize")
                            ) {
                                Task { await store.runAiSummarize() }
                            }
                        }

                        PlumeIconButton(
                            systemImage: "square.and.pencil",
                            isDisabled: store.aiLoading && !store.isStreamingSummary,
                            size: 22,
                            iconSize: 11,
                            helpText: "\(store.l("ai.draft_reply")) (⌥⌘R)",
                            accessibilityLabelText: store.l("ai.draft_reply")
                        ) {
                            PlumeMotion.perform(PlumeMotion.snappy, reduceMotion: reduceMotion) {
                                expandedTopCapsule = .ai
                            }
                            showDraftReplyPopover = true
                        }

                        PlumeIconButton(
                            systemImage: "xmark",
                            size: 22,
                            iconSize: 10,
                            helpText: store.l("compose.translate.preview.close"),
                            accessibilityLabelText: store.l("compose.translate.preview.close")
                        ) {
                            store.cancelActiveSummaryStream()
                            PlumeMotion.perform(PlumeMotion.standard, reduceMotion: reduceMotion) {
                                store.showAiPanel = false
                            }
                        }
                    }
                }

                if store.aiLoading && !store.isStreamingSummary {
                    HStack(spacing: PlumeMetrics.space2) {
                        if reduceMotion {
                            Circle()
                                .fill(palette.accentAi)
                                .frame(width: 6, height: 6)
                        } else {
                            ProgressView()
                                .controlSize(.small)
                                .scaleEffect(0.8)
                        }
                        Text(store.l("ai.analyzing"))
                            .plumeFont(PlumeTypography.caption)
                            .foregroundStyle(palette.inkSecondary)
                    }
                } else if store.isStreamingSummary && store.aiSummary == nil {
                    Text(store.l("ai.analyzing"))
                        .plumeFont(PlumeTypography.caption)
                        .foregroundStyle(palette.inkTertiary)
                }

                if let err = store.aiError {
                    HStack(spacing: PlumeMetrics.space2) {
                        Image(systemName: "exclamationmark.triangle.fill")
                            .font(.system(size: 12))
                            .foregroundStyle(palette.accentDanger)
                        Text(err)
                            .plumeFont(PlumeTypography.caption)
                            .foregroundStyle(palette.accentDanger)
                            .lineLimit(3)
                        Spacer(minLength: PlumeMetrics.space2)
                        PlumeSubtlePillButton(title: store.l("translation.retry")) {
                            Task { await store.runAiSummarize() }
                        }
                        PlumeIconButton(
                            systemImage: "xmark",
                            size: 22,
                            iconSize: 10,
                            helpText: store.l("compose.translate.preview.close"),
                            accessibilityLabelText: store.l("compose.translate.preview.close")
                        ) {
                            PlumeMotion.perform(PlumeMotion.snappy, reduceMotion: reduceMotion) {
                                store.aiError = nil
                            }
                        }
                    }
                    .padding(.horizontal, PlumeMetrics.space3 - 2)
                    .padding(.vertical, PlumeMetrics.space2)
                    .background(
                        PlumeMetrics.roundedShape(PlumeMetrics.radiusSm)
                            .fill(palette.accentDangerSoft)
                    )
                }

                ForEach(sections, id: \.self) { section in
                    if section != sections.first {
                        Rectangle()
                            .fill(palette.borderSubtle)
                            .frame(height: 1)
                    }
                    switch section {
                    case .summary:
                        if let summary = store.aiSummary {
                            aiSummarySection(summary)
                        }
                    case .todos:
                        aiTodoSection(detail)
                    }
                }
            }
        }
    }

    private func aiSummarySection(_ summary: AiSummaryResult) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(summary.tldr)
                .plumeFont(PlumeTypography.callout)
                .fontWeight(.medium)
                .foregroundStyle(palette.inkPrimary)
                .textSelection(.enabled)

            if !summary.bulletPoints.isEmpty {
                VStack(alignment: .leading, spacing: 4) {
                    ForEach(Array(summary.bulletPoints.enumerated()), id: \.offset) { _, bp in
                        HStack(alignment: .firstTextBaseline, spacing: 7) {
                            Circle()
                                .fill(palette.accentAi.opacity(0.75))
                                .frame(width: 4, height: 4)
                                .offset(y: -2)
                            Text(bp)
                                .plumeFont(PlumeTypography.caption)
                                .foregroundStyle(palette.inkSecondary)
                                .textSelection(.enabled)
                        }
                    }
                }
            }
        }
    }

    private func aiTodoSection(_ detail: MessageDetail) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(store.l("ai.action_items"))
                .plumeFont(PlumeTypography.sectionHeader)
                .foregroundStyle(palette.inkTertiary)

            ForEach(store.aiTodos) { todo in
                HStack(alignment: .center, spacing: 7) {
                    Image(systemName: "checklist")
                        .font(.system(size: 11, weight: .semibold))
                        .foregroundStyle(palette.accentAi)
                    Text(todo.task)
                        .plumeFont(PlumeTypography.caption)
                        .foregroundStyle(palette.inkPrimary)
                        .textSelection(.enabled)
                        .fixedSize(horizontal: false, vertical: true)
                    if let due = todo.dueHint, !due.isEmpty {
                        Text(due)
                            .plumeFont(PlumeTypography.timestamp)
                            .foregroundStyle(palette.accentAi)
                            .padding(.horizontal, 6)
                            .padding(.vertical, 1.5)
                            .background(
                                PlumeMetrics.roundedShape(PlumeMetrics.radiusXs)
                                    .fill(palette.accentAiSoft)
                            )
                            .fixedSize()
                    }
                    Spacer(minLength: 4)
                    HStack(spacing: 2) {
                        PlumeIconButton(
                            systemImage: "clock",
                            size: 20,
                            iconSize: 10,
                            helpText: store.l("ai.todo.snooze_help"),
                            accessibilityLabelText: store.l("ai.todo.snooze_help")
                        ) {
                            let snoozeUntil = AiTodoSnoozeHelper.suggestedSnoozeDate(forDueHint: todo.dueHint)
                            Task { await store.snoozeMessage(detail.summary, until: snoozeUntil) }
                        }
                        PlumeIconButton(
                            systemImage: "doc.on.doc",
                            size: 20,
                            iconSize: 10,
                            helpText: store.l("ai.todo.copy_help"),
                            accessibilityLabelText: store.l("ai.todo.copy_help")
                        ) {
                            let copiedText = (todo.dueHint.map { !$0.isEmpty } == true)
                                ? "\(todo.task) (\(todo.dueHint!))"
                                : todo.task
                            store.copyWithToast(value: copiedText, label: store.l("toast.copied_todo"))
                        }
                    }
                }
            }
        }
    }
}

private struct AiCustomPromptsCapsuleMenu: View {
    @Bindable var store: AppStore
    let detail: MessageDetail
    let onOpenCompose: () -> Void

    @Environment(\.plumePalette) private var palette
    @State private var promptStore = AiCustomPromptStore.shared
    @State private var showStudioSheet: Bool = false

    private var locale: String { store.effectiveLocaleCode }

    var body: some View {
        let pinned = promptStore.pinnedTemplates(localeCode: locale)
        let unpinned = AiCustomPromptEngine.filter(
            templates: promptStore.templates.filter { !$0.isPinned },
            localeCode: locale
        )

        Menu {
            if !pinned.isEmpty {
                Section(AiCustomPromptsL10n.string("reader.menu.pinned_section", localeCode: locale)) {
                    ForEach(pinned) { template in
                        menuButton(for: template)
                    }
                }
            }

            ForEach(AiPromptCategory.allCases) { category in
                let items = unpinned.filter { $0.category == category }
                if !items.isEmpty {
                    Section(category.localizedTitle(localeCode: locale)) {
                        ForEach(items) { template in
                            menuButton(for: template)
                        }
                    }
                }
            }

            Divider()

            Button {
                showStudioSheet = true
            } label: {
                Label(
                    AiCustomPromptsL10n.string("reader.menu.manage", localeCode: locale),
                    systemImage: "slider.horizontal.3"
                )
            }
        } label: {
            HStack(spacing: 3.5) {
                Image(systemName: "sparkles.rectangle.stack")
                    .font(.system(size: 10.5, weight: .semibold))
                    .foregroundStyle(palette.accentAi)
                Text(AiCustomPromptsL10n.string("reader.menu.title", localeCode: locale))
                    .plumeFont(PlumeTypography.caption)
                    .fontWeight(.medium)
                Image(systemName: "chevron.down")
                    .font(.system(size: 8, weight: .semibold))
                    .foregroundStyle(palette.inkTertiary)
            }
            .foregroundStyle(palette.inkPrimary)
            .padding(.horizontal, 7.5)
            .padding(.vertical, 3.5)
            .background(
                PlumeMetrics.roundedShape(PlumeMetrics.radiusSm)
                    .fill(palette.surfaceSubtle.opacity(palette.isDark ? 0.68 : 0.92))
            )
        }
        .menuStyle(.borderlessButton)
        .menuIndicator(.hidden)
        .fixedSize()
        .help(AiCustomPromptsL10n.string("reader.menu.help", localeCode: locale))
        .onAppear {
            promptStore.configureDemoModeIfNeeded(isDemo: store.isDemoMode || store.launchDemoMode)
        }
        .sheet(isPresented: $showStudioSheet) {
            AiCustomPromptsStudioSheetView(store: store)
        }
    }

    private func menuButton(for template: AiCustomPromptTemplate) -> some View {
        Button {
            executePrompt(template)
        } label: {
            Label(template.resolvedName(localeCode: locale), systemImage: template.mode.systemImage)
        }
        .disabled(template.mode == .draftReply && store.aiLoading && !store.isStreamingSummary)
    }

    private func executePrompt(_ template: AiCustomPromptTemplate) {
        promptStore.recordUsage(id: template.id)
        let context = AiPromptRenderContext(
            detail: detail,
            outputLanguage: store.settings.ai.outputLanguage,
            localeCode: locale
        )
        let rendered = AiCustomPromptEngine.renderInstruction(
            template: template,
            context: context,
            localeCode: locale
        )
        switch template.mode {
        case .draftReply:
            store.showAiPanel = true
            onOpenCompose()
            Task {
                await store.startAiDraftReplyStream(detail: detail, instruction: rendered)
            }
        case .copyPrompt:
            store.copyWithToast(
                value: rendered,
                label: AiCustomPromptsL10n.string("toast.copied_prompt", localeCode: locale)
            )
        }
    }
}
