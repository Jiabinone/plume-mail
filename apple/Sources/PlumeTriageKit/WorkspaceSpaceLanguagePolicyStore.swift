import Foundation
import Observation
import PlumeModels

/// Observable store persisting per-space cross-language policies (`WorkspaceSpaceLanguagePolicy`)
/// keyed by `spaceId`, with injectable `UserDefaults` and strict `--demo` in-memory isolation.
@MainActor
@Observable
public final class WorkspaceSpaceLanguagePolicyStore {
    public static let shared = WorkspaceSpaceLanguagePolicyStore()
    public static let defaultsKey = "plume.workspace_spaces.language_policies.v1"

    public private(set) var policiesBySpaceId: [String: WorkspaceSpaceLanguagePolicy]
    public private(set) var isDemoMode: Bool

    private let defaults: UserDefaults
    private let storageKey: String
    private var hasMutatedDemoState: Bool = false
    private var seededDemoSignature: String? = nil

    public init(
        defaults: UserDefaults = .standard,
        storageKey: String = WorkspaceSpaceLanguagePolicyStore.defaultsKey,
        isDemoMode: Bool = ProcessInfo.processInfo.arguments.contains("--demo"),
        demoSpaces: [WorkspaceSpace] = [],
        localeCode: String = "en"
    ) {
        self.defaults = defaults
        self.storageKey = storageKey
        self.isDemoMode = isDemoMode

        if isDemoMode {
            self.policiesBySpaceId = Self.seedDemoPolicies(for: demoSpaces, localeCode: localeCode)
            if !demoSpaces.isEmpty {
                self.seededDemoSignature = Self.demoSignature(spaces: demoSpaces, localeCode: localeCode)
            }
        } else {
            self.policiesBySpaceId = Self.loadPolicies(from: defaults, key: storageKey)
        }
    }

    public func policy(for spaceId: String) -> WorkspaceSpaceLanguagePolicy? {
        policiesBySpaceId[spaceId]
    }

    /// Synchronizes demo policies strictly in memory without reading or writing `UserDefaults`.
    public func syncDemoPolicies(
        isDemo: Bool,
        spaces: [WorkspaceSpace],
        localeCode: String
    ) {
        guard isDemo else { return }
        let sig = Self.demoSignature(spaces: spaces, localeCode: localeCode)
        if !isDemoMode {
            isDemoMode = true
            hasMutatedDemoState = false
            policiesBySpaceId = Self.seedDemoPolicies(for: spaces, localeCode: localeCode)
            seededDemoSignature = spaces.isEmpty ? nil : sig
            return
        }
        if !hasMutatedDemoState && !spaces.isEmpty && seededDemoSignature != sig {
            policiesBySpaceId = Self.seedDemoPolicies(for: spaces, localeCode: localeCode)
            seededDemoSignature = sig
        }
    }

    public func upsert(
        _ policy: WorkspaceSpaceLanguagePolicy,
        nowTs: Int64 = Int64(Date().timeIntervalSince1970)
    ) {
        var sanitized = policy
        sanitized.defaultTargetLanguage = WorkspaceSpaceLanguagePolicy.normalizeTargetLanguage(policy.defaultTargetLanguage)
        sanitized.updatedAtTs = nowTs
        policiesBySpaceId[sanitized.spaceId] = sanitized
        persistOrMarkDemo()
    }

    public func remove(spaceId: String) {
        guard policiesBySpaceId.removeValue(forKey: spaceId) != nil else { return }
        persistOrMarkDemo()
    }

    @discardableResult
    public func pruneOrphanPolicies(validSpaceIds: Set<String>) -> Int {
        let orphanKeys = policiesBySpaceId.keys.filter { !validSpaceIds.contains($0) }
        guard !orphanKeys.isEmpty else { return 0 }
        for key in orphanKeys {
            policiesBySpaceId.removeValue(forKey: key)
        }
        persistOrMarkDemo()
        return orphanKeys.count
    }

    public func resetDemoPolicies(spaces: [WorkspaceSpace], localeCode: String) {
        guard isDemoMode else {
            policiesBySpaceId = [:]
            persistOrMarkDemo()
            return
        }
        hasMutatedDemoState = false
        policiesBySpaceId = Self.seedDemoPolicies(for: spaces, localeCode: localeCode)
        seededDemoSignature = spaces.isEmpty ? nil : Self.demoSignature(spaces: spaces, localeCode: localeCode)
    }

    // MARK: - Demo Seeding & Persistence

    public static func seedDemoPolicies(
        for spaces: [WorkspaceSpace],
        localeCode: String,
        nowTs: Int64 = Int64(Date().timeIntervalSince1970)
    ) -> [String: WorkspaceSpaceLanguagePolicy] {
        var seeded: [String: WorkspaceSpaceLanguagePolicy] = [:]
        for space in spaces {
            switch space.id {
            case "demo-space-work":
                seeded[space.id] = WorkspaceSpaceLanguagePolicy(
                    spaceId: space.id,
                    defaultTargetLanguage: WorkspaceSpaceAiL10n.isChineseLocale(localeCode) ? "zh-Hans" : "en",
                    preferredReplyTone: .executive,
                    autoTranslateListPreviews: true,
                    glossaryDomainTag: "Legal & SaaS",
                    bilingualNameEn: "Work & Global HQ",
                    bilingualNameZh: "工作与全球总部",
                    updatedAtTs: nowTs
                )
            case "demo-space-personal":
                seeded[space.id] = WorkspaceSpaceLanguagePolicy(
                    spaceId: space.id,
                    defaultTargetLanguage: "zh-Hans",
                    preferredReplyTone: .warm,
                    autoTranslateListPreviews: false,
                    glossaryDomainTag: "Personal",
                    bilingualNameEn: "Personal Sanctuary",
                    bilingualNameZh: "个人静谧空间",
                    updatedAtTs: nowTs
                )
            case "demo-space-ops":
                seeded[space.id] = WorkspaceSpaceLanguagePolicy(
                    spaceId: space.id,
                    defaultTargetLanguage: "auto",
                    preferredReplyTone: .concise,
                    autoTranslateListPreviews: true,
                    glossaryDomainTag: "Finance",
                    bilingualNameEn: "Ops & Billing",
                    bilingualNameZh: "运维与账单",
                    updatedAtTs: nowTs
                )
            default:
                break
            }
        }
        return seeded
    }

    private static func demoSignature(spaces: [WorkspaceSpace], localeCode: String) -> String {
        let ids = spaces.map(\.id).joined(separator: ",")
        return "\(localeCode):\(ids)"
    }

    private func persistOrMarkDemo() {
        if isDemoMode {
            hasMutatedDemoState = true
            return
        }
        if policiesBySpaceId.isEmpty {
            defaults.removeObject(forKey: storageKey)
        } else if let data = try? JSONEncoder().encode(policiesBySpaceId) {
            defaults.set(data, forKey: storageKey)
        }
    }

    private static func loadPolicies(from defaults: UserDefaults, key: String) -> [String: WorkspaceSpaceLanguagePolicy] {
        guard let data = defaults.data(forKey: key),
              let decoded = try? JSONDecoder().decode([String: WorkspaceSpaceLanguagePolicy].self, from: data) else {
            return [:]
        }
        return decoded
    }
}
