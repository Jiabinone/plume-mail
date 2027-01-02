import Foundation
import PlumeModels

/// Pure-Swift compiler, safety auditor, parameter guard, Markdown playbook
/// generator, and `--demo` fixture engine for Quick Action Macros.
public enum QuickMacroAiEngine: Sendable {
    public static let cacheTTLSeconds: Int64 = QuickMacroAiCacheEnvelope<String>.ttlSeconds

    // MARK: - Cache Keys & 12h TTL Envelope

    public static func fnv1aHex(_ input: String) -> String {
        var hash: UInt64 = 14_695_981_039_346_656_037
        let prime: UInt64 = 1_099_511_628_211
        for byte in input.utf8 {
            hash ^= UInt64(byte)
            hash &*= prime
        }
        return String(format: "%016llx", hash)
    }

    public static func auditCacheKey(
        draft: QuickActionMacro,
        allMacros: [QuickActionMacro],
        existingLabels: [String],
        targetLanguage: TranslationTargetLanguage,
        localeCode: String
    ) -> String {
        let digest = buildSuiteAuditDigest(draft: draft, allMacros: allMacros, existingLabels: existingLabels)
        let uiLang = QuickMacroAiL10n.isChineseLocale(localeCode) ? "zh-Hans" : "en"
        let fp = fnv1aHex("\(uiLang)|\(targetLanguage.rawValue)|\(digest)")
        return "quick_macro_ai_v1:audit:\(targetLanguage.rawValue):\(fp)"
    }

    public static func compileCacheKey(
        userBrief: String,
        targetLanguage: TranslationTargetLanguage,
        existingLabels: [String],
        localeCode: String
    ) -> String {
        let uiLang = QuickMacroAiL10n.isChineseLocale(localeCode) ? "zh-Hans" : "en"
        let brief = userBrief.trimmingCharacters(in: .whitespacesAndNewlines)
        let labelsDigest = existingLabels.sorted().joined(separator: ",")
        let fp = fnv1aHex("\(uiLang)|\(targetLanguage.rawValue)|\(labelsDigest)|\(brief)")
        return "quick_macro_ai_v1:compile:\(targetLanguage.rawValue):\(fp)"
    }

    public static func encodeCache<T: Codable & Sendable>(
        _ payload: T,
        nowTs: Int64 = Int64(Date().timeIntervalSince1970)
    ) -> String? {
        let env = QuickMacroAiCacheEnvelope(storedAtTs: nowTs, payload: payload)
        guard let data = try? JSONEncoder().encode(env) else { return nil }
        return String(data: data, encoding: .utf8)
    }

    public static func decodeCache<T: Codable & Sendable>(
        _ type: T.Type,
        from json: String,
        nowTs: Int64 = Int64(Date().timeIntervalSince1970)
    ) -> T? {
        guard let data = json.data(using: .utf8),
              let env = try? JSONDecoder().decode(QuickMacroAiCacheEnvelope<T>.self, from: data),
              !env.isExpired(nowTs: nowTs) else { return nil }
        return env.payload
    }

    // MARK: - Digest & Responses API Prompt Builders

    public static func buildSuiteAuditDigest(
        draft: QuickActionMacro,
        allMacros: [QuickActionMacro],
        existingLabels: [String]
    ) -> String {
        let normDraft = QuickActionMacroEngine.normalized(draft)
        let draftSteps = QuickActionMacroEngine.executionOrder(for: normDraft.steps)
            .map { stepWireToken($0.kind) }.joined(separator: " -> ")
        let suiteLines = allMacros.prefix(24).map { macro in
            let norm = QuickActionMacroEngine.normalized(macro)
            return "- [\(norm.id)] \(norm.name): [\(norm.steps.map { stepWireToken($0.kind) }.joined(separator: ", "))]"
        }.joined(separator: "\n")
        return """
        DRAFT: id=\(normDraft.id) name="\(normDraft.name)" ordered_steps=[\(draftSteps)]
        LABELS: [\(existingLabels.prefix(20).joined(separator: ", "))]
        SUITE(\(allMacros.count)):
        \(suiteLines)
        """
    }

    public static func buildAuditPrompt(
        draft: QuickActionMacro,
        allMacros: [QuickActionMacro],
        existingLabels: [String],
        targetLanguage: TranslationTargetLanguage,
        uiLocale: String
    ) -> String {
        let uiLangName = QuickMacroAiL10n.isChineseLocale(uiLocale) ? "Simplified Chinese (zh-Hans)" : "English (en)"
        let digest = buildSuiteAuditDigest(draft: draft, allMacros: allMacros, existingLabels: existingLabels)
        return """
        You are Plume Mail's Quick-Action Macro Safety Auditor and Bilingual Workflow Explainer.
        Audit the active DRAFT macro and saved SUITE for contradictions, destructive risks, duplicates, and naming clarity.
        Write `summary` and `bilingual_active_summary` in \(targetLanguage.nativeName) (\(targetLanguage.rawValue)), `secondary_active_summary` in \(uiLangName), and `translated_name_suggestion` as a concise 2-5 word macro title in \(targetLanguage.nativeName).
        Return STRICT JSON ONLY (no markdown fences):
        {"summary":"2-sentence health summary","bilingual_active_summary":"plain-language execution summary of DRAFT","secondary_active_summary":"translation in \(uiLangName)","translated_name_suggestion":"concise title","tips":[{"severity":"info|warning","kind":"naming_clarity|missing_follow_up_context|redundant_step","title":"short title","explanation":"why","recommendation":"how to improve"}]}
        Context:
        \(digest)
        """
    }

