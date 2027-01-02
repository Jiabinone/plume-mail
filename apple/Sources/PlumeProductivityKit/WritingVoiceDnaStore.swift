import Foundation
import Observation
import PlumeModels

/// Local Application Support JSON store for the user's Writing Voice & Style DNA profile.
/// Strictly isolated in memory when `--demo` mode is active.
@MainActor
@Observable
package final class WritingVoiceDnaStore {
    package static let shared = WritingVoiceDnaStore()

    package var profile: WritingVoiceProfile
    package private(set) var isDemoMode: Bool

    private let storageURL: URL?
    private var hasMutatedDemoState: Bool = false
    private var seededLocaleCode: String? = nil

    package init(
        storageURL: URL? = WritingVoiceDnaStore.defaultStorageURL(),
        isDemoMode: Bool = ProcessInfo.processInfo.arguments.contains("--demo"),
        localeCode: String = Locale.preferredLanguages.first ?? "en"
    ) {
        self.storageURL = storageURL
        self.isDemoMode = isDemoMode
        if isDemoMode {
            self.seededLocaleCode = WritingVoiceDnaL10n.resolvedLocaleCode(from: localeCode)
            self.profile = Self.defaultProfile(localeCode: localeCode)
        } else {
            self.profile = Self.loadFromDisk(url: storageURL) ?? Self.defaultProfile(localeCode: localeCode)
        }
    }

    package static func defaultStorageURL() -> URL? {
        guard let base = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first else {
            return nil
        }
        return base
            .appendingPathComponent("PlumeMail", isDirectory: true)
            .appendingPathComponent("writing-voice-dna.json", isDirectory: false)
    }

    /// Synchronizes demo isolation without ever writing demo mutations to Application Support.
    package func configureForMode(isDemo: Bool, localeCode: String) {
        let resolvedLocale = WritingVoiceDnaL10n.resolvedLocaleCode(from: localeCode)
        if isDemo {
            if !isDemoMode {
                isDemoMode = true
                hasMutatedDemoState = false
                seededLocaleCode = resolvedLocale
                profile = Self.defaultProfile(localeCode: resolvedLocale)
            } else if !hasMutatedDemoState && seededLocaleCode != resolvedLocale {
                seededLocaleCode = resolvedLocale
                profile = Self.defaultProfile(localeCode: resolvedLocale)
            }
        } else if isDemoMode {
            isDemoMode = false
            hasMutatedDemoState = false
            seededLocaleCode = nil
            profile = Self.loadFromDisk(url: storageURL) ?? Self.defaultProfile(localeCode: resolvedLocale)
        }
    }

    // MARK: - Mutators

    package func setEnabled(_ enabled: Bool) {
        guard profile.isEnabled != enabled else { return }
        profile.isEnabled = enabled
        touchAndPersist()
    }

    package func updateProfile(_ updated: WritingVoiceProfile) {
        var normalized = updated
        normalized.traits = updated.traits.clamped()
        normalized.updatedAtTs = Int64(Date().timeIntervalSince1970)
        profile = normalized
        persistCurrentState()
    }

    package func updateProfileName(_ name: String) {
        let cleaned = name.trimmingCharacters(in: .newlines)
        guard profile.profileName != cleaned else { return }
        profile.profileName = cleaned
        touchAndPersist()
    }

    package func updateSummary(_ summary: String) {
        let cleaned = summary.trimmingCharacters(in: .newlines)
        guard profile.summary != cleaned else { return }
        profile.summary = cleaned
        touchAndPersist()
    }

    package func updateTraits(_ traits: WritingVoiceTraitScores) {
        let clamped = traits.clamped()
        guard profile.traits != clamped else { return }
        profile.traits = clamped
        touchAndPersist()
    }

    package func addOpening(_ phrase: String) {
        let cleaned = phrase.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !cleaned.isEmpty, !profile.preferredOpenings.contains(cleaned) else { return }
        profile.preferredOpenings.append(cleaned)
        touchAndPersist()
    }

    package func removeOpening(_ phrase: String) {
        profile.preferredOpenings.removeAll { $0 == phrase }
        touchAndPersist()
    }

    package func addClosing(_ phrase: String) {
        let cleaned = phrase.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !cleaned.isEmpty, !profile.preferredClosings.contains(cleaned) else { return }
        profile.preferredClosings.append(cleaned)
        touchAndPersist()
    }

    package func removeClosing(_ phrase: String) {
        profile.preferredClosings.removeAll { $0 == phrase }
        touchAndPersist()
    }

    package func addStructuralHabit(_ habit: String) {
        let cleaned = habit.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !cleaned.isEmpty, !profile.structuralHabits.contains(cleaned) else { return }
        profile.structuralHabits.append(cleaned)
        touchAndPersist()
    }

    package func removeStructuralHabit(_ habit: String) {
        profile.structuralHabits.removeAll { $0 == habit }
        touchAndPersist()
    }

    package func toggleCliche(id: String) {
        guard let idx = profile.bannedCliches.firstIndex(where: { $0.id == id }) else { return }
        profile.bannedCliches[idx].isEnabled.toggle()
        touchAndPersist()
    }

    package func addCliche(phrase: String, replacementHint: String, languageCode: String) {
        let cleanPhrase = phrase.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !cleanPhrase.isEmpty else { return }
        let exists = profile.bannedCliches.contains {
            $0.phrase.caseInsensitiveCompare(cleanPhrase) == .orderedSame
        }
        guard !exists else { return }
        let cleanHint = replacementHint.trimmingCharacters(in: .whitespacesAndNewlines)
        let rule = WritingVoiceClicheRule(
            id: "cliche-\(UUID().uuidString.lowercased())",
            phrase: cleanPhrase,
            languageCode: languageCode.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ? "en" : languageCode,
            replacementHint: cleanHint,
            isEnabled: true
        )
        profile.bannedCliches.insert(rule, at: 0)
        touchAndPersist()
    }

    package func removeCliche(id: String) {
        profile.bannedCliches.removeAll { $0.id == id }
        touchAndPersist()
    }

    package func updatePersona(_ persona: WritingVoiceLanguagePersona) {
        if let idx = profile.languagePersonas.firstIndex(where: { $0.id == persona.id }) {
            profile.languagePersonas[idx] = persona
        } else {
            profile.languagePersonas.append(persona)
        }
        touchAndPersist()
    }

    package func resetToDefault(localeCode: String) {
        profile = Self.defaultProfile(localeCode: localeCode)
        persistCurrentState()
    }

    // MARK: - Default Executive Bilingual Voice Profile

    package static func defaultProfile(localeCode: String) -> WritingVoiceProfile {
        let isZh = WritingVoiceDnaL10n.resolvedLocaleCode(from: localeCode) == "zh-Hans"
        return WritingVoiceProfile(
            isEnabled: true,
            profileName: isZh ? "双语高管精炼风格" : "Executive Bilingual Architect",
            summary: isZh
                ? "结论先行、条理分明，兼具跨文化商务分寸感与低冗余表达。"
                : "Bottom-line first, crisp bulleted decisions, warm yet strictly zero-fluff across English and Chinese.",
            traits: WritingVoiceTraitScores(
                directness: 82,
                warmth: 64,
                conciseness: 86,
                formality: 68
            ),
            preferredOpenings: [
                "Hi <Name>,",
                "Quick update on <Topic>:",
                "您好 <Name>：",
            ],
            preferredClosings: [
                "Best,",
                "Thanks,",
                "顺祝商祺，",
            ],
            structuralHabits: isZh
                ? [
                    "结论先行：首句直接交代决定、答复或核心诉求",
                    "超过两项待办时使用带负责人与截止时间的条目清单",
                    "常规沟通控制在 140 字 / 120 词以内，避免空洞寒暄",
                ]
                : [
                    "Lead with the decision, answer, or core ask in line 1",
                    "Use scannable bullets with owners and dates when >2 items",
                    "Keep routine emails under 120 words without filler intros",
                ],
            bannedCliches: defaultCliches(isZh: isZh),
            languagePersonas: defaultPersonas(isZh: isZh),
            extractedSampleCount: 12,
            updatedAtTs: Int64(Date().timeIntervalSince1970)
        )
    }

    package static func defaultCliches(isZh: Bool) -> [WritingVoiceClicheRule] {
        [
            WritingVoiceClicheRule(
                id: "builtin-hope-finds-well",
                phrase: "I hope this email finds you well",
                languageCode: "en",
                replacementHint: isZh ? "直接切入上下文或简短致谢" : "Start directly with context or a concrete thank-you",
                isEnabled: true
            ),
            WritingVoiceClicheRule(
                id: "builtin-delve",
                phrase: "delve",
                languageCode: "en",
                replacementHint: "review / examine / look into",
                isEnabled: true
            ),
            WritingVoiceClicheRule(
                id: "builtin-synergy",
                phrase: "synergy",
                languageCode: "en",
                replacementHint: "alignment / joint execution",
                isEnabled: true
            ),
            WritingVoiceClicheRule(
                id: "builtin-kindly-revert",
                phrase: "kindly revert",
                languageCode: "en",
                replacementHint: "please reply / let me know",
                isEnabled: true
            ),
            WritingVoiceClicheRule(
                id: "builtin-circle-back",
                phrase: "circle back",
                languageCode: "en",
                replacementHint: "follow up / revisit on Thursday",
                isEnabled: true
            ),
            WritingVoiceClicheRule(
                id: "builtin-zh-jingqizhe",
                phrase: "敬启者",
                languageCode: "zh-Hans",
                replacementHint: isZh ? "直接称呼对方姓名或团队名称" : "Address recipient by name or team",
                isEnabled: true
            ),
            WritingVoiceClicheRule(
                id: "builtin-zh-jincitongzhi",
                phrase: "谨此通知",
                languageCode: "zh-Hans",
                replacementHint: isZh ? "直接写“同步一下最新进度：”或明确事项" : "State the update directly without archaic phrasing",
                isEnabled: true
            ),
            WritingVoiceClicheRule(
                id: "builtin-zh-bushengganji",
                phrase: "不胜感激",
                languageCode: "zh-Hans",
                replacementHint: isZh ? "感谢您的协助 / 辛苦确认" : "Use natural thanks instead of stiff phrasing",
                isEnabled: true
            ),
        ]
    }

    package static func defaultPersonas(isZh: Bool) -> [WritingVoiceLanguagePersona] {
        [
            WritingVoiceLanguagePersona(
                id: TranslationTargetLanguage.en.rawValue,
                languageCode: "en",
                registerLabel: isZh ? "现代精炼商务英语" : "Crisp Modern Executive",
                preferredGreeting: "Hi <Name>,",
                preferredClosing: "Best,",
                culturalRule: isZh
                    ? "优先主动语态与短句；首句直达主题，避免过度铺垫与僵硬客套。"
                    : "Prefer active voice and short sentences; put the core decision or ask in sentence 1 without fluff."
            ),
            WritingVoiceLanguagePersona(
                id: TranslationTargetLanguage.zhHans.rawValue,
                languageCode: "zh-Hans",
                registerLabel: isZh ? "高效务实中文商务体" : "Pragmatic Bilingual Chinese",
                preferredGreeting: "您好 <Name>：",
                preferredClosing: "顺祝商祺，",
                culturalRule: isZh
                    ? "兼顾分寸与效率：先给结论与关键时间节点，避免公文腔与堆砌敬辞。"
                    : "Balance courtesy with clarity: open with the conclusion and timeline, avoiding bureaucratic phrasing."
            ),
            WritingVoiceLanguagePersona(
                id: TranslationTargetLanguage.ja.rawValue,
                languageCode: "ja",
                registerLabel: isZh ? "丁寧商务敬语体 (です・ます)" : "Polite Business Keigo (です・ます)",
                preferredGreeting: "<Name>様\n\nいつも大変お世話になっております。",
                preferredClosing: "何卒よろしくお願いいたします。",
                culturalRule: isZh
                    ? "保留必要的缓冲词与清晰要点分条；延期或拒绝对外方时采用柔和的クッション言葉。"
                    : "Use standard Japanese business framing with bulleted facts and soft cushion phrases (クッション言葉) for schedule shifts."
            ),
            WritingVoiceLanguagePersona(
                id: TranslationTargetLanguage.de.rawValue,
                languageCode: "de",
                registerLabel: isZh ? "严谨结构化德语 (Sie)" : "Structured Formal (Sie)",
                preferredGreeting: "Guten Tag <Name>,",
                preferredClosing: "Viele Grüße,",
                culturalRule: isZh
                    ? "对外部客户默认使用 Sie；明确列出时间节点、责任边界与可验证事实。"
                    : "Use formal Sie with external partners; state timelines, ownership, and factual trade-offs clearly."
            ),
            WritingVoiceLanguagePersona(
                id: TranslationTargetLanguage.fr.rawValue,
                languageCode: "fr",
                registerLabel: isZh ? "礼貌得体法语 (Vous)" : "Courteous Executive (Vous)",
                preferredGreeting: "Bonjour <Name>,",
                preferredClosing: "Bien cordialement,",
                culturalRule: isZh
                    ? "保持礼貌过渡与完整句式，再用清晰短段或清单交代行动项。"
                    : "Keep polite framing with vous, then transition cleanly into structured action items."
            ),
            WritingVoiceLanguagePersona(
                id: TranslationTargetLanguage.es.rawValue,
                languageCode: "es",
                registerLabel: isZh ? "明快专业西语" : "Warm Professional Spanish",
                preferredGreeting: "Hola <Name>,",
                preferredClosing: "Un saludo cordial,",
                culturalRule: isZh
                    ? "保持温和友善但不拖沓，重点动作与日期加粗或分段呈现。"
                    : "Warm opening followed by concise, direct next steps and clear dates."
            ),
            WritingVoiceLanguagePersona(
                id: TranslationTargetLanguage.ko.rawValue,
                languageCode: "ko",
                registerLabel: isZh ? "商务敬语体 (하십시오/해요)" : "Respectful Korean Business",
                preferredGreeting: "안녕하세요, <Name>님.",
                preferredClosing: "감사합니다.",
                culturalRule: isZh
                    ? "使用得体的商务敬语开场，重点确认事项分条列出以降低沟通歧义。"
                    : "Begin with respectful business honorifics and summarize action items cleanly in numbered bullets."
            ),
        ]
    }

    // MARK: - Persistence Helpers

    private func touchAndPersist() {
        profile.updatedAtTs = Int64(Date().timeIntervalSince1970)
        persistCurrentState()
    }

    private func persistCurrentState() {
        if isDemoMode {
            hasMutatedDemoState = true
            return
        }
        Self.saveToDisk(profile, url: storageURL)
    }

    private static func loadFromDisk(url: URL?) -> WritingVoiceProfile? {
        guard let url,
              let data = try? Data(contentsOf: url),
              let decoded = try? JSONDecoder().decode(WritingVoiceProfile.self, from: data)
        else {
            return nil
        }
        return decoded
    }

    private static func saveToDisk(_ profile: WritingVoiceProfile, url: URL?) {
        guard let url else { return }
        do {
            let parent = url.deletingLastPathComponent()
            try FileManager.default.createDirectory(at: parent, withIntermediateDirectories: true)
            let encoder = JSONEncoder()
            encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
            let data = try encoder.encode(profile)
            try data.write(to: url, options: .atomic)
        } catch {
            // Keep in-memory state resilient if disk write fails in restricted sandboxes.
        }
    }
}
