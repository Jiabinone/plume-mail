import PlumeAppCore
import PlumeComposeKit
import PlumeModels
import SwiftUI

/// Trailing 332pt Atelier drawer embedded inside `ComposeTableStudioSheetView`
/// for natural-language / messy-notes table synthesis, presets, and bilingual takeaway generation.
struct ComposeTableAiArchitectDrawerView: View {
    let store: AppStore?
    @Binding var mode: ComposeTableAiMode
    @Binding var promptText: String
    @Binding var targetLanguage: TranslationTargetLanguage
    @Binding var includeBilingualTakeaway: Bool
    @Binding var selectedPreset: ComposeTableAiPreset?
    let synthesisResult: ComposeTableAiSynthesisResult?
    let isRunning: Bool
    let errorMessage: String?
    let isDemoActive: Bool
    let localeCode: String
    let hasComposeDraftContext: Bool

    let onSynthesize: (Bool) -> Void
    let onCancelRunning: () -> Void
    let onApplyToGrid: (ComposeTableAiSynthesisResult) -> Void
    let onAppendRows: (ComposeTableAiSynthesisResult) -> Void
    let onOpenLocalizerForResult: (ComposeTableAiSynthesisResult) -> Void
    let onDismissForSettings: () -> Void

    @Environment(\.openSettings) private var openSettings
    @Environment(\.plumePalette) private var palette

    private var isAiLive: Bool { store?.settings.ai.enabled == true }
    private var glossaryCount: Int { TranslationGlossaryStore.shared.enabledEntries.count }

    private func l(_ key: String) -> String { ComposeTableAiL10n.string(key, localeCode: localeCode) }
    private func lf(_ key: String, _ args: CVarArg...) -> String {
        let localeId = AppLanguage.from(code: localeCode) == .zhHans ? "zh_Hans" : "en"
        return String(format: l(key), locale: Locale(identifier: localeId), arguments: args)
    }

    var body: some View {
        VStack(spacing: 0) {
            drawerHeader
            Rectangle().fill(palette.borderSubtle).frame(height: 1)
            ScrollView {
                VStack(alignment: .leading, spacing: PlumeMetrics.space3) {
                    if !isAiLive && !isDemoActive {
                        aiDisabledBanner
                    }
                    controlsCard
                    promptComposerCard
                    if let errorMessage, !errorMessage.isEmpty {
                        errorBanner(errorMessage)
                    }
                    previewResultCard
                }
                .padding(PlumeMetrics.space3)
            }
        }
        .background(palette.canvasList.opacity(0.78))
    }

    // MARK: - Header

    private var drawerHeader: some View {
        HStack(spacing: 8) {
            ZStack {
                PlumeMetrics.roundedShape(PlumeMetrics.radiusSm).fill(palette.accentAiSoft)
                Image(systemName: "sparkles")
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundStyle(palette.accentAi)
            }
            .frame(width: 26, height: 26)

            VStack(alignment: .leading, spacing: 1) {
                Text(l("table_ai.drawer.title"))
                    .plumeFont(PlumeTypography.callout)
                    .fontWeight(.semibold)
                    .foregroundStyle(palette.inkPrimary)
                Text(l("table_ai.drawer.subtitle"))
                    .plumeFont(PlumeTypography.timestamp)
                    .foregroundStyle(palette.inkSecondary)
                    .lineLimit(1)
            }

            Spacer(minLength: 4)

            statusBadge(
                isAiLive
                    ? l("table_ai.badge.live")
                    : (isDemoActive ? l("table_ai.badge.demo") : l("table_ai.badge.heuristic")),
                fg: isAiLive ? palette.accentSuccess : palette.accentAi,
                bg: isAiLive ? palette.accentSuccessSoft : palette.accentAiSoft
            )
        }
        .padding(.horizontal, PlumeMetrics.space3)
        .padding(.vertical, 10)
        .background(palette.canvasList)
    }

    // MARK: - AI Disabled Banner

