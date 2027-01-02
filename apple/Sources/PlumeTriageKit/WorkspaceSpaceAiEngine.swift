import Foundation
import PlumeModels

/// Pure, deterministic + AI-assisted engine for Workspace Space portfolio auditing,
/// natural-language blueprint compilation, Responses API streaming parsing, 6h KV caching,
/// and bilingual handover brief generation.
public enum WorkspaceSpaceAiEngine: Sendable {
    public static let cacheTTLSeconds: Int64 = 6 * 3600

    private static let freemailDomains: Set<String> = [
        "gmail.com", "googlemail.com", "icloud.com", "me.com", "mac.com",
        "qq.com", "foxmail.com", "163.com", "126.com", "yeah.net",
        "outlook.com", "hotmail.com", "live.com", "msn.com",
        "yahoo.com", "proton.me", "protonmail.com", "pm.me",
    ]

    public static func emailDomain(of account: AccountInfo) -> String {
        let parts = account.email.address.lowercased().split(separator: "@", maxSplits: 1)
        return parts.count == 2 ? String(parts[1]) : ""
    }

    public static func isPersonalFreemail(_ account: AccountInfo) -> Bool {
        freemailDomains.contains(emailDomain(of: account))
    }

    // MARK: - Instant Cross-Space Audit

    public static func auditPortfolio(
        spaces: [WorkspaceSpace],
        accounts: [AccountInfo],
        rollups: [AccountUnreadRollupItem],
        policies: [String: WorkspaceSpaceLanguagePolicy],
        localeCode: String
    ) -> WorkspaceSpaceAuditReport {
        let availableIds = Set(accounts.map(\.id))
        let accountsById = Dictionary(uniqueKeysWithValues: accounts.map { ($0.id, $0) })
        var findings: [WorkspaceSpaceAuditFinding] = []
        var penalty = 0

        var coveredIds: Set<String> = []
        for space in spaces {
            for id in WorkspaceSpaceEngine.validAccountIds(for: space, availableAccountIds: availableIds) {
                coveredIds.insert(id)
            }
        }

        for account in accounts where !coveredIds.contains(account.id) {
            let isPersonal = isPersonalFreemail(account)
            let suggestedSpace = bestTargetSpace(for: account, spaces: spaces, accountsById: accountsById)
            let detail = suggestedSpace.map {
                WorkspaceSpaceAiL10n.format("spaces_ai.audit.unassigned.detail_existing", localeCode: localeCode, account.email.address, $0.name)
            } ?? WorkspaceSpaceAiL10n.format("spaces_ai.audit.unassigned.detail_new", localeCode: localeCode, account.email.address)
            let actionLabel = WorkspaceSpaceAiL10n.string(
                suggestedSpace != nil ? "spaces_ai.audit.unassigned.action_assign" : "spaces_ai.audit.unassigned.action_create",
                localeCode: localeCode
            )
            let fallbackTitle = account.displayName.isEmpty ? (isPersonal ? "Personal" : "Work") : account.displayName
            findings.append(WorkspaceSpaceAuditFinding(
                id: "unassigned:\(account.id)", kind: .unassignedAccount, severity: .high,
                spaceId: nil, accountId: account.id, suggestedSpaceId: suggestedSpace?.id,
                title: WorkspaceSpaceAiL10n.format("spaces_ai.audit.unassigned.title", localeCode: localeCode, fallbackTitle),
                detail: detail, recommendedActionLabel: actionLabel
            ))
            penalty += 18
        }

        var seenAccountSignatures: [String: WorkspaceSpace] = [:]
        var policyConfiguredCount = 0

        for space in spaces {
            let validIds = WorkspaceSpaceEngine.validAccountIds(for: space, availableAccountIds: availableIds)
            if validIds.isEmpty {
                findings.append(WorkspaceSpaceAuditFinding(
                    id: "empty:\(space.id)", kind: .emptySpace, severity: .medium, spaceId: space.id,
                    title: WorkspaceSpaceAiL10n.format("spaces_ai.audit.empty.title", localeCode: localeCode, space.name),
                    detail: WorkspaceSpaceAiL10n.string("spaces_ai.audit.empty.detail", localeCode: localeCode),
                    recommendedActionLabel: WorkspaceSpaceAiL10n.string("spaces_ai.audit.empty.action", localeCode: localeCode)
                ))
                penalty += 10
            } else {
                let members = validIds.compactMap { accountsById[$0] }
                let hasPersonal = members.contains(where: isPersonalFreemail)
                let hasCorporate = members.contains(where: { !isPersonalFreemail($0) })
                if hasPersonal && hasCorporate && !space.focusQuietHint {
                    findings.append(WorkspaceSpaceAuditFinding(
                        id: "mix:\(space.id)", kind: .personalWorkMix, severity: .high, spaceId: space.id,
                        title: WorkspaceSpaceAiL10n.format("spaces_ai.audit.mix.title", localeCode: localeCode, space.name),
                        detail: WorkspaceSpaceAiL10n.string("spaces_ai.audit.mix.detail", localeCode: localeCode),
                        recommendedActionLabel: WorkspaceSpaceAiL10n.string("spaces_ai.audit.mix.action", localeCode: localeCode)
                    ))
                    penalty += 16
                }

                let sig = validIds.sorted().joined(separator: "|")
                if let earlier = seenAccountSignatures[sig] {
                    findings.append(WorkspaceSpaceAuditFinding(
                        id: "dup:\(space.id)", kind: .duplicateCoverage, severity: .medium, spaceId: space.id, suggestedSpaceId: earlier.id,
                        title: WorkspaceSpaceAiL10n.format("spaces_ai.audit.dup.title", localeCode: localeCode, space.name),
                        detail: WorkspaceSpaceAiL10n.format("spaces_ai.audit.dup.detail", localeCode: localeCode, earlier.name),
                        recommendedActionLabel: WorkspaceSpaceAiL10n.string("spaces_ai.audit.dup.action", localeCode: localeCode)
                    ))
                    penalty += 10
                } else {
                    seenAccountSignatures[sig] = space
                }
            }

            if policies[space.id] != nil {
                policyConfiguredCount += 1
            } else {
                findings.append(WorkspaceSpaceAuditFinding(
                    id: "policy:\(space.id)", kind: .missingLanguagePolicy, severity: .info, spaceId: space.id,
                    title: WorkspaceSpaceAiL10n.format("spaces_ai.audit.policy.title", localeCode: localeCode, space.name),
                    detail: WorkspaceSpaceAiL10n.string("spaces_ai.audit.policy.detail", localeCode: localeCode),
                    recommendedActionLabel: WorkspaceSpaceAiL10n.string("spaces_ai.audit.policy.action", localeCode: localeCode)
                ))
                penalty += 6
            }
        }

        _ = rollups
        let score = max(0, min(100, 100 - penalty))
        let summaryText = findings.isEmpty
            ? WorkspaceSpaceAiL10n.format(
                "spaces_ai.audit.summary_clean", localeCode: localeCode,
                Int64(score), Int64(spaces.count), Int64(coveredIds.count), Int64(accounts.count), Int64(policyConfiguredCount)
            )
            : WorkspaceSpaceAiL10n.format(
                "spaces_ai.audit.summary_issues", localeCode: localeCode,
                Int64(score), Int64(findings.count), Int64(spaces.count), Int64(coveredIds.count), Int64(accounts.count)
            )

        return WorkspaceSpaceAuditReport(
            hygieneScore: score, totalSpaces: spaces.count, coveredAccountCount: coveredIds.count,
            totalAccountCount: accounts.count, policyConfiguredCount: policyConfiguredCount,
            findings: findings, summaryText: summaryText
        )
    }

