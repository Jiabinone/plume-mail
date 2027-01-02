import Foundation
import Observation
import PlumeModels

/// Per-sender language, tone, and cultural etiquette strategy store.
/// Persists to `UserDefaults` under an explicit key prefix and remains strictly isolated in memory under `--demo`.
@MainActor
@Observable
public final class SenderLanguageProfileStore {
    public static let shared = SenderLanguageProfileStore()
    public static let standardKeyPrefix = "plume.sender.languageProfiles.v1"
    public static let demoKeyPrefix = "plume.sender.languageProfiles.demo.v1"

    private let defaults: UserDefaults
    private let keyPrefix: String
    public private(set) var isDemoMode: Bool
    private var hasSeededDemo: Bool = false

    private var profilesByAddr: [String: SenderLanguageProfile] = [:]

    public init(
        defaults: UserDefaults = .standard,
        keyPrefix: String = standardKeyPrefix,
        isDemoMode: Bool = ProcessInfo.processInfo.arguments.contains("--demo")
    ) {
        self.defaults = defaults
        self.keyPrefix = keyPrefix
        self.isDemoMode = isDemoMode
        if !isDemoMode {
            self.profilesByAddr = Self.loadProfiles(from: defaults, key: Self.storageKey(prefix: keyPrefix, isDemo: false))
        }
    }

    public func configureDemoModeIfNeeded(isDemo: Bool, localeCode: String) {
        if isDemo {
            if !isDemoMode {
                isDemoMode = true
                hasSeededDemo = false
                profilesByAddr = [:]
            }
            guard !hasSeededDemo else { return }
            hasSeededDemo = true
            seedDemoProfiles(localeCode: localeCode)
        } else if isDemoMode {
            isDemoMode = false
            hasSeededDemo = false
            profilesByAddr = Self.loadProfiles(from: defaults, key: Self.storageKey(prefix: keyPrefix, isDemo: false))
        }
    }

    public func profile(for senderAddr: String) -> SenderLanguageProfile {
        let norm = normalize(senderAddr)
        guard !norm.isEmpty else {
            return SenderLanguageProfile.defaultProfile(for: senderAddr)
        }
        return profilesByAddr[norm] ?? SenderLanguageProfile.defaultProfile(for: norm)
    }

    public func hasCustomProfile(for senderAddr: String) -> Bool {
        let norm = normalize(senderAddr)
        guard !norm.isEmpty else { return false }
        return profilesByAddr[norm]?.isCustomized ?? false
    }

    public func allCustomizedProfiles() -> [SenderLanguageProfile] {
        profilesByAddr.values
            .filter(\.isCustomized)
            .sorted { lhs, rhs in
                if lhs.updatedAtTs != rhs.updatedAtTs {
                    return lhs.updatedAtTs > rhs.updatedAtTs
                }
                return lhs.senderAddr < rhs.senderAddr
            }
    }

    public func save(_ profile: SenderLanguageProfile) {
        let norm = normalize(profile.senderAddr)
        guard !norm.isEmpty else { return }

        var sanitized = profile
        sanitized.senderAddr = norm
        sanitized.preferredTranslationTarget = SenderLanguageProfile.normalizeLanguageCode(profile.preferredTranslationTarget)
        sanitized.preferredReplyLanguage = SenderLanguageProfile.normalizeLanguageCode(profile.preferredReplyLanguage)
        sanitized.culturalEtiquetteNote = profile.culturalEtiquetteNote.trimmingCharacters(in: .whitespacesAndNewlines)
        sanitized.updatedAtTs = Int64(Date().timeIntervalSince1970)

        if sanitized.isCustomized {
            profilesByAddr[norm] = sanitized
        } else {
            profilesByAddr.removeValue(forKey: norm)
        }
        persistIfNeeded()
    }

    public func reset(for senderAddr: String) {
        let norm = normalize(senderAddr)
        guard !norm.isEmpty else { return }
        if profilesByAddr.removeValue(forKey: norm) != nil {
            persistIfNeeded()
        }
    }