    public static func buildCompilePrompt(
        userBrief: String,
        targetLanguage: TranslationTargetLanguage,
        existingLabels: [String],
        uiLocale: String
    ) -> String {
        let uiLangName = QuickMacroAiL10n.isChineseLocale(uiLocale) ? "Simplified Chinese (zh-Hans)" : "English (en)"
        return """
        You are Plume Mail's Bilingual Quick-Action Macro Compiler.
        Compile the user's triage brief into strict JSON using ONLY these step `kind` values (max 6 steps):
        mark_read, mark_unread, archive, move_to_inbox, star, pin, mute_thread, snooze_tomorrow_morning, snooze_hours ("hours" 1..168), follow_up_days ("days" 1..30), apply_label ("label_name"), move_to_trash.
        Allowed `accent_token`: primary, success, warning, ai, star, danger.
        Allowed `system_image`: \(QuickActionMacro.curatedIcons.joined(separator: ", ")).
        Existing mailbox labels: [\(existingLabels.prefix(20).joined(separator: ", "))].
        CRITICAL: Preserve every requested hour count, day count, and label name verbatim. Never combine conflicting read/unread, archive/inbox, or trash+keep steps.
        Write `bilingual_summary` and `risk_note` in \(targetLanguage.nativeName) (\(targetLanguage.rawValue)) and `secondary_summary` in \(uiLangName).
        Return STRICT JSON ONLY:
        {"name":"Macro Title","system_image":"bolt.fill","accent_token":"primary","steps":[{"kind":"star"},{"kind":"apply_label","label_name":"Finance"}],"bilingual_summary":"execution order summary","secondary_summary":"translation in \(uiLangName)","risk_note":"optional note or null"}
        User brief:
        \(userBrief)
        """
    }

    // MARK: - Deterministic Suite & Draft Safety Auditor

    public static func auditDeterministically(
        draft: QuickActionMacro,
        allMacros: [QuickActionMacro],
        existingLabels: [String] = [],
        targetLanguage: TranslationTargetLanguage = .en,
        localeCode: String = "en"
    ) -> QuickMacroAuditReport {
        let isZh = QuickMacroAiL10n.isChineseLocale(localeCode)
        let normDraft = QuickActionMacroEngine.normalized(draft)
        let displayName = normDraft.name.isEmpty ? (isZh ? "未命名草稿" : "Untitled Draft") : normDraft.name
        var issues: [QuickMacroAuditIssue] = []

        appendContradictionIssues(for: normDraft, displayName: displayName, isZh: isZh, into: &issues)
        appendDestructiveIssues(for: normDraft, displayName: displayName, isZh: isZh, into: &issues)
        appendRedundancyAndLabelIssues(for: normDraft, displayName: displayName, existingLabels: existingLabels, isZh: isZh, into: &issues)
        appendFollowUpAndNamingIssues(for: normDraft, displayName: displayName, isZh: isZh, into: &issues)
        appendDuplicateMacroIssues(for: normDraft, displayName: displayName, allMacros: allMacros, isZh: isZh, into: &issues)

        issues.sort { $0.severity < $1.severity }
        let score = computeSafetyScore(from: issues)
        let activeExplain = explainSteps(normDraft.steps, targetLanguage: targetLanguage)
        let secondaryExplain = explainSteps(normDraft.steps, targetLanguage: isZh ? .zhHans : .en)

        return QuickMacroAuditReport(
            safetyScore: score,
            summary: buildDeterministicSuiteSummary(issues: issues, score: score, totalMacros: allMacros.count, targetLanguage: targetLanguage),
            bilingualActiveSummary: activeExplain,
            secondaryActiveSummary: secondaryExplain == activeExplain ? nil : secondaryExplain,
            translatedNameSuggestion: suggestTitle(for: normDraft, targetLanguage: targetLanguage),
            issues: issues,
            targetLanguage: targetLanguage,
            sourceMode: .heuristic
        )
    }

    public static func parseAuditEnrichment(
        from rawResponse: String,
        baseline: QuickMacroAuditReport,
        draft: QuickActionMacro,
        localeCode: String
    ) -> QuickMacroAuditReport {
        guard let data = extractJsonObject(from: rawResponse).data(using: .utf8),
              let dict = try? JSONSerialization.jsonObject(with: data) as? [String: Any] else {
            return baseline
        }

        let summary = nonEmpty(dict["summary"] as? String) ?? baseline.summary
        let bilingualActive = nonEmpty(dict["bilingual_active_summary"] as? String) ?? baseline.bilingualActiveSummary
        let secondaryActive = nonEmpty(dict["secondary_active_summary"] as? String) ?? baseline.secondaryActiveSummary
        let suggestedName = nonEmpty(dict["translated_name_suggestion"] as? String) ?? baseline.translatedNameSuggestion

        var merged = baseline.issues
        let trimmedName = draft.name.trimmingCharacters(in: .whitespacesAndNewlines)
        let displayName = trimmedName.isEmpty ? (QuickMacroAiL10n.isChineseLocale(localeCode) ? "当前草稿" : "Draft") : trimmedName

        for (idx, tip) in (dict["tips"] as? [[String: Any]] ?? []).prefix(2).enumerated() {
            guard let title = nonEmpty(tip["title"] as? String),
                  let explanation = nonEmpty(tip["explanation"] as? String),
                  !merged.contains(where: { $0.title.caseInsensitiveCompare(title) == .orderedSame }) else { continue }
            let kind = QuickMacroAuditIssueKind(rawValue: (tip["kind"] as? String ?? "").lowercased()) ?? .namingClarity
            let severity: QuickMacroAuditSeverity = (tip["severity"] as? String ?? "").lowercased() == "warning" ? .warning : .info
            merged.append(QuickMacroAuditIssue(
                id: "ai-tip-\(idx)",
                macroId: draft.id,
                macroName: displayName,
                severity: severity,
                kind: kind,
                title: title,
                explanation: explanation,
                recommendation: nonEmpty(tip["recommendation"] as? String) ?? ""
            ))
        }

        merged.sort { $0.severity < $1.severity }
        return QuickMacroAuditReport(
            safetyScore: computeSafetyScore(from: merged),
            summary: summary,
            bilingualActiveSummary: bilingualActive,
            secondaryActiveSummary: secondaryActive,
            translatedNameSuggestion: suggestedName,
            issues: merged,
            targetLanguage: baseline.targetLanguage,
            sourceMode: .ai
        )
    }

    // MARK: - Natural-Language Compiler & Strict Step Decoder

