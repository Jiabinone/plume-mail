import AppKit
import PlumeModels
import PlumeAppCore
import SwiftUI

/// Atelier-styled popover drawer displaying audited outbound links, risk badges,
/// stripped tracking parameter counts, per-link clean URL copy, and Markdown export.
package struct MessageLinkInspectorPopoverView: View {
    package enum FilterMode: Equatable {
        case all
        case risky
        case tracked
    }

    package let summary: MessageLinkAuditSummary
    package let subject: String
    package let localeCode: String
    package let store: AppStore?
    package let messageId: String
    package let senderAddress: String
    package let bodyExcerpt: String
    package let onRequestOpenLink: (InspectedOutboundLink) -> Void
    package let onOpenVerificationCompose: ((String, String) -> Void)?

    @Environment(\.plumePalette) var palette
    @Environment(\.accessibilityReduceMotion) var reduceMotion

    @State private var selectedFilter: FilterMode = .all
    @State private var copiedLinkId: String? = nil
    @State private var copiedLinkResetTask: Task<Void, Never>? = nil
    @State private var copiedAllMarkdown: Bool = false
    @State private var copiedAllResetTask: Task<Void, Never>? = nil
    @State var showAiAuditorDrawer: Bool = true
    @State var showAiAuditorSheet: Bool = false

    private var riskyCount: Int {
        summary.highRiskCount + summary.cautionCount
    }

    private var filteredLinks: [InspectedOutboundLink] {
        switch selectedFilter {
        case .all:
            return summary.links
        case .risky:
            return summary.links.filter { $0.riskLevel != .clean }
        case .tracked:
            return summary.links.filter { !$0.strippedParams.isEmpty }
        }
    }


    package init(
        summary: MessageLinkAuditSummary,
        subject: String,
        localeCode: String,
        store: AppStore? = nil,
        messageId: String = "",
        senderAddress: String = "",
        bodyExcerpt: String = "",
        onRequestOpenLink: @escaping (InspectedOutboundLink) -> Void,
        onOpenVerificationCompose: ((String, String) -> Void)? = nil
    ) {
        self.summary = summary
        self.subject = subject
        self.localeCode = localeCode
        self.store = store
        self.messageId = messageId
        self.senderAddress = senderAddress
        self.bodyExcerpt = bodyExcerpt
        self.onRequestOpenLink = onRequestOpenLink
        self.onOpenVerificationCompose = onOpenVerificationCompose
    }
    package var body: some View {
        VStack(alignment: .leading, spacing: PlumeMetrics.space3) {
            headerSection

            aiAuditorInlineDrawer

            if riskyCount > 0 || summary.trackedCount > 0 {
                filterBar
            }

            Rectangle()
                .fill(palette.borderSubtle)
                .frame(height: 1)

            contentSection

            footerSection
        }
        .padding(PlumeMetrics.space3 + 2)
        .frame(width: 420)
        .background(palette.surfaceCard)
        .presentationBackground(palette.surfaceCard)
        .sheet(isPresented: $showAiAuditorSheet) {
            aiAuditorSheetContent
        }
        .onDisappear {
            copiedLinkResetTask?.cancel()
            copiedAllResetTask?.cancel()
        }
    }

    // MARK: - Header

    private var headerSection: some View {
        HStack(alignment: .center, spacing: PlumeMetrics.space2) {
            Image(systemName: headerSymbolName)
                .font(.system(size: 13, weight: .semibold))
                .foregroundStyle(headerAccentColor)

            VStack(alignment: .leading, spacing: 2) {
                Text(MessageLinkInspectorL10n.string("link_inspector.popover.title", localeCode: localeCode))
                    .plumeFont(PlumeTypography.cardTitle)
                    .foregroundStyle(palette.inkPrimary)

                Text(headerStatsText)
                    .plumeFont(PlumeTypography.timestamp)
                    .foregroundStyle(palette.inkSecondary)
                    .lineLimit(1)
            }

            Spacer(minLength: PlumeMetrics.space2)

            aiAuditorTriggerPill

            copyAllMarkdownButton
        }
    }

    private var headerSymbolName: String {
        switch summary.highestRisk {
        case .high: "exclamationmark.triangle.fill"
        case .caution: "exclamationmark.shield.fill"
        case .clean: "link"
        }
    }

    private var headerAccentColor: Color {
        switch summary.highestRisk {
        case .high: palette.accentDanger
        case .caution: palette.accentWarning
        case .clean: palette.accentPrimary
        }
    }

    private var headerStatsText: String {
        let totalKey = summary.totalCount == 1
            ? "link_inspector.popover.stats.total_singular"
            : "link_inspector.popover.stats.total_plural"
        var parts: [String] = [
            MessageLinkInspectorL10n.format(totalKey, localeCode: localeCode, Int64(summary.totalCount)),
            MessageLinkInspectorL10n.format("link_inspector.popover.stats.domains", localeCode: localeCode, Int64(summary.uniqueDomainCount)),
        ]
        if riskyCount > 0 {
            parts.append(MessageLinkInspectorL10n.format("link_inspector.popover.stats.risky", localeCode: localeCode, Int64(riskyCount)))
        }
        if summary.totalStrippedParams > 0 {
            parts.append(MessageLinkInspectorL10n.format("link_inspector.popover.stats.stripped", localeCode: localeCode, Int64(summary.totalStrippedParams)))
        }
        return parts.joined(separator: " · ")
    }

    private var copyAllMarkdownButton: some View {
        let titleKey = copiedAllMarkdown ? "link_inspector.action.copied" : "link_inspector.action.copy_all_md"
        let fg = copiedAllMarkdown ? palette.accentSuccess : palette.accentPrimary
        let bg = copiedAllMarkdown ? palette.accentSuccessSoft : palette.accentPrimarySoft

        return Button {
            copyAllAsMarkdown()
        } label: {
            HStack(spacing: 4) {
                Image(systemName: copiedAllMarkdown ? "checkmark" : "doc.on.doc")
                    .font(.system(size: 10, weight: .semibold))
                Text(MessageLinkInspectorL10n.string(titleKey, localeCode: localeCode))
                    .plumeFont(PlumeTypography.timestamp)
                    .fontWeight(.semibold)
                    .lineLimit(1)
            }
            .foregroundStyle(fg)
            .padding(.horizontal, 9)
            .padding(.vertical, 5)
            .background(Capsule().fill(bg))
            .overlay(
                Capsule()
                    .strokeBorder(fg.opacity(palette.isDark ? 0.35 : 0.25), lineWidth: 1)
            )
        }
        .buttonStyle(PlumePressButtonStyle(pressedScale: 0.97))
        .focusEffectDisabled()
    }

    // MARK: - Filter Bar

    private var filterBar: some View {
        HStack(spacing: 6) {
            filterChip(
                mode: .all,
                title: MessageLinkInspectorL10n.format("link_inspector.filter.all", localeCode: localeCode, Int64(summary.totalCount)),
                activeColor: palette.accentPrimary,
                activeSoft: palette.accentPrimarySoft
            )

            if riskyCount > 0 {
                let riskFg = summary.highRiskCount > 0 ? palette.accentDanger : palette.accentWarning
                let riskBg = summary.highRiskCount > 0 ? palette.accentDangerSoft : palette.accentWarningSoft
                filterChip(
                    mode: .risky,
                    title: MessageLinkInspectorL10n.format("link_inspector.filter.risky", localeCode: localeCode, Int64(riskyCount)),
                    activeColor: riskFg,
                    activeSoft: riskBg
                )
            }

            if summary.trackedCount > 0 {
                filterChip(
                    mode: .tracked,
                    title: MessageLinkInspectorL10n.format("link_inspector.filter.tracked", localeCode: localeCode, Int64(summary.trackedCount)),
                    activeColor: palette.accentPrimary,
                    activeSoft: palette.accentPrimarySoft
                )
            }

            Spacer(minLength: 0)
        }
    }

    private func filterChip(
        mode: FilterMode,
        title: String,
        activeColor: Color,
        activeSoft: Color
    ) -> some View {
        let isSelected = selectedFilter == mode
        return Button {
            PlumeMotion.perform(PlumeMotion.snappy, reduceMotion: reduceMotion) {
                selectedFilter = mode
            }
        } label: {
            Text(title)
                .plumeFont(PlumeTypography.timestamp)
                .fontWeight(isSelected ? .semibold : .medium)
                .foregroundStyle(isSelected ? activeColor : palette.inkSecondary)
                .padding(.horizontal, 9)
                .padding(.vertical, 4)
                .background(
                    Capsule()
                        .fill(isSelected ? activeSoft : palette.surfaceSubtle)
                )
                .overlay(
                    Capsule()
                        .strokeBorder(
                            isSelected ? activeColor.opacity(palette.isDark ? 0.36 : 0.28) : palette.borderSubtle,
                            lineWidth: 1
                        )
                )
        }
        .buttonStyle(PlumePressButtonStyle(pressedScale: 0.97))
        .focusEffectDisabled()
    }

    // MARK: - Content List

    @ViewBuilder
    private var contentSection: some View {
        if filteredLinks.isEmpty {
            Text(MessageLinkInspectorL10n.string("link_inspector.empty.filtered", localeCode: localeCode))
                .plumeFont(PlumeTypography.caption)
                .foregroundStyle(palette.inkTertiary)
                .frame(maxWidth: .infinity, alignment: .center)
                .padding(.vertical, PlumeMetrics.space5)
        } else {
            ScrollView(.vertical, showsIndicators: true) {
                VStack(alignment: .leading, spacing: 6) {
                    ForEach(filteredLinks) { link in
                        linkRow(link)
                    }
                }
            }
            .frame(maxHeight: 340)
        }
    }

    private func linkRow(_ link: InspectedOutboundLink) -> some View {
        let rowShape = PlumeMetrics.roundedShape(PlumeMetrics.radiusSm)
        let riskColor = rowRiskColor(for: link.riskLevel)
        let isCopied = copiedLinkId == link.id

        return VStack(alignment: .leading, spacing: 5) {
            HStack(alignment: .top, spacing: 8) {
                Image(systemName: rowRiskIcon(for: link.riskLevel))
                    .font(.system(size: 11.5, weight: .semibold))
                    .foregroundStyle(riskColor)
                    .padding(.top, 2)

                VStack(alignment: .leading, spacing: 3) {
                    HStack(alignment: .firstTextBaseline, spacing: 6) {
                        Text(link.anchorText)
                            .plumeFont(PlumeTypography.caption)
                            .fontWeight(.semibold)
                            .foregroundStyle(palette.inkPrimary)
                            .lineLimit(1)
                            .truncationMode(.tail)

                        if link.occurrenceCount > 1 {
                            Text(MessageLinkInspectorL10n.format("link_inspector.badge.occurrences", localeCode: localeCode, Int64(link.occurrenceCount)))
                                .font(.system(size: 10, weight: .semibold).monospacedDigit())
                                .foregroundStyle(palette.inkTertiary)
                                .padding(.horizontal, 5)
                                .padding(.vertical, 1)
                                .background(
                                    PlumeMetrics.roundedShape(PlumeMetrics.radiusXs)
                                        .fill(palette.surfaceSubtle)
                                )
                        }

                        Spacer(minLength: 0)
                    }

                    hostAndBadgesRow(link)

                    Text(link.cleanUrl)
                        .font(.system(size: 10.5, design: .monospaced))
                        .foregroundStyle(palette.inkTertiary)
                        .lineLimit(1)
                        .truncationMode(.middle)
                        .help(link.cleanUrl)
                }

                HStack(spacing: 4) {
                    rowActionButton(
                        title: MessageLinkInspectorL10n.string(
                            isCopied ? "link_inspector.action.copied" : "link_inspector.action.copy_clean",
                            localeCode: localeCode
                        ),
                        systemImage: isCopied ? "checkmark" : "doc.on.doc",
                        foreground: isCopied ? palette.accentSuccess : palette.inkPrimary,
                        background: isCopied ? palette.accentSuccessSoft : palette.surfaceSubtle,
                        border: isCopied ? palette.accentSuccess.opacity(0.32) : palette.borderSubtle,
                        helpText: link.cleanUrl
                    ) {
                        copyCleanUrl(link)
                    }

                    rowActionButton(
                        title: MessageLinkInspectorL10n.string("link_inspector.action.open", localeCode: localeCode),
                        systemImage: "arrow.up.right",
                        foreground: link.riskLevel == .high ? palette.accentDanger : palette.accentPrimary,
                        background: link.riskLevel == .high ? palette.accentDangerSoft : palette.accentPrimarySoft,
                        border: (link.riskLevel == .high ? palette.accentDanger : palette.accentPrimary).opacity(0.26),
                        helpText: link.cleanUrl
                    ) {
                        onRequestOpenLink(link)
                    }
                }
            }
        }
        .padding(.horizontal, 10)
        .padding(.vertical, 8)
        .background(
            rowShape.fill(
                link.riskLevel == .high
                    ? palette.accentDangerSoft.opacity(palette.isDark ? 0.45 : 0.35)
                    : palette.surfaceSubtle.opacity(0.55)
            )
        )
        .overlay(
            rowShape.strokeBorder(
                link.riskLevel == .high
                    ? palette.accentDanger.opacity(palette.isDark ? 0.30 : 0.22)
                    : palette.borderSubtle,
                lineWidth: 1
            )
        )
    }

    private func hostAndBadgesRow(_ link: InspectedOutboundLink) -> some View {
        HStack(spacing: 5) {
            if link.riskReasons.contains(.mismatchedDisplayHost), let displayHost = link.displayHost {
                Text("\(displayHost) → \(link.targetHost)")
                    .font(.system(size: 10.5, weight: .semibold, design: .monospaced))
                    .foregroundStyle(palette.accentDanger)
                    .lineLimit(1)
                    .truncationMode(.middle)
            } else {
                Text(link.targetHost)
                    .font(.system(size: 10.5, weight: .medium, design: .monospaced))
                    .foregroundStyle(palette.inkSecondary)
                    .lineLimit(1)
                    .truncationMode(.middle)
            }

            ForEach(link.riskReasons, id: \.self) { reason in
                let reasonFg = (reason == .mismatchedDisplayHost || reason == .punycodeHost)
                    ? palette.accentDanger
                    : palette.accentWarning
                let reasonBg = (reason == .mismatchedDisplayHost || reason == .punycodeHost)
                    ? palette.accentDangerSoft
                    : palette.accentWarningSoft
                Text(MessageLinkInspectorL10n.reasonLabel(for: reason, localeCode: localeCode))
                    .font(.system(size: 9.5, weight: .semibold))
                    .foregroundStyle(reasonFg)
                    .padding(.horizontal, 5)
                    .padding(.vertical, 1.5)
                    .background(PlumeMetrics.roundedShape(PlumeMetrics.radiusXs).fill(reasonBg))
                    .fixedSize(horizontal: true, vertical: false)
            }

            if !link.strippedParams.isEmpty {
                Text(MessageLinkInspectorL10n.trackersBadge(count: link.strippedParams.count, localeCode: localeCode))
                    .font(.system(size: 9.5, weight: .semibold).monospacedDigit())
                    .foregroundStyle(palette.accentPrimary)
                    .padding(.horizontal, 5)
                    .padding(.vertical, 1.5)
                    .background(PlumeMetrics.roundedShape(PlumeMetrics.radiusXs).fill(palette.accentPrimarySoft))
                    .fixedSize(horizontal: true, vertical: false)
            }
        }
    }

    private func rowActionButton(
        title: String,
        systemImage: String,
        foreground: Color,
        background: Color,
        border: Color,
        helpText: String,
        action: @escaping () -> Void
    ) -> some View {
        Button(action: action) {
            HStack(spacing: 3) {
                Image(systemName: systemImage)
                    .font(.system(size: 9.5, weight: .semibold))
                Text(title)
                    .font(.system(size: 10.5, weight: .semibold))
                    .lineLimit(1)
            }
            .foregroundStyle(foreground)
            .padding(.horizontal, 7)
            .padding(.vertical, 4)
            .background(PlumeMetrics.roundedShape(PlumeMetrics.radiusXs).fill(background))
            .overlay(
                PlumeMetrics.roundedShape(PlumeMetrics.radiusXs)
                    .strokeBorder(border, lineWidth: 1)
            )
        }
        .buttonStyle(PlumePressButtonStyle(pressedScale: 0.96))
        .focusEffectDisabled()
        .help(helpText)
        .fixedSize(horizontal: true, vertical: false)
    }

    private func rowRiskIcon(for level: OutboundLinkRiskLevel) -> String {
        switch level {
        case .high: "exclamationmark.triangle.fill"
        case .caution: "exclamationmark.circle.fill"
        case .clean: "checkmark.shield"
        }
    }

    private func rowRiskColor(for level: OutboundLinkRiskLevel) -> Color {
        switch level {
        case .high: palette.accentDanger
        case .caution: palette.accentWarning
        case .clean: palette.accentSuccess
        }
    }

    // MARK: - Footer

    private var footerSection: some View {
        HStack(spacing: 5) {
            Image(systemName: "lock.shield")
                .font(.system(size: 10, weight: .medium))
            Text(MessageLinkInspectorL10n.string("link_inspector.footer.local_note", localeCode: localeCode))
                .plumeFont(PlumeTypography.timestamp)
        }
        .foregroundStyle(palette.inkTertiary)
        .padding(.top, 2)
    }

    // MARK: - Clipboard Actions

    private func copyCleanUrl(_ link: InspectedOutboundLink) {
        NSPasteboard.general.clearContents()
        NSPasteboard.general.setString(link.cleanUrl, forType: .string)

        copiedLinkResetTask?.cancel()
        PlumeMotion.perform(PlumeMotion.snappy, reduceMotion: reduceMotion) {
            copiedLinkId = link.id
        }
        copiedLinkResetTask = Task { @MainActor in
            try? await Task.sleep(for: .milliseconds(1600))
            guard !Task.isCancelled else { return }
            PlumeMotion.perform(PlumeMotion.hover, reduceMotion: reduceMotion) {
                if copiedLinkId == link.id {
                    copiedLinkId = nil
                }
            }
        }
    }

    private func copyAllAsMarkdown() {
        let md = MessageLinkInspectorEngine.exportMarkdown(
            summary: summary,
            subject: subject,
            localeCode: localeCode
        )
        NSPasteboard.general.clearContents()
        NSPasteboard.general.setString(md, forType: .string)

        copiedAllResetTask?.cancel()
        PlumeMotion.perform(PlumeMotion.snappy, reduceMotion: reduceMotion) {
            copiedAllMarkdown = true
        }
        copiedAllResetTask = Task { @MainActor in
            try? await Task.sleep(for: .milliseconds(1800))
            guard !Task.isCancelled else { return }
            PlumeMotion.perform(PlumeMotion.hover, reduceMotion: reduceMotion) {
                copiedAllMarkdown = false
            }
        }
    }
}
