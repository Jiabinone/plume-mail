import PlumeAppCore
import PlumeComposeKit
import PlumeModels
import SwiftUI

/// Dedicated `760×540` Atelier modal sheet for multilingual table translation,
/// Bilingual Dual-Header / Dual-Cell formatting, Numeric Integrity Guard verification,
/// and executive takeaway insertion.
struct ComposeTableAiLocalizerSheetView: View {
    let sourceDocument: ComposeTableDocument
    @Binding var targetLanguage: TranslationTargetLanguage
    @Binding var layout: ComposeTableLocalizationLayout
    let initialTakeaway: String
    let totalsLabel: String
    let localeCode: String
    let isDemoActive: Bool
    let isAiLive: Bool
    let glossaryEntries: [TranslationGlossaryEntry]
    let result: ComposeTableAiLocalizationResult?
    let isRunning: Bool
    let errorMessage: String?

    let onRunLocalize: (TranslationTargetLanguage, ComposeTableLocalizationLayout, String) -> Void
    let onCancelRunning: () -> Void
    let onApplyToGrid: (ComposeTableDocument, String) -> Void
    let onInsertIntoCompose: (String) -> Void
    let onOpenAiSettings: () -> Void

    @Environment(\.dismiss) private var dismiss
    @Environment(\.openSettings) private var openSettings
    @Environment(\.plumePalette) private var palette

    @State private var includeTakeaway: Bool
    @State private var editedTakeaway: String
    @State private var didAutoTriggerOnAppear: Bool = false

    init(
        sourceDocument: ComposeTableDocument,
        targetLanguage: Binding<TranslationTargetLanguage>,
        layout: Binding<ComposeTableLocalizationLayout>,
        initialTakeaway: String,
        totalsLabel: String,
        localeCode: String,
        isDemoActive: Bool,
        isAiLive: Bool,
        glossaryEntries: [TranslationGlossaryEntry],
        result: ComposeTableAiLocalizationResult?,
        isRunning: Bool,
        errorMessage: String?,
        onRunLocalize: @escaping (TranslationTargetLanguage, ComposeTableLocalizationLayout, String) -> Void,
        onCancelRunning: @escaping () -> Void,
        onApplyToGrid: @escaping (ComposeTableDocument, String) -> Void,
        onInsertIntoCompose: @escaping (String) -> Void,
        onOpenAiSettings: @escaping () -> Void
    ) {
        self.sourceDocument = sourceDocument
        self._targetLanguage = targetLanguage
        self._layout = layout
        self.initialTakeaway = initialTakeaway
        self.totalsLabel = totalsLabel
        self.localeCode = localeCode
        self.isDemoActive = isDemoActive
        self.isAiLive = isAiLive
        self.glossaryEntries = glossaryEntries
        self.result = result
        self.isRunning = isRunning
        self.errorMessage = errorMessage
        self.onRunLocalize = onRunLocalize
        self.onCancelRunning = onCancelRunning
        self.onApplyToGrid = onApplyToGrid
        self.onInsertIntoCompose = onInsertIntoCompose
        self.onOpenAiSettings = onOpenAiSettings
        let trimmed = initialTakeaway.trimmingCharacters(in: .whitespacesAndNewlines)
        _includeTakeaway = State(initialValue: !trimmed.isEmpty)
        _editedTakeaway = State(initialValue: trimmed)
    }

    private func l(_ key: String) -> String { ComposeTableAiL10n.string(key, localeCode: localeCode) }

    private var activeLocalizedDoc: ComposeTableDocument {
        result?.localizedDocument ?? sourceDocument
    }

    private var activeIntegrityReport: ComposeTableIntegrityReport {
        result?.integrityReport ?? ComposeTableAiEngine.verifyNumericAndEntityIntegrity(
            source: sourceDocument,
            localized: activeLocalizedDoc
        )
    }

