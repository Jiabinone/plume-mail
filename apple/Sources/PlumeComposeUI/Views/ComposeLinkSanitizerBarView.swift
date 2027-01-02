import AppKit
import PlumeModels
import PlumeAppCore
import PlumeComposeKit
import SwiftUI

/// Non-intrusive conditional bar mounted above `ComposeSlashSnippetBarView`.
/// Occupies zero vertical space on clean drafts and offers one-click Clean All (with Undo),
/// an Inspect popover with per-link diffs/actions, and an auto-clean-on-send toggle.
package struct ComposeLinkSanitizerBarView: View {
    @Binding package var bodyText: String
    package var signatureBlock: String = ""
    package let localeCode: String
    package let isDemoMode: Bool
    @Binding package var autoCleanOnSend: Bool
    @Binding package var undoBeforeBody: String?
    package let onBodyCommitted: () -> Void
    package var onSwitchToMarkdownMode: (() -> Void)? = nil
    package var store: AppStore? = nil
    package var draftSubject: String = ""
    package var recipientAddresses: [String] = []

    @Environment(\.plumePalette) var palette
    @Environment(\.accessibilityReduceMotion) var reduceMotion

    @State private var isInspectorPresented: Bool = false
    @State var undoExpectedAfterBody: String? = nil
    @State var undoCleanedLinks: Int = 0
    @State var undoRemovedParams: Int = 0
    @State private var copiedItemId: String? = nil
    @State private var copiedResetTask: Task<Void, Never>? = nil
    @State private var hasAppliedLaunchDemoSeed: Bool = false
    @State var showAiLinkDrawer: Bool = false
    @State var showAiLinkStudio: Bool = false
    @State var aiAuditorState = ComposeLinkAiAuditorViewState()

    var report: OutboundLinkAuditReport {
        OutboundLinkSanitizerEngine.analyze(in: bodyText)
    }

    private var canUndo: Bool {
        undoBeforeBody != nil && undoExpectedAfterBody == bodyText
    }

    private var barAccent: Color {
        if report.punycodeCount > 0 {
            return palette.accentDanger
        }
        if report.insecureCount > 0 {
            return palette.accentWarning
        }
        return palette.accentPrimary
    }

    private var barSoftTint: Color {
        if report.punycodeCount > 0 {
            return palette.accentDangerSoft
        }
        if report.insecureCount > 0 {
            return palette.accentWarningSoft
        }
        return palette.accentPrimarySoft
    }

    private var barIconName: String {
        if report.punycodeCount > 0 {
            return "exclamationmark.triangle.fill"
        }
        if report.insecureCount > 0 {
            return "exclamationmark.shield.fill"
        }
        return "link.badge.plus"
    }


    package init(
        bodyText: Binding<String>,
        signatureBlock: String = "",
        localeCode: String,
        isDemoMode: Bool,
        autoCleanOnSend: Binding<Bool>,
        undoBeforeBody: Binding<String?>,
        onBodyCommitted: @escaping () -> Void,
        onSwitchToMarkdownMode: (() -> Void)? = nil,
        store: AppStore? = nil,
        draftSubject: String = "",
        recipientAddresses: [String] = []
    ) {
        self._bodyText = bodyText
        self.signatureBlock = signatureBlock
        self.localeCode = localeCode
        self.isDemoMode = isDemoMode
        self._autoCleanOnSend = autoCleanOnSend
        self._undoBeforeBody = undoBeforeBody
        self.onBodyCommitted = onBodyCommitted
        self.onSwitchToMarkdownMode = onSwitchToMarkdownMode
        self.store = store
        self.draftSubject = draftSubject
        self.recipientAddresses = recipientAddresses
    }
    package var body: some View {
        let aiBaseline = computeDeterministicAiReport()
        return VStack(alignment: .leading, spacing: 0) {
            if report.shouldDisplay || aiBaseline.shouldDisplayAuditStrip {
                activeAuditStrip(baseline: aiBaseline)
                    .padding(.horizontal, PlumeMetrics.space4)
                    .padding(.bottom, PlumeMetrics.space2)
                    .transition(PlumeMotion.revealTransition(edge: .bottom, reduceMotion: reduceMotion))
                if showAiLinkDrawer {
                    aiLinkDrawerSection(baseline: aiBaseline)
                        .padding(.horizontal, PlumeMetrics.space4)
                        .padding(.bottom, PlumeMetrics.space2)
                        .transition(PlumeMotion.revealTransition(edge: .bottom, reduceMotion: reduceMotion))
                }
            } else if canUndo {
                undoFeedbackStrip
                    .padding(.horizontal, PlumeMetrics.space4)
                    .padding(.bottom, PlumeMetrics.space2)
                    .transition(PlumeMotion.revealTransition(edge: .bottom, reduceMotion: reduceMotion))
            }
        }
        .sheet(isPresented: $showAiLinkStudio) {
            aiLinkStudioSheet(baseline: aiBaseline)
        }
        .onAppear {
            applyLaunchDemoSeedIfNeeded()
        }
        .onChange(of: isDemoMode) { _, _ in
            applyLaunchDemoSeedIfNeeded()
        }
        .onChange(of: bodyText) { _, newValue in
            aiAuditorState.report = nil
            if undoBeforeBody != nil, undoExpectedAfterBody != newValue {
                undoBeforeBody = nil
                undoExpectedAfterBody = nil
            }
        }
        .onDisappear {
            copiedResetTask?.cancel()
            aiAuditorState.cancelTasks()
        }
    }

    // MARK: - Conditional Strips

    private func activeAuditStrip(baseline: ComposeLinkAiAuditReport) -> some View {
        let shape = PlumeMetrics.roundedShape(PlumeMetrics.radiusMd)
        let accent = effectiveStripAccent(baseline: baseline)
        return HStack(spacing: PlumeMetrics.space2) {
            Image(systemName: effectiveStripIcon(baseline: baseline))
                .font(.system(size: 11.5, weight: .semibold))
                .foregroundStyle(accent)

            Text(effectiveStripSummary(baseline: baseline))
                .plumeFont(PlumeTypography.caption)
                .fontWeight(.medium)
                .foregroundStyle(palette.inkPrimary)
                .lineLimit(1)
                .truncationMode(.tail)

            Spacer(minLength: PlumeMetrics.space2)

            if canUndo {
                undoButton
            }

            if report.trackedCount > 0 {
                cleanAllButton
            }

            aiAuditorPillButton(baseline: baseline)

            if report.shouldDisplay {
                inspectButton
            }
        }
        .padding(.horizontal, PlumeMetrics.space3)
        .padding(.vertical, 6)
        .background(shape.fill(palette.surfaceCard))
        .overlay(
            shape.strokeBorder(
                accent.opacity(palette.isDark ? 0.34 : 0.24),
                lineWidth: 1
            )
        )
        .accessibilityElement(children: .contain)
        .accessibilityLabel(OutboundLinkSanitizerL10n.string("compose.link_sanitizer.bar.accessibility", localeCode: localeCode))
    }

    private var undoFeedbackStrip: some View {
        let shape = PlumeMetrics.roundedShape(PlumeMetrics.radiusMd)
        return HStack(spacing: PlumeMetrics.space2) {
            Image(systemName: "checkmark.circle.fill")
                .font(.system(size: 11.5, weight: .semibold))
                .foregroundStyle(palette.accentSuccess)

            Text(
                OutboundLinkSanitizerL10n.undoSummary(
                    cleanedLinks: undoCleanedLinks,
                    removedParams: undoRemovedParams,
                    localeCode: localeCode
                )
            )
            .plumeFont(PlumeTypography.caption)
            .fontWeight(.medium)
            .foregroundStyle(palette.inkPrimary)
            .lineLimit(1)
            .truncationMode(.tail)

            Spacer(minLength: PlumeMetrics.space2)

            undoButton

            Button {
                PlumeMotion.perform(PlumeMotion.snappy, reduceMotion: reduceMotion) {
                    undoBeforeBody = nil
                    undoExpectedAfterBody = nil
                }
            } label: {
                Image(systemName: "xmark")
                    .font(.system(size: 10, weight: .semibold))
                    .foregroundStyle(palette.inkTertiary)
                    .frame(width: 20, height: 20)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .focusEffectDisabled()
            .help(OutboundLinkSanitizerL10n.string("compose.link_sanitizer.undo.dismiss", localeCode: localeCode))
        }
        .padding(.horizontal, PlumeMetrics.space3)
        .padding(.vertical, 6)
        .background(shape.fill(palette.accentSuccessSoft))
        .overlay(
            shape.strokeBorder(
                palette.accentSuccess.opacity(palette.isDark ? 0.32 : 0.24),
                lineWidth: 1
            )
        )
    }

    private var cleanAllButton: some View {
        Button {
            cleanAllLinks()
        } label: {
            HStack(spacing: 4) {
                Image(systemName: "sparkles")
                    .font(.system(size: 10, weight: .semibold))
                Text(OutboundLinkSanitizerL10n.string("compose.link_sanitizer.action.clean_all", localeCode: localeCode))
                    .plumeFont(PlumeTypography.caption)
                    .fontWeight(.semibold)
                    .lineLimit(1)
            }
            .foregroundStyle(palette.accentPrimary)
            .padding(.horizontal, 9)
            .padding(.vertical, 3.5)
            .background(Capsule().fill(palette.accentPrimarySoft))
            .overlay(
                Capsule().strokeBorder(
                    palette.accentPrimary.opacity(palette.isDark ? 0.36 : 0.24),
                    lineWidth: 1
                )
            )
            .contentShape(Capsule())
        }
        .buttonStyle(PlumePressButtonStyle(pressedScale: 0.97))
        .focusEffectDisabled()
        .fixedSize()
        .help(OutboundLinkSanitizerL10n.string("compose.link_sanitizer.action.clean_all_help", localeCode: localeCode))
    }

    private var inspectButton: some View {
        Button {
            PlumeMotion.perform(PlumeMotion.snappy, reduceMotion: reduceMotion) {
                isInspectorPresented.toggle()
            }
        } label: {
            HStack(spacing: 4) {
                Image(systemName: "slider.horizontal.3")
                    .font(.system(size: 10, weight: .semibold))
                Text(OutboundLinkSanitizerL10n.string("compose.link_sanitizer.action.inspect", localeCode: localeCode))
                    .plumeFont(PlumeTypography.caption)
                    .fontWeight(.medium)
                    .lineLimit(1)
            }
            .foregroundStyle(isInspectorPresented ? palette.accentPrimary : palette.inkSecondary)
            .padding(.horizontal, 9)
            .padding(.vertical, 3.5)
            .background(
                Capsule().fill(isInspectorPresented ? barSoftTint : palette.surfaceSubtle)
            )
            .overlay(
                Capsule().strokeBorder(
                    isInspectorPresented
                        ? palette.accentPrimary.opacity(palette.isDark ? 0.34 : 0.24)
                        : palette.borderSubtle,
                    lineWidth: 1
                )
            )
            .contentShape(Capsule())
        }
        .buttonStyle(PlumePressButtonStyle(pressedScale: 0.97))
        .focusEffectDisabled()
        .fixedSize()
        .help(OutboundLinkSanitizerL10n.string("compose.link_sanitizer.action.inspect_help", localeCode: localeCode))
        .popover(isPresented: $isInspectorPresented, arrowEdge: .top) {
            inspectorPopover
        }
    }

    private var undoButton: some View {
        Button {
            undoLastSanitize()
        } label: {
            HStack(spacing: 4) {
                Image(systemName: "arrow.uturn.backward")
                    .font(.system(size: 9.5, weight: .semibold))
                Text(OutboundLinkSanitizerL10n.string("compose.link_sanitizer.undo.action", localeCode: localeCode))
                    .plumeFont(PlumeTypography.caption)
                    .fontWeight(.medium)
                    .lineLimit(1)
            }
            .foregroundStyle(palette.accentPrimary)
            .padding(.horizontal, 8)
            .padding(.vertical, 3.5)
            .background(Capsule().fill(palette.accentPrimarySoft))
            .overlay(
                Capsule().strokeBorder(
                    palette.accentPrimary.opacity(palette.isDark ? 0.34 : 0.22),
                    lineWidth: 1
                )
            )
            .contentShape(Capsule())
        }
        .buttonStyle(PlumePressButtonStyle(pressedScale: 0.96))
        .focusEffectDisabled()
        .fixedSize()
    }

    // MARK: - Inspector Popover

    private var inspectorPopover: some View {
        VStack(alignment: .leading, spacing: PlumeMetrics.space3) {
            popoverHeader
            autoCleanToggleCard

            Rectangle()
                .fill(palette.borderSubtle)
                .frame(height: 1)

            ScrollView {
                VStack(alignment: .leading, spacing: PlumeMetrics.space2) {
                    ForEach(report.items) { item in
                        itemCard(item)
                    }
                }
            }
            .frame(maxHeight: 280)

            popoverFooter
        }
        .padding(PlumeMetrics.space3 + 2)
        .frame(width: 420)
        .background(palette.surfaceCard)
        .presentationBackground(palette.surfaceCard)
    }

    private var popoverHeader: some View {
        HStack(alignment: .center, spacing: PlumeMetrics.space2) {
            Image(systemName: barIconName)
                .font(.system(size: 13, weight: .semibold))
                .foregroundStyle(barAccent)

            VStack(alignment: .leading, spacing: 2) {
                Text(OutboundLinkSanitizerL10n.string("compose.link_sanitizer.popover.title", localeCode: localeCode))
                    .plumeFont(PlumeTypography.cardTitle)
                    .foregroundStyle(palette.inkPrimary)

                Text(
                    OutboundLinkSanitizerL10n.format(
                        "compose.link_sanitizer.popover.subtitle",
                        localeCode: localeCode,
                        Int64(report.items.count),
                        Int64(report.totalStrippedParams)
                    )
                )
                .plumeFont(PlumeTypography.timestamp)
                .foregroundStyle(palette.inkSecondary)
                .lineLimit(1)
            }

            Spacer(minLength: PlumeMetrics.space2)

            if report.trackedCount > 0 {
                cleanAllButton
            }
        }
    }

    private var autoCleanToggleCard: some View {
        let shape = PlumeMetrics.roundedShape(PlumeMetrics.radiusSm + 1)
        let binding = Binding<Bool>(
            get: { autoCleanOnSend },
            set: { newValue in
                autoCleanOnSend = newValue
                OutboundLinkSanitizerPreferences(autoCleanOnSend: newValue)
                    .save(isDemoMode: isDemoMode)
            }
        )

        return HStack(alignment: .center, spacing: PlumeMetrics.space2) {
            VStack(alignment: .leading, spacing: 2) {
                Text(OutboundLinkSanitizerL10n.string("compose.link_sanitizer.popover.auto_clean_title", localeCode: localeCode))
                    .plumeFont(PlumeTypography.caption)
                    .fontWeight(.semibold)
                    .foregroundStyle(palette.inkPrimary)

                Text(OutboundLinkSanitizerL10n.string("compose.link_sanitizer.popover.auto_clean_subtitle", localeCode: localeCode))
                    .plumeFont(PlumeTypography.timestamp)
                    .foregroundStyle(palette.inkTertiary)

                if isDemoMode {
                    Text(OutboundLinkSanitizerL10n.string("compose.link_sanitizer.popover.demo_isolated", localeCode: localeCode))
                        .plumeFont(PlumeTypography.timestamp)
                        .foregroundStyle(palette.accentPrimary)
                }
            }

            Spacer(minLength: PlumeMetrics.space2)

            Toggle("", isOn: binding)
                .labelsHidden()
                .toggleStyle(.switch)
                .controlSize(.small)
        }
        .padding(.horizontal, PlumeMetrics.space2 + 2)
        .padding(.vertical, PlumeMetrics.space2)
        .background(shape.fill(palette.surfaceSubtle))
        .overlay(shape.strokeBorder(palette.borderSubtle, lineWidth: 1))
    }

    private func itemCard(_ item: OutboundComposeLinkItem) -> some View {
        let shape = PlumeMetrics.roundedShape(PlumeMetrics.radiusSm + 1)
        let isCopied = copiedItemId == item.id
        let showMakeMarkdown = item.risks.contains(.excessiveLength)
            && OutboundLinkSanitizerEngine.hasBareOccurrence(of: item.rawUrl, in: bodyText)

        return VStack(alignment: .leading, spacing: PlumeMetrics.space1 + 2) {
            HStack(spacing: 6) {
                Text(item.host)
                    .plumeFont(PlumeTypography.caption)
                    .fontWeight(.semibold)
                    .foregroundStyle(palette.inkPrimary)
                    .lineLimit(1)

                if item.occurrenceCount > 1 {
                    Text(OutboundLinkSanitizerL10n.format("compose.link_sanitizer.item.occurrences", localeCode: localeCode, Int64(item.occurrenceCount)))
                        .plumeFont(PlumeTypography.timestamp)
                        .foregroundStyle(palette.inkSecondary)
                        .padding(.horizontal, 5)
                        .padding(.vertical, 1)
                        .background(Capsule().fill(palette.surfaceSubtle))
                }

                Spacer(minLength: 0)

                ForEach(item.risks, id: \.self) { risk in
                    riskBadge(for: risk, paramCount: item.strippedParams.count)
                }
            }

            VStack(alignment: .leading, spacing: 3) {
                urlDiffLine(
                    labelKey: "compose.link_sanitizer.item.before",
                    url: item.rawUrl,
                    tint: item.hasTrackingParams ? palette.inkTertiary : palette.inkSecondary,
                    strikethrough: item.hasTrackingParams
                )

                if item.hasTrackingParams {
                    urlDiffLine(
                        labelKey: "compose.link_sanitizer.item.after",
                        url: item.cleanUrl,
                        tint: palette.accentSuccess,
                        strikethrough: false
                    )
                }
            }

            if !item.strippedParams.isEmpty {
                strippedParamsRow(item.strippedParams)
            }

            HStack(spacing: PlumeMetrics.space1 + 2) {
                if item.hasTrackingParams {
                    rowActionButton(
                        title: OutboundLinkSanitizerL10n.string("compose.link_sanitizer.action.clean_one", localeCode: localeCode),
                        systemImage: "sparkles",
                        tint: palette.accentPrimary,
                        softFill: palette.accentPrimarySoft
                    ) {
                        cleanSingleItem(item)
                    }
                }

                if showMakeMarkdown {
                    rowActionButton(
                        title: OutboundLinkSanitizerL10n.string("compose.link_sanitizer.action.make_markdown", localeCode: localeCode),
                        systemImage: "link",
                        tint: palette.accentPrimary,
                        softFill: palette.accentPrimarySoft
                    ) {
                        convertItemToMarkdown(item)
                    }
                }

                Spacer(minLength: 0)

                rowActionButton(
                    title: OutboundLinkSanitizerL10n.string(
                        isCopied ? "compose.link_sanitizer.action.copied" : "compose.link_sanitizer.action.copy_clean",
                        localeCode: localeCode
                    ),
                    systemImage: isCopied ? "checkmark" : "doc.on.doc",
                    tint: isCopied ? palette.accentSuccess : palette.inkSecondary,
                    softFill: isCopied ? palette.accentSuccessSoft : palette.surfaceSubtle
                ) {
                    copyCleanUrl(item)
                }
            }
            .padding(.top, 2)
        }
        .padding(PlumeMetrics.space2 + 2)
        .background(shape.fill(palette.surfaceSubtle.opacity(palette.isDark ? 0.65 : 0.75)))
        .overlay(shape.strokeBorder(palette.borderSubtle, lineWidth: 1))
    }

    private func urlDiffLine(
        labelKey: String,
        url: String,
        tint: Color,
        strikethrough: Bool
    ) -> some View {
        HStack(alignment: .top, spacing: 6) {
            Text(OutboundLinkSanitizerL10n.string(labelKey, localeCode: localeCode))
                .plumeFont(PlumeTypography.timestamp)
                .fontWeight(.medium)
                .foregroundStyle(palette.inkTertiary)
                .frame(width: 46, alignment: .leading)

            Text(url)
                .font(.system(size: 11, design: .monospaced))
                .foregroundStyle(tint)
                .strikethrough(strikethrough, color: palette.inkTertiary)
                .lineLimit(2)
                .truncationMode(.middle)
                .textSelection(.enabled)
        }
    }

    private func strippedParamsRow(_ params: [String]) -> some View {
        let displayed = Array(params.prefix(4))
        let overflow = max(0, params.count - displayed.count)

        return HStack(spacing: 4) {
            ForEach(displayed, id: \.self) { param in
                Text(param)
                    .font(.system(size: 10, weight: .medium, design: .monospaced))
                    .foregroundStyle(palette.accentPrimary)
                    .padding(.horizontal, 5)
                    .padding(.vertical, 1.5)
                    .background(
                        PlumeMetrics.roundedShape(PlumeMetrics.radiusXs)
                            .fill(palette.accentPrimarySoft)
                    )
            }
            if overflow > 0 {
                Text(OutboundLinkSanitizerL10n.format("compose.link_sanitizer.item.more_params", localeCode: localeCode, Int64(overflow)))
                    .plumeFont(PlumeTypography.timestamp)
                    .foregroundStyle(palette.inkTertiary)
            }
        }
    }

    private func riskBadge(for risk: OutboundComposeLinkRisk, paramCount: Int) -> some View {
        let label: String
        let fg: Color
        let bg: Color
        switch risk {
        case .trackingParams:
            label = OutboundLinkSanitizerL10n.format("compose.link_sanitizer.risk.tracking", localeCode: localeCode, Int64(paramCount))
            fg = palette.accentPrimary
            bg = palette.accentPrimarySoft
        case .insecureHttp:
            label = OutboundLinkSanitizerL10n.string("compose.link_sanitizer.risk.insecure_http", localeCode: localeCode)
            fg = palette.accentWarning
            bg = palette.accentWarningSoft
        case .punycodeHost:
            label = OutboundLinkSanitizerL10n.string("compose.link_sanitizer.risk.punycode", localeCode: localeCode)
            fg = palette.accentDanger
            bg = palette.accentDangerSoft
        case .excessiveLength:
            label = OutboundLinkSanitizerL10n.string("compose.link_sanitizer.risk.excessive_length", localeCode: localeCode)
            fg = palette.accentWarning
            bg = palette.accentWarningSoft
        }
        return Text(label)
            .plumeFont(PlumeTypography.timestamp)
            .fontWeight(.semibold)
            .foregroundStyle(fg)
            .padding(.horizontal, 6)
            .padding(.vertical, 2)
            .background(Capsule().fill(bg))
            .fixedSize()
    }

    private func rowActionButton(
        title: String,
        systemImage: String,
        tint: Color,
        softFill: Color,
        action: @escaping () -> Void
    ) -> some View {
        Button(action: action) {
            HStack(spacing: 4) {
                Image(systemName: systemImage)
                    .font(.system(size: 9.5, weight: .semibold))
                Text(title)
                    .plumeFont(PlumeTypography.timestamp)
                    .fontWeight(.semibold)
                    .lineLimit(1)
            }
            .foregroundStyle(tint)
            .padding(.horizontal, 8)
            .padding(.vertical, 3.5)
            .background(Capsule().fill(softFill))
            .overlay(
                Capsule().strokeBorder(tint.opacity(palette.isDark ? 0.30 : 0.20), lineWidth: 1)
            )
            .contentShape(Capsule())
        }
        .buttonStyle(PlumePressButtonStyle(pressedScale: 0.97))
        .focusEffectDisabled()
        .fixedSize()
    }

    private var popoverFooter: some View {
        HStack(spacing: PlumeMetrics.space2) {
            Image(systemName: "lock.shield")
                .font(.system(size: 10.5, weight: .medium))
                .foregroundStyle(palette.inkTertiary)

            Text(OutboundLinkSanitizerL10n.string("compose.link_sanitizer.footer.local_badge", localeCode: localeCode))
                .plumeFont(PlumeTypography.timestamp)
                .foregroundStyle(palette.inkTertiary)

            Spacer(minLength: 0)

            if isDemoMode {
                rowActionButton(
                    title: OutboundLinkSanitizerL10n.string("compose.link_sanitizer.action.demo_sample", localeCode: localeCode),
                    systemImage: "wand.and.stars",
                    tint: palette.accentPrimary,
                    softFill: palette.accentPrimarySoft
                ) {
                    applyDemoSample()
                }
            }
        }
    }

    // MARK: - Actions

    func cleanAllLinks() {
        let before = bodyText
        let result = OutboundLinkSanitizerEngine.sanitizeAll(in: before)
        guard result.replacedCount > 0 else { return }
        PlumeMotion.perform(PlumeMotion.snappy, reduceMotion: reduceMotion) {
            undoBeforeBody = before
            undoExpectedAfterBody = result.body
            undoCleanedLinks = result.replacedCount
            undoRemovedParams = result.removedParams
            bodyText = result.body
        }
        onBodyCommitted()
    }

    private func cleanSingleItem(_ item: OutboundComposeLinkItem) {
        let before = bodyText
        let result = OutboundLinkSanitizerEngine.sanitizeSingle(
            rawUrl: item.rawUrl,
            cleanUrl: item.cleanUrl,
            in: before
        )
        guard result.replacedCount > 0 else { return }
        PlumeMotion.perform(PlumeMotion.snappy, reduceMotion: reduceMotion) {
            undoBeforeBody = before
            undoExpectedAfterBody = result.body
            undoCleanedLinks = result.replacedCount
            undoRemovedParams = item.strippedParams.count * result.replacedCount
            bodyText = result.body
        }
        onBodyCommitted()
    }

    private func convertItemToMarkdown(_ item: OutboundComposeLinkItem) {
        let before = bodyText
        let result = OutboundLinkSanitizerEngine.convertToMarkdownLink(url: item.rawUrl, in: before)
        guard result.convertedCount > 0 else { return }
        PlumeMotion.perform(PlumeMotion.snappy, reduceMotion: reduceMotion) {
            undoBeforeBody = before
            undoExpectedAfterBody = result.body
            undoCleanedLinks = result.convertedCount
            undoRemovedParams = item.strippedParams.count * result.convertedCount
            bodyText = result.body
            onSwitchToMarkdownMode?()
        }
        onBodyCommitted()
    }

    private func undoLastSanitize() {
        guard let before = undoBeforeBody, undoExpectedAfterBody == bodyText else { return }
        PlumeMotion.perform(PlumeMotion.snappy, reduceMotion: reduceMotion) {
            bodyText = before
            undoBeforeBody = nil
            undoExpectedAfterBody = nil
        }
        onBodyCommitted()
    }

    private func copyCleanUrl(_ item: OutboundComposeLinkItem) {
        NSPasteboard.general.clearContents()
        NSPasteboard.general.setString(item.cleanUrl, forType: .string)
        copiedItemId = item.id
        copiedResetTask?.cancel()
        copiedResetTask = Task {
            try? await Task.sleep(nanoseconds: 1_500_000_000)
            guard !Task.isCancelled else { return }
            if copiedItemId == item.id {
                copiedItemId = nil
            }
        }
    }

    private func applyDemoSample() {
        let sample = OutboundLinkSanitizerEngine.demoSample(localeCode: localeCode)
        PlumeMotion.perform(PlumeMotion.snappy, reduceMotion: reduceMotion) {
            undoBeforeBody = nil
            undoExpectedAfterBody = nil
            bodyText = ComposeSignatureHelper.rejoin(
                editableBody: sample,
                trailingSignatureBlock: signatureBlock
            )
        }
        onBodyCommitted()
    }

    private func applyLaunchDemoSeedIfNeeded() {
        let env = ProcessInfo.processInfo.environment
        guard isDemoMode, !hasAppliedLaunchDemoSeed else { return }
        if env["PLUME_DEMO_LINK_AI"] == "1" {
            hasAppliedLaunchDemoSeed = true
            let sample = ComposeLinkAiEngine.demoSampleDraftBody(localeCode: localeCode)
            bodyText = ComposeSignatureHelper.rejoin(editableBody: sample, trailingSignatureBlock: signatureBlock)
        } else if env["PLUME_DEMO_LINK_SANITIZER"] == "1" {
            hasAppliedLaunchDemoSeed = true
            let sample = OutboundLinkSanitizerEngine.demoSample(localeCode: localeCode)
            bodyText = ComposeSignatureHelper.rejoin(editableBody: sample, trailingSignatureBlock: signatureBlock)
        }
    }
}
