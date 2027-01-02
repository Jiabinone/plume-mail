import PlumeAppCore
import PlumeAttachmentsKit
import PlumeModels
import SwiftUI

// MARK: - 1. Multi-Select Attachment Picker Card

package struct AttachmentBilingualPackPickerCard: View {
    package let candidates: [AttachmentPackItemCandidate]
    package let selectedIds: Set<String>
    package let activePreset: AttachmentPackSelectionPreset?
    package let localeCode: String
    package let isRunning: Bool
    package let onToggleCandidate: (String) -> Void
    package let onApplyPreset: (AttachmentPackSelectionPreset) -> Void
    package let onSelectAll: () -> Void
    package let onClearAll: () -> Void
    package let onLoadDemo: () -> Void

    @Environment(\.plumePalette) private var palette

    package init(
        candidates: [AttachmentPackItemCandidate],
        selectedIds: Set<String>,
        activePreset: AttachmentPackSelectionPreset?,
        localeCode: String,
        isRunning: Bool,
        onToggleCandidate: @escaping (String) -> Void,
        onApplyPreset: @escaping (AttachmentPackSelectionPreset) -> Void,
        onSelectAll: @escaping () -> Void,
        onClearAll: @escaping () -> Void,
        onLoadDemo: @escaping () -> Void
    ) {
        self.candidates = candidates
        self.selectedIds = selectedIds
        self.activePreset = activePreset
        self.localeCode = localeCode
        self.isRunning = isRunning
        self.onToggleCandidate = onToggleCandidate
        self.onApplyPreset = onApplyPreset
        self.onSelectAll = onSelectAll
        self.onClearAll = onClearAll
        self.onLoadDemo = onLoadDemo
    }

    package var body: some View {
        PlumeGlassCard(
            cornerRadius: PlumeMetrics.radiusMd,
            padding: EdgeInsets(
                top: PlumeMetrics.space3,
                leading: PlumeMetrics.space4,
                bottom: PlumeMetrics.space3,
                trailing: PlumeMetrics.space4
            ),
            elevation: .card
        ) {
            VStack(alignment: .leading, spacing: PlumeMetrics.space2 + 2) {
                headerRow
                if candidates.isEmpty {
                    emptyState
                } else {
                    presetRow
                    candidateList
                }
            }
        }
    }

    private var headerRow: some View {
        HStack(spacing: PlumeMetrics.space2) {
            VStack(alignment: .leading, spacing: 2) {
                Text(l("bpack.picker.heading"))
                    .plumeFont(PlumeTypography.cardTitle)
                    .foregroundStyle(palette.inkPrimary)
                Text(l("bpack.picker.subtitle"))
                    .plumeFont(PlumeTypography.caption)
                    .foregroundStyle(palette.inkSecondary)
            }
            Spacer(minLength: PlumeMetrics.space2)

            if !candidates.isEmpty {
                Button(l("bpack.picker.select_all"), action: onSelectAll)
                    .buttonStyle(SettingsActionButtonStyle(variant: .secondary, compact: true))
                    .disabled(isRunning)
                Button(l("bpack.picker.clear_all"), action: onClearAll)
                    .buttonStyle(SettingsActionButtonStyle(variant: .secondary, compact: true))
                    .disabled(isRunning || selectedIds.isEmpty)
            }
        }
    }

    private var presetRow: some View {
        AttachmentFlowLayout(horizontalSpacing: 6, verticalSpacing: 6) {
            ForEach(AttachmentPackSelectionPreset.allCases) { preset in
                let isActive = activePreset == preset
                Button {
                    onApplyPreset(preset)
                } label: {
                    HStack(spacing: 4) {
                        Image(systemName: preset.systemImage)
                            .font(.system(size: 10, weight: .semibold))
                            .foregroundStyle(isActive ? palette.accentAi : palette.inkTertiary)
                        Text(preset.localizedTitle(localeCode: localeCode))
                            .plumeFont(PlumeTypography.timestamp)
                            .fontWeight(isActive ? .semibold : .medium)
                    }
                    .foregroundStyle(isActive ? palette.inkPrimary : palette.inkSecondary)
                    .padding(.horizontal, 9)
                    .padding(.vertical, 4)
                    .background(Capsule().fill(isActive ? palette.surfaceSelection : palette.surfaceSubtle))
                    .overlay(
                        Capsule().strokeBorder(
                            isActive ? palette.surfaceSelectionBorder : palette.borderSubtle,
                            lineWidth: 1
                        )
                    )
                }
                .buttonStyle(PlumePressButtonStyle())
                .focusEffectDisabled()
                .disabled(isRunning)
            }
        }
    }

    private var candidateList: some View {
        VStack(spacing: 5) {
            ForEach(candidates.prefix(12)) { cand in
                let isSelected = selectedIds.contains(cand.id)
                Button {
                    onToggleCandidate(cand.id)
                } label: {
                    HStack(spacing: PlumeMetrics.space2 + 2) {
                        Image(systemName: isSelected ? "checkmark.circle.fill" : "circle")
                            .font(.system(size: 14, weight: .semibold))
                            .foregroundStyle(isSelected ? palette.accentAi : palette.inkTertiary)

                        Image(systemName: cand.category.systemImage)
                            .font(.system(size: 11.5, weight: .semibold))
                            .foregroundStyle(palette.accentPrimary)

                        VStack(alignment: .leading, spacing: 1) {
                            Text(cand.filename)
                                .plumeFont(PlumeTypography.callout)
                                .fontWeight(.semibold)
                                .foregroundStyle(palette.inkPrimary)
                                .lineLimit(1)
                                .truncationMode(.middle)
                            Text("\(cand.senderDisplay) · \(cand.formattedSize(localeCode: localeCode))")
                                .plumeFont(PlumeTypography.timestamp)
                                .foregroundStyle(palette.inkTertiary)
                                .lineLimit(1)
                        }

                        Spacer(minLength: PlumeMetrics.space2)

                        let langLabel = AttachmentBilingualPackEngine.languageDisplayName(
                            cand.detectedLanguage,
                            localeCode: localeCode
                        )
                        pill(langLabel, fg: palette.accentPrimary, bg: palette.accentPrimarySoft)

                        pill(
                            cand.isIndexedContent ? l("bpack.picker.indexed_badge") : l("bpack.picker.metadata_badge"),
                            fg: cand.isIndexedContent ? palette.accentSuccess : palette.inkSecondary,
                            bg: cand.isIndexedContent ? palette.accentSuccessSoft : palette.surfaceSubtle
                        )
                    }
                    .padding(.horizontal, 10)
                    .padding(.vertical, 6)
                    .background(
                        PlumeMetrics.roundedShape(PlumeMetrics.radiusSm)
                            .fill(isSelected ? palette.surfaceSelection : palette.surfaceSubtle.opacity(0.65))
                    )
                    .overlay(
                        PlumeMetrics.roundedShape(PlumeMetrics.radiusSm)
                            .strokeBorder(isSelected ? palette.surfaceSelectionBorder : palette.borderSubtle, lineWidth: 1)
                    )
                }
                .buttonStyle(.plain)
                .focusEffectDisabled()
                .disabled(isRunning)
            }
        }
    }

    private var emptyState: some View {
        HStack(spacing: PlumeMetrics.space3) {
            Text(l("bpack.picker.empty"))
                .plumeFont(PlumeTypography.caption)
                .foregroundStyle(palette.inkSecondary)
            Spacer(minLength: 0)
            Button(l("bpack.picker.load_demo"), action: onLoadDemo)
                .buttonStyle(SettingsActionButtonStyle(variant: .primary, compact: true))
        }
        .padding(.vertical, PlumeMetrics.space2)
    }

    private func pill(_ text: String, fg: Color, bg: Color) -> some View {
        Text(text)
            .plumeFont(PlumeTypography.timestamp)
            .fontWeight(.semibold)
            .foregroundStyle(fg)
            .padding(.horizontal, 7)
            .padding(.vertical, 2)
            .background(Capsule().fill(bg))
            .fixedSize(horizontal: true, vertical: false)
    }

    private func l(_ key: String) -> String {
        AttachmentBilingualPackL10n.string(key, localeCode: localeCode)
    }
}

