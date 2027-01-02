import AppKit
import PlumeAppCore
import PlumeAttachmentsKit
import PlumeClient
import PlumeModels
import SwiftUI

extension AttachmentVersionDiffSheetView {
    // MARK: - AI Redline Header Button & Drawer Mount

    var aiRedlineHeaderButton: some View {
        Button { toggleAiRedlineDrawer() } label: {
            HStack(spacing: 5) {
                Image(systemName: "sparkles")
                    .font(.system(size: 11, weight: .semibold))
                Text(aiL("diff_ai.header.toggle"))
                    .plumeFont(PlumeTypography.caption)
                    .fontWeight(.semibold)
                    .lineLimit(1)
            }
            .foregroundStyle(showAiRedlineDrawer ? palette.inkOnAccent : palette.accentAi)
            .padding(.horizontal, 10)
            .padding(.vertical, 5)
            .background(
                PlumeMetrics.roundedShape(PlumeMetrics.radiusSm + 1)
                    .fill(showAiRedlineDrawer ? palette.accentAi : palette.accentAiSoft)
            )
            .overlay(
                PlumeMetrics.roundedShape(PlumeMetrics.radiusSm + 1)
                    .strokeBorder(palette.accentAi.opacity(palette.isDark ? 0.38 : 0.24), lineWidth: 1)
            )
        }
        .buttonStyle(PlumePressButtonStyle())
        .focusEffectDisabled()
        .fixedSize(horizontal: true, vertical: false)
        .disabled(currentReport == nil)
        .opacity(currentReport == nil ? 0.55 : 1)
        .help(aiL("diff_ai.header.toggle_help"))
    }

    var aiRedlineDrawerMount: some View {
        AttachmentDiffAiRedlineDrawerView(
            store: store,
            report: aiRedlineReport,
            isLoading: isRunningAiRedline,
            isFromCache: aiRedlineFromCache,
            errorMessage: aiRedlineError,
            targetLanguage: $aiTargetLanguage,
            onRefresh: { runAiRedlineAnalysis(forceRefresh: true) },
            onCopyMarkdown: { copyBilingualRedlineMarkdown() },
            onOpenSignOff: { showAiSignOffSheet = true },
            onJumpToChange: { jumpToSemanticChange($0) },
            onCollapse: {
                PlumeMotion.perform(PlumeMotion.snappy, reduceMotion: reduceMotion) {
                    showAiRedlineDrawer = false
                }
            },
            onOpenAiSettings: {
                store.selectedSettingsTab = .ai
                dismiss()
                openSettings()
            }
        )
        .transition(PlumeMotion.revealTransition(edge: .top, reduceMotion: reduceMotion))
    }

    // MARK: - AI Redline Orchestration & Caching

    func toggleAiRedlineDrawer() {
        let next = !showAiRedlineDrawer
        PlumeMotion.perform(PlumeMotion.snappy, reduceMotion: reduceMotion) {
            showAiRedlineDrawer = next
        }
        if next, aiRedlineReport == nil, !isRunningAiRedline {
            runAiRedlineAnalysis(forceRefresh: false)
        }
    }

