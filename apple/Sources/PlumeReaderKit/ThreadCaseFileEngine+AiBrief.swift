import Foundation
import PlumeModels

/// Pure extension adding XSS-safe HTML & Markdown injection of the AI Bilingual Executive Brief,
/// Decision & Commitment Ledgers, and `[SEG N]` inline turn translations into compiled Case Files.
extension ThreadCaseFileEngine {
    /// Injects AI Executive Brief cover section (monolingual or side-by-side bilingual) and/or
    /// inline turn translation callouts into `baseHTML`. All AI text is escaped with `escapeHTML`.
    public static func injectAiIntoHTML(
        baseHTML: String,
        entries: [ThreadCaseFileEntry],
        brief: ThreadCaseFileAiBrief?,
        secondaryBrief: ThreadCaseFileAiSecondaryBrief?,
        translatedTurnsByMessageId: [String: ThreadCaseFileTurnTranslation],
        includeBrief: Bool,
        includeTranslations: Bool,
        localeCode: String
    ) -> String {
        let shouldInjectBrief = includeBrief && brief != nil
        let shouldInjectTurns = includeTranslations && !translatedTurnsByMessageId.isEmpty
        guard shouldInjectBrief || shouldInjectTurns else { return baseHTML }

        var html = baseHTML
        if let styleEnd = html.range(of: "</style>") {
            html.insert(contentsOf: "\n\(aiStylesheetCSS())\n", at: styleEnd.lowerBound)
        }

        if shouldInjectBrief, let brief {
            let briefBlock = renderExecutiveBriefHTML(
                brief: brief,
                secondaryBrief: secondaryBrief,
                localeCode: localeCode
            )
            if let anchor = findBriefInsertionIndex(in: html) {
                html.insert(contentsOf: "\n\(briefBlock)\n", at: anchor)
            }
        }

        if shouldInjectTurns {
            for entry in entries {
                guard let translation = translatedTurnsByMessageId[entry.id] else { continue }
                let callout = renderTurnTranslationHTML(translation, localeCode: localeCode)
                if let articleEnd = findMessageCardClosingIndex(index: entry.index, in: html) {
                    html.insert(contentsOf: "\n\(callout)\n", at: articleEnd)
                }
            }
        }
        return html
    }

    /// Produces an enriched Markdown executive dossier combining AI Brief, Ledger, and translated turns.
    public static func buildAugmentedMarkdown(
        document: ThreadCaseFileDocument,
        brief: ThreadCaseFileAiBrief?,
        secondaryBrief: ThreadCaseFileAiSecondaryBrief?,
        translatedTurnsByMessageId: [String: ThreadCaseFileTurnTranslation],
        includeBrief: Bool,
        includeTranslations: Bool,
        localeCode: String
    ) -> String {
        var sections: [String] = []
        if includeBrief, let brief {
            sections.append(renderExecutiveBriefMarkdown(brief: brief, secondaryBrief: secondaryBrief, localeCode: localeCode))
        }
        var baseMd = renderMarkdownSummary(document: document, localeCode: localeCode)
        if includeTranslations && !translatedTurnsByMessageId.isEmpty {
            baseMd += "\n\n## \(lAi("cf_ai.doc.turn_translation_label", localeCode, ""))"
            for entry in document.entries {
                guard let tr = translatedTurnsByMessageId[entry.id] else { continue }
                let langName = TranslationTargetLanguage.from(code: tr.targetLanguageCode).nativeName
                baseMd += "\n\n### [#\(String(format: "%02d", entry.index))] \(lAi("cf_ai.doc.turn_translation_label", localeCode, langName))"
                baseMd += "\n- **\(lAi("cf_ai.doc.turn_subject_prefix", localeCode))** \(tr.translatedSubject)"
                baseMd += "\n\n\(tr.translatedBody)"
            }
        }
        sections.append(baseMd)
        return sections.joined(separator: "\n\n---\n\n")
    }

    // MARK: - Private HTML Builders

    private static func findBriefInsertionIndex(in html: String) -> String.Index? {
        if let coverStart = html.range(of: "<section class=\"cover-page\">"),
           let coverEnd = html.range(of: "</section>", range: coverStart.upperBound..<html.endIndex) {
            return coverEnd.upperBound
        }
        if let bannerStart = html.range(of: "<header class=\"compact-banner\">"),
           let bannerEnd = html.range(of: "</header>", range: bannerStart.upperBound..<html.endIndex) {
            return bannerEnd.upperBound
        }
        if let mainStart = html.range(of: "<main class=\"dossier-page\">") {
            return mainStart.upperBound
        }
        return nil
    }

