import AppKit
import PlumeAppCore
import PlumeClient
import PlumeModels
import PlumeReaderKit
import SwiftUI

/// Consolidated `@State` container for AI forensic diagnosis & incident reply studio
/// inside `CodeInspectorSheetView`, keeping the base sheet file compact.
struct CodeInspectorAiUiState {
    var showDrawer: Bool = false
    var showReplySheet: Bool = false
    var targetLanguage: TranslationTargetLanguage
    var audience: CodeAiAudience = .engineerRootCause
    var report: CodeAiDiagnosisReport? = nil
    var isRunning: Bool = false
    var errorMessage: String? = nil
    var diagnosisTask: Task<Void, Never>? = nil
    var highlightedLineNumber: Int? = nil
    var lastRequestedFindingLine: Int? = nil
    var diagnosedPrettyPrinted: Bool = true
    var diagnosedLines: [String] = []
    var jumpNonce: Int = 0

    init(targetLanguage: TranslationTargetLanguage = .zhHans) {
        self.targetLanguage = targetLanguage
    }
}

extension CodeInspectorSheetView {
    var isAiLive: Bool {
        store?.settings.ai.enabled ?? false
    }

    var isDemoActive: Bool {
        (store?.isDemoMode ?? false)
            || (store?.launchDemoMode ?? false)
            || CommandLine.arguments.contains("--demo")
    }

    // MARK: - Header Controls & Drawer / Sheet Slots

    @ViewBuilder
    var aiHeaderControls: some View {
        if activeBlock != nil {
            Button {
                toggleAiDebuggerDrawer()
            } label: {
                HStack(spacing: 5) {
                    Image(systemName: "sparkles")
                        .font(.system(size: 11, weight: .semibold))
                    Text(aiL(aiState.showDrawer ? "code_ai.header.button_active" : "code_ai.header.button"))
                        .plumeFont(PlumeTypography.caption)
                        .fontWeight(.semibold)
                }
                .foregroundStyle(aiState.showDrawer ? palette.inkOnAccent : palette.accentAi)
                .padding(.horizontal, 10)
                .padding(.vertical, 5)
                .background(
                    Capsule().fill(aiState.showDrawer ? palette.accentAi : palette.accentAiSoft)
                )
                .overlay(
                    Capsule().strokeBorder(
                        palette.accentAi.opacity(palette.isDark ? 0.42 : 0.25),
                        lineWidth: 1
                    )
                )
            }
            .buttonStyle(PlumePressButtonStyle())
            .focusEffectDisabled()
            .help(aiL("code_ai.header.button_help"))

            Button {
                aiState.showReplySheet = true
            } label: {
                HStack(spacing: 5) {
                    Image(systemName: "envelope.badge.shield.half.filled")
                        .font(.system(size: 11, weight: .semibold))
                    Text(aiL("code_ai.header.reply_button"))
                        .plumeFont(PlumeTypography.caption)
                        .fontWeight(.medium)
                }
                .foregroundStyle(palette.accentPrimary)
                .padding(.horizontal, 10)
                .padding(.vertical, 5)
                .background(Capsule().fill(palette.accentPrimarySoft))
            }
            .buttonStyle(PlumePressButtonStyle())
            .focusEffectDisabled()
            .help(aiL("code_ai.header.reply_button_help"))
        }
    }

    func aiDebuggerDrawerSlot(block: ExtractedCodeBlock) -> some View {
        CodeInspectorAiDebuggerDrawerView(
            block: block,
            localeCode: localeCode,
            targetLanguage: $aiState.targetLanguage,
            audience: $aiState.audience,
            report: aiState.report,
            isRunning: aiState.isRunning,
            errorMessage: aiState.errorMessage,
            isAiLive: isAiLive,
            isDemoActive: isDemoActive,
            onRunDiagnosis: { forceRefresh in
                runAiDiagnosis(forceRefresh: forceRefresh)
            },
            onJumpToLine: { lineNumber in
                jumpToLine(lineNumber)
            },
            onCopyMarkdown: {
                copyIncidentMarkdown()
            },
            onOpenReplyStudio: {
                aiState.showReplySheet = true
            },
            onOpenAiSettings: {
                openAiSettingsFromInspector()
            }
        )
    }

