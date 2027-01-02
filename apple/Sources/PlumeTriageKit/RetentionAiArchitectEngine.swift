import Foundation
import PlumeModels

// MARK: - AI Retention Policy Architect, Bilingual Compliance Auditor & Safe-Hardening Engine

public enum RetentionAiArchitectEngine: Sendable {
    public static let cacheTTLSeconds: Int64 = 21_600 // 6 hours

    private struct CacheEnvelope<T: Codable & Sendable>: Codable, Sendable {
        let storedAtTs: Int64
        let payload: T
    }

    // MARK: - FNV-1a 64-bit SQLite KV Cache Helpers

    public static func fnv1a64Hex(_ input: String) -> String {
        var hash: UInt64 = 14_695_981_039_346_656_037
        let prime: UInt64 = 1_099_511_628_211
        for byte in input.utf8 {
            hash ^= UInt64(byte)
            hash = hash &* prime
        }
        return String(format: "%016llx", hash)
    }

    public static func compileCacheKey(intent: String, glossaryFingerprint: String, outputLocale: String) -> String {
        let lang = RetentionAiArchitectL10n.isChineseLocale(outputLocale) ? "zh-Hans" : "en"
        let normalized = intent.trimmingCharacters(in: .whitespacesAndNewlines)
        return "retention_ai_compile_v1_\(fnv1a64Hex("\(lang)|\(glossaryFingerprint)|\(normalized)"))"
    }

    public static func auditCacheKey(policies: [RetentionPolicy], glossaryFingerprint: String, outputLocale: String) -> String {
        let lang = RetentionAiArchitectL10n.isChineseLocale(outputLocale) ? "zh-Hans" : "en"
        let digest = policies.sorted { $0.id < $1.id }.map { p in
            "\(p.id):\(p.enabled):\(scopeCanonicalKey(p.scope)):\(p.olderThanDays):\(p.onlyIfRead):\(p.excludeStarred):\(p.excludePinned):\(p.excludeVip):\(p.action.rawValue)"
        }.joined(separator: "|")
        return "retention_ai_audit_v1_\(fnv1a64Hex("\(lang)|\(glossaryFingerprint)|\(digest)"))"
    }

    public static func encodeCache<T: Codable & Sendable>(
        _ payload: T,
        nowTs: Int64 = Int64(Date().timeIntervalSince1970)
    ) -> String? {
        guard let data = try? JSONEncoder().encode(CacheEnvelope(storedAtTs: nowTs, payload: payload)) else { return nil }
        return String(data: data, encoding: .utf8)
    }

    public static func decodeCache<T: Codable & Sendable>(
        _ type: T.Type,
        from json: String,
        nowTs: Int64 = Int64(Date().timeIntervalSince1970)
    ) -> T? {
        guard let data = json.data(using: .utf8),
              let envelope = try? JSONDecoder().decode(CacheEnvelope<T>.self, from: data),
              nowTs - envelope.storedAtTs <= cacheTTLSeconds
        else { return nil }
        return envelope.payload
    }

    // MARK: - Deterministic Portfolio Risk Auditor

