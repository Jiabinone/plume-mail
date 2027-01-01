import Foundation
import PlumeModels
import Observation

public enum SignatureComposeContext: String, Codable, CaseIterable, Identifiable, Sendable {
    case newMessage
    case reply
    case forward

    public var id: String { rawValue }
}

public struct SignatureProfile: Codable, Identifiable, Equatable, Hashable, Sendable {
    public var id: String
    public var title: String
    public var body: String
    public var isCompact: Bool
    public var updatedAtTs: Int64

    public init(
        id: String = UUID().uuidString,
        title: String,
        body: String,
        isCompact: Bool = false,
        updatedAtTs: Int64 = Int64(Date().timeIntervalSince1970)
    ) {
        self.id = id
        self.title = title
        self.body = body
        self.isCompact = isCompact
        self.updatedAtTs = updatedAtTs
    }
}

public struct AccountSignatureAssignment: Codable, Equatable, Hashable, Sendable {
    public var newMessageSignatureId: String?
    public var replyForwardSignatureId: String?

    public init(
        newMessageSignatureId: String? = nil,
        replyForwardSignatureId: String? = nil
    ) {
        self.newMessageSignatureId = newMessageSignatureId
        self.replyForwardSignatureId = replyForwardSignatureId
    }

    public func signatureId(for context: SignatureComposeContext) -> String? {
        switch context {
        case .newMessage:
            newMessageSignatureId
        case .reply, .forward:
            replyForwardSignatureId
        }
    }

    public var isEmpty: Bool {
        newMessageSignatureId == nil && replyForwardSignatureId == nil
    }
}

public struct SignatureStudioState: Codable, Equatable, Sendable {
    public var version: Int
    public var profiles: [SignatureProfile]
    public var assignments: [String: AccountSignatureAssignment]

    public init(
        version: Int = 1,
        profiles: [SignatureProfile] = [],
        assignments: [String: AccountSignatureAssignment] = [:]
    ) {
        self.version = version
        self.profiles = profiles
        self.assignments = assignments
    }

    public static let empty = SignatureStudioState()
}

public struct SignatureTemplatePreset: Identifiable, Equatable, Sendable {
    public var id: String
    public var title: String
    public var body: String
    public var isCompact: Bool

    public init(id: String, title: String, body: String, isCompact: Bool) {
        self.id = id
        self.title = title
        self.body = body
        self.isCompact = isCompact
    }
}

public enum SignatureStudioEngine {
    public static let noSignatureSentinel = "__none__"
    public static let supportedTokens = ["{{name}}", "{{email}}", "{{date}}"]

    public static func renderBody(
        _ template: String,
        accountName: String,
        accountEmail: String,
        date: Date = Date(),
        timeZone: TimeZone = .current
    ) -> String {
        let trimmedName = accountName.trimmingCharacters(in: .whitespacesAndNewlines)
        let trimmedEmail = accountEmail.trimmingCharacters(in: .whitespacesAndNewlines)
        let resolvedName = trimmedName.isEmpty ? trimmedEmail : trimmedName
        let formattedDate = PlumeDateFormatterPool.shared.string(
            from: date,
            dateFormat: "yyyy-MM-dd",
            locale: Locale(identifier: "en_US_POSIX"),
            timeZone: timeZone
        )

        return template
            .replacingOccurrences(of: "{{name}}", with: resolvedName)
            .replacingOccurrences(of: "{{email}}", with: trimmedEmail)
            .replacingOccurrences(of: "{{date}}", with: formattedDate)
    }

    public static func resolveSignature(
        accountId: String,
        context: SignatureComposeContext,
        state: SignatureStudioState,
        accountFallback: String?,
        accountName: String,
        accountEmail: String,
        date: Date = Date(),
        timeZone: TimeZone = .current
    ) -> String? {
        let assignment = state.assignments[accountId]
        let assignedId = assignment?.signatureId(for: context)

        if assignedId == noSignatureSentinel {
            return nil
        }

        if let assignedId,
           !assignedId.isEmpty,
           let profile = state.profiles.first(where: { $0.id == assignedId }) {
            let rendered = renderBody(
                profile.body,
                accountName: accountName,
                accountEmail: accountEmail,
                date: date,
                timeZone: timeZone
            )
            return ComposeSignatureHelper.normalize(rendered)
        }

        return ComposeSignatureHelper.normalize(accountFallback)
    }

    public static func deleteProfile(id: String, in state: inout SignatureStudioState) {
        state.profiles.removeAll { $0.id == id }
        for accountId in Array(state.assignments.keys) {
            guard var assignment = state.assignments[accountId] else { continue }
            if assignment.newMessageSignatureId == id {
                assignment.newMessageSignatureId = nil
            }
            if assignment.replyForwardSignatureId == id {
                assignment.replyForwardSignatureId = nil
            }
            if assignment.isEmpty {
                state.assignments.removeValue(forKey: accountId)
            } else {
                state.assignments[accountId] = assignment
            }
        }
    }