// MARK: - 2. Cross-Document Shared Term Pre-Scan Card

package struct AttachmentBilingualPackGlossaryCard: View {
    package let sharedTerms: [AttachmentPackSharedTerm]
    package let localeCode: String
    package let isRunning: Bool
    package let onUpdateTarget: (String, String) -> Void
    package let onLockTerm: (AttachmentPackSharedTerm) -> Void

    @Environment(\.plumePalette) private var palette

    package init(
        sharedTerms: [AttachmentPackSharedTerm],
        localeCode: String,
        isRunning: Bool,
        onUpdateTarget: @escaping (String, String) -> Void,
        onLockTerm: @escaping (AttachmentPackSharedTerm) -> Void
    ) {
        self.sharedTerms = sharedTerms
        self.localeCode = localeCode
        self.isRunning = isRunning
        self.onUpdateTarget = onUpdateTarget
        self.onLockTerm = onLockTerm
    }

    package var body: some View {
        PlumeGlassCard(
            cornerRadius: PlumeMetrics.radiusMd,
            padding: EdgeInsets(
                top: PlumeMetrics.space3,
                leading: PlumeMetrics.space4,
                bottom: PlumeMetrics.space3,
                trailing: PlumeMetrics.space4
            ),
            elevation: .card,
            accentBarColor: palette.accentAi
        ) {
            VStack(alignment: .leading, spacing: PlumeMetrics.space2 + 2) {
                VStack(alignment: .leading, spacing: 2) {
                    Text(l("bpack.glossary.heading"))
                        .plumeFont(PlumeTypography.cardTitle)
                        .foregroundStyle(palette.inkPrimary)
                    Text(l("bpack.glossary.subtitle"))
                        .plumeFont(PlumeTypography.caption)
                        .foregroundStyle(palette.inkSecondary)
                }

                if sharedTerms.isEmpty {
                    Text(l("bpack.glossary.empty"))
                        .plumeFont(PlumeTypography.caption)
                        .foregroundStyle(palette.inkTertiary)
                        .padding(.vertical, 4)
                } else {
                    VStack(spacing: 6) {
                        ForEach(sharedTerms) { term in
                            termRow(term)
                        }
                    }
                }
            }
        }
    }

    private func termRow(_ term: AttachmentPackSharedTerm) -> some View {
        HStack(spacing: PlumeMetrics.space2) {
            VStack(alignment: .leading, spacing: 2) {
                HStack(spacing: 6) {
                    Text(term.sourceTerm)
                        .plumeFont(PlumeTypography.callout)
                        .fontWeight(.semibold)
                        .foregroundStyle(palette.inkPrimary)

                    badge(lf("bpack.glossary.docs_count", Int64(term.documentIds.count)), fg: palette.accentPrimary, bg: palette.accentPrimarySoft)
                    badge(lf("bpack.glossary.occurrences", Int64(term.occurrenceCount)), fg: palette.inkSecondary, bg: palette.surfaceSubtle)
                }
                Text(term.documentNames.joined(separator: " · "))
                    .plumeFont(PlumeTypography.timestamp)
                    .foregroundStyle(palette.inkTertiary)
                    .lineLimit(1)
                    .truncationMode(.middle)
            }
            .frame(minWidth: 210, alignment: .leading)

            TextField(
                l("bpack.glossary.target_placeholder"),
                text: Binding(
                    get: { term.preserveOriginal ? "" : term.suggestedTarget },
                    set: { onUpdateTarget(term.id, $0) }
                )
            )
            .textFieldStyle(.plain)
            .plumeFont(PlumeTypography.caption)
            .foregroundStyle(palette.inkPrimary)
            .padding(.horizontal, 8)
            .padding(.vertical, 5)
            .background(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm).fill(palette.surfaceSubtle))
            .overlay(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm).strokeBorder(palette.borderSubtle, lineWidth: 1))
            .disabled(isRunning)

            if term.isLockedToGlossary {
                HStack(spacing: 4) {
                    Image(systemName: "lock.fill")
                        .font(.system(size: 10, weight: .semibold))
                    Text(l("bpack.glossary.locked_badge"))
                        .plumeFont(PlumeTypography.timestamp)
                        .fontWeight(.semibold)
                }
                .foregroundStyle(palette.accentSuccess)
                .padding(.horizontal, 9)
                .padding(.vertical, 5)
                .background(Capsule().fill(palette.accentSuccessSoft))
                .fixedSize(horizontal: true, vertical: false)
            } else {
                Button {
                    onLockTerm(term)
                } label: {
                    Label(l("bpack.glossary.lock_button"), systemImage: "lock")
                }
                .buttonStyle(SettingsActionButtonStyle(variant: .secondary, compact: true))
                .disabled(isRunning)
                .fixedSize(horizontal: true, vertical: false)
            }
        }
        .padding(.horizontal, 10)
        .padding(.vertical, 6)
        .background(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm).fill(palette.surfaceSubtle.opacity(0.45)))
    }

    private func badge(_ text: String, fg: Color, bg: Color) -> some View {
        Text(text)
            .plumeFont(PlumeTypography.timestamp)
            .fontWeight(.semibold)
            .foregroundStyle(fg)
            .padding(.horizontal, 6)
            .padding(.vertical, 1.5)
            .background(Capsule().fill(bg))
            .fixedSize(horizontal: true, vertical: false)
    }

    private func l(_ key: String) -> String {
        AttachmentBilingualPackL10n.string(key, localeCode: localeCode)
    }

    private func lf(_ key: String, _ args: CVarArg...) -> String {
        String(format: l(key), locale: Locale(identifier: localeCode), arguments: args)
    }
}

