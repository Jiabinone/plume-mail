import AppKit
import PlumeAppCore
import PlumeClient
import PlumeComposeKit
import PlumeModels
import SwiftUI

/// Spacious Plume Atelier studio sheet (`640×540` min) for Compose image attachment
/// Vision OCR leak clearance, bilingual side-by-side transcript verification, and Safe-Send cover notes.
struct ComposeImageOcrAiStudioSheetView: View {
    let store: AppStore?
    let imageAttachments: [ComposeAttachment]
    let composeSubject: String
    let composeBody: String
    let localeCode: String
    let isDemoActive: Bool

    @Binding var scanResults: [UUID: ComposeImageOcrScanResult]
    @Binding var auditReports: [UUID: ComposeImageOcrAuditReport]
    @Binding var selectedAttachmentId: UUID?
    @Binding var targetLanguage: ComposeImageOcrTargetLanguage

    let isScanning: Bool
    let isAuditing: Bool
    let isTranslating: Bool
    let errorMessage: String?

    let onRunAudit: (UUID) async -> Void
    let onTranslateLines: (UUID) async -> Void
    let onInsertCoverNote: ((String) -> Void)?

    @Environment(\.dismiss) private var dismiss
    @Environment(\.openSettings) private var openSettings
    @Environment(\.plumePalette) private var palette

    @State private var editedCoverNote: String = ""
    @State private var editedBackTranslation: String = ""
    @State private var copiedFeedback: Bool = false
    @State private var copyTask: Task<Void, Never>? = nil

    private var activeAttachment: ComposeAttachment? {
        if let selectedAttachmentId,
           let match = imageAttachments.first(where: { $0.id == selectedAttachmentId }) {
            return match
        }
        return imageAttachments.first
    }

    private var activeScan: ComposeImageOcrScanResult? {
        guard let id = activeAttachment?.id else { return nil }
        return scanResults[id]
    }

    private var activeReport: ComposeImageOcrAuditReport? {
        guard let id = activeAttachment?.id else { return nil }
        return auditReports[id]
    }

    private var isAiEnabled: Bool { store?.settings.ai.enabled ?? false }
    private var isLocalEndpoint: Bool { store?.settings.ai.isLocalEndpoint ?? false }
    private var endpointHost: String { store?.settings.ai.endpointDisplayHost ?? "AI" }
    private var isCloudBlockedByPrivacy: Bool {
        (store?.composeTranslateLocalOnly ?? false) && isAiEnabled && !isLocalEndpoint
    }

    private var resolvedTarget: TranslationTargetLanguage {
        targetLanguage.resolvedTarget(
            detectedLanguages: activeScan?.detectedLanguages ?? [],
            composeSubject: composeSubject,
            composeBody: composeBody,
            uiLocale: localeCode
        )
    }

    private var effectiveVerdict: ComposeImageLeakSeverity {
        activeReport?.verdict ?? activeScan?.highestSeverity ?? .safe
    }

    private var effectiveFindings: [ComposeImageVisualLeakFinding] {
        activeReport?.findings ?? activeScan?.localFindings ?? []
    }

    private func l(_ key: String) -> String {
        ComposeImageOcrAiL10n.string(key, localeCode: localeCode)
    }

    private func lf(_ key: String, _ args: CVarArg...) -> String {
        let template = ComposeImageOcrAiL10n.string(key, localeCode: localeCode)
        return String(format: template, locale: Locale(identifier: localeCode), arguments: args)
    }