    private static func bestTargetSpace(
        for account: AccountInfo,
        spaces: [WorkspaceSpace],
        accountsById: [String: AccountInfo]
    ) -> WorkspaceSpace? {
        guard !spaces.isEmpty else { return nil }
        let accountPersonal = isPersonalFreemail(account)
        if let domainMatch = spaces.first(where: { space in
            let members = space.accountIds.compactMap { accountsById[$0] }
            return !members.isEmpty && members.allSatisfy { isPersonalFreemail($0) == accountPersonal }
        }) {
            return domainMatch
        }
        return spaces.first(where: { $0.focusQuietHint == accountPersonal }) ?? spaces.first
    }

    public static func recommendedDefaultPolicy(
        for space: WorkspaceSpace,
        accounts: [AccountInfo],
        localeCode: String,
        nowTs: Int64 = Int64(Date().timeIntervalSince1970)
    ) -> WorkspaceSpaceLanguagePolicy {
        let lower = space.name.lowercased()
        let members = accounts.filter { space.accountIds.contains($0.id) }
        let allPersonal = !members.isEmpty && members.allSatisfy(isPersonalFreemail)

        let targetLang: String = if WorkspaceSpaceAiL10n.isChineseLocale(localeCode) {
            (allPersonal || lower.contains("个人") || lower.contains("personal") || lower.contains("apac")) ? "zh-Hans" : "auto"
        } else {
            (lower.contains("apac") || lower.contains("china")) ? "zh-Hans" : "en"
        }

        let tone: WorkspaceSpaceReplyTone
        let glossary: String
        if lower.contains("exec") || lower.contains("高管") || lower.contains("hq") {
            tone = .executive; glossary = "Legal & SaaS"
        } else if lower.contains("ops") || lower.contains("bill") || lower.contains("receipt") || lower.contains("运维") || lower.contains("账单") {
            tone = .concise; glossary = "Finance"
        } else if allPersonal || lower.contains("personal") || lower.contains("个人") {
            tone = .warm; glossary = "Personal"
        } else {
            tone = .formal; glossary = "APAC Client"
        }

        return WorkspaceSpaceLanguagePolicy(
            spaceId: space.id, defaultTargetLanguage: targetLang, preferredReplyTone: tone,
            autoTranslateListPreviews: !allPersonal, glossaryDomainTag: glossary,
            bilingualNameEn: WorkspaceSpaceAiL10n.isChineseLocale(localeCode) ? "Workspace: \(space.name)" : space.name,
            bilingualNameZh: WorkspaceSpaceAiL10n.isChineseLocale(localeCode) ? space.name : "空间：\(space.name)",
            updatedAtTs: nowTs
        )
    }