    @ViewBuilder
    var aiReplySheetContent: some View {
        if let block = activeBlock {
            CodeInspectorAiReplySheetView(
                store: store,
                messageDetail: messageDetail,
                block: block,
                subject: subject,
                localeCode: localeCode,
                diagnosis: aiState.report,
                initialTargetLanguage: aiState.targetLanguage,
                onOpenAiSettings: {
                    openAiSettingsFromInspector()
                }
            )
        }
    }

    // MARK: - Orchestration

    func onActiveBlockChanged() {
        aiState.diagnosisTask?.cancel()
        aiState.diagnosisTask = nil
        aiState.report = nil
        aiState.errorMessage = nil
        aiState.highlightedLineNumber = nil
        aiState.lastRequestedFindingLine = nil
        aiState.diagnosedLines = []
        if aiState.showDrawer {
            runAiDiagnosis(forceRefresh: false)
        }
    }

    func onPrettyJsonModeToggled() {
        guard let requested = aiState.lastRequestedFindingLine else {
            aiState.highlightedLineNumber = nil
            return
        }
        jumpToLine(requested)
    }

    private func recordDiagnosedLineSnapshot(for block: ExtractedCodeBlock) {
        aiState.diagnosedPrettyPrinted = isPrettyJson
        aiState.diagnosedLines = CodeInspectorEngine.splitLines(displayedContent(for: block))
    }

    func toggleAiDebuggerDrawer() {
        PlumeMotion.perform(PlumeMotion.snappy, reduceMotion: reduceMotion) {
            aiState.showDrawer.toggle()
        }
        if aiState.showDrawer && aiState.report == nil && !aiState.isRunning {
            runAiDiagnosis(forceRefresh: false)
        }
    }

    func runAiDiagnosis(forceRefresh: Bool) {
        guard let block = activeBlock else { return }
        aiState.diagnosisTask?.cancel()
        aiState.errorMessage = nil

        let chosenLang = aiState.targetLanguage
        let chosenAudience = aiState.audience
        recordDiagnosedLineSnapshot(for: block)
        let glossary = CodeInspectorAiEngine.activeGlossaryEntries(
            matching: block,
            subject: subject,
            isDemo: isDemoActive,
            localeCode: localeCode
        )

        if isDemoActive && !isAiLive {
            aiState.report = CodeInspectorAiEngine.demoDiagnosis(
                for: block,
                targetLanguage: chosenLang,
                audience: chosenAudience,
                localeCode: localeCode
            )
            return
        }

        guard let store, isAiLive else {
            aiState.report = CodeInspectorAiEngine.heuristicDiagnosis(
                for: block,
                subject: subject,
                targetLanguage: chosenLang,
                audience: chosenAudience,
                localeCode: localeCode
            )
            return
        }

        let cacheKey = CodeInspectorAiEngine.cacheKey(
            block: block,
            subject: subject,
            targetLanguage: chosenLang,
            audience: chosenAudience,
            glossaryFingerprint: glossary.fingerprint
        )

        aiState.isRunning = true
        aiState.diagnosisTask = Task { @MainActor in
            defer { aiState.isRunning = false }

            if !forceRefresh && !isDemoActive,
               let cachedJson = try? await store.client.getTranslationCache(key: cacheKey),
               let cachedReport = CodeInspectorAiEngine.decodeCache(cachedJson) {
                guard !Task.isCancelled else { return }
                aiState.report = cachedReport
                return
            }

            let prompt = CodeInspectorAiEngine.buildDiagnosisPrompt(
                block: block,
                subject: subject,
                targetLanguage: chosenLang,
                audience: chosenAudience,
                glossaryTerms: glossary.entries,
                uiLocaleCode: localeCode
            )
            let anchorId = messageDetail?.summary.id
                ?? store.selectedDetail?.summary.id
                ?? store.messages.first?.id

            do {
                let rawResponse: String
                if let anchorId, !anchorId.isEmpty {
                    let res = try await store.client.aiDraftReply(
                        messageId: anchorId,
                        instruction: prompt,
                        outputLanguage: chosenLang.aiLanguageCode
                    )
                    rawResponse = res.body
                } else {
                    let res = try await store.client.aiCompleteText(
                        system: "Code & Log Root-Cause Diagnosis",
                        prompt: prompt,
                        scenario: "analysis",
                        outputLanguage: chosenLang.aiLanguageCode,
                        responseFormat: "json",
                        glossary: nil
                    )
                    rawResponse = res.text
                }

                guard !Task.isCancelled else { return }
                let parsed = CodeInspectorAiEngine.parseDiagnosisResponse(
                    rawResponse,
                    block: block,
                    targetLanguage: chosenLang,
                    audience: chosenAudience,
                    uiLocaleCode: localeCode
                )
                aiState.report = parsed

                if !isDemoActive,
                   let encoded = CodeInspectorAiEngine.encodeCache(CodeAiCacheEnvelope(report: parsed)) {
                    try? await store.client.setTranslationCache(key: cacheKey, contentJson: encoded)
                }
            } catch {
                guard !Task.isCancelled else { return }
                if isDemoActive {
                    aiState.report = CodeInspectorAiEngine.demoDiagnosis(
                        for: block,
                        targetLanguage: chosenLang,
                        audience: chosenAudience,
                        localeCode: localeCode
                    )
                } else {
                    aiState.errorMessage = error.localizedDescription
                    aiState.report = CodeInspectorAiEngine.heuristicDiagnosis(
                        for: block,
                        subject: subject,
                        targetLanguage: chosenLang,
                        audience: chosenAudience,
                        localeCode: localeCode
                    )
                }
            }
        }
    }