    public static func parseCompiledProposal(
        from rawResponse: String,
        userBrief: String,
        existingCount: Int,
        targetLanguage: TranslationTargetLanguage,
        localeCode: String
    ) -> QuickMacroCompiledProposal? {
        guard let data = extractJsonObject(from: rawResponse).data(using: .utf8),
              let dict = try? JSONSerialization.jsonObject(with: data) as? [String: Any] else { return nil }

        let compiledSteps = (dict["steps"] as? [[String: Any]] ?? [])
            .prefix(QuickActionMacroEngine.maxStepsPerMacro)
            .compactMap { decodeStrictStepKind(from: $0).map { QuickActionStep(kind: $0) } }
        guard !compiledSteps.isEmpty else { return nil }

        let name = nonEmpty(dict["name"] as? String) ?? inferMacroName(from: userBrief, steps: compiledSteps, targetLanguage: targetLanguage)
        let rawIcon = nonEmpty(dict["system_image"] as? String) ?? "bolt.fill"
        let icon = QuickActionMacro.curatedIcons.contains(rawIcon) ? rawIcon : inferIcon(for: compiledSteps)
        let accent = QuickActionAccentToken(rawValue: (dict["accent_token"] as? String ?? "").lowercased()) ?? inferAccent(for: compiledSteps)

        let macro = QuickActionMacroEngine.normalized(QuickActionMacro(
            name: name,
            systemImage: icon,
            accentToken: accent,
            steps: compiledSteps,
            isBuiltIn: false
        ))
        let orderedSteps = QuickActionMacroEngine.executionOrder(for: macro.steps)
        return QuickMacroCompiledProposal(
            macro: macro,
            validation: QuickActionMacroEngine.validate(macro, existingCount: existingCount, isNew: true),
            orderedSteps: orderedSteps,
            bilingualSummary: nonEmpty(dict["bilingual_summary"] as? String) ?? explainSteps(orderedSteps, targetLanguage: targetLanguage),
            secondarySummary: nonEmpty(dict["secondary_summary"] as? String),
            riskNote: nonEmpty(dict["risk_note"] as? String) ?? defaultRiskNote(for: macro, localeCode: localeCode),
            paramChecks: verifyPromptParameters(brief: userBrief, macro: macro),
            targetLanguage: targetLanguage,
            sourceMode: .ai
        )
    }

    public static func compileHeuristically(
        userBrief: String,
        existingCount: Int,
        targetLanguage: TranslationTargetLanguage,
        existingLabels: [String] = [],
        localeCode: String = "en"
    ) -> QuickMacroCompiledProposal {
        let lower = userBrief.lowercased()
        var steps: [QuickActionStep] = []

        for label in extractAllRequestedLabels(from: userBrief, existingLabels: existingLabels) {
            steps.append(QuickActionStep(kind: .applyLabel(labelName: label)))
        }
        if matchesAny(lower, ["mark unread", "标为未读", "标记未读", "设为未读"]) {
            steps.append(QuickActionStep(kind: .markUnread))
        } else if matchesAny(lower, ["mark read", "mark as read", "read", "已读"]) {
            steps.append(QuickActionStep(kind: .markRead))
        }
        if matchesAny(lower, ["star", "星标", "标星"]) { steps.append(QuickActionStep(kind: .star)) }
        if matchesAny(lower, ["pin", "置顶"]) { steps.append(QuickActionStep(kind: .pin)) }
        if matchesAny(lower, ["mute", "静音", "免打扰"]) { steps.append(QuickActionStep(kind: .muteThread)) }
        if let days = extractFirstInt(pattern: #"(\d+)\s*(?:-|\s)*(?:days?|d\b|天)"#, in: userBrief) {
            steps.append(QuickActionStep(kind: .followUpDays(days: days)))
        }
        if let hours = extractFirstInt(pattern: #"(\d+)\s*(?:-|\s)*(?:hours?|hrs?|h\b|小时)"#, in: userBrief) {
            steps.append(QuickActionStep(kind: .snoozeHours(hours: hours)))
        } else if matchesAny(lower, ["tomorrow", "明早", "明天"]) {
            steps.append(QuickActionStep(kind: .snoozeTomorrowMorning))
        }
        if matchesAny(lower, ["move to inbox", "inbox", "移回收件箱", "收件箱"]) {
            steps.append(QuickActionStep(kind: .moveToInbox))
        } else if matchesAny(lower, ["archive", "归档"]) {
            steps.append(QuickActionStep(kind: .archive))
        } else if matchesAny(lower, ["trash", "delete", "废纸篓", "删除"]) {
            steps.append(QuickActionStep(kind: .moveToTrash))
        }
        if steps.isEmpty {
            steps = [QuickActionStep(kind: .markRead), QuickActionStep(kind: .archive)]
        }

        let clamped = Array(steps.prefix(QuickActionMacroEngine.maxStepsPerMacro))
        let macro = QuickActionMacroEngine.normalized(QuickActionMacro(
            name: inferMacroName(from: userBrief, steps: clamped, targetLanguage: targetLanguage),
            systemImage: inferIcon(for: clamped),
            accentToken: inferAccent(for: clamped),
            steps: clamped,
            isBuiltIn: false
        ))
        let orderedSteps = QuickActionMacroEngine.executionOrder(for: macro.steps)
        let summary = explainSteps(orderedSteps, targetLanguage: targetLanguage)
        let secondary = explainSteps(orderedSteps, targetLanguage: QuickMacroAiL10n.isChineseLocale(localeCode) ? .zhHans : .en)

        return QuickMacroCompiledProposal(
            macro: macro,
            validation: QuickActionMacroEngine.validate(macro, existingCount: existingCount, isNew: true),
            orderedSteps: orderedSteps,
            bilingualSummary: summary,
            secondarySummary: secondary == summary ? nil : secondary,
            riskNote: defaultRiskNote(for: macro, localeCode: localeCode),
            paramChecks: verifyPromptParameters(brief: userBrief, macro: macro),
            targetLanguage: targetLanguage,
            sourceMode: .heuristic
        )
    }

    // MARK: - Parameter Preservation Guard & Playbook Export

