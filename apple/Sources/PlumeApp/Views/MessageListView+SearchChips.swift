import PlumeModels
import SwiftUI

// MARK: - Search Filter Chip & Flow Layout

struct SearchFilterChipView: View {
    let chip: SearchFilterChip
    @Bindable var store: AppStore

    @Environment(\.plumePalette) private var palette
    @State private var showEditPopover: Bool = false
    @State private var draftValue: String = ""
    @State private var dateError: Bool = false

    private var chipLabel: String {
        let accountName = chip.kind == .account ? store.accountDisplayName(forSearchToken: chip.value) : nil
        return chip.localizedLabel(localeCode: store.effectiveLocaleCode, accountDisplayName: accountName)
    }

    private var chipAccentColor: Color {
        if chip.kind == .muted {
            return palette.accentWarning
        }
        if chip.kind == .label,
           let matched = store.labels.first(where: {
               $0.name.caseInsensitiveCompare(chip.value) == .orderedSame
                   || $0.id.caseInsensitiveCompare(chip.value) == .orderedSame
           }) {
            return plumeLabelColor(matched.color, palette: palette)
        }
        return palette.accentPrimary
    }

    var body: some View {
        HStack(spacing: 0) {
            Button {
                draftValue = chip.value
                dateError = false
                showEditPopover = true
            } label: {
                HStack(spacing: 4.5) {
                    Image(systemName: chip.systemImage)
                        .font(.system(size: 10, weight: .semibold))
                        .foregroundStyle(chipAccentColor)
                    Text(chipLabel)
                        .plumeFont(PlumeTypography.caption)
                        .fontWeight(.medium)
                        .foregroundStyle(palette.inkPrimary)
                        .lineLimit(1)
                }
                .padding(.leading, 8)
                .padding(.trailing, 5)
                .padding(.vertical, 3.5)
                .contentShape(Rectangle())
            }
            .buttonStyle(PlumePressButtonStyle())
            .focusEffectDisabled()
            .popover(isPresented: $showEditPopover, arrowEdge: .bottom) {
                chipEditPopoverContent
            }

            Button {
                store.removeSearchChip(chip)
            } label: {
                Image(systemName: "xmark")
                    .font(.system(size: 8.5, weight: .bold))
                    .foregroundStyle(palette.inkSecondary)
                    .frame(width: 18, height: 20)
                    .contentShape(Rectangle())
            }
            .buttonStyle(PlumePressButtonStyle())
            .focusEffectDisabled()
            .help(store.l("search.chip.remove"))
            .accessibilityLabel(store.l("search.chip.remove"))
            .padding(.trailing, 3)
        }
        .background(
            Capsule().fill(
                chip.kind == .label
                    ? chipAccentColor.opacity(palette.isDark ? 0.18 : 0.115)
                    : (chip.kind == .muted ? palette.accentWarningSoft : palette.accentPrimarySoft)
            )
        )
        .overlay(
            Capsule().strokeBorder(
                chipAccentColor.opacity(palette.isDark ? 0.36 : 0.25),
                lineWidth: 1
            )
        )
    }

