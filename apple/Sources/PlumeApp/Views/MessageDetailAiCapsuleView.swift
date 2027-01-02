import PlumeAppCore
import PlumeModels
import PlumeProductivityKit
import PlumeProductivityUI
import PlumeReaderKit
import PlumeReaderUI
import SwiftUI

struct InlineAiCapsuleView: View {
    @Bindable var store: AppStore
    let detail: MessageDetail
    @Binding var expandedTopCapsule: MessageDetailView.TopBarCapsule?
    @Binding var showDraftReplyPopover: Bool
    @Binding var draftReplyInstruction: String

    @Environment(\.openWindow) private var openWindow
    @Environment(\.plumePalette) private var palette
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        let capsuleShape = PlumeMetrics.roundedShape(PlumeMetrics.radiusSm + 2)
        let activeOutputLang = AiOutputLanguage.from(code: store.settings.ai.outputLanguage)
        let langTooltip = "\(store.l("ai.output_language_help")): \(activeOutputLang.localizedTitle(localeCode: store.effectiveLocaleCode))"

        HStack(spacing: 2) {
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
                // 只压缩这三个分析动作，保留起草回复的弹窗锚点和语言选择器。
                ViewThatFits(in: .horizontal) {
                    AiAnalysisButtonsView(store: store, detail: detail, compact: false)
                    AiAnalysisButtonsView(store: store, detail: detail, compact: true)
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
                    DraftReplyIntentPopoverView(
                        store: store,
                        detail: detail,
                        isPresented: $showDraftReplyPopover,
                        instruction: $draftReplyInstruction
                    )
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
        .task(id: detail.summary.id) {
            await AiStructuredFactsController.shared.loadCachedIfAvailable(for: detail, store: store)
        }
    }
}

private struct AiAnalysisButtonsView: View {
    @Bindable var store: AppStore
    let detail: MessageDetail
    let compact: Bool

    @Environment(\.plumePalette) private var palette
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        let hasSummary = store.aiSummary != nil
        let hasTodos = !store.aiTodos.isEmpty
        let factsCtrl = AiStructuredFactsController.shared
        let hasFacts = factsCtrl.report(for: detail.summary.id) != nil
        let isFactsLoading = factsCtrl.isLoading(for: detail.summary.id)

        HStack(spacing: 2) {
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

            Button {
                PlumeMotion.perform(PlumeMotion.standard, reduceMotion: reduceMotion) { store.showAiPanel = true }
                Task { await factsCtrl.extract(detail: detail, store: store) }
            } label: {
                Group {
                    if compact { Image(systemName: "doc.text.magnifyingglass") }
                    else { Text(AiStructuredFactsL10n.string("facts.button.short", localeCode: store.effectiveLocaleCode)) }
                }
                .plumeFont(PlumeTypography.caption)
                .fontWeight(hasFacts ? .semibold : .medium)
                .foregroundStyle(hasFacts ? palette.accentAi : palette.inkSecondary)
                .padding(.horizontal, 7.5)
                .padding(.vertical, 3.5)
                .background(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm).fill(hasFacts ? palette.accentAiSoft : Color.clear))
                .contentShape(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm))
            }
            .buttonStyle(PlumePressButtonStyle(pressedScale: 0.96))
            .disabled(isFactsLoading)
            .help(AiStructuredFactsL10n.string("facts.button.help", localeCode: store.effectiveLocaleCode))
            .accessibilityLabel(AiStructuredFactsL10n.string("facts.button.short", localeCode: store.effectiveLocaleCode))
            .fixedSize()
        }
    }
}

struct DraftReplyIntentPopoverView: View {
    @Bindable var store: AppStore
    let detail: MessageDetail
    @Binding var isPresented: Bool
    @Binding var instruction: String

    @Environment(\.openWindow) private var openWindow
    @Environment(\.plumePalette) private var palette
    @FocusState private var fieldFocused: Bool

    var body: some View {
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
                        submit(instruction: preset.instructionPrompt)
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
                    if instruction.isEmpty {
                        Text(store.l("ai.draft_intent.placeholder"))
                            .plumeFont(PlumeTypography.caption)
                            .foregroundStyle(palette.inkSecondary)
                            .lineLimit(1)
                            .allowsHitTesting(false)
                    }
                    TextField("", text: $instruction)
                        .textFieldStyle(.plain)
                        .plumeFont(PlumeTypography.caption)
                        .foregroundStyle(palette.inkPrimary)
                        .focused($fieldFocused)
                        .onSubmit {
                            submit(instruction: instruction)
                        }
                }

                Button {
                    submit(instruction: instruction)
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
                        fieldFocused ? palette.accentAi.opacity(0.65) : palette.borderSubtle,
                        lineWidth: 1
                    )
            )
        }
        .padding(PlumeMetrics.space3 + 2)
        .frame(width: 316)
        .presentationBackground(palette.surfaceCard)
        .onAppear {
            fieldFocused = true
        }
    }

    private func submit(instruction raw: String?) {
        let cleaned = raw?.trimmingCharacters(in: .whitespacesAndNewlines)
        isPresented = false
        instruction = ""
        openWindow(id: "compose")
        Task {
            await store.startAiDraftReplyStream(detail: detail, instruction: cleaned)
        }
    }
}

struct AiCustomPromptsCapsuleMenu: View {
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