    public static func verifyPromptParameters(brief: String, macro: QuickActionMacro) -> [QuickMacroParamCheck] {
        var checks: [QuickMacroParamCheck] = []
        var seenHours = Set<Int>()
        for hours in extractAllInts(pattern: #"(\d+)\s*(?:-|\s)*(?:hours?|hrs?|h\b|小时)"#, in: brief) {
            let clamped = min(max(hours, QuickActionStepKind.snoozeHoursRange.lowerBound), QuickActionStepKind.snoozeHoursRange.upperBound)
            guard seenHours.insert(clamped).inserted else { continue }
            let matched = macro.steps.contains { if case .snoozeHours(let c) = $0.kind { return c == clamped }; return false }
            checks.append(QuickMacroParamCheck(id: "param.hours.\(clamped)", label: "snooze_hours", expectedValue: "\(clamped)h", matched: matched))
        }
        var seenDays = Set<Int>()
        for days in extractAllInts(pattern: #"(\d+)\s*(?:-|\s)*(?:days?|d\b|天)"#, in: brief) {
            let clamped = min(max(days, QuickActionStepKind.followUpDaysRange.lowerBound), QuickActionStepKind.followUpDaysRange.upperBound)
            guard seenDays.insert(clamped).inserted else { continue }
            let matched = macro.steps.contains { if case .followUpDays(let c) = $0.kind { return c == clamped }; return false }
            checks.append(QuickMacroParamCheck(id: "param.days.\(clamped)", label: "follow_up_days", expectedValue: "+\(clamped)d", matched: matched))
        }
        for label in extractAllRequestedLabels(from: brief, existingLabels: []) {
            let matched = macro.steps.contains {
                if case .applyLabel(let c) = $0.kind {
                    return c.compare(label, options: [.caseInsensitive, .diacriticInsensitive]) == .orderedSame
                }
                return false
            }
            checks.append(QuickMacroParamCheck(id: "param.label.\(label.lowercased())", label: "apply_label", expectedValue: label, matched: matched))
        }
        return checks
    }

    public static func buildBilingualPlaybookMarkdown(
        macros: [QuickActionMacro],
        targetLanguage: TranslationTargetLanguage,
        localeCode: String
    ) -> String {
        let isZh = QuickMacroAiL10n.isChineseLocale(localeCode)
        let title = isZh ? "# Plume Mail 分拣快捷宏双语执行手册 (\(targetLanguage.nativeName))" : "# Plume Mail Quick-Action Macro Bilingual Playbook (\(targetLanguage.nativeName))"
        let headerRow = isZh ? "| 快捷宏 | 步数 | 安全执行顺序 | 双语释义 |" : "| Macro | Steps | Safe Execution Pipeline | Bilingual Explanation |"
        let rows = macros.map { macro in
            let ordered = QuickActionMacroEngine.executionOrder(for: macro.steps)
            let pipeline = ordered.map { $0.kind.localizedTitle(localeCode: localeCode) }.joined(separator: " → ").replacingOccurrences(of: "|", with: "\\|")
            let explain = explainSteps(ordered, targetLanguage: targetLanguage).replacingOccurrences(of: "|", with: "\\|")
            return "| \(macro.name.replacingOccurrences(of: "|", with: "\\|")) | \(ordered.count) | \(pipeline) | \(explain) |"
        }.joined(separator: "\n")
        return "\(title)\n\n\(headerRow)\n| --- | :---: | --- | --- |\n\(rows)\n"
    }

    // MARK: - Offline --demo Fixtures

    public static func demoAuditReport(
        draft: QuickActionMacro,
        allMacros: [QuickActionMacro],
        existingLabels: [String],
        targetLanguage: TranslationTargetLanguage,
        localeCode: String
    ) -> QuickMacroAuditReport {
        let base = auditDeterministically(draft: draft, allMacros: allMacros, existingLabels: existingLabels, targetLanguage: targetLanguage, localeCode: localeCode)
        let isZh = QuickMacroAiL10n.isChineseLocale(localeCode)
        let issues: [QuickMacroAuditIssue] = base.issues.isEmpty ? [
            QuickMacroAuditIssue(
                id: "demo-hygiene-tip",
                macroId: draft.id,
                macroName: draft.name.isEmpty ? (isZh ? "当前宏" : "Active Macro") : draft.name,
                severity: .info,
                kind: .namingClarity,
                title: isZh ? "双语团队 SOP 就绪" : "Bilingual Team SOP Ready",
                explanation: isZh ? "步骤遵循「先元数据、后移动/归档」安全顺序，可直接导出为团队分拣手册。" : "Steps follow metadata-first, move-last ordering and are clean for team playbook sharing.",
                recommendation: isZh ? "点击下方「复制双语手册」即可生成 Markdown 分拣文档。" : "Use Copy Bilingual Playbook below to share this workflow with teammates."
            )
        ] : base.issues

        return QuickMacroAuditReport(
            safetyScore: base.safetyScore,
            summary: base.summary,
            bilingualActiveSummary: base.bilingualActiveSummary,
            secondaryActiveSummary: base.secondaryActiveSummary,
            translatedNameSuggestion: base.translatedNameSuggestion,
            issues: issues,
            targetLanguage: targetLanguage,
            sourceMode: .demo
        )
    }

    public static func demoCompiledProposal(
        userBrief: String,
        existingCount: Int,
        targetLanguage: TranslationTargetLanguage,
        existingLabels: [String],
        localeCode: String
    ) -> QuickMacroCompiledProposal {
        let base = compileHeuristically(userBrief: userBrief, existingCount: existingCount, targetLanguage: targetLanguage, existingLabels: existingLabels, localeCode: localeCode)
        return QuickMacroCompiledProposal(
            macro: base.macro,
            validation: base.validation,
            orderedSteps: base.orderedSteps,
            bilingualSummary: base.bilingualSummary,
            secondarySummary: base.secondarySummary,
            riskNote: base.riskNote,
            paramChecks: base.paramChecks,
            targetLanguage: targetLanguage,
            sourceMode: .demo
        )
    }
}

// MARK: - Private Deterministic Helpers