    public static func auditLocally(
        policies: [RetentionPolicy],
        localeCode: String,
        isDemoFallback: Bool = false
    ) -> RetentionAiAuditReport {
        let active = policies.filter(\.enabled)
        let destructive = active.filter { $0.action == .trash }
        let protected = active.filter { $0.excludeStarred && $0.excludePinned && $0.excludeVip }

        var findings: [RetentionAiRiskFinding] = []
        var overlapCount = 0

        for policy in active {
            let name = policy.localizedDisplayName(localeCode: localeCode)

            // 1. Aggressive .trash short window (<= 14 days)
            if policy.action == .trash && policy.olderThanDays <= 14 {
                let isSevere = policy.olderThanDays <= 7 && policy.scope != .otp
                let patch: RetentionAiPatchAction = policy.scope == .otp ? .widenWindow30Days : .switchToArchive
                findings.append(RetentionAiRiskFinding(
                    id: "trash-window-\(policy.id)",
                    policyId: policy.id,
                    policyName: name,
                    severity: isSevere ? .highRisk : .caution,
                    kind: .aggressiveTrashShortWindow,
                    titleZh: "「\(name)」存在短周期永久删除风险（\(policy.olderThanDays) 天）",
                    titleEn: "\"\(name)\" uses an aggressive \(policy.olderThanDays)-day Trash window",
                    detailZh: "当前策略会在 \(policy.olderThanDays) 天后将匹配邮件直接移入废纸篓，短窗口下误删难以及时找回，建议改为可逆归档或放宽窗口。",
                    detailEn: "Messages matching this rule move directly to Trash after \(policy.olderThanDays) days, increasing accidental loss risk. Switch to Archive or widen the window.",
                    recommendedPatch: patch
                ))
            }

            // 2. Missing VIP exclusion
            if !policy.excludeVip {
                findings.append(RetentionAiRiskFinding(
                    id: "missing-vip-\(policy.id)",
                    policyId: policy.id,
                    policyName: name,
                    severity: policy.action == .trash ? .highRisk : .caution,
                    kind: .missingVipProtection,
                    titleZh: "「\(name)」未开启 VIP 发件人豁免",
                    titleEn: "\"\(name)\" does not exclude VIP senders",
                    detailZh: "若重要联系人被归类到促销/通知或命中域名规则，未豁免 VIP 可能导致关键来信被自动清理。",
                    detailEn: "Without VIP exclusion, messages from key VIP contacts matching this scope can be swept automatically.",
                    recommendedPatch: .enableAllProtections
                ))
            }

            // 3. Missing Starred / Pinned exclusion
            if !policy.excludeStarred || !policy.excludePinned {
                findings.append(RetentionAiRiskFinding(
                    id: "missing-star-pin-\(policy.id)",
                    policyId: policy.id,
                    policyName: name,
                    severity: policy.action == .trash ? .highRisk : .caution,
                    kind: .missingStarredOrPinnedProtection,
                    titleZh: "「\(name)」缺少星标或置顶保护",
                    titleEn: "\"\(name)\" is missing Starred or Pinned protection",
                    detailZh: "用户手动标记星标或置顶的邮件应始终受保护；当前未完整开启豁免护栏。",
                    detailEn: "Starred or pinned messages represent intentional retention cues and should be protected from auto-sweep.",
                    recommendedPatch: .enableAllProtections
                ))
            }

            // 4. Unread sweep risk on non-OTP scopes
            if !policy.onlyIfRead && policy.scope != .otp {
                findings.append(RetentionAiRiskFinding(
                    id: "unread-sweep-\(policy.id)",
                    policyId: policy.id,
                    policyName: name,
                    severity: policy.action == .trash ? .highRisk : .caution,
                    kind: .unreadSweepRisk,
                    titleZh: "「\(name)」可能清扫未读邮件",
                    titleEn: "\"\(name)\" sweeps unread messages",
                    detailZh: "非验证码类策略关闭了「仅限已读」约束，尚未查阅的邮件在到达阈值后也会被直接处理。",
                    detailEn: "Because Read-Only is disabled on a non-OTP scope, unread messages reaching \(policy.olderThanDays) days will be swept before review.",
                    recommendedPatch: .requireReadOnly
                ))
            }
        }

        // 5. Overlapping enabled scopes
        let groupedByScope = Dictionary(grouping: active) { scopeCanonicalKey($0.scope) }
        for (_, group) in groupedByScope where group.count > 1 {
            overlapCount += group.count - 1
            let sorted = group.sorted { lhs, rhs in
                lhs.action != rhs.action ? lhs.action == .archive : lhs.olderThanDays > rhs.olderThanDays
            }
            let primary = sorted[0]
            let primaryName = primary.localizedDisplayName(localeCode: localeCode)
            let hasMixedTrash = group.contains { $0.action == .trash }
            for duplicate in sorted.dropFirst() {
                let dupName = duplicate.localizedDisplayName(localeCode: localeCode)
                findings.append(RetentionAiRiskFinding(
                    id: "overlap-\(duplicate.id)",
                    policyId: duplicate.id,
                    policyName: dupName,
                    severity: hasMixedTrash ? .highRisk : .caution,
                    kind: .overlappingScopeConflict,
                    titleZh: "「\(dupName)」与「\(primaryName)」作用范围重叠",
                    titleEn: "\"\(dupName)\" overlaps scope with \"\(primaryName)\"",
                    detailZh: "多条已启用策略同时作用于同一范围（\(duplicate.scope.localizedSummary(localeCode: "zh-Hans"))），可能导致较短窗口或删除动作抢先执行。",
                    detailEn: "Multiple enabled policies target \(duplicate.scope.localizedSummary(localeCode: "en")), creating ambiguous execution order.",
                    recommendedPatch: .disableDuplicate
                ))
            }
        }

        // 6. Redundant disabled policies sharing an active scope
        let activeScopes = Set(active.map { scopeCanonicalKey($0.scope) })
        for policy in policies where !policy.enabled && activeScopes.contains(scopeCanonicalKey(policy.scope)) {
            let name = policy.localizedDisplayName(localeCode: localeCode)
            findings.append(RetentionAiRiskFinding(
                id: "redundant-disabled-\(policy.id)",
                policyId: policy.id,
                policyName: name,
                severity: .safe,
                kind: .redundantDisabledPolicy,
                titleZh: "已停用策略「\(name)」与现行启用范围重复",
                titleEn: "Disabled policy \"\(name)\" duplicates an active scope",
                detailZh: "该策略当前处于停用状态且已有同范围启用规则，可在确认不再需要后精简清理。",
                detailEn: "This disabled rule shares a scope with an active policy and can be removed if no longer needed.",
                recommendedPatch: nil
            ))
        }

        findings.sort { severityRank($0.severity) > severityRank($1.severity) }

        let penalty = findings.reduce(0) { acc, f in
            acc + (f.severity == .highRisk ? 22 : (f.severity == .caution ? 10 : 2))
        }
        let score = max(0, min(100, 100 - penalty))
        let overallSeverity: RetentionAiRiskSeverity =
            (findings.contains { $0.severity == .highRisk } || score < 60) ? .highRisk :
            ((findings.contains { $0.severity == .caution } || score < 85) ? .caution : .safe)

        let summaryZh: String
        let summaryEn: String
        if active.isEmpty {
            summaryZh = "当前尚无已启用的自动保留策略。建议通过自然语言编译器先创建低风险的已读归档规则。"
            summaryEn = "No active retention policies are enabled yet. Use the NL Policy Compiler to start with a safe read-only archive rule."
        } else {
            let riskCount = findings.filter { $0.severity != .safe }.count
            if riskCount == 0 {
                summaryZh = "共审计 \(active.count) 条启用策略（其中 \(protected.count) 条全护栏保护），整体健康分 \(score)/100，未发现高风险误删或范围冲突。"
                summaryEn = "Audited \(active.count) active policies (\(protected.count) fully guarded) with a Governance Health Score of \(score)/100 and zero material blast-radius hazards."
            } else {
                summaryZh = "共审计 \(active.count) 条启用策略（删除型 \(destructive.count) 条、范围重叠 \(overlapCount) 处），检出 \(riskCount) 项安全隐患，当前健康分 \(score)/100，建议优先使用一键安全加固。"
                summaryEn = "Audited \(active.count) active policies (\(destructive.count) Trash, \(overlapCount) scope overlaps) and flagged \(riskCount) findings (Score \(score)/100). Apply 1-click safe patches below."
            }
        }

        return RetentionAiAuditReport(
            score: score,
            overallSeverity: overallSeverity,
            activePolicyCount: active.count,
            destructivePolicyCount: destructive.count,
            protectedPolicyCount: protected.count,
            overlapCount: overlapCount,
            findings: findings,
            bilingualExecutiveSummaryZh: summaryZh,
            bilingualExecutiveSummaryEn: summaryEn,
            isDemoFallback: isDemoFallback
        )
    }