    @discardableResult
    public func adoptBriefStrategy(
        for senderAddr: String,
        brief: SenderAiRelationshipBrief
    ) -> SenderLanguageProfile {
        var next = profile(for: senderAddr)
        let normalizedSuggestedReply = SenderLanguageProfile.normalizeLanguageCode(brief.suggestedReplyLanguage)
        let normalizedDetected = SenderLanguageProfile.normalizeLanguageCode(brief.detectedLanguage)

        if let normalizedSuggestedReply {
            next.preferredReplyLanguage = normalizedSuggestedReply
        }
        if brief.suggestedTone != .inherit {
            next.translationTone = brief.suggestedTone
        }
        if let normalizedDetected,
           normalizedDetected != SenderAiProfileL10n.resolvedLocaleCode(from: brief.outputLanguage) {
            next.autoTranslateForeign = true
            if next.preferredTranslationTarget == nil {
                next.preferredTranslationTarget = SenderLanguageProfile.normalizeLanguageCode(brief.outputLanguage)
            }
        }
        let cleanTip = brief.culturalEtiquetteTip.trimmingCharacters(in: .whitespacesAndNewlines)
        if !cleanTip.isEmpty {
            next.culturalEtiquetteNote = cleanTip
        }
        save(next)
        return profile(for: senderAddr)
    }

    // MARK: - Private Helpers

    private func normalize(_ raw: String) -> String {
        SenderRelationshipEngine.normalizeEmail(raw)
    }

    private func seedDemoProfiles(localeCode: String) {
        let isZh = SenderAiProfileL10n.resolvedLocaleCode(from: localeCode) == "zh-Hans"
        let now = Int64(Date().timeIntervalSince1970)
        let seeds: [SenderLanguageProfile] = [
            SenderLanguageProfile(
                senderAddr: "zhiyao.lin@studio.example.com",
                preferredTranslationTarget: isZh ? "zh-Hans" : "en",
                preferredReplyLanguage: "zh-Hans",
                translationTone: .conciseExecutive,
                autoTranslateForeign: false,
                culturalEtiquetteNote: isZh
                    ? "设计评审负责人；优先给结论与视觉取舍，附关键截图或版本号。"
                    : "Design lead; lead with visual tradeoffs and attach build numbers or screenshots.",
                updatedAtTs: now - 3600
            ),
            SenderLanguageProfile(
                senderAddr: "david@partner.dev",
                preferredTranslationTarget: isZh ? "zh-Hans" : "en",
                preferredReplyLanguage: "en",
                translationTone: .technicalLiteral,
                autoTranslateForeign: true,
                culturalEtiquetteNote: isZh
                    ? "工程合作方；保留接口名与 SLA 英文原文，回复中明确联调时间窗与责任人。"
                    : "Partner engineering lead; preserve API identifiers verbatim and state clear integration windows.",
                updatedAtTs: now - 7200
            ),
        ]
        for seed in seeds {
            profilesByAddr[seed.senderAddr] = seed
        }
    }

    private static func storageKey(prefix: String, isDemo: Bool) -> String {
        isDemo ? "\(prefix).demo" : prefix
    }

    private func persistIfNeeded() {
        // Keep --demo sessions strictly isolated in memory without polluting real UserDefaults.
        guard !isDemoMode else { return }
        let key = Self.storageKey(prefix: keyPrefix, isDemo: false)
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.sortedKeys]
        if let data = try? encoder.encode(profilesByAddr) {
            defaults.set(data, forKey: key)
        }
    }

    private static func loadProfiles(from defaults: UserDefaults, key: String) -> [String: SenderLanguageProfile] {
        guard let data = defaults.data(forKey: key),
              let decoded = try? JSONDecoder().decode([String: SenderLanguageProfile].self, from: data) else {
            return [:]
        }
        var cleaned: [String: SenderLanguageProfile] = [:]
        for (rawAddr, entry) in decoded {
            let norm = SenderRelationshipEngine.normalizeEmail(entry.senderAddr.isEmpty ? rawAddr : entry.senderAddr)
            guard !norm.isEmpty else { continue }
            var normalizedEntry = entry
            normalizedEntry.senderAddr = norm
            if normalizedEntry.isCustomized {
                cleaned[norm] = normalizedEntry
            }
        }
        return cleaned
    }
}
