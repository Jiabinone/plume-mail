import Foundation
import PlumeModels

public enum GoToChordTarget: Equatable, Hashable, Sendable {
    case smartFolder(SmartFolder)
    case openSettings
}

public struct GoToChordBinding: Identifiable, Equatable, Sendable {
    public let id: String
    public let key: String
    public let keycap: String
    public let target: GoToChordTarget
    public let l10nKey: String
    public let sfSymbol: String

    public init(
        key: String,
        keycap: String,
        target: GoToChordTarget,
        l10nKey: String,
        sfSymbol: String
    ) {
        self.id = key
        self.key = key
        self.keycap = keycap
        self.target = target
        self.l10nKey = l10nKey
        self.sfSymbol = sfSymbol
    }
}

public enum GoToChordCatalog: Sendable {
    public static let allBindings: [GoToChordBinding] = [
        GoToChordBinding(
            key: "i",
            keycap: "I",
            target: .smartFolder(.unifiedInbox),
            l10nKey: "goto.target.inbox",
            sfSymbol: SmartFolder.unifiedInbox.systemImage
        ),
        GoToChordBinding(
            key: "r",
            keycap: "R",
            target: .smartFolder(.needsReply),
            l10nKey: "goto.target.needs_reply",
            sfSymbol: SmartFolder.needsReply.systemImage
        ),
        GoToChordBinding(
            key: "f",
            keycap: "F",
            target: .smartFolder(.followUp),
            l10nKey: "goto.target.follow_up",
            sfSymbol: SmartFolder.followUp.systemImage
        ),
        GoToChordBinding(
            key: "z",
            keycap: "Z",
            target: .smartFolder(.snoozed),
            l10nKey: "goto.target.snoozed",
            sfSymbol: SmartFolder.snoozed.systemImage
        ),
        GoToChordBinding(
            key: "o",
            keycap: "O",
            target: .smartFolder(.verificationCodes),
            l10nKey: "goto.target.otp",
            sfSymbol: SmartFolder.verificationCodes.systemImage
        ),
        GoToChordBinding(
            key: "s",
            keycap: "S",
            target: .smartFolder(.starred),
            l10nKey: "goto.target.starred",
            sfSymbol: SmartFolder.starred.systemImage
        ),
        GoToChordBinding(
            key: "c",
            keycap: "C",
            target: .smartFolder(.scheduled),
            l10nKey: "goto.target.scheduled",
            sfSymbol: SmartFolder.scheduled.systemImage
        ),
        GoToChordBinding(
            key: "d",
            keycap: "D",
            target: .smartFolder(.drafts),
            l10nKey: "goto.target.drafts",
            sfSymbol: SmartFolder.drafts.systemImage
        ),
        GoToChordBinding(
            key: "t",
            keycap: "T",
            target: .smartFolder(.sent),
            l10nKey: "goto.target.sent",
            sfSymbol: SmartFolder.sent.systemImage
        ),
        GoToChordBinding(
            key: "a",
            keycap: "A",
            target: .smartFolder(.attachments),
            l10nKey: "goto.target.attachments",
            sfSymbol: SmartFolder.attachments.systemImage
        ),
        GoToChordBinding(
            key: "u",
            keycap: "U",
            target: .smartFolder(.subscriptions),
            l10nKey: "goto.target.subscriptions",
            sfSymbol: SmartFolder.subscriptions.systemImage
        ),
        GoToChordBinding(
            key: "m",
            keycap: "M",
            target: .smartFolder(.tempMail),
            l10nKey: "goto.target.temp_mail",
            sfSymbol: SmartFolder.tempMail.systemImage
        ),
        GoToChordBinding(
            key: ",",
            keycap: ",",
            target: .openSettings,
            l10nKey: "goto.target.settings",
            sfSymbol: "gearshape"
        ),
    ]

    private static let bindingByKey: [String: GoToChordBinding] = Dictionary(
        uniqueKeysWithValues: allBindings.map { ($0.key.lowercased(), $0) }
    )

    public static func normalizeKey(_ raw: String) -> String {
        raw.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
    }

    public static func resolve(secondKey: String) -> GoToChordTarget? {
        binding(for: secondKey)?.target
    }

    public static func binding(for secondKey: String) -> GoToChordBinding? {
        let normalized = normalizeKey(secondKey)
        guard !normalized.isEmpty else { return nil }
        return bindingByKey[normalized]
    }
}

public enum GoToChordResolution: Equatable, Sendable {
    case armed
    case navigate(GoToChordTarget)
    case cancelled
    case ignored
}

public struct GoToChordStateMachine: Equatable, Sendable {
    public private(set) var isArmed: Bool

    public init(isArmed: Bool = false) {
        self.isArmed = isArmed
    }

    public mutating func cancel() {
        isArmed = false
    }

    public mutating func handleKey(_ key: String) -> GoToChordResolution {
        let normalized = GoToChordCatalog.normalizeKey(key)

        if !isArmed {
            guard normalized == "g" else {
                return .ignored
            }
            isArmed = true
            return .armed
        }

        isArmed = false
        if key == "\u{1b}" || normalized == "esc" || normalized == "escape" {
            return .cancelled
        }
        if let target = GoToChordCatalog.resolve(secondKey: normalized) {
            return .navigate(target)
        }
        return .cancelled
    }
}
