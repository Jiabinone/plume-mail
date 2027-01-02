import PlumeAppCore
import PlumeModels
import PlumeReaderKit
import SwiftUI

/// Compact Plume Atelier inline drawer embedded below `RelatedThreadsCardView` showing
/// the cross-thread bilingual executive narrative, delta chips, clickable `[#N]` citations,
/// and a direct launch CTA to the full `RelatedThreadsAiSynthesizerSheetView`.
struct RelatedThreadsAiDrawerView: View {
    let report: RelatedThreadSynthesisReport?
    let isLoading: Bool
    let errorMessage: String?
    let isAiEnabled: Bool
    let isDemoActive: Bool
    let localeCode: String

    @Binding var targetLanguage: TranslationTargetLanguage
    @Binding var showBilingual: Bool

    let onRefresh: () -> Void
    let onJumpToMessage: (String) -> Void
    let onOpenStudio: () -> Void
    let onOpenAiSettings: () -> Void
    let onClose: () -> Void

    @Environment(\.plumePalette) private var palette
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private func s(_ key: String) -> String {
        RelatedThreadsAiL10n.string(key, localeCode: localeCode)
    }

    private func sf(_ key: String, _ args: CVarArg...) -> String {
        RelatedThreadsAiL10n.format(key, localeCode: localeCode, arguments: args)
    }

    var body: some View {
        VStack(alignment: .leading, spacing: PlumeMetrics.space2) {
            Rectangle()
                .fill(palette.borderSubtle)
                .frame(height: 1)
                .padding(.top, 2)

            drawerHeaderBar

            if isLoading && report == nil {
                loadingRow
            } else if let errorMessage, report == nil {
                errorRow(errorMessage)
            } else if let report {
                reportContent(report)
            } else {
                emptyRow
            }
        }
        .padding(PlumeMetrics.space2 + 2)
        .background(
            PlumeMetrics.roundedShape(PlumeMetrics.radiusSm)
                .fill(palette.surfaceSubtle.opacity(0.75))
        )
        .overlay(
            PlumeMetrics.roundedShape(PlumeMetrics.radiusSm)
                .strokeBorder(palette.accentAi.opacity(0.24), lineWidth: 0.85)
        )
    }

    // MARK: - Header

    private var drawerHeaderBar: some View {
        HStack(spacing: 6) {
            Image(systemName: "sparkles")
                .font(.system(size: 10.5, weight: .semibold))
                .foregroundStyle(palette.accentAi)

            Text(s("rt_ai.drawer.title"))
                .font(.system(size: 11, weight: .semibold))
                .foregroundStyle(palette.inkPrimary)
                .lineLimit(1)

            if let report {
                sourceStatusBadge(report)
                factGuardBadge(report.factGuard)
                if !report.factGuard.currencyUnitWarnings.isEmpty {
                    currencyShiftBadge(report.factGuard.currencyUnitWarnings)
                }
            }

            Spacer(minLength: 4)

            Menu {
                ForEach(TranslationTargetLanguage.allCases) { lang in
                    Button {
                        targetLanguage = lang
                    } label: {
                        HStack {
                            Text(lang.nativeName)
                            if lang == targetLanguage {
                                Image(systemName: "checkmark")
                            }
                        }
                    }
                }
            } label: {
                HStack(spacing: 3.5) {
                    Image(systemName: "globe")
                        .font(.system(size: 9.5, weight: .semibold))
                    Text(targetLanguage.nativeName)
                        .font(.system(size: 10, weight: .medium))
                        .lineLimit(1)
                }
                .foregroundStyle(palette.inkPrimary)
                .padding(.horizontal, 6.5)
                .padding(.vertical, 3)
                .background(PlumeMetrics.roundedShape(PlumeMetrics.radiusXs).fill(palette.surfaceCard))
                .overlay(PlumeMetrics.roundedShape(PlumeMetrics.radiusXs).strokeBorder(palette.borderSubtle, lineWidth: 0.75))
            }
            .menuStyle(.borderlessButton)
            .fixedSize()

            Button {
                PlumeMotion.perform(PlumeMotion.snappy, reduceMotion: reduceMotion) {
                    showBilingual.toggle()
                }
            } label: {
                Text(s("rt_ai.drawer.bilingual"))
                    .font(.system(size: 10, weight: showBilingual ? .semibold : .medium))
                    .foregroundStyle(showBilingual ? palette.accentAi : palette.inkSecondary)
                    .padding(.horizontal, 6.5)
                    .padding(.vertical, 3)
                    .background(
                        Capsule().fill(showBilingual ? palette.accentAiSoft : palette.surfaceCard)
                    )
                    .overlay(
                        Capsule().strokeBorder(showBilingual ? palette.accentAi.opacity(0.35) : palette.borderSubtle, lineWidth: 0.75)
                    )
            }
            .buttonStyle(.plain)
            .focusEffectDisabled()

            PlumeIconButton(
                systemImage: "arrow.clockwise",
                size: 20,
                iconSize: 9.5,
                helpText: s("rt_ai.drawer.refresh"),
                accessibilityLabelText: s("rt_ai.drawer.refresh"),
                action: onRefresh
            )
            .disabled(isLoading)

            PlumeIconButton(
                systemImage: "xmark",
                size: 20,
                iconSize: 9.5,
                helpText: s("rt_ai.drawer.close"),
                accessibilityLabelText: s("rt_ai.drawer.close"),
                action: onClose
            )
        }
    }