    private var aiDisabledBanner: some View {
        let shape = PlumeMetrics.roundedShape(PlumeMetrics.radiusSm + 1)
        return VStack(alignment: .leading, spacing: 6) {
            HStack(spacing: 6) {
                Image(systemName: "sparkles.rectangle.stack")
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundStyle(palette.accentWarning)
                Text(l("table_ai.disabled.title"))
                    .plumeFont(PlumeTypography.caption)
                    .fontWeight(.semibold)
                    .foregroundStyle(palette.inkPrimary)
            }
            Text(l("table_ai.disabled.subtitle"))
                .plumeFont(PlumeTypography.timestamp)
                .foregroundStyle(palette.inkSecondary)
                .fixedSize(horizontal: false, vertical: true)
            Button(l("table_ai.disabled.open_settings")) {
                onDismissForSettings()
                openSettings()
            }
            .buttonStyle(SettingsActionButtonStyle(variant: .primary, compact: true))
        }
        .padding(10)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(shape.fill(palette.accentWarningSoft.opacity(0.65)))
        .overlay(shape.strokeBorder(palette.accentWarning.opacity(0.32), lineWidth: 1))
    }

    // MARK: - Controls Card

    private var controlsCard: some View {
        drawerCard {
            Picker("", selection: $mode) {
                ForEach(ComposeTableAiMode.allCases) { item in
                    Text(item.localizedTitle(localeCode: localeCode)).tag(item)
                }
            }
            .labelsHidden()
            .pickerStyle(.segmented)
            .controlSize(.small)

            HStack(spacing: 6) {
                Menu {
                    ForEach(TranslationTargetLanguage.allCases) { lang in
                        Button("\(lang.tableAiShortCode) · \(lang.nativeName)") {
                            targetLanguage = lang
                        }
                    }
                } label: {
                    HStack(spacing: 4) {
                        Text(l("table_ai.lang.target"))
                            .plumeFont(PlumeTypography.timestamp)
                            .foregroundStyle(palette.inkTertiary)
                        Text(targetLanguage.nativeName)
                            .plumeFont(PlumeTypography.timestamp)
                            .fontWeight(.semibold)
                            .foregroundStyle(palette.inkPrimary)
                            .lineLimit(1)
                        Image(systemName: "chevron.down")
                            .font(.system(size: 8))
                            .foregroundStyle(palette.inkTertiary)
                    }
                    .padding(.horizontal, 8)
                    .padding(.vertical, 4)
                    .background(PlumeMetrics.roundedShape(PlumeMetrics.radiusXs + 1).fill(palette.surfaceSubtle))
                    .overlay(PlumeMetrics.roundedShape(PlumeMetrics.radiusXs + 1).strokeBorder(palette.borderSubtle, lineWidth: 1))
                }
                .menuStyle(.borderlessButton)
                .fixedSize()

                Spacer(minLength: 4)

                if glossaryCount > 0 {
                    statusBadge(
                        lf("table_ai.badge.glossary_fmt", Int64(glossaryCount)),
                        fg: palette.accentPrimary,
                        bg: palette.accentPrimarySoft
                    )
                }
            }

            Toggle(l("table_ai.toggle.bilingual_takeaway"), isOn: $includeBilingualTakeaway)
                .toggleStyle(.checkbox)
                .plumeFont(PlumeTypography.timestamp)
                .foregroundStyle(palette.inkSecondary)
        }
    }

    // MARK: - Prompt & Quick Starters Card

    private var promptComposerCard: some View {
        drawerCard {
            Text(l("table_ai.prompt.label"))
                .plumeFont(PlumeTypography.sectionHeader)
                .foregroundStyle(palette.inkSecondary)

            ZStack(alignment: .topLeading) {
                if promptText.isEmpty {
                    Text(l("table_ai.prompt.placeholder"))
                        .plumeFont(PlumeTypography.caption)
                        .foregroundStyle(palette.inkTertiary)
                        .padding(.horizontal, 8)
                        .padding(.vertical, 6)
                        .allowsHitTesting(false)
                }
                TextEditor(text: $promptText)
                    .font(.system(size: 12))
                    .scrollContentBackground(.hidden)
                    .foregroundStyle(palette.inkPrimary)
                    .padding(.horizontal, 4)
                    .padding(.vertical, 3)
            }
            .frame(height: 76)
            .background(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm).fill(palette.surfaceSubtle))
            .overlay(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm).strokeBorder(palette.borderSubtle, lineWidth: 1))