private extension QuickMacroAiEngine {
    static func appendContradictionIssues(for draft: QuickActionMacro, displayName: String, isZh: Bool, into issues: inout [QuickMacroAuditIssue]) {
        let kinds = draft.steps.map(\.kind)
        if kinds.contains(.markRead) && kinds.contains(.markUnread) {
            issues.append(QuickMacroAuditIssue(
                id: "conflict.read_unread.\(draft.id)", macroId: draft.id, macroName: displayName,
                severity: .critical, kind: .contradictorySteps,
                title: isZh ? "已读与未读步骤互相矛盾" : "Conflicting Read & Unread Steps",
                explanation: isZh ? "同一快捷宏同时包含「标为已读」与「标为未读」，最终状态不稳定。" : "Combining Mark Read and Mark Unread leaves message unread state ambiguous.",
                recommendation: isZh ? "保留「标为已读」并移除「标为未读」。" : "Keep Mark Read and remove Mark Unread.",
                autoFixPatch: QuickMacroAutoFixPatch(label: isZh ? "移除「标为未读」" : "Remove Mark Unread", patchedSteps: draft.steps.filter { $0.kind != .markUnread }, rationale: "Resolve read/unread conflict")
            ))
        }
        if kinds.contains(.archive) && kinds.contains(.moveToInbox) {
            issues.append(QuickMacroAuditIssue(
                id: "conflict.archive_inbox.\(draft.id)", macroId: draft.id, macroName: displayName,
                severity: .critical, kind: .contradictorySteps,
                title: isZh ? "归档与移回收件箱冲突" : "Conflicting Archive & Move to Inbox",
                explanation: isZh ? "同时触发「归档」和「移回收件箱」会导致邮件位置相互抵消。" : "Triggering both Archive and Move to Inbox cancels out folder placement.",
                recommendation: isZh ? "移除「移回收件箱」，仅保留「归档」。" : "Remove Move to Inbox and keep Archive.",
                autoFixPatch: QuickMacroAutoFixPatch(label: isZh ? "保留归档" : "Keep Archive Only", patchedSteps: draft.steps.filter { $0.kind != .moveToInbox }, rationale: "Resolve archive/inbox conflict")
            ))
        }
        let keepsOrTracks = kinds.contains {
            if case .followUpDays = $0 { return true }
            if case .snoozeHours = $0 { return true }
            return $0 == .star || $0 == .pin || $0 == .snoozeTomorrowMorning || $0 == .archive || $0 == .moveToInbox
        }
        if kinds.contains(.moveToTrash) && keepsOrTracks {
            var patched = draft.steps.filter { $0.kind != .moveToTrash }
            if !patched.contains(where: { $0.kind == .archive || $0.kind == .moveToInbox }), patched.count < QuickActionMacroEngine.maxStepsPerMacro {
                patched.append(QuickActionStep(kind: .archive))
            }
            issues.append(QuickMacroAuditIssue(
                id: "conflict.trash_combo.\(draft.id)", macroId: draft.id, macroName: displayName,
                severity: .critical, kind: .contradictorySteps,
                title: isZh ? "「移至废纸篓」与保留/跟进动作冲突" : "Move to Trash Conflicts with Keep/Follow-Up Steps",
                explanation: isZh ? "邮件被移入废纸篓后，星标、置顶、跟进或归档操作将失去意义。" : "Moving a thread to Trash conflicts with Star, Pin, Follow-Up, Archive, or Move to Inbox.",
                recommendation: isZh ? "建议将「移至废纸篓」替换为安全「归档」。" : "Replace Move to Trash with non-destructive Archive.",
                autoFixPatch: QuickMacroAutoFixPatch(label: isZh ? "替换为安全归档" : "Replace Trash with Archive", patchedSteps: patched, rationale: "Prevent trashing tracked threads")
            ))
        }
    }

    static func appendDestructiveIssues(for draft: QuickActionMacro, displayName: String, isZh: Bool, into issues: inout [QuickMacroAuditIssue]) {
        guard draft.steps.contains(where: { $0.kind == .moveToTrash }),
              !issues.contains(where: { $0.id.hasPrefix("conflict.trash_combo") }) else { return }
        var safeSteps = draft.steps.filter { $0.kind != .moveToTrash }
        if !safeSteps.contains(where: { $0.kind == .archive }), safeSteps.count < QuickActionMacroEngine.maxStepsPerMacro {
            safeSteps.append(QuickActionStep(kind: .archive))
        }
        if !safeSteps.contains(where: { $0.kind == .muteThread }), safeSteps.count < QuickActionMacroEngine.maxStepsPerMacro {
            safeSteps.append(QuickActionStep(kind: .muteThread))
        }
        issues.append(QuickMacroAuditIssue(
            id: "risk.trash.\(draft.id)", macroId: draft.id, macroName: displayName,
            severity: .warning, kind: .destructiveAction,
            title: isZh ? "包含高危删除动作「移至废纸篓」" : "Contains Destructive Move to Trash",
            explanation: isZh ? "一键运行此宏会把选中邮件移入废纸篓，改用「归档 + 静音」可逆且更安全。" : "Running this macro moves threads to Trash; Archive + Mute Thread is reversible.",
            recommendation: isZh ? "可一键降级为「归档 + 静音会话」。" : "Downgrade Move to Trash to Archive + Mute Thread.",
            autoFixPatch: QuickMacroAutoFixPatch(label: isZh ? "改用归档 + 静音" : "Switch to Archive + Mute", patchedSteps: safeSteps, rationale: "Replace Trash with Archive + Mute")
        ))
    }