// MARK: - 3. Live Batch Progress Strip

package struct AttachmentBilingualPackProgressBar: View {
    package let progress: AttachmentPackRunProgress
    package let localeCode: String
    package let onStop: () -> Void

    @Environment(\.plumePalette) private var palette

    package init(
        progress: AttachmentPackRunProgress,
        localeCode: String,
        onStop: @escaping () -> Void
    ) {
        self.progress = progress
        self.localeCode = localeCode
        self.onStop = onStop
    }

    package var body: some View {
        PlumeGlassCard(
            cornerRadius: PlumeMetrics.radiusMd,
            padding: EdgeInsets(
                top: PlumeMetrics.space2 + 2,
                leading: PlumeMetrics.space4,
                bottom: PlumeMetrics.space2 + 2,
                trailing: PlumeMetrics.space4
            ),
            elevation: .flat
        ) {
            VStack(alignment: .leading, spacing: 6) {
                HStack(spacing: PlumeMetrics.space2) {
                    if progress.isRunning {
                        ProgressView().controlSize(.small)
                        Text(lf("bpack.progress.translating", progress.currentFilename))
                            .plumeFont(PlumeTypography.caption)
                            .fontWeight(.semibold)
                            .foregroundStyle(palette.inkPrimary)
                            .lineLimit(1)
                    } else if progress.wasCancelled {
                        Image(systemName: "stop.circle.fill")
                            .font(.system(size: 12, weight: .semibold))
                            .foregroundStyle(palette.accentWarning)
                        Text(lf("bpack.progress.cancelled", Int64(progress.completedCount), Int64(progress.totalCount)))
                            .plumeFont(PlumeTypography.caption)
                            .fontWeight(.semibold)
                            .foregroundStyle(palette.inkPrimary)
                    } else {
                        Image(systemName: "checkmark.circle.fill")
                            .font(.system(size: 12, weight: .semibold))
                            .foregroundStyle(palette.accentSuccess)
                        Text(lf("bpack.progress.completed", Int64(progress.completedCount), Int64(progress.totalCount)))
                            .plumeFont(PlumeTypography.caption)
                            .fontWeight(.semibold)
                            .foregroundStyle(palette.inkPrimary)
                    }

                    Spacer(minLength: PlumeMetrics.space2)

                    Text(lf("bpack.progress.counter", Int64(progress.completedCount), Int64(progress.totalCount)))
                        .plumeFont(PlumeTypography.badgeCount)
                        .foregroundStyle(palette.inkSecondary)

                    if progress.isRunning {
                        Button(l("bpack.controls.stop_batch"), action: onStop)
                            .buttonStyle(SettingsActionButtonStyle(variant: .destructive, compact: true))
                    }
                }

                ProgressView(value: progress.fractionCompleted)
                    .tint(progress.wasCancelled ? palette.accentWarning : palette.accentAi)
            }
        }
    }

    private func l(_ key: String) -> String {
        AttachmentBilingualPackL10n.string(key, localeCode: localeCode)
    }

    private func lf(_ key: String, _ args: CVarArg...) -> String {
        String(format: l(key), locale: Locale(identifier: localeCode), arguments: args)
    }
}

