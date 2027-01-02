import PlumeAppCore
import PlumeModels
import PlumeProductivityKit
import SwiftUI

/// Plume Atelier 320pt trailing drawer inside Contacts Directory presenting
/// Network & VIP prioritization and Cross-Language & Cultural Etiquette Radar.
struct ContactsAiStrategistDrawerView: View {
    @Binding var activeTab: ContactsAiDrawerTab
    @Binding var outputLanguage: TranslationTargetLanguage
    let report: ContactsAiNetworkReport?
    let vipEmailSet: Set<String>
    let totalContactsCount: Int
    let vipCount: Int
    let orgClusterCount: Int
    let isLoading: Bool
    let errorMessage: String?
    let isAiEnabled: Bool
    let isDemoActive: Bool
    let localeCode: String

    let onRefresh: () -> Void
    let onPromoteVip: (ContactsAiVipRecommendation) -> Void
    let onFilterDomain: (String) -> Void
    let onOutreachForDomain: (String, String?) -> Void
    let onOutreachForContact: (ContactsAiLanguageProfile) -> Void
    let onOpenGeneralOutreach: () -> Void
    let onCopyBrief: () -> Void
    let onOpenAiSettings: () -> Void
    let onCollapse: () -> Void

    @Environment(\.plumePalette) private var palette
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private func s(_ key: String) -> String {
        ContactsAiStrategistL10n.string(key, localeCode: localeCode)
    }

    private func sf(_ key: String, _ args: CVarArg...) -> String {
        String(
            format: ContactsAiStrategistL10n.string(key, localeCode: localeCode),
            locale: Locale(identifier: localeCode),
            arguments: args
        )
    }

    var body: some View {
        VStack(spacing: 0) {
            drawerHeader
            Divider().overlay(palette.borderSubtle)
            tabSelector
            Divider().overlay(palette.borderSubtle)
            healthMetricsStrip
            Divider().overlay(palette.borderSubtle)

            if !isAiEnabled && !isDemoActive {
                disabledAiBanner
                Divider().overlay(palette.borderSubtle)
            }

            if let errorMessage, !errorMessage.isEmpty {
                errorBanner(errorMessage)
                Divider().overlay(palette.borderSubtle)
            }

            drawerBody
                .frame(maxWidth: .infinity, maxHeight: .infinity)

            Divider().overlay(palette.borderSubtle)
            stickyFooter
        }
        .frame(width: 320)
        .background(palette.canvasList.opacity(0.65))
    }

    // MARK: - Header & Controls

    private var drawerHeader: some View {
        HStack(spacing: 8) {
            Image(systemName: "sparkles")
                .font(.system(size: 12, weight: .semibold))
                .foregroundStyle(palette.accentAi)

            VStack(alignment: .leading, spacing: 1.5) {
                HStack(spacing: 5) {
                    Text(s("contacts_ai.drawer.title"))
                        .plumeFont(PlumeTypography.callout)
                        .fontWeight(.semibold)
                        .foregroundStyle(palette.inkPrimary)
                        .lineLimit(1)

                    if let report {
                        statusBadge(for: report)
                    }
                }
                Text(s("contacts_ai.drawer.subtitle"))
                    .plumeFont(PlumeTypography.timestamp)
                    .foregroundStyle(palette.inkTertiary)
                    .lineLimit(1)
            }

            Spacer(minLength: 4)

            languageMenu

            PlumeIconButton(
                systemImage: "arrow.clockwise",
                isDisabled: isLoading,
                size: 24,
                iconSize: 11,
                helpText: s("contacts_ai.drawer.refresh"),
                accessibilityLabelText: s("contacts_ai.drawer.refresh"),
                action: onRefresh
            )

            PlumeIconButton(
                systemImage: "xmark",
                size: 24,
                iconSize: 10.5,
                helpText: s("contacts_ai.drawer.close"),
                accessibilityLabelText: s("contacts_ai.drawer.close"),
                action: onCollapse
            )
        }
        .padding(.horizontal, PlumeMetrics.space3)
        .padding(.vertical, 10)
        .background(palette.surfaceCard)
    }