    // MARK: - <thinking> Extraction & Prompt Builders

    public static func extractThinkingAndContent(from raw: String) -> (thinking: String?, content: String) {
        let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        guard let openRange = trimmed.range(of: "<thinking>", options: .caseInsensitive) else {
            return (nil, trimmed)
        }
        if let closeRange = trimmed.range(of: "</thinking>", options: .caseInsensitive, range: openRange.upperBound..<trimmed.endIndex) {
            let trace = String(trimmed[openRange.upperBound..<closeRange.lowerBound]).trimmingCharacters(in: .whitespacesAndNewlines)
            var rest = trimmed
            rest.removeSubrange(openRange.lowerBound..<closeRange.upperBound)
            return (trace.isEmpty ? nil : trace, rest.trimmingCharacters(in: .whitespacesAndNewlines))
        }
        let partialTrace = String(trimmed[openRange.upperBound...]).trimmingCharacters(in: .whitespacesAndNewlines)
        return (partialTrace.isEmpty ? nil : partialTrace, "")
    }

    public static func buildBlueprintPrompt(
        userPrompt: String,
        accounts: [AccountInfo],
        existingSpaces: [WorkspaceSpace],
        outputLanguage: TranslationTargetLanguage,
        localeCode: String
    ) -> String {
        let accountLines = accounts.map {
            "- id=\"\($0.id)\" name=\"\($0.displayName)\" email=\"\($0.email.address)\" domain=\"\(emailDomain(of: $0))\" freemail=\(isPersonalFreemail($0))"
        }.joined(separator: "\n")
        let spaceLines = existingSpaces.map {
            "- id=\"\($0.id)\" name=\"\($0.name)\" accounts=[\($0.accountIds.joined(separator: ","))] quiet=\($0.focusQuietHint)"
        }.joined(separator: "\n")
        let icons = WorkspaceSpaceEngine.curatedIconNames.joined(separator: ", ")
        let colors = WorkspaceSpaceEngine.paletteSwatches.map(\.hex).joined(separator: ", ")

        return """
        You are Plume Mail's Workspace Space Architect.
        First emit a concise <thinking>...</thinking> trace explaining how you map the user's intent to ONLY the real account IDs listed below.
        Then output ONLY a single valid JSON object (no extra commentary after JSON) with these exact keys:
        {
          "name_en": "Short English Space Name",
          "name_zh": "简短中文空间名称",
          "icon_name": "one of: \(icons)",
          "color_hex": "one of: \(colors)",
          "matched_account_ids": ["ONLY exact id strings from Available Accounts below"],
          "unmatched_account_hints": ["any requested account/region not present in Available Accounts"],
          "focus_quiet_hint": true,
          "default_signature_hint": "concise signature note or null",
          "default_target_language": "one of: auto, zh-Hans, en, ja, ko, fr, de, es",
          "preferred_reply_tone": "one of: executive, formal, warm, concise",
          "auto_translate_list_previews": true,
          "glossary_domain_tag": "one of: General, APAC Client, Legal & SaaS, Finance, Engineering, Personal",
          "rationale_target": "2-sentence explanation in \(outputLanguage.nativeName) (\(outputLanguage.aiLanguageCode))",
          "rationale_back_translation": "faithful translation of rationale_target into \(outputLanguage == .en ? "Simplified Chinese" : "English")"
        }

        UI Locale: \(localeCode)
        User Request: \(userPrompt)

        Available Accounts (STRICT GROUNDING — never invent IDs):
        \(accountLines.isEmpty ? "(none)" : accountLines)

        Existing Spaces:
        \(spaceLines.isEmpty ? "(none)" : spaceLines)
        """
    }