    func runAiRedlineAnalysis(forceRefresh: Bool) {
        guard let older = activeOlder, let newer = activeNewer, let diffReport = currentReport else { return }
        aiRedlineTask?.cancel()
        aiRedlineError = nil

        let lang = aiTargetLanguage
        let isDemo = isDemoActive
        let isAiLive = store.settings.ai.enabled
        let locale = localeCode
        let cacheKey = AttachmentDiffAiEngine.cacheKey(
            olderId: older.id,
            newerId: newer.id,
            targetLanguage: lang,
            report: diffReport
        )

        isRunningAiRedline = true
        aiRedlineTask = Task { @MainActor in
            defer {
                if !Task.isCancelled {
                    isRunningAiRedline = false
                }
            }

            if !forceRefresh,
               let cachedJson = try? await store.client.getTranslationCache(key: cacheKey),
               let cached = AttachmentDiffAiEngine.decodeReport(cachedJson),
               !(cached.isHeuristicFallback && isAiLive) {
                guard !Task.isCancelled else { return }
                aiRedlineReport = cached
                aiRedlineFromCache = true
                return
            }

            if isDemo {
                let demo = AttachmentDiffAiEngine.demoReport(
                    older: older,
                    newer: newer,
                    report: diffReport,
                    targetLanguage: lang,
                    localeCode: locale
                )
                guard !Task.isCancelled else { return }
                aiRedlineReport = demo
                aiRedlineFromCache = false
                if let encoded = AttachmentDiffAiEngine.encodeReport(demo) {
                    try? await store.client.setTranslationCache(key: cacheKey, contentJson: encoded)
                }
                return
            }

            if !isAiLive {
                let local = AttachmentDiffAiEngine.heuristicFallbackReport(
                    older: older,
                    newer: newer,
                    report: diffReport,
                    targetLanguage: lang,
                    localeCode: locale
                )
                guard !Task.isCancelled else { return }
                aiRedlineReport = local
                aiRedlineFromCache = false
                return
            }

            do {
                let prompt = AttachmentDiffAiEngine.buildRedlinePrompt(
                    older: older,
                    newer: newer,
                    report: diffReport,
                    targetLanguage: lang
                )
                let anchorId = !newer.messageId.isEmpty
                    ? newer.messageId
                    : (store.messages.first?.id ?? "")

                var parsed: AttachmentDiffAiReport? = nil
                if !anchorId.isEmpty {
                    let result = try await store.client.aiDraftReply(
                        messageId: anchorId,
                        instruction: prompt,
                        outputLanguage: lang.aiLanguageCode
                    )
                    guard !Task.isCancelled else { return }
                    parsed = AttachmentDiffAiEngine.parseRedlineResponse(
                        result.body,
                        older: older,
                        newer: newer,
                        report: diffReport,
                        targetLanguage: lang
                    )
                }

                if parsed == nil {
                    var fallback = AttachmentDiffAiEngine.heuristicFallbackReport(
                        older: older,
                        newer: newer,
                        report: diffReport,
                        targetLanguage: lang,
                        localeCode: locale
                    )
                    if let translated = try? await store.client.aiTranslateText(
                        subject: fallback.executiveHeadline,
                        body: fallback.executiveSummary,
                        targetLanguage: lang.aiLanguageCode
                    ) {
                        fallback.executiveHeadline = translated.translatedSubject.isEmpty ? fallback.executiveHeadline : translated.translatedSubject
                        fallback.executiveSummary = translated.translatedBody.isEmpty ? fallback.executiveSummary : translated.translatedBody
                    }
                    parsed = fallback
                }

                guard !Task.isCancelled, let finalReport = parsed else { return }
                aiRedlineReport = finalReport
                aiRedlineFromCache = false
                if !finalReport.isHeuristicFallback,
                   let encoded = AttachmentDiffAiEngine.encodeReport(finalReport) {
                    try? await store.client.setTranslationCache(key: cacheKey, contentJson: encoded)
                }
            } catch is CancellationError {
                return
            } catch {
                guard !Task.isCancelled else { return }
                aiRedlineError = aiLf("diff_ai.error.generic", error.localizedDescription)
            }
        }
    }