    private var languageMenu: some View {
        Menu {
            ForEach(TranslationTargetLanguage.allCases) { lang in
                Button {
                    outputLanguage = lang
                } label: {
                    if outputLanguage == lang {
                        Label(lang.nativeName, systemImage: "checkmark")
                    } else {
                        Text(lang.nativeName)
                    }
                }
            }
        } label: {
            HStack(spacing: 3) {
                Image(systemName: "globe")
                    .font(.system(size: 10, weight: .semibold))
                Text(outputLanguage.rawValue.uppercased())
                    .font(.system(size: 9.5, weight: .bold, design: .monospaced))
            }
            .foregroundStyle(palette.inkSecondary)
            .padding(.horizontal, 6)
            .padding(.vertical, 3.5)
            .background(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm).fill(palette.surfaceSubtle))
            .overlay(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm).strokeBorder(palette.borderSubtle, lineWidth: 1))
        }
        .menuStyle(.borderlessButton)
        .menuIndicator(.hidden)
        .fixedSize()
        .help(s("contacts_ai.drawer.lang_label"))
    }

    private var tabSelector: some View {
        HStack(spacing: 4) {
            ForEach(ContactsAiDrawerTab.allCases) { tab in
                let active = activeTab == tab
                Button {
                    PlumeMotion.perform(PlumeMotion.snappy, reduceMotion: reduceMotion) {
                        activeTab = tab
                    }
                } label: {
                    HStack(spacing: 5) {
                        Image(systemName: tab.systemImage)
                            .font(.system(size: 10.5, weight: active ? .semibold : .medium))
                        Text(tab.localizedTitle(localeCode: localeCode))
                            .plumeFont(PlumeTypography.caption)
                            .fontWeight(active ? .semibold : .medium)
                            .lineLimit(1)
                    }
                    .foregroundStyle(active ? palette.accentAi : palette.inkSecondary)
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 5)
                    .background(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm).fill(active ? palette.accentAiSoft : Color.clear))
                    .overlay(
                        PlumeMetrics.roundedShape(PlumeMetrics.radiusSm)
                            .strokeBorder(active ? palette.accentAi.opacity(0.32) : Color.clear, lineWidth: 1)
                    )
                }
                .buttonStyle(.plain)
            }
        }
        .padding(.horizontal, PlumeMetrics.space3)
        .padding(.vertical, 6)
        .background(palette.surfaceSubtle.opacity(0.55))
    }

    private var healthMetricsStrip: some View {
        let ratio = totalContactsCount > 0 ? Int((Double(vipCount) / Double(totalContactsCount) * 100.0).rounded()) : 0
        return HStack(spacing: 6) {
            metricTile(label: s("contacts_ai.health.contacts"), value: "\(totalContactsCount)", tint: palette.inkPrimary)
            metricTile(label: s("contacts_ai.health.vips"), value: "\(vipCount)", tint: palette.accentStar)
            metricTile(label: s("contacts_ai.health.coverage"), value: "\(ratio)%", tint: palette.accentPrimary)
            metricTile(label: s("contacts_ai.health.clusters"), value: "\(orgClusterCount)", tint: palette.accentAi)
        }
        .padding(.horizontal, PlumeMetrics.space3)
        .padding(.vertical, 7)
        .background(palette.surfaceCard.opacity(0.55))
    }

    private func metricTile(label: String, value: String, tint: Color) -> some View {
        VStack(spacing: 1) {
            Text(value)
                .font(.system(size: 12, weight: .bold, design: .rounded).monospacedDigit())
                .foregroundStyle(tint)
            Text(label)
                .font(.system(size: 9.5, weight: .medium))
                .foregroundStyle(palette.inkTertiary)
                .lineLimit(1)
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 4)
        .background(PlumeMetrics.roundedShape(PlumeMetrics.radiusXs).fill(palette.surfaceSubtle))
    }

    private var disabledAiBanner: some View {
        HStack(spacing: 6) {
            Image(systemName: "info.circle.fill")
                .font(.system(size: 11))
                .foregroundStyle(palette.accentAi)
            Text(s("contacts_ai.drawer.disabled_banner"))
                .font(.system(size: 10.5))
                .foregroundStyle(palette.inkSecondary)
                .fixedSize(horizontal: false, vertical: true)
            Spacer(minLength: 4)
            Button(s("contacts_ai.drawer.open_settings"), action: onOpenAiSettings)
                .buttonStyle(SettingsActionButtonStyle(variant: .secondary, compact: true))
                .fixedSize()
        }
        .padding(.horizontal, PlumeMetrics.space3)
        .padding(.vertical, 6)
        .background(palette.accentAiSoft.opacity(0.5))
    }

    private func errorBanner(_ message: String) -> some View {
        HStack(spacing: 6) {
            Image(systemName: "exclamationmark.triangle.fill")
                .font(.system(size: 11))
                .foregroundStyle(palette.accentDanger)
            Text(message)
                .font(.system(size: 11))
                .foregroundStyle(palette.accentDanger)
                .lineLimit(2)
            Spacer(minLength: 4)
            Button(s("contacts_ai.drawer.retry"), action: onRefresh)
                .buttonStyle(SettingsActionButtonStyle(variant: .secondary, compact: true))
        }
        .padding(.horizontal, PlumeMetrics.space3)
        .padding(.vertical, 6)
        .background(palette.accentDangerSoft)
    }

    // MARK: - Body

    @ViewBuilder
    private var drawerBody: some View {
        if isLoading && report == nil {
            VStack(spacing: 8) {
                ProgressView().controlSize(.small)
                Text(s("contacts_ai.drawer.loading"))
                    .plumeFont(PlumeTypography.caption)
                    .foregroundStyle(palette.inkSecondary)
                    .multilineTextAlignment(.center)
                    .padding(.horizontal, 16)
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        } else if let report {
            ScrollView {
                VStack(alignment: .leading, spacing: 12) {
                    switch activeTab {
                    case .network:
                        executiveSummaryCard(report.executiveSummary)
                        vipSection(report.vipRecommendations)
                        clustersSection(report.orgClusters)
                    case .language:
                        languageSection(report.languageProfiles)
                    }
                }
                .padding(PlumeMetrics.space3)
            }
        } else {
            VStack(spacing: 10) {
                Image(systemName: "sparkles")
                    .font(.system(size: 22))
                    .foregroundStyle(palette.accentAi)
                Text(s("contacts_ai.drawer.empty"))
                    .plumeFont(PlumeTypography.caption)
                    .foregroundStyle(palette.inkSecondary)
                    .multilineTextAlignment(.center)
                    .padding(.horizontal, 16)
                Button(s("contacts_ai.drawer.run"), action: onRefresh)
                    .buttonStyle(SettingsActionButtonStyle(variant: .primary, compact: true))
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
    }

    private func executiveSummaryCard(_ summary: String) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(s("contacts_ai.drawer.summary_title"))
                .plumeFont(PlumeTypography.sectionHeader)
                .foregroundStyle(palette.inkSecondary)
            Text(summary)
                .plumeFont(PlumeTypography.caption)
                .foregroundStyle(palette.inkPrimary)
                .fixedSize(horizontal: false, vertical: true)
        }
        .padding(10)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm).fill(palette.surfaceCard))
        .overlay(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm).strokeBorder(palette.borderSubtle, lineWidth: 1))
    }

    private func vipSection(_ recommendations: [ContactsAiVipRecommendation]) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(s("contacts_ai.drawer.vip_title"))
                .plumeFont(PlumeTypography.sectionHeader)
                .foregroundStyle(palette.inkSecondary)

            if recommendations.isEmpty {
                Text(s("contacts_ai.drawer.vip_empty"))
                    .plumeFont(PlumeTypography.caption)
                    .foregroundStyle(palette.inkTertiary)
                    .padding(10)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .background(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm).fill(palette.surfaceCard))
            } else {
                ForEach(recommendations) { rec in
                    vipCard(rec)
                }
            }
        }
    }

    private func vipCard(_ rec: ContactsAiVipRecommendation) -> some View {
        let alreadyVip = vipEmailSet.contains(rec.email)
        return VStack(alignment: .leading, spacing: 6) {
            HStack(spacing: 7) {
                PlumeAvatarBadge(name: rec.effectiveTitle, size: 24, shape: .circle)
                VStack(alignment: .leading, spacing: 1) {
                    Text(rec.effectiveTitle)
                        .plumeFont(PlumeTypography.caption)
                        .fontWeight(.semibold)
                        .foregroundStyle(palette.inkPrimary)
                        .lineLimit(1)
                    Text(rec.email)
                        .font(.system(size: 10))
                        .foregroundStyle(palette.inkTertiary)
                        .lineLimit(1)
                        .truncationMode(.middle)
                }
                Spacer(minLength: 4)
                pill(sf("contacts_ai.drawer.vip_confidence", Int64(rec.confidence)), fg: palette.accentAi, bg: palette.accentAiSoft)
            }

            if !rec.rationale.isEmpty {
                Text(rec.rationale)
                    .font(.system(size: 11))
                    .foregroundStyle(palette.inkSecondary)
                    .fixedSize(horizontal: false, vertical: true)
            }

            HStack(spacing: 6) {
                if !rec.suggestedTag.isEmpty {
                    pill(rec.suggestedTag, fg: palette.inkSecondary, bg: palette.surfaceSubtle)
                }
                Spacer(minLength: 4)
                if alreadyVip {
                    HStack(spacing: 3) {
                        Image(systemName: "crown.fill").font(.system(size: 9))
                        Text(s("contacts_ai.drawer.vip_promoted")).font(.system(size: 10.5, weight: .semibold))
                    }
                    .foregroundStyle(palette.accentSuccess)
                    .padding(.horizontal, 8)
                    .padding(.vertical, 3.5)
                    .background(Capsule().fill(palette.accentSuccessSoft))
                } else {
                    Button {
                        onPromoteVip(rec)
                    } label: {
                        Label(s("contacts_ai.drawer.vip_promote"), systemImage: "crown")
                            .font(.system(size: 10.5, weight: .semibold))
                            .lineLimit(1)
                    }
                    .buttonStyle(SettingsActionButtonStyle(variant: .primary, compact: true))
                    .fixedSize()
                }
            }
        }
        .padding(9)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm).fill(palette.surfaceCard))
        .overlay(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm).strokeBorder(palette.borderSubtle, lineWidth: 1))
    }

    private func clustersSection(_ clusters: [ContactsAiOrgClusterInsight]) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(s("contacts_ai.drawer.clusters_title"))
                .plumeFont(PlumeTypography.sectionHeader)
                .foregroundStyle(palette.inkSecondary)

            if clusters.isEmpty {
                Text(s("contacts_ai.drawer.clusters_empty"))
                    .plumeFont(PlumeTypography.caption)
                    .foregroundStyle(palette.inkTertiary)
                    .padding(10)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .background(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm).fill(palette.surfaceCard))
            } else {
                ForEach(clusters) { cluster in
                    clusterCard(cluster)
                }
            }
        }
    }

    private func clusterCard(_ cluster: ContactsAiOrgClusterInsight) -> some View {
        VStack(alignment: .leading, spacing: 5) {
            HStack(spacing: 6) {
                Text(cluster.organizationLabel)
                    .plumeFont(PlumeTypography.caption)
                    .fontWeight(.semibold)
                    .foregroundStyle(palette.inkPrimary)
                    .lineLimit(1)
                Text("@\(cluster.domain)")
                    .font(.system(size: 10, design: .monospaced))
                    .foregroundStyle(palette.accentPrimary)
                    .lineLimit(1)
                Spacer(minLength: 4)
                pill(sf("contacts_ai.drawer.cluster_members", Int64(cluster.memberCount)), fg: palette.inkSecondary, bg: palette.surfaceSubtle)
            }

            if !cluster.roleSummary.isEmpty {
                Text(cluster.roleSummary)
                    .font(.system(size: 11))
                    .foregroundStyle(palette.inkSecondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
            if !cluster.recommendedAction.isEmpty {
                Text(cluster.recommendedAction)
                    .font(.system(size: 10.5))
                    .foregroundStyle(palette.inkTertiary)
                    .fixedSize(horizontal: false, vertical: true)
            }

            HStack(spacing: 6) {
                Spacer(minLength: 4)
                PlumeSubtlePillButton(
                    title: s("contacts_ai.drawer.cluster_filter"),
                    systemImage: "line.3.horizontal.decrease.circle",
                    horizontalPadding: 7
                ) {
                    onFilterDomain(cluster.domain)
                }
                .fixedSize()

                PlumeSubtlePillButton(
                    title: s("contacts_ai.drawer.cluster_outreach"),
                    systemImage: "globe",
                    prominentTint: palette.accentAi,
                    horizontalPadding: 8
                ) {
                    onOutreachForDomain(cluster.domain, cluster.organizationLabel)
                }
                .fixedSize()
            }
        }
        .padding(9)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm).fill(palette.surfaceCard))
        .overlay(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm).strokeBorder(palette.borderSubtle, lineWidth: 1))
    }

    private func languageSection(_ profiles: [ContactsAiLanguageProfile]) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(s("contacts_ai.drawer.language_title"))
                .plumeFont(PlumeTypography.sectionHeader)
                .foregroundStyle(palette.inkSecondary)

            if profiles.isEmpty {
                Text(s("contacts_ai.drawer.language_empty"))
                    .plumeFont(PlumeTypography.caption)
                    .foregroundStyle(palette.inkTertiary)
                    .padding(10)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .background(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm).fill(palette.surfaceCard))
            } else {
                ForEach(profiles) { profile in
                    languageProfileCard(profile)
                }
            }
        }
    }

    private func languageProfileCard(_ profile: ContactsAiLanguageProfile) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack(spacing: 6) {
                Text(profile.effectiveTitle)
                    .plumeFont(PlumeTypography.caption)
                    .fontWeight(.semibold)
                    .foregroundStyle(palette.inkPrimary)
                    .lineLimit(1)
                Spacer(minLength: 4)
                pill(profile.targetLanguage.nativeName, fg: palette.accentPrimary, bg: palette.accentPrimarySoft)
                pill(profile.formality.localizedTitle(localeCode: localeCode), fg: palette.accentAi, bg: palette.accentAiSoft)
            }

            if !profile.etiquetteNote.isEmpty {
                Text(profile.etiquetteNote)
                    .font(.system(size: 11))
                    .foregroundStyle(palette.inkSecondary)
                    .fixedSize(horizontal: false, vertical: true)
            }

            if !profile.greetingExample.isEmpty {
                VStack(alignment: .leading, spacing: 2) {
                    Text(s("contacts_ai.drawer.greeting_label"))
                        .font(.system(size: 9.5, weight: .semibold))
                        .foregroundStyle(palette.inkTertiary)
                    Text(profile.greetingExample)
                        .font(.system(size: 11))
                        .foregroundStyle(palette.inkPrimary)
                        .fixedSize(horizontal: false, vertical: true)
                        .textSelection(.enabled)
                }
                .padding(7)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(PlumeMetrics.roundedShape(PlumeMetrics.radiusXs).fill(palette.surfaceSubtle))
            }

            HStack {
                Spacer()
                PlumeSubtlePillButton(
                    title: s("contacts_ai.drawer.draft_outreach"),
                    systemImage: "square.and.pencil",
                    prominentTint: palette.accentAi,
                    horizontalPadding: 9
                ) {
                    onOutreachForContact(profile)
                }
                .fixedSize()
            }
        }
        .padding(9)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm).fill(palette.surfaceCard))
        .overlay(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm).strokeBorder(palette.borderSubtle, lineWidth: 1))
    }

    private var stickyFooter: some View {
        HStack(spacing: 8) {
            Button(action: onCopyBrief) {
                Label(s("contacts_ai.drawer.footer_copy"), systemImage: "doc.on.doc")
                    .lineLimit(1)
                    .fixedSize(horizontal: true, vertical: false)
            }
            .buttonStyle(SettingsActionButtonStyle(variant: .secondary, compact: true))
            .disabled(report == nil)

            Spacer(minLength: 4)

            Button(action: onOpenGeneralOutreach) {
                Label(s("contacts_ai.drawer.footer_outreach"), systemImage: "globe")
                    .lineLimit(1)
                    .fixedSize(horizontal: true, vertical: false)
            }
            .buttonStyle(SettingsActionButtonStyle(variant: .primary, compact: true))
        }
        .padding(.horizontal, PlumeMetrics.space3)
        .padding(.vertical, 9)
        .background(palette.surfaceCard)
    }

    private func statusBadge(for report: ContactsAiNetworkReport) -> some View {
        let key: String
        let fg: Color
        let bg: Color
        if report.isDemo {
            key = "contacts_ai.drawer.badge.demo"
            fg = palette.accentWarning
            bg = palette.accentWarningSoft
        } else if report.fromCache {
            key = "contacts_ai.drawer.badge.cached"
            fg = palette.accentPrimary
            bg = palette.accentPrimarySoft
        } else if report.isHeuristic {
            key = "contacts_ai.drawer.badge.heuristic"
            fg = palette.inkSecondary
            bg = palette.surfaceSubtle
        } else {
            key = "contacts_ai.drawer.badge.live"
            fg = palette.accentSuccess
            bg = palette.accentSuccessSoft
        }
        return pill(s(key), fg: fg, bg: bg)
    }

    private func pill(_ text: String, fg: Color, bg: Color) -> some View {
        Text(text)
            .font(.system(size: 9.5, weight: .semibold))
            .foregroundStyle(fg)
            .padding(.horizontal, 6.5)
            .padding(.vertical, 2)
            .background(Capsule().fill(bg))
            .lineLimit(1)
            .fixedSize(horizontal: true, vertical: false)
    }
}