    var body: some View {
        VStack(spacing: 0) {
            headerBar
            Divider().overlay(palette.borderSubtle)
            controlsBar
            Divider().overlay(palette.borderSubtle)

            ScrollView(.vertical, showsIndicators: true) {
                VStack(alignment: .leading, spacing: PlumeMetrics.space3) {
                    statusBanners
                    verdictCard
                    findingsSection
                    transcriptSection
                    checklistSection
                    coverNoteSection
                }
                .padding(PlumeMetrics.space4)
            }
            .background(palette.canvasDetail)

            SettingsFooterBar { footerContent }
        }
        .frame(minWidth: 680, idealWidth: 740, minHeight: 560, idealHeight: 610)
        .background(palette.canvasDetail)
        .task {
            TranslationGlossaryStore.shared.configureForDemoIfNeeded(isDemo: isDemoActive, localeCode: localeCode)
            if selectedAttachmentId == nil {
                selectedAttachmentId = imageAttachments.first?.id
            }
            syncCoverNoteFromActiveReport()
            if let id = activeAttachment?.id, activeReport == nil {
                await onRunAudit(id)
                syncCoverNoteFromActiveReport()
            }
        }
        .onChange(of: activeReport) { _, _ in
            syncCoverNoteFromActiveReport()
        }
        .onChange(of: selectedAttachmentId) { _, newId in
            syncCoverNoteFromActiveReport()
            if let newId, auditReports[newId] == nil {
                Task {
                    await onRunAudit(newId)
                    syncCoverNoteFromActiveReport()
                }
            }
        }
        .onChange(of: targetLanguage) { _, _ in
            if let id = activeAttachment?.id {
                Task {
                    await onRunAudit(id)
                    syncCoverNoteFromActiveReport()
                }
            }
        }
        .onDisappear {
            copyTask?.cancel()
            copyTask = nil
        }
    }

    // MARK: - Header & Controls

    private var headerBar: some View {
        HStack(spacing: PlumeMetrics.space2 + 2) {
            ZStack {
                PlumeMetrics.roundedShape(PlumeMetrics.radiusSm + 1).fill(palette.accentAiSoft)
                PlumeMetrics.roundedShape(PlumeMetrics.radiusSm + 1)
                    .strokeBorder(palette.accentAi.opacity(palette.isDark ? 0.36 : 0.24), lineWidth: 1)
                Image(systemName: "doc.viewfinder.fill")
                    .font(.system(size: 14, weight: .semibold))
                    .foregroundStyle(palette.accentAi)
            }
            .frame(width: 30, height: 30)

            VStack(alignment: .leading, spacing: 2) {
                HStack(spacing: 6) {
                    Text(l("ocr_ai.studio.title"))
                        .plumeFont(PlumeTypography.cardTitle)
                        .foregroundStyle(palette.inkPrimary)
                        .lineLimit(1)

                    severityBadge(effectiveVerdict)
                }
                Text(l("ocr_ai.studio.subtitle"))
                    .plumeFont(PlumeTypography.caption)
                    .foregroundStyle(palette.inkSecondary)
                    .lineLimit(1)
            }

            Spacer(minLength: PlumeMetrics.space2)
            provenancePill

            Button(l("ocr_ai.studio.done")) {
                dismiss()
            }
            .buttonStyle(SettingsActionButtonStyle(variant: .secondary, compact: true))
            .focusEffectDisabled()
        }
        .padding(.horizontal, PlumeMetrics.space4)
        .padding(.vertical, PlumeMetrics.space3)
        .background(palette.canvasList)
    }

    @ViewBuilder
    private var provenancePill: some View {
        if activeReport?.isAiGenerated == true && isAiEnabled && !isCloudBlockedByPrivacy {
            let text = isLocalEndpoint
                ? lf("ocr_ai.provenance.local", endpointHost)
                : lf("ocr_ai.provenance.ai", endpointHost)
            pillBadge(
                text,
                fg: isLocalEndpoint ? palette.accentSuccess : palette.accentPrimary,
                bg: isLocalEndpoint ? palette.accentSuccessSoft : palette.accentPrimarySoft
            )
        } else if activeScan?.isDemoFixture == true {
            pillBadge(l("ocr_ai.provenance.demo"), fg: palette.accentAi, bg: palette.accentAiSoft)
        } else {
            pillBadge(l("ocr_ai.provenance.offline"), fg: palette.inkSecondary, bg: palette.surfaceSubtle)
        }
    }

