import PlumeModels
import PlumeAppCore
import PlumeTriageKit
import SwiftUI

package func plumeSavedViewTintColor(for color: String, palette: PlumePalette) -> Color {
    switch color.lowercased() {
    case "indigo": palette.accentPrimary
    case "blue": .blue
    case "teal": palette.accentOtp
    case "purple": palette.accentAi
    case "amber": palette.accentStar
    case "green": palette.accentSuccess
    default: palette.accentPrimary
    }
}

package struct SavedViewEditorSheet: View {
    @Bindable package var store: AppStore
    package let originalSavedSearch: SavedSearch

    @Environment(\.dismiss) private var dismiss
    @Environment(\.openSettings) var openSettings
    @Environment(\.plumePalette) var palette
    @Environment(\.accessibilityReduceMotion) var reduceMotion

    @State var draft: SavedViewFormDraft
    @State private var isSaving: Bool = false
    @State private var showValidationHint: Bool = false

    @State var showAiArchitect: Bool
    @State var aiPromptText: String = ""
    @State var aiIncludeCrossLanguage: Bool = true
    @State var aiProposal: SavedViewAiProposal? = nil
    @State var isRunningAiArchitect: Bool = false
    @State var aiErrorMessage: String? = nil
    @State var undoDraftSnapshot: SavedViewFormDraft? = nil
    @State var aiArchitectTask: Task<Void, Never>? = nil

    package init(store: AppStore, savedSearch: SavedSearch) {
        self.store = store
        self.originalSavedSearch = savedSearch
        self._draft = State(initialValue: SavedViewFormDraft(from: savedSearch))
        self._showAiArchitect = State(initialValue: savedSearch.id.isEmpty)
    }

    var localeCode: String {
        store.effectiveLocaleCode
    }

    var selectedTint: Color {
        plumeSavedViewTintColor(for: draft.color, palette: palette)
    }

    private var isEditingExisting: Bool {
        !originalSavedSearch.id.isEmpty
    }

    var matchPreview: SavedViewMatchPreview {
        SavedViewQueryBuilderEngine.evaluateLocalMatches(
            query: draft.parsedQuery,
            messages: store.messages,
            sampleLimit: 2
        )
    }

    package var body: some View {
        VStack(spacing: 0) {
            sheetHeader

            Rectangle()
                .fill(palette.borderSubtle)
                .frame(height: 1)

            ScrollView(.vertical) {
                VStack(alignment: .leading, spacing: PlumeMetrics.space3) {
                    if showAiArchitect {
                        aiArchitectSection
                    }
                    nameSection
                    SavedViewQueryBuilderView(
                        draft: $draft,
                        localeCode: localeCode,
                        selectedTint: selectedTint
                    )
                    querySection
                    livePreviewSection
                    SavedViewMatchPreviewBanner(
                        preview: matchPreview,
                        localeCode: localeCode,
                        selectedTint: selectedTint
                    )
                    queryExplainerSection
                    iconPickerSection
                    colorPickerSection

                    if showValidationHint && !draft.isValid {
                        Text(SearchHistoryL10n.string("saved_views.editor.validation_empty", localeCode: localeCode))
                            .plumeFont(PlumeTypography.caption)
                            .foregroundStyle(palette.accentDanger)
                    }
                }
                .padding(PlumeMetrics.space4)
            }
            .frame(maxHeight: 580)

            Rectangle()
                .fill(palette.borderSubtle)
                .frame(height: 1)

            sheetFooter
        }
        .frame(width: 512)
        .background(palette.canvasDetail)
        .onDisappear {
            aiArchitectTask?.cancel()
            aiArchitectTask = nil
        }
    }

    private var sheetHeader: some View {
        HStack(spacing: PlumeMetrics.space2) {
            Image(systemName: draft.icon.isEmpty ? "bookmark.fill" : draft.icon)
                .font(.system(size: 13, weight: .semibold))
                .foregroundStyle(selectedTint)
                .frame(width: 26, height: 26)
                .background(
                    PlumeMetrics.roundedShape(PlumeMetrics.radiusSm)
                        .fill(selectedTint.opacity(palette.isDark ? 0.22 : 0.14))
                )

            Text(
                SearchHistoryL10n.string(
                    isEditingExisting ? "saved_views.editor.title_edit" : "saved_views.editor.title_new",
                    localeCode: localeCode
                )
            )
            .plumeFont(PlumeTypography.cardTitle)
            .foregroundStyle(palette.inkPrimary)

            Spacer()

            aiArchitectHeaderControls

            PlumeIconButton(systemImage: "xmark", size: 24, iconSize: 10.5) {
                dismiss()
            }
            .focusEffectDisabled()
        }
        .padding(.horizontal, PlumeMetrics.space4)
        .padding(.vertical, PlumeMetrics.space3)
    }

    private var nameSection: some View {
        VStack(alignment: .leading, spacing: 5) {
            Text(SearchHistoryL10n.string("saved_views.editor.name_label", localeCode: localeCode))
                .plumeFont(PlumeTypography.caption)
                .fontWeight(.medium)
                .foregroundStyle(palette.inkSecondary)

            TextField(
                SearchHistoryL10n.string("saved_views.editor.name_placeholder", localeCode: localeCode),
                text: $draft.name
            )
            .textFieldStyle(.plain)
            .plumeFont(PlumeTypography.callout)
            .foregroundStyle(palette.inkPrimary)
            .padding(.horizontal, 10)
            .padding(.vertical, 7)
            .background(
                PlumeMetrics.roundedShape(PlumeMetrics.radiusSm)
                    .fill(palette.surfaceCard)
            )
            .overlay(
                PlumeMetrics.roundedShape(PlumeMetrics.radiusSm)
                    .strokeBorder(palette.borderSubtle, lineWidth: 1)
            )
            .onSubmit {
                submitIfValid()
            }
        }
    }

    private var querySection: some View {
        VStack(alignment: .leading, spacing: 5) {
            Text(SearchHistoryL10n.string("saved_views.editor.query_label", localeCode: localeCode))
                .plumeFont(PlumeTypography.caption)
                .fontWeight(.medium)
                .foregroundStyle(palette.inkSecondary)

            TextField(
                SearchHistoryL10n.string("saved_views.editor.query_placeholder", localeCode: localeCode),
                text: $draft.query
            )
            .textFieldStyle(.plain)
            .font(.system(size: 12, weight: .regular, design: .monospaced))
            .foregroundStyle(palette.inkPrimary)
            .padding(.horizontal, 10)
            .padding(.vertical, 7)
            .background(
                PlumeMetrics.roundedShape(PlumeMetrics.radiusSm)
                    .fill(palette.surfaceCard)
            )
            .overlay(
                PlumeMetrics.roundedShape(PlumeMetrics.radiusSm)
                    .strokeBorder(palette.borderSubtle, lineWidth: 1)
            )
            .onSubmit {
                submitIfValid()
            }
        }
    }

    private var livePreviewSection: some View {
        let chips = draft.parsedChips
        let terms = draft.parsedQuery.textTerms

        return VStack(alignment: .leading, spacing: 6) {
            Text(SearchHistoryL10n.string("saved_views.editor.preview_label", localeCode: localeCode))
                .plumeFont(PlumeTypography.timestamp)
                .foregroundStyle(palette.inkTertiary)

            Group {
                if chips.isEmpty && terms.isEmpty {
                    Text(SearchHistoryL10n.string("saved_views.editor.preview_empty", localeCode: localeCode))
                        .plumeFont(PlumeTypography.caption)
                        .foregroundStyle(palette.inkTertiary)
                        .frame(maxWidth: .infinity, alignment: .leading)
                } else {
                    PlumeFlowLayout(horizontalSpacing: 5, verticalSpacing: 5) {
                        ForEach(chips) { chip in
                            removablePreviewChip(chip)
                        }
                        if !terms.isEmpty {
                            keywordPreviewPill(terms.joined(separator: " "))
                        }
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                }
            }
            .padding(8)
            .background(
                PlumeMetrics.roundedShape(PlumeMetrics.radiusSm)
                    .fill(palette.surfaceSubtle)
            )
            .overlay(
                PlumeMetrics.roundedShape(PlumeMetrics.radiusSm)
                    .strokeBorder(palette.borderSubtle, lineWidth: 0.75)
            )
        }
    }

    private func removablePreviewChip(_ chip: SearchFilterChip) -> some View {
        let accountName = chip.kind == .account ? store.accountDisplayName(forSearchToken: chip.value) : nil
        let label = chip.localizedLabel(localeCode: localeCode, accountDisplayName: accountName)
        let accent = chip.kind == .muted ? palette.accentWarning : selectedTint

        return HStack(spacing: 4) {
            Image(systemName: chip.systemImage)
                .font(.system(size: 9.5, weight: .semibold))
                .foregroundStyle(accent)
            Text(label)
                .plumeFont(PlumeTypography.caption)
                .fontWeight(.medium)
                .foregroundStyle(palette.inkPrimary)
                .lineLimit(1)

            Button {
                PlumeMotion.perform(PlumeMotion.snappy, reduceMotion: reduceMotion) {
                    draft.query = SavedViewQueryBuilderEngine.removeChip(chip, from: draft.query)
                }
            } label: {
                Image(systemName: "xmark")
                    .font(.system(size: 8, weight: .bold))
                    .foregroundStyle(palette.inkSecondary)
                    .frame(width: 14, height: 14)
                    .contentShape(Circle())
            }
            .buttonStyle(PlumePressButtonStyle())
            .focusEffectDisabled()
            .help(SavedViewQueryBuilderL10n.string("builder.chip.remove_help", localeCode: localeCode))
            .accessibilityLabel(SavedViewQueryBuilderL10n.string("builder.chip.remove_help", localeCode: localeCode))
        }
        .padding(.leading, 8)
        .padding(.trailing, 5)
        .padding(.vertical, 3)
        .background(
            Capsule().fill(
                chip.kind == .muted
                    ? palette.accentWarningSoft
                    : accent.opacity(palette.isDark ? 0.18 : 0.11)
            )
        )
        .overlay(
            Capsule().strokeBorder(accent.opacity(palette.isDark ? 0.36 : 0.24), lineWidth: 0.75)
        )
    }

    private func keywordPreviewPill(_ text: String) -> some View {
        let label = SearchHistoryL10n.format("saved_views.editor.preview_keywords", localeCode: localeCode, text)
        return HStack(spacing: 4) {
            Image(systemName: "magnifyingglass")
                .font(.system(size: 9.5, weight: .medium))
                .foregroundStyle(palette.inkSecondary)
            Text(label)
                .plumeFont(PlumeTypography.caption)
                .foregroundStyle(palette.inkSecondary)
                .lineLimit(1)
        }
        .padding(.horizontal, 8)
        .padding(.vertical, 3)
        .background(Capsule().fill(palette.surfaceCard))
        .overlay(Capsule().strokeBorder(palette.borderSubtle, lineWidth: 0.75))
    }

    private var iconPickerSection: some View {
        VStack(alignment: .leading, spacing: 5) {
            Text(SearchHistoryL10n.string("saved_views.editor.icon_label", localeCode: localeCode))
                .plumeFont(PlumeTypography.timestamp)
                .foregroundStyle(palette.inkTertiary)

            LazyVGrid(
                columns: Array(repeating: GridItem(.flexible(), spacing: 6), count: 5),
                spacing: 6
            ) {
                ForEach(SavedViewQueryBuilderEngine.editorIconOptions, id: \.self) { iconName in
                    let isPicked = draft.icon == iconName
                    Button {
                        PlumeMotion.perform(PlumeMotion.snappy, reduceMotion: reduceMotion) {
                            draft.icon = iconName
                        }
                    } label: {
                        Image(systemName: iconName)
                            .font(.system(size: 13, weight: isPicked ? .semibold : .regular))
                            .foregroundStyle(isPicked ? selectedTint : palette.inkSecondary)
                            .frame(maxWidth: .infinity)
                            .frame(height: 30)
                            .background(
                                PlumeMetrics.roundedShape(PlumeMetrics.radiusSm)
                                    .fill(
                                        isPicked
                                            ? selectedTint.opacity(palette.isDark ? 0.22 : 0.14)
                                            : palette.surfaceSubtle
                                    )
                            )
                            .overlay(
                                PlumeMetrics.roundedShape(PlumeMetrics.radiusSm)
                                    .strokeBorder(
                                        isPicked
                                            ? selectedTint.opacity(palette.isDark ? 0.55 : 0.42)
                                            : palette.borderSubtle,
                                        lineWidth: isPicked ? 1.25 : 0.75
                                    )
                            )
                    }
                    .buttonStyle(PlumePressButtonStyle())
                    .focusEffectDisabled()
                }
            }
        }
    }

    private var colorPickerSection: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(SearchHistoryL10n.string("saved_views.editor.color_label", localeCode: localeCode))
                .plumeFont(PlumeTypography.timestamp)
                .foregroundStyle(palette.inkTertiary)

            HStack(spacing: 12) {
                ForEach(SavedViewFormDraft.colorOptions, id: \.self) { colorToken in
                    let dotColor = plumeSavedViewTintColor(for: colorToken, palette: palette)
                    let isPicked = draft.color == colorToken
                    Button {
                        PlumeMotion.perform(PlumeMotion.snappy, reduceMotion: reduceMotion) {
                            draft.color = colorToken
                        }
                    } label: {
                        ZStack {
                            Circle()
                                .fill(dotColor)
                                .frame(width: 18, height: 18)
                            if isPicked {
                                Circle()
                                    .strokeBorder(dotColor, lineWidth: 1.75)
                                    .frame(width: 24, height: 24)
                            }
                        }
                        .frame(width: 24, height: 24)
                        .contentShape(Circle())
                    }
                    .buttonStyle(PlumePressButtonStyle())
                    .focusEffectDisabled()
                }
                Spacer(minLength: 0)
            }
        }
    }

    private var sheetFooter: some View {
        HStack(spacing: PlumeMetrics.space2) {
            Spacer()

            Button {
                dismiss()
            } label: {
                Text(SearchHistoryL10n.string("saved_views.editor.cancel", localeCode: localeCode))
                    .plumeFont(PlumeTypography.callout)
                    .fontWeight(.medium)
                    .foregroundStyle(palette.inkSecondary)
                    .padding(.horizontal, 12)
                    .padding(.vertical, 6)
                    .background(
                        PlumeMetrics.roundedShape(PlumeMetrics.radiusSm)
                            .fill(palette.surfaceSubtle)
                    )
                    .overlay(
                        PlumeMetrics.roundedShape(PlumeMetrics.radiusSm)
                            .strokeBorder(palette.borderSubtle, lineWidth: 0.75)
                    )
            }
            .buttonStyle(PlumePressButtonStyle())
            .focusEffectDisabled()
            .keyboardShortcut(.cancelAction)

            Button {
                submitIfValid()
            } label: {
                HStack(spacing: 6) {
                    if isSaving {
                        ProgressView()
                            .controlSize(.small)
                            .scaleEffect(0.68)
                    }
                    Text(SearchHistoryL10n.string("saved_views.editor.save", localeCode: localeCode))
                        .plumeFont(PlumeTypography.callout)
                        .fontWeight(.semibold)
                }
                .foregroundStyle(.white)
                .padding(.horizontal, 14)
                .padding(.vertical, 6)
                .background(
                    PlumeMetrics.roundedShape(PlumeMetrics.radiusSm)
                        .fill(draft.isValid && !isSaving ? palette.accentPrimary : palette.accentPrimary.opacity(0.45))
                )
            }
            .buttonStyle(PlumePressButtonStyle())
            .focusEffectDisabled()
            .disabled(isSaving)
            .keyboardShortcut(.defaultAction)
        }
        .padding(.horizontal, PlumeMetrics.space4)
        .padding(.vertical, PlumeMetrics.space3)
    }

    private func submitIfValid() {
        guard !isSaving else { return }
        guard let sanitized = draft.sanitizedSavedSearch(
            position: originalSavedSearch.position,
            createdAtTs: originalSavedSearch.createdAtTs,
            updatedAtTs: originalSavedSearch.updatedAtTs
        ) else {
            showValidationHint = true
            return
        }
        showValidationHint = false
        isSaving = true
        Task {
            let ok = await store.updateSavedSearchView(sanitized)
            isSaving = false
            if ok {
                dismiss()
            }
        }
    }
}