    // MARK: - Prompt Builders

    public static func buildCompilePrompt(
        intent: String,
        existingPolicies: [RetentionPolicy],
        glossary: [TranslationGlossaryParam],
        outputLocale: String
    ) -> String {
        let existingSummary = existingPolicies.prefix(8).map {
            "- \($0.name) [enabled=\($0.enabled), scope=\(scopeCanonicalKey($0.scope)), days=\($0.olderThanDays), action=\($0.action.rawValue)]"
        }.joined(separator: "\n")
        let glossaryBlock = glossary.isEmpty
            ? "None"
            : glossary.prefix(12).map { "\($0.source) -> \($0.target ?? $0.source)" }.joined(separator: "; ")

        return """
        You are Plume Mail's AI Retention Policy Bilingual Architect.
        Convert the user's Chinese or English retention intent into a safe, exact RetentionPolicy JSON object.
        Locale preference: \(outputLocale). Locked glossary terms: \(glossaryBlock).
        Existing policies:
        \(existingSummary.isEmpty ? "None" : existingSummary)

        Rules:
        - `scope_kind` MUST be one of: "otp", "promotions", "newsletters", "notifications", "sender_domain".
        - If `scope_kind` is "sender_domain", `sender_domain` MUST be a valid domain like "github.com".
        - `older_than_days` MUST be an integer in 1...365 matching any explicit number in the prompt.
        - `action` MUST be "archive" or "trash" (default "archive" unless user explicitly requests delete/trash).
        - Preserve safety guardrails (`only_if_read`, `exclude_starred`, `exclude_pinned`, `exclude_vip` default true unless relaxed).
        - Return STRICT JSON ONLY (no markdown fences):
        {"name":"Policy name","scope_kind":"promotions","sender_domain":null,"older_than_days":30,"action":"archive","only_if_read":true,"exclude_starred":true,"exclude_pinned":true,"exclude_vip":true,"plain_summary_zh":"中文白话解读","plain_summary_en":"English summary","blast_radius_note_zh":"中文爆炸半径","blast_radius_note_en":"English blast radius","safety_warnings":[],"reasoning_summary":"rationale"}

        User intent:
        \(intent)
        """
    }

