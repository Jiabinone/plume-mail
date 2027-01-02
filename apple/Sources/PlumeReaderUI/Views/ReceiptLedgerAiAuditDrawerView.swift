import PlumeAppCore
import PlumeModels
import PlumeReaderKit
import SwiftUI

/// Collapsible Atelier AI Multi-Currency Receipt Auditor drawer embedded inside `ReceiptExpenseLedgerSheetView`.
struct ReceiptLedgerAiAuditDrawerView: View {
    let report: ReceiptLedgerAiAuditReport?
    let isLoading: Bool
    let errorMessage: String?
    let hasEntries: Bool
    let isAiEnabled: Bool
    let isDemoActive: Bool
    let localeCode: String
    @Binding var targetLanguage: TranslationTargetLanguage
    let onRunAudit: (_ forceRefresh: Bool) -> Void
    let onApplySuggestion: (_ suggestion: ReceiptAiCategorySuggestion) -> Void
    let onApplyAllSuggestions: () -> Void
    let onCopyMemo: () -> Void
    let onOpenReimbursementStudio: () -> Void
    let onOpenAiSettings: () -> Void
    let onClose: () -> Void

    @Environment(\.plumePalette) private var palette

    private func s(_ key: String) -> String {
        ReceiptLedgerAiL10n.string(key, localeCode: localeCode)
    }

    private func sf(_ key: String, _ args: CVarArg...) -> String {
        String(format: ReceiptLedgerAiL10n.string(key, localeCode: localeCode), locale: Locale(identifier: localeCode), arguments: args)
    }

    var body: some View {
        VStack(spacing: 0) {
            drawerHeader
            Divider().overlay(palette.borderSubtle)
            drawerBody
                .frame(maxWidth: .infinity)
                .frame(maxHeight: 260)
        }
        .background(palette.surfaceCard.opacity(0.65))
    }

    // MARK: - Header

    private var drawerHeader: some View {
        HStack(spacing: PlumeMetrics.space2) {
            Image(systemName: "sparkles")
                .font(.system(size: 12, weight: .semibold))
                .foregroundStyle(palette.accentAi)

            VStack(alignment: .leading, spacing: 1) {
                HStack(spacing: 6) {
                    Text(s("receipt_ai.drawer.title"))
                        .plumeFont(PlumeTypography.cardTitle)
                        .foregroundStyle(palette.inkPrimary)
                        .lineLimit(1)

                    if let report {
                        if isDemoActive && !isAiEnabled {
                            badgePill(s("receipt_ai.drawer.badge_demo"), fg: palette.accentWarning, bg: palette.accentWarningSoft)
                        } else if report.fromCache {
                            badgePill(s("receipt_ai.drawer.badge_cached"), fg: palette.accentPrimary, bg: palette.accentPrimarySoft)
                        } else if report.isHeuristicFallback {
                            badgePill(s("receipt_ai.drawer.badge_heuristic"), fg: palette.inkSecondary, bg: palette.surfaceSubtle)
                        }
                    }
                }
                Text(s("receipt_ai.drawer.subtitle"))
                    .plumeFont(PlumeTypography.timestamp)
                    .foregroundStyle(palette.inkTertiary)
                    .lineLimit(1)
            }

            Spacer(minLength: PlumeMetrics.space2)

            if let report {
                readinessPill(score: report.readinessScore)
            }

            languageMenu

            Button { onRunAudit(true) } label: {
                Label(
                    s(report == nil ? "receipt_ai.drawer.run" : "receipt_ai.drawer.refresh"),
                    systemImage: report == nil ? "sparkles" : "arrow.clockwise"
                )
                .lineLimit(1)
                .fixedSize(horizontal: true, vertical: false)
            }
            .buttonStyle(SettingsActionButtonStyle(variant: .secondary, compact: true))
            .disabled(isLoading || !hasEntries)
            .help(s("receipt_ai.drawer.refresh.help"))

            Button { onCopyMemo() } label: {
                Label(s("receipt_ai.drawer.copy_memo"), systemImage: "doc.on.clipboard")
                    .lineLimit(1)
                    .fixedSize(horizontal: true, vertical: false)
            }
            .buttonStyle(SettingsActionButtonStyle(variant: .secondary, compact: true))
            .disabled(!hasEntries)

            Button { onOpenReimbursementStudio() } label: {
                Label(s("receipt_ai.drawer.draft_reimbursement"), systemImage: "paperplane.fill")
                    .lineLimit(1)
                    .fixedSize(horizontal: true, vertical: false)
            }
            .buttonStyle(SettingsActionButtonStyle(variant: .primary, compact: true))
            .disabled(!hasEntries)

            Button { onClose() } label: {
                Image(systemName: "xmark")
                    .font(.system(size: 10.5, weight: .semibold))
                    .foregroundStyle(palette.inkSecondary)
                    .frame(width: 22, height: 22)
                    .background(Circle().fill(palette.surfaceSubtle))
            }
            .buttonStyle(.plain)
            .help(s("receipt_ai.drawer.close"))
        }
        .padding(.horizontal, PlumeMetrics.space4)
        .padding(.vertical, 9)
        .background(palette.surfaceCard)
    }