    @ViewBuilder
    private var chipEditPopoverContent: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 6) {
                Image(systemName: chip.systemImage)
                    .font(.system(size: 11, weight: .semibold))
                    .foregroundStyle(palette.accentPrimary)
                Text(store.l("search.chip.edit.title"))
                    .plumeFont(PlumeTypography.caption)
                    .fontWeight(.semibold)
                    .foregroundStyle(palette.inkPrimary)
                Spacer(minLength: 4)
            }

            switch chip.kind {
            case .from, .to:
                let placeholderKey = chip.kind == .from
                    ? "search.chip.edit.placeholder.sender"
                    : "search.chip.edit.placeholder.recipient"
                textEditorRow(placeholder: store.l(placeholderKey))

            case .readState:
                HStack(spacing: 6) {
                    readStateOptionButton(value: "unread", labelKey: "search.chip.unread")
                    readStateOptionButton(value: "read", labelKey: "search.chip.read")
                }

            case .category:
                VStack(alignment: .leading, spacing: 4) {
                    ForEach(MailCategory.allCases) { cat in
                        let isSelected = chip.value == cat.rawValue
                        Button {
                            store.updateSearchChip(chip, newValue: cat.rawValue)
                            showEditPopover = false
                        } label: {
                            HStack(spacing: 6) {
                                Text(cat.localizedTitle(localeCode: store.effectiveLocaleCode))
                                    .plumeFont(PlumeTypography.caption)
                                    .fontWeight(isSelected ? .semibold : .medium)
                                    .foregroundStyle(isSelected ? palette.accentPrimary : palette.inkPrimary)
                                Spacer(minLength: 4)
                                if isSelected {
                                    Image(systemName: "checkmark")
                                        .font(.system(size: 10, weight: .semibold))
                                        .foregroundStyle(palette.accentPrimary)
                                }
                            }
                            .padding(.horizontal, 8)
                            .padding(.vertical, 5)
                            .background(
                                PlumeMetrics.roundedShape(PlumeMetrics.radiusSm)
                                    .fill(isSelected ? palette.accentPrimarySoft : palette.surfaceSubtle)
                            )
                        }
                        .buttonStyle(PlumePressButtonStyle())
                        .focusEffectDisabled()
                    }
                }

            case .label:
                VStack(alignment: .leading, spacing: 6) {
                    if !store.labels.isEmpty {
                        VStack(alignment: .leading, spacing: 3) {
                            ForEach(store.labels) { label in
                                let isSelected = chip.value.caseInsensitiveCompare(label.name) == .orderedSame
                                    || chip.value.caseInsensitiveCompare(label.id) == .orderedSame
                                let tint = plumeLabelColor(label.color, palette: palette)
                                Button {
                                    store.updateSearchChip(chip, newValue: label.name)
                                    showEditPopover = false
                                } label: {
                                    HStack(spacing: 6) {
                                        Circle()
                                            .fill(tint)
                                            .frame(width: 7, height: 7)
                                        Text(label.name)
                                            .plumeFont(PlumeTypography.caption)
                                            .fontWeight(isSelected ? .semibold : .medium)
                                            .foregroundStyle(isSelected ? tint : palette.inkPrimary)
                                            .lineLimit(1)
                                        Spacer(minLength: 4)
                                        if isSelected {
                                            Image(systemName: "checkmark")
                                                .font(.system(size: 10, weight: .semibold))
                                                .foregroundStyle(tint)
                                        }
                                    }
                                    .padding(.horizontal, 8)
                                    .padding(.vertical, 5)
                                    .background(
                                        PlumeMetrics.roundedShape(PlumeMetrics.radiusSm)
                                            .fill(
                                                isSelected
                                                    ? tint.opacity(palette.isDark ? 0.20 : 0.12)
                                                    : palette.surfaceSubtle
                                            )
                                    )
                                }
                                .buttonStyle(PlumePressButtonStyle())
                                .focusEffectDisabled()
                            }
                        }
                    }
                    textEditorRow(placeholder: store.l("labels.picker.name_placeholder"))
                }

            case .after, .before:
                VStack(alignment: .leading, spacing: 6) {
                    HStack(spacing: 6) {
                        TextField(store.l("search.chip.edit.placeholder.date"), text: $draftValue)
                            .textFieldStyle(.roundedBorder)
                            .plumeFont(PlumeTypography.caption)
                            .onSubmit {
                                commitDateEdit()
                            }

                        Button {
                            commitDateEdit()
                        } label: {
                            Text(store.l("search.chip.edit.apply"))
                                .plumeFont(PlumeTypography.caption)
                                .fontWeight(.semibold)
                                .foregroundStyle(palette.accentPrimary)
                                .padding(.horizontal, 8)
                                .padding(.vertical, 4)
                                .background(
                                    PlumeMetrics.roundedShape(PlumeMetrics.radiusSm)
                                        .fill(palette.accentPrimarySoft)
                                )
                        }
                        .buttonStyle(PlumePressButtonStyle())
                        .focusEffectDisabled()
                    }

                    if dateError {
                        Text(store.l("search.chip.edit.invalid_date"))
                            .plumeFont(PlumeTypography.timestamp)
                            .foregroundStyle(palette.accentDanger)
                    }

                    HStack(spacing: 5) {
                        datePresetButton(titleKey: "search.chip.edit.preset.today", daysAgo: 0)
                        datePresetButton(titleKey: "search.chip.edit.preset.7d", daysAgo: 7)
                        datePresetButton(titleKey: "search.chip.edit.preset.30d", daysAgo: 30)
                    }
                }

            case .account:
                VStack(alignment: .leading, spacing: 6) {
                    if !store.accounts.isEmpty {
                        VStack(alignment: .leading, spacing: 3) {
                            ForEach(store.accounts) { account in
                                let isSelected = chip.value.caseInsensitiveCompare(account.id) == .orderedSame
                                    || chip.value.caseInsensitiveCompare(account.displayName) == .orderedSame
                                    || chip.value.caseInsensitiveCompare(account.email.address) == .orderedSame
                                Button {
                                    store.updateSearchChip(chip, newValue: account.id)
                                    showEditPopover = false
                                } label: {
                                    HStack(spacing: 6) {
                                        Text(account.displayName)
                                            .plumeFont(PlumeTypography.caption)
                                            .fontWeight(isSelected ? .semibold : .medium)
                                            .foregroundStyle(isSelected ? palette.accentPrimary : palette.inkPrimary)
                                            .lineLimit(1)
                                        Spacer(minLength: 4)
                                        if isSelected {
                                            Image(systemName: "checkmark")
                                                .font(.system(size: 10, weight: .semibold))
                                                .foregroundStyle(palette.accentPrimary)
                                        }
                                    }
                                    .padding(.horizontal, 8)
                                    .padding(.vertical, 5)
                                    .background(
                                        PlumeMetrics.roundedShape(PlumeMetrics.radiusSm)
                                            .fill(isSelected ? palette.accentPrimarySoft : palette.surfaceSubtle)
                                    )
                                }
                                .buttonStyle(PlumePressButtonStyle())
                                .focusEffectDisabled()
                            }
                        }
                    }
                    textEditorRow(placeholder: store.l("search.chip.edit.placeholder.account"))
                }

            case .hasAttachment, .starred, .vip, .pinned, .muted:
                Button(role: .destructive) {
                    store.removeSearchChip(chip)
                    showEditPopover = false
                } label: {
                    HStack(spacing: 5) {
                        Image(systemName: "xmark.circle")
                            .font(.system(size: 11, weight: .medium))
                        Text(store.l("search.chip.remove"))
                            .plumeFont(PlumeTypography.caption)
                            .fontWeight(.medium)
                    }
                    .foregroundStyle(palette.accentDanger)
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 5)
                    .background(
                        PlumeMetrics.roundedShape(PlumeMetrics.radiusSm)
                            .fill(palette.accentDangerSoft)
                    )
                }
                .buttonStyle(PlumePressButtonStyle())
                .focusEffectDisabled()
            }
        }
        .padding(10)
        .frame(width: 224)
    }

    private func textEditorRow(placeholder: String) -> some View {
        HStack(spacing: 6) {
            TextField(placeholder, text: $draftValue)
                .textFieldStyle(.roundedBorder)
                .plumeFont(PlumeTypography.caption)
                .onSubmit {
                    store.updateSearchChip(chip, newValue: draftValue)
                    showEditPopover = false
                }

            Button {
                store.updateSearchChip(chip, newValue: draftValue)
                showEditPopover = false
            } label: {
                Text(store.l("search.chip.edit.apply"))
                    .plumeFont(PlumeTypography.caption)
                    .fontWeight(.semibold)
                    .foregroundStyle(palette.accentPrimary)
                    .padding(.horizontal, 8)
                    .padding(.vertical, 4)
                    .background(
                        PlumeMetrics.roundedShape(PlumeMetrics.radiusSm)
                            .fill(palette.accentPrimarySoft)
                    )
            }
            .buttonStyle(PlumePressButtonStyle())
            .focusEffectDisabled()
        }
    }

    private func readStateOptionButton(value: String, labelKey: String) -> some View {
        let isSelected = chip.value == value
        return Button {
            store.updateSearchChip(chip, newValue: value)
            showEditPopover = false
        } label: {
            Text(store.l(labelKey))
                .plumeFont(PlumeTypography.caption)
                .fontWeight(isSelected ? .semibold : .medium)
                .foregroundStyle(isSelected ? palette.accentPrimary : palette.inkPrimary)
                .frame(maxWidth: .infinity)
                .padding(.vertical, 5)
                .background(
                    PlumeMetrics.roundedShape(PlumeMetrics.radiusSm)
                        .fill(isSelected ? palette.accentPrimarySoft : palette.surfaceSubtle)
                )
                .overlay(
                    PlumeMetrics.roundedShape(PlumeMetrics.radiusSm)
                        .strokeBorder(
                            isSelected ? palette.accentPrimary.opacity(0.35) : palette.borderSubtle,
                            lineWidth: 0.75
                        )
                )
        }
        .buttonStyle(PlumePressButtonStyle())
        .focusEffectDisabled()
    }

    private func datePresetButton(titleKey: String, daysAgo: Int) -> some View {
        Button {
            let dateStr = SearchQueryParser.utcDateString(daysAgo: daysAgo)
            store.updateSearchChip(chip, newValue: dateStr)
            showEditPopover = false
        } label: {
            Text(store.l(titleKey))
                .plumeFont(PlumeTypography.timestamp)
                .fontWeight(.medium)
                .foregroundStyle(palette.inkPrimary)
                .padding(.horizontal, 7)
                .padding(.vertical, 3.5)
                .background(Capsule().fill(palette.surfaceSubtle))
                .overlay(Capsule().strokeBorder(palette.borderSubtle, lineWidth: 0.75))
        }
        .buttonStyle(PlumePressButtonStyle())
        .focusEffectDisabled()
    }

    private func commitDateEdit() {
        let trimmed = draftValue.trimmingCharacters(in: .whitespacesAndNewlines)
        if trimmed.isEmpty {
            store.removeSearchChip(chip)
            showEditPopover = false
            return
        }
        guard SearchQueryParser.parseUTCDate(trimmed) != nil else {
            dateError = true
            return
        }
        dateError = false
        store.updateSearchChip(chip, newValue: trimmed)
        showEditPopover = false
    }
}

