import AppKit
import PlumeAppCore
import PlumeModels
import PlumeReaderKit
import SwiftUI

/// Dedicated 840×580 Atelier studio modal for inspecting Raw vs AI-Enriched Markdown,
/// editing synthesized YAML tags/summary/entities, reviewing the Fact & Deep-Link Preservation Guard,
/// and applying changes back into the Knowledge Vault export plan.
package struct KnowledgeVaultAiPreviewSheetView: View {
    package let rawNote: KnowledgeVaultNote
    package let options: KnowledgeVaultOptions
    package let includeFrontmatterTags: Bool
    package let localeCode: String
    package let onApply: (_ updated: KnowledgeVaultAiEnrichment) -> Void
    package let onClear: () -> Void

    @Environment(\.dismiss) private var dismiss
    @Environment(\.plumePalette) private var palette
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    @State private var draft: KnowledgeVaultAiEnrichment
    @State private var newTagInput: String = ""
    @State private var newWikiLinkInput: String = ""
    @State private var compareMode: CompareMode = .sideBySide
    @State private var didCopyEnriched: Bool = false
    @State private var copyResetTask: Task<Void, Never>? = nil

    private enum CompareMode: String, CaseIterable, Identifiable {
        case sideBySide = "side_by_side"
        case enrichedOnly = "enriched"
        case rawOnly = "raw"

        var id: String { rawValue }
    }

    package init(
        rawNote: KnowledgeVaultNote,
        enrichment: KnowledgeVaultAiEnrichment,
        options: KnowledgeVaultOptions,
        includeFrontmatterTags: Bool,
        localeCode: String,
        onApply: @escaping (_ updated: KnowledgeVaultAiEnrichment) -> Void,
        onClear: @escaping () -> Void
    ) {
        self.rawNote = rawNote
        self.options = options
        self.includeFrontmatterTags = includeFrontmatterTags
        self.localeCode = localeCode
        self.onApply = onApply
        self.onClear = onClear
        self._draft = State(initialValue: enrichment)
    }

    private func s(_ key: String) -> String {
        KnowledgeVaultAiL10n.string(key, localeCode: localeCode)
    }

    private func sf(_ key: String, _ args: CVarArg...) -> String {
        String(
            format: KnowledgeVaultAiL10n.string(key, localeCode: localeCode),
            locale: Locale(identifier: localeCode),
            arguments: args
        )
    }

    private var liveEnrichedNote: KnowledgeVaultNote {
        KnowledgeVaultAiEngine.applyEnrichment(
            to: rawNote,
            enrichment: draft,
            options: options,
            includeFrontmatterTags: includeFrontmatterTags,
            localeCode: localeCode
        )
    }

    private var liveFactGuard: KnowledgeVaultAiFactGuardReport {
        KnowledgeVaultAiEngine.verifyFactPreservation(sourceNote: rawNote, enrichment: draft)
    }

    package var body: some View {
        VStack(spacing: 0) {
            headerBar
            Divider().overlay(palette.borderSubtle)

            HStack(spacing: 0) {
                leftMetadataColumn
                    .frame(width: 328)
                    .background(palette.canvasList)

                Rectangle()
                    .fill(palette.borderSubtle)
                    .frame(width: 1)

                rightComparisonColumn
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                    .background(palette.canvasDetail)
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)

            footerBar
        }
        .frame(width: 840, height: 580)
        .background(palette.canvasDetail)
        .onDisappear {
            copyResetTask?.cancel()
            copyResetTask = nil
        }
    }

    // MARK: - Header

    private var headerBar: some View {
        HStack(spacing: PlumeMetrics.space3) {
            ZStack {
                PlumeMetrics.roundedShape(PlumeMetrics.radiusSm + 1)
                    .fill(palette.accentAiSoft)
                PlumeMetrics.roundedShape(PlumeMetrics.radiusSm + 1)
                    .strokeBorder(palette.accentAi.opacity(palette.isDark ? 0.36 : 0.22), lineWidth: 1)
                Image(systemName: "wand.and.stars")
                    .font(.system(size: 13.5, weight: .semibold))
                    .foregroundStyle(palette.accentAi)
            }
            .frame(width: 30, height: 30)

            VStack(alignment: .leading, spacing: 1.5) {
                HStack(spacing: 6) {
                    Text(s("vault_ai.preview_sheet.title"))
                        .plumeFont(PlumeTypography.cardTitle)
                        .foregroundStyle(palette.inkPrimary)
                        .lineLimit(1)

                    pillBadge(draft.targetLanguage.nativeName, fg: palette.accentPrimary, bg: palette.accentPrimarySoft)
                    pillBadge(draft.style.localizedTitle(localeCode: localeCode), fg: palette.accentAi, bg: palette.accentAiSoft)
                }

                Text(s("vault_ai.preview_sheet.subtitle"))
                    .plumeFont(PlumeTypography.caption)
                    .foregroundStyle(palette.inkSecondary)
                    .lineLimit(1)
            }

            Spacer(minLength: PlumeMetrics.space2)

            Button {
                onClear()
                dismiss()
            } label: {
                Text(s("vault_ai.preview_sheet.clear_enrichment"))
                    .lineLimit(1)
                    .fixedSize(horizontal: true, vertical: false)
            }
            .buttonStyle(SettingsActionButtonStyle(variant: .destructive, compact: true))
        }
        .padding(.horizontal, PlumeMetrics.space4)
        .padding(.vertical, PlumeMetrics.space2 + 2)
    }

    // MARK: - Left Metadata & Fact Guard Column

    private var leftMetadataColumn: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: PlumeMetrics.space3) {
                factGuardCard

                VStack(alignment: .leading, spacing: 4) {
                    fieldLabel(s("vault_ai.preview_sheet.bilingual_title"))
                    SettingsInputField(placeholder: rawNote.title, text: $draft.bilingualTitle)
                }

                VStack(alignment: .leading, spacing: 4) {
                    fieldLabel(s("vault_ai.preview_sheet.exec_summary"))
                    TextEditor(text: $draft.executiveSummary)
                        .font(.system(size: 11.5))
                        .foregroundStyle(palette.inkPrimary)
                        .scrollContentBackground(.hidden)
                        .padding(6)
                        .frame(height: 68)
                        .background(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm).fill(palette.surfaceSubtle))
                        .overlay(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm).strokeBorder(palette.borderSubtle, lineWidth: 1))
                }

                tagsEditorSection
                wikiLinksEditorSection

                if !draft.decisions.isEmpty {
                    bulletListCard(
                        title: sf("vault_ai.preview_sheet.decisions_label", Int64(draft.decisions.count)),
                        icon: "checkmark.circle.fill",
                        tint: palette.accentSuccess,
                        items: draft.decisions
                    )
                }

                if !draft.actionItems.isEmpty {
                    bulletListCard(
                        title: sf("vault_ai.preview_sheet.actions_label", Int64(draft.actionItems.count)),
                        icon: "checklist",
                        tint: palette.accentPrimary,
                        items: draft.actionItems
                    )
                }

                if !draft.glossary.isEmpty {
                    glossaryCard
                }
            }
            .padding(PlumeMetrics.space3 + 2)
            .frame(maxWidth: .infinity, alignment: .leading)
        }
    }

    private var factGuardCard: some View {
        let guardReport = liveFactGuard
        let isOk = guardReport.isVerified
        let tint = isOk ? palette.accentSuccess : palette.accentWarning
        let soft = isOk ? palette.accentSuccessSoft : palette.accentWarningSoft

        return VStack(alignment: .leading, spacing: 6) {
            HStack(spacing: 5) {
                Image(systemName: isOk ? "checkmark.shield.fill" : "exclamationmark.triangle.fill")
                    .font(.system(size: 11.5, weight: .semibold))
                    .foregroundStyle(tint)
                Text(s("vault_ai.preview_sheet.fact_guard_title"))
                    .plumeFont(PlumeTypography.caption)
                    .fontWeight(.semibold)
                    .foregroundStyle(palette.inkPrimary)
                Spacer()
                pillBadge(
                    sf("vault_ai.guard.links_count", Int64(guardReport.preservedDeepLinks.count)),
                    fg: palette.accentPrimary,
                    bg: palette.accentPrimarySoft
                )
            }

            Text(
                isOk
                    ? sf("vault_ai.preview_sheet.fact_guard_ok", Int64(guardReport.preservedDeepLinks.count))
                    : sf("vault_ai.preview_sheet.fact_guard_warn", Int64(guardReport.missingTokens.count), Int64(guardReport.preservedDeepLinks.count))
            )
            .font(.system(size: 10.5))
            .foregroundStyle(palette.inkSecondary)
            .fixedSize(horizontal: false, vertical: true)

            if !guardReport.missingTokens.isEmpty {
                VStack(alignment: .leading, spacing: 3) {
                    Text(s("vault_ai.preview_sheet.missing_tokens"))
                        .font(.system(size: 10, weight: .semibold))
                        .foregroundStyle(tint)
                    PlumeFlowLayout(horizontalSpacing: 4, verticalSpacing: 4) {
                        ForEach(guardReport.missingTokens, id: \.self) { token in
                            pillBadge(token, fg: tint, bg: soft)
                        }
                    }
                }
            } else if !guardReport.checkedTokens.isEmpty {
                VStack(alignment: .leading, spacing: 3) {
                    Text(s("vault_ai.preview_sheet.checked_tokens"))
                        .font(.system(size: 10, weight: .semibold))
                        .foregroundStyle(palette.inkTertiary)
                    PlumeFlowLayout(horizontalSpacing: 4, verticalSpacing: 4) {
                        ForEach(guardReport.checkedTokens, id: \.self) { token in
                            pillBadge(token, fg: palette.accentSuccess, bg: palette.accentSuccessSoft)
                        }
                    }
                }
            }
        }
        .padding(PlumeMetrics.space2 + 2)
        .background(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm).fill(palette.surfaceCardElevated))
        .overlay(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm).strokeBorder(tint.opacity(0.32), lineWidth: 1))
    }

    private var tagsEditorSection: some View {
        VStack(alignment: .leading, spacing: 5) {
            fieldLabel(s("vault_ai.preview_sheet.tags_label"))
            PlumeFlowLayout(horizontalSpacing: 5, verticalSpacing: 5) {
                ForEach(draft.suggestedTags, id: \.self) { tag in
                    removableChip(label: "#\(tag)", fg: palette.accentPrimary, bg: palette.accentPrimarySoft) {
                        draft.suggestedTags.removeAll { $0 == tag }
                    }
                }
            }
            HStack(spacing: 5) {
                SettingsInputField(
                    placeholder: s("vault_ai.preview_sheet.add_tag_placeholder"),
                    text: $newTagInput,
                    commitOnBlur: false,
                    onCommit: { appendTag() }
                )
                Button(s("vault_ai.preview_sheet.add_btn")) { appendTag() }
                    .buttonStyle(SettingsActionButtonStyle(variant: .secondary, compact: true))
                    .disabled(newTagInput.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
            }
        }
    }

    private var wikiLinksEditorSection: some View {
        VStack(alignment: .leading, spacing: 5) {
            fieldLabel(s("vault_ai.preview_sheet.wikilinks_label"))
            PlumeFlowLayout(horizontalSpacing: 5, verticalSpacing: 5) {
                ForEach(draft.suggestedWikiLinks, id: \.self) { link in
                    removableChip(label: "[[\(link)]]", fg: palette.accentAi, bg: palette.accentAiSoft) {
                        draft.suggestedWikiLinks.removeAll { $0 == link }
                    }
                }
            }
            HStack(spacing: 5) {
                SettingsInputField(
                    placeholder: s("vault_ai.preview_sheet.add_link_placeholder"),
                    text: $newWikiLinkInput,
                    commitOnBlur: false,
                    onCommit: { appendWikiLink() }
                )
                Button(s("vault_ai.preview_sheet.add_btn")) { appendWikiLink() }
                    .buttonStyle(SettingsActionButtonStyle(variant: .secondary, compact: true))
                    .disabled(newWikiLinkInput.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
            }
        }
    }

    private func bulletListCard(title: String, icon: String, tint: Color, items: [String]) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            fieldLabel(title)
            VStack(alignment: .leading, spacing: 4) {
                ForEach(items, id: \.self) { item in
                    HStack(alignment: .top, spacing: 5) {
                        Image(systemName: icon)
                            .font(.system(size: 9.5, weight: .semibold))
                            .foregroundStyle(tint)
                            .padding(.top, 2)
                        Text(item)
                            .font(.system(size: 11))
                            .foregroundStyle(palette.inkPrimary)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                }
            }
            .padding(PlumeMetrics.space2)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm).fill(palette.surfaceCardElevated))
            .overlay(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm).strokeBorder(palette.borderSubtle, lineWidth: 1))
        }
    }

    private var glossaryCard: some View {
        VStack(alignment: .leading, spacing: 4) {
            fieldLabel(sf("vault_ai.preview_sheet.glossary_label", Int64(draft.glossary.count)))
            VStack(spacing: 0) {
                ForEach(Array(draft.glossary.enumerated()), id: \.element.id) { idx, term in
                    HStack(alignment: .top, spacing: 6) {
                        Text(term.sourceTerm)
                            .font(.system(size: 10.5, weight: .semibold))
                            .foregroundStyle(palette.inkPrimary)
                            .frame(width: 96, alignment: .leading)
                        Text(term.translatedTerm)
                            .font(.system(size: 10.5))
                            .foregroundStyle(palette.accentPrimary)
                            .frame(maxWidth: .infinity, alignment: .leading)
                        if !term.note.isEmpty {
                            Text(term.note)
                                .font(.system(size: 9.5))
                                .foregroundStyle(palette.inkTertiary)
                                .lineLimit(1)
                        }
                    }
                    .padding(.horizontal, 8)
                    .padding(.vertical, 5)
                    if idx < draft.glossary.count - 1 {
                        Divider().overlay(palette.borderSubtle.opacity(0.6))
                    }
                }
            }
            .background(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm).fill(palette.surfaceCardElevated))
            .overlay(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm).strokeBorder(palette.borderSubtle, lineWidth: 1))
        }
    }

    // MARK: - Right Comparison Column

    private var rightComparisonColumn: some View {
        VStack(spacing: 0) {
            HStack(spacing: PlumeMetrics.space2) {
                HStack(spacing: 2) {
                    ForEach(CompareMode.allCases) { mode in
                        let active = compareMode == mode
                        Button {
                            compareMode = mode
                        } label: {
                            Text(compareModeTitle(mode))
                                .font(.system(size: 11, weight: active ? .semibold : .regular))
                                .foregroundStyle(active ? palette.inkPrimary : palette.inkSecondary)
                                .padding(.horizontal, 9)
                                .padding(.vertical, 4)
                                .background(
                                    PlumeMetrics.roundedShape(PlumeMetrics.radiusXs)
                                        .fill(active ? palette.surfaceCardElevated : Color.clear)
                                )
                                .overlay(
                                    PlumeMetrics.roundedShape(PlumeMetrics.radiusXs)
                                        .strokeBorder(active ? palette.borderSubtle : Color.clear, lineWidth: 1)
                                )
                        }
                        .buttonStyle(.plain)
                    }
                }
                .padding(2.5)
                .background(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm).fill(palette.surfaceSubtle))

                Spacer()

                Button {
                    copyEnrichedMarkdown()
                } label: {
                    HStack(spacing: 4) {
                        Image(systemName: didCopyEnriched ? "checkmark" : "doc.on.doc")
                            .font(.system(size: 10.5, weight: .semibold))
                            .foregroundStyle(didCopyEnriched ? palette.accentSuccess : palette.inkSecondary)
                        Text(s(didCopyEnriched ? "vault_ai.preview_sheet.copied" : "vault_ai.preview_sheet.copy_enriched"))
                            .lineLimit(1)
                            .fixedSize(horizontal: true, vertical: false)
                    }
                }
                .buttonStyle(SettingsActionButtonStyle(variant: .secondary, compact: true))
            }
            .padding(.horizontal, PlumeMetrics.space3)
            .padding(.vertical, 8)

            Divider().overlay(palette.borderSubtle)

            let enrichedContent = liveEnrichedNote.markdownContent
            Group {
                switch compareMode {
                case .sideBySide:
                    HStack(spacing: PlumeMetrics.space2) {
                        markdownPreviewBox(
                            title: s("vault_ai.preview_sheet.raw_pane_title"),
                            markdown: rawNote.markdownContent,
                            accentBorder: false
                        )
                        markdownPreviewBox(
                            title: s("vault_ai.preview_sheet.enriched_pane_title"),
                            markdown: enrichedContent,
                            accentBorder: true
                        )
                    }
                case .enrichedOnly:
                    markdownPreviewBox(
                        title: s("vault_ai.preview_sheet.enriched_pane_title"),
                        markdown: enrichedContent,
                        accentBorder: true
                    )
                case .rawOnly:
                    markdownPreviewBox(
                        title: s("vault_ai.preview_sheet.raw_pane_title"),
                        markdown: rawNote.markdownContent,
                        accentBorder: false
                    )
                }
            }
            .padding(PlumeMetrics.space3)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
    }

    private func markdownPreviewBox(title: String, markdown: String, accentBorder: Bool) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack {
                Text(title)
                    .font(.system(size: 10.5, weight: .semibold))
                    .foregroundStyle(accentBorder ? palette.accentAi : palette.inkSecondary)
                Spacer()
                Text(ByteCountFormatter.string(fromByteCount: Int64(markdown.utf8.count), countStyle: .file))
                    .font(.system(size: 10))
                    .foregroundStyle(palette.inkTertiary)
                    .monospacedDigit()
            }
            .padding(.horizontal, 10)
            .padding(.vertical, 6)
            .background(palette.surfaceSubtle.opacity(0.6))

            Divider().overlay(palette.borderSubtle)

            ScrollView([.vertical, .horizontal]) {
                Text(markdown)
                    .font(.system(size: 11.5, weight: .regular, design: .monospaced))
                    .foregroundStyle(palette.inkPrimary)
                    .textSelection(.enabled)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(10)
            }
        }
        .background(palette.surfaceCard)
        .clipShape(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm))
        .overlay(
            PlumeMetrics.roundedShape(PlumeMetrics.radiusSm)
                .strokeBorder(accentBorder ? palette.accentAi.opacity(0.35) : palette.borderSubtle, lineWidth: 1)
        )
    }

    // MARK: - Footer

    private var footerBar: some View {
        SettingsFooterBar {
            Text(rawNote.relativePath)
                .font(.system(size: 11, design: .monospaced))
                .foregroundStyle(palette.inkTertiary)
                .lineLimit(1)

            Spacer(minLength: PlumeMetrics.space2)

            Button {
                dismiss()
            } label: {
                Text(s("vault_ai.preview_sheet.cancel"))
            }
            .buttonStyle(SettingsActionButtonStyle(variant: .secondary, compact: true))
            .keyboardShortcut(.escape, modifiers: [])

            Button {
                var finalized = draft
                finalized.factGuard = liveFactGuard
                onApply(finalized)
                dismiss()
            } label: {
                HStack(spacing: 5) {
                    Image(systemName: "checkmark")
                        .font(.system(size: 10.5, weight: .semibold))
                    Text(s("vault_ai.preview_sheet.apply"))
                }
            }
            .buttonStyle(SettingsActionButtonStyle(variant: .primary, compact: true))
        }
    }

    // MARK: - Helpers

    private func compareModeTitle(_ mode: CompareMode) -> String {
        switch mode {
        case .sideBySide: s("vault_ai.preview_sheet.view_side_by_side")
        case .enrichedOnly: s("vault_ai.preview_sheet.view_enriched")
        case .rawOnly: s("vault_ai.preview_sheet.view_raw")
        }
    }

    private func fieldLabel(_ text: String) -> some View {
        Text(text)
            .plumeFont(PlumeTypography.sectionHeader)
            .foregroundStyle(palette.inkSecondary)
    }

    private func pillBadge(_ text: String, fg: Color, bg: Color) -> some View {
        Text(text)
            .font(.system(size: 9.5, weight: .semibold))
            .foregroundStyle(fg)
            .padding(.horizontal, 6)
            .padding(.vertical, 2)
            .background(Capsule().fill(bg))
            .lineLimit(1)
            .fixedSize()
    }

    private func removableChip(label: String, fg: Color, bg: Color, onRemove: @escaping () -> Void) -> some View {
        HStack(spacing: 4) {
            Text(label)
                .font(.system(size: 10.5, weight: .medium))
                .lineLimit(1)
            Button(action: onRemove) {
                Image(systemName: "xmark")
                    .font(.system(size: 8, weight: .bold))
            }
            .buttonStyle(.plain)
        }
        .foregroundStyle(fg)
        .padding(.horizontal, 7)
        .padding(.vertical, 3)
        .background(Capsule().fill(bg))
        .fixedSize()
    }

    private func appendTag() {
        let cleaned = newTagInput
            .trimmingCharacters(in: .whitespacesAndNewlines)
            .replacingOccurrences(of: "#", with: "")
            .replacingOccurrences(of: " ", with: "-")
            .lowercased()
        guard !cleaned.isEmpty else { return }
        if !draft.suggestedTags.contains(cleaned) {
            draft.suggestedTags.append(cleaned)
        }
        newTagInput = ""
    }

    private func appendWikiLink() {
        let cleaned = newWikiLinkInput
            .trimmingCharacters(in: .whitespacesAndNewlines)
            .replacingOccurrences(of: "[[", with: "")
            .replacingOccurrences(of: "]]", with: "")
        guard !cleaned.isEmpty else { return }
        if !draft.suggestedWikiLinks.contains(where: { $0.lowercased() == cleaned.lowercased() }) {
            draft.suggestedWikiLinks.append(cleaned)
        }
        newWikiLinkInput = ""
    }

    private func copyEnrichedMarkdown() {
        let pasteboard = NSPasteboard.general
        pasteboard.clearContents()
        pasteboard.setString(liveEnrichedNote.markdownContent, forType: .string)

        copyResetTask?.cancel()
        PlumeMotion.perform(PlumeMotion.snappy, reduceMotion: reduceMotion) {
            didCopyEnriched = true
        }
        copyResetTask = Task { @MainActor in
            try? await Task.sleep(for: .seconds(2))
            guard !Task.isCancelled else { return }
            PlumeMotion.perform(PlumeMotion.snappy, reduceMotion: reduceMotion) {
                didCopyEnriched = false
            }
        }
    }
}