    public static func buildAuditPrompt(
        policies: [RetentionPolicy],
        localReport: RetentionAiAuditReport,
        glossary: [TranslationGlossaryParam],
        outputLocale: String
    ) -> String {
        let policyLines = policies.prefix(12).map { p in
            "- id=\(p.id), name=\(p.name), enabled=\(p.enabled), scope=\(scopeCanonicalKey(p.scope)), days=\(p.olderThanDays), action=\(p.action.rawValue), read=\(p.onlyIfRead), star=\(p.excludeStarred), pin=\(p.excludePinned), vip=\(p.excludeVip)"
        }.joined(separator: "\n")
        let glossaryBlock = glossary.isEmpty
            ? "None"
            : glossary.prefix(12).map { "\($0.source) -> \($0.target ?? $0.source)" }.joined(separator: "; ")

        return """
        You are Plume Mail's Bilingual Email Retention Governance Auditor.
        Review these policies and deterministic audit (score=\(localReport.score)/100, findings=\(localReport.findings.count)).
        Locale: \(outputLocale). Locked glossary: \(glossaryBlock).
        Policies:
        \(policyLines.isEmpty ? "None" : policyLines)

        Return STRICT JSON ONLY:
        {"summary_zh":"2句中文合规与爆炸半径总评","summary_en":"2-sentence English compliance and blast-radius summary"}
        """
    }

    // MARK: - Resilient JSON Parsers

    public static func extractJsonObject(from raw: String) -> String {
        var text = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        if text.hasPrefix("```") {
            let lines = text.components(separatedBy: .newlines).dropFirst()
            var body: [String] = []
            for line in lines {
                if line.trimmingCharacters(in: .whitespaces).hasPrefix("```") { break }
                body.append(line)
            }
            text = body.joined(separator: "\n").trimmingCharacters(in: .whitespacesAndNewlines)
        }
        if let start = text.firstIndex(of: "{"), let end = text.lastIndex(of: "}"), start <= end {
            return String(text[start...end])
        }
        return text
    }

    private struct RawCompiledPayload: Decodable {
        let name: String?
        let scope_kind: String?
        let sender_domain: String?
        let older_than_days: Int?
        let action: String?
        let only_if_read: Bool?
        let exclude_starred: Bool?
        let exclude_pinned: Bool?
        let exclude_vip: Bool?
        let plain_summary_zh: String?
        let plain_summary_en: String?
        let blast_radius_note_zh: String?
        let blast_radius_note_en: String?
        let safety_warnings: [String]?
        let reasoning_summary: String?
    }

    public static func parseCompiledDraft(_ rawResponse: String, intent: String, localeCode: String) -> RetentionAiCompiledDraft? {
        guard let data = extractJsonObject(from: rawResponse).data(using: .utf8),
              let raw = try? JSONDecoder().decode(RawCompiledPayload.self, from: data)
        else { return nil }

        let fallback = compileLocallyFallback(intent: intent, localeCode: localeCode, isDemoFallback: false)
        let resolvedScope: RetentionScope
        switch (raw.scope_kind ?? "").trimmingCharacters(in: .whitespacesAndNewlines).lowercased() {
        case "otp": resolvedScope = .otp
        case "promotions": resolvedScope = .promotions
        case "newsletters": resolvedScope = .newsletters
        case "notifications": resolvedScope = .notifications
        case "sender_domain":
            if let normalized = RetentionPolicy.normalizeDomain(raw.sender_domain ?? "") {
                resolvedScope = .senderDomain(domain: normalized)
            } else if case .senderDomain = fallback.policy.scope {
                resolvedScope = fallback.policy.scope
            } else {
                resolvedScope = .notifications
            }
        default:
            resolvedScope = fallback.policy.scope
        }

        let days = RetentionPolicy.clampDays(UInt32(max(1, min(365, raw.older_than_days ?? Int(fallback.policy.olderThanDays)))))
        let action: RetentionAction = (raw.action?.lowercased() == "trash") ? .trash : .archive
        let finalName = nonEmpty(raw.name) ?? fallback.policy.name

        let policy = RetentionPolicy(
            id: "",
            name: finalName,
            enabled: true,
            scope: resolvedScope,
            olderThanDays: days,
            onlyIfRead: raw.only_if_read ?? fallback.policy.onlyIfRead,
            excludeStarred: raw.exclude_starred ?? true,
            excludePinned: raw.exclude_pinned ?? true,
            excludeVip: raw.exclude_vip ?? true,
            action: action
        )
        let summaries = defaultBilingualSummaries(for: policy)
        return RetentionAiCompiledDraft(
            policy: policy,
            plainSummaryZh: nonEmpty(raw.plain_summary_zh) ?? summaries.summaryZh,
            plainSummaryEn: nonEmpty(raw.plain_summary_en) ?? summaries.summaryEn,
            blastRadiusNoteZh: nonEmpty(raw.blast_radius_note_zh) ?? summaries.blastZh,
            blastRadiusNoteEn: nonEmpty(raw.blast_radius_note_en) ?? summaries.blastEn,
            safetyWarnings: raw.safety_warnings ?? safetyWarnings(for: policy, localeCode: localeCode),
            factGuard: verifyFactGuard(prompt: intent, policy: policy, localeCode: localeCode),
            reasoningSummary: nonEmpty(raw.reasoning_summary) ?? fallback.reasoningSummary,
            isDemoFallback: false
        )
    }

