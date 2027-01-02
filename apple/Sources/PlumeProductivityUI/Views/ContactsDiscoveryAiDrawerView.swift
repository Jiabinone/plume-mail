import PlumeAppCore
import PlumeModels
import PlumeProductivityKit
import SwiftUI

/// Compact Plume Atelier collapsible drawer inside ContactsDiscoverySectionView
/// presenting AI bilingual candidate qualification, domain signals, and quick batch actions.
struct ContactsDiscoveryAiDrawerView: View {
    let mode: ContactsSheetMode
    let report: ContactsDiscoveryAiReport?
    let isLoading: Bool
    let errorMessage: String?
    let isAiEnabled: Bool
    let isDemoActive: Bool
    let localeCode: String

    let onRefresh: () -> Void
    let onCollapse: () -> Void
    let onSaveAllRecommended: () -> Void
    let onPromoteVipsOnly: () -> Void
    let onOpenStudio: (DiscoveryAiStudioTab, String?, String?) -> Void

    @Environment(\.plumePalette) private var palette

    private func s(_ key: String) -> String {
        ContactsDiscoveryAiL10n.string(key, localeCode: localeCode)
    }

    var body: some View {
        VStack(alignment: .leading, spacing: PlumeMetrics.space2 + 2) {
            headerRow

            if !isAiEnabled && !isDemoActive {
                infoBanner(s("disc_ai.drawer.ai_disabled"))
            }

            if let errorMessage, !errorMessage.isEmpty {
                warningBanner(errorMessage)
            }

            if isLoading {
                HStack(spacing: 8) {
                    ProgressView().controlSize(.small)
                    Text(s("disc_ai.drawer.loading"))
                        .plumeFont(PlumeTypography.caption)
                        .foregroundStyle(palette.inkSecondary)
                }
                .padding(.vertical, 6)
            } else if let report {
                reportContent(report)
            } else {
                Text(s("disc_ai.drawer.empty"))
                    .plumeFont(PlumeTypography.caption)
                    .foregroundStyle(palette.inkSecondary)
            }
        }
        .padding(.horizontal, PlumeMetrics.space4)
        .padding(.vertical, PlumeMetrics.space3)
        .background(palette.accentAiSoft.opacity(palette.isDark ? 0.22 : 0.32))
    }

    // MARK: - Subviews

    private var headerRow: some View {
        HStack(spacing: 8) {
            Image(systemName: "sparkles")
                .font(.system(size: 12, weight: .semibold))
                .foregroundStyle(palette.accentAi)

            VStack(alignment: .leading, spacing: 1) {
                HStack(spacing: 6) {
                    Text(s("disc_ai.drawer.title"))
                        .plumeFont(PlumeTypography.callout)
                        .fontWeight(.semibold)
                        .foregroundStyle(palette.inkPrimary)

                    if let report {
                        sourceBadge(for: report)
                    }
                }
                Text(s("disc_ai.drawer.subtitle"))
                    .plumeFont(PlumeTypography.timestamp)
                    .foregroundStyle(palette.inkSecondary)
                    .lineLimit(1)
            }

            Spacer(minLength: 4)

            PlumeIconButton(
                systemImage: "arrow.clockwise",
                isDisabled: isLoading,
                size: 24,
                iconSize: 11,
                helpText: s("disc_ai.drawer.refresh"),
                accessibilityLabelText: s("disc_ai.drawer.refresh"),
                action: onRefresh
            )

            PlumeIconButton(
                systemImage: "chevron.up",
                size: 24,
                iconSize: 10.5,
                helpText: s("disc_ai.drawer.collapse"),
                accessibilityLabelText: s("disc_ai.drawer.collapse"),
                action: onCollapse
            )
        }
    }

    private func reportContent(_ report: ContactsDiscoveryAiReport) -> some View {
        VStack(alignment: .leading, spacing: PlumeMetrics.space2) {
            statsStrip(report)

            if !report.executiveSummary.isEmpty {
                Text(report.executiveSummary)
                    .plumeFont(PlumeTypography.caption)
                    .foregroundStyle(palette.inkPrimary)
                    .fixedSize(horizontal: false, vertical: true)
            }

            if mode == .domains && !report.domainBriefs.isEmpty {
                domainHighlights(report.domainBriefs)
            } else {
                candidateHighlights(report.verdicts)
            }

            actionsRow(report)
        }
    }

