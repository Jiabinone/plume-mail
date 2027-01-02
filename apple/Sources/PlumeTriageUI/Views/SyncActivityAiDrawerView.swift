import PlumeAppCore
import PlumeModels
import PlumeTriageKit
import SwiftUI

package struct SyncActivityAiDrawerView: View {
    package let localeCode: String
    package let isDemoActive: Bool
    package let isAiEnabled: Bool
    package let hasEntries: Bool
    package let report: SyncActivityAiReport?
    package let isLoading: Bool
    package let errorMessage: String?
    @Binding package var targetLanguage: SyncActivityAiLanguage
    @Binding package var showBilingualSecondary: Bool
    package let copiedMarkdown: Bool
    package let onRefresh: () -> Void
    package let onOpenStudio: () -> Void
    package let onCollapse: () -> Void
    package let onRetrySafeAccounts: ([String]) -> Void
    package let onCopyMarkdown: () -> Void
    package let onLoadDemo: (() -> Void)?

    @Environment(\.plumePalette) private var palette

    package init(
        localeCode: String,
        isDemoActive: Bool,
        isAiEnabled: Bool,
        hasEntries: Bool,
        report: SyncActivityAiReport?,
        isLoading: Bool,
        errorMessage: String?,
        targetLanguage: Binding<SyncActivityAiLanguage>,
        showBilingualSecondary: Binding<Bool>,
        copiedMarkdown: Bool,
        onRefresh: @escaping () -> Void,
        onOpenStudio: @escaping () -> Void,
        onCollapse: @escaping () -> Void,
        onRetrySafeAccounts: @escaping ([String]) -> Void,
        onCopyMarkdown: @escaping () -> Void,
        onLoadDemo: (() -> Void)? = nil
    ) {
        self.localeCode = localeCode
        self.isDemoActive = isDemoActive
        self.isAiEnabled = isAiEnabled
        self.hasEntries = hasEntries
        self.report = report
        self.isLoading = isLoading
        self.errorMessage = errorMessage
        self._targetLanguage = targetLanguage
        self._showBilingualSecondary = showBilingualSecondary
        self.copiedMarkdown = copiedMarkdown
        self.onRefresh = onRefresh
        self.onOpenStudio = onOpenStudio
        self.onCollapse = onCollapse
        self.onRetrySafeAccounts = onRetrySafeAccounts
        self.onCopyMarkdown = onCopyMarkdown
        self.onLoadDemo = onLoadDemo
    }

    private func t(_ key: String) -> String {
        SyncActivityAiL10n.string(key, localeCode: localeCode)
    }

    private func tf(_ key: String, _ args: CVarArg...) -> String {
        let template = t(key)
        return String(format: template, locale: Locale(identifier: localeCode), arguments: args)
    }

    package var body: some View {
        let shape = PlumeMetrics.roundedShape(PlumeMetrics.radiusMd)
        VStack(alignment: .leading, spacing: PlumeMetrics.space2 + 2) {
            drawerHeader

            if let errorMessage, !errorMessage.isEmpty {
                infoBanner(
                    text: errorMessage,
                    icon: "exclamationmark.triangle.fill",
                    tint: palette.accentWarning,
                    background: palette.accentWarningSoft
                )
            }

            if isLoading && report == nil {
                HStack(spacing: PlumeMetrics.space2) {
                    ProgressView().controlSize(.small)
                    Text(t("sync_ai.drawer.loading"))
                        .plumeFont(PlumeTypography.caption)
                        .foregroundStyle(palette.inkSecondary)
                }
                .padding(.vertical, 6)
            } else if let report {
                if report.isHeuristicFallback && !isDemoActive && !isAiEnabled {
                    infoBanner(
                        text: t("sync_ai.drawer.ai_off_hint"),
                        icon: "sparkles",
                        tint: palette.accentAi,
                        background: palette.accentAiSoft
                    )
                }

                statusControlsStrip(report)
                narrativeCard(report)

                if !report.clusters.isEmpty {
                    clustersStrip(report)
                }

                drawerFooterActions(report)
            }
        }
        .padding(PlumeMetrics.space3)
        .background(shape.fill(palette.canvasList.opacity(0.74)))
        .overlay(shape.strokeBorder(palette.accentAi.opacity(0.24), lineWidth: 1))
    }

    // MARK: - Header & Controls

    private var drawerHeader: some View {
        HStack(spacing: PlumeMetrics.space2) {
            HStack(spacing: 6) {
                Image(systemName: "waveform.path.ecg")
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundStyle(palette.accentAi)

                Text(t("sync_ai.drawer.title"))
                    .plumeFont(PlumeTypography.callout)
                    .fontWeight(.semibold)
                    .foregroundStyle(palette.inkPrimary)
                    .lineLimit(1)

                if let report {
                    sourceBadge(report)
                }
            }
            .layoutPriority(1)

            Spacer(minLength: 4)

            HStack(spacing: 6) {
                if isDemoActive, let onLoadDemo, !hasEntries {
                    Button(t("sync_ai.entry.load_demo"), action: onLoadDemo)
                        .buttonStyle(SettingsActionButtonStyle(variant: .secondary, compact: true))
                        .fixedSize(horizontal: true, vertical: false)
                }

                Button(action: onRefresh) {
                    Group {
                        if isLoading {
                            ProgressView().controlSize(.mini)
                        } else {
                            Image(systemName: "arrow.clockwise")
                                .font(.system(size: 11, weight: .semibold))
                        }
                    }
                }
                .buttonStyle(SettingsActionButtonStyle(variant: .secondary, compact: true))
                .help(t("sync_ai.drawer.refresh_help"))
                .focusEffectDisabled()
                .disabled(isLoading)

                Button(action: onOpenStudio) {
                    Label(t("sync_ai.drawer.open_studio"), systemImage: "wand.and.stars")
                        .lineLimit(1)
                }
                .buttonStyle(SettingsActionButtonStyle(variant: .primary, compact: true))
                .fixedSize(horizontal: true, vertical: false)
                .focusEffectDisabled()
                .disabled(report == nil)

                Button(action: onCollapse) {
                    HStack(spacing: 3) {
                        Text(t("sync_ai.drawer.collapse"))
                        Image(systemName: "chevron.up")
                            .font(.system(size: 9.5, weight: .semibold))
                    }
                    .plumeFont(PlumeTypography.timestamp)
                    .foregroundStyle(palette.inkSecondary)
                }
                .buttonStyle(.plain)
                .fixedSize(horizontal: true, vertical: false)
                .focusEffectDisabled()
            }
        }
    }

    private func statusControlsStrip(_ report: SyncActivityAiReport) -> some View {
        let style = verdictColors(report.verdict)
        return PlumeFlowLayout(horizontalSpacing: 6, verticalSpacing: 6) {
            pillBadge(
                report.verdict.localizedTitle(localeCode: localeCode),
                icon: report.verdict.symbolName,
                tint: style.fg,
                background: style.bg
            )

            let scrubText = report.redactedSecretCount > 0
                ? tf("sync_ai.drawer.redacted_badge", Int64(report.redactedSecretCount))
                : t("sync_ai.drawer.clean_badge")
            pillBadge(
                scrubText,
                icon: "lock.shield.fill",
                tint: report.redactedSecretCount > 0 ? palette.accentAi : palette.inkSecondary,
                background: report.redactedSecretCount > 0 ? palette.accentAiSoft : palette.surfaceSubtle
            )

            let fgText = report.factGuard.passed
                ? tf(
                    "sync_ai.drawer.fact_guard.passed",
                    Int64(report.factGuard.verifiedAccountCount),
                    Int64(report.factGuard.verifiedCodes.count)
                )
                : tf("sync_ai.drawer.fact_guard.warn", Int64(max(1, report.factGuard.notes.count)))
            pillBadge(
                fgText,
                icon: report.factGuard.passed ? "checkmark.seal.fill" : "exclamationmark.shield.fill",
                tint: report.factGuard.passed ? palette.accentSuccess : palette.accentWarning,
                background: report.factGuard.passed ? palette.accentSuccessSoft : palette.accentWarningSoft
            )

            Picker(t("sync_ai.drawer.target_lang"), selection: $targetLanguage) {
                ForEach(SyncActivityAiLanguage.allCases) { lang in
                    Text(lang.nativeName).tag(lang)
                }
            }
            .labelsHidden()
            .pickerStyle(.menu)
            .controlSize(.small)
            .frame(maxWidth: 120)

            Button {
                showBilingualSecondary.toggle()
            } label: {
                HStack(spacing: 4) {
                    Image(systemName: showBilingualSecondary ? "captions.bubble.fill" : "captions.bubble")
                        .font(.system(size: 10, weight: .semibold))
                    Text(t("sync_ai.drawer.bilingual_toggle"))
                        .plumeFont(PlumeTypography.timestamp)
                        .fontWeight(.semibold)
                }
                .foregroundStyle(showBilingualSecondary ? palette.accentPrimary : palette.inkSecondary)
                .padding(.horizontal, 8)
                .padding(.vertical, 3)
                .background(
                    Capsule().fill(showBilingualSecondary ? palette.accentPrimarySoft : palette.surfaceSubtle)
                )
            }
            .buttonStyle(.plain)
            .fixedSize(horizontal: true, vertical: false)
        }
    }

    // MARK: - Narrative & Clusters

    private func narrativeCard(_ report: SyncActivityAiReport) -> some View {
        let shape = PlumeMetrics.roundedShape(PlumeMetrics.radiusSm)
        return VStack(alignment: .leading, spacing: 6) {
            HStack(spacing: 6) {
                Text(report.targetLanguage.nativeName)
                    .plumeFont(PlumeTypography.badgeCount)
                    .foregroundStyle(palette.accentAi)
                    .padding(.horizontal, 6)
                    .padding(.vertical, 1.5)
                    .background(Capsule().fill(palette.accentAiSoft))
                Text(report.headlinePrimary)
                    .plumeFont(PlumeTypography.callout)
                    .fontWeight(.semibold)
                    .foregroundStyle(palette.inkPrimary)
                    .fixedSize(horizontal: false, vertical: true)
            }

            Text(report.narrativePrimary)
                .plumeFont(PlumeTypography.caption)
                .foregroundStyle(palette.inkSecondary)
                .fixedSize(horizontal: false, vertical: true)

            if showBilingualSecondary && !report.narrativeSecondary.isEmpty {
                Divider().overlay(palette.borderSubtle)
                HStack(spacing: 6) {
                    Text(report.secondaryLanguage.nativeName)
                        .plumeFont(PlumeTypography.badgeCount)
                        .foregroundStyle(palette.inkSecondary)
                        .padding(.horizontal, 6)
                        .padding(.vertical, 1.5)
                        .background(Capsule().fill(palette.surfaceSubtle))
                    Text(report.headlineSecondary)
                        .plumeFont(PlumeTypography.caption)
                        .fontWeight(.medium)
                        .foregroundStyle(palette.inkPrimary)
                        .fixedSize(horizontal: false, vertical: true)
                }
                Text(report.narrativeSecondary)
                    .plumeFont(PlumeTypography.timestamp)
                    .foregroundStyle(palette.inkTertiary)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        .padding(PlumeMetrics.space2 + 2)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(shape.fill(palette.surfaceCard))
        .overlay(shape.strokeBorder(palette.borderSubtle, lineWidth: 1))
    }

    private func clustersStrip(_ report: SyncActivityAiReport) -> some View {
        VStack(alignment: .leading, spacing: 5) {
            Text(t("sync_ai.drawer.clusters_title"))
                .plumeFont(PlumeTypography.timestamp)
                .fontWeight(.semibold)
                .foregroundStyle(palette.inkSecondary)

            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 8) {
                    ForEach(report.clusters) { cluster in
                        clusterPillCard(cluster)
                    }
                }
                .padding(.vertical, 1)
            }
        }
    }

    private func clusterPillCard(_ cluster: SyncActivityCluster) -> some View {
        let style = patternColors(cluster.pattern)
        let shape = PlumeMetrics.roundedShape(PlumeMetrics.radiusSm)
        let retryLabelKey: String = if cluster.safeToRetryNow {
            "sync_ai.drawer.cluster.safe_retry"
        } else if cluster.pattern == .authExpiryCascade {
            "sync_ai.drawer.cluster.hold_reauth"
        } else {
            "sync_ai.drawer.cluster.wait_backoff"
        }
        let retryColor: Color = cluster.safeToRetryNow ? palette.accentSuccess : palette.accentDanger
        let retryBg: Color = cluster.safeToRetryNow ? palette.accentSuccessSoft : palette.accentDangerSoft

        return VStack(alignment: .leading, spacing: 4) {
            HStack(spacing: 5) {
                Image(systemName: cluster.pattern.symbolName)
                    .font(.system(size: 10.5, weight: .semibold))
                    .foregroundStyle(style.fg)
                Text(cluster.displayName)
                    .plumeFont(PlumeTypography.caption)
                    .fontWeight(.semibold)
                    .foregroundStyle(palette.inkPrimary)
                    .lineLimit(1)
                Text(cluster.protocolBadge)
                    .plumeFont(PlumeTypography.badgeCount)
                    .foregroundStyle(palette.accentPrimary)
                    .padding(.horizontal, 5)
                    .padding(.vertical, 1)
                    .background(Capsule().fill(palette.accentPrimarySoft))
            }

            HStack(spacing: 5) {
                Text(cluster.pattern.localizedTitle(localeCode: localeCode))
                    .plumeFont(PlumeTypography.timestamp)
                    .foregroundStyle(style.fg)
                Text("·")
                    .foregroundStyle(palette.inkTertiary)
                Text(tf("sync_ai.drawer.cluster.events_errors", Int64(cluster.eventCount), Int64(cluster.errorCount)))
                    .plumeFont(PlumeTypography.timestamp)
                    .foregroundStyle(palette.inkSecondary)
                if cluster.maxBackoffSecs > 0 {
                    Text(tf("sync_ai.drawer.cluster.backoff", Int64(cluster.maxBackoffSecs)))
                        .plumeFont(PlumeTypography.timestamp)
                        .foregroundStyle(palette.accentWarning)
                }
            }

            HStack(spacing: 5) {
                Text(t(retryLabelKey))
                    .plumeFont(PlumeTypography.badgeCount)
                    .foregroundStyle(retryColor)
                    .padding(.horizontal, 6)
                    .padding(.vertical, 1.5)
                    .background(Capsule().fill(retryBg))

                if !cluster.extractedCodes.isEmpty {
                    Text(cluster.extractedCodes.prefix(3).joined(separator: " "))
                        .font(.system(size: 10, weight: .medium, design: .monospaced))
                        .foregroundStyle(palette.inkSecondary)
                        .padding(.horizontal, 5)
                        .padding(.vertical, 1.5)
                        .background(Capsule().fill(palette.surfaceSubtle))
                }
            }
        }
        .padding(.horizontal, 9)
        .padding(.vertical, 7)
        .background(shape.fill(palette.surfaceCard))
        .overlay(shape.strokeBorder(style.fg.opacity(0.28), lineWidth: 1))
    }

    private func drawerFooterActions(_ report: SyncActivityAiReport) -> some View {
        let safeIds = report.clusters
            .filter { $0.safeToRetryNow && $0.pattern != .healthySteadyState }
            .map(\.accountId)
        return HStack(spacing: PlumeMetrics.space2) {
            Button {
                onRetrySafeAccounts(safeIds)
            } label: {
                Label(t("sync_ai.drawer.retry_safe_action"), systemImage: "arrow.triangle.2.circlepath")
            }
            .buttonStyle(SettingsActionButtonStyle(variant: .secondary, compact: true))
            .disabled(safeIds.isEmpty)

            Button {
                onCopyMarkdown()
            } label: {
                Label(
                    t(copiedMarkdown ? "sync_ai.drawer.copied" : "sync_ai.drawer.copy_markdown"),
                    systemImage: copiedMarkdown ? "checkmark" : "doc.on.doc"
                )
            }
            .buttonStyle(SettingsActionButtonStyle(variant: .secondary, compact: true))

            Spacer(minLength: 0)
        }
    }

    // MARK: - Visual Helpers

    private func sourceBadge(_ report: SyncActivityAiReport) -> some View {
        let key: String
        let fg: Color
        let bg: Color
        if report.isDemo {
            key = "sync_ai.drawer.source.demo"
            fg = palette.accentAi
            bg = palette.accentAiSoft
        } else if report.fromCache {
            key = "sync_ai.drawer.source.cache"
            fg = palette.inkSecondary
            bg = palette.surfaceSubtle
        } else if report.isHeuristicFallback {
            key = "sync_ai.drawer.source.local"
            fg = palette.accentWarning
            bg = palette.accentWarningSoft
        } else {
            key = "sync_ai.drawer.source.live"
            fg = palette.accentSuccess
            bg = palette.accentSuccessSoft
        }
        return pillBadge(t(key), icon: nil, tint: fg, background: bg)
    }

    private func verdictColors(_ verdict: SyncActivityForensicVerdict) -> (fg: Color, bg: Color) {
        switch verdict {
        case .healthy:
            return (palette.accentSuccess, palette.accentSuccessSoft)
        case .transientFlapping:
            return (palette.accentWarning, palette.accentWarningSoft)
        case .rateLimited, .authActionRequired, .networkOrServerDegraded:
            return (palette.accentDanger, palette.accentDangerSoft)
        }
    }

    private func patternColors(_ pattern: SyncActivityPatternKind) -> (fg: Color, bg: Color) {
        switch pattern {
        case .healthySteadyState:
            return (palette.accentSuccess, palette.accentSuccessSoft)
        case .idleFlapping, .latencySpike:
            return (palette.accentWarning, palette.accentWarningSoft)
        case .authExpiryCascade, .providerRateLimit, .tlsOrDnsFailure:
            return (palette.accentDanger, palette.accentDangerSoft)
        }
    }

    private func pillBadge(_ text: String, icon: String?, tint: Color, background: Color) -> some View {
        HStack(spacing: 4) {
            if let icon {
                Image(systemName: icon)
                    .font(.system(size: 9.5, weight: .semibold))
            }
            Text(text)
                .plumeFont(PlumeTypography.timestamp)
                .fontWeight(.semibold)
        }
        .foregroundStyle(tint)
        .padding(.horizontal, 7.5)
        .padding(.vertical, 2.5)
        .background(Capsule().fill(background))
        .fixedSize(horizontal: true, vertical: false)
    }

    private func infoBanner(text: String, icon: String, tint: Color, background: Color) -> some View {
        let shape = PlumeMetrics.roundedShape(PlumeMetrics.radiusSm)
        return HStack(spacing: 6) {
            Image(systemName: icon)
                .font(.system(size: 11.5, weight: .semibold))
                .foregroundStyle(tint)
            Text(text)
                .plumeFont(PlumeTypography.caption)
                .foregroundStyle(palette.inkPrimary)
                .fixedSize(horizontal: false, vertical: true)
        }
        .padding(PlumeMetrics.space2)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(shape.fill(background))
    }
}