    public static func starterTemplates(localeCode: String) -> [SignatureTemplatePreset] {
        [
            SignatureTemplatePreset(
                id: "minimal",
                title: SignatureStudioL10n.string("sig.template.minimal.title", localeCode: localeCode),
                body: SignatureStudioL10n.string("sig.template.minimal.body", localeCode: localeCode),
                isCompact: true
            ),
            SignatureTemplatePreset(
                id: "executive",
                title: SignatureStudioL10n.string("sig.template.executive.title", localeCode: localeCode),
                body: SignatureStudioL10n.string("sig.template.executive.body", localeCode: localeCode),
                isCompact: false
            ),
            SignatureTemplatePreset(
                id: "engineering",
                title: SignatureStudioL10n.string("sig.template.engineering.title", localeCode: localeCode),
                body: SignatureStudioL10n.string("sig.template.engineering.body", localeCode: localeCode),
                isCompact: false
            ),
            SignatureTemplatePreset(
                id: "bilingual",
                title: SignatureStudioL10n.string("sig.template.bilingual.title", localeCode: localeCode),
                body: SignatureStudioL10n.string("sig.template.bilingual.body", localeCode: localeCode),
                isCompact: false
            ),
        ]
    }

    public static func demoState(
        accounts: [AccountInfo],
        localeCode: String = "en",
        nowTs: Int64 = Int64(Date().timeIntervalSince1970)
    ) -> SignatureStudioState {
        let executive = SignatureProfile(
            id: "demo-executive",
            title: SignatureStudioL10n.string("sig.demo.executive.title", localeCode: localeCode),
            body: SignatureStudioL10n.string("sig.demo.executive.body", localeCode: localeCode),
            isCompact: false,
            updatedAtTs: nowTs - 3600
        )
        let engineering = SignatureProfile(
            id: "demo-engineering",
            title: SignatureStudioL10n.string("sig.demo.engineering.title", localeCode: localeCode),
            body: SignatureStudioL10n.string("sig.demo.engineering.body", localeCode: localeCode),
            isCompact: false,
            updatedAtTs: nowTs - 1800
        )
        let compact = SignatureProfile(
            id: "demo-compact",
            title: SignatureStudioL10n.string("sig.demo.compact.title", localeCode: localeCode),
            body: SignatureStudioL10n.string("sig.demo.compact.body", localeCode: localeCode),
            isCompact: true,
            updatedAtTs: nowTs - 900
        )
        let bilingual = SignatureProfile(
            id: "demo-bilingual",
            title: SignatureStudioL10n.string("sig.demo.bilingual.title", localeCode: localeCode),
            body: SignatureStudioL10n.string("sig.demo.bilingual.body", localeCode: localeCode),
            isCompact: false,
            updatedAtTs: nowTs - 300
        )

        var assignments: [String: AccountSignatureAssignment] = [:]
        for (idx, account) in accounts.enumerated() {
            if idx == 0 {
                assignments[account.id] = AccountSignatureAssignment(
                    newMessageSignatureId: executive.id,
                    replyForwardSignatureId: compact.id
                )
            } else if idx == 1 {
                assignments[account.id] = AccountSignatureAssignment(
                    newMessageSignatureId: engineering.id,
                    replyForwardSignatureId: noSignatureSentinel
                )
            } else {
                assignments[account.id] = AccountSignatureAssignment(
                    newMessageSignatureId: bilingual.id,
                    replyForwardSignatureId: compact.id
                )
            }
        }

        return SignatureStudioState(
            version: 1,
            profiles: [executive, engineering, compact, bilingual],
            assignments: assignments
        )
    }
}

public struct SignatureStudioPersistence: Sendable {
    public let fileURL: URL

    public static func defaultStorageURL(
        environment: [String: String] = ProcessInfo.processInfo.environment
    ) -> URL {
        if let rawHome = environment["PLUME_HOME"]?.trimmingCharacters(in: .whitespacesAndNewlines),
           !rawHome.isEmpty {
            return URL(fileURLWithPath: rawHome, isDirectory: true)
                .appendingPathComponent("signature-studio.json")
        }
        let appSupport = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first
            ?? URL(fileURLWithPath: NSHomeDirectory() + "/Library/Application Support", isDirectory: true)
        return appSupport
            .appendingPathComponent("PlumeMail", isDirectory: true)
            .appendingPathComponent("signature-studio.json")
    }

    public init(fileURL: URL = SignatureStudioPersistence.defaultStorageURL()) {
        self.fileURL = fileURL
    }