/// Wrapping left-aligned horizontal flow layout for compact filter chips without right-edge clipping.
struct PlumeFlowLayout: Layout {
    var horizontalSpacing: CGFloat = 6
    var verticalSpacing: CGFloat = 6

    func sizeThatFits(
        proposal: ProposedViewSize,
        subviews: Subviews,
        cache: inout ()
    ) -> CGSize {
        let maxWidth = proposal.width ?? .infinity
        var currentX: CGFloat = 0
        var currentY: CGFloat = 0
        var lineHeight: CGFloat = 0
        var maxUsedWidth: CGFloat = 0

        for subview in subviews {
            let size = subview.sizeThatFits(.unspecified)
            if currentX > 0 && currentX + size.width > maxWidth {
                currentX = 0
                currentY += lineHeight + verticalSpacing
                lineHeight = 0
            }
            maxUsedWidth = max(maxUsedWidth, currentX + size.width)
            currentX += size.width + horizontalSpacing
            lineHeight = max(lineHeight, size.height)
        }

        return CGSize(
            width: proposal.width ?? maxUsedWidth,
            height: subviews.isEmpty ? 0 : currentY + lineHeight
        )
    }

    func placeSubviews(
        in bounds: CGRect,
        proposal: ProposedViewSize,
        subviews: Subviews,
        cache: inout ()
    ) {
        var currentX = bounds.minX
        var currentY = bounds.minY
        var lineHeight: CGFloat = 0

        for subview in subviews {
            let size = subview.sizeThatFits(.unspecified)
            if currentX > bounds.minX && currentX + size.width > bounds.maxX {
                currentX = bounds.minX
                currentY += lineHeight + verticalSpacing
                lineHeight = 0
            }
            subview.place(
                at: CGPoint(x: currentX, y: currentY),
                proposal: ProposedViewSize(width: min(size.width, bounds.width), height: size.height)
            )
            currentX += size.width + horizontalSpacing
            lineHeight = max(lineHeight, size.height)
        }
    }
}
