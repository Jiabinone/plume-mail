import AppKit
import PlumeAppCore
import PlumeModels
import PlumeReaderKit
import SwiftUI

/// Collapsible 312pt Atelier forensic drawer inside `CodeInspectorSheetView`
/// displaying bilingual root-cause analysis, secret exposure alerts, clickable line jumps,
/// copyable remediation steps, and domain glossary pills.
struct CodeInspectorAiDebuggerDrawerView: View {
    let block: ExtractedCodeBlock
    let localeCode: String
    @Binding var targetLanguage: TranslationTargetLanguage
    @Binding var audience: CodeAiAudience
    let report: CodeAiDiagnosisReport?
    let isRunning: Bool
    let errorMessage: String?
    let isAiLive: Bool
    let isDemoActive: Bool
    let onRunDiagnosis: (Bool) -> Void
    let onJumpToLine: (Int) -> Void
    let onCopyMarkdown: () -> Void
    let onOpenReplyStudio: () -> Void
    let onOpenAiSettings: () -> Void

    @Environment(\.plumePalette) private var palette
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    @State private var showCounterpart: Bool = false
    @State private var copiedStepId: String? = nil
    @State private var didCopyMarkdown: Bool = false
    @State private var resetTask: Task<Void, Never>? = nil

    private func s(_ key: String) -> String {
        CodeInspectorAiL10n.string(key, localeCode: localeCode)
    }

    private func sf(_ key: String, _ args: CVarArg...) -> String {
        let isZh = localeCode.lowercased().hasPrefix("zh")
        let locale = Locale(identifier: isZh ? "zh_Hans" : "en")
        return String(
            format: CodeInspectorAiL10n.string(key, localeCode: localeCode),
            locale: locale,
            arguments: args
        )
    }

    var body: some View {
        VStack(spacing: 0) {
            drawerHeader
            Divider().overlay(palette.borderSubtle)
            controlsBar
            Divider().overlay(palette.borderSubtle)

            if !isAiLive && !isDemoActive {
                aiDisabledBanner
                Divider().overlay(palette.borderSubtle)
            }

            ScrollView(.vertical, showsIndicators: true) {
                VStack(alignment: .leading, spacing: PlumeMetrics.space3) {
                    if isRunning {
                        loadingCard
                    } else if let errorMessage, !errorMessage.isEmpty {
                        errorBanner(errorMessage)
                    }

                    if let report {
                        reportContent(report)
                    } else if !isRunning {
                        emptyPromptCard
                    }
                }
                .padding(PlumeMetrics.space3)
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)

            if report != nil {
                Divider().overlay(palette.borderSubtle)
                drawerFooter
            }
        }
        .frame(width: 312)
        .background(palette.canvasList.opacity(palette.isDark ? 0.85 : 0.72))
        .onDisappear {
            resetTask?.cancel()
            resetTask = nil
        }
    }

    // MARK: - Header & Controls

    private var drawerHeader: some View {
        HStack(spacing: PlumeMetrics.space2) {
            Image(systemName: "sparkles")
                .font(.system(size: 12, weight: .semibold))
                .foregroundStyle(palette.accentAi)

            VStack(alignment: .leading, spacing: 1) {
                Text(s("code_ai.drawer.title"))
                    .plumeFont(PlumeTypography.caption)
                    .fontWeight(.semibold)
                    .foregroundStyle(palette.inkPrimary)
                    .lineLimit(1)
                Text(s("code_ai.drawer.subtitle"))
                    .font(.system(size: 10))
                    .foregroundStyle(palette.inkTertiary)
                    .lineLimit(1)
            }

            Spacer(minLength: 4)

            if let report {
                statusBadge(for: report)
            }

            Button {
                onRunDiagnosis(true)
            } label: {
                Image(systemName: "arrow.clockwise")
                    .font(.system(size: 11, weight: .semibold))
                    .foregroundStyle(palette.inkSecondary)
                    .frame(width: 24, height: 24)
                    .background(PlumeMetrics.roundedShape(PlumeMetrics.radiusXs).fill(palette.surfaceSubtle))
            }
            .buttonStyle(PlumePressButtonStyle())
            .focusEffectDisabled()
            .disabled(isRunning)
            .help(s("code_ai.drawer.refresh_help"))
        }
        .padding(.horizontal, PlumeMetrics.space3)
        .padding(.vertical, PlumeMetrics.space2 + 2)
    }

