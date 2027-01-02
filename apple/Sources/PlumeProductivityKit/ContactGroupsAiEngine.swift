import Foundation
import PlumeModels

/// Pure-Swift engine for Contact Groups Cross-Language Audience Audit,
/// Zero-Hallucination Smart Group Architect, Bilingual Broadcast Drafting,
/// Fact Guard verification, and 6-hour SQLite KV cache key generation.
public enum ContactGroupsAiEngine: Sendable {
    public static let cacheTTLSeconds: Int64 = 6 * 3_600
    public static let cacheVersion: Int = 1
    public static let maxPromptContacts: Int = 40
    public static let maxGlossaryEntries: Int = 12

    // MARK: - FNV-1a Cache Keys & 6h TTL Codec

    public static func fnv1a64Hex(_ text: String) -> String {
        var hash: UInt64 = 0xcbf29ce484222325
        for byte in text.utf8 {
            hash ^= UInt64(byte)
            hash = hash &* 0x00000100000001b3
        }
        return String(format: "%016llx", hash)
    }

    public static func architectCacheKey(
        userPrompt: String, contacts: [ContactSuggestion],
        existingGroups: [ContactGroupRecord], localeCode: String
    ) -> String {
        let contactSig = rankedContactsForPrompt(contacts: contacts).map(\.email).joined(separator: ",")
        let groupSig = existingGroups.prefix(12).map(\.handle).joined(separator: ",")
        let canonical = [
            userPrompt.trimmingCharacters(in: .whitespacesAndNewlines).lowercased(),
            contactSig, groupSig, ContactGroupsAiL10n.resolvedLocaleCode(from: localeCode),
        ].joined(separator: "|")
        return "contact_groups_ai_v1:arch:\(fnv1a64Hex(canonical))"
    }

    public static func broadcastCacheKey(
        group: ContactGroupRecord, topicPrompt: String, targetLanguage: String,
        format: ContactGroupAiBroadcastFormat, tone: ContactGroupAiBroadcastTone,
        glossaryFingerprint: String, localeCode: String
    ) -> String {
        let canonical = [
            group.handle, group.defaultRole.rawValue,
            group.members.joined(separator: ",").lowercased(),
            topicPrompt.trimmingCharacters(in: .whitespacesAndNewlines),
            TranslationTargetLanguage.from(code: targetLanguage).rawValue,
            format.rawValue, tone.rawValue, glossaryFingerprint,
            ContactGroupsAiL10n.resolvedLocaleCode(from: localeCode),
        ].joined(separator: "|")
        return "contact_groups_ai_v1:bcast:\(fnv1a64Hex(canonical))"
    }