    private var languageMenu: some View {
        Menu {
            ForEach(TranslationTargetLanguage.allCases) { lang in
                Button {
                    targetLanguage = lang
                    onRunAudit(false)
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
            HStack(spacing: 4) {
                Image(systemName: "globe")
                    .font(.system(size: 10.5, weight: .medium))
                Text(targetLanguage.nativeName)
                    .font(.system(size: 11, weight: .medium))
                    .lineLimit(1)
                Image(systemName: "chevron.down")
                    .font(.system(size: 8.5, weight: .semibold))
            }
            .foregroundStyle(palette.inkPrimary)
            .padding(.horizontal, 8)
            .padding(.vertical, 4)
            .background(Capsule().fill(palette.surfaceSubtle))
            .overlay(Capsule().strokeBorder(palette.borderSubtle, lineWidth: 1))
        }
        .menuStyle(.borderlessButton)
        .menuIndicator(.hidden)
        .fixedSize()
        .help(s("receipt_ai.drawer.lang_label"))
    }

    // MARK: - Body

    @ViewBuilder
    private var drawerBody: some View {
        if !hasEntries {
            emptyState(
                icon: "tray",
                title: s("receipt_ai.drawer.no_items_title"),
                subtitle: s("receipt_ai.drawer.no_items_subtitle")
            )
        } else if isLoading && report == nil {
            VStack(spacing: PlumeMetrics.space2) {
                ProgressView().controlSize(.small)
                Text(s("receipt_ai.drawer.loading"))
                    .plumeFont(PlumeTypography.caption)
                    .foregroundStyle(palette.inkSecondary)
            }
            .frame(maxWidth: .infinity, minHeight: 130)
        } else if let errorMessage, report == nil {
            VStack(spacing: PlumeMetrics.space2) {
                Image(systemName: "exclamationmark.triangle.fill")
                    .font(.system(size: 18, weight: .semibold))
                    .foregroundStyle(palette.accentDanger)
                Text(errorMessage)
                    .plumeFont(PlumeTypography.caption)
                    .foregroundStyle(palette.accentDanger)
                    .multilineTextAlignment(.center)
                    .frame(maxWidth: 480)
                Button(s("receipt_ai.drawer.error_retry")) { onRunAudit(true) }
                    .buttonStyle(SettingsActionButtonStyle(variant: .secondary, compact: true))
            }
            .padding(PlumeMetrics.space4)
            .frame(maxWidth: .infinity, minHeight: 130)
        } else if let report {
            ScrollView {
                VStack(alignment: .leading, spacing: PlumeMetrics.space2 + 2) {
                    if report.isHeuristicFallback && !isDemoActive && !isAiEnabled {
                        aiDisabledBanner
                    }

                    summaryBanner(report)

                    if !report.anomalies.isEmpty {
                        anomaliesSection(report.anomalies)
                    } else {
                        noAnomaliesPill
                    }

                    if !report.categorySuggestions.isEmpty {
                        suggestionsSection(report.categorySuggestions)
                    }

                    if !report.translatedItems.isEmpty {
                        translatedItemsSection(report.translatedItems)
                    }
                }
                .padding(.horizontal, PlumeMetrics.space4)
                .padding(.vertical, PlumeMetrics.space3)
            }
        } else {
            emptyState(
                icon: "sparkles",
                title: s("receipt_ai.drawer.empty_title"),
                subtitle: s("receipt_ai.drawer.empty_subtitle"),
                ctaTitle: s("receipt_ai.drawer.run"),
                ctaAction: { onRunAudit(false) }
            )
        }
    }

    private var aiDisabledBanner: some View {
        HStack(spacing: PlumeMetrics.space2) {
            Image(systemName: "sparkles")
                .font(.system(size: 11, weight: .semibold))
                .foregroundStyle(palette.accentAi)
            Text(s("receipt_ai.drawer.ai_disabled_banner"))
                .font(.system(size: 11))
                .foregroundStyle(palette.inkSecondary)
                .fixedSize(horizontal: false, vertical: true)
            Spacer(minLength: PlumeMetrics.space2)
            Button(s("receipt_ai.drawer.open_ai_settings")) {
                onOpenAiSettings()
            }
            .buttonStyle(SettingsActionButtonStyle(variant: .secondary, compact: true))
            .fixedSize()
        }
        .padding(.horizontal, PlumeMetrics.space3)
        .padding(.vertical, 7)
        .background(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm).fill(palette.accentAiSoft.opacity(0.45)))
        .overlay(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm).strokeBorder(palette.accentAi.opacity(0.24), lineWidth: 0.75))
    }

