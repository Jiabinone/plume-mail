import AppKit
import PlumeModels
import PlumeAppCore
import PlumeReaderUI
import SwiftUI

extension MessageDetailView {
    // MARK: - Smart Reader Outline, Reading Time & Outbound Link Inspector

    func effectiveHtmlBody(for detail: MessageDetail) -> String? {
        if store.isDemoMode || store.launchDemoMode {
            if let demoHtml = ReaderOutlineDemoData.demoHtmlBody(
                for: detail.summary.id,
                localeCode: store.effectiveLocaleCode
            ) {
                return demoHtml
            }
            if let linkDemoHtml = MessageLinkInspectorDemoData.demoHtmlBody(
                for: detail.summary.id,
                localeCode: store.effectiveLocaleCode
            ) {
                return linkDemoHtml
            }
        }
        return detail.sanitizedHtml
    }

    func readerOutlineSummary(for detail: MessageDetail, effectiveHtml: String?) -> ReaderOutlineSummary {
        ReaderOutlineExtractor.analyze(
            sanitizedHtml: effectiveHtml,
            bodyText: detail.textBody
        )
    }

    func linkAuditSummary(for detail: MessageDetail, effectiveHtml: String?) -> MessageLinkAuditSummary {
        MessageLinkInspectorEngine.analyze(
            sanitizedHtml: effectiveHtml,
            bodyText: detail.textBody,
            securityMismatches: detail.security.mismatchedLinks
        )
    }

    @ViewBuilder
    func readerOutlineStrip(
        _ detail: MessageDetail,
        showingHtmlBody: Bool,
        effectiveHtml: String?
    ) -> some View {
        if !isDraftDetail(detail) {
            let outlineSummary = readerOutlineSummary(for: detail, effectiveHtml: effectiveHtml)
            let linkSummary = linkAuditSummary(for: detail, effectiveHtml: effectiveHtml)
            let hasReadableContent = !detail.textBody.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
                || !(effectiveHtml?.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ?? true)

            if outlineSummary.shouldDisplay || linkSummary.shouldDisplay || hasReadableContent {
                let localeCode = store.effectiveLocaleCode
                if hasReadableContent {
                    readerSemanticFindCapsule(
                        detail,
                        showingHtmlBody: showingHtmlBody,
                        effectiveHtml: effectiveHtml
                    )
                    .frame(minHeight: 26)
                }

                if outlineSummary.shouldDisplay {
                    readerOutlineCapsule(
                        summary: outlineSummary,
                        localeCode: localeCode,
                        showingHtmlBody: showingHtmlBody
                    )
                    .frame(minHeight: 26)
                }

                if linkSummary.shouldDisplay {
                    outboundLinkInspectorCapsule(
                        detail: detail,
                        summary: linkSummary,
                        localeCode: localeCode
                    )
                    .frame(minHeight: 26)
                }
            }
        }
    }

    private func readerOutlineCapsule(
        summary: ReaderOutlineSummary,
        localeCode: String,
        showingHtmlBody: Bool
    ) -> some View {
        let label = ReaderOutlineL10n.pillLabel(for: summary, localeCode: localeCode)
        let helpText = ReaderOutlineL10n.string("reader_outline.pill.help", localeCode: localeCode)
        let a11yLabel = ReaderOutlineL10n.string("reader_outline.pill.accessibility", localeCode: localeCode)

        return Button {
            PlumeMotion.perform(PlumeMotion.snappy, reduceMotion: reduceMotion) {
                showReaderOutlinePopover.toggle()
            }
        } label: {
            HStack(spacing: 6) {
                Image(systemName: summary.headings.isEmpty ? "clock" : "list.bullet.indent")
                    .font(.system(size: 11, weight: .semibold))
                    .foregroundStyle(showReaderOutlinePopover ? palette.accentPrimary : palette.inkSecondary)

                Text(label)
                    .plumeFont(PlumeTypography.caption)
                    .fontWeight(.medium)
                    .monospacedDigit()
                    .foregroundStyle(showReaderOutlinePopover ? palette.accentPrimary : palette.inkSecondary)
                    .lineLimit(1)

                Image(systemName: "chevron.down")
                    .font(.system(size: 9, weight: .semibold))
                    .foregroundStyle(showReaderOutlinePopover ? palette.accentPrimary : palette.inkTertiary)
            }
            .padding(.horizontal, 10)
            .padding(.vertical, 4.5)
            .background(
                Capsule()
                    .fill(showReaderOutlinePopover ? palette.accentPrimarySoft : palette.surfaceSubtle)
            )
            .overlay(
                Capsule()
                    .strokeBorder(
                        showReaderOutlinePopover
                            ? palette.accentPrimary.opacity(palette.isDark ? 0.36 : 0.28)
                            : palette.borderSubtle,
                        lineWidth: 1
                    )
            )
        }
        .buttonStyle(PlumePressButtonStyle(pressedScale: 0.97))
        .focusEffectDisabled()
        .help(helpText)
        .accessibilityLabel("\(a11yLabel): \(label)")
        .popover(isPresented: $showReaderOutlinePopover, arrowEdge: .bottom) {
            ReaderOutlinePopoverView(
                summary: summary,
                localeCode: localeCode,
                canJumpToAnchor: showingHtmlBody && summary.hasNavigableAnchors
            ) { heading in
                showReaderOutlinePopover = false
                let nextNonce = (outlineScrollTarget?.nonce ?? 0) + 1
                outlineScrollTarget = (heading.anchorId, nextNonce)
            }
        }
    }