    private static func findMessageCardClosingIndex(index: Int, in html: String) -> String.Index? {
        let marker = "<article id=\"msg-\(index)\""
        guard let start = html.range(of: marker),
              let end = html.range(of: "</article>", range: start.upperBound..<html.endIndex) else {
            return nil
        }
        return end.lowerBound
    }

    private static func renderExecutiveBriefHTML(
        brief: ThreadCaseFileAiBrief,
        secondaryBrief: ThreadCaseFileAiSecondaryBrief?,
        localeCode: String
    ) -> String {
        let title = escapeHTML(lAi("cf_ai.doc.brief_title", localeCode))
        let audienceLabel = escapeHTML(lAi("cf_ai.doc.audience_label", localeCode))
        let audienceTitle = escapeHTML(brief.audience.localizedTitle(localeCode: localeCode))
        let langBadge = escapeHTML(brief.targetLanguage.nativeName)
        let piiPill = brief.wasPiiRedacted
            ? "<span class=\"ai-pii-pill\">\(escapeHTML(lAi("cf_ai.doc.pii_note", localeCode)))</span>"
            : ""

        let narrativeHTML: String
        if let secondary = secondaryBrief {
            let primaryLangName = escapeHTML(brief.targetLanguage.nativeName)
            let secondaryLangName = escapeHTML(TranslationTargetLanguage.from(code: secondary.languageCode).nativeName)
            narrativeHTML = """
            <div class="ai-bilingual-grid">
              <div class="ai-bilingual-col">
                <div class="ai-col-kicker">\(escapeHTML(lAi("cf_ai.doc.bilingual_primary", localeCode))) · \(primaryLangName)</div>
                <h3 class="ai-headline">\(escapeHTML(brief.headline))</h3>
                <p class="ai-narrative">\(escapeHTML(brief.executiveSummary))</p>
              </div>
              <div class="ai-bilingual-col">
                <div class="ai-col-kicker">\(escapeHTML(lAi("cf_ai.doc.bilingual_secondary", localeCode))) · \(secondaryLangName)</div>
                <h3 class="ai-headline">\(escapeHTML(secondary.headline))</h3>
                <p class="ai-narrative">\(escapeHTML(secondary.executiveSummary))</p>
              </div>
            </div>
            """
        } else {
            narrativeHTML = """
            <h3 class="ai-headline">\(escapeHTML(brief.headline))</h3>
            <p class="ai-narrative">\(escapeHTML(brief.executiveSummary))</p>
            """
        }

        let decisionsHTML: String
        if brief.decisions.isEmpty {
            decisionsHTML = ""
        } else {
            let rows = brief.decisions.map { dec in
                "<tr><td class=\"mono\">#\(String(format: "%02d", dec.messageIndex))</td><td>\(escapeHTML(dec.speaker))</td><td>\(escapeHTML(dec.summary))</td><td>\(escapeHTML(dec.impact))</td></tr>"
            }.joined(separator: "\n")
            decisionsHTML = """
            <div class="ai-subblock">
              <h4 class="ai-subheading">\(escapeHTML(lAi("cf_ai.doc.decisions_title", localeCode)))</h4>
              <table class="data-table">
                <thead><tr><th>\(escapeHTML(lAi("cf_ai.doc.col_exhibit", localeCode)))</th><th>\(escapeHTML(lAi("cf_ai.doc.col_speaker", localeCode)))</th><th>\(escapeHTML(lAi("cf_ai.doc.col_decision", localeCode)))</th><th>\(escapeHTML(lAi("cf_ai.doc.col_impact", localeCode)))</th></tr></thead>
                <tbody>\(rows)</tbody>
              </table>
            </div>
            """
        }

        let commitmentsHTML: String
        if brief.commitments.isEmpty {
            commitmentsHTML = ""
        } else {
            let rows = brief.commitments.map { item in
                "<tr><td>\(escapeHTML(item.owner))</td><td>\(escapeHTML(item.obligation))</td><td class=\"mono\">\(escapeHTML(item.deadlineOrAmount))</td><td class=\"mono\">#\(String(format: "%02d", item.messageIndex))</td></tr>"
            }.joined(separator: "\n")
            commitmentsHTML = """
            <div class="ai-subblock">
              <h4 class="ai-subheading">\(escapeHTML(lAi("cf_ai.doc.commitments_title", localeCode)))</h4>
              <table class="data-table">
                <thead><tr><th>\(escapeHTML(lAi("cf_ai.doc.col_owner", localeCode)))</th><th>\(escapeHTML(lAi("cf_ai.doc.col_obligation", localeCode)))</th><th>\(escapeHTML(lAi("cf_ai.doc.col_amount_deadline", localeCode)))</th><th>\(escapeHTML(lAi("cf_ai.doc.col_exhibit", localeCode)))</th></tr></thead>
                <tbody>\(rows)</tbody>
              </table>
            </div>
            """
        }

        let risksHTML: String
        if brief.openRisks.isEmpty {
            risksHTML = ""
        } else {
            let items = brief.openRisks.map { risk in
                let sevLabel = escapeHTML(risk.severity.localizedTitle(localeCode: localeCode))
                return "<li><span class=\"ai-risk-tag ai-risk-\(risk.severity.rawValue)\">\(sevLabel)</span> \(escapeHTML(risk.detail))</li>"
            }.joined(separator: "\n")
            risksHTML = """
            <div class="ai-subblock">
              <h4 class="ai-subheading">\(escapeHTML(lAi("cf_ai.doc.risks_title", localeCode)))</h4>
              <ul class="ai-risk-list">\(items)</ul>
            </div>
            """
        }

        let stancesHTML: String
        if brief.participantStances.isEmpty {
            stancesHTML = ""
        } else {
            let chips = brief.participantStances.map { st in
                "<div class=\"ai-stance-card\"><strong>\(escapeHTML(st.participant)):</strong> \(escapeHTML(st.stance))</div>"
            }.joined(separator: "\n")
            stancesHTML = """
            <div class="ai-subblock">
              <h4 class="ai-subheading">\(escapeHTML(lAi("cf_ai.doc.stances_title", localeCode)))</h4>
              <div class="ai-stance-grid">\(chips)</div>
            </div>
            """
        }

        return """
        <section class="ai-exec-brief section-card">
          <div class="ai-brief-header">
            <h2 class="section-heading" style="margin:0;border:none;padding:0;">\(title)</h2>
            <div class="ai-brief-badges">
              <span class="ai-meta-pill">\(audienceLabel): \(audienceTitle)</span>
              <span class="ai-meta-pill">\(langBadge)</span>
              \(piiPill)
            </div>
          </div>
          \(narrativeHTML)
          \(decisionsHTML)
          \(commitmentsHTML)
          \(risksHTML)
          \(stancesHTML)
        </section>
        """
    }