    // MARK: - States

    private var loadingRow: some View {
        HStack(spacing: PlumeMetrics.space2) {
            if reduceMotion {
                Circle().fill(palette.accentAi).frame(width: 6, height: 6)
            } else {
                ProgressView().controlSize(.mini).scaleEffect(0.75)
            }
            Text(s("rt_ai.drawer.loading"))
                .plumeFont(PlumeTypography.caption)
                .foregroundStyle(palette.inkSecondary)
        }
        .padding(.vertical, 6)
    }

    private func errorRow(_ message: String) -> some View {
        HStack(spacing: PlumeMetrics.space2) {
            Image(systemName: "exclamationmark.triangle.fill")
                .font(.system(size: 11, weight: .semibold))
                .foregroundStyle(palette.accentDanger)
            Text(message)
                .plumeFont(PlumeTypography.caption)
                .foregroundStyle(palette.accentDanger)
                .lineLimit(2)
            Spacer(minLength: 4)
            PlumeSubtlePillButton(title: s("rt_ai.drawer.retry"), horizontalPadding: 8, action: onRefresh)
        }
        .padding(PlumeMetrics.space2)
        .background(PlumeMetrics.roundedShape(PlumeMetrics.radiusXs).fill(palette.accentDangerSoft))
    }

    private var emptyRow: some View {
        HStack(spacing: PlumeMetrics.space2) {
            Text(s("rt_ai.drawer.empty"))
                .plumeFont(PlumeTypography.caption)
                .foregroundStyle(palette.inkSecondary)
            Spacer(minLength: 4)
            PlumeSubtlePillButton(title: s("rt_ai.drawer.refresh"), systemImage: "sparkles", horizontalPadding: 8, action: onRefresh)
        }
        .padding(.vertical, 4)
    }

    // MARK: - Report Body

    @ViewBuilder
    private func reportContent(_ report: RelatedThreadSynthesisReport) -> some View {
        if report.isHeuristicFallback && !isAiEnabled && !isDemoActive {
            HStack(spacing: PlumeMetrics.space2) {
                Image(systemName: "sparkles")
                    .font(.system(size: 10.5))
                    .foregroundStyle(palette.accentAi)
                Text(s("rt_ai.drawer.ai_disabled"))
                    .font(.system(size: 10.5))
                    .foregroundStyle(palette.inkSecondary)
                    .fixedSize(horizontal: false, vertical: true)
                Spacer(minLength: 4)
                PlumeSubtlePillButton(
                    title: s("rt_ai.drawer.open_settings"),
                    prominentTint: palette.accentPrimary,
                    horizontalPadding: 8,
                    action: onOpenAiSettings
                )
            }
            .padding(6.5)
            .background(PlumeMetrics.roundedShape(PlumeMetrics.radiusXs).fill(palette.surfaceCard))
        }

        VStack(alignment: .leading, spacing: 4) {
            Text(report.executiveNarrative)
                .plumeFont(PlumeTypography.callout)
                .foregroundStyle(palette.inkPrimary)
                .fixedSize(horizontal: false, vertical: true)

            if showBilingual, let bi = report.bilingualNarrative, !bi.isEmpty {
                Text(bi)
                    .font(.system(size: 11))
                    .foregroundStyle(palette.inkSecondary)
                    .fixedSize(horizontal: false, vertical: true)
                    .padding(.top, 2)
            }
        }

        if !report.deltas.isEmpty {
            VStack(alignment: .leading, spacing: 4) {
                Text(s("rt_ai.drawer.deltas_label"))
                    .font(.system(size: 10, weight: .semibold))
                    .foregroundStyle(palette.inkTertiary)

                PlumeFlowLayout(horizontalSpacing: 5, verticalSpacing: 5) {
                    ForEach(report.deltas.prefix(4)) { delta in
                        deltaChip(delta)
                    }
                }
            }
        }

        if !report.citations.isEmpty {
            VStack(alignment: .leading, spacing: 4) {
                Text(s("rt_ai.drawer.citations_label"))
                    .font(.system(size: 10, weight: .semibold))
                    .foregroundStyle(palette.inkTertiary)

                PlumeFlowLayout(horizontalSpacing: 5, verticalSpacing: 5) {
                    ForEach(report.citations) { ref in
                        Button {
                            onJumpToMessage(ref.messageId)
                        } label: {
                            HStack(spacing: 4) {
                                Text("[#\(ref.index)]")
                                    .font(.system(size: 10, weight: .bold).monospacedDigit())
                                    .foregroundStyle(palette.accentPrimary)
                                Text(ref.senderLabel)
                                    .font(.system(size: 10, weight: .medium))
                                    .foregroundStyle(palette.inkPrimary)
                                    .lineLimit(1)
                            }
                            .padding(.horizontal, 6.5)
                            .padding(.vertical, 3)
                            .background(Capsule().fill(palette.surfaceCard))
                            .overlay(Capsule().strokeBorder(palette.borderSubtle, lineWidth: 0.75))
                        }
                        .buttonStyle(PlumePressButtonStyle(pressedScale: 0.98))
                        .focusEffectDisabled()
                        .help(sf("rt_ai.drawer.jump_thread", Int64(ref.index)) + " · " + ref.subject)
                    }
                }
            }
        }

        HStack(spacing: PlumeMetrics.space2) {
            if !report.carryOverItems.isEmpty {
                HStack(spacing: 4) {
                    Image(systemName: "checklist")
                        .font(.system(size: 10, weight: .semibold))
                        .foregroundStyle(palette.accentWarning)
                    Text(sf("rt_ai.drawer.carryover_count", Int64(report.carryOverItems.count)))
                        .font(.system(size: 10.5, weight: .medium))
                        .foregroundStyle(palette.inkSecondary)
                }
            }

            Spacer(minLength: 4)

            Button(action: onOpenStudio) {
                HStack(spacing: 4.5) {
                    Image(systemName: "rectangle.expand.vertical")
                        .font(.system(size: 10, weight: .semibold))
                    Text(s("rt_ai.drawer.open_studio"))
                        .font(.system(size: 10.5, weight: .semibold))
                }
            }
            .buttonStyle(SettingsActionButtonStyle(variant: .primary, compact: true))
            .fixedSize(horizontal: true, vertical: false)
        }
        .padding(.top, 2)
    }