    var body: some View {
        VStack(spacing: 0) {
            headerBar
            Rectangle().fill(palette.borderSubtle).frame(height: 1)
            controlsBar
            Rectangle().fill(palette.borderSubtle).frame(height: 1)
            integrityBanner
            if let errorMessage, !errorMessage.isEmpty {
                errorBar(errorMessage)
            }
            Rectangle().fill(palette.borderSubtle).frame(height: 1)
            sideBySidePreviewPane.frame(maxHeight: .infinity)
            Rectangle().fill(palette.borderSubtle).frame(height: 1)
            takeawayEditorSection
            Rectangle().fill(palette.borderSubtle).frame(height: 1)
            footerBar
        }
        .frame(width: 760, height: 540)
        .background(palette.canvasDetail)
        .onAppear {
            if !didAutoTriggerOnAppear {
                didAutoTriggerOnAppear = true
                if result == nil || result?.targetLanguage != targetLanguage || result?.layout != layout {
                    onRunLocalize(targetLanguage, layout, editedTakeaway)
                } else if let res = result, !res.localizedTakeaway.isEmpty {
                    editedTakeaway = res.localizedTakeaway
                    includeTakeaway = true
                }
            }
        }
        .onChange(of: result) { _, newValue in
            if let newValue, !newValue.localizedTakeaway.isEmpty {
                editedTakeaway = newValue.localizedTakeaway
                includeTakeaway = true
            }
        }
    }

    // MARK: - Header

    private var headerBar: some View {
        HStack(spacing: PlumeMetrics.space3) {
            ZStack {
                PlumeMetrics.roundedShape(PlumeMetrics.radiusSm + 1).fill(palette.accentAiSoft)
                PlumeMetrics.roundedShape(PlumeMetrics.radiusSm + 1)
                    .strokeBorder(palette.accentAi.opacity(palette.isDark ? 0.36 : 0.22), lineWidth: 1)
                Image(systemName: "globe")
                    .font(.system(size: 13.5, weight: .semibold))
                    .foregroundStyle(palette.accentAi)
            }
            .frame(width: 30, height: 30)

            VStack(alignment: .leading, spacing: 2) {
                Text(l("table_ai.localizer.title"))
                    .plumeFont(PlumeTypography.cardTitle)
                    .foregroundStyle(palette.inkPrimary)
                Text(l("table_ai.localizer.subtitle"))
                    .plumeFont(PlumeTypography.caption)
                    .foregroundStyle(palette.inkSecondary)
                    .lineLimit(1)
            }

            Spacer(minLength: PlumeMetrics.space2)

            if let result {
                if result.fromCache {
                    pill(l("table_ai.badge.cached"), fg: palette.accentPrimary, bg: palette.accentPrimarySoft)
                } else if result.isDemo {
                    pill(l("table_ai.badge.demo"), fg: palette.accentAi, bg: palette.accentAiSoft)
                } else if result.sourceMode == "heuristic" {
                    pill(l("table_ai.badge.heuristic"), fg: palette.inkSecondary, bg: palette.surfaceSubtle)
                } else {
                    pill(l("table_ai.badge.live"), fg: palette.accentSuccess, bg: palette.accentSuccessSoft)
                }
            }

            if !isAiLive && !isDemoActive {
                Button(l("table_ai.disabled.open_settings")) {
                    onOpenAiSettings()
                    dismiss()
                    openSettings()
                }
                .buttonStyle(SettingsActionButtonStyle(variant: .secondary, compact: true))
            }
        }
        .padding(.horizontal, PlumeMetrics.space4)
        .padding(.vertical, PlumeMetrics.space3)
        .background(palette.canvasList)
    }

    // MARK: - Language & Layout Controls

    private var controlsBar: some View {
        HStack(spacing: PlumeMetrics.space3) {
            HStack(spacing: 6) {
                Text(l("table_ai.localizer.target_lang"))
                    .plumeFont(PlumeTypography.caption)
                    .foregroundStyle(palette.inkSecondary)
                Menu {
                    ForEach(TranslationTargetLanguage.allCases) { lang in
                        Button("\(lang.tableAiShortCode) · \(lang.nativeName)") {
                            targetLanguage = lang
                            onRunLocalize(lang, layout, editedTakeaway)
                        }
                    }
                } label: {
                    HStack(spacing: 5) {
                        Text(targetLanguage.tableAiShortCode)
                            .font(.system(size: 10.5, weight: .bold, design: .monospaced))
                            .foregroundStyle(palette.accentAi)
                        Text(targetLanguage.nativeName)
                            .plumeFont(PlumeTypography.caption)
                            .fontWeight(.semibold)
                            .foregroundStyle(palette.inkPrimary)
                        Image(systemName: "chevron.down")
                            .font(.system(size: 8.5))
                            .foregroundStyle(palette.inkTertiary)
                    }
                    .padding(.horizontal, 9)
                    .padding(.vertical, 4.5)
                    .background(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm).fill(palette.surfaceCard))
                    .overlay(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm).strokeBorder(palette.borderSubtle, lineWidth: 1))
                }
                .menuStyle(.borderlessButton)
                .fixedSize()
            }

