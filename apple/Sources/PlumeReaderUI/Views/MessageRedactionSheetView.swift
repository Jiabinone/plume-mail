import AppKit
import PlumeModels
import PlumeAppCore
import PlumeReaderKit
import SwiftUI
import UniformTypeIdentifiers

package struct MessageRedactionSheetView: View {
    @Bindable package var store: AppStore
    package let detail: MessageDetail
    package let openComposeWindow: () -> Void

    @Environment(\.dismiss) private var dismiss
    @Environment(\.plumePalette) private var palette
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    @State private var report: MessageRedactionReport
    @State private var selectedStyle: RedactionStyle = .labeledTag
    @State private var showOriginalHighlighted: Bool = false
    @State private var disabledCategories: Set<RedactionCategory> = []
    @State private var excludedFindingIds: Set<String> = []
    @State private var isFindingsExpanded: Bool = true
    @State private var inlineFeedback: String? = nil
    @State private var feedbackResetTask: Task<Void, Never>? = nil

    package init(
        store: AppStore,
        detail: MessageDetail,
        openComposeWindow: @escaping () -> Void
    ) {
        self.store = store
        self.detail = detail
        self.openComposeWindow = openComposeWindow
        self._report = State(initialValue: MessageRedactionEngine.scan(detail: detail))
    }

    private var localeCode: String { store.effectiveLocaleCode }

    private var activeCount: Int {
        report.activeFindings(
            disabledCategories: disabledCategories,
            excludedFindingIds: excludedFindingIds
        ).count
    }

    private var orderedCategories: [RedactionCategory] {
        let counts = report.countByCategory
        return RedactionCategory.allCases.sorted { lhs, rhs in
            let lc = counts[lhs, default: 0]
            let rc = counts[rhs, default: 0]
            if (lc > 0) != (rc > 0) {
                return lc > 0
            }
            return lhs.priority > rhs.priority
        }
    }

    package var body: some View {
        VStack(spacing: 0) {
            headerBar

            hairlineDivider

            controlsStrip

            hairlineDivider

            ScrollView {
                VStack(alignment: .leading, spacing: PlumeMetrics.space3) {
                    if report.totalCount == 0 {
                        cleanStateBanner
                    }

                    previewCard

                    if !report.allFindings.isEmpty {
                        findingsChecklistCard
                    }
                }
                .padding(PlumeMetrics.space4)
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .background(palette.canvasDetail)

            hairlineDivider

            footerBar
        }
        .frame(width: 720, height: 600)
        .background(palette.canvasDetail)
        .onDisappear {
            feedbackResetTask?.cancel()
            feedbackResetTask = nil
        }
    }

    // MARK: - Header

    private var headerBar: some View {
        HStack(spacing: PlumeMetrics.space3) {
            ZStack {
                PlumeMetrics.roundedShape(PlumeMetrics.radiusSm + 1)
                    .fill(palette.accentPrimarySoft)
                PlumeMetrics.roundedShape(PlumeMetrics.radiusSm + 1)
                    .strokeBorder(
                        palette.accentPrimary.opacity(palette.isDark ? 0.36 : 0.22),
                        lineWidth: 1
                    )
                Image(systemName: "checkmark.shield.fill")
                    .font(.system(size: 13.5, weight: .semibold))
                    .foregroundStyle(palette.accentPrimary)
            }
            .frame(width: 30, height: 30)

            VStack(alignment: .leading, spacing: 2) {
                Text(MessageRedactionL10n.string("redaction.sheet.title", localeCode: localeCode))
                    .plumeFont(PlumeTypography.cardTitle)
                    .foregroundStyle(palette.inkPrimary)
                Text(MessageRedactionL10n.string("redaction.sheet.subtitle", localeCode: localeCode))
                    .plumeFont(PlumeTypography.caption)
                    .foregroundStyle(palette.inkSecondary)
                    .lineLimit(1)
            }

            Spacer(minLength: PlumeMetrics.space2)

            summaryBadge

            Button {
                dismiss()
            } label: {
                Text(MessageRedactionL10n.string("redaction.sheet.close", localeCode: localeCode))
                    .plumeFont(PlumeTypography.caption)
                    .fontWeight(.medium)
                    .foregroundStyle(palette.inkPrimary)
                    .padding(.horizontal, 12)
                    .padding(.vertical, 5)
                    .background(
                        PlumeMetrics.roundedShape(PlumeMetrics.radiusSm)
                            .fill(palette.surfaceCard)
                    )
                    .overlay(
                        PlumeMetrics.roundedShape(PlumeMetrics.radiusSm)
                            .strokeBorder(palette.borderSubtle, lineWidth: 1)
                    )
            }
            .buttonStyle(PlumePressButtonStyle())
            .keyboardShortcut(.escape, modifiers: [])
        }
        .padding(.horizontal, PlumeMetrics.space4)
        .padding(.vertical, PlumeMetrics.space3)
        .background(palette.canvasDetail)
    }

    private var summaryBadge: some View {
        let isClean = report.totalCount == 0
        let tint = isClean ? palette.accentSuccess : palette.accentPrimary
        let softBg = isClean ? palette.accentSuccessSoft : palette.accentPrimarySoft
        let label = isClean
            ? MessageRedactionL10n.string("redaction.summary.clean_title", localeCode: localeCode)
            : MessageRedactionL10n.format(
                "redaction.summary.detected_and_active",
                localeCode: localeCode,
                Int64(report.totalCount),
                Int64(activeCount)
            )

        return HStack(spacing: 5) {
            Image(systemName: isClean ? "checkmark.circle.fill" : "eye.slash.fill")
                .font(.system(size: 10.5, weight: .semibold))
            Text(label)
                .plumeFont(PlumeTypography.badgeCount)
                .lineLimit(1)
        }
        .foregroundStyle(tint)
        .padding(.horizontal, 9)
        .padding(.vertical, 4)
        .background(Capsule().fill(softBg))
        .overlay(Capsule().strokeBorder(tint.opacity(0.28), lineWidth: 1))
        .fixedSize(horizontal: true, vertical: false)
    }

    // MARK: - Controls Strip

    private var controlsStrip: some View {
        VStack(alignment: .leading, spacing: PlumeMetrics.space2) {
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 6) {
                    ForEach(orderedCategories) { category in
                        categoryTogglePill(category)
                    }
                }
                .padding(.vertical, 1)
            }

            HStack(spacing: PlumeMetrics.space3) {
                HStack(spacing: 6) {
                    Text(MessageRedactionL10n.string("redaction.style.label", localeCode: localeCode))
                        .plumeFont(PlumeTypography.caption)
                        .foregroundStyle(palette.inkSecondary)

                    Picker("", selection: $selectedStyle) {
                        ForEach(RedactionStyle.allCases) { style in
                            Text(style.localizedTitle(localeCode: localeCode))
                                .tag(style)
                        }
                    }
                    .pickerStyle(.segmented)
                    .labelsHidden()
                    .frame(maxWidth: 250)
                }

                Spacer(minLength: PlumeMetrics.space2)

                Picker("", selection: $showOriginalHighlighted) {
                    Text(MessageRedactionL10n.string("redaction.preview_mode.redacted", localeCode: localeCode))
                        .tag(false)
                    Text(MessageRedactionL10n.string("redaction.preview_mode.original", localeCode: localeCode))
                        .tag(true)
                }
                .pickerStyle(.segmented)
                .labelsHidden()
                .frame(maxWidth: 240)
            }
        }
        .padding(.horizontal, PlumeMetrics.space4)
        .padding(.vertical, PlumeMetrics.space2 + 2)
        .background(palette.surfaceSubtle.opacity(palette.isDark ? 0.45 : 0.65))
    }

    private func categoryTogglePill(_ category: RedactionCategory) -> some View {
        let count = report.countByCategory[category, default: 0]
        let isEnabled = !disabledCategories.contains(category)
        let hasMatches = count > 0
        let isActive = hasMatches && isEnabled

        return Button {
            guard hasMatches else { return }
            PlumeMotion.perform(PlumeMotion.snappy, reduceMotion: reduceMotion) {
                if disabledCategories.contains(category) {
                    disabledCategories.remove(category)
                } else {
                    disabledCategories.insert(category)
                }
            }
        } label: {
            HStack(spacing: 5) {
                Image(systemName: category.systemImage)
                    .font(.system(size: 10, weight: .semibold))
                Text(category.localizedTitle(localeCode: localeCode))
                    .plumeFont(PlumeTypography.caption)
                    .fontWeight(isActive ? .semibold : .medium)
                    .lineLimit(1)
                if hasMatches {
                    Text("\(count)")
                        .plumeFont(PlumeTypography.badgeCount)
                        .padding(.horizontal, 5)
                        .padding(.vertical, 1)
                        .background(
                            Capsule().fill(
                                isActive
                                    ? palette.accentPrimary.opacity(palette.isDark ? 0.25 : 0.16)
                                    : palette.surfaceHover
                            )
                        )
                }
            }
            .foregroundStyle(
                !hasMatches
                    ? palette.inkTertiary.opacity(0.65)
                    : (isActive ? palette.accentPrimary : palette.inkSecondary)
            )
            .padding(.horizontal, 9)
            .padding(.vertical, 4.5)
            .background(
                Capsule().fill(
                    isActive
                        ? palette.accentPrimarySoft
                        : palette.surfaceCard
                )
            )
            .overlay(
                Capsule().strokeBorder(
                    isActive
                        ? palette.accentPrimary.opacity(0.38)
                        : palette.borderSubtle,
                    lineWidth: 1
                )
            )
        }
        .buttonStyle(PlumePressButtonStyle())
        .disabled(!hasMatches)
        .opacity(hasMatches ? 1 : 0.72)
    }

    // MARK: - Clean State & Preview

    private var cleanStateBanner: some View {
        PlumeGlassCard(
            cornerRadius: PlumeMetrics.radiusMd,
            padding: EdgeInsets(top: 10, leading: 14, bottom: 10, trailing: 14),
            elevation: .flat,
            accentBarColor: palette.accentSuccess,
            tint: palette.accentSuccess
        ) {
            HStack(spacing: PlumeMetrics.space2 + 2) {
                Image(systemName: "checkmark.seal.fill")
                    .font(.system(size: 15, weight: .semibold))
                    .foregroundStyle(palette.accentSuccess)
                VStack(alignment: .leading, spacing: 2) {
                    Text(MessageRedactionL10n.string("redaction.summary.clean_title", localeCode: localeCode))
                        .plumeFont(PlumeTypography.callout)
                        .fontWeight(.semibold)
                        .foregroundStyle(palette.inkPrimary)
                    Text(MessageRedactionL10n.string("redaction.summary.clean_subtitle", localeCode: localeCode))
                        .plumeFont(PlumeTypography.caption)
                        .foregroundStyle(palette.inkSecondary)
                }
                Spacer(minLength: 0)
            }
        }
    }

    private var previewCard: some View {
        PlumeGlassCard(
            cornerRadius: PlumeMetrics.radiusMd,
            padding: EdgeInsets(top: 14, leading: 16, bottom: 14, trailing: 16),
            elevation: .card
        ) {
            VStack(alignment: .leading, spacing: PlumeMetrics.space3) {
                VStack(alignment: .leading, spacing: 4) {
                    Text(MessageRedactionL10n.string("redaction.preview.subject_label", localeCode: localeCode).uppercased())
                        .plumeFont(PlumeTypography.sectionHeader)
                        .foregroundStyle(palette.inkTertiary)

                    Text(
                        attributedPreview(
                            text: report.subject.isEmpty ? store.l("common.no_subject") : report.subject,
                            findings: report.subject.isEmpty ? [] : report.subjectFindings,
                            baseFont: .system(size: 14, weight: .semibold)
                        )
                    )
                    .textSelection(.enabled)
                    .frame(maxWidth: .infinity, alignment: .leading)
                }

                hairlineDivider

                VStack(alignment: .leading, spacing: 6) {
                    Text(MessageRedactionL10n.string("redaction.preview.body_label", localeCode: localeCode).uppercased())
                        .plumeFont(PlumeTypography.sectionHeader)
                        .foregroundStyle(palette.inkTertiary)

                    Text(
                        attributedPreview(
                            text: report.body,
                            findings: report.bodyFindings,
                            baseFont: .system(size: 12.5, design: .monospaced)
                        )
                    )
                    .lineSpacing(4)
                    .textSelection(.enabled)
                    .frame(maxWidth: .infinity, alignment: .leading)
                }
            }
        }
    }

    private func attributedPreview(
        text: String,
        findings: [RedactionFinding],
        baseFont: Font
    ) -> AttributedString {
        let segments = MessageRedactionEngine.buildPreviewSegments(
            text: text,
            findings: findings,
            disabledCategories: disabledCategories,
            excludedFindingIds: excludedFindingIds,
            style: selectedStyle,
            showOriginalHighlighted: showOriginalHighlighted
        )
        var result = AttributedString()
        for segment in segments {
            var attr = AttributedString(segment.text)
            attr.font = baseFont
            if let _ = segment.finding {
                if showOriginalHighlighted {
                    if segment.isRedacted {
                        attr.foregroundColor = palette.accentWarning
                        attr.backgroundColor = palette.accentWarningSoft
                    } else {
                        attr.foregroundColor = palette.inkSecondary
                        attr.backgroundColor = palette.surfaceHover
                    }
                } else if segment.isRedacted {
                    attr.font = .system(size: 12, weight: .semibold, design: .monospaced)
                    attr.foregroundColor = palette.accentPrimary
                    attr.backgroundColor = palette.accentPrimarySoft
                } else {
                    attr.foregroundColor = palette.inkPrimary
                }
            } else {
                attr.foregroundColor = palette.inkPrimary
            }
            result.append(attr)
        }
        return result
    }

    // MARK: - Findings Checklist

    private var findingsChecklistCard: some View {
        let hasOverrides = !disabledCategories.isEmpty || !excludedFindingIds.isEmpty

        return PlumeGlassCard(
            cornerRadius: PlumeMetrics.radiusMd,
            padding: EdgeInsets(top: 10, leading: 14, bottom: 10, trailing: 14),
            elevation: .flat
        ) {
            VStack(alignment: .leading, spacing: PlumeMetrics.space2) {
                HStack(spacing: PlumeMetrics.space2) {
                    Button {
                        PlumeMotion.perform(PlumeMotion.snappy, reduceMotion: reduceMotion) {
                            isFindingsExpanded.toggle()
                        }
                    } label: {
                        HStack(spacing: 6) {
                            Image(systemName: isFindingsExpanded ? "chevron.down" : "chevron.right")
                                .font(.system(size: 10, weight: .semibold))
                                .foregroundStyle(palette.inkTertiary)
                            Text(MessageRedactionL10n.string("redaction.findings.title", localeCode: localeCode))
                                .plumeFont(PlumeTypography.callout)
                                .fontWeight(.semibold)
                                .foregroundStyle(palette.inkPrimary)
                            Text(
                                MessageRedactionL10n.format(
                                    "redaction.findings.count",
                                    localeCode: localeCode,
                                    Int64(activeCount),
                                    Int64(report.totalCount)
                                )
                            )
                            .plumeFont(PlumeTypography.timestamp)
                            .foregroundStyle(palette.inkSecondary)
                        }
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .focusEffectDisabled()

                    Spacer()

                    if hasOverrides {
                        PlumeSubtlePillButton(
                            title: MessageRedactionL10n.string("redaction.findings.reset_all", localeCode: localeCode),
                            systemImage: "arrow.counterclockwise"
                        ) {
                            PlumeMotion.perform(PlumeMotion.snappy, reduceMotion: reduceMotion) {
                                disabledCategories.removeAll()
                                excludedFindingIds.removeAll()
                            }
                        }
                    }
                }

                if isFindingsExpanded {
                    VStack(spacing: 6) {
                        ForEach(report.allFindings) { finding in
                            findingRow(finding)
                        }
                    }
                }
            }
        }
    }

    private func findingRow(_ finding: RedactionFinding) -> some View {
        let isCategoryDisabled = disabledCategories.contains(finding.category)
        let isExcluded = excludedFindingIds.contains(finding.id)
        let isActive = !isCategoryDisabled && !isExcluded

        return HStack(spacing: PlumeMetrics.space2) {
            Button {
                guard !isCategoryDisabled else { return }
                PlumeMotion.perform(PlumeMotion.snappy, reduceMotion: reduceMotion) {
                    if excludedFindingIds.contains(finding.id) {
                        excludedFindingIds.remove(finding.id)
                    } else {
                        excludedFindingIds.insert(finding.id)
                    }
                }
            } label: {
                Image(systemName: isActive ? "checkmark.square.fill" : "square")
                    .font(.system(size: 13.5, weight: .medium))
                    .foregroundStyle(
                        isCategoryDisabled
                            ? palette.inkTertiary.opacity(0.5)
                            : (isActive ? palette.accentPrimary : palette.inkTertiary)
                    )
            }
            .buttonStyle(.plain)
            .focusEffectDisabled()
            .disabled(isCategoryDisabled)

            Text(finding.category.localizedTitle(localeCode: localeCode))
                .plumeFont(PlumeTypography.timestamp)
                .fontWeight(.medium)
                .foregroundStyle(isActive ? palette.accentPrimary : palette.inkSecondary)
                .padding(.horizontal, 6)
                .padding(.vertical, 2)
                .background(
                    PlumeMetrics.roundedShape(PlumeMetrics.radiusXs)
                        .fill(isActive ? palette.accentPrimarySoft : palette.surfaceSubtle)
                )

            Text(
                MessageRedactionL10n.string(
                    finding.target == .subject
                        ? "redaction.findings.location_subject"
                        : "redaction.findings.location_body",
                    localeCode: localeCode
                )
            )
            .plumeFont(PlumeTypography.timestamp)
            .foregroundStyle(palette.inkTertiary)

            Text(finding.matchedText)
                .font(.system(size: 11.5, design: .monospaced))
                .foregroundStyle(isActive ? palette.inkSecondary : palette.inkPrimary)
                .lineLimit(1)
                .truncationMode(.middle)

            Spacer(minLength: PlumeMetrics.space2)

            if isCategoryDisabled {
                Text(MessageRedactionL10n.string("redaction.findings.category_disabled", localeCode: localeCode))
                    .plumeFont(PlumeTypography.timestamp)
                    .foregroundStyle(palette.inkTertiary)
            } else if isActive {
                Image(systemName: "arrow.right")
                    .font(.system(size: 9.5, weight: .semibold))
                    .foregroundStyle(palette.inkTertiary)
                Text(finding.maskedReplacement(style: selectedStyle))
                    .font(.system(size: 11, weight: .semibold, design: .monospaced))
                    .foregroundStyle(palette.accentPrimary)
                    .lineLimit(1)
            }
        }
        .padding(.horizontal, 8)
        .padding(.vertical, 5)
        .background(
            PlumeMetrics.roundedShape(PlumeMetrics.radiusSm)
                .fill(palette.surfaceSubtle.opacity(palette.isDark ? 0.45 : 0.7))
        )
        .opacity(isCategoryDisabled ? 0.65 : 1)
    }

    // MARK: - Footer Bar

    private var footerBar: some View {
        HStack(spacing: PlumeMetrics.space2) {
            if let inlineFeedback, !inlineFeedback.isEmpty {
                HStack(spacing: 5) {
                    Image(systemName: "checkmark.circle.fill")
                        .font(.system(size: 11.5, weight: .semibold))
                        .foregroundStyle(palette.accentSuccess)
                    Text(inlineFeedback)
                        .plumeFont(PlumeTypography.caption)
                        .foregroundStyle(palette.inkSecondary)
                        .lineLimit(1)
                }
                .transition(.opacity)
            }

            Spacer(minLength: PlumeMetrics.space2)

            PlumeSubtlePillButton(
                title: MessageRedactionL10n.string("redaction.action.copy_markdown", localeCode: localeCode),
                systemImage: "doc.on.doc"
            ) {
                copyRedactedMarkdown()
            }

            PlumeSubtlePillButton(
                title: MessageRedactionL10n.string("redaction.action.export_markdown", localeCode: localeCode),
                systemImage: "square.and.arrow.down"
            ) {
                Task { await exportRedactedMarkdown() }
            }

            PlumeSubtlePillButton(
                title: MessageRedactionL10n.string("redaction.action.safe_forward", localeCode: localeCode),
                systemImage: "arrowshape.turn.up.right.fill",
                prominentTint: palette.accentPrimary,
                horizontalPadding: 12
            ) {
                performSafeForward()
            }
        }
        .padding(.horizontal, PlumeMetrics.space4)
        .padding(.vertical, PlumeMetrics.space3)
        .background(palette.canvasDetail)
    }

    private var hairlineDivider: some View {
        Rectangle()
            .fill(palette.borderSubtle)
            .frame(height: 1)
    }

    // MARK: - Actions

    private func buildRedactedMarkdown() -> String {
        MessageRedactionEngine.renderRedactedMarkdown(
            detail: detail,
            report: report,
            disabledCategories: disabledCategories,
            excludedFindingIds: excludedFindingIds,
            style: selectedStyle,
            labels: detail.summary.labels.map(\.name),
            localeCode: localeCode
        )
    }

    private func copyRedactedMarkdown() {
        let markdown = buildRedactedMarkdown()
        NSPasteboard.general.clearContents()
        NSPasteboard.general.setString(markdown, forType: .string)
        let message = MessageRedactionL10n.string("redaction.toast.copied_markdown", localeCode: localeCode)
        showInlineFeedback(message)
        store.showActionToast(message)
    }

    private func exportRedactedMarkdown() async {
        let markdown = buildRedactedMarkdown()
        let redactedSubject = MessageRedactionEngine.applyRedaction(
            to: report.subject,
            findings: report.subjectFindings,
            disabledCategories: disabledCategories,
            excludedFindingIds: excludedFindingIds,
            style: selectedStyle
        )
        let baseName = redactedSubject.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
            ? "message-redacted"
            : "\(redactedSubject)-redacted"
        let suggestedFilename = MessageExportHelper.sanitizeFilename(
            subject: baseName,
            extension: "md"
        )

        let panel = NSSavePanel()
        panel.nameFieldStringValue = suggestedFilename
        panel.allowedContentTypes = [UTType(filenameExtension: "md") ?? .plainText]
        panel.canCreateDirectories = true
        panel.isExtensionHidden = false

        let response: NSApplication.ModalResponse
        if let window = NSApp.keyWindow ?? NSApp.mainWindow {
            response = await panel.beginSheetModal(for: window)
        } else {
            response = await panel.begin()
        }
        guard response == .OK, let url = panel.url else { return }

        do {
            try Data(markdown.utf8).write(to: url, options: .atomic)
            let message = MessageRedactionL10n.format(
                "redaction.toast.saved_markdown",
                localeCode: localeCode,
                url.lastPathComponent
            )
            showInlineFeedback(message)
            store.showActionToast(message)
        } catch {
            let errMessage = MessageRedactionL10n.format(
                "redaction.toast.export_failed",
                localeCode: localeCode,
                error.localizedDescription
            )
            showInlineFeedback(errMessage)
            store.showActionToast(errMessage)
        }
    }

    private func performSafeForward() {
        let forward = MessageRedactionEngine.renderSafeForward(
            detail: detail,
            report: report,
            disabledCategories: disabledCategories,
            excludedFindingIds: excludedFindingIds,
            style: selectedStyle,
            localeCode: localeCode
        )
        store.prepareForward(detail: detail)
        store.composeState.subject = forward.subject
        store.composeState.body = ComposeSignatureHelper.applyInitialSignature(
            body: forward.body,
            signature: store.signatureForAccount(id: detail.summary.accountId)
        )
        dismiss()
        openComposeWindow()
        store.showActionToast(
            MessageRedactionL10n.string("redaction.toast.safe_forward_ready", localeCode: localeCode)
        )
    }

    private func showInlineFeedback(_ text: String) {
        feedbackResetTask?.cancel()
        PlumeMotion.perform(PlumeMotion.snappy, reduceMotion: reduceMotion) {
            inlineFeedback = text
        }
        feedbackResetTask = Task { @MainActor in
            try? await Task.sleep(for: .seconds(3))
            guard !Task.isCancelled else { return }
            PlumeMotion.perform(PlumeMotion.snappy, reduceMotion: reduceMotion) {
                inlineFeedback = nil
            }
        }
    }
}
