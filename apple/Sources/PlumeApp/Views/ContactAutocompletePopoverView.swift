import PlumeModels
import PlumeAppCore
import PlumeComposeKit
import SwiftUI

struct ContactAutocompletePopoverView: View {
    let suggestions: [ContactSuggestion]
    let highlightedIndex: Int
    let localeCode: String
    var showsChrome: Bool = true
    let onSelect: (ContactSuggestion) -> Void
    let onTogglePin: (ContactSuggestion) -> Void

    @Environment(\.plumePalette) private var palette
    @State private var hoveredEmail: String? = nil

    var body: some View {
        if showsChrome {
            PlumeGlassCard(
                cornerRadius: PlumeMetrics.radiusMd,
                padding: EdgeInsets(top: 6, leading: 6, bottom: 6, trailing: 6),
                elevation: .floating
            ) {
                VStack(alignment: .leading, spacing: 4) {
                    sectionContent
                    footerHintRow
                }
            }
            .background(
                PlumeMetrics.roundedShape(PlumeMetrics.radiusMd)
                    .fill(palette.surfaceCardElevated.opacity(palette.isDark ? 0.96 : 0.98))
            )
            .frame(width: 380)
        } else {
            sectionContent
        }
    }

    private var sectionContent: some View {
        VStack(alignment: .leading, spacing: 4) {
            headerRow

            VStack(spacing: 2) {
                ForEach(Array(suggestions.enumerated()), id: \.element.id) { index, suggestion in
                    suggestionRow(suggestion, isHighlighted: index == highlightedIndex)
                        .id(ComposeAutocompleteMergedLayout.contactRowID(index))
                }
            }
        }
    }

    private var headerRow: some View {
        HStack(spacing: 6) {
            Image(systemName: "person.2.fill")
                .font(.system(size: 10.5, weight: .semibold))
                .foregroundStyle(palette.accentPrimary)

            Text(ComposeProductivityL10n.string("compose.contacts.header", localeCode: localeCode))
                .plumeFont(PlumeTypography.sectionHeader)
                .foregroundStyle(palette.inkSecondary)

            Spacer()

            Text(ComposeProductivityL10n.format("compose.contacts.count", localeCode: localeCode, Int64(suggestions.count)))
                .plumeFont(PlumeTypography.timestamp)
                .foregroundStyle(palette.inkTertiary)
        }
        .padding(.horizontal, 8)
        .padding(.top, 2)
        .padding(.bottom, 2)
    }

    private func suggestionRow(_ suggestion: ContactSuggestion, isHighlighted: Bool) -> some View {
        let isHovered = hoveredEmail == suggestion.email
        let hasDistinctName = !suggestion.displayName.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
        let rowShape = PlumeMetrics.roundedShape(PlumeMetrics.radiusSm)

        return HStack(spacing: 8) {
            Button {
                onSelect(suggestion)
            } label: {
                HStack(spacing: 9) {
                    PlumeAvatarBadge(
                        name: hasDistinctName ? suggestion.displayName : suggestion.email,
                        size: 28,
                        shape: .squircle
                    )

                    VStack(alignment: .leading, spacing: 1.5) {
                        HStack(spacing: 5) {
                            Text(hasDistinctName ? suggestion.displayName : suggestion.email)
                                .plumeFont(hasDistinctName ? PlumeTypography.rowSenderUnread : PlumeTypography.rowSenderRead)
                                .foregroundStyle(palette.inkPrimary)
                                .lineLimit(1)
                                .truncationMode(.tail)

                            if suggestion.isPinned {
                                HStack(spacing: 3) {
                                    Image(systemName: "pin.fill")
                                        .font(.system(size: 8, weight: .semibold))
                                    Text(ComposeProductivityL10n.string("compose.contacts.pinned_badge", localeCode: localeCode))
                                        .font(.system(size: 9.5, weight: .semibold))
                                }
                                .foregroundStyle(palette.accentStar)
                                .padding(.horizontal, 5)
                                .padding(.vertical, 1)
                                .background(
                                    Capsule()
                                        .fill(palette.accentStarSoft)
                                )
                            }
                        }

                        if hasDistinctName {
                            Text(suggestion.email)
                                .plumeFont(PlumeTypography.caption)
                                .foregroundStyle(palette.inkSecondary)
                                .lineLimit(1)
                                .truncationMode(.middle)
                        }
                    }

                    Spacer(minLength: 4)

                    if suggestion.interactionCount > 1 {
                        Text(ComposeProductivityL10n.format(
                            "compose.contacts.sent_count",
                            localeCode: localeCode,
                            Int64(suggestion.interactionCount)
                        ))
                        .plumeFont(PlumeTypography.timestamp)
                        .foregroundStyle(palette.inkTertiary)
                        .fixedSize()
                    }
                }
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .focusEffectDisabled()

            Button {
                onTogglePin(suggestion)
            } label: {
                Image(systemName: suggestion.isPinned ? "pin.fill" : "pin")
                    .font(.system(size: 11, weight: .medium))
                    .foregroundStyle(suggestion.isPinned ? palette.accentStar : (isHovered ? palette.inkSecondary : palette.inkTertiary))
                    .frame(width: 24, height: 24)
                    .background(
                        PlumeMetrics.roundedShape(PlumeMetrics.radiusXs + 1)
                            .fill(suggestion.isPinned ? palette.accentStarSoft : (isHovered ? palette.surfaceSubtle : .clear))
                    )
                    .contentShape(Rectangle())
            }
            .buttonStyle(PlumePressButtonStyle(pressedScale: 0.90))
            .focusEffectDisabled()
            .help(ComposeProductivityL10n.string(
                suggestion.isPinned ? "compose.contacts.unpin_help" : "compose.contacts.pin_help",
                localeCode: localeCode
            ))
            .accessibilityLabel(ComposeProductivityL10n.string(
                suggestion.isPinned ? "compose.contacts.unpin_help" : "compose.contacts.pin_help",
                localeCode: localeCode
            ))
        }
        .padding(.horizontal, 8)
        .padding(.vertical, 6)
        .background(
            rowShape.fill(
                isHighlighted
                    ? palette.surfaceSelection
                    : (isHovered ? palette.surfaceHover : Color.clear)
            )
        )
        .overlay(
            rowShape.strokeBorder(
                isHighlighted ? palette.surfaceSelectionBorder : Color.clear,
                lineWidth: 1
            )
        )
        .onHover { hovering in
            hoveredEmail = hovering ? suggestion.email : (hoveredEmail == suggestion.email ? nil : hoveredEmail)
        }
    }

    private var footerHintRow: some View {
        HStack(spacing: 10) {
            hintItem(key: "↑↓", labelKey: "compose.contacts.hint.navigate")
            hintItem(key: "↩ / Tab", labelKey: "compose.contacts.hint.insert")
            hintItem(key: "Esc", labelKey: "compose.contacts.hint.dismiss")
            Spacer(minLength: 0)
        }
        .padding(.horizontal, 8)
        .padding(.top, 4)
        .padding(.bottom, 2)
        .overlay(alignment: .top) {
            Rectangle()
                .fill(palette.borderSubtle)
                .frame(height: 1)
        }
    }

    private func hintItem(key: String, labelKey: String) -> some View {
        HStack(spacing: 4) {
            PlumeKeycapBadge(text: key)
            Text(ComposeProductivityL10n.string(labelKey, localeCode: localeCode))
                .plumeFont(PlumeTypography.timestamp)
                .foregroundStyle(palette.inkTertiary)
                .lineLimit(1)
        }
    }
}