    // MARK: - Badges & Chips

    @ViewBuilder
    private func sourceStatusBadge(_ report: RelatedThreadSynthesisReport) -> some View {
        if report.isDemoFallback {
            badgePill(s("rt_ai.drawer.badge_demo"), icon: "sparkles", fg: palette.accentWarning, bg: palette.accentWarningSoft)
        } else if report.isHeuristicFallback {
            badgePill(s("rt_ai.drawer.badge_heuristic"), icon: "doc.plaintext", fg: palette.inkSecondary, bg: palette.surfaceCard)
        } else if report.fromCache {
            badgePill(s("rt_ai.drawer.badge_cached"), icon: "bolt.fill", fg: palette.accentPrimary, bg: palette.accentPrimarySoft)
        }
    }

    private func factGuardBadge(_ guardResult: RelatedThreadFactGuardResult) -> some View {
        let count = Int64(guardResult.isHealthy ? guardResult.verifiedTokens.count : guardResult.missingOrChangedTokens.count + guardResult.invalidCitations.count)
        return badgePill(
            guardResult.isHealthy
                ? sf("rt_ai.drawer.fact_ok", count)
                : sf("rt_ai.drawer.fact_warn", max(1, count)),
            icon: guardResult.isHealthy ? "checkmark.shield.fill" : "exclamationmark.triangle.fill",
            fg: guardResult.isHealthy ? palette.accentSuccess : palette.accentWarning,
            bg: guardResult.isHealthy ? palette.accentSuccessSoft : palette.accentWarningSoft
        )
    }

    private func currencyShiftBadge(_ warnings: [String]) -> some View {
        let detail = warnings.prefix(4).joined(separator: ", ")
        return badgePill(
            sf("rt_ai.drawer.fx_warn", Int64(warnings.count)),
            icon: "arrow.left.arrow.right.circle.fill",
            fg: palette.accentWarning,
            bg: palette.accentWarningSoft
        )
        .help(sf("rt_ai.drawer.fx_warn_help", detail))
    }

    private func deltaChip(_ delta: RelatedThreadDeltaItem) -> some View {
        let (fg, bg): (Color, Color) = switch delta.severity {
        case .high: (palette.accentDanger, palette.accentDangerSoft)
        case .medium: (palette.accentWarning, palette.accentWarningSoft)
        case .info: (palette.accentPrimary, palette.accentPrimarySoft)
        }
        return HStack(spacing: 4) {
            Image(systemName: delta.severity.systemImage)
                .font(.system(size: 9.5, weight: .semibold))
                .foregroundStyle(fg)
            Text("\(delta.topic): \(delta.earlierValue) → \(delta.currentValue)")
                .font(.system(size: 10, weight: .medium))
                .foregroundStyle(palette.inkPrimary)
                .lineLimit(1)
        }
        .padding(.horizontal, 7)
        .padding(.vertical, 3)
        .background(Capsule().fill(bg))
        .help(delta.explanation)
    }

    private func badgePill(_ title: String, icon: String, fg: Color, bg: Color) -> some View {
        HStack(spacing: 3) {
            Image(systemName: icon)
                .font(.system(size: 9, weight: .semibold))
            Text(title)
                .font(.system(size: 9.5, weight: .semibold))
                .lineLimit(1)
        }
        .foregroundStyle(fg)
        .padding(.horizontal, 6)
        .padding(.vertical, 2)
        .background(Capsule().fill(bg))
    }
}