            Picker("", selection: $layout) {
                ForEach(ComposeTableLocalizationLayout.allCases) { item in
                    Text(item.localizedTitle(localeCode: localeCode)).tag(item)
                }
            }
            .labelsHidden()
            .pickerStyle(.segmented)
            .frame(width: 300)
            .onChange(of: layout) { _, newLayout in
                onRunLocalize(targetLanguage, newLayout, editedTakeaway)
            }

            Spacer(minLength: 6)

            Button {
                if isRunning {
                    onCancelRunning()
                } else {
                    onRunLocalize(targetLanguage, layout, editedTakeaway)
                }
            } label: {
                HStack(spacing: 5) {
                    if isRunning {
                        ProgressView().controlSize(.small)
                        Text(l("table_ai.action.cancel"))
                    } else {
                        Image(systemName: "arrow.triangle.2.circlepath").font(.system(size: 10.5, weight: .semibold))
                        Text(l("table_ai.localizer.run"))
                    }
                }
            }
            .buttonStyle(SettingsActionButtonStyle(variant: .secondary, compact: true))
        }
        .padding(.horizontal, PlumeMetrics.space4)
        .padding(.vertical, 8)
        .background(palette.canvasDetail)
    }

    // MARK: - Numeric & Entity Integrity Guard Banner

    private var integrityBanner: some View {
        let report = activeIntegrityReport
        let isOk = report.isAllPreserved
        let accent = isOk ? palette.accentSuccess : palette.accentWarning
        let softBg = isOk ? palette.accentSuccessSoft : palette.accentWarningSoft

        return VStack(alignment: .leading, spacing: 4) {
            HStack(spacing: 7) {
                Image(systemName: isOk ? "checkmark.seal.fill" : "exclamationmark.triangle.fill")
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundStyle(accent)

                Text(l("table_ai.guard.title"))
                    .plumeFont(PlumeTypography.caption)
                    .fontWeight(.semibold)
                    .foregroundStyle(palette.inkPrimary)

                Text("·")
                    .foregroundStyle(palette.inkTertiary)

                if report.totalProtectedTokens == 0 {
                    Text(l("table_ai.guard.zero_tokens"))
                        .plumeFont(PlumeTypography.timestamp)
                        .foregroundStyle(accent)
                } else if isOk {
                    Text(
                        String(
                            format: l("table_ai.guard.all_ok_fmt"),
                            Int64(report.preservedCount),
                            Int64(report.totalProtectedTokens)
                        )
                    )
                    .plumeFont(PlumeTypography.timestamp)
                    .foregroundStyle(accent)
                } else {
                    Text(String(format: l("table_ai.guard.drift_fmt"), Int64(report.issues.count)))
                        .plumeFont(PlumeTypography.timestamp)
                        .fontWeight(.medium)
                        .foregroundStyle(accent)
                }

                Spacer(minLength: 4)

                let activeGlossary = result?.glossaryAppliedCount ?? glossaryEntries.count
                if activeGlossary > 0 {
                    pill(
                        String(format: l("table_ai.badge.glossary_fmt"), Int64(activeGlossary)),
                        fg: palette.accentPrimary,
                        bg: palette.accentPrimarySoft
                    )
                }
            }

            if !report.issues.isEmpty {
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 6) {
                        ForEach(report.issues) { issue in
                            let missingJoined = issue.missingTokens.joined(separator: ", ")
                            Text("\(issue.cellLocationLabel): \(String(format: l("table_ai.guard.missing_tokens_fmt"), missingJoined))")
                                .font(.system(size: 10.5, weight: .medium))
                                .foregroundStyle(palette.accentWarning)
                                .padding(.horizontal, 7)
                                .padding(.vertical, 2)
                                .background(Capsule().fill(palette.surfaceCard))
                                .overlay(Capsule().strokeBorder(palette.accentWarning.opacity(0.35), lineWidth: 1))
                        }
                    }
                }
            }
        }
        .padding(.horizontal, PlumeMetrics.space4)
        .padding(.vertical, 7)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(softBg.opacity(0.5))
    }

    // MARK: - Side-by-Side Source vs Localized Preview

    private var sideBySidePreviewPane: some View {
        HStack(spacing: 0) {
            tableComparisonColumn(
                title: l("table_ai.localizer.source_pane"),
                subtitle: "\(sourceDocument.columnCount) × \(sourceDocument.rowCount)",
                document: sourceDocument,
                isLocalized: false
            )
            Rectangle().fill(palette.borderSubtle).frame(width: 1)
            tableComparisonColumn(
                title: l("table_ai.localizer.preview_pane"),
                subtitle: layout.localizedSubtitle(localeCode: localeCode),
                document: activeLocalizedDoc,
                isLocalized: true
            )
        }
    }

    private func tableComparisonColumn(
        title: String,
        subtitle: String,
        document: ComposeTableDocument,
        isLocalized: Bool
    ) -> some View {
        let issueLocations = Set(activeIntegrityReport.issues.map { "\($0.rowIndex):\($0.columnIndex)" })

        return VStack(alignment: .leading, spacing: 0) {
            HStack(spacing: 6) {
                Text(title)
                    .plumeFont(PlumeTypography.caption)
                    .fontWeight(.semibold)
                    .foregroundStyle(isLocalized ? palette.accentAi : palette.inkSecondary)
                Text(subtitle)
                    .plumeFont(PlumeTypography.timestamp)
                    .foregroundStyle(palette.inkTertiary)
                    .lineLimit(1)
                Spacer()
                if isLocalized && isRunning {
                    ProgressView().controlSize(.small)
                }
            }
            .padding(.horizontal, PlumeMetrics.space3)
            .padding(.vertical, 6)
            .background(palette.canvasList.opacity(0.55))

            Rectangle().fill(palette.borderSubtle).frame(height: 1)

            ScrollView([.horizontal, .vertical]) {
                VStack(alignment: .leading, spacing: 0) {
                    if document.includeHeaderRow {
                        HStack(spacing: 0) {
                            ForEach(0..<document.columnCount, id: \.self) { col in
                                let flagged = isLocalized && issueLocations.contains("-1:\(col)")
                                cellBox(
                                    text: col < document.headers.count ? document.headers[col] : "",
                                    alignment: document.alignments[col],
                                    isHeader: true,
                                    isEvenRow: false,
                                    isFlagged: flagged
                                )
                            }
                        }
                    }

                    ForEach(Array(document.rows.enumerated()), id: \.offset) { rowIdx, row in
                        HStack(spacing: 0) {
                            ForEach(0..<document.columnCount, id: \.self) { col in
                                let flagged = isLocalized && issueLocations.contains("\(rowIdx):\(col)")
                                cellBox(
                                    text: col < row.count ? row[col] : "",
                                    alignment: document.alignments[col],
                                    isHeader: false,
                                    isEvenRow: rowIdx % 2 == 1,
                                    isFlagged: flagged
                                )
                            }
                        }
                    }
                }
                .overlay(Rectangle().strokeBorder(palette.borderSubtle, lineWidth: 0.75))
                .padding(PlumeMetrics.space3)
            }
            .background(palette.canvasDetail)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    private func cellBox(
        text: String,
        alignment: ComposeTableAlignment,
        isHeader: Bool,
        isEvenRow: Bool,
        isFlagged: Bool
    ) -> some View {
        let bg: Color = if isFlagged {
            palette.accentWarningSoft.opacity(0.8)
        } else if isHeader {
            palette.surfaceSubtle
        } else if isEvenRow {
            palette.surfaceSubtle.opacity(0.4)
        } else {
            palette.surfaceCard
        }

        let frameAlign: Alignment = switch alignment {
        case .left: .leading
        case .center: .center
        case .right: .trailing
        }

        return Text(text.isEmpty ? " " : text)
            .font(.system(size: 11.5, weight: isHeader ? .semibold : .regular))
            .monospacedDigit()
            .foregroundStyle(isFlagged ? palette.accentWarning : palette.inkPrimary)
            .frame(width: 124, alignment: frameAlign)
            .padding(.horizontal, 8)
            .padding(.vertical, 6)
            .background(bg)
            .overlay(Rectangle().strokeBorder(isFlagged ? palette.accentWarning.opacity(0.6) : palette.borderSubtle, lineWidth: 0.5))
    }

    // MARK: - Executive Takeaway Callout Editor

    private var takeawayEditorSection: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack(spacing: 8) {
                Toggle(l("table_ai.localizer.takeaway_toggle"), isOn: $includeTakeaway)
                    .toggleStyle(.checkbox)
                    .plumeFont(PlumeTypography.caption)
                    .fontWeight(.medium)
                    .foregroundStyle(palette.inkPrimary)

                Spacer(minLength: 8)

                if let back = result?.backTranslatedTakeaway, !back.isEmpty {
                    Text("\(l("table_ai.localizer.back_translation_label")) \(back)")
                        .plumeFont(PlumeTypography.timestamp)
                        .foregroundStyle(palette.inkSecondary)
                        .lineLimit(1)
                }
            }

            if includeTakeaway {
                TextField(l("table_ai.localizer.takeaway_placeholder"), text: $editedTakeaway)
                    .textFieldStyle(.plain)
                    .plumeFont(PlumeTypography.callout)
                    .foregroundStyle(palette.inkPrimary)
                    .padding(.horizontal, 9)
                    .padding(.vertical, 6)
                    .background(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm).fill(palette.surfaceCard))
                    .overlay(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm).strokeBorder(palette.borderSubtle, lineWidth: 1))
            }
        }
        .padding(.horizontal, PlumeMetrics.space4)
        .padding(.vertical, 8)
        .background(palette.canvasList.opacity(0.65))
    }

    // MARK: - Footer

    private var footerBar: some View {
        HStack(spacing: PlumeMetrics.space2) {
            Spacer(minLength: 8)

            Button(l("table_ai.localizer.close")) {
                onCancelRunning()
                dismiss()
            }
            .buttonStyle(SettingsActionButtonStyle(variant: .secondary))
            .keyboardShortcut(.escape, modifiers: [])

            Button(l("table_ai.localizer.apply_grid")) {
                let finalTakeaway = includeTakeaway ? editedTakeaway : ""
                onApplyToGrid(activeLocalizedDoc, finalTakeaway)
                dismiss()
            }
            .buttonStyle(SettingsActionButtonStyle(variant: .secondary))
            .disabled(activeLocalizedDoc.isEmpty || isRunning)

            Button(l("table_ai.localizer.insert_compose")) {
                let finalTakeaway = includeTakeaway ? editedTakeaway : nil
                let markdown = ComposeTableAiEngine.composeMarkdownWithTakeaway(
                    document: activeLocalizedDoc,
                    totalsLabel: totalsLabel,
                    takeaway: finalTakeaway,
                    bilingualTakeaway: nil,
                    calloutPrefix: l("table_ai.takeaway.callout_prefix")
                )
                onInsertIntoCompose(markdown)
                dismiss()
            }
            .buttonStyle(SettingsActionButtonStyle(variant: .primary))
            .disabled(activeLocalizedDoc.isEmpty || isRunning)
        }
        .padding(.horizontal, PlumeMetrics.space4)
        .padding(.vertical, PlumeMetrics.space3)
        .background(palette.canvasList)
    }

    // MARK: - Helpers

    private func pill(_ text: String, fg: Color, bg: Color) -> some View {
        Text(text)
            .font(.system(size: 10, weight: .semibold))
            .foregroundStyle(fg)
            .padding(.horizontal, 7)
            .padding(.vertical, 2.5)
            .background(Capsule().fill(bg))
            .lineLimit(1)
    }

    private func errorBar(_ message: String) -> some View {
        HStack(spacing: 6) {
            Image(systemName: "exclamationmark.triangle.fill")
                .font(.system(size: 11))
                .foregroundStyle(palette.accentDanger)
            Text(message)
                .plumeFont(PlumeTypography.timestamp)
                .foregroundStyle(palette.accentDanger)
                .lineLimit(2)
            Spacer()
        }
        .padding(.horizontal, PlumeMetrics.space4)
        .padding(.vertical, 5)
        .background(palette.accentDangerSoft)
    }
}
