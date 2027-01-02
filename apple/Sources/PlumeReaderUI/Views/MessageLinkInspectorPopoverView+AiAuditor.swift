import PlumeAppCore
import PlumeModels
import PlumeReaderKit
import SwiftUI

/// Extension adding the inline AI Link Clearance trigger pill, compact drawer strip,
/// and full bilingual audit & sender verification studio sheet to `MessageLinkInspectorPopoverView`.
extension MessageLinkInspectorPopoverView {
    var isAiAuditorDemoActive: Bool {
        (store?.isDemoMode ?? false)
            || (store?.launchDemoMode ?? false)
            || CommandLine.arguments.contains("--demo")
    }

    var localBaselineAiReport: LinkAuditBilingualReport {
        LinkInspectorAiEngine.buildLocalBaselineReport(
            summary: summary,
            subject: subject,
            senderAddress: senderAddress,
            bodyExcerpt: bodyExcerpt,
            localeCode: localeCode,
            isDemo: isAiAuditorDemoActive
        )
    }

    var aiAuditorTriggerPill: some View {
        let active = showAiAuditorDrawer
        return Button {
            PlumeMotion.perform(PlumeMotion.snappy, reduceMotion: reduceMotion) {
                showAiAuditorDrawer.toggle()
            }
        } label: {
            HStack(spacing: 4) {
                Image(systemName: "sparkles")
                    .font(.system(size: 10, weight: .semibold))
                Text(LinkInspectorAiL10n.string("link_ai.pill.title", localeCode: localeCode))
                    .plumeFont(PlumeTypography.timestamp)
                    .fontWeight(.semibold)
                    .lineLimit(1)
            }
            .foregroundStyle(active ? palette.inkOnAccent : palette.accentAi)
            .padding(.horizontal, 8.5)
            .padding(.vertical, 5)
            .background(Capsule().fill(active ? palette.accentAi : palette.accentAiSoft))
            .overlay(Capsule().strokeBorder(palette.accentAi.opacity(palette.isDark ? 0.36 : 0.25), lineWidth: 1))
        }
        .buttonStyle(PlumePressButtonStyle(pressedScale: 0.97))
        .focusEffectDisabled()
        .help(LinkInspectorAiL10n.string("link_ai.pill.help", localeCode: localeCode))
    }

    @ViewBuilder
    var aiAuditorInlineDrawer: some View {
        if showAiAuditorDrawer {
            LinkInspectorAiDrawerView(
                report: localBaselineAiReport,
                localeCode: localeCode,
                onOpenStudio: { showAiAuditorSheet = true },
                onCollapse: {
                    PlumeMotion.perform(PlumeMotion.snappy, reduceMotion: reduceMotion) {
                        showAiAuditorDrawer = false
                    }
                }
            )
            .transition(PlumeMotion.revealTransition(edge: .top, reduceMotion: reduceMotion))
        }
    }

    var aiAuditorSheetContent: some View {
        LinkInspectorAiAuditSheetView(
            summary: summary,
            subject: subject,
            senderAddress: senderAddress,
            bodyExcerpt: bodyExcerpt,
            messageId: messageId,
            localeCode: localeCode,
            store: store,
            onOpenVerificationCompose: onOpenVerificationCompose
        )
    }
}

