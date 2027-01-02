import PlumeAppCore
import PlumeModels
import PlumeReaderKit
import SwiftUI

extension AiStructuredFactsSheetView {
    private static let outputLanguageOptions: [(code: String, label: String)] = [
        ("zh-Hans", "中文 (zh-Hans)"),
        ("en", "English (en)"),
        ("ja", "日本語 (ja)"),
        ("ko", "한국어 (ko)"),
        ("fr", "Français (fr)"),
        ("de", "Deutsch (de)"),
        ("es", "Español (es)"),
    ]

    // MARK: - Header Bar

    var headerBar: some View {
        HStack(spacing: PlumeMetrics.space3) {
            ZStack {
                PlumeMetrics.roundedShape(PlumeMetrics.radiusSm + 1).fill(palette.accentAiSoft)
                PlumeMetrics.roundedShape(PlumeMetrics.radiusSm + 1)
                    .strokeBorder(palette.accentAi.opacity(palette.isDark ? 0.36 : 0.24), lineWidth: 1)
                Image(systemName: "doc.text.magnifyingglass")
                    .font(.system(size: 13.5, weight: .semibold))
                    .foregroundStyle(palette.accentAi)
            }
            .frame(width: 32, height: 32)

            VStack(alignment: .leading, spacing: 2) {
                HStack(spacing: 7) {
                    Text(s("facts.sheet.title"))
                        .plumeFont(PlumeTypography.cardTitle)
                        .foregroundStyle(palette.inkPrimary)
                        .lineLimit(1)

                    if let report {
                        Text("\(report.sourceLanguage) → \(report.outputLanguage)")
                            .font(.system(size: 10, weight: .semibold))
                            .foregroundStyle(palette.accentPrimary)
                            .padding(.horizontal, 7)
                            .padding(.vertical, 2)
                            .background(Capsule().fill(palette.accentPrimarySoft))
                            .fixedSize()

                        if report.isDemoFallback {
                            Text(s("facts.card.demo_badge"))
                                .font(.system(size: 10, weight: .semibold))
                                .foregroundStyle(palette.accentWarning)
                                .padding(.horizontal, 7)
                                .padding(.vertical, 2)
                                .background(Capsule().fill(palette.accentWarningSoft))
                                .fixedSize()
                        }
                    }
                }

                Text(
                    detail.summary.subject.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
                        ? s("facts.sheet.subtitle")
                        : detail.summary.subject
                )
                .plumeFont(PlumeTypography.caption)
                .foregroundStyle(palette.inkSecondary)
                .lineLimit(1)
            }

            Spacer(minLength: PlumeMetrics.space2)

            outputLanguageMenu

            if let report, !report.isEmpty {
                PlumeSubtlePillButton(
                    title: s(didCopyMarkdown ? "facts.sheet.copied_markdown" : "facts.sheet.copy_markdown"),
                    systemImage: didCopyMarkdown ? "checkmark" : "doc.on.doc",
                    prominentTint: didCopyMarkdown ? palette.accentSuccess : nil
                ) {
                    let md = AiStructuredFactsEngine.exportMarkdownBrief(
                        report: report,
                        subject: detail.summary.subject,
                        sender: detail.summary.from.displayLabel,
                        localeCode: localeCode
                    )
                    onCopy(md, s("facts.toast.copied_markdown"))
                    didCopyMarkdown = true
                }
            }

            PlumeSubtlePillButton(
                title: s("facts.sheet.reextract"),
                systemImage: "arrow.clockwise",
                isLoading: isLoading
            ) {
                didCopyMarkdown = false
                Task { await controller.extract(detail: detail, store: store, forceRefresh: true) }
            }

            Button { dismiss() } label: {
                Text(s("facts.sheet.close"))
                    .plumeFont(PlumeTypography.caption)
                    .fontWeight(.medium)
                    .foregroundStyle(palette.inkPrimary)
                    .lineLimit(1)
                    .padding(.horizontal, 12)
                    .padding(.vertical, 5)
                    .background(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm).fill(palette.surfaceCard))
                    .overlay(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm).strokeBorder(palette.borderSubtle, lineWidth: 1))
            }
            .buttonStyle(PlumePressButtonStyle())
            .focusEffectDisabled()
            .fixedSize()
            .keyboardShortcut(.escape, modifiers: [])
        }
        .padding(.horizontal, PlumeMetrics.space4)
        .padding(.vertical, PlumeMetrics.space3)
        .background(palette.canvasDetail)
    }

    private var outputLanguageMenu: some View {
        let activeOverride = controller.outputLanguageOverrideByMessageId[messageId]?
            .trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        let isAuto = activeOverride.isEmpty

        return Menu {
            Button {
                selectOutputLanguage("")
            } label: {
                HStack {
                    Text(s("facts.sheet.language.auto"))
                    if isAuto {
                        Image(systemName: "checkmark")
                    }
                }
            }

            Divider()

            ForEach(Self.outputLanguageOptions, id: \.code) { option in
                Button {
                    selectOutputLanguage(option.code)
                } label: {
                    HStack {
                        Text(option.label)
                        if activeOverride == option.code {
                            Image(systemName: "checkmark")
                        }
                    }
                }
            }
        } label: {
            HStack(spacing: 4) {
                Image(systemName: "globe")
                    .font(.system(size: 11, weight: .medium))
                    .foregroundStyle(isAuto ? palette.inkSecondary : palette.accentAi)
                if !isAuto {
                    Text(activeOverride)
                        .font(.system(size: 10.5, weight: .semibold))
                        .foregroundStyle(palette.accentAi)
                        .lineLimit(1)
                }
                Image(systemName: "chevron.down")
                    .font(.system(size: 8.5, weight: .semibold))
                    .foregroundStyle(palette.inkTertiary)
            }
            .padding(.horizontal, 8)
            .padding(.vertical, 5)
            .background(
                PlumeMetrics.roundedShape(PlumeMetrics.radiusSm)
                    .fill(isAuto ? palette.surfaceCard : palette.accentAiSoft)
            )
            .overlay(
                PlumeMetrics.roundedShape(PlumeMetrics.radiusSm)
                    .strokeBorder(
                        isAuto ? palette.borderSubtle : palette.accentAi.opacity(palette.isDark ? 0.36 : 0.24),
                        lineWidth: 1
                    )
            )
        }
        .menuStyle(.borderlessButton)
        .fixedSize()
        .help(s("facts.sheet.language.menu"))
    }

    private func selectOutputLanguage(_ code: String) {
        didCopyMarkdown = false
        Task {
            await controller.extract(
                detail: detail,
                store: store,
                outputLanguageOverride: code,
                forceRefresh: false
            )
        }
    }
}