    private static func renderTurnTranslationHTML(
        _ translation: ThreadCaseFileTurnTranslation,
        localeCode: String
    ) -> String {
        let langName = TranslationTargetLanguage.from(code: translation.targetLanguageCode).nativeName
        let header = escapeHTML(lAi("cf_ai.doc.turn_translation_label", localeCode, langName))
        let subjPrefix = escapeHTML(lAi("cf_ai.doc.turn_subject_prefix", localeCode))
        return """
        <aside class="ai-turn-translation">
          <div class="ai-turn-header">\(header)</div>
          <div class="ai-turn-subject"><strong>\(subjPrefix)</strong> \(escapeHTML(translation.translatedSubject))</div>
          <pre class="ai-turn-body">\(escapeHTML(translation.translatedBody))</pre>
        </aside>
        """
    }

    private static func renderExecutiveBriefMarkdown(
        brief: ThreadCaseFileAiBrief,
        secondaryBrief: ThreadCaseFileAiSecondaryBrief?,
        localeCode: String
    ) -> String {
        var lines: [String] = [
            "## \(lAi("cf_ai.doc.brief_title", localeCode)) — \(brief.headline)",
            "_\(lAi("cf_ai.doc.audience_label", localeCode)): \(brief.audience.localizedTitle(localeCode: localeCode)) · \(brief.targetLanguage.nativeName)_",
            "",
            brief.executiveSummary,
        ]
        if let sec = secondaryBrief {
            let langName = TranslationTargetLanguage.from(code: sec.languageCode).nativeName
            lines += ["", "### \(lAi("cf_ai.doc.bilingual_secondary", localeCode)) (\(langName)) — \(sec.headline)", sec.executiveSummary]
        }
        if !brief.decisions.isEmpty {
            lines += ["", "### \(lAi("cf_ai.doc.decisions_title", localeCode))"]
            lines.append(contentsOf: brief.decisions.map { "- **[#\($0.messageIndex)] \($0.speaker):** \($0.summary) — _\($0.impact)_" })
        }
        if !brief.commitments.isEmpty {
            lines += ["", "### \(lAi("cf_ai.doc.commitments_title", localeCode))"]
            lines.append(contentsOf: brief.commitments.map { "- **\($0.owner):** \($0.obligation) (`\($0.deadlineOrAmount)`, [#\($0.messageIndex)])" })
        }
        if !brief.openRisks.isEmpty {
            lines += ["", "### \(lAi("cf_ai.doc.risks_title", localeCode))"]
            lines.append(contentsOf: brief.openRisks.map { "- [\($0.severity.localizedTitle(localeCode: localeCode))] \($0.detail)" })
        }
        return lines.joined(separator: "\n")
    }