    private struct RawAuditSummaryPayload: Decodable {
        let summary_zh: String?
        let summary_en: String?
    }

    public static func parseAuditEnhancement(_ rawResponse: String, baseReport: RetentionAiAuditReport) -> RetentionAiAuditReport? {
        guard let data = extractJsonObject(from: rawResponse).data(using: .utf8),
              let raw = try? JSONDecoder().decode(RawAuditSummaryPayload.self, from: data)
        else { return nil }
        return RetentionAiAuditReport(
            score: baseReport.score,
            overallSeverity: baseReport.overallSeverity,
            activePolicyCount: baseReport.activePolicyCount,
            destructivePolicyCount: baseReport.destructivePolicyCount,
            protectedPolicyCount: baseReport.protectedPolicyCount,
            overlapCount: baseReport.overlapCount,
            findings: baseReport.findings,
            bilingualExecutiveSummaryZh: nonEmpty(raw.summary_zh) ?? baseReport.bilingualExecutiveSummaryZh,
            bilingualExecutiveSummaryEn: nonEmpty(raw.summary_en) ?? baseReport.bilingualExecutiveSummaryEn,
            isDemoFallback: false,
            fromCache: false,
            generatedAtTs: Int64(Date().timeIntervalSince1970)
        )
    }

    // MARK: - Deterministic Fact Guard Verifier

    public static func verifyFactGuard(
        prompt: String,
        draft: RetentionAiCompiledDraft,
        localeCode: String = "en"
    ) -> RetentionAiFactGuardReport {
        verifyFactGuard(prompt: prompt, policy: draft.policy, localeCode: localeCode)
    }

    public static func verifyFactGuard(
        prompt: String,
        policy: RetentionPolicy,
        localeCode: String = "en"
    ) -> RetentionAiFactGuardReport {
        var items: [RetentionAiFactGuardItem] = []
        let lower = prompt.lowercased()

        if let expectedDays = extractExplicitDays(from: prompt) {
            let clamped = RetentionPolicy.clampDays(expectedDays)
            items.append(RetentionAiFactGuardItem(
                id: "fact-days",
                labelKey: "retention_ai.fact.days",
                expectedValue: "\(clamped)d",
                actualValue: "\(policy.olderThanDays)d",
                matched: policy.olderThanDays == clamped
            ))
        }

        let mentionsTrash = containsAny(lower, ["trash", "delete", "remove", "废纸篓", "删除", "彻底删", "清除"])
        let mentionsArchive = containsAny(lower, ["archive", "归档", "封存"])
        if mentionsTrash != mentionsArchive {
            let expected = mentionsTrash ? "trash" : "archive"
            items.append(RetentionAiFactGuardItem(
                id: "fact-action",
                labelKey: "retention_ai.fact.action",
                expectedValue: expected,
                actualValue: policy.action.rawValue,
                matched: policy.action.rawValue == expected
            ))
        }

        if let domain = extractDomain(from: prompt), let normalized = RetentionPolicy.normalizeDomain(domain) {
            let matched: Bool = if case .senderDomain(let compiled) = policy.scope {
                compiled.lowercased() == normalized.lowercased()
            } else { false }
            items.append(RetentionAiFactGuardItem(
                id: "fact-domain",
                labelKey: "retention_ai.fact.domain",
                expectedValue: normalized,
                actualValue: policy.scope.domainValue.isEmpty ? policy.scope.kind.rawValue : policy.scope.domainValue,
                matched: matched
            ))
        } else if let expectedKind = detectScopeKind(from: lower) {
            items.append(RetentionAiFactGuardItem(
                id: "fact-scope",
                labelKey: "retention_ai.fact.scope",
                expectedValue: expectedKind.localizedTitle(localeCode: localeCode),
                actualValue: policy.scope.kind.localizedTitle(localeCode: localeCode),
                matched: policy.scope.kind == expectedKind
            ))
        }

        let guardChecks: [(String, [String], String, Bool)] = [
            ("fact-starred", ["starred", "star", "星标"], "Starred", policy.excludeStarred),
            ("fact-pinned", ["pinned", "pin", "置顶"], "Pinned", policy.excludePinned),
            ("fact-vip", ["vip"], "VIP", policy.excludeVip),
        ]
        for (id, keywords, label, isOn) in guardChecks where containsAny(lower, keywords) {
            items.append(RetentionAiFactGuardItem(
                id: id,
                labelKey: "retention_ai.fact.guardrail",
                expectedValue: label,
                actualValue: isOn ? "Kept" : "Off",
                matched: isOn
            ))
        }
        if containsAny(lower, ["only read", "read-only", "read ", "已读"]) {
            items.append(RetentionAiFactGuardItem(
                id: "fact-read-only",
                labelKey: "retention_ai.fact.guardrail",
                expectedValue: "Read",
                actualValue: policy.onlyIfRead ? "Read" : "All",
                matched: policy.onlyIfRead
            ))
        }
        return RetentionAiFactGuardReport(items: items)
    }

