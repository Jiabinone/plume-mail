import PlumeAppCore
import PlumeModels
import PlumeReaderKit
import SwiftUI

/// Native macOS Atelier floating selection studio:
/// - `.compactBar`: unobtrusive action pill for instant Translate, AI Explain, or Copy
/// - `.expandedCard`: adaptive bilingual translation & contextual AI explain studio card
package struct SelectionTranslatePopoverView: View {
    package let selection: ReaderTextSelection
    package let presentation: SelectionAssistPresentation
    package let mode: SelectionAssistMode
    package let targetLanguage: TranslationTargetLanguage
    package let loadState: SelectionAssistLoadState
    package let localeCode: String
    package let canReply: Bool
    package let store: AppStore?
    package let emailSubject: String
    package let senderLabel: String
    package let emailExcerpt: String

    package let onSelectMode: (SelectionAssistMode) -> Void
    package let onSelectTargetLanguage: (TranslationTargetLanguage) -> Void
    package let onCopySource: () -> Void
    package let onCopyTranslation: (String) -> Void
    package let onCopyBilingual: (String) -> Void
    package let onQuoteAndReply: (String?, String?) -> Void
    package let onRegenerate: () -> Void
    package let onOpenAiSettings: () -> Void
    package let onDismiss: () -> Void
    package let onRetranslateEmailWithGlossary: (() -> Void)?

    @Environment(\.plumePalette) var palette
    @Environment(\.accessibilityReduceMotion) var reduceMotion
    @Environment(\.accessibilityReduceTransparency) private var reduceTransparency

    @State var isSourceExpanded: Bool = false
    @State var recentlyCopiedTranslation: Bool = false
    @State var copiedResetTask: Task<Void, Never>? = nil
    @State var isGlossaryDrawerExpanded: Bool = false
    @State var isStreamingQaExpanded: Bool = false

    package init(
        selection: ReaderTextSelection,
        presentation: SelectionAssistPresentation,
        mode: SelectionAssistMode,
        targetLanguage: TranslationTargetLanguage,
        loadState: SelectionAssistLoadState,
        localeCode: String,
        canReply: Bool,
        store: AppStore? = nil,
        emailSubject: String = "",
        senderLabel: String = "",
        emailExcerpt: String = "",
        onSelectMode: @escaping (SelectionAssistMode) -> Void,
        onSelectTargetLanguage: @escaping (TranslationTargetLanguage) -> Void,
        onCopySource: @escaping () -> Void,
        onCopyTranslation: @escaping (String) -> Void,
        onCopyBilingual: @escaping (String) -> Void,
        onQuoteAndReply: @escaping (String?, String?) -> Void,
        onRegenerate: @escaping () -> Void,
        onOpenAiSettings: @escaping () -> Void,
        onDismiss: @escaping () -> Void,
        onRetranslateEmailWithGlossary: (() -> Void)? = nil
    ) {
        self.selection = selection
        self.presentation = presentation
        self.mode = mode
        self.targetLanguage = targetLanguage
        self.loadState = loadState
        self.localeCode = localeCode
        self.canReply = canReply
        self.store = store
        self.emailSubject = emailSubject
        self.senderLabel = senderLabel
        self.emailExcerpt = emailExcerpt
        self.onSelectMode = onSelectMode
        self.onSelectTargetLanguage = onSelectTargetLanguage
        self.onCopySource = onCopySource
        self.onCopyTranslation = onCopyTranslation
        self.onCopyBilingual = onCopyBilingual
        self.onQuoteAndReply = onQuoteAndReply
        self.onRegenerate = onRegenerate
        self.onOpenAiSettings = onOpenAiSettings
        self.onDismiss = onDismiss
        self.onRetranslateEmailWithGlossary = onRetranslateEmailWithGlossary
    }

    func s(_ key: String) -> String {
        SelectionTranslateL10n.string(key, localeCode: localeCode)
    }

    private var isLongSource: Bool {
        selection.text.count > 105 || selection.text.contains("\n")
    }

    package var body: some View {
        Group {
            switch presentation {
            case .hidden:
                EmptyView()
            case .compactBar:
                compactActionBar
                    .transition(PlumeMotion.scaleRevealTransition(anchor: .topTrailing, reduceMotion: reduceMotion))
            case .expandedCard:
                expandedStudioCard
                    .transition(PlumeMotion.scaleRevealTransition(anchor: .topTrailing, reduceMotion: reduceMotion))
            }
        }
        .onChange(of: selection.text) { _, _ in
            isSourceExpanded = false
            recentlyCopiedTranslation = false
            isGlossaryDrawerExpanded = false
            isStreamingQaExpanded = false
        }
        .onDisappear {
            copiedResetTask?.cancel()
            copiedResetTask = nil
        }
    }

    // MARK: - Compact Floating Pill Bar

    private var compactActionBar: some View {
        let shape = PlumeMetrics.roundedShape(PlumeMetrics.radiusLg)
        return HStack(spacing: 4) {
            compactPillButton(
                title: s("selection_assist.bar.translate"), systemImage: "globe",
                tint: palette.accentPrimary, softTint: palette.accentPrimarySoft
            ) { onSelectMode(.translate) }
            compactPillButton(
                title: s("selection_assist.bar.explain"), systemImage: "sparkles",
                tint: palette.accentAi, softTint: palette.accentAiSoft
            ) { onSelectMode(.explain) }
            compactPillButton(
                title: s("selection_assist.bar.copy"), systemImage: "doc.on.doc",
                tint: palette.inkSecondary, softTint: palette.surfaceHover, action: onCopySource
            )
            Rectangle().fill(palette.borderSubtle).frame(width: 1, height: 15).padding(.horizontal, 2)
            PlumeIconButton(
                systemImage: "xmark", size: 24, iconSize: 10,
                helpText: s("selection_assist.bar.close"), accessibilityLabelText: s("selection_assist.bar.close"),
                action: onDismiss
            )
        }
        .padding(.horizontal, 6)
        .padding(.vertical, 5)
        .background(shape.fill(reduceTransparency ? palette.surfaceFloating : palette.surfaceFloating.opacity(palette.isDark ? 0.94 : 0.96)))
        .overlay(shape.strokeBorder(palette.borderStrong, lineWidth: 1))
        .overlay(shape.strokeBorder(palette.specularRimGradient, lineWidth: 1))
        .plumeShadow(palette.shadowFloating)
        .accessibilityElement(children: .contain)
        .accessibilityLabel(s("selection_assist.bar.accessibility"))
    }

    private func compactPillButton(
        title: String,
        systemImage: String,
        tint: Color,
        softTint: Color,
        action: @escaping () -> Void
    ) -> some View {
        Button(action: action) {
            HStack(spacing: 5) {
                Image(systemName: systemImage)
                    .font(.system(size: 11, weight: .semibold))
                    .foregroundStyle(tint)
                Text(title)
                    .plumeFont(PlumeTypography.caption)
                    .fontWeight(.medium)
                    .foregroundStyle(palette.inkPrimary)
                    .lineLimit(1)
            }
            .padding(.horizontal, 9)
            .padding(.vertical, 5)
            .background(
                PlumeMetrics.roundedShape(PlumeMetrics.radiusSm + 2)
                    .fill(softTint.opacity(palette.isDark ? 0.45 : 0.65))
            )
            .contentShape(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm + 2))
        }
        .buttonStyle(PlumePressButtonStyle(pressedScale: 0.96))
        .focusEffectDisabled()
        .fixedSize()
    }

    // MARK: - Expanded Bilingual & Contextual Explain Studio Card

    private var expandedStudioCard: some View {
        PlumeGlassCard(
            cornerRadius: PlumeMetrics.radiusLg,
            padding: EdgeInsets(
                top: PlumeMetrics.space3,
                leading: PlumeMetrics.space3 + 2,
                bottom: PlumeMetrics.space3,
                trailing: PlumeMetrics.space3 + 2
            ),
            elevation: .floating,
            borderColor: mode == .explain
                ? palette.accentAi.opacity(palette.isDark ? 0.36 : 0.24)
                : palette.accentPrimary.opacity(palette.isDark ? 0.32 : 0.22)
        ) {
            VStack(alignment: .leading, spacing: PlumeMetrics.space3) {
                cardHeaderBar
                sourceExcerptBar

                Rectangle()
                    .fill(palette.borderSubtle)
                    .frame(height: 1)

                cardMainBody

                if let translationText = loadState.activeTranslationText {
                    if isGlossaryDrawerExpanded {
                        Rectangle()
                            .fill(palette.borderSubtle)
                            .frame(height: 1)
                        SelectionGlossaryQuickLockView(
                            store: store,
                            selectionText: selection.text,
                            translatedText: translationText,
                            localeCode: localeCode,
                            onRetranslateEmail: onRetranslateEmailWithGlossary
                        )
                        .transition(PlumeMotion.scaleRevealTransition(anchor: .top, reduceMotion: reduceMotion))
                    }

                    if isStreamingQaExpanded {
                        Rectangle()
                            .fill(palette.borderSubtle)
                            .frame(height: 1)
                        SelectionStreamingQaSectionView(
                            store: store,
                            selection: selection,
                            targetLanguage: targetLanguage,
                            emailSubject: emailSubject,
                            senderLabel: senderLabel,
                            emailExcerpt: emailExcerpt,
                            localeCode: localeCode,
                            canReply: canReply,
                            onQuoteAnswerToReply: { answerText in
                                onQuoteAndReply(translationText, answerText)
                            }
                        )
                        .transition(PlumeMotion.scaleRevealTransition(anchor: .top, reduceMotion: reduceMotion))
                    }

                    Rectangle()
                        .fill(palette.borderSubtle)
                        .frame(height: 1)
                    cardFooterActions(
                        translationText: translationText,
                        suggestedAngle: loadState.activeSuggestedReplyAngle
                    )
                }
            }
        }
        .frame(minWidth: 340, idealWidth: 416, maxWidth: 440)
    }

    // MARK: - Header Bar

    private var cardHeaderBar: some View {
        HStack(spacing: 6) {
            modeSegmentedControl

            Spacer(minLength: 4)

            if loadState.isFromCache {
                statusBadge(
                    icon: "bolt.fill",
                    text: s("selection_assist.badge.cached"),
                    fg: palette.accentSuccess,
                    bg: palette.accentSuccessSoft
                )
            } else if loadState.isDemoFallback {
                statusBadge(
                    icon: "sparkles",
                    text: s("selection_assist.badge.demo"),
                    fg: palette.accentAi,
                    bg: palette.accentAiSoft
                )
            }

            targetLanguageMenu

            PlumeIconButton(
                systemImage: "xmark",
                size: 24,
                iconSize: 10,
                helpText: s("selection_assist.bar.close"),
                accessibilityLabelText: s("selection_assist.bar.close"),
                action: onDismiss
            )
        }
    }

    private var modeSegmentedControl: some View {
        let containerShape = PlumeMetrics.roundedShape(PlumeMetrics.radiusSm + 2)
        return HStack(spacing: 2) {
            modeSegmentButton(
                targetMode: .translate,
                icon: "globe",
                accent: palette.accentPrimary,
                softAccent: palette.accentPrimarySoft
            )
            modeSegmentButton(
                targetMode: .explain,
                icon: "sparkles",
                accent: palette.accentAi,
                softAccent: palette.accentAiSoft
            )
        }
        .padding(2)
        .background(containerShape.fill(palette.surfaceSubtle))
        .overlay(containerShape.strokeBorder(palette.borderSubtle, lineWidth: 1))
    }

    private func modeSegmentButton(
        targetMode: SelectionAssistMode,
        icon: String,
        accent: Color,
        softAccent: Color
    ) -> some View {
        let isSelected = mode == targetMode
        let shape = PlumeMetrics.roundedShape(PlumeMetrics.radiusSm)
        return Button {
            if mode != targetMode {
                onSelectMode(targetMode)
            }
        } label: {
            HStack(spacing: 4) {
                Image(systemName: icon)
                    .font(.system(size: 10.5, weight: .semibold))
                Text(SelectionTranslateL10n.modeTitle(targetMode, localeCode: localeCode))
                    .plumeFont(PlumeTypography.caption)
                    .fontWeight(isSelected ? .semibold : .medium)
                    .lineLimit(1)
            }
            .foregroundStyle(isSelected ? accent : palette.inkSecondary)
            .padding(.horizontal, 8)
            .padding(.vertical, 4)
            .background(
                shape.fill(isSelected ? (palette.isDark ? softAccent.opacity(0.95) : palette.surfaceCardElevated) : .clear)
            )
            .overlay(
                shape.strokeBorder(isSelected ? accent.opacity(0.28) : .clear, lineWidth: 1)
            )
            .contentShape(shape)
        }
        .buttonStyle(PlumePressButtonStyle(pressedScale: 0.97))
        .focusEffectDisabled()
        .fixedSize()
    }

    private var targetLanguageMenu: some View {
        let shape = PlumeMetrics.roundedShape(PlumeMetrics.radiusSm)
        return Menu {
            Section(s("selection_assist.target_lang.menu_title")) {
                ForEach(TranslationTargetLanguage.allCases) { lang in
                    Button {
                        if lang != targetLanguage {
                            onSelectTargetLanguage(lang)
                        }
                    } label: {
                        HStack {
                            Text(lang.nativeName)
                            if lang == targetLanguage {
                                Image(systemName: "checkmark")
                            }
                        }
                    }
                }
            }
        } label: {
            HStack(spacing: 3.5) {
                Text(targetLanguage.nativeName)
                    .plumeFont(PlumeTypography.timestamp)
                    .fontWeight(.medium)
                    .foregroundStyle(palette.inkPrimary)
                    .lineLimit(1)
                Image(systemName: "chevron.down")
                    .font(.system(size: 8.5, weight: .semibold))
                    .foregroundStyle(palette.inkTertiary)
            }
            .padding(.horizontal, 7)
            .padding(.vertical, 4)
            .background(shape.fill(palette.surfaceSubtle))
            .overlay(shape.strokeBorder(palette.borderSubtle, lineWidth: 1))
        }
        .menuStyle(.borderlessButton)
        .menuIndicator(.hidden)
        .fixedSize()
        .help(s("selection_assist.target_lang.help"))
    }

    private func statusBadge(icon: String, text: String, fg: Color, bg: Color) -> some View {
        HStack(spacing: 3) {
            Image(systemName: icon)
                .font(.system(size: 8.5, weight: .semibold))
            Text(text)
                .plumeFont(PlumeTypography.timestamp)
                .fontWeight(.medium)
        }
        .foregroundStyle(fg)
        .padding(.horizontal, 6)
        .padding(.vertical, 2.5)
        .background(Capsule().fill(bg))
        .fixedSize()
    }

    // MARK: - Collapsible Original Excerpt Bar

    private var sourceExcerptBar: some View {
        let shape = PlumeMetrics.roundedShape(PlumeMetrics.radiusSm)
        return VStack(alignment: .leading, spacing: 4) {
            HStack(spacing: 6) {
                Text(s("selection_assist.source.header"))
                    .plumeFont(PlumeTypography.sectionHeader)
                    .foregroundStyle(palette.inkTertiary)

                Text(SelectionTranslateL10n.format("selection_assist.source.chars", localeCode: localeCode, Int64(selection.text.count)))
                    .plumeFont(PlumeTypography.timestamp)
                    .foregroundStyle(palette.inkTertiary.opacity(0.85))

                Spacer(minLength: 0)

                if isLongSource {
                    Button {
                        PlumeMotion.perform(PlumeMotion.snappy, reduceMotion: reduceMotion) {
                            isSourceExpanded.toggle()
                        }
                    } label: {
                        HStack(spacing: 3) {
                            Text(s(isSourceExpanded ? "selection_assist.source.collapse" : "selection_assist.source.expand"))
                                .plumeFont(PlumeTypography.timestamp)
                                .fontWeight(.medium)
                            Image(systemName: isSourceExpanded ? "chevron.up" : "chevron.down")
                                .font(.system(size: 8.5, weight: .semibold))
                        }
                        .foregroundStyle(palette.accentPrimary)
                    }
                    .buttonStyle(.plain)
                    .focusEffectDisabled()
                }
            }

            HStack(alignment: .top, spacing: 8) {
                RoundedRectangle(cornerRadius: 1.5, style: .continuous)
                    .fill(palette.borderStrong)
                    .frame(width: 2.5)

                Text(selection.text)
                    .plumeFont(PlumeTypography.caption)
                    .foregroundStyle(palette.inkSecondary)
                    .lineLimit(isSourceExpanded ? 8 : 2)
                    .multilineTextAlignment(.leading)
                    .textSelection(.enabled)
                    .frame(maxWidth: .infinity, alignment: .leading)
            }
            .fixedSize(horizontal: false, vertical: true)
        }
        .padding(.horizontal, 10)
        .padding(.vertical, 8)
        .background(shape.fill(palette.surfaceSubtle))
        .overlay(shape.strokeBorder(palette.borderSubtle, lineWidth: 1))
    }

    // MARK: - Main Content Area

    private var hasStudioDrawerOpen: Bool {
        isGlossaryDrawerExpanded || isStreamingQaExpanded
    }

    @ViewBuilder
    private var cardMainBody: some View {
        switch loadState {
        case .idle, .loading:
            loadingView
        case .translated(let result):
            ScrollView(.vertical, showsIndicators: true) {
                VStack(alignment: .leading, spacing: PlumeMetrics.space2) {
                    sectionLabel(
                        icon: "globe",
                        title: s("selection_assist.section.translation"),
                        tint: palette.accentPrimary
                    )
                    Text(result.translatedText)
                        .plumeFont(PlumeTypography.body)
                        .foregroundStyle(palette.inkPrimary)
                        .textSelection(.enabled)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .fixedSize(horizontal: false, vertical: true)
                }
                .padding(.vertical, 2)
            }
            .frame(maxHeight: hasStudioDrawerOpen ? 140 : 260)
        case .explained(let result):
            ScrollView(.vertical, showsIndicators: true) {
                explainResultBody(result)
                    .padding(.vertical, 2)
            }
            .frame(maxHeight: hasStudioDrawerOpen ? 180 : 330)
        case .aiNotConfigured:
            aiNotConfiguredView
        case .failed(let errorMessage):
            errorStateView(message: errorMessage)
        }
    }

    private var loadingView: some View {
        VStack(alignment: .leading, spacing: PlumeMetrics.space2) {
            HStack(spacing: 8) {
                ProgressView()
                    .controlSize(.small)
                Text(s(mode == .translate ? "selection_assist.loading.translate" : "selection_assist.loading.explain"))
                    .plumeFont(PlumeTypography.callout)
                    .foregroundStyle(palette.inkSecondary)
            }
            .padding(.vertical, 6)

            VStack(alignment: .leading, spacing: 6) {
                skeletonBar(widthFraction: 0.92)
                skeletonBar(widthFraction: 0.76)
                if mode == .explain {
                    skeletonBar(widthFraction: 0.60)
                }
            }
            .padding(.bottom, 4)
        }
    }

    private func skeletonBar(widthFraction: CGFloat) -> some View {
        GeometryReader { geo in
            RoundedRectangle(cornerRadius: 4, style: .continuous)
                .fill(palette.surfaceSubtle)
                .frame(width: max(40, geo.size.width * widthFraction), height: 9)
        }
        .frame(height: 9)
    }

    private func explainResultBody(_ result: SelectionExplainResult) -> some View {
        VStack(alignment: .leading, spacing: PlumeMetrics.space3) {
            // 1. Idiomatic Translation
            VStack(alignment: .leading, spacing: 5) {
                sectionLabel(
                    icon: "globe",
                    title: s("selection_assist.section.translation"),
                    tint: palette.accentPrimary
                )
                Text(result.translation)
                    .plumeFont(PlumeTypography.body)
                    .foregroundStyle(palette.inkPrimary)
                    .textSelection(.enabled)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .fixedSize(horizontal: false, vertical: true)
            }

            // 2. Contextual Meaning
            if !result.contextualMeaning.isEmpty {
                explainCalloutCard(
                    icon: "text.magnifyingglass",
                    title: s("selection_assist.section.context"),
                    bodyText: result.contextualMeaning,
                    style: PlumeTypography.callout,
                    titleTint: palette.accentAi,
                    textColor: palette.inkPrimary,
                    fill: palette.accentAiSoft.opacity(palette.isDark ? 0.35 : 0.45),
                    border: palette.accentAi.opacity(0.20)
                )
            }

            // 3. Key Terms
            if !result.keyTerms.isEmpty {
                VStack(alignment: .leading, spacing: 6) {
                    sectionLabel(icon: "tag", title: s("selection_assist.section.key_terms"), tint: palette.inkSecondary)
                    VStack(alignment: .leading, spacing: 5) {
                        ForEach(result.keyTerms) { item in
                            keyTermRow(item)
                        }
                    }
                }
            }

            // 4. Tone / Risk Note
            if let toneRisk = result.toneOrRiskNote, !toneRisk.isEmpty {
                explainCalloutCard(
                    icon: "exclamationmark.triangle",
                    title: s("selection_assist.section.tone_risk"),
                    bodyText: toneRisk,
                    style: PlumeTypography.caption,
                    titleTint: palette.accentWarning,
                    textColor: palette.inkPrimary,
                    fill: palette.accentWarningSoft.opacity(palette.isDark ? 0.55 : 0.72),
                    border: palette.accentWarning.opacity(0.26)
                )
            }

            // 5. Suggested Reply Angle
            if let replyAngle = result.suggestedReplyAngle, !replyAngle.isEmpty {
                explainCalloutCard(
                    icon: "arrowshape.turn.up.left",
                    title: s("selection_assist.section.reply_angle"),
                    bodyText: replyAngle,
                    style: PlumeTypography.caption,
                    titleTint: palette.accentPrimary,
                    textColor: palette.inkSecondary,
                    fill: palette.surfaceSubtle,
                    border: palette.borderSubtle
                )
            }
        }
    }

    private func explainCalloutCard(
        icon: String,
        title: String,
        bodyText: String,
        style: PlumeTextStyle,
        titleTint: Color,
        textColor: Color,
        fill: Color,
        border: Color
    ) -> some View {
        let shape = PlumeMetrics.roundedShape(PlumeMetrics.radiusSm)
        return VStack(alignment: .leading, spacing: 4.5) {
            sectionLabel(icon: icon, title: title, tint: titleTint)
            Text(bodyText)
                .plumeFont(style)
                .foregroundStyle(textColor)
                .textSelection(.enabled)
                .frame(maxWidth: .infinity, alignment: .leading)
                .fixedSize(horizontal: false, vertical: true)
        }
        .padding(.horizontal, 10)
        .padding(.vertical, 8)
        .background(shape.fill(fill))
        .overlay(shape.strokeBorder(border, lineWidth: 1))
    }

    private func sectionLabel(icon: String, title: String, tint: Color) -> some View {
        HStack(spacing: 5) {
            Image(systemName: icon)
                .font(.system(size: 10.5, weight: .semibold))
                .foregroundStyle(tint)
            Text(title)
                .plumeFont(PlumeTypography.sectionHeader)
                .foregroundStyle(tint)
        }
    }

    private func keyTermRow(_ item: SelectionTermNote) -> some View {
        let shape = PlumeMetrics.roundedShape(PlumeMetrics.radiusSm)
        return HStack(alignment: .top, spacing: 8) {
            Text(item.term)
                .plumeFont(PlumeTypography.timestamp)
                .fontWeight(.semibold)
                .foregroundStyle(palette.accentPrimary)
                .padding(.horizontal, 7)
                .padding(.vertical, 2.5)
                .background(Capsule().fill(palette.accentPrimarySoft))
                .fixedSize()

            Text(item.explanation)
                .plumeFont(PlumeTypography.caption)
                .foregroundStyle(palette.inkSecondary)
                .textSelection(.enabled)
                .frame(maxWidth: .infinity, alignment: .leading)
                .fixedSize(horizontal: false, vertical: true)
        }
        .padding(.horizontal, 8)
        .padding(.vertical, 6)
        .background(shape.fill(palette.surfaceSubtle.opacity(0.85)))
        .overlay(shape.strokeBorder(palette.borderSubtle, lineWidth: 1))
    }

    // MARK: - AI Not Configured & Error States

    private var aiNotConfiguredView: some View {
        statusFeedbackView(
            icon: "sparkles",
            iconTint: palette.accentAi,
            title: s("selection_assist.not_configured.title"),
            message: s("selection_assist.not_configured.body"),
            buttonIcon: "gearshape",
            buttonTitle: s("selection_assist.action.open_ai_settings"),
            buttonForeground: palette.inkOnAccent,
            buttonFill: palette.accentPrimary,
            action: onOpenAiSettings
        )
    }

    private func errorStateView(message: String) -> some View {
        statusFeedbackView(
            icon: "exclamationmark.circle.fill",
            iconTint: palette.accentDanger,
            title: s("selection_assist.error.title"),
            message: message,
            buttonIcon: "arrow.clockwise",
            buttonTitle: s("selection_assist.action.retry"),
            buttonForeground: palette.accentPrimary,
            buttonFill: palette.accentPrimarySoft,
            action: onRegenerate
        )
    }

    private func statusFeedbackView(
        icon: String,
        iconTint: Color,
        title: String,
        message: String,
        buttonIcon: String,
        buttonTitle: String,
        buttonForeground: Color,
        buttonFill: Color,
        action: @escaping () -> Void
    ) -> some View {
        VStack(alignment: .leading, spacing: PlumeMetrics.space2) {
            HStack(spacing: 7) {
                Image(systemName: icon).font(.system(size: 13, weight: .semibold)).foregroundStyle(iconTint)
                Text(title).plumeFont(PlumeTypography.cardTitle).foregroundStyle(palette.inkPrimary)
            }
            Text(message)
                .plumeFont(PlumeTypography.caption)
                .foregroundStyle(palette.inkSecondary)
                .fixedSize(horizontal: false, vertical: true)
            Button(action: action) {
                HStack(spacing: 5) {
                    Image(systemName: buttonIcon).font(.system(size: 11, weight: .semibold))
                    Text(buttonTitle).plumeFont(PlumeTypography.caption).fontWeight(.semibold)
                }
                .foregroundStyle(buttonForeground)
                .padding(.horizontal, 11)
                .padding(.vertical, 5.5)
                .background(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm).fill(buttonFill))
            }
            .buttonStyle(PlumePressButtonStyle(pressedScale: 0.97))
            .focusEffectDisabled()
            .padding(.top, 2)
        }
        .padding(.vertical, 4)
    }

}