    public func load() -> SignatureStudioState {
        guard let data = try? Data(contentsOf: fileURL),
              let decoded = try? JSONDecoder().decode(SignatureStudioState.self, from: data) else {
            return .empty
        }
        return decoded
    }

    public func save(_ state: SignatureStudioState) throws {
        let dir = fileURL.deletingLastPathComponent()
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        let data = try encoder.encode(state)
        try data.write(to: fileURL, options: .atomic)
    }
}

@MainActor
@Observable
public final class SignatureStudioStore {
    public static let shared = SignatureStudioStore()

    public private(set) var state: SignatureStudioState
    public private(set) var isDemoMode: Bool

    private let persistence: SignatureStudioPersistence
    private var hasSeededDemoAccounts = false

    public init(
        persistence: SignatureStudioPersistence = SignatureStudioPersistence(),
        isDemoMode: Bool = CommandLine.arguments.contains("--demo"),
        demoAccounts: [AccountInfo] = [],
        localeCode: String = "en"
    ) {
        self.persistence = persistence
        self.isDemoMode = isDemoMode
        if isDemoMode {
            self.state = SignatureStudioEngine.demoState(accounts: demoAccounts, localeCode: localeCode)
            self.hasSeededDemoAccounts = !demoAccounts.isEmpty
        } else {
            self.state = persistence.load()
        }
    }

    public func syncDemoSession(
        isDemo: Bool,
        accounts: [AccountInfo],
        localeCode: String
    ) {
        guard isDemo else { return }
        if !isDemoMode {
            isDemoMode = true
            state = SignatureStudioEngine.demoState(accounts: accounts, localeCode: localeCode)
            hasSeededDemoAccounts = !accounts.isEmpty
            return
        }
        if !hasSeededDemoAccounts && !accounts.isEmpty {
            state = SignatureStudioEngine.demoState(accounts: accounts, localeCode: localeCode)
            hasSeededDemoAccounts = true
        }
    }

    @discardableResult
    public func addProfile(
        title: String,
        body: String,
        isCompact: Bool = false,
        nowTs: Int64 = Int64(Date().timeIntervalSince1970)
    ) -> SignatureProfile {
        let profile = SignatureProfile(
            title: title,
            body: body,
            isCompact: isCompact,
            updatedAtTs: nowTs
        )
        state.profiles.append(profile)
        persistIfNeeded()
        return profile
    }

    @discardableResult
    public func addFromTemplate(
        _ preset: SignatureTemplatePreset,
        nowTs: Int64 = Int64(Date().timeIntervalSince1970)
    ) -> SignatureProfile {
        addProfile(
            title: preset.title,
            body: preset.body,
            isCompact: preset.isCompact,
            nowTs: nowTs
        )
    }

    public func updateProfile(
        id: String,
        title: String? = nil,
        body: String? = nil,
        isCompact: Bool? = nil,
        nowTs: Int64 = Int64(Date().timeIntervalSince1970)
    ) {
        guard let idx = state.profiles.firstIndex(where: { $0.id == id }) else { return }
        if let title {
            state.profiles[idx].title = title
        }
        if let body {
            state.profiles[idx].body = body
        }
        if let isCompact {
            state.profiles[idx].isCompact = isCompact
        }
        state.profiles[idx].updatedAtTs = nowTs
        persistIfNeeded()
    }

    public func deleteProfile(id: String) {
        SignatureStudioEngine.deleteProfile(id: id, in: &state)
        persistIfNeeded()
    }

    public func setAssignment(
        accountId: String,
        context: SignatureComposeContext,
        signatureId: String?
    ) {
        guard !accountId.isEmpty else { return }
        var assignment = state.assignments[accountId] ?? AccountSignatureAssignment()
        switch context {
        case .newMessage:
            assignment.newMessageSignatureId = signatureId
        case .reply, .forward:
            assignment.replyForwardSignatureId = signatureId
        }
        if assignment.isEmpty {
            state.assignments.removeValue(forKey: accountId)
        } else {
            state.assignments[accountId] = assignment
        }
        persistIfNeeded()
    }

    public func assignment(for accountId: String) -> AccountSignatureAssignment {
        state.assignments[accountId] ?? AccountSignatureAssignment()
    }

    public func resolvedSignature(
        accountId: String,
        context: SignatureComposeContext,
        accountFallback: String?,
        accountName: String,
        accountEmail: String,
        date: Date = Date(),
        timeZone: TimeZone = .current
    ) -> String? {
        SignatureStudioEngine.resolveSignature(
            accountId: accountId,
            context: context,
            state: state,
            accountFallback: accountFallback,
            accountName: accountName,
            accountEmail: accountEmail,
            date: date,
            timeZone: timeZone
        )
    }

    private func persistIfNeeded() {
        guard !isDemoMode else { return }
        try? persistence.save(state)
    }
}