/// Per-link forensic audit card rendered inside `LinkInspectorAiAuditSheetView`.
package struct LinkAuditItemCardView: View {
    package let item: LinkAiItemAudit
    package let localeCode: String
    package let bilingualMode: Bool
    package let isUnlocked: Bool
    package let copiedTag: String?
    package let onUnlockRiskyCopy: () -> Void
    package let onCopyValue: (_ value: String, _ tag: String) -> Void

    @Environment(\.plumePalette) private var palette

    private func s(_ key: String) -> String {
        LinkInspectorAiL10n.string(key, localeCode: localeCode)
    }

    private var verdictAccent: Color {
        switch item.verdict {
        case .safe: palette.accentSuccess
        case .verifyFirst: palette.accentWarning
        case .suspicious, .doNotClick: palette.accentDanger
        }
    }

    private var verdictSoft: Color {
        switch item.verdict {
        case .safe: palette.accentSuccessSoft
        case .verifyFirst: palette.accentWarningSoft
        case .suspicious, .doNotClick: palette.accentDangerSoft
        }
    }

    package var body: some View {
        let shape = PlumeMetrics.roundedShape(PlumeMetrics.radiusMd)
        let displayUrl = item.verdict.shouldDefangByDefault ? item.defangedUrl : item.cleanUrl

        VStack(alignment: .leading, spacing: 8) {
            headerRow
            HStack(spacing: 6) {
                Text("\(s("link_ai.card.target_label")):")
                    .font(.system(size: 10.5, weight: .semibold))
                    .foregroundStyle(palette.inkTertiary)
                Text(displayUrl)
                    .font(.system(size: 10.5, design: .monospaced))
                    .foregroundStyle(item.verdict.shouldDefangByDefault ? palette.accentDanger : palette.inkSecondary)
                    .lineLimit(1)
                    .truncationMode(.middle)
                    .textSelection(.enabled)
            }

            if !item.sensitiveActionPaths.isEmpty || !item.nestedRedirectHosts.isEmpty {
                HStack(spacing: 6) {
                    ForEach(item.sensitiveActionPaths, id: \.self) { path in
                        chip(LinkInspectorAiL10n.format("link_ai.card.sensitive_path_badge", localeCode: localeCode, path), fg: palette.accentWarning, bg: palette.accentWarningSoft)
                    }
                    ForEach(item.nestedRedirectHosts, id: \.self) { host in
                        chip(LinkInspectorAiL10n.format("link_ai.card.nested_redirect_badge", localeCode: localeCode, LinkInspectorAiEngine.defangHost(host)), fg: palette.accentDanger, bg: palette.accentDangerSoft)
                    }
                }
            }

            VStack(alignment: .leading, spacing: 4) {
                infoRow(label: s("link_ai.card.intent_label"), text: item.destinationIntentSummary)
                if bilingualMode, let counterpart = item.bilingualCounterpartIntent, !counterpart.isEmpty {
                    infoRow(label: s("link_ai.card.bilingual_counterpart"), text: counterpart, muted: true)
                }
                infoRow(label: s("link_ai.card.alignment_label"), text: item.anchorTargetAlignmentNote)
                infoRow(label: s("link_ai.card.params_label"), text: item.paramPrivacyExplanation)
            }

            if !item.paramFindings.isEmpty {
                paramFindingsList
            }

            HStack(alignment: .top, spacing: 6) {
                Image(systemName: "checkmark.seal.fill")
                    .font(.system(size: 11))
                    .foregroundStyle(palette.accentSuccess)
                    .padding(.top, 1)
                Text("\(s("link_ai.card.safe_action_label")): \(item.safeAlternativeAction)")
                    .font(.system(size: 11, weight: .medium))
                    .foregroundStyle(palette.inkPrimary)
                    .fixedSize(horizontal: false, vertical: true)
            }
            .padding(8)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm).fill(palette.accentSuccessSoft.opacity(0.45)))

            if item.verdict == .doNotClick && !isUnlocked {
                Text(s("link_ai.guard.do_not_click_note"))
                    .font(.system(size: 10))
                    .foregroundStyle(palette.accentDanger)
            }
        }
        .padding(12)
        .background(shape.fill(palette.surfaceCard))
        .overlay(shape.strokeBorder(item.verdict == .doNotClick ? verdictAccent.opacity(0.32) : palette.borderSubtle, lineWidth: 1))
    }

    private var headerRow: some View {
        HStack(alignment: .center, spacing: 6) {
            HStack(spacing: 4) {
                Image(systemName: item.verdict.systemImage).font(.system(size: 10, weight: .semibold))
                Text(item.verdict.localizedTitle(localeCode: localeCode)).font(.system(size: 10.5, weight: .semibold))
            }
            .foregroundStyle(verdictAccent)
            .padding(.horizontal, 7)
            .padding(.vertical, 3)
            .background(Capsule().fill(verdictSoft))

            Text(item.anchorText)
                .font(.system(size: 12, weight: .semibold))
                .foregroundStyle(palette.inkPrimary)
                .lineLimit(1)

            if item.senderDomainMismatch {
                chip(s("link_ai.card.sender_mismatch"), fg: palette.accentWarning, bg: palette.accentWarningSoft)
            }
            if item.verdict.shouldDefangByDefault {
                chip(s("link_ai.card.defanged_tag"), fg: palette.accentDanger, bg: palette.accentDangerSoft)
            }

            Spacer(minLength: 4)

            Button {
                onCopyValue(item.defangedUrl, "defang:\(item.linkId)")
            } label: {
                let isCopied = copiedTag == "defang:\(item.linkId)"
                Label(s(isCopied ? "link_ai.card.copied" : "link_ai.card.copy_defanged"), systemImage: isCopied ? "checkmark" : "shield")
                    .font(.system(size: 10.5, weight: .medium))
            }
            .buttonStyle(SettingsActionButtonStyle(variant: .secondary, compact: true))

            if item.verdict == .doNotClick && !isUnlocked {
                Button(action: onUnlockRiskyCopy) {
                    Label(s("link_ai.guard.unlock_copy"), systemImage: "lock.open")
                        .font(.system(size: 10.5, weight: .medium))
                }
                .buttonStyle(SettingsActionButtonStyle(variant: .destructive, compact: true))
            } else {
                Button {
                    onCopyValue(item.cleanUrl, "clean:\(item.linkId)")
                } label: {
                    let isCopied = copiedTag == "clean:\(item.linkId)"
                    Label(
                        s(isCopied ? "link_ai.card.copied" : (item.verdict == .doNotClick ? "link_ai.guard.confirm_copy" : "link_ai.card.copy_clean")),
                        systemImage: isCopied ? "checkmark" : "doc.on.doc"
                    )
                    .font(.system(size: 10.5, weight: .medium))
                }
                .buttonStyle(SettingsActionButtonStyle(variant: item.verdict == .doNotClick ? .destructive : .secondary, compact: true))
            }
        }
    }

    private var paramFindingsList: some View {
        VStack(alignment: .leading, spacing: 4) {
            ForEach(item.paramFindings.prefix(6)) { finding in
                let isRisky = finding.exposureKind == .sessionOrAuthToken || finding.exposureKind == .nestedRedirect
                HStack(spacing: 6) {
                    chip(
                        finding.exposureKind.localizedTitle(localeCode: localeCode),
                        fg: isRisky ? palette.accentDanger : palette.accentPrimary,
                        bg: isRisky ? palette.accentDangerSoft : palette.accentPrimarySoft
                    )
                    Text("\(finding.paramName)=\(finding.maskedValuePreview)")
                        .font(.system(size: 10, weight: .semibold, design: .monospaced))
                        .foregroundStyle(palette.inkPrimary)
                        .lineLimit(1)
                    Text(finding.explanation)
                        .font(.system(size: 10.5))
                        .foregroundStyle(palette.inkSecondary)
                        .lineLimit(1)
                        .truncationMode(.tail)
                }
            }
        }
        .padding(7)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(PlumeMetrics.roundedShape(PlumeMetrics.radiusSm).fill(palette.surfaceSubtle.opacity(0.6)))
    }

    private func infoRow(label: String, text: String, muted: Bool = false) -> some View {
        HStack(alignment: .top, spacing: 6) {
            Text(label)
                .font(.system(size: 10.5, weight: .semibold))
                .foregroundStyle(palette.inkTertiary)
                .frame(width: 118, alignment: .leading)
            Text(text)
                .font(.system(size: 11))
                .foregroundStyle(muted ? palette.inkSecondary : palette.inkPrimary)
                .fixedSize(horizontal: false, vertical: true)
        }
    }

    private func chip(_ text: String, fg: Color, bg: Color) -> some View {
        Text(text)
            .font(.system(size: 10, weight: .semibold))
            .foregroundStyle(fg)
            .padding(.horizontal, 6)
            .padding(.vertical, 2)
            .background(PlumeMetrics.roundedShape(PlumeMetrics.radiusXs).fill(bg))
            .fixedSize(horizontal: true, vertical: false)
    }
}
