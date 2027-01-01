import PlumeModels
import PlumeAppCore
import PlumeComposeKit
import SwiftUI

package struct ReplyTemplatesPopover: View {
    @Bindable package var store: AppStore
    package let onInsert: (ReplyTemplate) -> Void
    package let onDismiss: () -> Void

    @Environment(\.plumePalette) private var palette
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    @State private var searchQuery: String = ""
    @State private var isEditing: Bool = false
    @State private var editingTemplateId: String = ""
    @State private var draftTitle: String = ""
    @State private var draftShortcut: String = ""
    @State private var draftBody: String = ""
    @State private var isSaving: Bool = false
    @State private var hoveredTemplateId: String? = nil
    @State private var showStudioSheet: Bool = false
    @State private var studioStore = ReplyTemplatesStudioStore.shared

    private var availableTemplates: [ReplyTemplate] {
        studioStore.effectiveTemplates(
            base: store.replyTemplates,
            isDemoMode: store.isDemoMode || store.launchDemoMode || CommandLine.arguments.contains("--demo"),
            localeCode: store.effectiveLocaleCode
        )
    }

    private var userTemplateIds: Set<String> {
        Set(store.replyTemplates.map(\.id))
    }

    private var filteredTemplates: [ReplyTemplate] {
        let q = searchQuery.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        guard !q.isEmpty else { return availableTemplates }
        let strippedSlash = q.hasPrefix("/") ? String(q.dropFirst()) : q
        return availableTemplates.filter { tpl in
            tpl.title.lowercased().contains(q)
                || tpl.body.lowercased().contains(q)
                || (!tpl.shortcut.isEmpty && (
                    tpl.shortcut.lowercased().contains(strippedSlash)
                        || "/\(tpl.shortcut.lowercased())".contains(q)
                ))
        }
    }

    private var canSaveDraft: Bool {
        !isSaving
            && !draftTitle.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
            && !draftBody.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
    }


    package init(
        store: AppStore,
        onInsert: @escaping (ReplyTemplate) -> Void,
        onDismiss: @escaping () -> Void
    ) {
        self.store = store
        self.onInsert = onInsert
        self.onDismiss = onDismiss
    }
    package var body: some View {
        VStack(alignment: .leading, spacing: PlumeMetrics.space3) {
            headerBar

            if isEditing {
                editorForm
                    .transition(PlumeMotion.revealTransition(edge: .top, reduceMotion: reduceMotion))
            } else {
                searchField

                templatesList
            }
        }
        .padding(PlumeMetrics.space3 + 2)
        .frame(width: 320)
        .background(palette.surfaceCard)
        .sheet(isPresented: $showStudioSheet) {
            ReplyTemplatesStudioSheetView(store: store, studioStore: studioStore)
        }
    }

    // MARK: - Header

    private var headerBar: some View {
        HStack(spacing: PlumeMetrics.space2) {
            Image(systemName: "text.insert")
                .font(.system(size: 12, weight: .semibold))
                .foregroundStyle(palette.accentPrimary)

            Text(store.l("compose.templates.title"))
                .plumeFont(PlumeTypography.cardTitle)
                .foregroundStyle(palette.inkPrimary)

            Spacer()

            if !isEditing {
                Button {
                    showStudioSheet = true
                } label: {
                    HStack(spacing: 3) {
                        Image(systemName: "slider.horizontal.3").font(.system(size: 10, weight: .semibold))
                        Text(ReplyTemplatesStudioL10n.string("popover.manage", localeCode: store.effectiveLocaleCode))
                            .plumeFont(PlumeTypography.caption).fontWeight(.medium)
                    }
                    .foregroundStyle(palette.inkSecondary)
                    .padding(.horizontal, 7).padding(.vertical, 4)
                    .background(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm).fill(palette.surfaceSubtle))
                    .overlay(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm).strokeBorder(palette.borderSubtle, lineWidth: 1))
                }
                .buttonStyle(PlumePressButtonStyle(pressedScale: 0.96))
                .focusEffectDisabled()

                Button {
                    startCreatingNew()
                } label: {
                    HStack(spacing: 4) {
                        Image(systemName: "plus")
                            .font(.system(size: 10, weight: .bold))
                        Text(store.l("compose.templates.new"))
                            .plumeFont(PlumeTypography.caption)
                            .fontWeight(.medium)
                    }
                    .foregroundStyle(palette.accentPrimary)
                    .padding(.horizontal, 8)
                    .padding(.vertical, 4)
                    .background(
                        PlumeMetrics.roundedShape(PlumeMetrics.radiusSm)
                            .fill(palette.accentPrimarySoft)
                    )
                    .overlay(
                        PlumeMetrics.roundedShape(PlumeMetrics.radiusSm)
                            .strokeBorder(palette.accentPrimary.opacity(0.28), lineWidth: 1)
                    )
                }
                .buttonStyle(PlumePressButtonStyle(pressedScale: 0.96))
                .focusEffectDisabled()
            }
        }
    }

    // MARK: - Search

    private var searchField: some View {
        let shape = PlumeMetrics.roundedShape(PlumeMetrics.radiusSm)
        return HStack(spacing: 6) {
            Image(systemName: "magnifyingglass")
                .font(.system(size: 11, weight: .medium))
                .foregroundStyle(palette.inkTertiary)

            TextField(store.l("compose.templates.search_placeholder"), text: $searchQuery)
                .textFieldStyle(.plain)
                .plumeFont(PlumeTypography.caption)
                .foregroundStyle(palette.inkPrimary)

            if !searchQuery.isEmpty {
                Button {
                    searchQuery = ""
                } label: {
                    Image(systemName: "xmark.circle.fill")
                        .font(.system(size: 11))
                        .foregroundStyle(palette.inkTertiary)
                }
                .buttonStyle(.plain)
                .focusEffectDisabled()
            }
        }
        .padding(.horizontal, 8)
        .padding(.vertical, 6)
        .background(shape.fill(palette.surfaceSubtle))
        .overlay(shape.strokeBorder(palette.borderSubtle, lineWidth: 1))
    }

    // MARK: - Templates List

    private var templatesList: some View {
        Group {
            if filteredTemplates.isEmpty {
                VStack(spacing: 6) {
                    Text(store.l("compose.templates.empty"))
                        .plumeFont(PlumeTypography.caption)
                        .foregroundStyle(palette.inkTertiary)
                }
                .frame(maxWidth: .infinity)
                .padding(.vertical, PlumeMetrics.space5)
            } else {
                ScrollView(.vertical, showsIndicators: true) {
                    VStack(spacing: 4) {
                        ForEach(filteredTemplates) { tpl in
                            templateRow(tpl)
                        }
                    }
                }
                .frame(maxHeight: 270)
            }
        }
    }

    private func templateRow(_ tpl: ReplyTemplate) -> some View {
        let isHovered = hoveredTemplateId == tpl.id
        let rowShape = PlumeMetrics.roundedShape(PlumeMetrics.radiusSm)
        let normShortcut = ReplyTemplateRenderer.normalizeShortcut(tpl.shortcut)

        return HStack(alignment: .top, spacing: 6) {
            Button {
                onInsert(tpl)
                onDismiss()
            } label: {
                VStack(alignment: .leading, spacing: 3) {
                    HStack(alignment: .center, spacing: 6) {
                        Text(tpl.title)
                            .plumeFont(PlumeTypography.caption)
                            .fontWeight(.semibold)
                            .foregroundStyle(palette.inkPrimary)
                            .lineLimit(1)

                        if !normShortcut.isEmpty {
                            Text("/\(normShortcut)")
                                .font(.system(size: 10, weight: .semibold, design: .monospaced))
                                .foregroundStyle(palette.accentPrimary)
                                .padding(.horizontal, 5)
                                .padding(.vertical, 1)
                                .background(
                                    PlumeMetrics.roundedShape(PlumeMetrics.radiusXs)
                                        .fill(palette.accentPrimarySoft)
                                )
                        }

                        Spacer(minLength: 0)
                    }

                    Text(tpl.body)
                        .plumeFont(PlumeTypography.timestamp)
                        .foregroundStyle(palette.inkSecondary)
                        .lineLimit(2)
                        .multilineTextAlignment(.leading)
                        .frame(maxWidth: .infinity, alignment: .leading)
                }
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .focusEffectDisabled()

            if userTemplateIds.contains(tpl.id) {
                HStack(spacing: 2) {
                    Button {
                        startEditing(tpl)
                    } label: {
                        Image(systemName: "pencil")
                            .font(.system(size: 10.5, weight: .medium))
                            .foregroundStyle(palette.inkSecondary)
                            .frame(width: 22, height: 22)
                            .contentShape(Rectangle())
                    }
                    .buttonStyle(PlumePressButtonStyle(pressedScale: 0.90))
                    .focusEffectDisabled()

                    Button {
                        Task { await store.deleteReplyTemplate(id: tpl.id) }
                    } label: {
                        Image(systemName: "trash")
                            .font(.system(size: 10.5, weight: .medium))
                            .foregroundStyle(palette.accentDanger.opacity(0.85))
                            .frame(width: 22, height: 22)
                            .contentShape(Rectangle())
                    }
                    .buttonStyle(PlumePressButtonStyle(pressedScale: 0.90))
                    .focusEffectDisabled()
                    .help(store.l("action.delete"))
                    .accessibilityLabel(store.l("action.delete"))
                }
                .opacity(isHovered ? 1.0 : 0.45)
            }
        }
        .padding(.horizontal, 9)
        .padding(.vertical, 7)
        .background(
            rowShape.fill(isHovered ? palette.surfaceHover : palette.surfaceSubtle.opacity(0.65))
        )
        .overlay(
            rowShape.strokeBorder(
                isHovered ? palette.borderStrong.opacity(0.7) : palette.borderSubtle,
                lineWidth: 1
            )
        )
        .onHover { hovering in
            PlumeMotion.perform(PlumeMotion.hover, reduceMotion: reduceMotion) {
                hoveredTemplateId = hovering ? tpl.id : (hoveredTemplateId == tpl.id ? nil : hoveredTemplateId)
            }
        }
    }

    // MARK: - Inline Create / Edit Form

    private var editorForm: some View {
        let fieldShape = PlumeMetrics.roundedShape(PlumeMetrics.radiusSm)
        return VStack(alignment: .leading, spacing: PlumeMetrics.space2) {
            TextField(store.l("compose.templates.editor.title_placeholder"), text: $draftTitle)
                .textFieldStyle(.plain)
                .plumeFont(PlumeTypography.caption)
                .foregroundStyle(palette.inkPrimary)
                .padding(.horizontal, 8)
                .padding(.vertical, 6)
                .background(fieldShape.fill(palette.surfaceSubtle))
                .overlay(fieldShape.strokeBorder(palette.borderSubtle, lineWidth: 1))

            HStack(spacing: 4) {
                Text("/")
                    .font(.system(size: 12, weight: .semibold, design: .monospaced))
                    .foregroundStyle(palette.inkTertiary)
                TextField(store.l("compose.templates.editor.shortcut_placeholder"), text: $draftShortcut)
                    .textFieldStyle(.plain)
                    .font(.system(size: 12, design: .monospaced))
                    .foregroundStyle(palette.inkPrimary)
            }
            .padding(.horizontal, 8)
            .padding(.vertical, 6)
            .background(fieldShape.fill(palette.surfaceSubtle))
            .overlay(fieldShape.strokeBorder(palette.borderSubtle, lineWidth: 1))

            ZStack(alignment: .topLeading) {
                if draftBody.isEmpty {
                    Text(store.l("compose.templates.editor.body_placeholder"))
                        .plumeFont(PlumeTypography.timestamp)
                        .foregroundStyle(palette.inkTertiary)
                        .padding(.horizontal, 8)
                        .padding(.vertical, 7)
                        .allowsHitTesting(false)
                }

                TextEditor(text: $draftBody)
                    .plumeFont(PlumeTypography.caption)
                    .foregroundStyle(palette.inkPrimary)
                    .scrollContentBackground(.hidden)
                    .padding(.horizontal, 4)
                    .padding(.vertical, 4)
            }
            .frame(height: 100)
            .background(fieldShape.fill(palette.surfaceSubtle))
            .overlay(fieldShape.strokeBorder(palette.borderSubtle, lineWidth: 1))

            HStack(spacing: PlumeMetrics.space2) {
                Button {
                    PlumeMotion.perform(PlumeMotion.snappy, reduceMotion: reduceMotion) {
                        isEditing = false
                    }
                } label: {
                    Text(store.l("action.cancel"))
                        .plumeFont(PlumeTypography.caption)
                        .fontWeight(.medium)
                        .foregroundStyle(palette.inkSecondary)
                        .padding(.horizontal, 10)
                        .padding(.vertical, 5)
                        .background(fieldShape.fill(palette.surfaceSubtle))
                        .overlay(fieldShape.strokeBorder(palette.borderSubtle, lineWidth: 1))
                }
                .buttonStyle(PlumePressButtonStyle())
                .focusEffectDisabled()

                Spacer()

                Button {
                    saveDraft()
                } label: {
                    Text(store.l("compose.templates.editor.save"))
                        .plumeFont(PlumeTypography.caption)
                        .fontWeight(.semibold)
                        .foregroundStyle(palette.inkOnAccent)
                        .padding(.horizontal, 12)
                        .padding(.vertical, 5)
                        .background(
                            fieldShape.fill(
                                canSaveDraft
                                    ? palette.accentPrimary
                                    : palette.accentPrimary.opacity(0.45)
                            )
                        )
                }
                .buttonStyle(PlumePressButtonStyle())
                .focusEffectDisabled()
                .disabled(!canSaveDraft)
            }
            .padding(.top, 2)
        }
    }

    // MARK: - Form Actions

    private func startCreatingNew() {
        editingTemplateId = ""
        draftTitle = ""
        draftShortcut = ""
        draftBody = ""
        PlumeMotion.perform(PlumeMotion.snappy, reduceMotion: reduceMotion) {
            isEditing = true
        }
    }

    private func startEditing(_ tpl: ReplyTemplate) {
        editingTemplateId = tpl.id
        draftTitle = tpl.title
        draftShortcut = tpl.shortcut
        draftBody = tpl.body
        PlumeMotion.perform(PlumeMotion.snappy, reduceMotion: reduceMotion) {
            isEditing = true
        }
    }

    private func saveDraft() {
        guard canSaveDraft else { return }
        isSaving = true
        Task {
            let saved = await store.saveReplyTemplate(
                id: editingTemplateId,
                title: draftTitle,
                shortcut: draftShortcut,
                body: draftBody
            )
            isSaving = false
            if saved != nil {
                PlumeMotion.perform(PlumeMotion.snappy, reduceMotion: reduceMotion) {
                    isEditing = false
                }
            }
        }
    }
}