            VStack(alignment: .leading, spacing: 5) {
                Text(l("table_ai.presets.label"))
                    .plumeFont(PlumeTypography.timestamp)
                    .foregroundStyle(palette.inkTertiary)

                PlumeFlowLayout(horizontalSpacing: 5, verticalSpacing: 5) {
                    ForEach(ComposeTableAiPreset.allCases) { preset in
                        let isSelected = selectedPreset == preset
                        Button {
                            selectedPreset = preset
                            promptText = preset.starterPrompt(localeCode: localeCode)
                        } label: {
                            HStack(spacing: 4) {
                                Image(systemName: preset.systemImage)
                                    .font(.system(size: 9.5, weight: .medium))
                                Text(preset.localizedTitle(localeCode: localeCode))
                                    .plumeFont(PlumeTypography.timestamp)
                                    .fontWeight(.medium)
                            }
                            .foregroundStyle(isSelected ? palette.accentAi : palette.inkSecondary)
                            .padding(.horizontal, 7)
                            .padding(.vertical, 3.5)
                            .background(Capsule().fill(isSelected ? palette.accentAiSoft : palette.surfaceSubtle))
                            .overlay(
                                Capsule().strokeBorder(
                                    isSelected ? palette.accentAi.opacity(0.45) : palette.borderSubtle,
                                    lineWidth: 1
                                )
                            )
                        }
                        .buttonStyle(PlumePressButtonStyle(pressedScale: 0.96))
                        .focusEffectDisabled()
                    }
                }
            }