    func jumpToSemanticChange(_ change: AttachmentDiffSemanticChange) {
        if let csvRow = change.targetCsvRowIndex, isCsvAvailable {
            PlumeMotion.perform(PlumeMotion.snappy, reduceMotion: reduceMotion) {
                diffMode = .table
            }
            pendingScrollCsvRow = csvRow
            pendingScrollLineId = nil
            scrollJumpNonce += 1
            return
        }

        guard let report = currentReport else { return }
        if diffMode == .table {
            PlumeMotion.perform(PlumeMotion.snappy, reduceMotion: reduceMotion) {
                diffMode = .sideBySide
            }
        }
        let hunks = report.stats.hunkIndices
        let targetLineId: Int? = change.targetLineIndex ?? hunks.first
        guard let lineId = targetLineId else { return }

        if let exactIdx = hunks.firstIndex(of: lineId) {
            activeHunkCursor = exactIdx
        } else if let nearestIdx = hunks.enumerated().min(by: { abs($0.element - lineId) < abs($1.element - lineId) })?.offset {
            activeHunkCursor = nearestIdx
        }
        pendingScrollLineId = lineId
        pendingScrollCsvRow = nil
        scrollJumpNonce += 1
    }

    func handlePendingScrollJump(proxy: ScrollViewProxy) {
        if diffMode == .table, let csvRow = pendingScrollCsvRow {
            PlumeMotion.perform(PlumeMotion.snappy, reduceMotion: reduceMotion) {
                proxy.scrollTo("csv-row-\(csvRow)", anchor: .center)
            }
        } else if let lineId = pendingScrollLineId {
            PlumeMotion.perform(PlumeMotion.snappy, reduceMotion: reduceMotion) {
                proxy.scrollTo("diff-line-\(lineId)", anchor: .center)
            }
        }
    }

    func copyBilingualRedlineMarkdown() {
        guard let older = activeOlder, let newer = activeNewer, let aiReport = aiRedlineReport else { return }
        let md = AttachmentDiffAiEngine.exportBilingualRedlineMarkdown(
            older: older,
            newer: newer,
            aiReport: aiReport,
            localeCode: localeCode
        )
        NSPasteboard.general.clearContents()
        NSPasteboard.general.setString(md, forType: .string)
        feedbackMessage = aiL("diff_ai.feedback.copied_markdown")
        feedbackIsError = false
    }

    func aiL(_ key: String) -> String {
        AttachmentDiffAiL10n.string(key, localeCode: localeCode)
    }

    func aiLf(_ key: String, _ args: CVarArg...) -> String {
        String(
            format: AttachmentDiffAiL10n.string(key, localeCode: localeCode),
            locale: Locale(identifier: localeCode),
            arguments: args
        )
    }

    // MARK: - Relocated Diff Styling Helpers

    func statBadge(_ text: String, fg: Color, bg: Color) -> some View {
        Text(text)
            .plumeFont(PlumeTypography.timestamp)
            .fontWeight(.semibold)
            .foregroundStyle(fg)
            .padding(.horizontal, 6)
            .padding(.vertical, 3)
            .background(Capsule().fill(bg))
            .monospacedDigit()
            .fixedSize(horizontal: true, vertical: false)
    }

    func csvStatusBadge(_ status: AttachmentCsvCellStatus) -> some View {
        let (fg, bg): (Color, Color) = switch status {
        case .added: (palette.accentSuccess, palette.accentSuccessSoft)
        case .removed: (palette.accentDanger, palette.accentDangerSoft)
        case .modified: (palette.accentWarning, palette.accentWarningSoft)
        }
        return Text(l("diff.csv.status.\(status.rawValue)"))
            .font(.system(size: 10.5, weight: .semibold))
            .foregroundStyle(fg)
            .padding(.horizontal, 6)
            .padding(.vertical, 2)
            .background(Capsule().fill(bg))
    }

    func feedbackBanner(_ message: String, isError: Bool) -> some View {
        HStack(spacing: 6) {
            Image(systemName: isError ? "exclamationmark.triangle.fill" : "checkmark.circle.fill")
                .font(.system(size: 11.5))
                .foregroundStyle(isError ? palette.accentDanger : palette.accentSuccess)
            Text(message)
                .plumeFont(PlumeTypography.caption)
                .foregroundStyle(palette.inkPrimary)
                .lineLimit(1)
            Spacer()
            Button { feedbackMessage = nil } label: {
                Image(systemName: "xmark")
                    .font(.system(size: 10, weight: .semibold))
                    .foregroundStyle(palette.inkTertiary)
            }
            .buttonStyle(.plain)
        }
        .padding(.horizontal, PlumeMetrics.space3)
        .padding(.vertical, 6)
        .background(isError ? palette.accentDangerSoft : palette.accentSuccessSoft)
    }