    // MARK: - Deterministic Demo & Offline Heuristic Compiler

    public static func compileLocallyFallback(
        intent: String,
        localeCode: String,
        isDemoFallback: Bool = false
    ) -> RetentionAiCompiledDraft {
        let lower = intent.lowercased()
        let isZh = RetentionAiArchitectL10n.isChineseLocale(localeCode)
        let days = RetentionPolicy.clampDays(extractExplicitDays(from: intent) ?? 30)

        let scope: RetentionScope
        if let rawDomain = extractDomain(from: intent), let normalized = RetentionPolicy.normalizeDomain(rawDomain) {
            scope = .senderDomain(domain: normalized)
        } else {
            switch detectScopeKind(from: lower) {
            case .otp: scope = .otp
            case .newsletters: scope = .newsletters
            case .notifications: scope = .notifications
            default: scope = .promotions
            }
        }

        let mentionsTrash = containsAny(lower, ["trash", "delete", "remove", "废纸篓", "删除", "彻底删", "清除"])
        let mentionsArchive = containsAny(lower, ["archive", "归档", "封存"])
        let action: RetentionAction = (mentionsTrash && !mentionsArchive) ? .trash : .archive
        let mentionsUnread = containsAny(lower, ["unread", "all emails", "包括未读", "含未读", "无论已读"])
        let onlyIfRead = mentionsUnread ? false : (scope != .otp || containsAny(lower, ["read", "已读"]))

        let policyName: String = switch scope {
        case .otp: isZh ? "验证码 \(days) 天自动清理" : "OTP \(days)-Day Auto Cleanup"
        case .promotions: isZh ? "促销邮件 \(days) 天策略" : "Promotions \(days)-Day Policy"
        case .newsletters: isZh ? "新闻订阅 \(days) 天归档" : "Newsletters \(days)-Day Archive"
        case .notifications: isZh ? "系统通知 \(days) 天整理" : "Notifications \(days)-Day Sweep"
        case .senderDomain(let domain): isZh ? "\(domain) \(days) 天清理" : "\(domain) \(days)-Day Rule"
        }

        let policy = RetentionPolicy(
            id: "",
            name: policyName,
            enabled: true,
            scope: scope,
            olderThanDays: days,
            onlyIfRead: onlyIfRead,
            excludeStarred: true,
            excludePinned: true,
            excludeVip: true,
            action: action
        )
        let summaries = defaultBilingualSummaries(for: policy)
        let reasoning = isZh
            ? "已从输入意图提取范围（\(scope.localizedSummary(localeCode: "zh-Hans"))）、\(days) 天阈值与\(action.localizedTitle(localeCode: "zh-Hans"))动作，并强制锁定星标/置顶/VIP 保护。"
            : "Extracted scope (\(scope.localizedSummary(localeCode: "en"))), \(days)-day threshold, and \(action.localizedTitle(localeCode: "en")) action with Starred/Pinned/VIP guardrails locked."

        return RetentionAiCompiledDraft(
            policy: policy,
            plainSummaryZh: summaries.summaryZh,
            plainSummaryEn: summaries.summaryEn,
            blastRadiusNoteZh: summaries.blastZh,
            blastRadiusNoteEn: summaries.blastEn,
            safetyWarnings: safetyWarnings(for: policy, localeCode: localeCode),
            factGuard: verifyFactGuard(prompt: intent, policy: policy, localeCode: localeCode),
            reasoningSummary: reasoning,
            isDemoFallback: isDemoFallback
        )
    }

    // MARK: - Demo Sample Fixtures & Markdown Governance Brief

    public static func demoSamplePolicies(localeCode: String) -> [RetentionPolicy] {
        let isZh = RetentionAiArchitectL10n.isChineseLocale(localeCode)
        return [
            RetentionPolicy(
                id: "demo-retention-otp",
                name: "Expired OTP & Verification Codes",
                enabled: true,
                scope: .otp,
                olderThanDays: 1,
                onlyIfRead: false,
                excludeStarred: true,
                excludePinned: true,
                excludeVip: true,
                action: .trash
            ),
            RetentionPolicy(
                id: "demo-retention-promotions",
                name: "Read Promotions",
                enabled: true,
                scope: .promotions,
                olderThanDays: 7,
                onlyIfRead: true,
                excludeStarred: true,
                excludePinned: true,
                excludeVip: true,
                action: .archive
            ),
            RetentionPolicy(
                id: "demo-retention-aggressive-promo",
                name: isZh ? "激进促销快速删除（待加固）" : "Aggressive Promo Purge (Needs Hardening)",
                enabled: true,
                scope: .promotions,
                olderThanDays: 5,
                onlyIfRead: false,
                excludeStarred: true,
                excludePinned: false,
                excludeVip: false,
                action: .trash
            ),
        ]
    }