    private func outboundLinkInspectorCapsule(
        detail: MessageDetail,
        summary: MessageLinkAuditSummary,
        localeCode: String
    ) -> some View {
        let label = MessageLinkInspectorL10n.pillLabel(count: summary.totalCount, localeCode: localeCode)
        let helpText = MessageLinkInspectorL10n.string("link_inspector.pill.help", localeCode: localeCode)
        let a11yLabel = MessageLinkInspectorL10n.string("link_inspector.pill.accessibility", localeCode: localeCode)

        let riskDotColor: Color? = {
            if summary.highRiskCount > 0 { return palette.accentDanger }
            if summary.cautionCount > 0 { return palette.accentWarning }
            return nil
        }()

        let fgColor: Color = {
            if showLinkInspectorPopover { return palette.accentPrimary }
            if summary.highRiskCount > 0 { return palette.accentDanger }
            if summary.cautionCount > 0 { return palette.accentWarning }
            return palette.inkSecondary
        }()

        let bgColor: Color = {
            if showLinkInspectorPopover { return palette.accentPrimarySoft }
            if summary.highRiskCount > 0 { return palette.accentDangerSoft }
            if summary.cautionCount > 0 { return palette.accentWarningSoft }
            return palette.surfaceSubtle
        }()

        let borderColor: Color = {
            if showLinkInspectorPopover {
                return palette.accentPrimary.opacity(palette.isDark ? 0.36 : 0.28)
            }
            if let riskDotColor {
                return riskDotColor.opacity(palette.isDark ? 0.34 : 0.26)
            }
            return palette.borderSubtle
        }()

        return Button {
            PlumeMotion.perform(PlumeMotion.snappy, reduceMotion: reduceMotion) {
                showLinkInspectorPopover.toggle()
            }
        } label: {
            HStack(spacing: 6) {
                Image(systemName: "link")
                    .font(.system(size: 11, weight: .semibold))
                    .foregroundStyle(fgColor)

                Text(label)
                    .plumeFont(PlumeTypography.caption)
                    .fontWeight(.medium)
                    .monospacedDigit()
                    .foregroundStyle(showLinkInspectorPopover ? palette.accentPrimary : (riskDotColor ?? palette.inkSecondary))
                    .lineLimit(1)

                if let riskDotColor {
                    Circle()
                        .fill(riskDotColor)
                        .frame(width: 5.5, height: 5.5)
                }

                Image(systemName: "chevron.down")
                    .font(.system(size: 9, weight: .semibold))
                    .foregroundStyle(showLinkInspectorPopover ? palette.accentPrimary : palette.inkTertiary)
            }
            .padding(.horizontal, 10)
            .padding(.vertical, 4.5)
            .background(Capsule().fill(bgColor))
            .overlay(Capsule().strokeBorder(borderColor, lineWidth: 1))
        }
        .buttonStyle(PlumePressButtonStyle(pressedScale: 0.97))
        .focusEffectDisabled()
        .help(helpText)
        .accessibilityLabel("\(a11yLabel): \(label)")
        .popover(isPresented: $showLinkInspectorPopover, arrowEdge: .bottom) {
            MessageLinkInspectorPopoverView(
                summary: summary,
                subject: detail.summary.subject,
                localeCode: localeCode,
                store: store,
                messageId: detail.summary.id,
                senderAddress: detail.summary.from.address,
                bodyExcerpt: String(detail.textBody.prefix(2000)),
                onRequestOpenLink: { link in
                    handleInspectOpenLink(link, detail: detail)
                },
                onOpenVerificationCompose: { verifySubject, verifyBody in
                    openLinkVerificationCompose(detail: detail, subject: verifySubject, body: verifyBody)
                }
            )
        }
    }

    private func openLinkVerificationCompose(detail: MessageDetail, subject: String, body: String) {
        showLinkInspectorPopover = false
        store.prepareReply(detail: detail, replyAll: false)
        let sig = store.signatureForAccount(id: detail.summary.accountId, context: .reply)
        store.composeState.subject = subject
        store.composeState.body = ComposeSignatureHelper.applyInitialSignature(body: body, signature: sig)
        openWindow(id: "compose")
    }

    private func handleInspectOpenLink(_ link: InspectedOutboundLink, detail: MessageDetail) {
        guard let url = URL(string: link.cleanUrl) ?? URL(string: link.rawUrl) else {
            return
        }
        if link.riskLevel == .high {
            showLinkInspectorPopover = false
            if let warning = SuspiciousLinkInterceptor.evaluate(
                url: url,
                mismatchedLinks: detail.security.mismatchedLinks
            ) {
                pendingSuspiciousLink = warning
            } else if link.riskReasons.contains(.mismatchedDisplayHost) {
                pendingSuspiciousLink = SuspiciousLinkWarning(
                    url: url,
                    targetHost: link.targetHost,
                    reason: .mismatchedLink(
                        displayText: link.anchorText,
                        displayHost: link.displayHost ?? link.targetHost
                    )
                )
            } else {
                pendingSuspiciousLink = SuspiciousLinkWarning(
                    url: url,
                    targetHost: link.targetHost,
                    reason: .punycodeHost
                )
            }
            return
        }
        if let warning = SuspiciousLinkInterceptor.evaluate(
            url: url,
            mismatchedLinks: detail.security.mismatchedLinks
        ) {
            showLinkInspectorPopover = false
            pendingSuspiciousLink = warning
            return
        }
        NSWorkspace.shared.open(url)
    }
}
