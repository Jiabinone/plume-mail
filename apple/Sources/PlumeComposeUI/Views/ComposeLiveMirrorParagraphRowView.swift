import PlumeAppCore
import PlumeComposeKit
import PlumeModels
import SwiftUI

/// Side-by-side aligned native↔target paragraph editor card with dirty detection,
/// per-paragraph lock protection, glossary chips, and numeric/date fact-guard warnings.
package struct ComposeLiveMirrorParagraphRowView: View {
    package let paragraph: ComposeMirrorParagraph
    package let targetLanguage: TranslationTargetLanguage
    package let canDelete: Bool
    package let localeCode: String
    package let onSourceChanged: (String) -> Void
    package let onTargetChanged: (String) -> Void
    package let onRetranslate: () -> Void
    package let onToggleLock: () -> Void
    package let onDelete: () -> Void

    @Environment(\.plumePalette) private var palette

    package init(
        paragraph: ComposeMirrorParagraph,
        targetLanguage: TranslationTargetLanguage,
        canDelete: Bool,
        localeCode: String,
        onSourceChanged: @escaping (String) -> Void,
        onTargetChanged: @escaping (String) -> Void,
        onRetranslate: @escaping () -> Void,
        onToggleLock: @escaping () -> Void,
        onDelete: @escaping () -> Void
    ) {
        self.paragraph = paragraph
        self.targetLanguage = targetLanguage
        self.canDelete = canDelete
        self.localeCode = localeCode
        self.onSourceChanged = onSourceChanged
        self.onTargetChanged = onTargetChanged
        self.onRetranslate = onRetranslate
        self.onToggleLock = onToggleLock
        self.onDelete = onDelete
    }

    private func l(_ key: String) -> String {
        ComposeLiveMirrorL10n.string(key, localeCode: localeCode)
    }

    private func lf(_ key: String, _ args: CVarArg...) -> String {
        ComposeLiveMirrorL10n.formatArgs(key, localeCode: localeCode, arguments: args)
    }

    private var stateColors: (fg: Color, bg: Color, icon: String) {
        switch paragraph.state {
        case .idle:
            return (palette.inkTertiary, palette.surfaceSubtle, "circle.dotted")
        case .synced:
            return (palette.accentSuccess, palette.accentSuccessSoft, "checkmark.circle.fill")
        case .dirty:
            return (palette.accentWarning, palette.accentWarningSoft, "pencil.circle.fill")
        case .translating:
            return (palette.accentAi, palette.accentAiSoft, "sparkles")
        case .locked:
            return (palette.accentAi, palette.accentAiSoft, "lock.fill")
        case .manualOverride:
            return (palette.accentPrimary, palette.accentPrimarySoft, "hand.draw.fill")
        case .error:
            return (palette.accentDanger, palette.accentDangerSoft, "exclamationmark.triangle.fill")
        }
    }

    private var cardBorderColor: Color {
        if paragraph.isLocked { return palette.accentAi.opacity(0.36) }
        if paragraph.state == .dirty { return palette.accentWarning.opacity(0.38) }
        if paragraph.state == .error || !paragraph.factWarnings.isEmpty { return palette.accentDanger.opacity(0.35) }
        return palette.borderSubtle
    }

    package var body: some View {
        VStack(alignment: .leading, spacing: PlumeMetrics.space2) {
            headerStrip
            splitEditors
            if let errorMessage = paragraph.errorMessage, !errorMessage.isEmpty {
                HStack(spacing: 6) {
                    Image(systemName: "exclamationmark.triangle.fill")
                        .font(.system(size: 10.5, weight: .semibold))
                    Text(errorMessage)
                        .plumeFont(PlumeTypography.caption)
                        .lineLimit(2)
                }
                .foregroundStyle(palette.accentDanger)
                .padding(.horizontal, 8)
                .padding(.vertical, 4)
                .background(PlumeMetrics.roundedShape(PlumeMetrics.radiusXs).fill(palette.accentDangerSoft))
            }
        }
        .padding(PlumeMetrics.space3)
        .background(PlumeMetrics.roundedShape(PlumeMetrics.radiusMd).fill(palette.surfaceCard))
        .overlay(
            PlumeMetrics.roundedShape(PlumeMetrics.radiusMd)
                .strokeBorder(cardBorderColor, lineWidth: 1)
        )
    }

    private var headerStrip: some View {
        HStack(spacing: 6) {
            Text("P\(paragraph.index)")
                .plumeFont(PlumeTypography.badgeCount)
                .foregroundStyle(palette.inkPrimary)
                .padding(.horizontal, 7)
                .padding(.vertical, 2.5)
                .background(
                    PlumeMetrics.roundedShape(PlumeMetrics.radiusXs)
                        .fill(palette.surfaceSubtle)
                )

            statusBadge

            ForEach(Array(paragraph.matchedGlossaryTerms.prefix(2)), id: \.self) { term in
                miniBadge(
                    lf("mirror.row.glossary_hit_fmt", term),
                    icon: "lock.doc",
                    fg: palette.accentSuccess,
                    bg: palette.accentSuccessSoft
                )
            }

            ForEach(Array(paragraph.missingGlossaryTerms.prefix(1)), id: \.self) { term in
                miniBadge(
                    lf("mirror.row.glossary_miss_fmt", term),
                    icon: "exclamationmark.circle",
                    fg: palette.accentWarning,
                    bg: palette.accentWarningSoft
                )
            }

            if !paragraph.factWarnings.isEmpty {
                miniBadge(
                    lf("mirror.row.fact_badge_fmt", Int64(paragraph.factWarnings.count)),
                    icon: "number.circle.fill",
                    fg: palette.accentDanger,
                    bg: palette.accentDangerSoft
                )
                .help(paragraph.factWarnings.joined(separator: "\n"))
            }

            if paragraph.isManuallyEdited && !paragraph.isLocked {
                Button {
                    onToggleLock()
                } label: {
                    HStack(spacing: 3) {
                        Image(systemName: "lock")
                            .font(.system(size: 9.5, weight: .semibold))
                        Text(l("mirror.row.manual_lock_prompt"))
                            .plumeFont(PlumeTypography.timestamp)
                            .fontWeight(.semibold)
                    }
                    .foregroundStyle(palette.accentAi)
                    .padding(.horizontal, 7)
                    .padding(.vertical, 2.5)
                    .background(Capsule().fill(palette.accentAiSoft))
                }
                .buttonStyle(PlumePressButtonStyle())
                .focusEffectDisabled()
                .help(l("mirror.row.manual_lock_help"))
            }

            Spacer(minLength: PlumeMetrics.space2)

            HStack(spacing: 4) {
                PlumeIconButton(
                    systemImage: "arrow.triangle.2.circlepath",
                    isDisabled: paragraph.isLocked
                        || paragraph.isTranslating
                        || paragraph.sourceText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty,
                    size: 24,
                    iconSize: 11.5,
                    helpText: l("mirror.row.retranslate_help"),
                    action: onRetranslate
                )

                PlumeIconButton(
                    systemImage: paragraph.isLocked ? "lock.fill" : "lock.open",
                    isActive: paragraph.isLocked,
                    activeTint: palette.accentAi,
                    isDisabled: paragraph.isTranslating,
                    size: 24,
                    iconSize: 11.5,
                    helpText: paragraph.isLocked ? l("mirror.row.unlock_help") : l("mirror.row.lock_help"),
                    action: onToggleLock
                )

                PlumeIconButton(
                    systemImage: "trash",
                    isDestructive: true,
                    isDisabled: !canDelete || paragraph.isTranslating,
                    size: 24,
                    iconSize: 11.5,
                    helpText: l("mirror.row.delete_help"),
                    action: onDelete
                )
            }
        }
    }

    private var statusBadge: some View {
        let info = stateColors
        return HStack(spacing: 4) {
            if paragraph.isTranslating {
                ProgressView()
                    .controlSize(.mini)
                    .scaleEffect(0.7)
                    .frame(width: 10, height: 10)
            } else {
                Image(systemName: info.icon)
                    .font(.system(size: 10, weight: .semibold))
            }
            Text(paragraph.state.localizedLabel(localeCode: localeCode))
                .plumeFont(PlumeTypography.timestamp)
                .fontWeight(.semibold)
                .lineLimit(1)
        }
        .foregroundStyle(info.fg)
        .padding(.horizontal, 7)
        .padding(.vertical, 2.5)
        .background(Capsule(style: .continuous).fill(info.bg))
    }

    private var splitEditors: some View {
        HStack(alignment: .top, spacing: PlumeMetrics.space2) {
            editorColumn(
                title: l("mirror.row.native_header"),
                subtitle: nil,
                text: Binding(
                    get: { paragraph.sourceText },
                    set: { onSourceChanged($0) }
                ),
                placeholder: l("mirror.row.native_placeholder"),
                isDisabled: false,
                isLockedTint: false,
                isDirtyHighlight: paragraph.state == .dirty
            )

            VStack {
                Spacer(minLength: 26)
                Image(systemName: paragraph.isLocked ? "lock.fill" : "arrow.right")
                    .font(.system(size: 10.5, weight: .semibold))
                    .foregroundStyle(paragraph.isLocked ? palette.accentAi : palette.inkTertiary)
                Spacer(minLength: 10)
            }
            .frame(width: 16)

            editorColumn(
                title: "\(l("mirror.row.target_header")) · \(targetLanguage.nativeName)",
                subtitle: paragraph.isLocked ? l("mirror.row.locked_hint") : nil,
                text: Binding(
                    get: { paragraph.targetText },
                    set: { onTargetChanged($0) }
                ),
                placeholder: l("mirror.row.target_placeholder"),
                isDisabled: paragraph.isLocked,
                isLockedTint: paragraph.isLocked,
                isDirtyHighlight: false
            )
        }
    }

    private func editorColumn(
        title: String,
        subtitle: String?,
        text: Binding<String>,
        placeholder: String,
        isDisabled: Bool,
        isLockedTint: Bool,
        isDirtyHighlight: Bool
    ) -> some View {
        let shape = PlumeMetrics.roundedShape(PlumeMetrics.radiusSm)
        return VStack(alignment: .leading, spacing: 4) {
            HStack(spacing: 6) {
                Text(title)
                    .plumeFont(PlumeTypography.timestamp)
                    .fontWeight(.semibold)
                    .foregroundStyle(palette.inkTertiary)
                    .lineLimit(1)
                if let subtitle, !subtitle.isEmpty {
                    Text(subtitle)
                        .plumeFont(PlumeTypography.timestamp)
                        .foregroundStyle(palette.accentAi)
                        .lineLimit(1)
                }
                Spacer(minLength: 0)
            }

            ZStack(alignment: .topLeading) {
                if text.wrappedValue.isEmpty {
                    Text(placeholder)
                        .plumeFont(PlumeTypography.callout)
                        .foregroundStyle(palette.inkTertiary.opacity(0.75))
                        .padding(.horizontal, 10)
                        .padding(.vertical, 8)
                        .allowsHitTesting(false)
                }

                TextEditor(text: text)
                    .font(.system(size: 12.5))
                    .foregroundStyle(isLockedTint ? palette.inkSecondary : palette.inkPrimary)
                    .scrollContentBackground(.hidden)
                    .padding(.horizontal, 5)
                    .padding(.vertical, 4)
                    .disabled(isDisabled)
            }
            .frame(minHeight: 74, maxHeight: 156)
            .background(
                shape.fill(isLockedTint ? palette.accentAiSoft.opacity(0.35) : palette.canvasDetail)
            )
            .overlay(
                shape.strokeBorder(
                    isLockedTint
                        ? palette.accentAi.opacity(0.32)
                        : (isDirtyHighlight ? palette.accentWarning.opacity(0.45) : palette.borderSubtle),
                    lineWidth: 1
                )
            )
        }
        .frame(maxWidth: .infinity)
    }

    private func miniBadge(_ text: String, icon: String, fg: Color, bg: Color) -> some View {
        HStack(spacing: 3) {
            Image(systemName: icon)
                .font(.system(size: 9.5, weight: .semibold))
            Text(text)
                .plumeFont(PlumeTypography.timestamp)
                .lineLimit(1)
        }
        .foregroundStyle(fg)
        .padding(.horizontal, 6)
        .padding(.vertical, 2)
        .background(Capsule(style: .continuous).fill(bg))
    }
}