    private var controlsBar: some View {
        HStack(spacing: PlumeMetrics.space2) {
            if imageAttachments.count > 1 {
                Picker(l("ocr_ai.studio.attachment_picker"), selection: Binding(
                    get: { activeAttachment?.id ?? imageAttachments.first?.id ?? UUID() },
                    set: { selectedAttachmentId = $0 }
                )) {
                    ForEach(imageAttachments) { att in
                        Text(att.filename).tag(att.id)
                    }
                }
                .labelsHidden()
                .frame(maxWidth: 190)
            } else if let only = activeAttachment {
                HStack(spacing: 5) {
                    Image(systemName: "photo")
                        .font(.system(size: 11))
                        .foregroundStyle(palette.accentPrimary)
                    Text(only.filename)
                        .plumeFont(PlumeTypography.caption)
                        .fontWeight(.medium)
                        .foregroundStyle(palette.inkPrimary)
                        .lineLimit(1)
                        .truncationMode(.middle)
                }
                .frame(maxWidth: 200, alignment: .leading)
            }

            Picker(l("ocr_ai.studio.target_lang"), selection: $targetLanguage) {
                ForEach(ComposeImageOcrTargetLanguage.allCases) { opt in
                    Text(opt.localizedTitle(localeCode: localeCode)).tag(opt)
                }
            }
            .labelsHidden()
            .frame(width: 135)

            if targetLanguage == .auto {
                pillBadge(resolvedTarget.nativeName, fg: palette.accentPrimary, bg: palette.accentPrimarySoft)
            }

            Spacer(minLength: PlumeMetrics.space1)

            if let id = activeAttachment?.id {
                Button {
                    Task { await onTranslateLines(id) }
                } label: {
                    HStack(spacing: 4) {
                        if isTranslating {
                            ProgressView().controlSize(.mini)
                        } else {
                            Image(systemName: "character.book.closed")
                                .font(.system(size: 10.5, weight: .semibold))
                        }
                        Text(isTranslating ? l("ocr_ai.studio.translating") : l("ocr_ai.studio.translate_lines"))
                    }
                }
                .buttonStyle(SettingsActionButtonStyle(variant: .secondary, compact: true))
                .disabled(isTranslating || isScanning || (activeScan?.lines.isEmpty ?? true))

                Button {
                    Task {
                        await onRunAudit(id)
                        syncCoverNoteFromActiveReport()
                    }
                } label: {
                    HStack(spacing: 4) {
                        if isAuditing || isScanning {
                            ProgressView().controlSize(.mini)
                        } else {
                            Image(systemName: "sparkles")
                                .font(.system(size: 10.5, weight: .semibold))
                        }
                        Text((isAuditing || isScanning) ? l("ocr_ai.studio.auditing") : l("ocr_ai.studio.rescan_audit"))
                    }
                }
                .buttonStyle(SettingsActionButtonStyle(variant: .primary, compact: true))
                .disabled(isAuditing || isScanning)
            }
        }
        .padding(.horizontal, PlumeMetrics.space4)
        .padding(.vertical, PlumeMetrics.space2 + 2)
        .background(palette.canvasDetail)
    }

    // MARK: - Banners & Verdict