    private func summaryBanner(_ report: ReceiptLedgerAiAuditReport) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            HStack(alignment: .top, spacing: PlumeMetrics.space2) {
                Image(systemName: "quote.opening")
                    .font(.system(size: 11, weight: .semibold))
                    .foregroundStyle(palette.accentAi)
                    .padding(.top, 2)
                Text(report.executiveSummary)
                    .plumeFont(PlumeTypography.caption)
                    .foregroundStyle(palette.inkPrimary)
                    .fixedSize(horizontal: false, vertical: true)
                    .textSelection(.enabled)
                Spacer(minLength: 4)
                if isLoading {
                    ProgressView().controlSize(.mini)
                }
            }
            if !report.taxReadinessNote.isEmpty {
                HStack(spacing: 5) {
                    Image(systemName: "checkmark.shield")
                        .font(.system(size: 10, weight: .semibold))
                        .foregroundStyle(palette.accentSuccess)
                    Text(report.taxReadinessNote)
                        .font(.system(size: 10.5))
                        .foregroundStyle(palette.inkSecondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
                .padding(.leading, 18)
            }
        }
        .padding(PlumeMetrics.space2 + 2)
        .background(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm).fill(palette.surfaceCardElevated))
        .overlay(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm).strokeBorder(palette.accentAi.opacity(0.24), lineWidth: 1))
    }

    private func anomaliesSection(_ anomalies: [ReceiptAiAnomaly]) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(s("receipt_ai.drawer.anomalies_title"))
                .plumeFont(PlumeTypography.sectionHeader)
                .foregroundStyle(palette.inkTertiary)

            LazyVGrid(
                columns: [
                    GridItem(.flexible(), spacing: PlumeMetrics.space2),
                    GridItem(.flexible(), spacing: PlumeMetrics.space2),
                ],
                spacing: PlumeMetrics.space2
            ) {
                ForEach(anomalies) { flag in
                    anomalyCard(flag)
                }
            }
        }
    }

    private func anomalyCard(_ flag: ReceiptAiAnomaly) -> some View {
        let tint = severityColor(flag.severity)
        let soft = severitySoftColor(flag.severity)

        return VStack(alignment: .leading, spacing: 4) {
            HStack(spacing: 5) {
                HStack(spacing: 3) {
                    Image(systemName: flag.severity.systemImage)
                        .font(.system(size: 9, weight: .semibold))
                    Text(flag.severity.localizedTitle(localeCode: localeCode))
                        .font(.system(size: 9.5, weight: .semibold))
                }
                .foregroundStyle(tint)
                .padding(.horizontal, 6)
                .padding(.vertical, 2)
                .background(Capsule().fill(soft))

                Label(flag.kind.localizedTitle(localeCode: localeCode), systemImage: flag.kind.systemImage)
                    .font(.system(size: 10, weight: .medium))
                    .foregroundStyle(palette.inkSecondary)
                    .lineLimit(1)

                Spacer(minLength: 0)
            }

            Text(flag.title)
                .font(.system(size: 11.5, weight: .semibold))
                .foregroundStyle(palette.inkPrimary)
                .lineLimit(1)

            Text(flag.detail)
                .font(.system(size: 10.5))
                .foregroundStyle(palette.inkSecondary)
                .lineLimit(2)
                .fixedSize(horizontal: false, vertical: true)

            if !flag.recommendedAction.isEmpty {
                Text(flag.recommendedAction)
                    .font(.system(size: 10, weight: .medium))
                    .foregroundStyle(tint)
                    .lineLimit(1)
            }
        }
        .padding(PlumeMetrics.space2 + 2)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm).fill(palette.surfaceCardElevated))
        .overlay(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm).strokeBorder(tint.opacity(0.28), lineWidth: 0.75))
    }

    private var noAnomaliesPill: some View {
        HStack(spacing: 6) {
            Image(systemName: "checkmark.seal.fill")
                .font(.system(size: 11))
                .foregroundStyle(palette.accentSuccess)
            Text(s("receipt_ai.drawer.no_anomalies"))
                .font(.system(size: 11))
                .foregroundStyle(palette.inkSecondary)
        }
        .padding(.horizontal, 10)
        .padding(.vertical, 6)
        .background(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm).fill(palette.accentSuccessSoft.opacity(0.45)))
    }

    private func suggestionsSection(_ suggestions: [ReceiptAiCategorySuggestion]) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack {
                Text(s("receipt_ai.drawer.suggestions_title"))
                    .plumeFont(PlumeTypography.sectionHeader)
                    .foregroundStyle(palette.inkTertiary)
                Spacer()
                if suggestions.count > 1 {
                    Button(sf("receipt_ai.drawer.apply_all", Int64(suggestions.count))) {
                        onApplyAllSuggestions()
                    }
                    .buttonStyle(SettingsActionButtonStyle(variant: .secondary, compact: true))
                }
            }

            VStack(spacing: 5) {
                ForEach(suggestions) { suggestion in
                    HStack(spacing: PlumeMetrics.space2) {
                        Text(suggestion.vendor)
                            .font(.system(size: 11.5, weight: .semibold))
                            .foregroundStyle(palette.inkPrimary)
                            .lineLimit(1)

                        HStack(spacing: 4) {
                            Text(suggestion.currentCategory.localizedTitle(localeCode: localeCode))
                                .font(.system(size: 10))
                                .foregroundStyle(palette.inkTertiary)
                            Image(systemName: "arrow.right")
                                .font(.system(size: 8.5, weight: .bold))
                                .foregroundStyle(palette.accentAi)
                            Label(
                                suggestion.suggestedCategory.localizedTitle(localeCode: localeCode),
                                systemImage: suggestion.suggestedCategory.systemImage
                            )
                            .font(.system(size: 10, weight: .semibold))
                            .foregroundStyle(palette.accentPrimary)
                        }
                        .padding(.horizontal, 7)
                        .padding(.vertical, 2.5)
                        .background(Capsule().fill(palette.accentPrimarySoft))

                        if !suggestion.reason.isEmpty {
                            Text(suggestion.reason)
                                .font(.system(size: 10.5))
                                .foregroundStyle(palette.inkSecondary)
                                .lineLimit(1)
                                .truncationMode(.tail)
                        }

                        Spacer(minLength: 4)

                        Button(s("receipt_ai.drawer.apply_one")) {
                            onApplySuggestion(suggestion)
                        }
                        .buttonStyle(SettingsActionButtonStyle(variant: .primary, compact: true))
                    }
                    .padding(.horizontal, PlumeMetrics.space2 + 2)
                    .padding(.vertical, 6)
                    .background(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm).fill(palette.surfaceCardElevated))
                    .overlay(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm).strokeBorder(palette.borderSubtle, lineWidth: 0.75))
                }
            }
        }
    }

    private func translatedItemsSection(_ items: [ReceiptAiTranslatedItem]) -> some View {
        VStack(alignment: .leading, spacing: 5) {
            Text(s("receipt_ai.drawer.items_title"))
                .plumeFont(PlumeTypography.sectionHeader)
                .foregroundStyle(palette.inkTertiary)

            VStack(spacing: 0) {
                ForEach(Array(items.enumerated()), id: \.element.id) { index, item in
                    HStack(spacing: PlumeMetrics.space2) {
                        Text(item.vendor)
                            .font(.system(size: 11, weight: .semibold))
                            .foregroundStyle(palette.inkPrimary)
                            .frame(width: 118, alignment: .leading)
                            .lineLimit(1)
                        Text(item.localizedDescription)
                            .font(.system(size: 11))
                            .foregroundStyle(palette.inkSecondary)
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .lineLimit(1)
                        Text(item.category.localizedTitle(localeCode: localeCode))
                            .font(.system(size: 10, weight: .medium))
                            .foregroundStyle(palette.inkTertiary)
                            .padding(.horizontal, 6)
                            .padding(.vertical, 2)
                            .background(Capsule().fill(palette.surfaceSubtle))
                        Text(item.formattedAmount)
                            .font(.system(size: 11, weight: .semibold))
                            .monospacedDigit()
                            .foregroundStyle(palette.inkPrimary)
                            .frame(minWidth: 74, alignment: .trailing)
                    }
                    .padding(.horizontal, PlumeMetrics.space2 + 2)
                    .padding(.vertical, 5)
                    if index < items.count - 1 {
                        Divider().overlay(palette.borderSubtle.opacity(0.6))
                    }
                }
            }
            .background(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm).fill(palette.surfaceCardElevated))
            .overlay(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm).strokeBorder(palette.borderSubtle, lineWidth: 0.75))
        }
    }

    // MARK: - Helpers

    private func emptyState(
        icon: String,
        title: String,
        subtitle: String,
        ctaTitle: String? = nil,
        ctaAction: (() -> Void)? = nil
    ) -> some View {
        HStack(spacing: PlumeMetrics.space3) {
            Image(systemName: icon)
                .font(.system(size: 20, weight: .medium))
                .foregroundStyle(palette.accentAi)
            VStack(alignment: .leading, spacing: 2) {
                Text(title)
                    .plumeFont(PlumeTypography.cardTitle)
                    .foregroundStyle(palette.inkPrimary)
                Text(subtitle)
                    .plumeFont(PlumeTypography.caption)
                    .foregroundStyle(palette.inkSecondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
            Spacer(minLength: PlumeMetrics.space2)
            if let ctaTitle, let ctaAction {
                Button(ctaTitle, action: ctaAction)
                    .buttonStyle(SettingsActionButtonStyle(variant: .primary, compact: true))
                    .fixedSize()
            }
        }
        .padding(.horizontal, PlumeMetrics.space4)
        .padding(.vertical, PlumeMetrics.space3)
    }

    private func readinessPill(score: Int) -> some View {
        let fg: Color = score >= 85 ? palette.accentSuccess : (score >= 65 ? palette.accentWarning : palette.accentDanger)
        let bg: Color = score >= 85 ? palette.accentSuccessSoft : (score >= 65 ? palette.accentWarningSoft : palette.accentDangerSoft)
        return HStack(spacing: 4) {
            Image(systemName: "checkmark.shield.fill")
                .font(.system(size: 10, weight: .semibold))
            Text(sf("receipt_ai.drawer.readiness_label", Int64(score)))
                .font(.system(size: 11, weight: .semibold))
                .monospacedDigit()
                .lineLimit(1)
        }
        .foregroundStyle(fg)
        .padding(.horizontal, 8)
        .padding(.vertical, 4)
        .background(Capsule().fill(bg))
        .fixedSize(horizontal: true, vertical: false)
    }

    private func badgePill(_ text: String, fg: Color, bg: Color) -> some View {
        Text(text)
            .font(.system(size: 9.5, weight: .semibold))
            .foregroundStyle(fg)
            .padding(.horizontal, 6)
            .padding(.vertical, 2)
            .background(Capsule().fill(bg))
            .fixedSize()
    }

    private func severityColor(_ severity: ReceiptAiAnomalySeverity) -> Color {
        switch severity {
        case .warning: palette.accentDanger
        case .attention: palette.accentWarning
        case .info: palette.accentPrimary
        }
    }

    private func severitySoftColor(_ severity: ReceiptAiAnomalySeverity) -> Color {
        switch severity {
        case .warning: palette.accentDangerSoft
        case .attention: palette.accentWarningSoft
        case .info: palette.accentPrimarySoft
        }
    }
}