    private func statsStrip(_ report: ContactsDiscoveryAiReport) -> some View {
        PlumeFlowLayout(horizontalSpacing: 6, verticalSpacing: 4) {
            statChip(
                ContactsDiscoveryAiL10n.format("disc_ai.drawer.stat.vip", localeCode: localeCode, Int64(report.vipRecommendedVerdicts.count)),
                icon: "crown.fill",
                fg: palette.accentStar,
                bg: palette.accentStarSoft
            )
            statChip(
                ContactsDiscoveryAiL10n.format("disc_ai.drawer.stat.save", localeCode: localeCode, Int64(report.saveRecommendedVerdicts.count)),
                icon: "person.crop.circle.badge.plus",
                fg: palette.accentPrimary,
                bg: palette.accentPrimarySoft
            )
            statChip(
                ContactsDiscoveryAiL10n.format("disc_ai.drawer.stat.noise", localeCode: localeCode, Int64(report.noiseVerdicts.count)),
                icon: "tray.and.arrow.down",
                fg: palette.inkSecondary,
                bg: palette.surfaceSubtle
            )
            statChip(
                ContactsDiscoveryAiL10n.format("disc_ai.drawer.stat.domains", localeCode: localeCode, Int64(report.domainBriefs.count)),
                icon: "building.2",
                fg: palette.accentAi,
                bg: palette.accentAiSoft
            )
            let dropped = report.factCheck.droppedHallucinatedEmails.count + report.factCheck.droppedHallucinatedDomains.count
            statChip(
                dropped == 0
                    ? ContactsDiscoveryAiL10n.format("disc_ai.drawer.fact_guard.clean", localeCode: localeCode, Int64(report.factCheck.validEmailCount + report.factCheck.validDomainCount))
                    : ContactsDiscoveryAiL10n.format("disc_ai.drawer.fact_guard.filtered", localeCode: localeCode, Int64(dropped)),
                icon: dropped == 0 ? "checkmark.shield.fill" : "exclamationmark.shield.fill",
                fg: dropped == 0 ? palette.accentSuccess : palette.accentWarning,
                bg: dropped == 0 ? palette.accentSuccessSoft : palette.accentWarningSoft
            )
        }
    }