    @ViewBuilder
    private var statusBanners: some View {
        if isCloudBlockedByPrivacy {
            bannerView(
                icon: "lock.shield",
                tint: palette.accentWarning,
                bg: palette.accentWarningSoft,
                title: l("ocr_ai.banner.privacy_title"),
                subtitle: l("ocr_ai.banner.privacy_subtitle")
            )
        } else if !isAiEnabled && !isDemoActive {
            bannerView(
                icon: "sparkles.rectangle.stack",
                tint: palette.accentWarning,
                bg: palette.accentWarningSoft,
                title: l("ocr_ai.banner.disabled_title"),
                subtitle: l("ocr_ai.banner.disabled_subtitle")
            )
        }

        if let errorMessage, !errorMessage.isEmpty {
            HStack(spacing: 8) {
                Image(systemName: "exclamationmark.triangle.fill")
                    .font(.system(size: 11.5))
                    .foregroundStyle(palette.accentWarning)
                Text(errorMessage)
                    .plumeFont(PlumeTypography.caption)
                    .foregroundStyle(palette.inkSecondary)
                    .lineLimit(2)
                Spacer()
            }
            .padding(.horizontal, 10)
            .padding(.vertical, 6)
            .background(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm).fill(palette.accentWarningSoft))
        }
    }

    private func bannerView(icon: String, tint: Color, bg: Color, title: String, subtitle: String) -> some View {
        let shape = PlumeMetrics.roundedShape(PlumeMetrics.radiusMd)
        return HStack(spacing: PlumeMetrics.space3) {
            Image(systemName: icon)
                .font(.system(size: 15, weight: .semibold))
                .foregroundStyle(tint)
            VStack(alignment: .leading, spacing: 2) {
                Text(title)
                    .plumeFont(PlumeTypography.callout)
                    .fontWeight(.semibold)
                    .foregroundStyle(palette.inkPrimary)
                Text(subtitle)
                    .plumeFont(PlumeTypography.caption)
                    .foregroundStyle(palette.inkSecondary)
            }
            Spacer(minLength: PlumeMetrics.space2)
            if store != nil {
                Button(l("ocr_ai.banner.open_settings")) {
                    store?.selectedSettingsTab = .ai
                    dismiss()
                    openSettings()
                }
                .buttonStyle(SettingsActionButtonStyle(variant: .primary, compact: true))
            }
        }
        .padding(PlumeMetrics.space3)
        .background(shape.fill(bg.opacity(0.65)))
        .overlay(shape.strokeBorder(tint.opacity(0.32), lineWidth: 1))
    }

    private var verdictCard: some View {
        let shape = PlumeMetrics.roundedShape(PlumeMetrics.radiusMd)
        let color = severityColor(effectiveVerdict)
        return VStack(alignment: .leading, spacing: 6) {
            HStack(spacing: 8) {
                Image(systemName: effectiveVerdict.sfSymbol)
                    .font(.system(size: 14, weight: .semibold))
                    .foregroundStyle(color)
                Text(l("ocr_ai.section.verdict"))
                    .plumeFont(PlumeTypography.sectionHeader)
                    .foregroundStyle(palette.inkPrimary)
                Spacer()
                severityBadge(effectiveVerdict)
            }

            if let report = activeReport {
                Text(report.executiveSummary)
                    .plumeFont(PlumeTypography.callout)
                    .foregroundStyle(palette.inkPrimary)
                    .fixedSize(horizontal: false, vertical: true)
            } else if let scan = activeScan {
                Text(lf("ocr_ai.drawer.lines_summary", Int64(scan.lines.count), Int64(scan.localFindings.count)))
                    .plumeFont(PlumeTypography.callout)
                    .foregroundStyle(palette.inkSecondary)
            }
        }
        .padding(PlumeMetrics.space3)
        .background(shape.fill(palette.surfaceCard))
        .overlay(shape.strokeBorder(color.opacity(0.34), lineWidth: 1))
    }

    // MARK: - Findings, Transcript, Checklist & Cover Note

    private var findingsSection: some View {
        VStack(alignment: .leading, spacing: PlumeMetrics.space2) {
            Text(lf("ocr_ai.section.findings", Int64(effectiveFindings.count)))
                .plumeFont(PlumeTypography.sectionHeader)
                .foregroundStyle(palette.inkPrimary)

            if effectiveFindings.isEmpty {
                let shape = PlumeMetrics.roundedShape(PlumeMetrics.radiusMd)
                HStack(spacing: 8) {
                    Image(systemName: "checkmark.shield.fill")
                        .foregroundStyle(palette.accentSuccess)
                    Text(l("ocr_ai.section.findings_clean"))
                        .plumeFont(PlumeTypography.caption)
                        .foregroundStyle(palette.inkSecondary)
                    Spacer()
                }
                .padding(PlumeMetrics.space3)
                .background(shape.fill(palette.surfaceCard))
                .overlay(shape.strokeBorder(palette.accentSuccess.opacity(0.28), lineWidth: 1))
            } else {
                VStack(spacing: PlumeMetrics.space2) {
                    ForEach(effectiveFindings) { finding in
                        findingCard(finding)
                    }
                }
            }
        }
    }

    private func findingCard(_ finding: ComposeImageVisualLeakFinding) -> some View {
        let shape = PlumeMetrics.roundedShape(PlumeMetrics.radiusMd)
        let color = severityColor(finding.severity)
        return VStack(alignment: .leading, spacing: 6) {
            HStack(spacing: 6) {
                Image(systemName: finding.category.sfSymbol)
                    .font(.system(size: 11.5, weight: .semibold))
                    .foregroundStyle(color)

                Text(finding.category.localizedTitle(localeCode: localeCode))
                    .plumeFont(PlumeTypography.caption)
                    .fontWeight(.semibold)
                    .foregroundStyle(palette.inkPrimary)

                if let lineIndex = finding.lineIndex {
                    pillBadge(
                        lf("ocr_ai.finding.line_fmt", Int64(lineIndex + 1)),
                        fg: palette.inkSecondary,
                        bg: palette.surfaceSubtle
                    )
                }

                Spacer(minLength: 0)
                severityBadge(finding.severity)
            }

            Text(finding.matchedSnippet)
                .font(.system(size: 11.5, design: .monospaced))
                .foregroundStyle(palette.inkPrimary)
                .padding(.horizontal, 8)
                .padding(.vertical, 4)
                .background(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm).fill(palette.surfaceSubtle))

            Text(finding.explanation)
                .plumeFont(PlumeTypography.caption)
                .foregroundStyle(palette.inkSecondary)

            Text("\(l("ocr_ai.finding.action_prefix"))\(finding.redactionAction)")
                .plumeFont(PlumeTypography.caption)
                .fontWeight(.medium)
                .foregroundStyle(palette.accentPrimary)
        }
        .padding(PlumeMetrics.space3)
        .background(shape.fill(palette.surfaceCard))
        .overlay(shape.strokeBorder(color.opacity(0.30), lineWidth: 1))
    }

    private var transcriptSection: some View {
        let lines = activeScan?.lines ?? []
        let glossaryCount = TranslationGlossaryStore.shared.enabledCount
        let cardShape = PlumeMetrics.roundedShape(PlumeMetrics.radiusMd)

        return VStack(alignment: .leading, spacing: PlumeMetrics.space2) {
            HStack(spacing: 8) {
                Text(lf("ocr_ai.section.transcript", Int64(lines.count)))
                    .plumeFont(PlumeTypography.sectionHeader)
                    .foregroundStyle(palette.inkPrimary)

                if glossaryCount > 0 {
                    pillBadge(
                        lf("ocr_ai.transcript.glossary_badge", Int64(glossaryCount)),
                        fg: palette.accentAi,
                        bg: palette.accentAiSoft
                    )
                }
                Spacer()
            }

            if lines.isEmpty {
                Text(l("ocr_ai.section.transcript_empty"))
                    .plumeFont(PlumeTypography.caption)
                    .foregroundStyle(palette.inkTertiary)
                    .padding(PlumeMetrics.space3)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .background(cardShape.fill(palette.surfaceCard))
                    .overlay(cardShape.strokeBorder(palette.borderSubtle, lineWidth: 1))
            } else {
                VStack(spacing: 6) {
                    HStack(spacing: PlumeMetrics.space3) {
                        Text(l("ocr_ai.transcript.original_col"))
                            .plumeFont(PlumeTypography.timestamp)
                            .fontWeight(.semibold)
                            .foregroundStyle(palette.inkTertiary)
                            .frame(maxWidth: .infinity, alignment: .leading)
                        Text(lf("ocr_ai.transcript.translated_col", resolvedTarget.nativeName))
                            .plumeFont(PlumeTypography.timestamp)
                            .fontWeight(.semibold)
                            .foregroundStyle(palette.inkTertiary)
                            .frame(maxWidth: .infinity, alignment: .leading)
                    }
                    .padding(.horizontal, 6)

                    ForEach(lines) { line in
                        transcriptRow(line)
                    }
                }
            }
        }
    }

    private func transcriptRow(_ line: ComposeImageOcrLine) -> some View {
        let shape = PlumeMetrics.roundedShape(PlumeMetrics.radiusSm + 1)
        let isFlagged = line.flaggedCategory != nil
        return HStack(alignment: .top, spacing: PlumeMetrics.space3) {
            VStack(alignment: .leading, spacing: 3) {
                HStack(spacing: 5) {
                    Text(lf("ocr_ai.transcript.line_prefix", Int64(line.index + 1)))
                        .font(.system(size: 9.5, weight: .semibold, design: .monospaced))
                        .foregroundStyle(palette.inkTertiary)
                    Text(line.detectedLanguageTag.uppercased())
                        .font(.system(size: 9, weight: .semibold))
                        .foregroundStyle(palette.accentPrimary)
                        .padding(.horizontal, 4.5)
                        .padding(.vertical, 1)
                        .background(Capsule().fill(palette.accentPrimarySoft))
                    if let cat = line.flaggedCategory {
                        pillBadge(
                            cat.localizedTitle(localeCode: localeCode),
                            fg: palette.accentDanger,
                            bg: palette.accentDangerSoft
                        )
                    }
                }
                Text(line.text)
                    .plumeFont(PlumeTypography.caption)
                    .foregroundStyle(palette.inkPrimary)
                    .textSelection(.enabled)
            }
            .frame(maxWidth: .infinity, alignment: .leading)

            VStack(alignment: .leading, spacing: 3) {
                if let translated = line.translatedText, !translated.isEmpty {
                    Text(translated)
                        .plumeFont(PlumeTypography.caption)
                        .foregroundStyle(palette.inkPrimary)
                        .textSelection(.enabled)
                } else {
                    Text(l("ocr_ai.transcript.translate_hint"))
                        .plumeFont(PlumeTypography.timestamp)
                        .foregroundStyle(palette.inkTertiary)
                        .italic()
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .padding(.horizontal, PlumeMetrics.space2 + 2)
        .padding(.vertical, PlumeMetrics.space2)
        .background(shape.fill(palette.surfaceCard))
        .overlay(
            shape.strokeBorder(
                isFlagged ? palette.accentWarning.opacity(0.38) : palette.borderSubtle,
                lineWidth: 1
            )
        )
    }

    @ViewBuilder
    private var checklistSection: some View {
        let items = activeReport?.redactionChecklist ?? []
        if !items.isEmpty {
            let shape = PlumeMetrics.roundedShape(PlumeMetrics.radiusMd)
            VStack(alignment: .leading, spacing: PlumeMetrics.space2) {
                Text(l("ocr_ai.section.checklist"))
                    .plumeFont(PlumeTypography.sectionHeader)
                    .foregroundStyle(palette.inkPrimary)

                VStack(alignment: .leading, spacing: 6) {
                    ForEach(Array(items.enumerated()), id: \.offset) { _, item in
                        HStack(alignment: .top, spacing: 7) {
                            Image(systemName: "checkmark.circle")
                                .font(.system(size: 11.5, weight: .semibold))
                                .foregroundStyle(palette.accentPrimary)
                                .padding(.top, 1.5)
                            Text(item)
                                .plumeFont(PlumeTypography.caption)
                                .foregroundStyle(palette.inkPrimary)
                        }
                    }
                }
                .padding(PlumeMetrics.space3)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(shape.fill(palette.surfaceCard))
                .overlay(shape.strokeBorder(palette.borderSubtle, lineWidth: 1))
            }
        }
    }

    private var coverNoteSection: some View {
        let shape = PlumeMetrics.roundedShape(PlumeMetrics.radiusMd)
        return VStack(alignment: .leading, spacing: PlumeMetrics.space2) {
            Text(l("ocr_ai.section.cover_note"))
                .plumeFont(PlumeTypography.sectionHeader)
                .foregroundStyle(palette.inkPrimary)

            VStack(alignment: .leading, spacing: PlumeMetrics.space2) {
                if let hint = activeReport?.safeCoverNoteSubjectHint, !hint.isEmpty {
                    HStack(spacing: 6) {
                        Text(l("ocr_ai.cover.subject_hint"))
                            .plumeFont(PlumeTypography.timestamp)
                            .foregroundStyle(palette.inkTertiary)
                        Text(hint)
                            .plumeFont(PlumeTypography.caption)
                            .fontWeight(.medium)
                            .foregroundStyle(palette.inkPrimary)
                    }
                }

                Text(lf("ocr_ai.cover.target_label", resolvedTarget.nativeName))
                    .plumeFont(PlumeTypography.timestamp)
                    .fontWeight(.semibold)
                    .foregroundStyle(palette.accentPrimary)

                TextEditor(text: $editedCoverNote)
                    .font(.system(size: 12.5))
                    .scrollContentBackground(.hidden)
                    .padding(8)
                    .frame(minHeight: 74, maxHeight: 110)
                    .background(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm).fill(palette.surfaceSubtle))
                    .overlay(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm).strokeBorder(palette.borderSubtle, lineWidth: 1))

                if !editedBackTranslation.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                    VStack(alignment: .leading, spacing: 3) {
                        Text(l("ocr_ai.cover.back_label"))
                            .plumeFont(PlumeTypography.timestamp)
                            .fontWeight(.semibold)
                            .foregroundStyle(palette.inkSecondary)
                        Text(editedBackTranslation)
                            .plumeFont(PlumeTypography.caption)
                            .foregroundStyle(palette.inkSecondary)
                            .textSelection(.enabled)
                    }
                    .padding(8)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .background(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm).fill(palette.surfaceSubtle.opacity(0.65)))
                }
            }
            .padding(PlumeMetrics.space3)
            .background(shape.fill(palette.surfaceCard))
            .overlay(shape.strokeBorder(palette.borderSubtle, lineWidth: 1))
        }
    }

    // MARK: - Footer & Helpers

    private var footerContent: some View {
        let trimmedCover = editedCoverNote.trimmingCharacters(in: .whitespacesAndNewlines)
        let canCopy = !trimmedCover.isEmpty
        let canInsert = !trimmedCover.isEmpty && onInsertCoverNote != nil

        return HStack(spacing: PlumeMetrics.space2) {
            if copiedFeedback {
                Label(l("ocr_ai.cover.copied"), systemImage: "checkmark.circle.fill")
                    .plumeFont(PlumeTypography.caption)
                    .foregroundStyle(palette.accentSuccess)
            }

            Spacer(minLength: PlumeMetrics.space1)

            Button(l("ocr_ai.cover.copy")) {
                copyToPasteboard(trimmedCover)
            }
            .buttonStyle(SettingsActionButtonStyle(variant: .secondary, compact: false))
            .disabled(!canCopy)

            Button {
                onInsertCoverNote?(trimmedCover)
                dismiss()
            } label: {
                HStack(spacing: 5) {
                    Image(systemName: "checkmark.circle.fill")
                        .font(.system(size: 11.5, weight: .semibold))
                    Text(l("ocr_ai.cover.insert"))
                }
            }
            .buttonStyle(SettingsActionButtonStyle(variant: .primary, compact: false))
            .disabled(!canInsert)
        }
    }

    private func syncCoverNoteFromActiveReport() {
        if let report = activeReport {
            editedCoverNote = report.safeCoverNoteBody
            editedBackTranslation = report.safeCoverNoteBackTranslation
        }
    }

    private func copyToPasteboard(_ text: String) {
        guard !text.isEmpty else { return }
        let pb = NSPasteboard.general
        pb.clearContents()
        pb.setString(text, forType: .string)
        copiedFeedback = true
        copyTask?.cancel()
        copyTask = Task {
            try? await Task.sleep(for: .seconds(2))
            if !Task.isCancelled {
                copiedFeedback = false
            }
        }
    }

    private func severityColor(_ severity: ComposeImageLeakSeverity) -> Color {
        switch severity {
        case .safe: return palette.accentSuccess
        case .caution: return palette.accentWarning
        case .highRisk: return palette.accentDanger
        }
    }

    private func severitySoftBg(_ severity: ComposeImageLeakSeverity) -> Color {
        switch severity {
        case .safe: return palette.accentSuccessSoft
        case .caution: return palette.accentWarningSoft
        case .highRisk: return palette.accentDangerSoft
        }
    }

    private func severityBadge(_ severity: ComposeImageLeakSeverity) -> some View {
        pillBadge(
            severity.localizedTitle(localeCode: localeCode),
            fg: severityColor(severity),
            bg: severitySoftBg(severity)
        )
    }

    private func pillBadge(_ text: String, fg: Color, bg: Color) -> some View {
        Text(text)
            .plumeFont(PlumeTypography.timestamp)
            .fontWeight(.semibold)
            .foregroundStyle(fg)
            .padding(.horizontal, 7)
            .padding(.vertical, 2.5)
            .background(Capsule(style: .continuous).fill(bg))
            .lineLimit(1)
            .fixedSize()
    }
}