// MARK: - 4. Parallel Bilingual Document Viewer Card

package struct AttachmentBilingualPackViewerCard: View {
    package let items: [AttachmentPackTranslationItem]
    @Binding package var activeAttachmentId: String?
    package let localeCode: String
    package let hubAttachmentIds: Set<String>
    package let onJumpToHub: (String) -> Void

    @Environment(\.plumePalette) private var palette

    package init(
        items: [AttachmentPackTranslationItem],
        activeAttachmentId: Binding<String?>,
        localeCode: String,
        hubAttachmentIds: Set<String>,
        onJumpToHub: @escaping (String) -> Void
    ) {
        self.items = items
        self._activeAttachmentId = activeAttachmentId
        self.localeCode = localeCode
        self.hubAttachmentIds = hubAttachmentIds
        self.onJumpToHub = onJumpToHub
    }

    private var activeItem: AttachmentPackTranslationItem? {
        if let activeAttachmentId, let hit = items.first(where: { $0.attachmentId == activeAttachmentId }) {
            return hit
        }
        return items.first
    }

    package var body: some View {
        PlumeGlassCard(
            cornerRadius: PlumeMetrics.radiusMd,
            padding: EdgeInsets(
                top: PlumeMetrics.space3,
                leading: PlumeMetrics.space4,
                bottom: PlumeMetrics.space4,
                trailing: PlumeMetrics.space4
            ),
            elevation: .card
        ) {
            VStack(alignment: .leading, spacing: PlumeMetrics.space3) {
                Text(l("bpack.viewer.heading"))
                    .plumeFont(PlumeTypography.cardTitle)
                    .foregroundStyle(palette.inkPrimary)

                tabStrip

                if let item = activeItem {
                    documentHeader(item)
                    summaryBox(item)
                    parallelGrid(item)
                }
            }
        }
    }

    private var tabStrip: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 6) {
                ForEach(items) { item in
                    let isSelected = activeItem?.attachmentId == item.attachmentId
                    Button {
                        activeAttachmentId = item.attachmentId
                    } label: {
                        HStack(spacing: 5) {
                            Circle()
                                .fill(item.factGuardStatus.isAllPreserved ? palette.accentSuccess : palette.accentWarning)
                                .frame(width: 6, height: 6)
                            Text(item.filename)
                                .plumeFont(PlumeTypography.caption)
                                .fontWeight(isSelected ? .semibold : .medium)
                                .lineLimit(1)
                                .truncationMode(.middle)
                        }
                        .foregroundStyle(isSelected ? palette.inkPrimary : palette.inkSecondary)
                        .padding(.horizontal, 10)
                        .padding(.vertical, 5)
                        .background(Capsule().fill(isSelected ? palette.surfaceSelection : palette.surfaceSubtle))
                        .overlay(
                            Capsule().strokeBorder(
                                isSelected ? palette.surfaceSelectionBorder : palette.borderSubtle,
                                lineWidth: 1
                            )
                        )
                    }
                    .buttonStyle(PlumePressButtonStyle())
                    .focusEffectDisabled()
                }
            }
        }
    }

    private func documentHeader(_ item: AttachmentPackTranslationItem) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack(spacing: PlumeMetrics.space2) {
                VStack(alignment: .leading, spacing: 2) {
                    Text(item.translatedTitle)
                        .plumeFont(PlumeTypography.callout)
                        .fontWeight(.semibold)
                        .foregroundStyle(palette.inkPrimary)
                    let srcLang = AttachmentBilingualPackEngine.languageDisplayName(item.sourceLanguage, localeCode: localeCode)
                    Text("\(item.filename) · \(srcLang) → \(item.targetLanguage.nativeName)")
                        .plumeFont(PlumeTypography.timestamp)
                        .foregroundStyle(palette.inkTertiary)
                }

                Spacer(minLength: PlumeMetrics.space2)

                if hubAttachmentIds.contains(item.attachmentId) {
                    Button {
                        onJumpToHub(item.attachmentId)
                    } label: {
                        Label(l("bpack.viewer.jump_to_hub"), systemImage: "arrow.up.right.square")
                    }
                    .buttonStyle(SettingsActionButtonStyle(variant: .secondary, compact: true))
                }
            }

            AttachmentFlowLayout(horizontalSpacing: 5, verticalSpacing: 5) {
                factGuardBadge(item.factGuardStatus)

                pill(
                    item.isFromDemo ? l("bpack.viewer.demo_tag") : l("bpack.viewer.live_tag"),
                    fg: palette.accentAi,
                    bg: palette.accentAiSoft
                )

                pill(
                    lf("bpack.viewer.latency_ms", Int64(item.latencyMs)),
                    fg: palette.inkSecondary,
                    bg: palette.surfaceSubtle
                )

                ForEach(item.matchedGlossaryTerms, id: \.self) { term in
                    pill("\(l("bpack.viewer.glossary_hits")): \(term)", fg: palette.accentPrimary, bg: palette.accentPrimarySoft)
                }
            }
        }
    }

    private func factGuardBadge(_ guardSummary: AttachmentPackFactGuardSummary) -> some View {
        let text: String
        let fg: Color
        let bg: Color
        if guardSummary.checkedCount == 0 {
            text = l("bpack.viewer.fact_guard_none")
            fg = palette.inkSecondary
            bg = palette.surfaceSubtle
        } else if guardSummary.isAllPreserved {
            text = lf("bpack.viewer.fact_guard_pass", Int64(guardSummary.preservedCount), Int64(guardSummary.checkedCount))
            fg = palette.accentSuccess
            bg = palette.accentSuccessSoft
        } else {
            text = lf("bpack.viewer.fact_guard_warn", guardSummary.missingTokens.joined(separator: ", "))
            fg = palette.accentWarning
            bg = palette.accentWarningSoft
        }
        return pill(text, fg: fg, bg: bg)
    }

    private func summaryBox(_ item: AttachmentPackTranslationItem) -> some View {
        VStack(alignment: .leading, spacing: 3) {
            Text(l("bpack.viewer.summary_heading"))
                .plumeFont(PlumeTypography.timestamp)
                .fontWeight(.semibold)
                .foregroundStyle(palette.inkTertiary)
            Text(item.executiveSummary)
                .plumeFont(PlumeTypography.callout)
                .foregroundStyle(palette.inkPrimary)
                .textSelection(.enabled)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(PlumeMetrics.space2 + 2)
        .background(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm + 1).fill(palette.surfaceSubtle))
    }

    private func parallelGrid(_ item: AttachmentPackTranslationItem) -> some View {
        VStack(spacing: 8) {
            HStack(spacing: PlumeMetrics.space3) {
                Text(l("bpack.viewer.original_col"))
                    .plumeFont(PlumeTypography.sectionHeader)
                    .foregroundStyle(palette.inkTertiary)
                    .frame(maxWidth: .infinity, alignment: .leading)
                Text(l("bpack.viewer.translated_col"))
                    .plumeFont(PlumeTypography.sectionHeader)
                    .foregroundStyle(palette.accentAi)
                    .frame(maxWidth: .infinity, alignment: .leading)
            }

            ForEach(item.parallelSegments) { seg in
                HStack(alignment: .top, spacing: PlumeMetrics.space3) {
                    VStack(alignment: .leading, spacing: 4) {
                        Text(lf("bpack.viewer.segment_label", Int64(seg.index)))
                            .plumeFont(PlumeTypography.timestamp)
                            .foregroundStyle(palette.inkTertiary)
                        Text(seg.originalText)
                            .plumeFont(PlumeTypography.caption)
                            .foregroundStyle(palette.inkSecondary)
                            .textSelection(.enabled)
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(PlumeMetrics.space2 + 2)
                    .background(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm).fill(palette.surfaceSubtle))

                    VStack(alignment: .leading, spacing: 4) {
                        if !seg.note.isEmpty {
                            Text(seg.note)
                                .plumeFont(PlumeTypography.timestamp)
                                .fontWeight(.semibold)
                                .foregroundStyle(palette.accentAi)
                        }
                        Text(seg.translatedText)
                            .plumeFont(PlumeTypography.callout)
                            .foregroundStyle(palette.inkPrimary)
                            .textSelection(.enabled)
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(PlumeMetrics.space2 + 2)
                    .background(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm).fill(palette.accentAiSoft.opacity(0.45)))
                    .overlay(
                        PlumeMetrics.roundedShape(PlumeMetrics.radiusSm)
                            .strokeBorder(palette.accentAi.opacity(0.18), lineWidth: 1)
                    )
                }
            }
        }
    }

    private func pill(_ text: String, fg: Color, bg: Color) -> some View {
        Text(text)
            .plumeFont(PlumeTypography.timestamp)
            .fontWeight(.semibold)
            .foregroundStyle(fg)
            .padding(.horizontal, 7)
            .padding(.vertical, 2.5)
            .background(Capsule().fill(bg))
            .fixedSize(horizontal: true, vertical: false)
    }

    private func l(_ key: String) -> String {
        AttachmentBilingualPackL10n.string(key, localeCode: localeCode)
    }

    private func lf(_ key: String, _ args: CVarArg...) -> String {
        String(format: l(key), locale: Locale(identifier: localeCode), arguments: args)
    }
}