    func jumpToLine(_ lineNumber: Int) {
        if showMatchesOnly {
            showMatchesOnly = false
        }
        aiState.lastRequestedFindingLine = max(1, lineNumber)
        let resolvedLine = resolveDisplayedLineNumber(for: max(1, lineNumber))
        aiState.highlightedLineNumber = resolvedLine
        aiState.jumpNonce += 1
    }

    /// Maps a 1-based diagnosis line number into the currently displayed lines, cleanly remapping
    /// JSON key/value tokens when `isPrettyJson` was toggled or differs from raw block formatting.
    func resolveDisplayedLineNumber(for lineNumber: Int) -> Int {
        guard let block = activeBlock else { return max(1, lineNumber) }
        let currentLines = CodeInspectorEngine.splitLines(displayedContent(for: block))
        guard !currentLines.isEmpty else { return max(1, lineNumber) }

        guard block.kind == .json && block.isValidJson else {
            return min(max(1, lineNumber), currentLines.count)
        }

        if currentLines.count == 1 {
            return 1
        }

        let rawLines = CodeInspectorEngine.splitLines(block.rawContent)
        let prettyToggled = isPrettyJson != aiState.diagnosedPrettyPrinted
        let rawMatchesCurrent = rawLines.count == currentLines.count
            && lineNumber - 1 < rawLines.count
            && rawLines[lineNumber - 1].trimmingCharacters(in: .whitespacesAndNewlines)
                == currentLines[lineNumber - 1].trimmingCharacters(in: .whitespacesAndNewlines)

        if !prettyToggled && rawMatchesCurrent {
            return lineNumber
        }

        var referenceCandidates: [String] = []
        if prettyToggled, lineNumber - 1 < aiState.diagnosedLines.count {
            referenceCandidates.append(aiState.diagnosedLines[lineNumber - 1])
        }
        if lineNumber - 1 < rawLines.count {
            referenceCandidates.append(rawLines[lineNumber - 1])
        }

        for refLine in referenceCandidates {
            if let matchedIdx = matchJsonLine(referenceLine: refLine, in: currentLines) {
                return matchedIdx + 1
            }
        }

        return min(max(1, lineNumber), currentLines.count)
    }

