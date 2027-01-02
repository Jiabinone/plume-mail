import Foundation

/// Deterministic audit status for a matched terminology glossary rule in a translated email.
package enum GlossaryTermAuditStatus: String, Sendable, Equatable {
    case verified
    case drifted
}

/// Audit result for a single active glossary entry whose source term appeared in the email.
package struct GlossaryTermAuditEntry: Identifiable, Equatable, Sendable {
    package let id: String
    package let source: String
    package let expectedDisplay: String
    package let preserveOriginal: Bool
    package let status: GlossaryTermAuditStatus
    package let note: String

    package init(
        id: String,
        source: String,
        expectedDisplay: String,
        preserveOriginal: Bool,
        status: GlossaryTermAuditStatus,
        note: String = ""
    ) {
        self.id = id
        self.source = source
        self.expectedDisplay = expectedDisplay
        self.preserveOriginal = preserveOriginal
        self.status = status
        self.note = note
    }
}

/// Structured terminology fidelity audit summary for an email translation.
package struct TranslationGlossaryFidelityAudit: Equatable, Sendable {
    package static let empty = TranslationGlossaryFidelityAudit(entries: [])

    package let entries: [GlossaryTermAuditEntry]

    package init(entries: [GlossaryTermAuditEntry]) {
        self.entries = entries
    }

    package var matchedCount: Int {
        entries.count
    }

    package var verifiedCount: Int {
        entries.reduce(into: 0) { count, entry in
            if entry.status == .verified {
                count += 1
            }
        }
    }

    package var driftedCount: Int {
        entries.reduce(into: 0) { count, entry in
            if entry.status == .drifted {
                count += 1
            }
        }
    }

    package var allVerified: Bool {
        matchedCount > 0 && driftedCount == 0
    }
}