    public static func parseBlueprintResponse(
        raw: String,
        accounts: [AccountInfo],
        outputLanguage: TranslationTargetLanguage,
        localeCode: String,
        nowTs: Int64 = Int64(Date().timeIntervalSince1970)
    ) -> WorkspaceSpaceAiBlueprint? {
        let extracted = extractThinkingAndContent(from: raw)
        guard let jsonString = extractJSONObject(from: extracted.content) ?? extractJSONObject(from: raw),
              let data = jsonString.data(using: .utf8) else {
            return nil
        }

        struct RawPayload: Decodable {
            let name_en: String?; let name_zh: String?; let icon_name: String?; let color_hex: String?
            let matched_account_ids: [String]?; let unmatched_account_hints: [String]?
            let focus_quiet_hint: Bool?; let default_signature_hint: String?
            let default_target_language: String?; let preferred_reply_tone: String?
            let auto_translate_list_previews: Bool?; let glossary_domain_tag: String?
            let rationale_target: String?; let rationale_back_translation: String?
        }

        guard let decoded = try? JSONDecoder().decode(RawPayload.self, from: data) else { return nil }

        let validIds = Set(accounts.map(\.id))
        var groundedIds: [String] = []
        var unmatchedHints = decoded.unmatched_account_hints ?? []

        for candidate in decoded.matched_account_ids ?? [] {
            let trimmed = candidate.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !trimmed.isEmpty else { continue }
            if validIds.contains(trimmed) {
                groundedIds.append(trimmed)
            } else if let byEmail = accounts.first(where: { $0.email.address.caseInsensitiveCompare(trimmed) == .orderedSame }) {
                groundedIds.append(byEmail.id)
            } else if let byName = accounts.first(where: { $0.displayName.caseInsensitiveCompare(trimmed) == .orderedSame }) {
                groundedIds.append(byName.id)
            } else {
                unmatchedHints.append(trimmed)
            }
        }

        let safeIcon = WorkspaceSpaceEngine.curatedIconNames.contains(decoded.icon_name ?? "")
            ? (decoded.icon_name ?? WorkspaceSpaceEngine.defaultIconName)
            : WorkspaceSpaceEngine.defaultIconName
        let safeColor = WorkspaceSpaceEngine.normalizeColorHex(decoded.color_hex ?? WorkspaceSpaceEngine.defaultColorHex)
        let rawEn = (decoded.name_en ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
        let rawZh = (decoded.name_zh ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
        let nameEn = rawEn.isEmpty ? (rawZh.isEmpty ? "Focused Space" : rawZh) : rawEn
        let nameZh = rawZh.isEmpty ? nameEn : rawZh
        let tone = WorkspaceSpaceReplyTone(rawValue: (decoded.preferred_reply_tone ?? "").lowercased()) ?? .formal
        let targetLang = WorkspaceSpaceLanguagePolicy.normalizeTargetLanguage(decoded.default_target_language ?? outputLanguage.rawValue)

        let policy = WorkspaceSpaceLanguagePolicy(
            spaceId: "pending", defaultTargetLanguage: targetLang, preferredReplyTone: tone,
            autoTranslateListPreviews: decoded.auto_translate_list_previews ?? true,
            glossaryDomainTag: decoded.glossary_domain_tag ?? "General",
            bilingualNameEn: nameEn, bilingualNameZh: nameZh, updatedAtTs: nowTs
        )
        let rationaleTarget = (decoded.rationale_target ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
        let rationaleBack = (decoded.rationale_back_translation ?? "").trimmingCharacters(in: .whitespacesAndNewlines)

        return WorkspaceSpaceAiBlueprint(
            nameEn: nameEn, nameZh: nameZh, iconName: safeIcon, colorHex: safeColor,
            matchedAccountIds: WorkspaceSpaceEngine.normalizeAccountIds(groundedIds),
            unmatchedAccountHints: Array(Set(unmatchedHints)).sorted(),
            focusQuietHint: decoded.focus_quiet_hint ?? false,
            defaultSignatureHint: decoded.default_signature_hint, policy: policy,
            rationaleTarget: rationaleTarget.isEmpty ? fallbackRationale(nameEn: nameEn, nameZh: nameZh, count: groundedIds.count, targetLang: outputLanguage) : rationaleTarget,
            rationaleBackTranslation: rationaleBack.isEmpty ? fallbackBackRationale(nameEn: nameEn, nameZh: nameZh, count: groundedIds.count, targetLang: outputLanguage) : rationaleBack,
            reasoningTrace: extracted.thinking, isDemoFallback: false, fromCache: false
        )
    }

    public static func buildHandoverBriefPrompt(
        spaces: [WorkspaceSpace],
        accounts: [AccountInfo],
        rollups: [AccountUnreadRollupItem],
        policies: [String: WorkspaceSpaceLanguagePolicy],
        targetLanguage: TranslationTargetLanguage,
        localeCode: String
    ) -> String {
        let accountsById = Dictionary(uniqueKeysWithValues: accounts.map { ($0.id, $0) })
        let spaceRows = spaces.map { space in
            let memberDesc = space.accountIds.compactMap { accountsById[$0] }.map { "\($0.displayName) <\($0.email.address)>" }.joined(separator: ", ")
            let unread = WorkspaceSpaceEngine.unreadCount(for: space, rollupItems: rollups)
            let polStr = policies[space.id].map {
                "target=\($0.defaultTargetLanguage), tone=\($0.preferredReplyTone.rawValue), autoTranslate=\($0.autoTranslateListPreviews), glossary=\($0.glossaryDomainTag)"
            } ?? "unconfigured"
            return "- Space \"\(space.name)\" (quiet=\(space.focusQuietHint), unread=\(unread)): members=[\(memberDesc.isEmpty ? "none" : memberDesc)], policy=[\(polStr)]"
        }.joined(separator: "\n")

        let backLangName = (targetLanguage == .en) ? "Simplified Chinese" : "English"
        return """
        You are Plume Mail's Bilingual Workspace Operations Writer.
        First emit a brief <thinking>...</thinking> reasoning check verifying every space and email address against the data below.
        Then output ONLY a JSON object:
        {
          "brief_target_markdown": "Clean Markdown handover brief in \(targetLanguage.nativeName) summarizing every space, member account, unread count, and language/tone rule.",
          "brief_back_translation_markdown": "Faithful parallel Markdown translation in \(backLangName) for bilingual verification."
        }

        UI Locale: \(localeCode)
        Total Accounts: \(accounts.count)
        Workspace Spaces:
        \(spaceRows.isEmpty ? "(none)" : spaceRows)
        """
    }

    public static func parseHandoverBriefResponse(
        raw: String,
        spaces: [WorkspaceSpace],
        accounts: [AccountInfo],
        rollups: [AccountUnreadRollupItem],
        policies: [String: WorkspaceSpaceLanguagePolicy],
        targetLanguage: TranslationTargetLanguage,
        localeCode: String
    ) -> WorkspaceSpaceHandoverBrief {
        let extracted = extractThinkingAndContent(from: raw)
        struct RawBrief: Decodable {
            let brief_target_markdown: String?
            let brief_back_translation_markdown: String?
        }

        if let jsonString = extractJSONObject(from: extracted.content) ?? extractJSONObject(from: raw),
           let data = jsonString.data(using: .utf8),
           let decoded = try? JSONDecoder().decode(RawBrief.self, from: data) {
            let targetMd = (decoded.brief_target_markdown ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
            let backMd = (decoded.brief_back_translation_markdown ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
            if !targetMd.isEmpty {
                let fallback = buildFallbackHandoverBrief(
                    spaces: spaces, accounts: accounts, rollups: rollups,
                    policies: policies, targetLanguage: targetLanguage, localeCode: localeCode, isDemoFallback: false
                )
                return WorkspaceSpaceHandoverBrief(
                    targetLanguage: targetLanguage, briefTargetMarkdown: targetMd,
                    briefBackTranslationMarkdown: backMd.isEmpty ? fallback.briefBackTranslationMarkdown : backMd,
                    reasoningTrace: extracted.thinking, verifiedSpaceCount: spaces.count,
                    verifiedAccountCount: accounts.count, isDemoFallback: false, fromCache: false
                )
            }
        }

        var fallback = buildFallbackHandoverBrief(
            spaces: spaces, accounts: accounts, rollups: rollups,
            policies: policies, targetLanguage: targetLanguage, localeCode: localeCode, isDemoFallback: false
        )
        fallback.reasoningTrace = extracted.thinking
        return fallback
    }

    // MARK: - Deterministic Demo & Offline Fallbacks

    public static func buildFallbackBlueprint(
        userPrompt: String,
        accounts: [AccountInfo],
        existingSpaces: [WorkspaceSpace],
        outputLanguage: TranslationTargetLanguage,
        localeCode: String,
        isDemoFallback: Bool,
        nowTs: Int64 = Int64(Date().timeIntervalSince1970)
    ) -> WorkspaceSpaceAiBlueprint {
        let lower = userPrompt.lowercased()
        let isPersonal = lower.contains("personal") || lower.contains("个人") || lower.contains("gmail") || lower.contains("icloud") || lower.contains("qq")
        let isOps = lower.contains("ops") || lower.contains("vendor") || lower.contains("receipt") || lower.contains("bill") || lower.contains("运维") || lower.contains("供应商") || lower.contains("账单")
        let isExec = lower.contains("exec") || lower.contains("高管") || lower.contains("hq")
        let isApac = lower.contains("apac") || lower.contains("tokyo") || lower.contains("出海") || lower.contains("亚太") || lower.contains("东京") || lower.contains("client") || lower.contains("客户")
        let isZh = WorkspaceSpaceAiL10n.isChineseLocale(localeCode)

        let matchedAccounts: [AccountInfo]
        if isPersonal {
            let personal = accounts.filter(isPersonalFreemail)
            matchedAccounts = personal.isEmpty ? Array(accounts.suffix(1)) : personal
        } else if isOps {
            let nonPersonal = accounts.filter { !isPersonalFreemail($0) }
            matchedAccounts = nonPersonal.isEmpty ? Array(accounts.suffix(1)) : Array(nonPersonal.suffix(max(1, nonPersonal.count / 2)))
        } else {
            let work = accounts.filter { !isPersonalFreemail($0) }
            matchedAccounts = work.isEmpty ? Array(accounts.prefix(1)) : work
        }

        let spec: (en: String, zh: String, icon: String, color: String, tone: WorkspaceSpaceReplyTone, glossary: String, lang: String, quiet: Bool, sig: String)
        if isPersonal {
            spec = ("Personal Sanctuary", "个人静谧空间", "person.fill", "#0D8A7B", .warm, "Personal", "zh-Hans", true,
                    isZh ? "保持温和简短个人落款，不混入工作签名。" : "Keep sign-off warm and personal; exclude corporate footer.")
        } else if isOps {
            spec = ("EU Vendor Ops", "欧洲供应商运维", "tray.full.fill", "#D48A06", .concise, "Finance", "auto", true,
                    isZh ? "附带 PO 单号与财务对账联系人。" : "Include PO reference and AP billing contact.")
        } else if isExec {
            spec = ("Executive Focus", "高管核心专注", "briefcase.fill", "#5C4CE6", .executive, "Finance", "en", true,
                    isZh ? "使用高管英文标准签名，结论前置。" : "Use executive signature; bottom-line summary first.")
        } else if isApac {
            spec = ("APAC Client Desk", "APAC 出海客户台", "building.2.fill", "#3B5BDB", .formal, "Legal & SaaS", "zh-Hans", false,
                    isZh ? "优先使用亚太客户双语敬语落款。" : "Use bilingual APAC client-facing formal footer.")
        } else {
            spec = ("Focused Collaboration", "双语协同工作空间", "sparkles", "#3B5BDB", .formal, "General", isZh ? "zh-Hans" : "en",
                    lower.contains("quiet") || lower.contains("静默") || lower.contains("静音"),
                    isZh ? "统一团队标准对外签名。" : "Use standardized team external signature.")
        }

        let unmatchedHints: [String] = (lower.contains("tokyo") || lower.contains("东京"))
            && !accounts.contains(where: { $0.email.address.lowercased().contains("tokyo") || $0.email.address.lowercased().contains(".jp") })
            ? ["Tokyo client mailbox (no .jp/tokyo account connected yet)"]
            : []

        let policy = WorkspaceSpaceLanguagePolicy(
            spaceId: "pending", defaultTargetLanguage: spec.lang, preferredReplyTone: spec.tone,
            autoTranslateListPreviews: !isPersonal, glossaryDomainTag: spec.glossary,
            bilingualNameEn: spec.en, bilingualNameZh: spec.zh, updatedAtTs: nowTs
        )
        let trace = "Intent parsed from prompt (\(userPrompt.count) chars) against \(accounts.count) real accounts and \(existingSpaces.count) existing spaces. Matched \(matchedAccounts.count) real account ID(s): \(matchedAccounts.map(\.email.address).joined(separator: ", ")). Selected tone=\(spec.tone.rawValue), target=\(spec.lang), glossary=\(spec.glossary), quietFocus=\(spec.quiet)."

        return WorkspaceSpaceAiBlueprint(
            nameEn: spec.en, nameZh: spec.zh, iconName: spec.icon, colorHex: spec.color,
            matchedAccountIds: matchedAccounts.map(\.id), unmatchedAccountHints: unmatchedHints,
            focusQuietHint: spec.quiet, defaultSignatureHint: spec.sig, policy: policy,
            rationaleTarget: fallbackRationale(nameEn: spec.en, nameZh: spec.zh, count: matchedAccounts.count, targetLang: outputLanguage),
            rationaleBackTranslation: fallbackBackRationale(nameEn: spec.en, nameZh: spec.zh, count: matchedAccounts.count, targetLang: outputLanguage),
            reasoningTrace: trace, isDemoFallback: isDemoFallback, fromCache: false
        )
    }

    public static func buildFallbackHandoverBrief(
        spaces: [WorkspaceSpace],
        accounts: [AccountInfo],
        rollups: [AccountUnreadRollupItem],
        policies: [String: WorkspaceSpaceLanguagePolicy],
        targetLanguage: TranslationTargetLanguage,
        localeCode: String,
        isDemoFallback: Bool
    ) -> WorkspaceSpaceHandoverBrief {
        let accountsById = Dictionary(uniqueKeysWithValues: accounts.map { ($0.id, $0) })

        func buildMarkdown(chinese: Bool) -> String {
            var lines: [String] = [
                chinese ? "# Plume Mail 工作空间双语运作简报" : "# Plume Mail Workspace Operating Brief",
                "",
                chinese ? "- 空间总数：**\(spaces.count)** · 纳管账户：**\(accounts.count)**"
                        : "- Active Spaces: **\(spaces.count)** · Connected Accounts: **\(accounts.count)**",
                "",
            ]
            for space in spaces {
                let members = space.accountIds.compactMap { accountsById[$0] }
                let unread = WorkspaceSpaceEngine.unreadCount(for: space, rollupItems: rollups)
                let pol = policies[space.id]
                let langCode = chinese ? "zh-Hans" : "en"
                let langLabel = pol.map { WorkspaceSpaceAiL10n.languageDisplayName(code: $0.defaultTargetLanguage, localeCode: langCode) } ?? (chinese ? "未设定" : "Default")
                let toneLabel = pol?.preferredReplyTone.localizedTitle(localeCode: langCode) ?? (chinese ? "标准" : "Standard")
                let glossary = pol?.localizedGlossaryTag(localeCode: langCode) ?? (chinese ? "通用" : "General")
                let quietText = space.focusQuietHint ? (chinese ? "专注静默开启" : "Quiet Focus ON") : (chinese ? "常规提醒" : "Standard Alerts")

                lines.append("## \(space.name)")
                lines.append(chinese
                    ? "- **成员账户**：\(members.isEmpty ? "暂无" : members.map { "\($0.displayName) (`\($0.email.address)`)" }.joined(separator: "、"))"
                    : "- **Members**: \(members.isEmpty ? "None" : members.map { "\($0.displayName) (`\($0.email.address)`)" }.joined(separator: ", "))")
                lines.append(chinese ? "- **当前未读**：\(unread) 封 · **状态**：\(quietText)" : "- **Unread Load**: \(unread) · **Focus Posture**: \(quietText)")
                lines.append(chinese ? "- **跨语言策略**：目标译文 `\(langLabel)` · 语气 `\(toneLabel)` · 术语域 `\(glossary)`" : "- **Language Policy**: Target `\(langLabel)` · Tone `\(toneLabel)` · Glossary `\(glossary)`")
                if let sig = space.defaultSignatureHint, !sig.isEmpty {
                    lines.append(chinese ? "- **落款备注**：\(sig)" : "- **Signature Note**: \(sig)")
                }
                lines.append("")
            }
            return lines.joined(separator: "\n")
        }

        let primaryIsZh = (targetLanguage == .zhHans)
        return WorkspaceSpaceHandoverBrief(
            targetLanguage: targetLanguage,
            briefTargetMarkdown: buildMarkdown(chinese: primaryIsZh),
            briefBackTranslationMarkdown: buildMarkdown(chinese: !primaryIsZh),
            reasoningTrace: "Grounded \(spaces.count) spaces and \(accounts.count) accounts across \(policies.count) configured language policies.",
            verifiedSpaceCount: spaces.count, verifiedAccountCount: accounts.count,
            isDemoFallback: isDemoFallback, fromCache: false
        )
    }

    // MARK: - 6-Hour KV Cache Helpers

    private struct CacheEnvelope<T: Codable>: Codable {
        let cachedAtTs: Int64
        let payload: T
    }

    public static func blueprintCacheKey(prompt: String, accounts: [AccountInfo], outputLanguage: TranslationTargetLanguage, localeCode: String) -> String {
        let accountSig = accounts.map(\.id).sorted().joined(separator: ",")
        return "workspace_space_ai_v1:bp:\(fnv1a64Hex("\(prompt.trimmingCharacters(in: .whitespacesAndNewlines))|\(accountSig)|\(outputLanguage.rawValue)|\(localeCode)"))"
    }

    public static func briefCacheKey(spaces: [WorkspaceSpace], accounts: [AccountInfo], policies: [String: WorkspaceSpaceLanguagePolicy], targetLanguage: TranslationTargetLanguage, localeCode: String) -> String {
        let spaceSig = spaces.map { "\($0.id):\($0.updatedAt):\($0.accountIds.joined(separator: ","))" }.joined(separator: ";")
        let polSig = policies.values.sorted(by: { $0.spaceId < $1.spaceId }).map { "\($0.spaceId):\($0.updatedAtTs)" }.joined(separator: ";")
        let accSig = accounts.map(\.id).sorted().joined(separator: ",")
        return "workspace_space_ai_v1:brief:\(fnv1a64Hex("\(spaceSig)|\(polSig)|\(accSig)|\(targetLanguage.rawValue)|\(localeCode)"))"
    }

    public static func encodeCache<T: Codable>(_ payload: T, nowTs: Int64 = Int64(Date().timeIntervalSince1970)) -> String? {
        guard let data = try? JSONEncoder().encode(CacheEnvelope(cachedAtTs: nowTs, payload: payload)) else { return nil }
        return String(data: data, encoding: .utf8)
    }

    public static func decodeCache<T: Codable>(_ type: T.Type, from json: String?, nowTs: Int64 = Int64(Date().timeIntervalSince1970)) -> T? {
        guard let json, let data = json.data(using: .utf8),
              let envelope = try? JSONDecoder().decode(CacheEnvelope<T>.self, from: data),
              nowTs - envelope.cachedAtTs <= cacheTTLSeconds else {
            return nil
        }
        return envelope.payload
    }

    public static func fnv1a64Hex(_ input: String) -> String {
        var hash: UInt64 = 0xcbf2_9ce4_8422_2325
        for byte in input.utf8 {
            hash ^= UInt64(byte)
            hash = hash &* 0x0000_0100_0000_01b3
        }
        return String(format: "%016llx", hash)
    }

    private static func extractJSONObject(from text: String) -> String? {
        guard let firstBrace = text.firstIndex(of: "{"),
              let lastBrace = text.lastIndex(of: "}"),
              firstBrace <= lastBrace else {
            return nil
        }
        return String(text[firstBrace...lastBrace])
    }

    private static func fallbackRationale(nameEn: String, nameZh: String, count: Int, targetLang: TranslationTargetLanguage) -> String {
        targetLang == .zhHans
            ? "已将 \(count) 个真实账户编排至“\(nameZh)”空间，并绑定对应的翻译目标语言、回复语气与术语域策略，避免跨场景干扰。"
            : "Grouped \(count) verified account(s) into \"\(nameEn)\" with dedicated translation target, reply tone, and glossary rules to keep context clean."
    }

    private static func fallbackBackRationale(nameEn: String, nameZh: String, count: Int, targetLang: TranslationTargetLanguage) -> String {
        targetLang == .zhHans
            ? "Grouped \(count) verified account(s) into \"\(nameEn)\" with dedicated translation target, reply tone, and glossary rules to keep context clean."
            : "已将 \(count) 个真实账户编排至“\(nameZh)”空间，并绑定对应的翻译目标语言、回复语气与术语域策略，避免跨场景干扰。"
    }
}