    private func matchJsonLine(referenceLine: String, in displayedLines: [String]) -> Int? {
        let trimmedRef = referenceLine.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmedRef.isEmpty else { return nil }

        // 1. Exact trimmed line match (ignoring trailing comma differences).
        let refNoComma = trimmedRef.hasSuffix(",") ? String(trimmedRef.dropLast()) : trimmedRef
        if let exactIdx = displayedLines.firstIndex(where: { line in
            let t = line.trimmingCharacters(in: .whitespacesAndNewlines)
            let stripped = t.hasSuffix(",") ? String(t.dropLast()) : t
            return t == trimmedRef || (!refNoComma.isEmpty && stripped == refNoComma)
        }) {
            return exactIdx
        }

        // 2. Extract JSON key ("key":) and value tokens from the reference line.
        let keyValueTokens = extractJsonMatchTokens(from: trimmedRef)
        guard !keyValueTokens.isEmpty else { return nil }

        var bestIdx: Int? = nil
        var bestScore = 0
        for (idx, line) in displayedLines.enumerated() {
            let trimmedLine = line.trimmingCharacters(in: .whitespacesAndNewlines)
            let lowerLine = trimmedLine.lowercased()
            var score = 0
            for (token, weight) in keyValueTokens {
                if lowerLine.contains(token) {
                    score += weight
                }
            }
            if score > bestScore {
                bestScore = score
                bestIdx = idx
            }
        }
        return bestScore > 0 ? bestIdx : nil
    }

    private func extractJsonMatchTokens(from line: String) -> [(String, Int)] {
        var tokens: [(String, Int)] = []
        var seen = Set<String>()

        // Match JSON keys: `"key"\s*:`
        if let keyRegex = try? NSRegularExpression(pattern: #""([^"\\]{1,80})"\s*:"#) {
            let ns = line as NSString
            for m in keyRegex.matches(in: line, range: NSRange(location: 0, length: ns.length)) {
                let fullKey = "\"\(ns.substring(with: m.range(at: 1)))\"".lowercased()
                if seen.insert(fullKey).inserted {
                    tokens.append((fullKey, 40))
                }
            }
        }

        // Match quoted string values or significant alphanumeric/numeric literals.
        if let valRegex = try? NSRegularExpression(pattern: #""([^"\\]{2,100})"|\b[A-Za-z0-9_.-]{3,60}\b"#) {
            let ns = line as NSString
            for m in valRegex.matches(in: line, range: NSRange(location: 0, length: ns.length)) {
                let tok = ns.substring(with: m.range).lowercased()
                if seen.insert(tok).inserted {
                    tokens.append((tok, tok.hasPrefix("\"") ? 20 : 10))
                }
            }
        }
        return tokens
    }

    func scrollToHighlightedLine(proxy: ScrollViewProxy) {
        guard let lineNumber = aiState.highlightedLineNumber else { return }
        let targetIdx = max(0, lineNumber - 1)
        PlumeMotion.perform(PlumeMotion.snappy, reduceMotion: reduceMotion) {
            proxy.scrollTo(targetIdx, anchor: .center)
        }
    }

    func copyIncidentMarkdown() {
        guard let block = activeBlock, let report = aiState.report else { return }
        let md = CodeInspectorAiEngine.buildIncidentMarkdown(
            block: block,
            subject: subject,
            report: report,
            localeCode: localeCode
        )
        NSPasteboard.general.clearContents()
        NSPasteboard.general.setString(md, forType: .string)
        showFeedback(aiL("code_ai.drawer.copy_markdown_done"), isError: false)
    }

    func openAiSettingsFromInspector() {
        store?.selectedSettingsTab = .ai
        openSettings()
        dismiss()
    }

    private func aiL(_ key: String) -> String {
        CodeInspectorAiL10n.string(key, localeCode: localeCode)
    }
}