    private var controlsBar: some View {
        HStack(spacing: 6) {
            Menu {
                ForEach(TranslationTargetLanguage.allCases) { lang in
                    Button {
                        targetLanguage = lang
                        onRunDiagnosis(false)
                    } label: {
                        HStack {
                            Text(lang.nativeName)
                            if lang == targetLanguage { Image(systemName: "checkmark") }
                        }
                    }
                }
            } label: {
                HStack(spacing: 4) {
                    Image(systemName: "globe")
                        .font(.system(size: 10, weight: .medium))
                        .foregroundStyle(palette.accentPrimary)
                    Text(targetLanguage.nativeName)
                        .font(.system(size: 11, weight: .medium))
                        .foregroundStyle(palette.inkPrimary)
                        .lineLimit(1)
                    Image(systemName: "chevron.down")
                        .font(.system(size: 8, weight: .semibold))
                        .foregroundStyle(palette.inkTertiary)
                }
                .padding(.horizontal, 8)
                .padding(.vertical, 4)
                .background(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm).fill(palette.surfaceCard))
                .overlay(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm).strokeBorder(palette.borderSubtle, lineWidth: 1))
            }
            .menuStyle(.borderlessButton)
            .fixedSize(horizontal: true, vertical: false)

            Menu {
                ForEach(CodeAiAudience.allCases) { item in
                    Button {
                        audience = item
                        onRunDiagnosis(false)
                    } label: {
                        Label(item.localizedTitle(localeCode: localeCode), systemImage: item.systemImage)
                    }
                }
            } label: {
                HStack(spacing: 4) {
                    Image(systemName: audience.systemImage)
                        .font(.system(size: 10, weight: .medium))
                        .foregroundStyle(palette.accentAi)
                    Text(audience.localizedTitle(localeCode: localeCode))
                        .font(.system(size: 11, weight: .medium))
                        .foregroundStyle(palette.inkPrimary)
                        .lineLimit(1)
                    Image(systemName: "chevron.down")
                        .font(.system(size: 8, weight: .semibold))
                        .foregroundStyle(palette.inkTertiary)
                }
                .padding(.horizontal, 8)
                .padding(.vertical, 4)
                .background(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm).fill(palette.surfaceCard))
                .overlay(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm).strokeBorder(palette.borderSubtle, lineWidth: 1))
            }
            .menuStyle(.borderlessButton)

            Spacer(minLength: 0)
        }
        .padding(.horizontal, PlumeMetrics.space3)
        .padding(.vertical, 7)
    }

    private var aiDisabledBanner: some View {
        HStack(spacing: 6) {
            Image(systemName: "info.circle.fill")
                .font(.system(size: 11))
                .foregroundStyle(palette.accentWarning)
            Text(s("code_ai.drawer.ai_disabled_notice"))
                .font(.system(size: 10.5))
                .foregroundStyle(palette.inkSecondary)
                .lineLimit(2)
            Spacer(minLength: 4)
            Button(s("code_ai.drawer.open_ai_settings")) {
                onOpenAiSettings()
            }
            .buttonStyle(SettingsActionButtonStyle(variant: .secondary, compact: true))
        }
        .padding(.horizontal, PlumeMetrics.space3)
        .padding(.vertical, 7)
        .background(palette.accentWarningSoft.opacity(0.65))
    }

    // MARK: - Report Sections

    @ViewBuilder
    private func reportContent(_ report: CodeAiDiagnosisReport) -> some View {
        // Severity, Category & Headline
        VStack(alignment: .leading, spacing: 6) {
            HStack(spacing: 6) {
                Label(report.severity.localizedTitle(localeCode: localeCode), systemImage: report.severity.systemImage)
                    .font(.system(size: 10, weight: .semibold))
                    .foregroundStyle(severityForeground(report.severity))
                    .padding(.horizontal, 7)
                    .padding(.vertical, 2.5)
                    .background(Capsule().fill(severityBackground(report.severity)))

                Text(report.category.localizedTitle(localeCode: localeCode))
                    .font(.system(size: 10, weight: .medium))
                    .foregroundStyle(palette.inkSecondary)
                    .padding(.horizontal, 7)
                    .padding(.vertical, 2.5)
                    .background(Capsule().fill(palette.surfaceCard))
                    .overlay(Capsule().strokeBorder(palette.borderSubtle, lineWidth: 0.75))
            }

            Text(report.headline)
                .font(.system(size: 12.5, weight: .semibold))
                .foregroundStyle(palette.inkPrimary)
                .fixedSize(horizontal: false, vertical: true)
        }

        // Secret Exposure Alert
        if !report.secretWarnings.isEmpty {
            VStack(alignment: .leading, spacing: 5) {
                Label(s("code_ai.section.secrets"), systemImage: "key.slash.fill")
                    .font(.system(size: 11, weight: .semibold))
                    .foregroundStyle(palette.accentDanger)
                ForEach(report.secretWarnings, id: \.self) { warning in
                    Text("• \(warning)")
                        .font(.system(size: 10.5, design: .monospaced))
                        .foregroundStyle(palette.inkPrimary)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
            .padding(PlumeMetrics.space2)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm).fill(palette.accentDangerSoft))
            .overlay(
                PlumeMetrics.roundedShape(PlumeMetrics.radiusSm)
                    .strokeBorder(palette.accentDanger.opacity(0.32), lineWidth: 1)
            )
        }

        // Root Cause & Bilingual Counterpart Toggle
        VStack(alignment: .leading, spacing: 6) {
            HStack {
                Text(s("code_ai.section.root_cause"))
                    .font(.system(size: 10.5, weight: .semibold))
                    .foregroundStyle(palette.inkTertiary)
                Spacer()
                if let counterpart = report.bilingualCounterpartSummary, !counterpart.isEmpty {
                    Button {
                        PlumeMotion.perform(PlumeMotion.snappy, reduceMotion: reduceMotion) {
                            showCounterpart.toggle()
                        }
                    } label: {
                        HStack(spacing: 3) {
                            Image(systemName: "character.book.closed")
                                .font(.system(size: 9.5))
                            Text(s("code_ai.section.bilingual_toggle"))
                                .font(.system(size: 10, weight: .medium))
                        }
                        .foregroundStyle(showCounterpart ? palette.accentAi : palette.accentPrimary)
                    }
                    .buttonStyle(.plain)
                    .focusEffectDisabled()
                }
            }

            Text(report.rootCauseSummary)
                .font(.system(size: 11.5))
                .foregroundStyle(palette.inkPrimary)
                .textSelection(.enabled)
                .fixedSize(horizontal: false, vertical: true)

            if showCounterpart, let counterpart = report.bilingualCounterpartSummary, !counterpart.isEmpty {
                Text(counterpart)
                    .font(.system(size: 11))
                    .foregroundStyle(palette.inkSecondary)
                    .textSelection(.enabled)
                    .padding(7)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .background(PlumeMetrics.roundedShape(PlumeMetrics.radiusXs).fill(palette.surfaceSubtle))
            }
        }
        .padding(PlumeMetrics.space2 + 2)
        .background(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm).fill(palette.surfaceCard))
        .overlay(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm).strokeBorder(palette.borderSubtle, lineWidth: 1))

        // Pinpointed Line Findings (clickable jump)
        if !report.lineFindings.isEmpty {
            VStack(alignment: .leading, spacing: 6) {
                HStack {
                    Text(sf("code_ai.section.line_findings", Int64(report.lineFindings.count)))
                        .font(.system(size: 10.5, weight: .semibold))
                        .foregroundStyle(palette.inkTertiary)
                    Spacer()
                    Text(s("code_ai.section.jump_hint"))
                        .font(.system(size: 9.5))
                        .foregroundStyle(palette.inkTertiary)
                }

                ForEach(report.lineFindings) { finding in
                    Button {
                        onJumpToLine(finding.lineNumber)
                    } label: {
                        VStack(alignment: .leading, spacing: 4) {
                            HStack(spacing: 5) {
                                Text("L\(finding.lineNumber)")
                                    .font(.system(size: 10, weight: .bold, design: .monospaced))
                                    .foregroundStyle(palette.accentDanger)
                                    .padding(.horizontal, 5)
                                    .padding(.vertical, 1.5)
                                    .background(Capsule().fill(palette.accentDangerSoft))

                                Text(finding.snippet)
                                    .font(.system(size: 10.5, design: .monospaced))
                                    .foregroundStyle(palette.inkPrimary)
                                    .lineLimit(1)
                                    .truncationMode(.tail)

                                Spacer(minLength: 0)
                                Image(systemName: "arrow.right.circle")
                                    .font(.system(size: 10))
                                    .foregroundStyle(palette.accentPrimary)
                            }
                            Text(finding.whyItFails)
                                .font(.system(size: 10.5))
                                .foregroundStyle(palette.inkSecondary)
                                .multilineTextAlignment(.leading)
                                .fixedSize(horizontal: false, vertical: true)
                        }
                        .padding(8)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .background(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm).fill(palette.surfaceCard))
                        .overlay(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm).strokeBorder(palette.borderSubtle, lineWidth: 1))
                    }
                    .buttonStyle(PlumePressButtonStyle(pressedScale: 0.985))
                    .focusEffectDisabled()
                }
            }
        }

        // Remediation Steps
        if !report.fixSteps.isEmpty {
            VStack(alignment: .leading, spacing: 6) {
                Text(s("code_ai.section.fix_steps"))
                    .font(.system(size: 10.5, weight: .semibold))
                    .foregroundStyle(palette.inkTertiary)

                ForEach(report.fixSteps) { step in
                    VStack(alignment: .leading, spacing: 5) {
                        Text(step.title)
                            .font(.system(size: 11.5, weight: .semibold))
                            .foregroundStyle(palette.inkPrimary)
                        if !step.detail.isEmpty {
                            Text(step.detail)
                                .font(.system(size: 10.5))
                                .foregroundStyle(palette.inkSecondary)
                                .fixedSize(horizontal: false, vertical: true)
                        }
                        if let cmd = step.commandOrPatch, !cmd.isEmpty {
                            HStack(spacing: 6) {
                                Text(cmd)
                                    .font(.system(size: 10.5, design: .monospaced))
                                    .foregroundStyle(palette.inkPrimary)
                                    .textSelection(.enabled)
                                    .lineLimit(3)
                                Spacer(minLength: 4)
                                Button {
                                    copyCommand(cmd, stepId: step.id)
                                } label: {
                                    Text(s(copiedStepId == step.id ? "code_ai.fix.copied_cmd" : "code_ai.fix.copy_cmd"))
                                        .font(.system(size: 10, weight: .semibold))
                                        .foregroundStyle(copiedStepId == step.id ? palette.accentSuccess : palette.accentPrimary)
                                        .padding(.horizontal, 6)
                                        .padding(.vertical, 3)
                                        .background(Capsule().fill(palette.surfaceCard))
                                }
                                .buttonStyle(.plain)
                                .focusEffectDisabled()
                            }
                            .padding(7)
                            .background(PlumeMetrics.roundedShape(PlumeMetrics.radiusXs).fill(palette.surfaceSubtle))
                        }
                        if let risk = step.riskNote, !risk.isEmpty {
                            Text(sf("code_ai.fix.risk_prefix", risk))
                                .font(.system(size: 10))
                                .foregroundStyle(palette.accentWarning)
                        }
                    }
                    .padding(8)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .background(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm).fill(palette.surfaceCard))
                    .overlay(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm).strokeBorder(palette.borderSubtle, lineWidth: 1))
                }
            }
        }

        // Technical Glossary Pills
        if !report.glossaryPills.isEmpty {
            VStack(alignment: .leading, spacing: 6) {
                Text(s("code_ai.section.glossary"))
                    .font(.system(size: 10.5, weight: .semibold))
                    .foregroundStyle(palette.inkTertiary)

                ForEach(report.glossaryPills) { pill in
                    HStack(alignment: .top, spacing: 6) {
                        Text(pill.term)
                            .font(.system(size: 10, weight: .semibold, design: .monospaced))
                            .foregroundStyle(palette.accentAi)
                            .padding(.horizontal, 6)
                            .padding(.vertical, 2)
                            .background(Capsule().fill(palette.accentAiSoft))
                        Text(pill.localizedMeaning)
                            .font(.system(size: 10.5))
                            .foregroundStyle(palette.inkSecondary)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                }
            }
        }
    }

    // MARK: - States & Footer

    private var loadingCard: some View {
        HStack(spacing: 8) {
            ProgressView()
                .controlSize(.small)
            Text(s("code_ai.drawer.loading"))
                .font(.system(size: 11.5))
                .foregroundStyle(palette.inkSecondary)
        }
        .padding(PlumeMetrics.space3)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm).fill(palette.surfaceCard))
        .overlay(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm).strokeBorder(palette.borderSubtle, lineWidth: 1))
    }

    private func errorBanner(_ message: String) -> some View {
        HStack(spacing: 6) {
            Image(systemName: "exclamationmark.triangle.fill")
                .font(.system(size: 11))
                .foregroundStyle(palette.accentDanger)
            Text(message)
                .font(.system(size: 10.5))
                .foregroundStyle(palette.inkPrimary)
                .lineLimit(3)
        }
        .padding(8)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm).fill(palette.accentDangerSoft))
    }

    private var emptyPromptCard: some View {
        VStack(spacing: 8) {
            Image(systemName: "sparkles")
                .font(.system(size: 20, weight: .semibold))
                .foregroundStyle(palette.accentAi)
            Text(s("code_ai.drawer.empty_title"))
                .font(.system(size: 12, weight: .semibold))
                .foregroundStyle(palette.inkPrimary)
            Text(s("code_ai.drawer.empty_subtitle"))
                .font(.system(size: 11))
                .foregroundStyle(palette.inkSecondary)
                .multilineTextAlignment(.center)
            Button(s("code_ai.drawer.run_action")) {
                onRunDiagnosis(false)
            }
            .buttonStyle(SettingsActionButtonStyle(variant: .primary, compact: true))
        }
        .padding(PlumeMetrics.space4)
        .frame(maxWidth: .infinity)
    }

    private var drawerFooter: some View {
        HStack(spacing: 6) {
            Button {
                onCopyMarkdown()
                didCopyMarkdown = true
                scheduleReset { didCopyMarkdown = false }
            } label: {
                Label(
                    s(didCopyMarkdown ? "code_ai.drawer.copy_markdown_done" : "code_ai.drawer.copy_markdown"),
                    systemImage: didCopyMarkdown ? "checkmark" : "doc.text"
                )
                .font(.system(size: 11, weight: .medium))
            }
            .buttonStyle(SettingsActionButtonStyle(variant: .secondary, compact: true))
            .help(s("code_ai.drawer.copy_markdown_help"))

            Spacer(minLength: 4)

            Button {
                onOpenReplyStudio()
            } label: {
                Label(s("code_ai.drawer.draft_reply"), systemImage: "envelope.badge.shield.half.filled")
                    .font(.system(size: 11, weight: .semibold))
            }
            .buttonStyle(SettingsActionButtonStyle(variant: .primary, compact: true))
        }
        .padding(.horizontal, PlumeMetrics.space3)
        .padding(.vertical, 8)
        .background(palette.surfaceCard)
    }

    // MARK: - Helpers

    private func statusBadge(for report: CodeAiDiagnosisReport) -> some View {
        let labelKey: String = {
            if report.isDemoFallback { return "code_ai.badge.demo" }
            if report.isHeuristicFallback { return "code_ai.badge.heuristic" }
            if report.isFromCache { return "code_ai.badge.cached" }
            return "code_ai.badge.live"
        }()
        let fg: Color = report.isHeuristicFallback ? palette.accentWarning : palette.accentAi
        let bg: Color = report.isHeuristicFallback ? palette.accentWarningSoft : palette.accentAiSoft
        return Text(s(labelKey))
            .font(.system(size: 9.5, weight: .semibold))
            .foregroundStyle(fg)
            .padding(.horizontal, 6)
            .padding(.vertical, 2)
            .background(Capsule().fill(bg))
    }

    private func severityForeground(_ severity: CodeAiSeverity) -> Color {
        switch severity {
        case .critical, .high: palette.accentDanger
        case .medium: palette.accentWarning
        case .info: palette.accentPrimary
        }
    }

    private func severityBackground(_ severity: CodeAiSeverity) -> Color {
        switch severity {
        case .critical, .high: palette.accentDangerSoft
        case .medium: palette.accentWarningSoft
        case .info: palette.accentPrimarySoft
        }
    }

    private func copyCommand(_ command: String, stepId: String) {
        NSPasteboard.general.clearContents()
        NSPasteboard.general.setString(command, forType: .string)
        copiedStepId = stepId
        scheduleReset { copiedStepId = nil }
    }

    private func scheduleReset(_ block: @escaping @MainActor () -> Void) {
        resetTask?.cancel()
        resetTask = Task { @MainActor in
            try? await Task.sleep(for: .seconds(1.6))
            guard !Task.isCancelled else { return }
            block()
        }
    }
}
