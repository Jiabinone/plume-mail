import AppKit
import PlumeAppCore
import PlumeComposeKit
import PlumeModels
import SwiftUI

/// Tab 1 view: cross-inbox search bar, smart derived query chips, and interactive bilingual evidence cards.
package struct ComposeRagGroundingEvidenceCardsView: View {
    package let localeCode: String
    @Binding package var searchQuery: String
    package let queryChips: [ComposeRagQueryChip]
    package let evidenceItems: [ComposeRagEvidenceItem]
    package let isSearching: Bool
    package let searchError: String?
    package let pinnedCount: Int
    package let maxPinnedCount: Int
    package let askSummaryAnswer: String?
    package let onSearch: (String) -> Void
    package let onSelectChip: (ComposeRagQueryChip) -> Void
    package let onTogglePin: (String) -> Void
    package let onTranslateEvidence: (String) -> Void
    package let onInsertQuote: (ComposeRagEvidenceItem, Bool) -> Void

    @Environment(\.plumePalette) private var palette
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    package init(
        localeCode: String,
        searchQuery: Binding<String>,
        queryChips: [ComposeRagQueryChip],
        evidenceItems: [ComposeRagEvidenceItem],
        isSearching: Bool,
        searchError: String?,
        pinnedCount: Int,
        maxPinnedCount: Int,
        askSummaryAnswer: String?,
        onSearch: @escaping (String) -> Void,
        onSelectChip: @escaping (ComposeRagQueryChip) -> Void,
        onTogglePin: @escaping (String) -> Void,
        onTranslateEvidence: @escaping (String) -> Void,
        onInsertQuote: @escaping (ComposeRagEvidenceItem, Bool) -> Void
    ) {
        self.localeCode = localeCode
        self._searchQuery = searchQuery
        self.queryChips = queryChips
        self.evidenceItems = evidenceItems
        self.isSearching = isSearching
        self.searchError = searchError
        self.pinnedCount = pinnedCount
        self.maxPinnedCount = maxPinnedCount
        self.askSummaryAnswer = askSummaryAnswer
        self.onSearch = onSearch
        self.onSelectChip = onSelectChip
        self.onTogglePin = onTogglePin
        self.onTranslateEvidence = onTranslateEvidence
        self.onInsertQuote = onInsertQuote
    }

    private func l(_ key: String) -> String {
        ComposeRagGroundingL10n.string(key, localeCode: localeCode)
    }

    private func lf(_ key: String, _ args: CVarArg...) -> String {
        ComposeRagGroundingL10n.formatArgs(key, localeCode: localeCode, arguments: args)
    }

    package var body: some View {
        VStack(alignment: .leading, spacing: PlumeMetrics.space3) {
            searchBarSection
            if !queryChips.isEmpty {
                smartChipsRow
            }

            if let summary = askSummaryAnswer?.trimmingCharacters(in: .whitespacesAndNewlines),
               !summary.isEmpty {
                askSummaryBanner(summary)
            }

            if let err = searchError, !err.isEmpty {
                errorBanner(err)
            }

            HStack(spacing: PlumeMetrics.space2) {
                Image(systemName: "pin.fill")
                    .font(.system(size: 10.5, weight: .semibold))
                    .foregroundStyle(pinnedCount > 0 ? palette.accentAi : palette.inkTertiary)
                Text(lf("rag.evidence.pinned_header_fmt", Int64(pinnedCount), Int64(maxPinnedCount)))
                    .plumeFont(PlumeTypography.caption)
                    .fontWeight(.medium)
                    .foregroundStyle(palette.inkSecondary)
                Spacer()
                if isSearching {
                    HStack(spacing: 5) {
                        ProgressView()
                            .controlSize(.mini)
                            .scaleEffect(0.75)
                        Text(l("rag.evidence.searching"))
                            .plumeFont(PlumeTypography.timestamp)
                            .foregroundStyle(palette.inkSecondary)
                    }
                }
            }

            if evidenceItems.isEmpty && !isSearching {
                emptyStateCard
            } else {
                LazyVStack(alignment: .leading, spacing: PlumeMetrics.space2 + 2) {
                    ForEach(evidenceItems) { item in
                        evidenceCard(item)
                    }
                }
            }
        }
    }

    // MARK: - Search & Smart Chips

    private var searchBarSection: some View {
        HStack(spacing: PlumeMetrics.space2) {
            HStack(spacing: 6) {
                Image(systemName: "magnifyingglass")
                    .font(.system(size: 12, weight: .medium))
                    .foregroundStyle(palette.inkTertiary)
                TextField(l("rag.evidence.search_placeholder"), text: $searchQuery)
                    .textFieldStyle(.plain)
                    .plumeFont(PlumeTypography.callout)
                    .foregroundStyle(palette.inkPrimary)
                    .onSubmit {
                        onSearch(searchQuery)
                    }
                if !searchQuery.isEmpty {
                    Button {
                        searchQuery = ""
                    } label: {
                        Image(systemName: "xmark.circle.fill")
                            .font(.system(size: 12))
                            .foregroundStyle(palette.inkTertiary)
                    }
                    .buttonStyle(.plain)
                    .help(l("rag.evidence.clear_search"))
                }
            }
            .padding(.horizontal, 10)
            .padding(.vertical, 7)
            .background(
                PlumeMetrics.roundedShape(PlumeMetrics.radiusSm)
                    .fill(palette.surfaceCard)
            )
            .overlay(
                PlumeMetrics.roundedShape(PlumeMetrics.radiusSm)
                    .strokeBorder(palette.borderStrong.opacity(0.75), lineWidth: 1)
            )

            PlumeSubtlePillButton(
                title: l("rag.evidence.search_button"),
                systemImage: "sparkles",
                prominentTint: palette.accentAi,
                horizontalPadding: 12,
                isLoading: isSearching
            ) {
                onSearch(searchQuery)
            }
        }
    }

    private var smartChipsRow: some View {
        PlumeFlowLayout(horizontalSpacing: 6, verticalSpacing: 6) {
            ForEach(queryChips) { chip in
                Button {
                    onSelectChip(chip)
                } label: {
                    HStack(spacing: 5) {
                        Image(systemName: chip.systemImage)
                            .font(.system(size: 10.5, weight: .semibold))
                            .foregroundStyle(palette.accentAi)
                        Text(chip.label)
                            .plumeFont(PlumeTypography.caption)
                            .fontWeight(.medium)
                            .foregroundStyle(palette.inkPrimary)
                            .lineLimit(1)
                    }
                    .padding(.horizontal, 9)
                    .padding(.vertical, 5)
                    .background(
                        PlumeMetrics.roundedShape(PlumeMetrics.radiusPill)
                            .fill(palette.surfaceSubtle)
                    )
                    .overlay(
                        PlumeMetrics.roundedShape(PlumeMetrics.radiusPill)
                            .strokeBorder(palette.borderSubtle, lineWidth: 1)
                    )
                }
                .buttonStyle(PlumePressButtonStyle())
            }
        }
    }

    private func askSummaryBanner(_ summary: String) -> some View {
        PlumeGlassCard(
            cornerRadius: PlumeMetrics.radiusMd,
            padding: EdgeInsets(top: 10, leading: 12, bottom: 10, trailing: 12),
            elevation: .flat,
            accentBarColor: palette.accentPrimary,
            tint: palette.accentPrimary
        ) {
            VStack(alignment: .leading, spacing: 4) {
                HStack(spacing: 5) {
                    Image(systemName: "text.magnifyingglass")
                        .font(.system(size: 11, weight: .semibold))
                        .foregroundStyle(palette.accentPrimary)
                    Text(l("rag.evidence.ai_recall_summary"))
                        .plumeFont(PlumeTypography.sectionHeader)
                        .foregroundStyle(palette.accentPrimary)
                }
                Text(summary)
                    .plumeFont(PlumeTypography.callout)
                    .foregroundStyle(palette.inkPrimary)
                    .textSelection(.enabled)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
    }

    private func errorBanner(_ errorText: String) -> some View {
        PlumeGlassCard(
            cornerRadius: PlumeMetrics.radiusMd,
            padding: EdgeInsets(top: 8, leading: 12, bottom: 8, trailing: 12),
            elevation: .flat,
            accentBarColor: palette.accentWarning,
            tint: palette.accentWarning
        ) {
            HStack(spacing: 6) {
                Image(systemName: "exclamationmark.triangle.fill")
                    .font(.system(size: 11.5))
                    .foregroundStyle(palette.accentWarning)
                Text(errorText)
                    .plumeFont(PlumeTypography.caption)
                    .foregroundStyle(palette.inkPrimary)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
    }

    private var emptyStateCard: some View {
        PlumeGlassCard(
            cornerRadius: PlumeMetrics.radiusMd,
            padding: EdgeInsets(top: 22, leading: 18, bottom: 22, trailing: 18),
            elevation: .flat
        ) {
            VStack(spacing: 6) {
                Image(systemName: "tray.and.arrow.down")
                    .font(.system(size: 20, weight: .medium))
                    .foregroundStyle(palette.inkTertiary)
                Text(l("rag.evidence.empty_title"))
                    .plumeFont(PlumeTypography.cardTitle)
                    .foregroundStyle(palette.inkPrimary)
                Text(l("rag.evidence.empty_subtitle"))
                    .plumeFont(PlumeTypography.caption)
                    .foregroundStyle(palette.inkSecondary)
                    .multilineTextAlignment(.center)
            }
            .frame(maxWidth: .infinity)
        }
    }

    // MARK: - Evidence Card

    private func evidenceCard(_ item: ComposeRagEvidenceItem) -> some View {
        let avatarColor = deterministicAvatarColor(for: item.senderAddress.isEmpty ? item.displaySender : item.senderAddress)
        let hasTranslation = !(item.translatedExcerpt?.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ?? true)

        return PlumeGlassCard(
            cornerRadius: PlumeMetrics.radiusMd,
            padding: EdgeInsets(top: 11, leading: 12, bottom: 11, trailing: 12),
            elevation: item.isPinned ? .card : .flat,
            accentBarColor: item.isPinned ? palette.accentAi : nil,
            borderColor: item.isPinned ? palette.accentAi.opacity(0.36) : nil
        ) {
            VStack(alignment: .leading, spacing: PlumeMetrics.space2) {
                // Header row: sender + date + lang + pin
                HStack(alignment: .center, spacing: 8) {
                    ZStack {
                        Circle().fill(avatarColor.opacity(0.18))
                        Text(initials(for: item.displaySender))
                            .font(.system(size: 10, weight: .bold))
                            .foregroundStyle(avatarColor)
                    }
                    .frame(width: 24, height: 24)

                    VStack(alignment: .leading, spacing: 1) {
                        HStack(spacing: 6) {
                            Text(item.displaySender)
                                .plumeFont(PlumeTypography.rowSenderUnread)
                                .foregroundStyle(palette.inkPrimary)
                                .lineLimit(1)
                            if !item.senderAddress.isEmpty {
                                Text(item.senderAddress)
                                    .plumeFont(PlumeTypography.timestamp)
                                    .foregroundStyle(palette.inkTertiary)
                                    .lineLimit(1)
                            }
                        }
                        Text(item.subject.isEmpty ? l("rag.context.subject_none") : item.subject)
                            .plumeFont(PlumeTypography.rowSubjectUnread)
                            .foregroundStyle(palette.inkSecondary)
                            .lineLimit(1)
                    }

                    Spacer(minLength: 6)

                    if !item.formattedDate.isEmpty {
                        Text(item.formattedDate)
                            .plumeFont(PlumeTypography.timestamp)
                            .foregroundStyle(palette.inkTertiary)
                    }

                    Text(item.languageBadgeCode)
                        .plumeFont(PlumeTypography.keycap)
                        .foregroundStyle(palette.accentPrimary)
                        .padding(.horizontal, 6)
                        .padding(.vertical, 2)
                        .background(palette.accentPrimarySoft)
                        .clipShape(Capsule())

                    Button {
                        PlumeMotion.perform(PlumeMotion.snappy, reduceMotion: reduceMotion) {
                            onTogglePin(item.id)
                        }
                    } label: {
                        HStack(spacing: 4) {
                            Image(systemName: item.isPinned ? "pin.fill" : "pin")
                                .font(.system(size: 10, weight: .semibold))
                            Text(item.isPinned ? l("rag.evidence.pinned") : l("rag.evidence.pin"))
                                .plumeFont(PlumeTypography.timestamp)
                                .fontWeight(.semibold)
                        }
                        .foregroundStyle(item.isPinned ? palette.inkOnAccent : palette.inkSecondary)
                        .padding(.horizontal, 8)
                        .padding(.vertical, 4)
                        .background(
                            PlumeMetrics.roundedShape(PlumeMetrics.radiusSm)
                                .fill(item.isPinned ? palette.accentAi : palette.surfaceSubtle)
                        )
                        .overlay(
                            PlumeMetrics.roundedShape(PlumeMetrics.radiusSm)
                                .strokeBorder(
                                    item.isPinned ? Color.clear : palette.borderSubtle,
                                    lineWidth: 1
                                )
                        )
                    }
                    .buttonStyle(PlumePressButtonStyle())
                }

                // Relevance reason tag
                if !item.relevanceReason.isEmpty {
                    HStack(spacing: 5) {
                        Image(systemName: "sparkle.magnifyingglass")
                            .font(.system(size: 9.5, weight: .semibold))
                            .foregroundStyle(palette.accentAi)
                        Text(item.relevanceReason)
                            .plumeFont(PlumeTypography.timestamp)
                            .foregroundStyle(palette.inkSecondary)
                    }
                }

                // Original excerpt
                Text(item.excerpt)
                    .plumeFont(PlumeTypography.callout)
                    .foregroundStyle(palette.inkPrimary)
                    .textSelection(.enabled)
                    .fixedSize(horizontal: false, vertical: true)
                    .padding(9)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .background(
                        PlumeMetrics.roundedShape(PlumeMetrics.radiusSm)
                            .fill(palette.surfaceSubtle)
                    )

                // Optional inline bilingual translation verification box
                if item.isTranslating {
                    HStack(spacing: 6) {
                        ProgressView()
                            .controlSize(.mini)
                            .scaleEffect(0.75)
                        Text(l("rag.evidence.translating"))
                            .plumeFont(PlumeTypography.caption)
                            .foregroundStyle(palette.accentAi)
                    }
                    .padding(.horizontal, 8)
                    .padding(.vertical, 5)
                } else if let translated = item.translatedExcerpt, hasTranslation {
                    VStack(alignment: .leading, spacing: 4) {
                        HStack(spacing: 4) {
                            Image(systemName: "character.book.closed.fill")
                                .font(.system(size: 10))
                                .foregroundStyle(palette.accentSuccess)
                            Text(l("rag.evidence.translated_badge"))
                                .plumeFont(PlumeTypography.sectionHeader)
                                .foregroundStyle(palette.accentSuccess)
                        }
                        Text(translated)
                            .plumeFont(PlumeTypography.callout)
                            .foregroundStyle(palette.inkPrimary)
                            .textSelection(.enabled)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                    .padding(9)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .background(
                        PlumeMetrics.roundedShape(PlumeMetrics.radiusSm)
                            .fill(palette.accentSuccessSoft.opacity(0.65))
                    )
                    .overlay(
                        PlumeMetrics.roundedShape(PlumeMetrics.radiusSm)
                            .strokeBorder(palette.accentSuccess.opacity(0.28), lineWidth: 1)
                    )
                }

                // Footer action buttons
                HStack(spacing: PlumeMetrics.space2) {
                    PlumeSubtlePillButton(
                        title: item.isTranslating
                            ? l("rag.evidence.translating")
                            : l("rag.evidence.translate_verify"),
                        systemImage: hasTranslation ? "checkmark.circle" : "character.book.closed",
                        isLoading: item.isTranslating
                    ) {
                        onTranslateEvidence(item.id)
                    }

                    PlumeSubtlePillButton(
                        title: l("rag.evidence.insert_quote"),
                        systemImage: "text.quote"
                    ) {
                        onInsertQuote(item, false)
                    }

                    if hasTranslation {
                        PlumeSubtlePillButton(
                            title: l("rag.evidence.insert_bilingual_quote"),
                            systemImage: "quote.bubble",
                            prominentTint: palette.accentPrimary
                        ) {
                            onInsertQuote(item, true)
                        }
                    }

                    Spacer()
                }
            }
        }
    }
}
