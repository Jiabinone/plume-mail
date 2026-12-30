import Foundation

// MARK: - Custom Color Labels

/// User-defined color-coded label attached to one or more messages.
public struct MailLabel: Codable, Sendable, Equatable, Identifiable, Hashable {
    public var id: String
    public var name: String
    public var color: String
    public var position: Int64
    public var messageCount: UInt64
    public var createdAtTs: Int64
    public var updatedAtTs: Int64

    /// Curated Atelier color palette supported by custom labels.
    public static let presetColors: [String] = [
        "indigo",
        "blue",
        "teal",
        "green",
        "amber",
        "orange",
        "pink",
        "purple",
        "red",
        "slate",
    ]

    /// Maximum allowed character count for a trimmed label name.
    public static let maxNameLength: Int = 48

    enum CodingKeys: String, CodingKey {
        case id, name, color, position
        case messageCount = "message_count"
        case createdAtTs = "created_at_ts"
        case updatedAtTs = "updated_at_ts"
    }

    public init(
        id: String = "",
        name: String,
        color: String = "indigo",
        position: Int64 = 0,
        messageCount: UInt64 = 0,
        createdAtTs: Int64 = 0,
        updatedAtTs: Int64 = 0
    ) {
        self.id = id
        self.name = name
        self.color = Self.normalizedColor(color)
        self.position = position
        self.messageCount = messageCount
        self.createdAtTs = createdAtTs
        self.updatedAtTs = updatedAtTs
    }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        self.id = try c.decodeIfPresent(String.self, forKey: .id) ?? ""
        self.name = try c.decode(String.self, forKey: .name)
        let rawColor = try c.decodeIfPresent(String.self, forKey: .color) ?? "indigo"
        self.color = Self.normalizedColor(rawColor)
        self.position = try c.decodeIfPresent(Int64.self, forKey: .position) ?? 0
        self.messageCount = try c.decodeIfPresent(UInt64.self, forKey: .messageCount) ?? 0
        self.createdAtTs = try c.decodeIfPresent(Int64.self, forKey: .createdAtTs) ?? 0
        self.updatedAtTs = try c.decodeIfPresent(Int64.self, forKey: .updatedAtTs) ?? 0
    }

    /// Normalizes a raw color string against `presetColors`, falling back to `"indigo"`.
    public static func normalizedColor(_ raw: String) -> String {
        let normalized = raw.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        return presetColors.contains(normalized) ? normalized : "indigo"
    }

    /// Validates that a label name is non-empty after trimming, contains no control characters,
    /// and does not exceed `maxNameLength`.
    public static func isValidName(_ raw: String) -> Bool {
        let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty, trimmed.count <= maxNameLength else {
            return false
        }
        return !trimmed.unicodeScalars.contains(where: { CharacterSet.controlCharacters.contains($0) })
    }
}