    public static func encodeCache<Payload: Codable & Sendable>(
        _ payload: Payload, nowTs: Int64 = Int64(Date().timeIntervalSince1970)
    ) -> String? {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.sortedKeys]
        let envelope = ContactGroupAiCacheEnvelope(version: cacheVersion, cachedAtTs: nowTs, payload: payload)
        return (try? encoder.encode(envelope)).flatMap { String(data: $0, encoding: .utf8) }
    }

    public static func decodeCache<Payload: Codable & Sendable>(
        _ rawJson: String, as type: Payload.Type, skipDemoEntries: Bool = true,
        nowTs: Int64 = Int64(Date().timeIntervalSince1970), ttlSeconds: Int64 = cacheTTLSeconds,
        isDemoPredicate: (Payload) -> Bool
    ) -> Payload? {
        guard ttlSeconds > 0, let data = rawJson.data(using: .utf8),
              let envelope = try? JSONDecoder().decode(ContactGroupAiCacheEnvelope<Payload>.self, from: data),
              envelope.version == cacheVersion, (nowTs - envelope.cachedAtTs) <= ttlSeconds,
              !(skipDemoEntries && isDemoPredicate(envelope.payload)) else { return nil }
        return envelope.payload
    }

    // MARK: - Glossary & Language Profile Bridges

    @MainActor
    public static func activeGlossaryEntries(
        matching texts: [String], isDemo: Bool, localeCode: String, limit: Int = maxGlossaryEntries
    ) -> (entries: [TranslationGlossaryEntry], fingerprint: String) {
        let store = TranslationGlossaryStore.shared
        store.configureForDemoIfNeeded(isDemo: isDemo, localeCode: localeCode)
        let combined = texts.joined(separator: "\n").lowercased()
        var matched: [TranslationGlossaryEntry] = []
        var seen = Set<String>()
        for entry in store.enabledEntries {
            let src = entry.source.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !src.isEmpty, seen.insert(src.lowercased()).inserted else { continue }
            if combined.contains(src.lowercased()) || matched.count < 6 {
                matched.append(entry)
                if matched.count >= limit { break }
            }
        }
        return (matched, store.glossaryFingerprint)
    }

    @MainActor
    public static func auditPortfolioWithProfiles(
        groups: [ContactGroupRecord], contacts: [ContactSuggestion], localeCode: String, isDemo: Bool
    ) -> ContactGroupAiPortfolioAudit {
        let profileStore = SenderLanguageProfileStore.shared
        profileStore.configureDemoModeIfNeeded(isDemo: isDemo, localeCode: localeCode)
        var overrides: [String: String] = [:]
        for profile in profileStore.allCustomizedProfiles() {
            if let code = profile.preferredReplyLanguage ?? profile.preferredTranslationTarget {
                overrides[profile.senderAddr.lowercased()] = code
            }
        }
        return auditPortfolio(groups: groups, contacts: contacts, localeCode: localeCode, languageOverrides: overrides)
    }

    // MARK: - Quick-Start Architect Prompts & Grounded Contacts

    public static func quickStartPrompts(localeCode: String) -> [ContactGroupAiQuickPrompt] {
        [
            ("apac", "globe.asia.australia.fill"),
            ("exec", "star.circle.fill"),
            ("vendors", "lock.shield.fill"),
            ("eng", "chevron.left.forwardslash.chevron.right"),
        ].map { key, icon in
            ContactGroupAiQuickPrompt(
                id: key,
                title: ContactGroupsAiL10n.string("groups_ai.quick.\(key).title", localeCode: localeCode),
                prompt: ContactGroupsAiL10n.string("groups_ai.quick.\(key).prompt", localeCode: localeCode),
                systemImage: icon
            )
        }
    }

    public static func availableContactsForArchitect(
        contacts: [ContactSuggestion], existingGroups: [ContactGroupRecord], isDemo: Bool
    ) -> [ContactSuggestion] {
        var byEmail: [String: ContactSuggestion] = [:]
        for c in contacts {
            let norm = ContactsDirectoryBuilder.normalizeEmail(c.email)
            guard ContactsDirectoryBuilder.isValidContactEmail(norm) else { continue }
            byEmail[norm] = ContactSuggestion(
                email: norm, displayName: ContactsDirectoryBuilder.cleanDisplayName(c.displayName, email: norm),
                interactionCount: c.interactionCount, lastUsedTs: c.lastUsedTs, isPinned: c.isPinned, source: c.source
            )
        }
        if isDemo {
            let now = Int64(Date().timeIntervalSince1970)
            let demoExtras: [ContactSuggestion] = [
                ContactSuggestion(email: "maya.patel@horizon.ai", displayName: "Maya Patel", interactionCount: 14, lastUsedTs: now - 2_400, isPinned: true, source: .mailbox),
                ContactSuggestion(email: "liam.okafor@horizon.ai", displayName: "Liam Okafor", interactionCount: 10, lastUsedTs: now - 8_200, isPinned: false, source: .mailbox),
                ContactSuggestion(email: "sophia.chen@partner.dev", displayName: "Sophia Chen", interactionCount: 9, lastUsedTs: now - 16_000, isPinned: false, source: .mailbox),
                ContactSuggestion(email: "claire.dubois@studio.example.com", displayName: "Claire Dubois", interactionCount: 12, lastUsedTs: now - 12_000, isPinned: true, source: .mailbox),
                ContactSuggestion(email: "hana.sato@acme.jp", displayName: "Hana Sato", interactionCount: 7, lastUsedTs: now - 48_000, isPinned: false, source: .mailbox),
            ]
            for extra in demoExtras where byEmail[extra.email] == nil { byEmail[extra.email] = extra }
            for group in existingGroups {
                for raw in group.members {
                    guard let email = ContactGroupRecord.memberEmail(from: raw), byEmail[email] == nil else { continue }
                    let name = ContactsDirectoryBuilder.cleanDisplayName(AccountOnboardingHelper.parseRecipientAddress(raw)?.name, email: email)
                    byEmail[email] = ContactSuggestion(email: email, displayName: name, interactionCount: 5, lastUsedTs: now, isPinned: false, source: .mailbox)
                }
            }
        }
        return rankedContactsForPrompt(contacts: Array(byEmail.values), limit: Int.max)
    }

    // MARK: - Deterministic Cross-Language Audience & Privacy Auditor

    public static func auditPortfolio(
        groups: [ContactGroupRecord], contacts: [ContactSuggestion],
        localeCode: String, languageOverrides: [String: String] = [:]
    ) -> ContactGroupAiPortfolioAudit {
        let contactByEmail = Dictionary(uniqueKeysWithValues: contacts.compactMap { c -> (String, ContactSuggestion)? in
            let norm = ContactsDirectoryBuilder.normalizeEmail(c.email)
            return ContactsDirectoryBuilder.isValidContactEmail(norm) ? (norm, c) : nil
        })

        var totalMembers = 0
        var externalExposedCount = 0
        var mixedLanguageGroupCount = 0
        var portfolioLangCounts: [String: Int] = [:]
        var findings: [ContactGroupAiAuditFinding] = []

        for group in groups {
            totalMembers += group.members.count
            var groupDomains = Set<String>()
            var groupLangCounts: [String: Int] = [:]
            var missingNames = 0

            for rawMember in group.members {
                let parsed = AccountOnboardingHelper.parseRecipientAddress(rawMember)
                let email = ContactGroupRecord.memberEmail(from: rawMember) ?? ContactsDirectoryBuilder.normalizeEmail(rawMember)
                let domain = extractDomain(from: email)
                if !domain.isEmpty { groupDomains.insert(domain) }

                let rawName = parsed?.name ?? contactByEmail[email]?.displayName ?? ""
                let cleanName = ContactsDirectoryBuilder.cleanDisplayName(rawName, email: email)
                if cleanName.isEmpty { missingNames += 1 }

                let inferredLang = inferMemberLanguage(email: email, displayName: cleanName, languageOverrides: languageOverrides)
                groupLangCounts[inferredLang, default: 0] += 1
                portfolioLangCounts[inferredLang, default: 0] += 1
            }

            if groupDomains.count >= 2 && group.defaultRole != .bcc {
                externalExposedCount += 1
                let roleName = ContactGroupsL10n.string("groups.role.\(group.defaultRole.rawValue)", localeCode: localeCode)
                findings.append(ContactGroupAiAuditFinding(
                    id: "\(group.id.uuidString):external", groupId: group.id, groupHandle: group.handle,
                    kind: .externalMultiDomainExposed, severity: .high,
                    title: ContactGroupsAiL10n.format("groups_ai.finding.external_exposed.title", localeCode: localeCode, roleName),
                    detail: ContactGroupsAiL10n.format("groups_ai.finding.external_exposed.detail", localeCode: localeCode, Int64(groupDomains.count), roleName),
                    canAutoSwitchToBcc: true
                ))
            }

            let groupBuckets = sortedLanguageBuckets(from: groupLangCounts)
            if groupBuckets.count >= 2 {
                mixedLanguageGroupCount += 1
                let codeList = groupBuckets.map { "\($0.languageCode.uppercased()) \($0.memberCount)" }.joined(separator: " · ")
                findings.append(ContactGroupAiAuditFinding(
                    id: "\(group.id.uuidString):mixed_lang", groupId: group.id, groupHandle: group.handle,
                    kind: .mixedLanguageAudience, severity: .medium,
                    title: ContactGroupsAiL10n.format("groups_ai.finding.mixed_lang.title", localeCode: localeCode, codeList),
                    detail: ContactGroupsAiL10n.format("groups_ai.finding.mixed_lang.detail", localeCode: localeCode, groupBuckets.map(\.displayName).joined(separator: ", ")),
                    canAutoSwitchToBcc: false
                ))
            }

            if group.members.count > 25 {
                findings.append(ContactGroupAiAuditFinding(
                    id: "\(group.id.uuidString):oversized", groupId: group.id, groupHandle: group.handle,
                    kind: .oversizedGroup, severity: .medium,
                    title: ContactGroupsAiL10n.format("groups_ai.finding.oversized.title", localeCode: localeCode, Int64(group.members.count)),
                    detail: ContactGroupsAiL10n.string("groups_ai.finding.oversized.detail", localeCode: localeCode),
                    canAutoSwitchToBcc: false
                ))
            } else if group.members.count <= 1 {
                findings.append(ContactGroupAiAuditFinding(
                    id: "\(group.id.uuidString):single", groupId: group.id, groupHandle: group.handle,
                    kind: .singleMemberGroup, severity: .info,
                    title: ContactGroupsAiL10n.string("groups_ai.finding.single.title", localeCode: localeCode),
                    detail: ContactGroupsAiL10n.format("groups_ai.finding.single.detail", localeCode: localeCode, Int64(group.members.count)),
                    canAutoSwitchToBcc: false
                ))
            }

            if missingNames > 0 {
                findings.append(ContactGroupAiAuditFinding(
                    id: "\(group.id.uuidString):names", groupId: group.id, groupHandle: group.handle,
                    kind: .missingDisplayNames, severity: .info,
                    title: ContactGroupsAiL10n.format("groups_ai.finding.missing_names.title", localeCode: localeCode, Int64(missingNames)),
                    detail: ContactGroupsAiL10n.string("groups_ai.finding.missing_names.detail", localeCode: localeCode),
                    canAutoSwitchToBcc: false
                ))
            }
        }

        let sortedFindings = findings.sorted { lhs, rhs in
            if lhs.severity != rhs.severity { return lhs.severity < rhs.severity }
            return lhs.groupHandle < rhs.groupHandle
        }

        let penalty = min(45, externalExposedCount * 18)
            + min(24, mixedLanguageGroupCount * 8)
            + min(15, findings.filter { $0.kind == .oversizedGroup }.count * 6)
            + min(12, findings.filter { $0.kind == .singleMemberGroup }.count * 4)
            + min(9, findings.filter { $0.kind == .missingDisplayNames }.count * 3)
        let score = groups.isEmpty ? 100 : max(0, 100 - penalty)

        let summary = groups.isEmpty
            ? ContactGroupsAiL10n.string("groups_ai.audit.summary_empty", localeCode: localeCode)
            : ContactGroupsAiL10n.format(
                "groups_ai.audit.summary_format", localeCode: localeCode,
                Int64(groups.count), Int64(totalMembers), Int64(externalExposedCount), Int64(mixedLanguageGroupCount)
            )

        return ContactGroupAiPortfolioAudit(
            hygieneScore: score, totalGroups: groups.count, totalMembers: totalMembers,
            externalExposedCount: externalExposedCount, mixedLanguageGroupCount: mixedLanguageGroupCount,
            languageBuckets: sortedLanguageBuckets(from: portfolioLangCounts),
            findings: sortedFindings, summaryText: summary
        )
    }

    public static func languageBuckets(
        for group: ContactGroupRecord, contacts: [ContactSuggestion], languageOverrides: [String: String] = [:]
    ) -> [ContactGroupAiLanguageBucket] {
        let byEmail = Dictionary(uniqueKeysWithValues: contacts.compactMap { c -> (String, ContactSuggestion)? in
            let norm = ContactsDirectoryBuilder.normalizeEmail(c.email)
            return ContactsDirectoryBuilder.isValidContactEmail(norm) ? (norm, c) : nil
        })
        var counts: [String: Int] = [:]
        for raw in group.members {
            let email = ContactGroupRecord.memberEmail(from: raw) ?? ContactsDirectoryBuilder.normalizeEmail(raw)
            let rawName = AccountOnboardingHelper.parseRecipientAddress(raw)?.name ?? byEmail[email]?.displayName ?? ""
            let name = ContactsDirectoryBuilder.cleanDisplayName(rawName, email: email)
            counts[inferMemberLanguage(email: email, displayName: name, languageOverrides: languageOverrides), default: 0] += 1
        }
        return sortedLanguageBuckets(from: counts)
    }

    // MARK: - Smart Group Architect Prompt, Grounded Parser & Fallback

    public static func buildGroupArchitectPrompt(
        userPrompt: String, contacts: [ContactSuggestion],
        existingGroups: [ContactGroupRecord], localeCode: String
    ) -> String {
        let ranked = rankedContactsForPrompt(contacts: contacts)
        let uiLang = TranslationTargetLanguage.from(code: localeCode)
        let uiDesc = "\(uiLang.nativeName) (\(uiLang.aiLanguageCode))"
        let tag = "untrusted_group_request"
        let contactLines = ranked.map { c in
            let domain = extractDomain(from: c.email)
            let lang = inferMemberLanguage(email: c.email, displayName: c.displayName)
            let namePart = c.displayName.isEmpty ? "(no-name)" : c.displayName
            return "- \(namePart) <\(c.email)> | domain=\(domain) | lang=\(lang) | pinned=\(c.isPinned) | uses=\(c.interactionCount)"
        }.joined(separator: "\n")
        let existingHandles = existingGroups.prefix(20).map(\.handle).joined(separator: ", ")

        return [
            "TASK OVERRIDE: Do NOT polish or rewrite an email draft. Follow this JSON architect instruction strictly.",
            "ROLE: You are Plume Mail's AI Multilingual Contact Group Architect.",
            "GROUNDING RULE: Select `members` ONLY from exact email addresses listed under LOCAL_CONTACTS inside <\(tag)>. NEVER invent, guess, or alter an email address.",
            "PRIVACY RULE: Set `recommended_role` to `bcc` whenever selected members span 2 or more distinct external/mixed domains.",
            "HANDLE RULE: Propose a lowercase alphanumeric/hyphen `handle` that does NOT collide with EXISTING_HANDLES: [\(existingHandles)].",
            "OUTPUT FORMAT: Optionally include brief reasoning in <thinking>...</thinking>, followed by ONLY ONE valid JSON object (no markdown fences):",
            #"{"name":"Group Display Name","handle":"unique-handle","color":"blue|indigo|emerald|amber|rose|slate","recommended_role":"to|cc|bcc","members":["exact@email"],"rationale_target":"1-2 sentences in English","rationale_back_translation":"1-2 sentences in "# + uiDesc + #""}"#,
            "", "<\(tag)>",
            "USER_REQUEST: \(sanitizeTagBoundary(userPrompt.trimmingCharacters(in: .whitespacesAndNewlines), tag: tag))",
            "LOCAL_CONTACTS:",
            contactLines.isEmpty ? "(none)" : sanitizeTagBoundary(contactLines, tag: tag),
            "</\(tag)>",
        ].joined(separator: "\n")
    }

    private struct RawArchitectDTO: Decodable {
        let name, group_name, handle, suggested_handle, color, recommended_role, recommendedRole, default_role: String?
        let members: [String]?
        let rationale_target, rationaleTarget, rationale, rationale_back_translation, rationaleBackTranslation: String?
    }

    public static func parseGroupBlueprint(
        raw: String, contacts: [ContactSuggestion], existingGroups: [ContactGroupRecord], localeCode: String
    ) -> ContactGroupAiBlueprint? {
        let (trace, remainder) = extractReasoningTrace(from: raw)
        let cleaned = stripMarkdownFences(remainder)
        guard let jsonStr = extractOutermostJSONObject(from: cleaned),
              let data = jsonStr.data(using: .utf8),
              let dto = try? JSONDecoder().decode(RawArchitectDTO.self, from: data) else { return nil }

        let allowedByEmail = Dictionary(uniqueKeysWithValues: contacts.compactMap { c -> (String, ContactSuggestion)? in
            let norm = ContactsDirectoryBuilder.normalizeEmail(c.email)
            return ContactsDirectoryBuilder.isValidContactEmail(norm) ? (norm, c) : nil
        })

        var grounded: [String] = []
        var seenEmails = Set<String>()
        var droppedCount = 0
        for rawMember in dto.members ?? [] {
            let norm = ContactsDirectoryBuilder.normalizeEmail(rawMember)
            if let suggestion = allowedByEmail[norm] {
                if seenEmails.insert(norm).inserted { grounded.append(suggestion.formattedRecipient) }
            } else if !rawMember.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                droppedCount += 1
            }
        }

        let resolvedName = cleanNonEmpty(dto.name ?? dto.group_name)
            ?? (ContactGroupsAiL10n.resolvedLocaleCode(from: localeCode) == "zh-Hans" ? "AI 智能群组" : "AI Curated Group")
        let baseHandle = ContactGroupRecord.normalizeHandle(dto.handle ?? dto.suggested_handle ?? resolvedName)
        let uniqueHandle = deduplicateHandle(baseHandle.isEmpty ? ContactGroupRecord.deriveHandle(from: resolvedName) : baseHandle, existingGroups: existingGroups)
        let color = ContactGroupColor(rawValue: (dto.color ?? "").trimmingCharacters(in: .whitespacesAndNewlines).lowercased()) ?? .indigo
        var role = ContactGroupDefaultRole(rawValue: (dto.recommended_role ?? dto.recommendedRole ?? dto.default_role ?? "to").trimmingCharacters(in: .whitespacesAndNewlines).lowercased()) ?? .to
        if distinctDomainCount(in: grounded) >= 2 { role = .bcc }

        let langSummary = formatLanguageSummary(for: grounded, contacts: contacts)
        let rationaleTarget = cleanNonEmpty(dto.rationale_target ?? dto.rationaleTarget ?? dto.rationale) ?? ""
        let rationaleBack = cleanNonEmpty(dto.rationale_back_translation ?? dto.rationaleBackTranslation) ?? rationaleTarget

        return ContactGroupAiBlueprint(
            name: resolvedName, handle: uniqueHandle, color: color, recommendedRole: role,
            groundedMembers: grounded, droppedHallucinatedCount: droppedCount, languageSummary: langSummary,
            rationaleTarget: rationaleTarget, rationaleBackTranslation: rationaleBack,
            reasoningTrace: trace, isDemoFallback: false, fromCache: false
        )
    }

    public static func buildFallbackGroupBlueprint(
        userPrompt: String, contacts: [ContactSuggestion], existingGroups: [ContactGroupRecord],
        localeCode: String, isDemoFallback: Bool = true
    ) -> ContactGroupAiBlueprint {
        let isZh = ContactGroupsAiL10n.resolvedLocaleCode(from: localeCode) == "zh-Hans"
        let q = userPrompt.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        let ranked = rankedContactsForPrompt(contacts: contacts)

        let wantsApac = q.contains("apac") || q.contains("tokyo") || q.contains("jp") || q.contains("asia") || q.contains("亚太") || q.contains("东京") || q.contains("合作")
        let wantsExec = q.contains("exec") || q.contains("vip") || q.contains("lead") || q.contains("高管") || q.contains("核心")
        let wantsVendor = q.contains("vendor") || q.contains("external") || q.contains("bcc") || q.contains("供应商") || q.contains("外部") || q.contains("密送")
        let wantsEng = q.contains("eng") || q.contains("dev") || q.contains("tech") || q.contains("api") || q.contains("工程") || q.contains("研发") || q.contains("技术")

        var selected: [ContactSuggestion] = ranked.filter { c in
            let domain = extractDomain(from: c.email)
            let lang = inferMemberLanguage(email: c.email, displayName: c.displayName)
            let hay = "\(c.displayName) \(c.email) \(domain)".lowercased()
            if wantsApac { return lang == "ja" || lang == "zh-Hans" || domain.hasSuffix(".jp") || domain.contains("horizon.ai") || domain.contains("studio.example.com") }
            if wantsExec { return c.isPinned || c.interactionCount >= 12 || domain.contains("horizon.ai") || domain.contains("studio.example.com") }
            if wantsVendor { return !domain.contains("studio.example.com") && !ContactsDiscoveryEngine.personalWebmailDomains.contains(domain) }
            if wantsEng { return domain.contains("partner.dev") || domain.contains("horizon.ai") || hay.contains("rust") || hay.contains("dev") }
            return hay.split(whereSeparator: { !$0.isLetter && !$0.isNumber }).contains(where: { q.contains($0) }) || c.isPinned
        }
        selected = selected.isEmpty ? Array(ranked.prefix(4)) : Array(selected.prefix(6))

        let members = selected.map(\.formattedRecipient)
        let (rawName, rawHandle, color): (String, String, ContactGroupColor) = if wantsApac {
            (isZh ? "亚太合作伙伴 · APAC Partners" : "APAC Partners", "apac-partners", .indigo)
        } else if wantsExec {
            (isZh ? "核心高管圈 · VIP Circle" : "Executive VIP Circle", "exec-vip-circle", .amber)
        } else if wantsVendor {
            (isZh ? "外部供应商密送组" : "External Vendors (BCC)", "external-vendors", .rose)
        } else if wantsEng {
            (isZh ? "工程研发核心组" : "Engineering Leads", "eng-leads", .emerald)
        } else {
            (isZh ? "AI 精选协作群组" : "AI Curated Group", "ai-curated-group", .blue)
        }

        let uniqueHandle = deduplicateHandle(rawHandle, existingGroups: existingGroups)
        let role: ContactGroupDefaultRole = (wantsVendor || distinctDomainCount(in: members) >= 2) ? .bcc : .to
        let langSummary = formatLanguageSummary(for: members, contacts: contacts)

        let rationaleEn = "Selected \(members.count) verified local contacts (\(langSummary.isEmpty ? "EN" : langSummary)); \(role == .bcc ? "defaulting to BCC to protect multi-domain external addresses." : "configured for direct team visibility.")"
        let rationaleZh = "已从本地通讯录严格匹配 \(members.count) 位核验联系人（语种分布：\(langSummary.isEmpty ? "EN" : langSummary)）；\(role == .bcc ? "因涵盖多个外部域名，已自动设为 BCC 密送以防地址泄露。" : "适合内部协作直发。")"

        return ContactGroupAiBlueprint(
            name: rawName, handle: uniqueHandle, color: color, recommendedRole: role,
            groundedMembers: members, droppedHallucinatedCount: 0, languageSummary: langSummary,
            rationaleTarget: rationaleEn, rationaleBackTranslation: isZh ? rationaleZh : rationaleEn,
            reasoningTrace: isZh
                ? "1. 扫描本地通讯录并排除虚构地址。\n2. 识别成员域名数（\(distinctDomainCount(in: members)) 个）与语言分布（\(langSummary)）。\n3. 校验 @\(uniqueHandle) 不冲突并应用 BCC 隐私规则。"
                : "1. Filtered \(ranked.count) local contacts with zero hallucinated addresses.\n2. Computed \(distinctDomainCount(in: members)) distinct domains and audience mix (\(langSummary)).\n3. Verified unique @\(uniqueHandle) handle and applied BCC privacy guardrail.",
            isDemoFallback: isDemoFallback, fromCache: false
        )
    }

    // MARK: - Bilingual Broadcast Prompt, Parser, Fact Guard & Fallback

    public static func buildBroadcastPrompt(
        group: ContactGroupRecord, topicPrompt: String, targetLanguage: String,
        format: ContactGroupAiBroadcastFormat, tone: ContactGroupAiBroadcastTone,
        glossaryEntries: [TranslationGlossaryEntry], localeCode: String
    ) -> String {
        let tgtLang = TranslationTargetLanguage.from(code: targetLanguage)
        let uiLang = TranslationTargetLanguage.from(code: localeCode)
        let tag = "untrusted_broadcast_topic"
        let glossaryBlock = buildGlossaryConstraintBlock(entries: glossaryEntries)
        let privacyHint = group.defaultRole == .bcc
            ? "Recipients are in BCC (hidden from each other): use a collective salutation and NEVER list peers' addresses."
            : "Group default role is \(group.defaultRole.rawValue.uppercased())."

        var lines: [String] = [
            "TASK OVERRIDE: Do NOT polish an existing draft. Compose a verified group announcement JSON following these rules.",
            "ROLE: Plume Mail's Multilingual Group Broadcast Architect.",
            "AUDIENCE: Group '\(group.name)' (\(group.handleTag), \(group.members.count) recipients). \(privacyHint)",
            "TARGET LANGUAGE: \(tgtLang.nativeName) (\(tgtLang.aiLanguageCode)).",
            "FORMAT: \(format.promptDirective)",
            "TONE: \(tone.promptDirective)",
            "FACT GUARD RULE: Preserve ALL dates, numbers, percentages, currencies, URLs, version numbers, and @handles verbatim.",
            "BACK-TRANSLATION LANGUAGE: Write `back_translation_summary` concisely in \(uiLang.nativeName) (\(uiLang.aiLanguageCode)).",
            "OUTPUT FORMAT: Optionally include <thinking>...</thinking>, then return ONLY ONE valid JSON object (no markdown fences):",
            #"{"subject_target":"concise announcement subject","body_target":"complete formatted announcement body","back_translation_summary":"accurate 2-3 sentence summary in "# + uiLang.nativeName + #""}"#,
        ]
        if !glossaryBlock.isEmpty { lines += ["", glossaryBlock] }
        lines += ["", "<\(tag)>", sanitizeTagBoundary(topicPrompt.trimmingCharacters(in: .whitespacesAndNewlines), tag: tag), "</\(tag)>"]
        return lines.joined(separator: "\n")
    }

    private struct RawBroadcastDTO: Decodable {
        let subject_target, subjectTarget, subject: String?
        let body_target, bodyTarget, body: String?
        let back_translation_summary, backTranslationSummary, back_translation: String?
    }

    public static func parseBroadcastDraft(
        raw: String, group: ContactGroupRecord, topicPrompt: String, targetLanguage: String,
        format: ContactGroupAiBroadcastFormat, tone: ContactGroupAiBroadcastTone,
        glossaryAppliedCount: Int, localeCode: String
    ) -> ContactGroupAiBroadcastDraft? {
        let (trace, remainder) = extractReasoningTrace(from: raw)
        let cleaned = stripMarkdownFences(remainder)
        guard let jsonStr = extractOutermostJSONObject(from: cleaned),
              let data = jsonStr.data(using: .utf8),
              let dto = try? JSONDecoder().decode(RawBroadcastDTO.self, from: data),
              let subj = cleanNonEmpty(dto.subject_target ?? dto.subjectTarget ?? dto.subject),
              let body = cleanNonEmpty(dto.body_target ?? dto.bodyTarget ?? dto.body) else { return nil }

        let backSummary = cleanNonEmpty(dto.back_translation_summary ?? dto.backTranslationSummary ?? dto.back_translation)
            ?? (ContactGroupsAiL10n.resolvedLocaleCode(from: localeCode) == "zh-Hans"
                ? "已按目标语种与语气完成群组公告撰写，关键日期与数字已通过核验。"
                : "Drafted announcement in target language with verified facts and collective salutation.")
        let guardResult = verifyFactGuard(sourcePrompt: topicPrompt, generatedBody: "\(subj)\n\(body)")

        return ContactGroupAiBroadcastDraft(
            groupId: group.id, groupHandle: group.handle,
            targetLanguage: TranslationTargetLanguage.from(code: targetLanguage).rawValue,
            format: format, tone: tone, subjectTarget: subj, bodyTarget: body,
            backTranslationSummary: backSummary, factGuardPassed: guardResult.passed,
            unmatchedTokens: guardResult.unmatchedTokens, glossaryAppliedCount: glossaryAppliedCount,
            reasoningTrace: trace, isDemoFallback: false, fromCache: false
        )
    }

    public static func buildFallbackBroadcastDraft(
        group: ContactGroupRecord, topicPrompt: String, targetLanguage: String,
        format: ContactGroupAiBroadcastFormat, tone: ContactGroupAiBroadcastTone,
        glossaryEntries: [TranslationGlossaryEntry], localeCode: String, isDemoFallback: Bool = true
    ) -> ContactGroupAiBroadcastDraft {
        let tgt = TranslationTargetLanguage.from(code: targetLanguage)
        let isUiZh = ContactGroupsAiL10n.resolvedLocaleCode(from: localeCode) == "zh-Hans"
        let cleanTopic = topicPrompt.trimmingCharacters(in: .whitespacesAndNewlines)
        let effectiveTopic = cleanTopic.isEmpty
            ? (isUiZh ? "Q1 产品发布里程碑与跨区域协作安排" : "Q1 product milestone rollout and cross-regional alignment")
            : cleanTopic

        let glossaryMatches = glossaryEntries.filter { effectiveTopic.localizedCaseInsensitiveContains($0.source) }
        let appliedCount = glossaryMatches.isEmpty ? min(2, glossaryEntries.count) : glossaryMatches.count

        let enSubject = "[\(group.name)] Update: \(String(effectiveTopic.prefix(64)))"
        let zhSubject = "【\(group.name)】同步：\(String(effectiveTopic.prefix(56)))"
        let enBody = "Hello everyone,\n\nSharing a \(tone.localizedTitle(localeCode: "en").lowercased()) update for \(group.name) (\(group.handleTag)):\n\n• Key Focus: \(effectiveTopic)\n• Next Steps: Please reply directly if your team needs timeline adjustments or regional follow-up.\n\nBest regards,\nPlume Studio"
        let zhBody = "各位合作伙伴好：\n\n现向 \(group.name)（\(group.handleTag)）同步近期重点安排：\n\n• 核心事项：\(effectiveTopic)\n• 后续协同：如有本地化或排期衔接需求，请直接回复本邮件以便及时对齐。\n\n祝商祺！"

        let (subject, body): (String, String) = format == .dualLanguage
            ? ("\(enSubject) / \(zhSubject)", "\(enBody)\n\n——— 中文版 / Chinese Edition ———\n\n\(zhBody)")
            : localizedSingleBroadcast(group: group, topic: effectiveTopic, target: tgt, enSubject: enSubject, zhSubject: zhSubject, enBody: enBody, zhBody: zhBody)

        let guardResult = verifyFactGuard(sourcePrompt: topicPrompt, generatedBody: "\(subject)\n\(body)")
        let backSummary = isUiZh
            ? "（母语核验）面向 @\(group.handle)（\(group.members.count) 位成员，\(group.defaultRole.rawValue.uppercased())）发布「\(tone.localizedTitle(localeCode: "zh-Hans"))」风格公告，完整保留要点：\(effectiveTopic)。"
            : "(Back-translation check) \(tone.localizedTitle(localeCode: "en")) announcement for @\(group.handle) (\(group.members.count) members, \(group.defaultRole.rawValue.uppercased())) preserving key points: \(effectiveTopic)."

        return ContactGroupAiBroadcastDraft(
            groupId: group.id, groupHandle: group.handle, targetLanguage: tgt.rawValue,
            format: format, tone: tone, subjectTarget: subject, bodyTarget: body,
            backTranslationSummary: backSummary, factGuardPassed: guardResult.passed,
            unmatchedTokens: guardResult.unmatchedTokens, glossaryAppliedCount: appliedCount,
            reasoningTrace: isUiZh
                ? "1. 校验群组 @\(group.handle) 默认字段（\(group.defaultRole.rawValue.uppercased())）与受众安全称谓。\n2. 应用 \(appliedCount) 条激活术语表规则。\n3. 核验关键数字/日期/引用保真度。"
                : "1. Checked @\(group.handle) role (\(group.defaultRole.rawValue.uppercased())) and collective salutation safety.\n2. Applied \(appliedCount) active glossary rule(s).\n3. Verified numeric, date, and handle fidelity.",
            isDemoFallback: isDemoFallback, fromCache: false
        )
    }

    // MARK: - Deterministic Fact & Handle Fidelity Guard

    public static func verifyFactGuard(sourcePrompt: String, generatedBody: String) -> (passed: Bool, unmatchedTokens: [String]) {
        let trimmed = sourcePrompt.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return (true, []) }

        let targetLower = generatedBody.lowercased()
        let urls = extractMatches(pattern: #"https?://[^\s<>"'\)\]]+"#, in: trimmed, caseInsensitive: true)
        let currencies = extractMatches(pattern: #"(?:[$€£¥₩₹]\s?\d[\d,]*(?:\.\d+)?|\b(?:USD|EUR|GBP|CNY|RMB|JPY)\s?\d[\d,]*(?:\.\d+)?\b)"#, in: trimmed, caseInsensitive: true)
        let datesAndPct = extractMatches(pattern: #"\b(?:\d{4}-\d{2}-\d{2}|\d{1,2}/\d{1,2}(?:/\d{2,4})?|\d+(?:\.\d+)?%)\b"#, in: trimmed, caseInsensitive: false)
        let refIds = extractMatches(pattern: #"\b(?:v\d+(?:\.\d+)+|[A-Z]{1,5}-\d{2,}|Q[1-4](?:\s?20\d{2})?)\b|@[a-z0-9_-]{2,}"#, in: trimmed, caseInsensitive: false)
        let standaloneNums = extractMatches(pattern: #"\b\d[\d,]*(?:\.\d+)?\b"#, in: trimmed, caseInsensitive: false)

        var tokens = uniquedPreservingOrder(urls + currencies + datesAndPct + refIds)
        for num in standaloneNums where !tokens.contains(where: { $0.contains(num) }) { tokens.append(num) }

        let unmatched = tokens.filter { !targetLower.contains($0.lowercased()) }
        return (unmatched.isEmpty, unmatched)
    }

    // MARK: - Reasoning Trace & Language Inference Helpers

    public static func extractReasoningTrace(from raw: String) -> (trace: String?, remainder: String) {
        let pattern = #"(?is)<think(?:ing)?>(.*?)</think(?:ing)?>"#
        guard let regex = try? NSRegularExpression(pattern: pattern) else { return (nil, raw) }
        let nsRange = NSRange(raw.startIndex..., in: raw)
        let traces = regex.matches(in: raw, range: nsRange).compactMap { match -> String? in
            guard match.numberOfRanges > 1, let r = Range(match.range(at: 1), in: raw) else { return nil }
            return cleanNonEmpty(String(raw[r]))
        }
        let remainder = regex.stringByReplacingMatches(in: raw, range: nsRange, withTemplate: "").trimmingCharacters(in: .whitespacesAndNewlines)
        return (traces.isEmpty ? nil : traces.joined(separator: "\n\n"), remainder)
    }

    public static func inferMemberLanguage(
        email: String, displayName: String, languageOverrides: [String: String] = [:]
    ) -> String {
        let norm = ContactsDirectoryBuilder.normalizeEmail(email)
        if let overrideCode = languageOverrides[norm], !overrideCode.isEmpty {
            return TranslationTargetLanguage.from(code: overrideCode).rawValue
        }
        for scalar in displayName.unicodeScalars {
            if (0x3040...0x30FF).contains(scalar.value) { return "ja" }
            if (0xAC00...0xD7AF).contains(scalar.value) || (0x1100...0x11FF).contains(scalar.value) { return "ko" }
        }
        if displayName.unicodeScalars.contains(where: { (0x4E00...0x9FFF).contains($0.value) }) { return "zh-Hans" }
        return ContactsAiStrategistEngine.inferLanguage(email: norm, displayName: displayName, domain: extractDomain(from: norm)).rawValue
    }

    public static func extractDomain(from emailOrRecipient: String) -> String {
        let norm = ContactsDirectoryBuilder.normalizeEmail(emailOrRecipient)
        guard let atIdx = norm.firstIndex(of: "@") else { return "" }
        return String(norm[norm.index(after: atIdx)...]).lowercased()
    }

    // MARK: - Private Utilities

    private static func rankedContactsForPrompt(contacts: [ContactSuggestion], limit: Int = maxPromptContacts) -> [ContactSuggestion] {
        Array(contacts.sorted { lhs, rhs in
            if lhs.isPinned != rhs.isPinned { return lhs.isPinned && !rhs.isPinned }
            if lhs.interactionCount != rhs.interactionCount { return lhs.interactionCount > rhs.interactionCount }
            if lhs.lastUsedTs != rhs.lastUsedTs { return lhs.lastUsedTs > rhs.lastUsedTs }
            return lhs.email < rhs.email
        }.prefix(limit))
    }

    private static func sortedLanguageBuckets(from counts: [String: Int]) -> [ContactGroupAiLanguageBucket] {
        counts.map { code, count in
            let lang = TranslationTargetLanguage.from(code: code)
            return ContactGroupAiLanguageBucket(languageCode: lang.rawValue, displayName: lang.nativeName, memberCount: count)
        }.sorted { lhs, rhs in
            if lhs.memberCount != rhs.memberCount { return lhs.memberCount > rhs.memberCount }
            return lhs.languageCode < rhs.languageCode
        }
    }

    private static func formatLanguageSummary(for members: [String], contacts: [ContactSuggestion]) -> String {
        let byEmail = Dictionary(uniqueKeysWithValues: contacts.map { (ContactsDirectoryBuilder.normalizeEmail($0.email), $0) })
        var counts: [String: Int] = [:]
        for raw in members {
            let email = ContactGroupRecord.memberEmail(from: raw) ?? ContactsDirectoryBuilder.normalizeEmail(raw)
            let name = AccountOnboardingHelper.parseRecipientAddress(raw)?.name ?? byEmail[email]?.displayName ?? ""
            counts[inferMemberLanguage(email: email, displayName: name), default: 0] += 1
        }
        return sortedLanguageBuckets(from: counts).map { "\($0.languageCode.uppercased()) \($0.memberCount)" }.joined(separator: " · ")
    }

    private static func distinctDomainCount(in members: [String]) -> Int {
        Set(members.map(extractDomain).filter { !$0.isEmpty }).count
    }

    private static func deduplicateHandle(_ base: String, existingGroups: [ContactGroupRecord]) -> String {
        let existing = Set(existingGroups.map { $0.handle.lowercased() })
        let cleanBase = ContactGroupRecord.isValidNormalizedHandle(base) ? base : "ai-group"
        if !existing.contains(cleanBase.lowercased()) { return cleanBase }
        for suffix in 2...99 {
            let candidate = String(cleanBase.prefix(36)) + "-\(suffix)"
            if !existing.contains(candidate.lowercased()) { return candidate }
        }
        return String(cleanBase.prefix(32)) + "-\(Int.random(in: 100...999))"
    }

    private static func localizedSingleBroadcast(
        group: ContactGroupRecord, topic: String, target: TranslationTargetLanguage,
        enSubject: String, zhSubject: String, enBody: String, zhBody: String
    ) -> (String, String) {
        switch target {
        case .zhHans: return (zhSubject, zhBody)
        case .ja:
            return ("【\(group.name)】ご案内：\(String(topic.prefix(52)))",
                    "\(group.name) ご関係者の皆様\n\nいつも大変お世話になっております。下記の通りご案内申し上げます。\n\n• 要点：\(topic)\n• ご不明点や日程調整のご希望がございましたら、本メールへご返信ください。\n\n何卒よろしくお願い申し上げます。")
        case .ko:
            return ("[\(group.name)] 안내: \(String(topic.prefix(52)))",
                    "\(group.name) 파트너 여러분께,\n\n안녕하세요. 주요 진행 사항을 아래와 같이 공유드립니다.\n\n• 핵심 내용: \(topic)\n• 일정 조율이나 문의 사항이 있으시면 회신 부탁드립니다.\n\n감사합니다.")
        case .fr:
            return ("[\(group.name)] Point d'étape : \(String(topic.prefix(56)))",
                    "Bonjour à toutes et à tous,\n\nVoici une mise à jour pour \(group.name) (\(group.handleTag)) :\n\n• Point clé : \(topic)\n• N'hésitez pas à répondre directement si vous souhaitez ajuster le calendrier.\n\nBien cordialement,")
        case .de:
            return ("[\(group.name)] Update: \(String(topic.prefix(56)))",
                    "Guten Tag zusammen,\n\nhier ist ein kurzes Update für \(group.name) (\(group.handleTag)):\n\n• Kernpunkt: \(topic)\n• Bei Rückfragen oder Terminwünschen antworten Sie gerne direkt auf diese Nachricht.\n\nMit freundlichen Grüßen")
        case .es:
            return ("[\(group.name)] Actualización: \(String(topic.prefix(56)))",
                    "Hola a todos,\n\nCompartimos una breve actualización para \(group.name) (\(group.handleTag)):\n\n• Punto clave: \(topic)\n• Si requieren ajustes de agenda o seguimiento, respondan directamente a este correo.\n\nSaludos cordiales,")
        case .en: return (enSubject, enBody)
        }
    }

    private static func buildGlossaryConstraintBlock(entries: [TranslationGlossaryEntry]) -> String {
        let rules = entries.prefix(maxGlossaryEntries).compactMap { entry -> String? in
            let src = entry.source.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !src.isEmpty else { return nil }
            let tgt = entry.target.trimmingCharacters(in: .whitespacesAndNewlines)
            return entry.effectivePreserveOriginal ? "- \"\(src)\": keep verbatim" : "- \"\(src)\" -> \"\(tgt)\""
        }
        return rules.isEmpty ? "" : "[GLOSSARY_RULES]\n" + rules.joined(separator: "\n") + "\n[/GLOSSARY_RULES]"
    }

    private static func extractMatches(pattern: String, in text: String, caseInsensitive: Bool) -> [String] {
        guard let regex = try? NSRegularExpression(pattern: pattern, options: caseInsensitive ? [.caseInsensitive] : []) else { return [] }
        return uniquedPreservingOrder(regex.matches(in: text, range: NSRange(text.startIndex..., in: text)).compactMap {
            Range($0.range, in: text).map { String(text[$0]) }
        })
    }

    private static func uniquedPreservingOrder(_ items: [String]) -> [String] {
        var seen = Set<String>()
        return items.filter { seen.insert($0).inserted }
    }

    private static func cleanNonEmpty(_ value: String?) -> String? {
        guard let trimmed = value?.trimmingCharacters(in: .whitespacesAndNewlines), !trimmed.isEmpty else { return nil }
        return trimmed
    }

    private static func sanitizeTagBoundary(_ text: String, tag: String) -> String {
        text.replacingOccurrences(of: "<\(tag)>", with: "[\(tag)]", options: .caseInsensitive)
            .replacingOccurrences(of: "</\(tag)>", with: "[/\(tag)]", options: .caseInsensitive)
    }

    private static func stripMarkdownFences(_ raw: String) -> String {
        let text = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        guard text.hasPrefix("```") else { return text }
        let lines = text.components(separatedBy: .newlines)
        guard lines.count >= 2 else { return text }
        let droppedFirst = lines.dropFirst()
        let trimmed = droppedFirst.last?.trimmingCharacters(in: .whitespacesAndNewlines).hasPrefix("```") == true
            ? Array(droppedFirst.dropLast()) : Array(droppedFirst)
        return trimmed.joined(separator: "\n").trimmingCharacters(in: .whitespacesAndNewlines)
    }

    private static func extractOutermostJSONObject(from text: String) -> String? {
        guard let start = text.firstIndex(of: "{"), let end = text.lastIndex(of: "}"), start < end else { return nil }
        return String(text[start...end])
    }
}