    public static func exportBilingualGovernanceBrief(
        policies: [RetentionPolicy],
        audit: RetentionAiAuditReport,
        localeCode: String
    ) -> String {
        let timestamp = PlumeDateFormatterPool.shared.string(
            from: Date(),
            dateFormat: "yyyy-MM-dd HH:mm",
            locale: Locale(identifier: "en_US_POSIX")
        )
        var lines: [String] = [
            "# Plume Mail Inbox Retention Governance Brief / 收件箱保留策略双语治理简报",
            "",
            "- **Generated / 生成时间**: \(timestamp)",
            "- **Governance Health Score / 合规健康分**: **\(audit.score) / 100** (`\(audit.overallSeverity.rawValue)`)",
            "- **Active Policies / 启用策略数**: \(audit.activePolicyCount) (Trash / 删除型: \(audit.destructivePolicyCount), Fully Guarded / 全护栏: \(audit.protectedPolicyCount), Scope Overlaps / 范围重叠: \(audit.overlapCount))",
            "",
            "## Executive Summary / 双语执行摘要",
            "- **中文**: \(audit.bilingualExecutiveSummaryZh)",
            "- **English**: \(audit.bilingualExecutiveSummaryEn)",
            "",
            "## Policy Inventory / 现行保留策略清单",
        ]

        if policies.isEmpty {
            lines.append("_No retention policies configured. / 暂未配置保留策略。_")
        } else {
            for p in policies {
                let status = p.enabled ? "ENABLED / 已启用" : "DISABLED / 已停用"
                let readFlag = p.onlyIfRead ? "Read-Only / 仅已读" : "Read+Unread / 含未读"
                let guards = [p.excludeStarred ? "Starred/星标" : nil, p.excludePinned ? "Pinned/置顶" : nil, p.excludeVip ? "VIP" : nil]
                    .compactMap { $0 }.joined(separator: ", ")
                lines.append("- **\(p.localizedDisplayName(localeCode: localeCode))** [`\(status)`]")
                lines.append("  - Scope / 范围: `\(scopeCanonicalKey(p.scope))` | Window / 阈值: `>\(p.olderThanDays)d` | Action / 动作: `\(p.action.rawValue)` | Read Filter / 已读限制: `\(readFlag)`")
                lines.append("  - Exclusions / 安全护栏: \(guards.isEmpty ? "None / 无" : guards)")
            }
        }

        lines.append("")
        lines.append("## Risk Findings & Remediation / 合规风险与加固建议")
        let actionable = audit.findings.filter { $0.severity != .safe }
        if actionable.isEmpty {
            lines.append("- **Pass / 通过**: No aggressive trash windows, missing VIP/Star/Pin guards, or scope overlaps detected. / 未检出激进删除、护栏缺失或范围重叠问题。")
        } else {
            for f in actionable {
                let patchLabel = f.recommendedPatch.map {
                    "\($0.localizedTitle(localeCode: "zh-Hans")) / \($0.localizedTitle(localeCode: "en"))"
                } ?? "Manual review / 人工复核"
                lines.append("- **[\(f.severity.rawValue.uppercased())] \(f.titleZh) / \(f.titleEn)**")
                lines.append("  - 中文说明: \(f.detailZh)")
                lines.append("  - English Detail: \(f.detailEn)")
                lines.append("  - Recommended Patch / 建议补丁: \(patchLabel)")
            }
        }
        return lines.joined(separator: "\n")
    }

    // MARK: - Private Parsing & Formatting Helpers

    public static func scopeCanonicalKey(_ scope: RetentionScope) -> String {
        switch scope {
        case .otp: "otp"
        case .promotions: "promotions"
        case .newsletters: "newsletters"
        case .notifications: "notifications"
        case .senderDomain(let domain):
            "sender_domain:\(RetentionPolicy.normalizeDomain(domain) ?? domain.lowercased())"
        }
    }

    private static func severityRank(_ severity: RetentionAiRiskSeverity) -> Int {
        switch severity {
        case .highRisk: 3
        case .caution: 2
        case .safe: 1
        }
    }

    private static func nonEmpty(_ value: String?) -> String? {
        guard let trimmed = value?.trimmingCharacters(in: .whitespacesAndNewlines), !trimmed.isEmpty else { return nil }
        return trimmed
    }

    private static func containsAny(_ text: String, _ terms: [String]) -> Bool {
        terms.contains { text.contains($0) }
    }

    private static func detectScopeKind(from lower: String) -> RetentionScopeKind? {
        if containsAny(lower, ["otp", "verification", "2fa", "验证码", "动态码", "校验码"]) { return .otp }
        if containsAny(lower, ["promo", "marketing", "discount", "促销", "营销", "优惠", "广告"]) { return .promotions }
        if containsAny(lower, ["newsletter", "digest", "substack", "订阅", "周报", "简报"]) { return .newsletters }
        if containsAny(lower, ["notification", "alert", "receipt", "通知", "提醒", "账单通知"]) { return .notifications }
        return nil
    }

