import PlumeModels
import PlumeAppCore
import PlumeComposeKit
import PlumeProductivityKit
import SwiftUI

enum ComposeAutocompleteMergedLayout: Sendable {
    static let mergedWidth: CGFloat = 400
    static let maxScrollHeight: CGFloat = 320

    static func groupRowID(_ index: Int) -> String {
        "group-\(index)"
    }

    static func contactRowID(_ index: Int) -> String {
        "contact-\(index)"
    }

    static func clampHighlightedIndex(_ index: Int, groupCount: Int, contactCount: Int) -> Int {
        let total = max(0, groupCount) + max(0, contactCount)
        guard total > 0 else { return 0 }
        return min(max(0, index), total - 1)
    }

    static func targetScrollID(highlightedIndex: Int, groupCount: Int, contactCount: Int) -> String? {
        let safeGroups = max(0, groupCount)
        let safeContacts = max(0, contactCount)
        guard safeGroups + safeContacts > 0 else { return nil }
        let clamped = clampHighlightedIndex(
            highlightedIndex,
            groupCount: safeGroups,
            contactCount: safeContacts
        )
        if clamped < safeGroups {
            return groupRowID(clamped)
        }
        return contactRowID(clamped - safeGroups)
    }
}

struct ComposeAutocompleteMergedPopoverView: View {
    let groups: [ContactGroupRecord]
    let suggestions: [ContactSuggestion]
    let highlightedIndex: Int
    let activeFieldRole: ContactGroupDefaultRole
    let localeCode: String
    let onSelectGroup: (ContactGroupRecord) -> Void
    let onExpandIntoBcc: ((ContactGroupRecord) -> Void)?
    let onSelectContact: (ContactSuggestion) -> Void
    let onTogglePin: (ContactSuggestion) -> Void

    @Environment(\.plumePalette) private var palette

    var body: some View {
        let safeIndex = ComposeAutocompleteMergedLayout.clampHighlightedIndex(
            highlightedIndex,
            groupCount: groups.count,
            contactCount: suggestions.count
        )

        PlumeGlassCard(
            cornerRadius: PlumeMetrics.radiusMd,
            padding: EdgeInsets(top: 6, leading: 6, bottom: 6, trailing: 6),
            elevation: .floating
        ) {
            VStack(alignment: .leading, spacing: 4) {
                ScrollViewReader { proxy in
                    ScrollView(.vertical) {
                        VStack(alignment: .leading, spacing: 6) {
                            ComposeGroupAutocompletePopoverView(
                                groups: groups,
                                highlightedIndex: safeIndex < groups.count ? safeIndex : nil,
                                activeFieldRole: activeFieldRole,
                                localeCode: localeCode,
                                showsChrome: false,
                                onSelectGroup: onSelectGroup,
                                onExpandIntoBcc: onExpandIntoBcc
                            )

                            Rectangle()
                                .fill(palette.borderSubtle)
                                .frame(height: 1)
                                .padding(.horizontal, 8)

                            ContactAutocompletePopoverView(
                                suggestions: suggestions,
                                highlightedIndex: safeIndex >= groups.count ? safeIndex - groups.count : -1,
                                localeCode: localeCode,
                                showsChrome: false,
                                onSelect: onSelectContact,
                                onTogglePin: onTogglePin
                            )
                        }
                    }
                    .scrollIndicators(.automatic)
                    .frame(maxHeight: ComposeAutocompleteMergedLayout.maxScrollHeight)
                    .fixedSize(horizontal: false, vertical: true)
                    .onChange(of: highlightedIndex) { _, newValue in
                        guard let targetID = ComposeAutocompleteMergedLayout.targetScrollID(
                            highlightedIndex: newValue,
                            groupCount: groups.count,
                            contactCount: suggestions.count
                        ) else { return }
                        PlumeMotion.perform(PlumeMotion.keyboard) {
                            proxy.scrollTo(targetID, anchor: .center)
                        }
                    }
                }

                footerHintRow
            }
        }
        .background(
            PlumeMetrics.roundedShape(PlumeMetrics.radiusMd)
                .fill(palette.surfaceCardElevated.opacity(palette.isDark ? 0.96 : 0.98))
        )
        .frame(width: ComposeAutocompleteMergedLayout.mergedWidth)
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
