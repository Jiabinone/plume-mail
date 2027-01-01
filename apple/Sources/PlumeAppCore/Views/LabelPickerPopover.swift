import PlumeModels
import PlumeTriageKit
import SwiftUI

// MARK: - Label Color Mapping

/// Maps a `MailLabel.presetColors` token to an Atelier-harmonized SwiftUI `Color`
/// calibrated for both Light and Dark palettes.
package func plumeLabelColor(_ colorName: String, palette: PlumePalette) -> Color {
    switch colorName.trimmingCharacters(in: .whitespacesAndNewlines).lowercased() {
    case "indigo":
        return palette.accentPrimary
    case "blue":
        return palette.isDark
            ? Color(red: 0.376, green: 0.647, blue: 0.980) // #60A5FA
            : Color(red: 0.145, green: 0.388, blue: 0.922) // #2563EB
    case "teal":
        return palette.accentOtp
    case "green":
        return palette.accentSuccess
    case "amber":
        return palette.accentStar
    case "orange":
        return palette.accentWarning
    case "pink":
        return palette.isDark
            ? Color(red: 0.957, green: 0.447, blue: 0.714) // #F472B6
            : Color(red: 0.859, green: 0.153, blue: 0.467) // #DB2777
    case "purple":
        return palette.accentAi
    case "red":
        return palette.accentDanger
    case "slate":
        return palette.isDark
            ? Color(red: 0.580, green: 0.639, blue: 0.722) // #94A3B8
            : Color(red: 0.392, green: 0.455, blue: 0.545) // #64748B
    default:
        return palette.accentPrimary
    }
}

// MARK: - Reusable Label Pill

package struct MailLabelPillView: View {
    package let label: MailLabel
    package var compact: Bool = false

    @Environment(\.plumePalette) private var palette


    package init(
        label: MailLabel,
        compact: Bool = false
    ) {
        self.label = label
        self.compact = compact
    }
    package var body: some View {
        let tint = plumeLabelColor(label.color, palette: palette)
        HStack(spacing: compact ? 4 : 5) {
            Circle()
                .fill(tint)
                .frame(width: 6, height: 6)
            Text(label.name)
                .font(.system(size: compact ? 10.5 : 11, weight: .medium, design: .default))
                .foregroundStyle(palette.inkPrimary)
                .lineLimit(1)
                .truncationMode(.tail)
        }
        .padding(.horizontal, compact ? 6 : 7.5)
        .padding(.vertical, compact ? 1.5 : 2.5)
        .background(
            Capsule().fill(tint.opacity(palette.isDark ? 0.18 : 0.11))
        )
        .overlay(
            Capsule().strokeBorder(
                tint.opacity(palette.isDark ? 0.34 : 0.22),
                lineWidth: 0.75
            )
        )
        .frame(maxWidth: compact ? 104 : 160, alignment: .leading)
        .fixedSize(horizontal: true, vertical: true)
    }
}

// MARK: - Reusable Label Picker Popover

