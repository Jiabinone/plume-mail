import Foundation
import PlumeModels

/// Thread-safe local persistence for Signature Contact Harvester state
/// (merged emails, dismissed emails, and cached extracted contact cards).
/// In `--demo` mode, all state is strictly isolated in memory and never touches `UserDefaults`.
public final class SignatureHarvesterStore: @unchecked Sendable {
    private struct PersistedState: Codable {
        var version: Int = 1
        var mergedEmails: [String]
        var dismissedEmails: [String]
        var cachedCards: [String: HarvestedContactCard]
    }

    private let lock = NSLock()
    private let userDefaults: UserDefaults?
    private let storageKey: String
    private let isDemoMode: Bool

    private var mergedSet: Set<String> = []
    private var dismissedSet: Set<String> = []
    private var cardsByEmail: [String: HarvestedContactCard] = [:]

    public static func defaultIsDemoMode(
        commandLineArguments: [String] = CommandLine.arguments
    ) -> Bool {
        commandLineArguments.contains("--demo")
    }

    public init(
        userDefaults: UserDefaults? = .standard,
        storageKey: String = "plume.signatureHarvester.state.v1",
        isDemoMode: Bool = SignatureHarvesterStore.defaultIsDemoMode()
    ) {
        self.userDefaults = isDemoMode ? nil : userDefaults
        self.storageKey = storageKey
        self.isDemoMode = isDemoMode
        if !isDemoMode {
            loadFromDefaults()
        }
    }

    public func mergedEmails() -> Set<String> {
        lock.lock()
        defer { lock.unlock() }
        return mergedSet
    }

    public func dismissedEmails() -> Set<String> {
        lock.lock()
        defer { lock.unlock() }
        return dismissedSet
    }

    public func isMerged(email: String) -> Bool {
        let norm = ContactsDirectoryBuilder.normalizeEmail(email)
        guard !norm.isEmpty else { return false }
        lock.lock()
        defer { lock.unlock() }
        return mergedSet.contains(norm)
    }

    public func isDismissed(email: String) -> Bool {
        let norm = ContactsDirectoryBuilder.normalizeEmail(email)
        guard !norm.isEmpty else { return false }
        lock.lock()
        defer { lock.unlock() }
        return dismissedSet.contains(norm)
    }

    public func markMerged(email: String) {
        markMerged(emails: [email])
    }

    public func markMerged(emails: [String]) {
        lock.lock()
        defer { lock.unlock() }
        var changed = false
        for raw in emails {
            let norm = ContactsDirectoryBuilder.normalizeEmail(raw)
            guard !norm.isEmpty else { continue }
            if mergedSet.insert(norm).inserted {
                changed = true
            }
            if dismissedSet.remove(norm) != nil {
                changed = true
            }
            if var card = cardsByEmail[norm] {
                card.isMerged = true
                card.isDismissed = false
                card.isExistingContact = true
                cardsByEmail[norm] = card
                changed = true
            }
        }
        if changed {
            persistLocked()
        }
    }

    public func markDismissed(email: String) {
        let norm = ContactsDirectoryBuilder.normalizeEmail(email)
        guard !norm.isEmpty else { return }
        lock.lock()
        defer { lock.unlock() }
        let inserted = dismissedSet.insert(norm).inserted
        var updatedCard = false
        if var card = cardsByEmail[norm] {
            card.isDismissed = true
            cardsByEmail[norm] = card
            updatedCard = true
        }
        if inserted || updatedCard {
            persistLocked()
        }
    }

    public func restoreDismissed(email: String) {
        let norm = ContactsDirectoryBuilder.normalizeEmail(email)
        guard !norm.isEmpty else { return }
        lock.lock()
        defer { lock.unlock() }
        let removed = dismissedSet.remove(norm) != nil
        var updatedCard = false
        if var card = cardsByEmail[norm] {
            card.isDismissed = false
            cardsByEmail[norm] = card
            updatedCard = true
        }
        if removed || updatedCard {
            persistLocked()
        }
    }

    public func cachedCard(for email: String) -> HarvestedContactCard? {
        let norm = ContactsDirectoryBuilder.normalizeEmail(email)
        guard !norm.isEmpty else { return nil }
        lock.lock()
        defer { lock.unlock() }
        return cardsByEmail[norm]
    }

    public func allCachedCards() -> [HarvestedContactCard] {
        lock.lock()
        defer { lock.unlock() }
        return Array(cardsByEmail.values)
    }

    public func upsertCachedCards(_ cards: [HarvestedContactCard]) {
        guard !cards.isEmpty else { return }
        lock.lock()
        defer { lock.unlock() }
        var changed = false
        for var card in cards {
            let norm = ContactsDirectoryBuilder.normalizeEmail(card.email)
            guard !norm.isEmpty else { continue }
            card.isMerged = card.isMerged || mergedSet.contains(norm)
            card.isDismissed = card.isDismissed || dismissedSet.contains(norm)
            if cardsByEmail[norm] != card {
                cardsByEmail[norm] = card
                changed = true
            }
        }
        if changed {
            persistLocked()
        }
    }

    public func clearAll() {
        lock.lock()
        defer { lock.unlock() }
        mergedSet.removeAll()
        dismissedSet.removeAll()
        cardsByEmail.removeAll()
        if !isDemoMode {
            userDefaults?.removeObject(forKey: storageKey)
        }
    }

    // MARK: - Persistence

    private func loadFromDefaults() {
        guard !isDemoMode,
              let data = userDefaults?.data(forKey: storageKey),
              let decoded = try? JSONDecoder().decode(PersistedState.self, from: data) else {
            return
        }
        mergedSet = Set(decoded.mergedEmails.map(ContactsDirectoryBuilder.normalizeEmail))
        dismissedSet = Set(decoded.dismissedEmails.map(ContactsDirectoryBuilder.normalizeEmail))
        var loadedCards: [String: HarvestedContactCard] = [:]
        for (key, var card) in decoded.cachedCards {
            let norm = ContactsDirectoryBuilder.normalizeEmail(key)
            guard !norm.isEmpty else { continue }
            card.isMerged = card.isMerged || mergedSet.contains(norm)
            card.isDismissed = card.isDismissed || dismissedSet.contains(norm)
            loadedCards[norm] = card
        }
        cardsByEmail = loadedCards
    }

    private func persistLocked() {
        guard !isDemoMode, let userDefaults else { return }
        let payload = PersistedState(
            version: 1,
            mergedEmails: Array(mergedSet).sorted(),
            dismissedEmails: Array(dismissedSet).sorted(),
            cachedCards: cardsByEmail
        )
        if let data = try? JSONEncoder().encode(payload) {
            userDefaults.set(data, forKey: storageKey)
        }
    }
}