            HStack(spacing: 6) {
                Button {
                    if isRunning {
                        onCancelRunning()
                    } else {
                        onSynthesize(false)
                    }
                } label: {
                    HStack(spacing: 6) {
                        if isRunning {
                            ProgressView().controlSize(.small)
                            Text(l("table_ai.action.cancel"))
                        } else {
                            Image(systemName: "wand.and.stars").font(.system(size: 11, weight: .semibold))
                            Text(l("table_ai.action.synthesize"))
                        }
                    }
                    .frame(maxWidth: .infinity)
                }
                .buttonStyle(SettingsActionButtonStyle(variant: isRunning ? .secondary : .primary, compact: true))

                if hasComposeDraftContext {
                    Button {
                        onSynthesize(true)
                    } label: {
                        Label(l("table_ai.action.from_draft"), systemImage: "envelope.open")
                    }
                    .buttonStyle(SettingsActionButtonStyle(variant: .secondary, compact: true))
                    .disabled(isRunning)
                    .help(l("table_ai.action.from_draft_help"))
                }
            }
        }
    }

    // MARK: - Result Preview Card

    private var previewResultCard: some View {
        drawerCard {
            HStack(spacing: 6) {
                Text(l("table_ai.preview.title"))
                    .plumeFont(PlumeTypography.sectionHeader)
                    .foregroundStyle(palette.inkSecondary)
                Spacer()
                if let res = synthesisResult {
                    if res.fromCache {
                        statusBadge(l("table_ai.badge.cached"), fg: palette.accentPrimary, bg: palette.accentPrimarySoft)
                    } else if res.isDemo {
                        statusBadge(l("table_ai.badge.demo"), fg: palette.accentAi, bg: palette.accentAiSoft)
                    } else if res.isHeuristicFallback {
                        statusBadge(l("table_ai.badge.heuristic"), fg: palette.inkSecondary, bg: palette.surfaceSubtle)
                    }
                }
            }

            if let res = synthesisResult {
                HStack(spacing: 6) {
                    statusBadge(
                        lf("table_ai.preview.dimensions_fmt", Int64(res.document.columnCount), Int64(res.document.rowCount)),
                        fg: palette.inkSecondary,
                        bg: palette.surfaceSubtle
                    )
                    let integrity = ComposeTableAiEngine.verifyNumericAndEntityIntegrity(
                        source: res.document,
                        localized: res.document
                    )
                    if integrity.totalProtectedTokens > 0 {
                        statusBadge(
                            "\(integrity.totalProtectedTokens) tokens",
                            fg: palette.accentSuccess,
                            bg: palette.accentSuccessSoft
                        )
                    }
                }

                miniTablePreview(res.document)

                if !res.executiveTakeaway.isEmpty {
                    VStack(alignment: .leading, spacing: 3) {
                        Text(l("table_ai.preview.takeaway_label"))
                            .font(.system(size: 10, weight: .semibold))
                            .foregroundStyle(palette.accentAi)
                        Text(res.executiveTakeaway)
                            .plumeFont(PlumeTypography.timestamp)
                            .foregroundStyle(palette.inkPrimary)
                            .fixedSize(horizontal: false, vertical: true)
                        if let bi = res.bilingualTakeaway, !bi.isEmpty {
                            Text(bi)
                                .plumeFont(PlumeTypography.timestamp)
                                .foregroundStyle(palette.inkSecondary)
                                .fixedSize(horizontal: false, vertical: true)
                        }
                    }
                    .padding(7)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .background(PlumeMetrics.roundedShape(PlumeMetrics.radiusXs + 1).fill(palette.accentAiSoft.opacity(0.45)))
                }

                VStack(spacing: 6) {
                    HStack(spacing: 6) {
                        Button {
                            onApplyToGrid(res)
                        } label: {
                            Label(l("table_ai.action.apply_grid"), systemImage: "arrow.down.doc.fill")
                                .frame(maxWidth: .infinity)
                        }
                        .buttonStyle(SettingsActionButtonStyle(variant: .primary, compact: true))

                        Button {
                            onAppendRows(res)
                        } label: {
                            Label(l("table_ai.action.append_rows"), systemImage: "plus.rectangle.on.rectangle")
                                .frame(maxWidth: .infinity)
                        }
                        .buttonStyle(SettingsActionButtonStyle(variant: .secondary, compact: true))
                    }

                    Button {
                        onOpenLocalizerForResult(res)
                    } label: {
                        Label(l("table_ai.action.localize_result"), systemImage: "globe")
                            .frame(maxWidth: .infinity)
                    }
                    .buttonStyle(SettingsActionButtonStyle(variant: .secondary, compact: true))
                }
            } else {
                Text(l("table_ai.preview.empty"))
                    .plumeFont(PlumeTypography.caption)
                    .foregroundStyle(palette.inkTertiary)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
    }

    private func miniTablePreview(_ doc: ComposeTableDocument) -> some View {
        let maxCols = min(4, doc.columnCount)
        let maxRows = min(4, doc.rowCount)
        return ScrollView(.horizontal, showsIndicators: false) {
            VStack(alignment: .leading, spacing: 0) {
                HStack(spacing: 0) {
                    ForEach(0..<maxCols, id: \.self) { col in
                        Text(doc.headers[col].isEmpty ? "—" : doc.headers[col])
                            .font(.system(size: 10.5, weight: .semibold))
                            .foregroundStyle(palette.inkPrimary)
                            .lineLimit(1)
                            .frame(width: 78, alignment: .leading)
                            .padding(.horizontal, 6)
                            .padding(.vertical, 4)
                            .background(palette.surfaceSubtle)
                            .overlay(Rectangle().strokeBorder(palette.borderSubtle, lineWidth: 0.5))
                    }
                }
                ForEach(0..<maxRows, id: \.self) { row in
                    HStack(spacing: 0) {
                        ForEach(0..<maxCols, id: \.self) { col in
                            let val = col < doc.rows[row].count ? doc.rows[row][col] : ""
                            Text(val.isEmpty ? "—" : val)
                                .font(.system(size: 10.5))
                                .monospacedDigit()
                                .foregroundStyle(palette.inkSecondary)
                                .lineLimit(1)
                                .frame(width: 78, alignment: .leading)
                                .padding(.horizontal, 6)
                                .padding(.vertical, 3.5)
                                .background(row % 2 == 1 ? palette.surfaceSubtle.opacity(0.4) : palette.surfaceCard)
                                .overlay(Rectangle().strokeBorder(palette.borderSubtle, lineWidth: 0.5))
                        }
                    }
                }
            }
            .overlay(Rectangle().strokeBorder(palette.borderSubtle, lineWidth: 0.75))
        }
    }

    // MARK: - Helpers

    private func drawerCard<Content: View>(@ViewBuilder content: () -> Content) -> some View {
        VStack(alignment: .leading, spacing: 8) { content() }
            .padding(10)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm + 1).fill(palette.surfaceCard))
            .overlay(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm + 1).strokeBorder(palette.borderSubtle, lineWidth: 1))
    }

    private func statusBadge(_ text: String, fg: Color, bg: Color) -> some View {
        Text(text)
            .font(.system(size: 10, weight: .semibold))
            .foregroundStyle(fg)
            .padding(.horizontal, 7)
            .padding(.vertical, 2.5)
            .background(Capsule().fill(bg))
            .lineLimit(1)
    }

    private func errorBanner(_ message: String) -> some View {
        let shape = PlumeMetrics.roundedShape(PlumeMetrics.radiusSm)
        return HStack(spacing: 6) {
            Image(systemName: "exclamationmark.triangle.fill")
                .font(.system(size: 11))
                .foregroundStyle(palette.accentDanger)
            Text(message)
                .plumeFont(PlumeTypography.timestamp)
                .foregroundStyle(palette.accentDanger)
                .fixedSize(horizontal: false, vertical: true)
        }
        .padding(8)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(shape.fill(palette.accentDangerSoft))
    }
}