    private static func lAi(_ key: String, _ localeCode: String, _ arg: CVarArg? = nil) -> String {
        if let arg {
            return ThreadCaseFileAiL10n.format(key, localeCode: localeCode, arg)
        }
        return ThreadCaseFileAiL10n.string(key, localeCode: localeCode)
    }

    private static func aiStylesheetCSS() -> String {
        """
        .ai-exec-brief { border: 1.5px solid var(--accent); background: var(--surface); break-inside: avoid; }
        .ai-brief-header { display: flex; flex-wrap: wrap; justify-content: space-between; align-items: center; gap: 8px; padding-bottom: 8px; margin-bottom: 10px; border-bottom: 1px solid var(--border); }
        .ai-brief-badges { display: flex; flex-wrap: wrap; gap: 5px; }
        .ai-meta-pill { display: inline-block; padding: 1.5px 7px; border-radius: 999px; background: var(--accent-soft); color: var(--accent); font-size: 10px; font-weight: 600; }
        .ai-pii-pill { display: inline-block; padding: 1.5px 7px; border-radius: 999px; background: #fef2f2; border: 1px solid #fecaca; color: #b91c1c; font-size: 10px; font-weight: 600; }
        .ai-headline { margin: 0 0 6px 0; font-size: 14px; font-weight: 700; color: #1c1917; }
        .ai-narrative { margin: 0 0 10px 0; font-size: 12px; color: #292524; line-height: 1.6; }
        .ai-bilingual-grid { display: grid; grid-template-columns: 1fr 1fr; gap: 12px; margin-bottom: 10px; }
        .ai-bilingual-col { background: #ffffff; border: 1px solid var(--border); border-radius: 5px; padding: 9px 11px; }
        .ai-col-kicker { font-size: 10px; font-weight: 700; text-transform: uppercase; color: var(--accent); margin-bottom: 4px; }
        .ai-subblock { margin-top: 10px; break-inside: avoid; }
        .ai-subheading { margin: 0 0 6px 0; font-size: 11.5px; font-weight: 700; color: var(--accent); }
        .ai-risk-list { margin: 0; padding-left: 16px; font-size: 11.5px; }
        .ai-risk-list li { margin-bottom: 4px; }
        .ai-risk-tag { display: inline-block; padding: 1px 5px; border-radius: 4px; font-size: 9.5px; font-weight: 700; margin-right: 4px; }
        .ai-risk-high { background: #fef2f2; color: #b91c1c; border: 1px solid #fecaca; }
        .ai-risk-medium { background: #fffbeb; color: #b45309; border: 1px solid #fde68a; }
        .ai-risk-low { background: #f0fdf4; color: #15803d; border: 1px solid #bbf7d0; }
        .ai-stance-grid { display: grid; grid-template-columns: 1fr 1fr; gap: 6px; }
        .ai-stance-card { background: #ffffff; border: 1px solid #e7e5e4; border-radius: 4px; padding: 5px 8px; font-size: 11px; }
        .ai-turn-translation { margin-top: 10px; padding: 8px 10px; border-radius: 5px; border: 1px solid var(--border); border-left: 3px solid var(--accent); background: var(--accent-soft); break-inside: avoid; }
        .ai-turn-header { font-size: 10px; font-weight: 700; color: var(--accent); text-transform: uppercase; letter-spacing: 0.3px; margin-bottom: 4px; }
        .ai-turn-subject { font-size: 11.5px; color: #1c1917; margin-bottom: 4px; }
        .ai-turn-body { margin: 0; white-space: pre-wrap; word-break: break-word; font-family: -apple-system, BlinkMacSystemFont, "SF Pro Text", "PingFang SC", sans-serif; font-size: 11.5px; line-height: 1.55; color: #292524; }
        """
    }
}