package struct LabelPickerPopover: View {
    @Bindable package var store: AppStore
    package let messageIds: [String]
    package let currentLabelIds: Set<String>
    package var isBulkMode: Bool = false
    package let onDismiss: () -> Void

    @Environment(\.plumePalette) private var palette
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.openSettings) private var openSettings

    @State private var searchText: String = ""
    @State private var isShowingForm: Bool = false
    @State private var editingLabel: MailLabel? = nil
    @State private var nameDraft: String = ""
    @State private var colorDraft: String = "indigo"
    @State private var isSaving: Bool = false
    @State private var hoveredLabelId: String? = nil

    private var filteredLabels: [MailLabel] {
        let trimmed = searchText.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return store.labels }
        return store.labels.filter { $0.name.localizedCaseInsensitiveContains(trimmed) }
    }

    private var liveAssignedLabelIds: Set<String> {
        guard !isBulkMode, messageIds.count == 1, let msgId = messageIds.first else {
            return currentLabelIds
        }
        if let msg = store.messages.first(where: { $0.id == msgId }) {
            return Set(msg.labels.map(\.id))
        }
        if let detail = store.selectedDetail, detail.summary.id == msgId {
            return Set(detail.summary.labels.map(\.id))
        }
        return currentLabelIds
    }

    private var canSaveForm: Bool {
        MailLabel.isValidName(nameDraft) && !isSaving
    }


    package init(
        store: AppStore,
        messageIds: [String],
        currentLabelIds: Set<String>,
        isBulkMode: Bool = false,
        onDismiss: @escaping () -> Void
    ) {
        self.store = store
        self.messageIds = messageIds
        self.currentLabelIds = currentLabelIds
        self.isBulkMode = isBulkMode
        self.onDismiss = onDismiss
    }
    package var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            headerRow

            if isShowingForm {
                inlineForm
                    .transition(PlumeMotion.revealTransition(edge: .top, reduceMotion: reduceMotion))
            }

            if !store.labels.isEmpty {
                searchField
            }

            labelListSection

            Divider().opacity(0.6)
            Button {
                onDismiss()
                store.selectedSettingsTab = .rules
                store.openLabelManagerStudio()
                openSettings()
            } label: {
                HStack(spacing: 6) {
                    Image(systemName: "slider.horizontal.3").font(.system(size: 10.5, weight: .semibold))
                    Text(LabelManagerL10n.string("labels.manager.open_button", localeCode: store.effectiveLocaleCode))
                        .plumeFont(PlumeTypography.caption).fontWeight(.medium)
                    Spacer(minLength: 0)
                    Image(systemName: "arrow.up.right").font(.system(size: 9.5, weight: .semibold)).foregroundStyle(palette.inkTertiary)
                }
                .foregroundStyle(palette.inkSecondary)
                .padding(.horizontal, 6).padding(.vertical, 3)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .focusEffectDisabled()
        }
        .padding(12)
        .frame(width: 276)
        .background(palette.surfaceCard)
        .onAppear {
            if messageIds.isEmpty && store.labels.isEmpty {
                isShowingForm = true
            }
        }
    }

    // MARK: - Header

    private var headerRow: some View {
        HStack(spacing: 6) {
            Image(systemName: "tag")
                .font(.system(size: 11.5, weight: .semibold))
                .foregroundStyle(palette.accentPrimary)

            Text(
                isBulkMode
                    ? store.lf("labels.picker.bulk_title", Int64(messageIds.count))
                    : store.l("labels.picker.title")
            )
                .plumeFont(PlumeTypography.cardTitle)
                .foregroundStyle(palette.inkPrimary)
                .lineLimit(1)

            Spacer(minLength: 4)

            Button {
                PlumeMotion.perform(PlumeMotion.snappy, reduceMotion: reduceMotion) {
                    if isShowingForm && editingLabel == nil {
                        isShowingForm = false
                    } else {
                        editingLabel = nil
                        nameDraft = ""
                        colorDraft = "indigo"
                        isShowingForm = true
                    }
                }
            } label: {
                HStack(spacing: 3.5) {
                    Image(systemName: isShowingForm && editingLabel == nil ? "xmark" : "plus")
                        .font(.system(size: 9.5, weight: .semibold))
                    Text(store.l("labels.picker.new"))
                        .plumeFont(PlumeTypography.caption)
                        .fontWeight(.medium)
                        .lineLimit(1)
                }
                .foregroundStyle(palette.accentPrimary)
                .padding(.horizontal, 7.5)
                .padding(.vertical, 3)
                .background(Capsule().fill(palette.accentPrimarySoft))
                .overlay(
                    Capsule().strokeBorder(
                        palette.accentPrimary.opacity(palette.isDark ? 0.34 : 0.22),
                        lineWidth: 0.75
                    )
                )
            }
            .buttonStyle(PlumePressButtonStyle())
            .focusEffectDisabled()
        }
    }

    // MARK: - Search Field

    private var searchField: some View {
        HStack(spacing: 6) {
            Image(systemName: "magnifyingglass")
                .font(.system(size: 11, weight: .medium))
                .foregroundStyle(palette.inkTertiary)

            TextField(store.l("labels.picker.search"), text: $searchText)
                .textFieldStyle(.plain)
                .plumeFont(PlumeTypography.caption)
                .foregroundStyle(palette.inkPrimary)

            if !searchText.isEmpty {
                Button {
                    searchText = ""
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
        .padding(.vertical, 5)
        .background(
            PlumeMetrics.roundedShape(PlumeMetrics.radiusSm)
                .fill(palette.surfaceSubtle)
        )
        .overlay(
            PlumeMetrics.roundedShape(PlumeMetrics.radiusSm)
                .strokeBorder(palette.borderSubtle, lineWidth: 0.75)
        )
    }

    // MARK: - Inline Create / Edit Form

    private var inlineForm: some View {
        VStack(alignment: .leading, spacing: 8) {
            TextField(store.l("labels.picker.name_placeholder"), text: $nameDraft)
                .textFieldStyle(.roundedBorder)
                .plumeFont(PlumeTypography.callout)
                .onSubmit {
                    if canSaveForm {
                        submitForm()
                    }
                }

            LazyVGrid(
                columns: Array(repeating: GridItem(.flexible(), spacing: 6), count: 5),
                spacing: 6
            ) {
                ForEach(MailLabel.presetColors, id: \.self) { colorKey in
                    let isPicked = colorDraft == colorKey
                    let swatch = plumeLabelColor(colorKey, palette: palette)
                    Button {
                        PlumeMotion.perform(PlumeMotion.snappy, reduceMotion: reduceMotion) {
                            colorDraft = colorKey
                        }
                    } label: {
                        ZStack {
                            Circle()
                                .fill(swatch)
                                .frame(width: 16, height: 16)
                            if isPicked {
                                Circle()
                                    .strokeBorder(palette.inkPrimary, lineWidth: 1.75)
                                    .frame(width: 22, height: 22)
                            }
                        }
                        .frame(maxWidth: .infinity)
                        .frame(height: 24)
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(PlumePressButtonStyle())
                    .focusEffectDisabled()
                    .accessibilityLabel(colorKey)
                }
            }

            HStack(spacing: 6) {
                Spacer(minLength: 0)

                Button {
                    PlumeMotion.perform(PlumeMotion.snappy, reduceMotion: reduceMotion) {
                        isShowingForm = false
                        editingLabel = nil
                    }
                } label: {
                    Text(store.l("action.cancel"))
                        .plumeFont(PlumeTypography.caption)
                        .fontWeight(.medium)
                        .foregroundStyle(palette.inkSecondary)
                        .padding(.horizontal, 9)
                        .padding(.vertical, 4)
                        .background(
                            PlumeMetrics.roundedShape(PlumeMetrics.radiusSm)
                                .fill(palette.surfaceSubtle)
                        )
                }
                .buttonStyle(PlumePressButtonStyle())
                .focusEffectDisabled()

                Button {
                    submitForm()
                } label: {
                    HStack(spacing: 4) {
                        if isSaving {
                            ProgressView()
                                .controlSize(.small)
                                .scaleEffect(0.6)
                                .frame(width: 10, height: 10)
                        }
                        Text(store.l("labels.picker.save"))
                            .plumeFont(PlumeTypography.caption)
                            .fontWeight(.semibold)
                    }
                    .foregroundStyle(canSaveForm ? palette.inkOnAccent : palette.inkTertiary)
                    .padding(.horizontal, 10)
                    .padding(.vertical, 4)
                    .background(
                        PlumeMetrics.roundedShape(PlumeMetrics.radiusSm)
                            .fill(canSaveForm ? palette.accentPrimary : palette.surfaceSubtle)
                    )
                }
                .buttonStyle(PlumePressButtonStyle())
                .focusEffectDisabled()
                .disabled(!canSaveForm)
            }
        }
        .padding(9)
        .background(
            PlumeMetrics.roundedShape(PlumeMetrics.radiusSm + 1)
                .fill(palette.surfaceSubtle.opacity(0.65))
        )
        .overlay(
            PlumeMetrics.roundedShape(PlumeMetrics.radiusSm + 1)
                .strokeBorder(palette.borderSubtle, lineWidth: 0.75)
        )
    }

    // MARK: - Label List

    @ViewBuilder
    private var labelListSection: some View {
        if store.labels.isEmpty {
            VStack(spacing: 6) {
                Image(systemName: "tag")
                    .font(.system(size: 16, weight: .regular))
                    .foregroundStyle(palette.inkTertiary)
                Text(store.l("labels.picker.empty"))
                    .plumeFont(PlumeTypography.caption)
                    .foregroundStyle(palette.inkSecondary)
                    .multilineTextAlignment(.center)
            }
            .frame(maxWidth: .infinity)
            .padding(.vertical, 14)
        } else if filteredLabels.isEmpty {
            Text(store.l("labels.picker.empty"))
                .plumeFont(PlumeTypography.caption)
                .foregroundStyle(palette.inkTertiary)
                .frame(maxWidth: .infinity)
                .padding(.vertical, 12)
        } else {
            ScrollView(.vertical) {
                LazyVStack(alignment: .leading, spacing: 2) {
                    ForEach(filteredLabels) { label in
                        labelRow(label)
                    }
                }
            }
            .frame(maxHeight: 230)
            .scrollIndicators(.automatic)
        }
    }

    @ViewBuilder
    private func labelRow(_ label: MailLabel) -> some View {
        let isHovered = hoveredLabelId == label.id
        let isAssigned = !isBulkMode && liveAssignedLabelIds.contains(label.id)
        let tint = plumeLabelColor(label.color, palette: palette)

        HStack(spacing: 7) {
            if isBulkMode {
                HStack(spacing: 7) {
                    Circle()
                        .fill(tint)
                        .frame(width: 8, height: 8)
                    Text(label.name)
                        .plumeFont(PlumeTypography.callout)
                        .foregroundStyle(palette.inkPrimary)
                        .lineLimit(1)
                        .truncationMode(.tail)
                }
                .frame(maxWidth: .infinity, alignment: .leading)

                if isHovered {
                    rowEditDeleteButtons(for: label)
                }

                HStack(spacing: 4) {
                    Button {
                        Task {
                            await store.batchSetMessageLabels(
                                messageIds: messageIds,
                                addLabelIds: [label.id],
                                removeLabelIds: []
                            )
                        }
                    } label: {
                        Text(store.l("labels.picker.add"))
                            .font(.system(size: 10.5, weight: .semibold))
                            .foregroundStyle(palette.accentPrimary)
                            .padding(.horizontal, 6.5)
                            .padding(.vertical, 2.5)
                            .background(Capsule().fill(palette.accentPrimarySoft))
                    }
                    .buttonStyle(PlumePressButtonStyle())
                    .focusEffectDisabled()

                    Button {
                        Task {
                            await store.batchSetMessageLabels(
                                messageIds: messageIds,
                                addLabelIds: [],
                                removeLabelIds: [label.id]
                            )
                        }
                    } label: {
                        Text(store.l("labels.picker.remove"))
                            .font(.system(size: 10.5, weight: .medium))
                            .foregroundStyle(palette.inkSecondary)
                            .padding(.horizontal, 6.5)
                            .padding(.vertical, 2.5)
                            .background(Capsule().fill(palette.surfaceSubtle))
                    }
                    .buttonStyle(PlumePressButtonStyle())
                    .focusEffectDisabled()
                }
            } else {
                Button {
                    if let targetId = messageIds.first {
                        Task {
                            await store.toggleMessageLabel(messageId: targetId, labelId: label.id)
                        }
                    } else {
                        store.selectSidebar(.label(label.id))
                        onDismiss()
                    }
                } label: {
                    HStack(spacing: 7) {
                        Circle()
                            .fill(tint)
                            .frame(width: 8, height: 8)
                        Text(label.name)
                            .plumeFont(PlumeTypography.callout)
                            .fontWeight(isAssigned ? .semibold : .regular)
                            .foregroundStyle(palette.inkPrimary)
                            .lineLimit(1)
                            .truncationMode(.tail)
                        Spacer(minLength: 4)
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .focusEffectDisabled()

                if isHovered {
                    rowEditDeleteButtons(for: label)
                }

                if !messageIds.isEmpty {
                    Image(systemName: "checkmark")
                        .font(.system(size: 10.5, weight: .semibold))
                        .foregroundStyle(palette.accentPrimary)
                        .opacity(isAssigned ? 1 : 0)
                        .scaleEffect(isAssigned ? 1 : 0.7)
                        .animation(
                            PlumeMotion.adaptive(PlumeMotion.snappy, reduceMotion: reduceMotion),
                            value: isAssigned
                        )
                        .frame(width: 14)
                }
            }
        }
        .padding(.horizontal, 7)
        .padding(.vertical, 5)
        .background(
            PlumeMetrics.roundedShape(PlumeMetrics.radiusSm)
                .fill(isHovered ? palette.surfaceHover : .clear)
        )
        .contentShape(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm))
        .onHover { hovering in
            hoveredLabelId = hovering ? label.id : (hoveredLabelId == label.id ? nil : hoveredLabelId)
        }
    }

    @ViewBuilder
    private func rowEditDeleteButtons(for label: MailLabel) -> some View {
        HStack(spacing: 2) {
            Button {
                PlumeMotion.perform(PlumeMotion.snappy, reduceMotion: reduceMotion) {
                    editingLabel = label
                    nameDraft = label.name
                    colorDraft = label.color
                    isShowingForm = true
                }
            } label: {
                Image(systemName: "pencil")
                    .font(.system(size: 10.5, weight: .medium))
                    .foregroundStyle(palette.inkSecondary)
                    .frame(width: 20, height: 20)
                    .contentShape(Rectangle())
            }
            .buttonStyle(PlumePressButtonStyle())
            .focusEffectDisabled()

            Button(role: .destructive) {
                Task { await store.deleteLabel(id: label.id) }
            } label: {
                Image(systemName: "trash")
                    .font(.system(size: 10.5, weight: .medium))
                    .foregroundStyle(palette.accentDanger)
                    .frame(width: 20, height: 20)
                    .contentShape(Rectangle())
            }
            .buttonStyle(PlumePressButtonStyle())
            .focusEffectDisabled()
            .help(store.l("action.delete"))
        }
    }

    // MARK: - Actions

    private func submitForm() {
        let trimmed = nameDraft.trimmingCharacters(in: .whitespacesAndNewlines)
        guard MailLabel.isValidName(trimmed), !isSaving else { return }
        isSaving = true
        let existing = editingLabel
        let draft = MailLabel(
            id: existing?.id ?? "",
            name: trimmed,
            color: colorDraft,
            position: existing?.position ?? Int64(store.labels.count)
        )
        Task {
            let saved = await store.upsertLabel(draft)
            isSaving = false
            if saved != nil {
                PlumeMotion.perform(PlumeMotion.snappy, reduceMotion: reduceMotion) {
                    isShowingForm = false
                    editingLabel = nil
                    nameDraft = ""
                    colorDraft = "indigo"
                }
            }
        }
    }
}