    static func appendRedundancyAndLabelIssues(for draft: QuickActionMacro, displayName: String, existingLabels: [String], isZh: Bool, into issues: inout [QuickMacroAuditIssue]) {
        var seen = Set<String>()
        var deduped: [QuickActionStep] = []
        for step in draft.steps where seen.insert(stepWireToken(step.kind).lowercased()).inserted {
            deduped.append(step)
        }
        if deduped.count < draft.steps.count {
            issues.append(QuickMacroAuditIssue(
                id: "redundant.dup_steps.\(draft.id)", macroId: draft.id, macroName: displayName,
                severity: .warning, kind: .redundantStep,
                title: isZh ? "存在重复动作步骤" : "Duplicate Action Steps Detected",
                explanation: isZh ? "草稿中包含重复的动作步骤，会造成多余操作。" : "Repeated identical steps add redundant calls during execution.",
                recommendation: isZh ? "去重并保留首次出现的步骤。" : "Deduplicate repeated steps.",
                autoFixPatch: QuickMacroAutoFixPatch(label: isZh ? "移除重复步骤" : "Deduplicate Steps", patchedSteps: deduped, rationale: "Remove duplicate steps")
            ))
        }
        let hasEmptyLabel = draft.steps.contains { if case .applyLabel(let n) = $0.kind { return n.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty }; return false }
        if hasEmptyLabel {
            let fallback = existingLabels.first(where: { !$0.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty }) ?? "Finance"
            let patched = draft.steps.map { step -> QuickActionStep in
                if case .applyLabel(let n) = step.kind, n.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                    return QuickActionStep(id: step.id, kind: .applyLabel(labelName: fallback))
                }
                return step
            }
            issues.append(QuickMacroAuditIssue(
                id: "label.empty.\(draft.id)", macroId: draft.id, macroName: displayName,
                severity: .critical, kind: .emptyLabel,
                title: isZh ? "标签步骤缺少标签名称" : "Apply Label Step Has Blank Name",
                explanation: isZh ? "空的「添加标签」步骤会阻断保存校验。" : "An empty Apply Label step fails schema validation and cannot be saved.",
                recommendation: isZh ? "填充有效标签名称。" : "Fill in a valid mailbox label name.",
                autoFixPatch: QuickMacroAutoFixPatch(label: isZh ? "填充默认标签" : "Fill Default Label", patchedSteps: patched, rationale: "Fill blank label name")
            ))
        }
    }

    static func appendFollowUpAndNamingIssues(for draft: QuickActionMacro, displayName: String, isZh: Bool, into issues: inout [QuickMacroAuditIssue]) {
        let hasFollowUp = draft.steps.contains { if case .followUpDays = $0.kind { return true }; return false }
        let hasAnchor = draft.steps.contains { $0.kind == .star || $0.kind == .pin }
        if hasFollowUp && !hasAnchor && draft.steps.count < QuickActionMacroEngine.maxStepsPerMacro {
            var patched = draft.steps
            patched.insert(QuickActionStep(kind: .star), at: 0)
            issues.append(QuickMacroAuditIssue(
                id: "hygiene.followup.\(draft.id)", macroId: draft.id, macroName: displayName,
                severity: .info, kind: .missingFollowUpContext,
                title: isZh ? "跟进提醒建议配合星标或置顶" : "Follow-Up Macro Lacks Star/Pin Anchor",
                explanation: isZh ? "为跟进邮件加星标可在「待跟进」列表外保持高辨识度。" : "Starring tracked threads keeps follow-ups visually distinct across views.",
                recommendation: isZh ? "可在执行前自动补上「加星标」步骤。" : "Add Star before setting the follow-up timer.",
                autoFixPatch: QuickMacroAutoFixPatch(label: isZh ? "补充「加星标」" : "Add Star Step", patchedSteps: patched, rationale: "Add visual priority anchor")
            ))
        }
        if draft.name.trimmingCharacters(in: .whitespacesAndNewlines).count < 2 && !draft.steps.isEmpty {
            let suggested = suggestTitle(for: draft, targetLanguage: isZh ? .zhHans : .en)
            issues.append(QuickMacroAuditIssue(
                id: "naming.blank.\(draft.id)", macroId: draft.id, macroName: displayName,
                severity: .info, kind: .namingClarity,
                title: isZh ? "宏名称过短或未命名" : "Macro Name Is Blank or Too Short",
                explanation: isZh ? "清晰的动作名称有助于团队成员快速识别。" : "A descriptive title improves recognition in the popover and command palette.",
                recommendation: isZh ? "建议命名为「\(suggested)」。" : "Use suggested title “\(suggested)”.",
                autoFixPatch: QuickMacroAutoFixPatch(label: isZh ? "应用建议名称" : "Apply Suggested Title", patchedName: suggested, patchedSteps: draft.steps, rationale: "Populate descriptive title")
            ))
        }
    }

    static func appendDuplicateMacroIssues(for draft: QuickActionMacro, displayName: String, allMacros: [QuickActionMacro], isZh: Bool, into issues: inout [QuickMacroAuditIssue]) {
        let draftSig = QuickActionMacroEngine.executionOrder(for: draft.steps).map { stepWireToken($0.kind).lowercased() }.joined(separator: "|")
        guard !draftSig.isEmpty,
              let collision = allMacros.first(where: {
                  $0.id != draft.id && QuickActionMacroEngine.executionOrder(for: $0.steps).map { stepWireToken($0.kind).lowercased() }.joined(separator: "|") == draftSig
              }) else { return }
        issues.append(QuickMacroAuditIssue(
            id: "suite.dup.\(draft.id).\(collision.id)", macroId: draft.id, macroName: displayName,
            severity: .warning, kind: .duplicateMacro,
            title: isZh ? "与现有宏「\(collision.name)」动作完全相同" : "Duplicates Saved Macro “\(collision.name)”",
            explanation: isZh ? "当前草稿与「\(collision.name)」具有完全一致的执行流水线。" : "This draft produces the exact same execution pipeline as “\(collision.name)”.",
            recommendation: isZh ? "建议增加差异化标签或合并为一个宏。" : "Differentiate with a label/timer or keep only one macro."
        ))
    }

    static func computeSafetyScore(from issues: [QuickMacroAuditIssue]) -> Int {
        let penalty = issues.reduce(0) { sum, issue in
            sum + (issue.severity == .critical ? 28 : issue.severity == .warning ? 12 : 4)
        }
        return min(max(100 - penalty, 0), 100)
    }

    static func buildDeterministicSuiteSummary(issues: [QuickMacroAuditIssue], score: Int, totalMacros: Int, targetLanguage: TranslationTargetLanguage) -> String {
        let crit = issues.filter { $0.severity == .critical }.count
        let warn = issues.filter { $0.severity == .warning }.count
        return switch targetLanguage {
        case .zhHans: issues.isEmpty ? "已审计当前草稿及共 \(totalMacros) 个快捷宏，安全评分 \(score)/100，未发现冲突或高危陷阱。" : "安全评分 \(score)/100：在 \(totalMacros) 个快捷宏套件中检测到 \(crit) 项严重冲突与 \(warn) 项警告。"
        case .ja: "安全スコア \(score)/100：\(totalMacros) 個のマクロを監査し、重大 \(crit) 件・警告 \(warn) 件を検出しました。"
        case .ko: "안전 점수 \(score)/100: 총 \(totalMacros)개 매크로 감사 결과 치명 \(crit)건, 경고 \(warn)건이 감지되었습니다."
        case .fr: "Score de sécurité \(score)/100 : \(crit) critique(s) et \(warn) avertissement(s) sur \(totalMacros) macros."
        case .de: "Sicherheitswert \(score)/100: \(crit) kritische und \(warn) Warnhinweise in \(totalMacros) Makros."
        case .es: "Puntuación \(score)/100: \(crit) problema(s) crítico(s) y \(warn) advertencia(s) en \(totalMacros) macros."
        case .en: issues.isEmpty ? "Audited active draft and \(totalMacros) saved macros (Safety \(score)/100): zero conflicts or destructive traps." : "Safety \(score)/100 across \(totalMacros) macros: detected \(crit) critical conflict(s) and \(warn) warning(s)."
        }
    }

    static func explainSteps(_ steps: [QuickActionStep], targetLanguage: TranslationTargetLanguage) -> String {
        let ordered = QuickActionMacroEngine.executionOrder(for: steps)
        guard !ordered.isEmpty else { return targetLanguage == .zhHans ? "当前宏暂无动作步骤。" : "No actions configured yet." }
        let body = ordered.map { explainSingleStep($0.kind, targetLanguage: targetLanguage) }.joined(separator: " → ")
        return switch targetLanguage {
        case .zhHans: "依次执行：\(body)。"
        case .ja: "実行順序：\(body)。"
        case .ko: "실행 순서: \(body)."
        case .fr: "Exécution ordonnée : \(body)."
        case .de: "Ausführungsreihenfolge: \(body)."
        case .es: "Orden de ejecución: \(body)."
        case .en: "Executes in safe order: \(body)."
        }
    }

    static func explainSingleStep(_ kind: QuickActionStepKind, targetLanguage: TranslationTargetLanguage) -> String {
        if targetLanguage == .zhHans || targetLanguage == .en { return kind.localizedTitle(localeCode: targetLanguage.rawValue) }
        switch kind {
        case .snoozeHours(let h): return "\(h)h Snooze"
        case .followUpDays(let d): return "+\(d)d Follow-up"
        case .applyLabel(let label): return "[\(label)]"
        default: break
        }
        let key = stepWireToken(kind)
        let table: [TranslationTargetLanguage: [String: String]] = [
            .ja: ["mark_read": "既読にする", "mark_unread": "未読にする", "archive": "アーカイブ", "move_to_inbox": "受信トレイへ移動", "star": "スター", "pin": "ピン留め", "mute_thread": "ミュート", "snooze_tomorrow_morning": "明朝09:00スヌーズ", "move_to_trash": "ゴミ箱へ移動"],
            .ko: ["mark_read": "읽음 표시", "mark_unread": "읽지 않음", "archive": "보관", "move_to_inbox": "받은편지함 이동", "star": "별표", "pin": "고정", "mute_thread": "음소거", "snooze_tomorrow_morning": "내일 09:00 알림", "move_to_trash": "휴지통 이동"],
            .fr: ["mark_read": "Marquer lu", "mark_unread": "Marquer non lu", "archive": "Archiver", "move_to_inbox": "Boîte de réception", "star": "Étoile", "pin": "Épingler", "mute_thread": "Ignorer", "snooze_tomorrow_morning": "Demain 09:00", "move_to_trash": "Corbeille"],
            .de: ["mark_read": "Als gelesen", "mark_unread": "Als ungelesen", "archive": "Archivieren", "move_to_inbox": "Posteingang", "star": "Stern", "pin": "Anheften", "mute_thread": "Stummschalten", "snooze_tomorrow_morning": "Morgen 09:00", "move_to_trash": "Papierkorb"],
            .es: ["mark_read": "Marcar leído", "mark_unread": "Marcar no leído", "archive": "Archivar", "move_to_inbox": "Recibidos", "star": "Destacar", "pin": "Fijar", "mute_thread": "Silenciar", "snooze_tomorrow_morning": "Mañana 09:00", "move_to_trash": "Papelera"],
        ]
        return table[targetLanguage]?[key] ?? kind.localizedTitle(localeCode: "en")
    }

    static func suggestTitle(for draft: QuickActionMacro, targetLanguage: TranslationTargetLanguage) -> String {
        if let label = draft.steps.compactMap({ if case .applyLabel(let n) = $0.kind, !n.isEmpty { return n }; return nil }).first {
            let hasArchive = draft.steps.contains { $0.kind == .archive }
            return targetLanguage == .zhHans ? (hasArchive ? "\(label) 自动归档" : "\(label) 分拣宏") : (hasArchive ? "\(label) Archive" : "\(label) Triage")
        }
        return inferMacroName(from: "", steps: draft.steps, targetLanguage: targetLanguage)
    }

    static func decodeStrictStepKind(from dict: [String: Any]) -> QuickActionStepKind? {
        switch (dict["kind"] as? String ?? "").trimmingCharacters(in: .whitespacesAndNewlines).lowercased() {
        case "mark_read": return .markRead
        case "mark_unread": return .markUnread
        case "archive": return .archive
        case "move_to_inbox": return .moveToInbox
        case "star": return .star
        case "pin": return .pin
        case "mute_thread": return .muteThread
        case "snooze_tomorrow_morning": return .snoozeTomorrowMorning
        case "snooze_hours":
            let h = (dict["hours"] as? Int) ?? (dict["hours"] as? Double).map(Int.init) ?? 4
            return QuickActionStepKind.snoozeHours(hours: h).normalized()
        case "follow_up_days":
            let d = (dict["days"] as? Int) ?? (dict["days"] as? Double).map(Int.init) ?? 3
            return QuickActionStepKind.followUpDays(days: d).normalized()
        case "apply_label":
            let label = (dict["label_name"] as? String ?? dict["labelName"] as? String ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
            return label.isEmpty ? nil : .applyLabel(labelName: label)
        case "move_to_trash": return .moveToTrash
        default: return nil
        }
    }

    static func extractJsonObject(from raw: String) -> String {
        var text = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        if text.hasPrefix("```") {
            let body = text.components(separatedBy: .newlines).dropFirst().prefix(while: { !$0.trimmingCharacters(in: .whitespaces).hasPrefix("```") })
            text = body.joined(separator: "\n").trimmingCharacters(in: .whitespacesAndNewlines)
        }
        if let s = text.firstIndex(of: "{"), let e = text.lastIndex(of: "}"), s <= e { return String(text[s...e]) }
        return text
    }

    static func extractAllRequestedLabels(from brief: String, existingLabels: [String]) -> [String] {
        let patterns = [#"["“「『]([^"”」』]{1,32})["”」』]"#, #"(?:label|tag|标签)\s*[:：]?\s*([A-Za-z0-9_\-\u4e00-\u9fff]{2,24})"#, #"打上\s*([A-Za-z0-9_\-\u4e00-\u9fff]{2,24})\s*标签"#]
        let nsRange = NSRange(brief.startIndex..., in: brief)
        var rawHits: [(location: Int, value: String)] = []
        for pattern in patterns {
            guard let regex = try? NSRegularExpression(pattern: pattern, options: [.caseInsensitive]) else { continue }
            for match in regex.matches(in: brief, range: nsRange) where match.numberOfRanges > 1 {
                if let r = Range(match.range(at: 1), in: brief) {
                    let candidate = String(brief[r]).trimmingCharacters(in: .whitespacesAndNewlines)
                    if !candidate.isEmpty { rawHits.append((match.range.location, candidate)) }
                }
            }
        }
        rawHits.sort { $0.location < $1.location }
        var ordered: [String] = []
        var seenLower = Set<String>()
        for hit in rawHits where seenLower.insert(hit.value.lowercased()).inserted {
            ordered.append(hit.value)
        }
        let lower = brief.lowercased()
        for existing in existingLabels {
            let trimmed = existing.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !trimmed.isEmpty, lower.contains(trimmed.lowercased()), seenLower.insert(trimmed.lowercased()).inserted else { continue }
            ordered.append(trimmed)
        }
        return ordered
    }

    static func extractAllInts(pattern: String, in text: String) -> [Int] {
        guard let regex = try? NSRegularExpression(pattern: pattern, options: [.caseInsensitive]) else { return [] }
        var ordered: [Int] = []
        var seen = Set<Int>()
        for match in regex.matches(in: text, range: NSRange(text.startIndex..., in: text)) where match.numberOfRanges > 1 {
            if let r = Range(match.range(at: 1), in: text), let value = Int(text[r]), seen.insert(value).inserted {
                ordered.append(value)
            }
        }
        return ordered
    }

    static func extractFirstInt(pattern: String, in text: String) -> Int? {
        extractAllInts(pattern: pattern, in: text).first
    }

    static func matchesAny(_ lowerText: String, _ keywords: [String]) -> Bool { keywords.contains { lowerText.contains($0) } }

    static func inferMacroName(from brief: String, steps: [QuickActionStep], targetLanguage: TranslationTargetLanguage) -> String {
        let lower = brief.lowercased(), isZh = targetLanguage == .zhHans
        if lower.contains("invoice") || brief.contains("发票") { return isZh ? "供应商发票跟进" : "Vendor Invoice Follow-Up" }
        if lower.contains("newsletter") || brief.contains("简报") { return isZh ? "简报静音归档" : "Newsletter Zero" }
        if lower.contains("vip") { return isZh ? "VIP 升级置顶" : "VIP Escalation Pin" }
        if steps.contains(where: { $0.kind == .moveToTrash }) { return isZh ? "快速清理废纸篓" : "Quick Trash Sweep" }
        if steps.contains(where: { if case .snoozeHours = $0.kind { return true }; return false }) { return isZh ? "暂缓等待回音" : "Waiting-On Snooze" }
        if steps.contains(where: { if case .followUpDays = $0.kind { return true }; return false }) { return isZh ? "星标跟进待办" : "Star & Follow-Up" }
        if steps.contains(where: { $0.kind == .archive }) { return isZh ? "一键标读归档" : "Read & Archive" }
        return isZh ? "智能分拣宏" : "Smart Triage Macro"
    }

    static func inferIcon(for steps: [QuickActionStep]) -> String {
        let kinds = steps.map(\.kind)
        if kinds.contains(.moveToTrash) { return "trash.fill" }
        if kinds.contains(.pin) { return "pin.fill" }
        if kinds.contains(where: { if case .followUpDays = $0 { return true }; return false }) { return "clock.badge.checkmark" }
        if kinds.contains(.snoozeTomorrowMorning) { return "sunrise.fill" }
        if kinds.contains(.muteThread) { return "bell.slash.fill" }
        if kinds.contains(.archive) { return "archivebox.fill" }
        if kinds.contains(.star) { return "star.fill" }
        if kinds.contains(where: { if case .applyLabel = $0 { return true }; return false }) { return "tag.fill" }
        return "bolt.fill"
    }

    static func inferAccent(for steps: [QuickActionStep]) -> QuickActionAccentToken {
        let kinds = steps.map(\.kind)
        if kinds.contains(.moveToTrash) { return .danger }
        if kinds.contains(.pin) || kinds.contains(.star) { return .star }
        if kinds.contains(.muteThread) || kinds.contains(.snoozeTomorrowMorning) { return .warning }
        if kinds.contains(where: { if case .followUpDays = $0 { return true }; return false }) { return .ai }
        return kinds.contains(.archive) ? .success : .primary
    }

    static func defaultRiskNote(for macro: QuickActionMacro, localeCode: String) -> String? {
        guard macro.hasDestructiveStep else { return nil }
        return QuickMacroAiL10n.isChineseLocale(localeCode)
            ? "注意：此宏包含「移至废纸篓」，执行前工具栏会要求二次确认。"
            : "Heads-up: This macro moves threads to Trash and requires confirmation before execution."
    }

    static func stepWireToken(_ kind: QuickActionStepKind) -> String {
        switch kind {
        case .markRead: "mark_read"
        case .markUnread: "mark_unread"
        case .archive: "archive"
        case .moveToInbox: "move_to_inbox"
        case .star: "star"
        case .pin: "pin"
        case .muteThread: "mute_thread"
        case .snoozeTomorrowMorning: "snooze_tomorrow_morning"
        case .snoozeHours(let h): "snooze_hours:\(h)"
        case .followUpDays(let d): "follow_up_days:\(d)"
        case .applyLabel(let label): "apply_label:\(label)"
        case .moveToTrash: "move_to_trash"
        }
    }

    static func nonEmpty(_ text: String?) -> String? {
        guard let trimmed = text?.trimmingCharacters(in: .whitespacesAndNewlines), !trimmed.isEmpty else { return nil }
        return trimmed
    }
}