    private func candidateHighlights(_ verdicts: [DiscoveryAiCandidateVerdict]) -> some View {
        let topItems = Array(verdicts.filter { $0.tier.isRecommendedForSave }.prefix(3))
        return Group {
            if !topItems.isEmpty {
                VStack(alignment: .leading, spacing: 4) {
                    Text(s("disc_ai.drawer.highlights_title"))
                        .plumeFont(PlumeTypography.timestamp)
                        .fontWeight(.semibold)
                        .foregroundStyle(palette.inkSecondary)

                    ForEach(topItems) { item in
                        HStack(spacing: 8) {
                            Image(systemName: item.tier.systemImage)
                                .font(.system(size: 10.5, weight: .semibold))
                                .foregroundStyle(item.tier == .promoteVip ? palette.accentStar : palette.accentPrimary)
                            Text(item.effectiveTitle)
                                .plumeFont(PlumeTypography.caption)
                                .fontWeight(.medium)
                                .foregroundStyle(palette.inkPrimary)
                                .lineLimit(1)
                            pill(item.inferredLanguage.nativeName, fg: palette.accentAi, bg: palette.accentAiSoft)
                            Text(item.roleHint)
                                .plumeFont(PlumeTypography.timestamp)
                                .foregroundStyle(palette.inkSecondary)
                                .lineLimit(1)
                            Spacer(minLength: 4)
                            Button {
                                onOpenStudio(.warmIntro, item.email, item.domain)
                            } label: {
                                Label(s("disc_ai.drawer.action.draft_intro"), systemImage: "globe")
                            }
                            .buttonStyle(SettingsActionButtonStyle(variant: .secondary, compact: true))
                        }
                        .padding(.horizontal, 8)
                        .padding(.vertical, 5)
                        .background(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm).fill(palette.surfaceCard))
                        .overlay(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm).strokeBorder(palette.borderSubtle, lineWidth: 1))
                    }
                }
            }
        }
    }

    private func domainHighlights(_ briefs: [DiscoveryAiDomainBrief]) -> some View {
        let topBriefs = Array(briefs.prefix(2))
        return VStack(alignment: .leading, spacing: 4) {
            Text(s("disc_ai.drawer.domains_title"))
                .plumeFont(PlumeTypography.timestamp)
                .fontWeight(.semibold)
                .foregroundStyle(palette.inkSecondary)

            ForEach(topBriefs) { brief in
                HStack(spacing: 8) {
                    Image(systemName: "building.2.fill")
                        .font(.system(size: 10.5, weight: .semibold))
                        .foregroundStyle(palette.accentPrimary)
                    Text(brief.orgLabel)
                        .plumeFont(PlumeTypography.caption)
                        .fontWeight(.medium)
                        .foregroundStyle(palette.inkPrimary)
                    pill("@\(brief.domain)", fg: palette.inkSecondary, bg: palette.surfaceSubtle)
                    pill(brief.inferredLanguage.nativeName, fg: palette.accentAi, bg: palette.accentAiSoft)
                    Text(brief.etiquetteHint)
                        .plumeFont(PlumeTypography.timestamp)
                        .foregroundStyle(palette.inkSecondary)
                        .lineLimit(1)
                    Spacer(minLength: 4)
                    Button {
                        onOpenStudio(.warmIntro, nil, brief.domain)
                    } label: {
                        Label(s("disc_ai.drawer.action.draft_intro"), systemImage: "globe")
                    }
                    .buttonStyle(SettingsActionButtonStyle(variant: .secondary, compact: true))
                }
                .padding(.horizontal, 8)
                .padding(.vertical, 5)
                .background(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm).fill(palette.surfaceCard))
                .overlay(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm).strokeBorder(palette.borderSubtle, lineWidth: 1))
            }
        }
    }

    private func actionsRow(_ report: ContactsDiscoveryAiReport) -> some View {
        HStack(spacing: 8) {
            if !report.recommendedSaveVerdicts.isEmpty {
                Button {
                    onSaveAllRecommended()
                } label: {
                    Label(s("disc_ai.drawer.action.save_all"), systemImage: "person.crop.circle.badge.checkmark")
                }
                .buttonStyle(SettingsActionButtonStyle(variant: .primary, compact: true))
            }

            if !report.vipRecommendedVerdicts.isEmpty {
                Button {
                    onPromoteVipsOnly()
                } label: {
                    Label(s("disc_ai.drawer.action.promote_vips"), systemImage: "crown.fill")
                }
                .buttonStyle(SettingsActionButtonStyle(variant: .secondary, compact: true))
            }

            Spacer()

            Button {
                onOpenStudio(mode == .domains ? .domains : .candidates, nil, nil)
            } label: {
                Label(s("disc_ai.drawer.action.open_studio"), systemImage: "sparkles.rectangle.stack")
            }
            .buttonStyle(SettingsActionButtonStyle(variant: .secondary, compact: true))
        }
        .padding(.top, 2)
    }

    private func sourceBadge(for report: ContactsDiscoveryAiReport) -> some View {
        let (title, fg, bg): (String, Color, Color) = if report.isDemo {
            (s("disc_ai.drawer.badge.demo"), palette.accentWarning, palette.accentWarningSoft)
        } else if report.fromCache {
            (s("disc_ai.drawer.badge.cached"), palette.accentPrimary, palette.accentPrimarySoft)
        } else if report.isHeuristic {
            (s("disc_ai.drawer.badge.heuristic"), palette.inkSecondary, palette.surfaceSubtle)
        } else {
            (s("disc_ai.drawer.badge.live"), palette.accentSuccess, palette.accentSuccessSoft)
        }
        return pill(title, fg: fg, bg: bg)
    }

    private func statChip(_ text: String, icon: String, fg: Color, bg: Color) -> some View {
        HStack(spacing: 4) {
            Image(systemName: icon).font(.system(size: 9, weight: .semibold))
            Text(text).plumeFont(PlumeTypography.timestamp).fontWeight(.semibold)
        }
        .foregroundStyle(fg)
        .padding(.horizontal, 7)
        .padding(.vertical, 3)
        .background(Capsule().fill(bg))
    }

    private func pill(_ text: String, fg: Color, bg: Color) -> some View {
        Text(text)
            .plumeFont(PlumeTypography.timestamp)
            .fontWeight(.semibold)
            .foregroundStyle(fg)
            .padding(.horizontal, 6)
            .padding(.vertical, 2)
            .background(Capsule().fill(bg))
            .lineLimit(1)
            .fixedSize(horizontal: true, vertical: false)
    }

    private func infoBanner(_ message: String) -> some View {
        HStack(spacing: 6) {
            Image(systemName: "info.circle.fill").font(.system(size: 11)).foregroundStyle(palette.accentAi)
            Text(message).plumeFont(PlumeTypography.timestamp).foregroundStyle(palette.inkSecondary)
            Spacer()
        }
        .padding(.horizontal, 8)
        .padding(.vertical, 4)
        .background(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm).fill(palette.surfaceCard))
    }

    private func warningBanner(_ message: String) -> some View {
        HStack(spacing: 6) {
            Image(systemName: "exclamationmark.triangle.fill").font(.system(size: 11)).foregroundStyle(palette.accentWarning)
            Text(message).plumeFont(PlumeTypography.timestamp).foregroundStyle(palette.accentWarning).lineLimit(2)
            Spacer()
        }
        .padding(.horizontal, 8)
        .padding(.vertical, 4)
        .background(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm).fill(palette.accentWarningSoft))
    }
}