    private static func extractExplicitDays(from prompt: String) -> UInt32? {
        let lower = prompt.lowercased()
        let patterns: [(String, UInt32)] = [
            (#"(\d{1,3})\s*(?:days?|d\b|天|日)"#, 1),
            (#"(\d{1,2})\s*(?:weeks?|wks?\b|周|星期)"#, 7),
            (#"(\d{1,2})\s*(?:months?|mos?\b|个月|月)"#, 30),
            (#"(\d{1,2})\s*(?:years?|yrs?\b|年)"#, 365),
        ]
        for (pattern, multiplier) in patterns {
            if let regex = try? NSRegularExpression(pattern: pattern, options: [.caseInsensitive]),
               let match = regex.firstMatch(in: lower, range: NSRange(lower.startIndex..., in: lower)),
               let numRange = Range(match.range(at: 1), in: lower),
               let value = UInt32(lower[numRange]) {
                return RetentionPolicy.clampDays(value * multiplier)
            }
        }
        return nil
    }

    private static func extractDomain(from prompt: String) -> String? {
        let patterns = [
            #"(?:@|from\s+|来自\s*|domain[:\s]+)([a-z0-9.-]+\.[a-z]{2,})"#,
            #"\b([a-z0-9-]+\.(?:com|org|net|io|dev|ai|co|edu|gov|cn|jp|de|uk)(?:\.[a-z]{2,})?)\b"#,
        ]
        for pattern in patterns {
            if let regex = try? NSRegularExpression(pattern: pattern, options: [.caseInsensitive]),
               let match = regex.firstMatch(in: prompt, range: NSRange(prompt.startIndex..., in: prompt)),
               let range = Range(match.range(at: 1), in: prompt) {
                return String(prompt[range])
            }
        }
        return nil
    }

    private static func defaultBilingualSummaries(
        for policy: RetentionPolicy
    ) -> (summaryZh: String, summaryEn: String, blastZh: String, blastEn: String) {
        let scopeZh = policy.scope.localizedSummary(localeCode: "zh-Hans")
        let scopeEn = policy.scope.localizedSummary(localeCode: "en")
        let actionZh = policy.action == .trash ? "移入废纸篓" : "自动归档"
        let actionEn = policy.action == .trash ? "move to Trash" : "archive"
        let readZh = policy.onlyIfRead ? "仅限已读邮件" : "包含未读邮件"
        let readEn = policy.onlyIfRead ? "read messages only" : "both read and unread messages"

        let guardsZh = [policy.excludeStarred ? "星标" : nil, policy.excludePinned ? "置顶" : nil, policy.excludeVip ? "VIP 发件人" : nil]
            .compactMap { $0 }.joined(separator: "、")
        let guardsEn = [policy.excludeStarred ? "Starred" : nil, policy.excludePinned ? "Pinned" : nil, policy.excludeVip ? "VIP senders" : nil]
            .compactMap { $0 }.joined(separator: ", ")

        let summaryZh = "对「\(scopeZh)」中超过 \(policy.olderThanDays) 天的邮件（\(readZh)）执行\(actionZh)，同时\(guardsZh.isEmpty ? "无额外豁免" : "自动豁免\(guardsZh)")。"
        let summaryEn = "Automatically \(actionEn) \(readEn) in \"\(scopeEn)\" older than \(policy.olderThanDays) days, while \(guardsEn.isEmpty ? "applying no exclusions" : "protecting \(guardsEn)")."
        let blastZh = policy.action == .trash
            ? "爆炸半径：破坏性删除（\(policy.olderThanDays) 天窗口）。建议保存后先使用「预览匹配」确认样本再立即执行。"
            : "爆炸半径：低风险可逆归档。邮件仅从收件箱移至归档，仍可通过搜索与标签完整检索。"
        let blastEn = policy.action == .trash
            ? "Blast Radius: Destructive Trash (\(policy.olderThanDays)-day window). Run Preview Matches before sweeping."
            : "Blast Radius: Low-risk reversible Archive. Messages leave Inbox while remaining searchable."
        return (summaryZh, summaryEn, blastZh, blastEn)
    }

    private static func safetyWarnings(for policy: RetentionPolicy, localeCode: String) -> [String] {
        let isZh = RetentionAiArchitectL10n.isChineseLocale(localeCode)
        var warnings: [String] = []
        if policy.action == .trash && policy.olderThanDays <= 7 && policy.scope != .otp {
            warnings.append(isZh
                ? "当前设置为 \(policy.olderThanDays) 天内直接移入废纸篓，建议优先改用「归档」或延长至 30 天。"
                : "Deleting non-OTP mail after \(policy.olderThanDays) days is aggressive; consider Archive or >= 30 days.")
        }
        if !policy.onlyIfRead && policy.scope != .otp {
            warnings.append(isZh
                ? "当前未勾选「仅限已读」，未读邮件也会受影响。"
                : "Read-Only guard is off; unread messages will be included.")
        }
        return warnings
    }
}