    func gutterSymbol(for kind: AttachmentDiffLineKind) -> String {
        switch kind {
        case .unchanged: " "
        case .added: "+"
        case .removed: "-"
        case .modified: "~"
        }
    }

    func gutterColor(for kind: AttachmentDiffLineKind) -> Color {
        switch kind {
        case .unchanged: palette.inkTertiary
        case .added: palette.accentSuccess
        case .removed: palette.accentDanger
        case .modified: palette.accentWarning
        }
    }

    func rowBackground(for kind: AttachmentDiffLineKind) -> Color {
        switch kind {
        case .unchanged: .clear
        case .added: palette.accentSuccess.opacity(palette.isDark ? 0.14 : 0.09)
        case .removed: palette.accentDanger.opacity(palette.isDark ? 0.14 : 0.09)
        case .modified: palette.accentWarning.opacity(palette.isDark ? 0.11 : 0.07)
        }
    }

    func leftCellBackground(for kind: AttachmentDiffLineKind) -> Color {
        switch kind {
        case .removed: palette.accentDanger.opacity(palette.isDark ? 0.14 : 0.09)
        case .modified: palette.accentWarning.opacity(palette.isDark ? 0.10 : 0.06)
        case .added: palette.surfaceSubtle.opacity(0.45)
        case .unchanged: .clear
        }
    }

    func rightCellBackground(for kind: AttachmentDiffLineKind) -> Color {
        switch kind {
        case .added: palette.accentSuccess.opacity(palette.isDark ? 0.14 : 0.09)
        case .modified: palette.accentWarning.opacity(palette.isDark ? 0.10 : 0.06)
        case .removed: palette.surfaceSubtle.opacity(0.45)
        case .unchanged: .clear
        }
    }

    // MARK: - Relocated Line Display & Inline Segment Helpers

    enum DisplayRow: Identifiable {
        case line(AttachmentDiffLine)
        case collapsed(id: String, count: Int)
        var id: String {
            switch self {
            case .line(let line): "line-\(line.id)"
            case .collapsed(let id, _): id
            }
        }
    }

    func buildDisplayRows(from lines: [AttachmentDiffLine]) -> [DisplayRow] {
        guard onlyChanges else { return lines.map { .line($0) } }
        var rows: [DisplayRow] = []
        var skipped = 0
        for (idx, line) in lines.enumerated() {
            if line.isChanged {
                if skipped > 0 { rows.append(.collapsed(id: "collapsed-\(idx)", count: skipped)); skipped = 0 }
                rows.append(.line(line))
            } else { skipped += 1 }
        }
        if skipped > 0 && !rows.isEmpty { rows.append(.collapsed(id: "collapsed-end", count: skipped)) }
        return rows
    }

    enum InlineSide { case oldOnly, newOnly }

    func attributedInlineText(segments: [AttachmentInlineDiffSpan], side: InlineSide) -> AttributedString {
        var result = AttributedString()
        for span in segments {
            switch (side, span.kind) {
            case (.oldOnly, .added), (.newOnly, .removed): continue
            default:
                var part = AttributedString(span.text)
                part.foregroundColor = palette.inkPrimary
                if side == .oldOnly && span.kind == .removed {
                    part.backgroundColor = palette.accentDanger.opacity(palette.isDark ? 0.34 : 0.24)
                    part.strikethroughStyle = .single
                } else if side == .newOnly && span.kind == .added {
                    part.backgroundColor = palette.accentSuccess.opacity(palette.isDark ? 0.34 : 0.24)
                }
                result.append(part)
            }
        }
        return result
    }
}
